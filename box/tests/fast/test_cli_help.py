"""The in-box commands (container/scripts/swarmbox-*) answer --help, -h, help and an unknown option the same way.

The convention: `--help`, `-h` and `help` print the help on stdout and exit 0; an unknown command or option prints one line and
"try: <cmd> --help" on stderr and exits 2. The commands whose contract is JSON on stdout (swarmbox-tabs, -worktree, -pins, -state)
print their {"err": "usage", ...} there instead, still with exit 2; swarmbox-addon's usage error is 64, the code the host's
`swarmbox addon` shares (test_addon_manifest). Each command runs once per word, with a temporary HOME and no box; the commands with
subcommands also run `<cmd> <sub> --help` for every subcommand their help lists. The wording rule is checked here too: no "(s)" or
"(es)" plural in the commands of the box, the host's script included.
"""
import concurrent.futures
import glob
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SCRIPTS = os.path.join(ROOT, "container", "scripts")
HOST_FILES = (os.path.join(ROOT, "container", "host", "swarmbox-host"), os.path.join(ROOT, "cloudflare-setup.py"))

JSON_ERRORS = {"swarmbox-tabs.py", "swarmbox-worktree.py", "swarmbox-pins.py", "swarmbox-state.py"}
# not covered here, each for its reason
OTHERS = {
    "swarmbox-doctor.py": "its command line is being reworked with its log checks",
    "swarmbox-install.sh": "runs as `podman run IMAGE install`, outside the box; it has no `help` word",
    "swarmbox-attach.sh": "sourced by the shell, not a command",
}
USAGE_64 = {"swarmbox-addon.sh"}
# the commands whose subcommands are checked too
WITH_SUBCOMMANDS = ("swarmbox-mobile.py", "swarmbox-addon.sh", "swarmbox-pins.py", "swarmbox-tabs.py", "swarmbox-stack.py",
                    "swarmbox-bus.py", "swarmbox-box.py", "swarmbox-podman.py", "swarmbox-power.py", "swarmbox-disk.py")
WORDS = ("--help", "-h", "help", "--bogus")
# a plural written as word(s) or word(es); code such as len(s) and the http(s) of a URL are not plurals
PLURAL = re.compile(r"(?<![\w.])(?!len\(|https?\()[a-z]+\((?:s|es)\)(?=[ :\"',])")


def scripts():
    return sorted(n for n in os.listdir(SCRIPTS) if n.startswith("swarmbox-") and n.endswith((".py", ".sh")) and n not in OTHERS)


def interpreter(path):
    with open(path) as f:
        first = f.readline()
    if "python" in first:
        return [sys.executable]
    return ["bash"] if "bash" in first else ["sh"]


def subcommands(name, help_text):
    """The subcommands a help lists: `  swarmbox-x SUB ...` lines (swarmbox-addon's list is `  SUB ...`)."""
    pattern = r"^  ([a-z][a-z-]*) " if name == "swarmbox-addon.sh" else r"^  %s ([a-z][a-z-]*)" % re.escape(name.rsplit(".", 1)[0])
    return sorted(set(re.findall(pattern, help_text, re.M)))


class Help(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.mkdtemp(prefix="swarmbox-test-clihelp-")
        self.addCleanup(shutil.rmtree, tmp, True)
        self.tmp = tmp
        self.env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": tmp, "LANG": "C.UTF-8",
               "XDG_CONFIG_HOME": os.path.join(tmp, "config"), "XDG_DATA_HOME": os.path.join(tmp, "data"),
               "XDG_STATE_HOME": os.path.join(tmp, "state"), "XDG_RUNTIME_DIR": os.path.join(tmp, "run"),
               "SB_RUN_DIR": os.path.join(tmp, "run"), "SWARMBOX_TEST_RUN_DIR": os.path.join(tmp, "run"),
               "SB_BUS_SOCKET": os.path.join(tmp, "run", "bus.sock"), "SWARMBOX_TEST_LIB": SCRIPTS}

    def run_all(self, items):
        def run(item):
            name, words = item
            path = os.path.join(SCRIPTS, name)
            r = subprocess.run(interpreter(path) + [path] + list(words), env=self.env, cwd=self.tmp, capture_output=True,
                               text=True, stdin=subprocess.DEVNULL, timeout=30)
            return name, words, r

        with concurrent.futures.ThreadPoolExecutor(max_workers=1 if os.environ.get("SWARMBOX_RUNNER_PARALLEL") else 8) as pool:
            return list(pool.map(run, items))

    def test_every_command_answers_help_and_an_unknown_option_alike(self):
        results = [(n, w[0], r) for n, w, r in self.run_all([(n, (w,)) for n in scripts() for w in WORDS])]
        self.assertGreaterEqual(len(results), 40)
        for name, word, r in results:
            base = name.rsplit(".", 1)[0]
            with self.subTest(cmd=name, word=word):
                if word != "--bogus":
                    self.assertEqual((r.returncode, r.stderr), (0, ""))
                    self.assertTrue(r.stdout.strip())
                elif name in JSON_ERRORS:
                    self.assertEqual(r.returncode, 2)
                    self.assertEqual(json.loads(r.stdout)["err"], "usage")
                else:
                    self.assertEqual((r.returncode, r.stdout), (64 if name in USAGE_64 else 2, ""))
                    self.assertIn("%s --help" % base, r.stderr)

    def test_every_subcommand_answers_help(self):
        tops = self.run_all([(n, ("--help",)) for n in WITH_SUBCOMMANDS])
        items = [(n, (sub, "--help")) for n, _, r in tops for sub in subcommands(n, r.stdout)]
        self.assertGreaterEqual(len(items), 40)
        for name, words, r in self.run_all(items):
            with self.subTest(cmd=name, sub=words[0]):
                self.assertEqual((r.returncode, r.stderr), (0, ""))
                self.assertIn(words[0], r.stdout)

    def test_no_plural_is_written_with_parentheses(self):
        files = [p for p in sorted(glob.glob(os.path.join(SCRIPTS, "*"))) if os.path.isfile(p)] + list(HOST_FILES)
        found = []
        for path in files:
            with open(path, encoding="utf-8", errors="replace") as f:
                for i, line in enumerate(f, 1):
                    found += ["%s:%d: %s" % (os.path.relpath(path, ROOT), i, m.group(0)) for m in PLURAL.finditer(line)]
        self.assertEqual(found, [])


if __name__ == "__main__":
    unittest.main()
