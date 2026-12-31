#!/usr/bin/env python3
"""Tests for the Starship prompt: container/config/starship.toml, container/scripts/starship-init.sh and their
wiring in the Dockerfile.

Run:  python3 tests/fast/test_starship.py

The config checks need only Python (tomllib, 3.11+). Rendering the prompt needs the `starship` binary and git
(skipped otherwise). The init script is tested with a fake `starship` so nothing depends on the real one.
"""
import os
import re
import shutil
import stat
import subprocess
import tempfile
import tomllib
import unittest

import sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

CONFIG = os.path.join(ROOT, "container", "config", "starship.toml")
INIT = os.path.join(ROOT, "container", "scripts", "starship-init.sh")
DOCKERFILE = os.path.join(ROOT, "Dockerfile")  # the 2.0 image (the bashrc fragment sources the init script)
FRAGMENT = os.path.join(ROOT, "container", "config", "bashrc.sh")

def load():
    with open(CONFIG, "rb") as f:
        return tomllib.load(f)


def text():
    with open(CONFIG, encoding="utf-8") as f:
        return f.read()


class Config(unittest.TestCase):
    def test_it_parses_and_uses_the_swarmbox_palette(self):
        cfg = load()
        self.assertEqual(cfg["palette"], "swarmbox")
        self.assertIn("swarmbox", cfg["palettes"])

    def test_the_prompt_is_two_lines(self):
        cfg = load()
        self.assertEqual(cfg["format"].count("$line_break"), 1, "the context on one line, the ❯ on the next")
        self.assertIs(cfg.get("add_newline"), False, "the init script prints the blank line, so a new terminal starts without one")

    def test_it_uses_no_nerd_font_glyph(self):
        # private-use characters are where the Nerd Font icons and powerline separators live: the prompt must look the same in any font
        icons = sorted({hex(ord(c)) for c in text() if 0xE000 <= ord(c) <= 0xF8FF or ord(c) >= 0xF0000})
        self.assertEqual(icons, [])

    def test_every_palette_role_is_used_and_every_role_used_exists(self):
        defined = set(load()["palettes"]["swarmbox"])
        body = text().split("[palettes.swarmbox]", 1)[1]
        body = body[body.index("\n[") if "\n[" in body else 0:]   # after the palette table
        used = set(re.findall(r"\bcolor_\w+", body))
        self.assertEqual(sorted(used - defined), [], "a role is used but not defined")
        self.assertEqual(sorted(defined - used), [], "a role is defined but never used")

@unittest.skipUnless(shutil.which("starship") and shutil.which("git"), "needs starship and git")
class Rendering(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)
        self.repo = os.path.join(self.tmp, "proj")
        os.makedirs(self.repo)
        run = lambda *a: subprocess.run(a, cwd=self.repo, check=True, capture_output=True)
        run("git", "init", "-q", "-b", "main", ".")
        run("git", "config", "user.email", "t@t")
        run("git", "config", "user.name", "t")
        with open(os.path.join(self.repo, "app.py"), "w") as f:
            f.write("print(1)\n")
        run("git", "add", ".")
        run("git", "commit", "-q", "-m", "init")
        with open(os.path.join(self.repo, "app.py"), "a") as f:
            f.write("print(2)\n")

    def prompt(self, status=0, cwd=None):
        """the lines of the prompt, without colors"""
        env = {"HOME": self.tmp, "PATH": os.environ["PATH"], "STARSHIP_CONFIG": os.path.abspath(CONFIG),
               "STARSHIP_SHELL": "bash"}
        r = subprocess.run(["starship", "prompt", "--status=%d" % status, "--terminal-width=120"], cwd=cwd or self.repo,
                           env=env, capture_output=True, text=True, timeout=30)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stderr.strip(), "", "starship warned about the config")
        return re.sub(r"\x1b\[[0-9;]*m|\\\[|\\\]|[\x01\x02]", "", r.stdout).split("\n")

    def test_at_the_root_of_a_repository_it_says_the_branch_and_not_the_folder(self):
        self.assertEqual(self.prompt(), ["main  ~1", "❯ "])

    def test_below_the_root_it_adds_the_whole_path_from_it(self):
        deep = os.path.join(self.repo, "a", "b", "c", "d")
        os.makedirs(deep)
        self.assertEqual(self.prompt(cwd=deep)[0], "main  /a/b/c/d  ~1")

    def test_the_changes_are_counted_by_kind(self):
        git = lambda *a: subprocess.run(("git",) + a, cwd=self.repo, check=True, capture_output=True)
        for name in ("gone", "old"):
            with open(os.path.join(self.repo, name), "w") as f:
                f.write(name * 20)
        git("add", "gone", "old")
        git("commit", "-q", "-m", "two")
        git("branch", "up", "HEAD~1")
        git("branch", "-q", "-u", "up")
        os.remove(os.path.join(self.repo, "gone"))
        git("mv", "old", "new")
        for name in ("n1", "n2", "staged"):
            open(os.path.join(self.repo, name), "w").close()
        git("add", "staged")
        self.assertEqual(self.prompt()[0], "main  +1 ~1 -1 »1 ?2 ↑1")

    def test_outside_a_repository_it_says_the_path(self):
        plain = os.path.join(self.tmp, "plain")
        os.makedirs(plain)
        self.assertEqual(self.prompt(cwd=plain)[0], "~/plain")

    def test_a_failed_command_leaves_its_code_on_the_first_line(self):
        self.assertEqual(self.prompt(status=1), ["main  ~1  1", "❯ "])

class InitScript(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)
        self.bin = os.path.join(self.tmp, "bin")
        os.makedirs(self.bin)
        self.home = os.path.join(self.tmp, "home")
        os.makedirs(self.home)
        shim = os.path.join(self.bin, "starship")
        with open(shim, "w") as f:
            f.write('#!/bin/sh\n[ "$1" = init ] && echo \'SHIM_INIT=1\'\nexit 0\n')
        os.chmod(shim, os.stat(shim).st_mode | stat.S_IXUSR)

    def source(self, interactive=True, env=None, with_shim=True):
        path = (self.bin + os.pathsep if with_shim else "") + "/usr/bin:/bin"
        e = {"HOME": self.home, "PATH": path}
        e.update(env or {})
        flags = ["-i"] if interactive else []
        r = subprocess.run(["bash"] + flags + ["-c", '. "%s"; echo "R=${SHIM_INIT:-}|C=${STARSHIP_CONFIG-unset}"' % INIT],
                           env=e, capture_output=True, text=True, timeout=30)
        line = [l for l in r.stdout.splitlines() if l.startswith("R=")]
        self.assertEqual(len(line), 1, r.stdout + r.stderr)
        init, config = line[0][2:].split("|C=")
        return init == "1", config, r

    def test_it_turns_starship_on_with_the_swarmbox_config(self):
        on, config, _ = self.source()
        self.assertTrue(on)
        self.assertEqual(config, "/etc/swarmbox/starship.toml")

    def test_a_personal_starship_toml_wins(self):
        os.makedirs(os.path.join(self.home, ".config"))
        with open(os.path.join(self.home, ".config", "starship.toml"), "w") as f:
            f.write("# mine\n")
        on, config, _ = self.source()
        self.assertTrue(on)
        self.assertEqual(config, "unset", "left unset so starship reads the user's file")

    def gaps(self, script, env=None):
        """what the shell prints when `script` runs after the init script; `draw` stands for a prompt"""
        os.symlink("/usr/bin/true", os.path.join(self.bin, "clear"))   # the real one fails without a terminal
        e = {"HOME": self.home, "PATH": self.bin + os.pathsep + "/usr/bin:/bin"}
        e.update(env or {})
        r = subprocess.run(["bash", "-i", "-c", '. "%s"; draw() { "${starship_precmd_user_func-:}"; echo P; }; %s' % (INIT, script)],
                           env=e, capture_output=True, text=True, timeout=30)
        return r.stdout

    def test_a_blank_line_parts_the_prompts_but_not_the_top_of_a_new_or_cleared_terminal(self):
        self.assertEqual(self.gaps("draw; draw; clear; draw; draw"), "P\n\nP\nP\n\nP\n")

    def test_a_personal_config_gets_no_blank_line_of_ours(self):
        self.assertEqual(self.gaps("draw; draw", {"STARSHIP_CONFIG": "/mine.toml"}), "P\nP\n")

    def test_it_is_harmless_when_starship_is_not_installed(self):
        on, config, r = self.source(with_shim=False)
        self.assertFalse(on)
        self.assertNotIn("not found", r.stderr)


class DockerfileWiring(unittest.TestCase):
    def setUp(self):
        with open(DOCKERFILE) as f:
            self.d = f.read()

    def test_the_release_is_pinned_and_its_checksum_verified(self):
        self.assertRegex(self.d, r"ARG STARSHIP_VERSION=\d+\.\d+\.\d+")
        block = self.d[self.d.index("ARG STARSHIP_VERSION"):]
        block = block[:block.index("COPY container/config/starship.toml")]
        self.assertIn("sha256sum -c -", block)
        self.assertIn("starship-x86_64-unknown-linux-musl", block)
        self.assertIn("starship-aarch64-unknown-linux-musl", block)

if __name__ == "__main__":
    unittest.main(verbosity=2)
