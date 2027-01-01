#!/usr/bin/env python3
"""The stack command, container/scripts/swarmbox-stack.py (docs/stacks-design.md, section 12), with fake nix, devenv and direnv.

Every test runs the real script in a mktemp tree, its main() in this process as its own process would run it (run_script; the
Usage tests run the real entry point as a child process): HOME and XDG_* there, /nix replaced by a folder (accepted as the
volume through SWARMBOX_STACK_ALLOW_EPHEMERAL or a fake mountinfo), the image's real pins and recipes. The fake programs record their
calls; the fake direnv keeps the allowed folders in a file and answers `status --json` like the real one (allowed 0, else 1). The real
install of Nix is covered by tests/slow/test_stack_real.py.

Run: python3 tests/fast/test_stack.py
"""
import contextlib
import hashlib
import importlib.util
import io
import json
import os
import re
import shutil
import sqlite3
import subprocess
import sys
import tarfile
import tempfile
import traceback
import types
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

SCRIPT = os.path.join(ROOT, "container", "scripts", "swarmbox-stack.py")
LIB = os.path.join(ROOT, "container", "stack")
TIMEOUT = 30
KNOWN = "jq ripgrep hello python3Packages.requests"


def _module():
    spec = importlib.util.spec_from_file_location("swarmbox_stack_versions", SCRIPT)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


MOD = _module()
CONFIG_VERSION = MOD.CONFIG_VERSION
with open(SCRIPT) as _f:
    CODE = compile(_f.read(), SCRIPT, "exec")


def run_script(args, cwd, env):
    """swarmbox-stack ARGS as its own process would run, in this one: a fresh module (it reads its paths from the environment when
    it is imported), that environment and folder, standard input from /dev/null, and what it writes (its children's output too)
    caught at the file descriptors. A child process per call cost about 40 ms each, 120 times."""
    saved_env, saved_cwd, saved_streams = dict(os.environ), os.getcwd(), (sys.stdout, sys.stderr)
    for stream in saved_streams:
        stream.flush()
    saved_fds = [os.dup(fd) for fd in (0, 1, 2)]
    files = [open(os.devnull, "rb"), tempfile.TemporaryFile(), tempfile.TemporaryFile()]
    try:
        os.environ.clear()
        os.environ.update(env)
        os.chdir(cwd)
        for fd, f in enumerate(files):
            os.dup2(f.fileno(), fd)
        sys.stdout, sys.stderr = (open(fd, "w", buffering=1, encoding="utf-8", closefd=False) for fd in (1, 2))
        mod = types.ModuleType("swarmbox_stack_run")
        mod.__file__ = SCRIPT
        try:
            exec(CODE, mod.__dict__)
            rc = mod.main(list(args))
        except SystemExit as e:
            rc = e.code if isinstance(e.code, int) else (0 if e.code is None else 1)
        except BaseException:   # noqa: BLE001 (an uncaught error ends a process with its traceback and 1)
            traceback.print_exc()
            rc = 1
        finally:
            sys.stdout.close()
            sys.stderr.close()
    finally:
        sys.stdout, sys.stderr = saved_streams
        for fd, saved in enumerate(saved_fds):
            os.dup2(saved, fd)
            os.close(saved)
        os.environ.clear()
        os.environ.update(saved_env)
        os.chdir(saved_cwd)
    out, err = (f.seek(0) or f.read().decode("utf-8", "replace") for f in files[1:])
    for f in files:
        f.close()
    return subprocess.CompletedProcess([SCRIPT, *args], rc, out, err)

FAKE_NIX = r'''#!/bin/bash
echo "nix $*" >> "$FAKE_LOG"
if [ "$1" = path-info ]; then echo '{"/nix/store/a-x": {"narSize": 1073741824}, "/nix/store/b-y": {"narSize": 536870912}}'; exit 0; fi
if [ "$1" = eval ]; then
    pkg=${3#*#}; pkg=${pkg%.name}
    for k in $FAKE_KNOWN; do [ "$k" = "$pkg" ] && { echo "$pkg-1.0"; exit 0; }; done
    echo "error: attribute '$pkg' missing" >&2; exit 1
fi
exit 0
'''

FAKE_DIRENV = r'''#!/bin/bash
echo "direnv $* (cwd $PWD) verbose=${SWARMBOX_STACK_VERBOSE:-}" >> "$FAKE_LOG"
allowed="$FAKE_STATE/allowed"; touch "$allowed"
case $1 in
  allow) grep -qxF "$2" "$allowed" || echo "$2" >> "$allowed" ;;
  deny) grep -vxF "$2" "$allowed" > "$allowed.tmp"; mv "$allowed.tmp" "$allowed" ;;
  status)
    d=$PWD; while [ -n "$d" ] && [ ! -e "$d/.envrc" ]; do d=${d%/*}; done
    if [ -z "$d" ]; then echo '{"state":{}}'; exit 0; fi
    if grep -qxF "$d" "$allowed"; then a=0; else a=1; fi
    printf '{"state":{"foundRC":{"path":"%s/.envrc","allowed":%d}}}\n' "$d" "$a" ;;
  exec) [ -n "${FAKE_BUILD_FAIL:-}" ] && { echo "build failed" >&2; exit 1; }; mkdir -p "$2/.devenv" && ln -sfn "$FAKE_STATE" "$2/.devenv/profile"
    [ -n "${FAKE_BUILD_SWALLOWED:-}" ] || export DEVENV_ROOT="$2"   # devenv's hook ends with 0 when a build fails, with nothing loaded
    shift 2; exec "$@" ;;
esac
exit 0
'''


def write(path, text, mode=None):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(text)
    if mode:
        os.chmod(path, mode)


def pins_hash(lib=LIB):
    with open(os.path.join(lib, "pins.conf"), "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)
        t = self.tmp
        self.home = os.path.join(t, "home")
        self.nix = os.path.join(t, "nix")
        self.profile = os.path.join(self.nix, "var", "swarmbox", "profile")
        self.log = os.path.join(t, "calls.log")
        self.state = os.path.join(t, "fake-state")
        self.proj = os.path.join(self.home, "proj")
        for d in (self.home, self.nix, self.state, self.proj):
            os.makedirs(d, exist_ok=True)
        open(self.log, "w").close()

    def set_up_fakes(self, marker=True):
        """A profile with fake programs and the marker of the current pins: what `setup` leaves behind."""
        write(os.path.join(self.profile, "bin", "nix"), FAKE_NIX, 0o755)
        write(os.path.join(self.profile, "bin", "direnv"), FAKE_DIRENV, 0o755)
        write(os.path.join(self.profile, "bin", "devenv"), '#!/bin/sh\necho "devenv $*" >> "$FAKE_LOG"\n', 0o755)
        write(os.path.join(self.profile, "share", "nix-direnv", "direnvrc"), "# nix-direnv\n")
        if marker:
            write(os.path.join(self.nix, "var", "swarmbox", "pins"), pins_hash() + "\n")
            write(os.path.join(self.nix, "var", "swarmbox", "config-version"), "%d\n" % CONFIG_VERSION)   # as setup leaves it

    def env(self, **extra):
        e = {"HOME": self.home, "XDG_CONFIG_HOME": os.path.join(self.home, ".config"), "XDG_CACHE_HOME": os.path.join(self.home, ".cache"),
             "XDG_DATA_HOME": os.path.join(self.home, ".local", "share"), "PATH": "/usr/bin:/bin", "LANG": "C.UTF-8",
             "SWARMBOX_STACK_LIB": LIB, "SWARMBOX_STACK_NIX_ROOT": self.nix, "SWARMBOX_STACK_ALLOW_EPHEMERAL": "1",
             "SWARMBOX_STACK_KVM": os.path.join(self.tmp, "no-kvm"), "SWARMBOX_STACK_HOOK": os.path.join(ROOT, "container", "config", "stack-env.sh"),
             "FAKE_LOG": self.log, "FAKE_STATE": self.state, "FAKE_KNOWN": KNOWN,
             "SWARMBOX_STACK_MIN_FREE_GB": "0"}   # the free space of this machine is not what a test checks
        e.update(extra)
        return {k: v for k, v in e.items() if v is not None}

    def stack(self, *args, cwd=None, **extra):
        return run_script(args, cwd or self.proj, self.env(**extra))

    def calls(self, prefix=""):
        with open(self.log) as f:
            return [l for l in f.read().splitlines() if l.startswith(prefix)]

    def read(self, *p):
        with open(os.path.join(*p)) as f:
            return f.read()

    def init(self, *args):
        self.set_up_fakes()
        r = self.stack("init", *args)
        self.assertEqual(r.returncode, 0, r.stderr)
        return r


class Usage(Base):
    def process(self, *args):   # the real entry point, as a child process
        return subprocess.run([sys.executable, SCRIPT] + list(args), cwd=self.proj, env=self.env(), capture_output=True, text=True,
                              timeout=TIMEOUT, stdin=subprocess.DEVNULL)

    def test_no_command_and_an_unknown_one_are_usage_errors(self):
        self.assertEqual(self.stack().returncode, 2)
        r = self.process("frobnicate")
        self.assertEqual(r.returncode, 2)
        self.assertIn("unknown command", r.stderr)

    def test_help_lists_every_command(self):
        r = self.stack("--help")
        self.assertEqual(r.returncode, 0)
        for c in ("setup", "init", "recipes", "add", "remove", "trust", "untrust", "build", "info", "doctor", "gc"):
            self.assertIn("swarmbox-stack " + c, r.stdout)


class Recipes(Base):
    def test_every_recipe_folder_is_listed_with_its_description(self):
        out = self.stack("recipes").stdout
        for name in ("empty", "flutter"):
            self.assertRegex(out, r"(?m)^%s\s+\S" % name)
        self.assertIn("Flutter 3.50", out)

    def test_every_recipe_has_the_managed_block_and_its_inputs(self):
        for name in os.listdir(os.path.join(LIB, "recipes")):
            nix = self.read(LIB, "recipes", name, "devenv.nix")
            self.assertTrue(nix.startswith("# recipe:"), name)
            self.assertEqual(nix.count("# swarmbox-stack: packages"), 1, name)
            self.assertEqual(nix.count("# swarmbox-stack: end"), 1, name)
            self.assertIn("nixpkgs:\n    url: github:cachix/devenv-nixpkgs/rolling", self.read(LIB, "recipes", name, "devenv.yaml"), name)


class Init(Base):
    def test_init_writes_the_project_files_trusts_and_builds(self):
        r = self.init("flutter")
        for f in ("devenv.nix", "devenv.yaml", ".envrc", ".gitignore", "AGENTS.md"):
            self.assertTrue(os.path.exists(os.path.join(self.proj, f)), f)
        self.assertEqual(self.read(self.proj, "devenv.nix"), self.read(LIB, "recipes", "flutter", "devenv.nix"))
        self.assertIn("use devenv", self.read(self.proj, ".envrc"))
        self.assertIn(".devenv/", self.read(self.proj, ".gitignore"))
        self.assertIn("local.properties", self.read(self.proj, ".gitignore").splitlines(), "the recipe's own machine files")
        self.assertIn(".android/", self.read(self.proj, ".gitignore").splitlines(), "adb's private key must never be committed")
        agents = self.read(self.proj, "AGENTS.md")
        self.assertIn("## Environment (SwarmBox stack)", agents)
        self.assertIn("flutter build apk --debug", agents, "the recipe's own hints are added")
        self.assertIn("direnv allow %s" % self.proj, "\n".join(self.calls("direnv allow")))
        self.assertTrue(self.calls("direnv exec %s " % self.proj), "init builds the environment")
        self.assertIn("ready", r.stderr)

    def test_the_envrc_is_quiet_and_only_the_build_asks_for_the_progress(self):
        self.init()
        envrc = self.read(self.proj, ".envrc")
        self.assertIn("use devenv --quiet", envrc)
        self.assertIn('if [ -n "${SWARMBOX_STACK_VERBOSE:-}" ]; then use devenv\n', envrc)
        self.assertIn("grep -vE '^[\u2022\u2713] Running '", envrc, "only the task progress lines are dropped")
        self.assertTrue(self.calls("direnv exec %s " % self.proj)[0].endswith("verbose=1"))

    def test_the_flutter_recipe_sends_no_telemetry(self):
        nix = self.read(LIB, "recipes", "flutter", "devenv.nix")
        self.assertIn('env.FLUTTER_SUPPRESS_ANALYTICS = "true";', nix)
        self.assertIn("dart --disable-analytics", nix)
        self.assertIn("^reporting=0", nix, "the opt-out is written once, not at every load")

    def test_the_default_recipe_is_empty_and_a_folder_may_be_named(self):
        other = os.path.join(self.home, "other")
        os.makedirs(other)
        self.set_up_fakes()
        self.assertEqual(self.stack("init", other, "--no-build").returncode, 0)
        self.assertIn("# recipe: an empty environment", self.read(other, "devenv.nix"))
        self.assertFalse(self.calls("direnv exec"), "--no-build builds nothing")

    def test_an_existing_environment_is_never_overwritten(self):
        write(os.path.join(self.proj, "devenv.nix"), "{ mine }\n")
        self.set_up_fakes()
        r = self.stack("init", "flutter")
        self.assertEqual(r.returncode, 1)
        self.assertEqual(self.read(self.proj, "devenv.nix"), "{ mine }\n")
        self.assertFalse(os.path.exists(os.path.join(self.proj, ".envrc")))

    def test_an_unknown_recipe_is_a_usage_error(self):
        self.set_up_fakes()
        r = self.stack("init", "cobol")
        self.assertEqual(r.returncode, 2)
        self.assertIn("unknown recipe", r.stderr)

    def test_an_existing_agents_file_keeps_its_text_and_gets_one_section(self):
        write(os.path.join(self.proj, "AGENTS.md"), "# My project\n\nRules of the house.\n")
        write(os.path.join(self.proj, ".gitignore"), "node_modules/\n")
        self.init("flutter")
        agents = self.read(self.proj, "AGENTS.md")
        self.assertTrue(agents.startswith("# My project\n\nRules of the house.\n"))
        self.assertEqual(agents.count("## Environment (SwarmBox stack)"), 1)
        self.assertTrue(self.read(self.proj, ".gitignore").startswith("node_modules/\n"))

    def test_a_failed_build_is_reported(self):
        self.set_up_fakes()
        r = self.stack("init", FAKE_BUILD_FAIL="1")
        self.assertEqual(r.returncode, 1)
        self.assertIn("did not build", r.stderr)

    def test_a_failed_build_that_devenv_ends_with_0_is_reported_from_inside_another_project_too(self):
        self.set_up_fakes()
        r = self.stack("init", FAKE_BUILD_SWALLOWED="1", DEVENV_ROOT="/another/project")
        self.assertEqual(r.returncode, 1, r.stderr)
        self.assertIn("did not build", r.stderr)
        self.assertNotIn("swarmbox-stack: ready", r.stderr)

    def test_an_envrc_without_devenv_is_judged_by_direnv_alone(self):
        self.set_up_fakes()
        write(os.path.join(self.proj, ".envrc"), "# not: use devenv\nuse flake\n")
        r = self.stack("trust", FAKE_BUILD_SWALLOWED="1")
        self.assertEqual(r.returncode, 0, r.stderr)


class AddRemove(Base):
    def block(self):
        text = self.read(self.proj, "devenv.nix")
        return text[text.index("# swarmbox-stack: packages"):text.index("# swarmbox-stack: end")]

    def test_add_checks_each_name_then_writes_the_block_and_rebuilds(self):
        self.init()
        r = self.stack("add", "jq", "python3Packages.requests")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("pkgs.jq", self.block())
        self.assertIn("pkgs.python3Packages.requests", self.block())
        self.assertEqual(len(self.calls("nix eval")), 2)
        self.assertEqual(len(self.calls("direnv exec")), 2, "init built once, add once more")

    def test_an_unknown_package_changes_nothing(self):
        self.init()
        before = self.read(self.proj, "devenv.nix")
        r = self.stack("add", "jq", "no-such-thing")
        self.assertEqual(r.returncode, 1)
        self.assertIn("not a nixpkgs package: no-such-thing", r.stderr)
        self.assertEqual(self.read(self.proj, "devenv.nix"), before)

    def test_add_twice_is_a_no_op_and_remove_takes_it_out(self):
        self.init()
        self.stack("add", "jq", "--no-build")
        self.assertEqual(self.stack("add", "jq").returncode, 0)
        self.assertEqual(self.block().count("pkgs.jq"), 1)
        self.assertEqual(self.stack("remove", "jq", "--no-build").returncode, 0)
        self.assertNotIn("pkgs.jq", self.block())
        r = self.stack("remove", "jq")
        self.assertEqual(r.returncode, 1)
        self.assertIn("not in the managed block", r.stderr)

    def test_add_works_from_a_subfolder_and_keeps_the_rest_of_the_file(self):
        self.init("flutter")
        sub = os.path.join(self.proj, "cmd", "app")
        os.makedirs(sub)
        self.assertEqual(self.stack("add", "ripgrep", "--no-build", cwd=sub).returncode, 0)
        text = self.read(self.proj, "devenv.nix")
        self.assertIn("pkgs.ripgrep", text)
        self.assertIn("flutter.package = unstable.flutterPackages.v3_50;", text)

    def test_a_file_without_the_block_is_refused(self):
        self.init()
        write(os.path.join(self.proj, "devenv.nix"), "{ pkgs, ... }: { packages = [ pkgs.jq ]; }\n")
        r = self.stack("add", "ripgrep")
        self.assertEqual(r.returncode, 1)
        self.assertIn("no managed block", r.stderr)

    def test_bad_names_are_usage_errors(self):
        self.init()
        for bad in ("rm -rf", "a;b", "../x", "pkgs.$(id)"):
            self.assertEqual(self.stack("add", bad).returncode, 2, bad)


class Trust(Base):
    def test_a_cloned_project_is_untrusted_until_trust(self):
        self.set_up_fakes()
        write(os.path.join(self.proj, ".envrc"), "use devenv\n")
        write(os.path.join(self.proj, "devenv.nix"), "{ }\n")
        r = self.stack("build")
        self.assertEqual(r.returncode, 1)
        self.assertIn("is not trusted", r.stderr)
        self.assertEqual(self.stack("trust").returncode, 0)
        self.assertTrue(self.calls("direnv exec"), "trust builds")

    def test_untrust_denies_and_clears_the_hook_cache(self):
        self.init()
        cache = os.path.join(self.home, ".cache", "swarmbox", "stack-env")
        write(os.path.join(cache, "x.sh"), "export X=1\n")
        self.assertEqual(self.stack("untrust").returncode, 0)
        self.assertTrue(self.calls("direnv deny %s" % self.proj))
        self.assertFalse(os.path.exists(cache))
        self.assertEqual(self.stack("build").returncode, 1)

    def test_trust_outside_a_project_explains(self):
        self.set_up_fakes()
        r = self.stack("trust")
        self.assertEqual(r.returncode, 1)
        self.assertIn("no project environment here", r.stderr)


class Info(Base):
    def test_info_json_says_what_the_project_declares(self):
        self.init("flutter")
        self.stack("add", "jq", "--no-build")
        info = json.loads(self.stack("info", "--json").stdout)
        self.assertEqual(info["project"], self.proj)
        self.assertTrue(info["android"])
        self.assertEqual(info["packages"], ["jq"])
        self.assertTrue(info["trusted"])
        self.assertTrue(info["built"])
        self.assertIn("Flutter 3.50", info["recipe"])

    def test_info_names_the_languages(self):
        self.init()
        with open(os.path.join(self.proj, "devenv.nix"), "a") as f:
            f.write("# a language turned on by hand\n{ languages.python.enable = true; }\n")
        self.assertIn("python", json.loads(self.stack("info", "--json").stdout)["languages"])


class Doctor(Base):
    HOOK = os.path.join(ROOT, "container", "config", "stack-env.sh")

    def doctor(self, **extra):
        r = self.stack("doctor", "--json", **extra)
        out = json.loads(r.stdout)
        return r, out, {c["check"]: c for c in out["checks"]}

    def configured(self):
        self.set_up_fakes()
        write(os.path.join(self.home, ".config", "direnv", "lib", "swarmbox-nix-direnv.sh"), "")

    def test_a_box_where_stacks_were_never_used_is_not_broken(self):
        r, out, by = self.doctor()
        self.assertEqual(r.returncode, 0, "nothing is wrong before the first use")
        self.assertEqual(out["state"], "not-set-up")
        self.assertFalse([c for c in out["checks"] if c["status"] == "fail"])
        self.assertEqual(by["set up"]["status"], "info")
        self.assertIn("swarmbox stack init", by["set up"]["fix"])
        for after in ("agent hook active", "direnv configured", "this project trusted"):
            self.assertNotIn(after, by, "a check that needs the setup is not run before it")
        text = self.stack("doctor").stdout
        self.assertNotIn("fail", text.split())
        self.assertIn("nothing is wrong", text)

    def test_a_set_up_box_is_ready_and_kvm_is_only_information(self):
        self.configured()
        r, out, by = self.doctor(BASH_ENV=self.HOOK)
        self.assertEqual(r.returncode, 0)
        self.assertEqual(out["state"], "ready", [c for c in out["checks"] if c["status"] != "ok"])
        self.assertEqual(by["kvm (Android emulator)"]["status"], "info")
        self.assertIn("stacks are ready", self.stack("doctor", BASH_ENV=self.HOOK).stdout)

    @unittest.skipIf(os.geteuid() == 0, "root opens any file")
    def test_kvm_the_box_can_open_is_ok_and_one_it_cannot_is_a_warning(self):
        self.configured()
        kvm = os.path.join(self.tmp, "kvm")
        open(kvm, "w").close()
        r, out, by = self.doctor(BASH_ENV=self.HOOK, SWARMBOX_STACK_KVM=kvm)
        self.assertEqual(by["kvm (Android emulator)"]["status"], "ok")
        os.chmod(kvm, 0)   # what the box sees when the host's kvm group was not kept
        r, out, by = self.doctor(BASH_ENV=self.HOOK, SWARMBOX_STACK_KVM=kvm)
        self.assertEqual(by["kvm (Android emulator)"]["status"], "warn")
        self.assertIn("crun", by["kvm (Android emulator)"]["fix"])

    def test_a_shell_opened_before_the_setup_is_a_warning_with_the_way_out(self):
        self.configured()
        r, out, by = self.doctor(BASH_ENV=None)
        self.assertEqual(r.returncode, 0, "the box works; only this shell lacks the hook")
        self.assertEqual(by["agent hook active"]["status"], "warn")
        self.assertIn("exec bash", by["agent hook active"]["fix"])

    def test_a_missing_direnv_link_after_the_setup_is_a_problem(self):
        self.set_up_fakes()
        r, out, by = self.doctor(BASH_ENV=self.HOOK)
        self.assertEqual(r.returncode, 1)
        self.assertEqual(out["state"], "problems")
        self.assertEqual(by["direnv configured"]["status"], "fail")
        self.assertIn("setup --force", by["direnv configured"]["fix"])

    def test_too_little_free_space_fails_with_the_fix(self):
        self.configured()
        r, out, by = self.doctor(BASH_ENV=self.HOOK, SWARMBOX_STACK_MIN_FREE_GB="1000000")
        self.assertEqual(r.returncode, 1)
        self.assertEqual(by["disk"]["status"], "fail")
        self.assertIn("swarmbox stack gc", by["disk"]["fix"])

    def test_a_box_without_the_volume_fails_with_the_fix(self):
        mi = os.path.join(self.tmp, "mountinfo")
        write(mi, "22 1 0:21 / / rw - overlay overlay rw\n")
        r, out, by = self.doctor(SWARMBOX_STACK_ALLOW_EPHEMERAL=None, SWARMBOX_STACK_MOUNTINFO=mi)
        self.assertEqual(r.returncode, 1)
        self.assertEqual(by["/nix is a volume"]["status"], "fail")
        self.assertIn("swarmbox reset", by["/nix is a volume"]["fix"])


class Setup(Base):
    def test_setup_refuses_a_nix_folder_that_is_not_a_volume(self):
        mi = os.path.join(self.tmp, "mountinfo")
        write(mi, "22 1 0:21 / / rw - overlay overlay rw\n")
        r = self.stack("setup", SWARMBOX_STACK_ALLOW_EPHEMERAL=None, SWARMBOX_STACK_MOUNTINFO=mi)
        self.assertEqual(r.returncode, 3)
        self.assertIn("not a volume", r.stderr)

    def test_the_volume_is_recognised_from_mountinfo(self):
        mi = os.path.join(self.tmp, "mountinfo")
        write(mi, "22 1 0:21 / / rw - overlay overlay rw\n90 22 0:50 / %s rw,relatime - overlay overlay rw\n" % self.nix)
        self.set_up_fakes()
        r = self.stack("setup", SWARMBOX_STACK_ALLOW_EPHEMERAL=None, SWARMBOX_STACK_MOUNTINFO=mi)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("already set up", r.stderr)

    def test_a_missing_nix_folder_says_how_to_get_the_volume(self):
        r = self.stack("setup", SWARMBOX_STACK_NIX_ROOT=os.path.join(self.tmp, "absent"))
        self.assertEqual(r.returncode, 3)
        self.assertIn("swarmbox reset", r.stderr)

    def test_a_changed_pin_means_not_set_up(self):
        self.set_up_fakes(marker=False)
        write(os.path.join(self.nix, "var", "swarmbox", "pins"), "0" * 64 + "\n")
        r = self.stack("doctor", "--json")
        self.assertEqual(json.loads(r.stdout)["state"], "not-set-up", "a new pin is installed again on first use")

    def test_a_download_with_the_wrong_checksum_installs_nothing(self):
        lib = os.path.join(self.tmp, "lib")
        shutil.copytree(LIB, lib)
        archive = os.path.join(self.tmp, "nix-fake.tar.xz")
        with tarfile.open(archive, "w:xz") as t:
            data = b"#!/bin/sh\necho SHOULD-NOT-RUN > \"$HOME/../ran\"\n"
            info = tarfile.TarInfo("nix-0.0-x86_64-linux/install")
            info.size, info.mode = len(data), 0o755
            t.addfile(info, io.BytesIO(data))
        pins = self.read(lib, "pins.conf")
        for a in ("amd64", "arm64"):
            pins = "\n".join("NIX_URL_%s=file://%s" % (a, archive) if l.startswith("NIX_URL_%s=" % a) else l for l in pins.split("\n"))
        write(os.path.join(lib, "pins.conf"), pins)
        r = self.stack("setup", SWARMBOX_STACK_LIB=lib)
        self.assertEqual(r.returncode, 1)
        self.assertIn("checksum mismatch", r.stderr)
        self.assertIn("Nothing was installed", r.stderr)
        self.assertFalse(os.path.exists(os.path.join(self.tmp, "ran")))
        self.assertFalse(os.path.exists(self.profile))


NIX_SCHEMA = """
create table ValidPaths (id integer primary key autoincrement not null, path text unique not null, hash text not null,
    registrationTime integer not null, deriver text, narSize integer, ultimate integer, sigs text, ca text);
create table Refs (referrer integer not null, reference integer not null, primary key (referrer, reference),
    foreign key (referrer) references ValidPaths(id) on delete cascade, foreign key (reference) references ValidPaths(id) on delete restrict);
create trigger DeleteSelfRefs before delete on ValidPaths begin delete from Refs where referrer = old.id and reference = old.id; end;
"""   # the tables of Nix 2.35 a repair touches, word for word

# The nix a repair installs: `profile add` makes the profile (the programs from the fakes, or the global one unless there is no network)
REPAIR_NIX = r'''#!/bin/bash
echo "nix $*" >> "$FAKE_LOG"
case "$1 $2" in
  "path-info "*) exit 1 ;;
  "profile list") echo "$FAKE_ELEMENTS" ;;
  "profile add")
    case $4 in
      */global) [ -z "${FAKE_OFFLINE:-}" ] || exit 1; mkdir -p "$4-tree"; ln -sfn "$4-tree" "$4-1-link"; ln -sfn global-1-link "$4" ;;
      *) mkdir -p "$4-tree/bin"; ln -sfn "$4-tree" "$4-1-link"; ln -sfn profile-1-link "$4"; cp "$0" "$4/bin/nix"; printf '#!/bin/sh\n' > "$4/bin/devenv"; cp "$4/bin/devenv" "$4/bin/direnv"; chmod +x "$4"/bin/* ;;
    esac ;;
esac
exit 0
'''


class Repair(Base):
    """A store some of whose files were deleted by hand, with Nix's database still saying they are there."""

    def setUp(self):
        super().setUp()
        self.set_up_fakes()
        self.db = os.path.join(self.nix, "var", "nix", "db", "db.sqlite")
        self.sb = os.path.join(self.nix, "var", "swarmbox")
        os.rename(self.profile, self.profile + "-before")
        os.symlink("profile-before", self.profile)   # a link, as Nix has it
        os.makedirs(os.path.dirname(self.db))
        os.makedirs(os.path.join(self.nix, "store"))
        with contextlib.closing(sqlite3.connect(self.db)) as db:
            db.executescript(NIX_SCHEMA)

    def path(self, name):
        return os.path.join(self.nix, "store", name)

    def register(self, name, refs=(), size=1000, disk="full"):
        """A path of the database, and on the disk: full, an empty folder, or gone."""
        if disk != "gone":
            os.makedirs(self.path(name))
        if disk == "full":
            write(os.path.join(self.path(name), "f"), "x")
        with contextlib.closing(sqlite3.connect(self.db)) as db, db:
            db.execute("insert into ValidPaths (path, hash, registrationTime, narSize) values (?, 'h', 1, ?)", (self.path(name), size))
            for r in (name, *refs):   # a path may refer to itself
                db.execute("insert into Refs select a.id, b.id from ValidPaths a, ValidPaths b where a.path = ? and b.path = ?",
                           (self.path(name), self.path(r)))

    def valid(self):
        with contextlib.closing(sqlite3.connect(self.db)) as db:
            return sorted(os.path.basename(p) for p, in db.execute("select path from ValidPaths"))

    def damage(self):
        self.register("whole")
        self.register("empty-on-purpose", size=96, disk="empty")
        self.register("gone", disk="gone")
        self.register("emptied", disk="empty")
        self.register("user", refs=["gone", "whole"])
        self.register("user-of-user", refs=["user"])

    def setup_(self, **extra):
        """`setup` with a release whose installer leaves REPAIR_NIX; one global package, known by the profile."""
        lib = os.path.join(self.tmp, "lib")
        if not os.path.exists(lib):
            shutil.copytree(LIB, lib)
            archive = os.path.join(self.tmp, "nix-fake.tar.xz")
            script = "#!/bin/sh\nmkdir -p \"$HOME/.nix-profile/bin\"\ncat > \"$HOME/.nix-profile/bin/nix\" <<'END'\n%sEND\nchmod +x \"$HOME/.nix-profile/bin/nix\"\n" % REPAIR_NIX
            with tarfile.open(archive, "w:xz") as t:
                info = tarfile.TarInfo("nix-0.0/install")
                info.size, info.mode = len(script.encode()), 0o755
                t.addfile(info, io.BytesIO(script.encode()))
            with open(archive, "rb") as f:
                digest = hashlib.sha256(f.read()).hexdigest()
            pins = re.sub(r"(?m)^(NIX_URL_\w+)=.*$", r"\1=file://" + archive, self.read(lib, "pins.conf"))
            write(os.path.join(lib, "pins.conf"), re.sub(r"(?m)^(NIX_SHA256_\w+)=.*$", r"\1=" + digest, pins))
            write(os.path.join(self.sb, "pins"), pins_hash(lib) + "\n")
        elements = {"elements": {"jq": {"attrPath": "legacyPackages.x86_64-linux.jq", "originalUrl": "github:NixOS/nixpkgs/" + "1" * 40}}}
        return self.stack("setup", SWARMBOX_STACK_LIB=lib, FAKE_ELEMENTS=json.dumps(elements), **extra)

    def global_profile(self):
        os.makedirs(os.path.join(self.tmp, "old-global"))
        os.symlink(os.path.join(self.tmp, "old-global"), os.path.join(self.sb, "global-4-link"))
        os.symlink("global-4-link", os.path.join(self.sb, "global"))

    def test_doctor_fails_with_the_fix_whatever_the_pins_say(self):
        self.damage()
        write(os.path.join(self.sb, "pins"), "0" * 64 + "\n")   # an update changed them: it said "not set up yet", and passed
        r = self.stack("doctor", "--json")
        out = json.loads(r.stdout)
        self.assertEqual((r.returncode, out["state"]), (1, "problems"))
        [bad] = [c for c in out["checks"] if c["status"] == "fail"]
        self.assertIn("2 paths of the store are gone", bad["detail"])
        self.assertIn("swarmbox stack setup", bad["fix"])

    def test_doctor_tells_a_nix_that_does_not_start(self):
        write(os.path.join(self.profile, "bin", "nix"), "#!/bin/sh\necho 'nix: libnix.so: cannot open' >&2\nexit 127\n", 0o755)
        out = json.loads(self.stack("doctor", "--json").stdout)
        self.assertEqual(out["state"], "problems")
        self.assertIn("libnix.so", " ".join(c["detail"] for c in out["checks"] if c["status"] == "fail"))

    def test_setup_forgets_what_is_gone_and_brings_the_packages_and_projects_back(self):
        self.damage()
        self.global_profile()
        write(os.path.join(self.proj, ".envrc"), "use devenv\n")
        write(os.path.join(self.home, ".local", "share", "direnv", "allow", "h"), os.path.join(self.proj, ".envrc") + "\n")
        cache = os.path.join(self.proj, ".devenv", "nix-eval-cache.db")
        write(cache, "x")
        r = self.setup_()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.valid(), ["empty-on-purpose", "whole"], "what is gone, and what refers to it, is not valid any more")
        self.assertFalse(os.path.exists(self.path("emptied")), "an emptied folder would pass for an installed path")
        self.assertTrue(os.path.exists(os.path.join(self.path("user"), "f")), "no file of the store is deleted")
        self.assertEqual(self.calls("nix profile add --profile %s/global " % self.sb), ["nix profile add --profile %s/global github:NixOS/nixpkgs/%s#jq" % (self.sb, "1" * 40)])
        self.assertFalse(os.path.exists(cache), "what devenv evaluated names paths that are gone")
        self.assertIn("already set up", self.setup_().stderr)

    def test_a_repair_cut_short_keeps_the_list_of_packages_and_goes_on_the_next_time(self):
        self.damage()
        self.global_profile()
        r = self.setup_(FAKE_OFFLINE="1")
        self.assertEqual(r.returncode, 1)
        self.assertIn("could not install again: jq", r.stderr)
        self.assertEqual(os.readlink(os.path.join(self.sb, "global")), "global-4-link")
        self.assertEqual(json.loads(self.stack("doctor", "--json").stdout)["state"], "problems")
        self.assertEqual(self.setup_().returncode, 0)
        self.assertEqual(os.readlink(os.path.join(self.sb, "global")), "global-1-link")


class Unpack(unittest.TestCase):
    """The archive check, called in-process."""

    @classmethod
    def setUpClass(cls):
        spec = importlib.util.spec_from_file_location("swarmbox_stack_mod", SCRIPT)
        cls.mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(cls.mod)

    def archive(self, name, link=None):
        tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, tmp, ignore_errors=True)
        path = os.path.join(tmp, "a.tar.xz")
        with tarfile.open(path, "w:xz") as t:
            info = tarfile.TarInfo(name)
            if link:
                info.type, info.linkname = tarfile.SYMTYPE, link
                t.addfile(info)
            else:
                info.size = 1
                t.addfile(info, io.BytesIO(b"x"))
        out = os.path.join(tmp, "out")
        os.makedirs(out)
        return path, out

    def test_a_member_outside_the_folder_is_refused(self):
        for name in ("../evil", "/etc/evil", "nix/../../evil"):
            path, out = self.archive(name)
            with self.assertRaises(self.mod.Fail):
                self.mod.safe_extract(path, out)

    def test_a_link_out_of_the_store_is_refused_and_a_store_link_is_fine(self):
        path, out = self.archive("nix-x/bin/sh", link="/bin/sh")
        with self.assertRaises(self.mod.Fail):
            self.mod.safe_extract(path, out)
        path, out = self.archive("nix-x/bin/nix", link="/nix/store/abc-nix/bin/nix")
        self.mod.safe_extract(path, out)


class Versions(Base):
    """What swarmbox-stack writes carries a version: the box's own files are refreshed by the first command of a newer one; a
    project's .envrc (in git) is reported and replaced only by `upgrade`, and only when it is exactly an older template."""

    def test_the_first_command_of_a_newer_version_refreshes_the_box_files_once(self):
        self.set_up_fakes()
        os.unlink(os.path.join(self.nix, "var", "swarmbox", "config-version"))     # a box set up by an older swarmbox-stack
        toml = os.path.join(self.home, ".config", "direnv", "direnv.toml")
        write(toml, MOD.DIRENV_TOML_MARK + " old\n[global]\nwarn_timeout = \"30m\"\n")
        r = self.stack("recipes")
        self.assertIn("updated the box's stack configuration (v1 -> v%d)" % CONFIG_VERSION, r.stderr)
        self.assertIn('warn_timeout = "20s"', self.read(toml))
        self.assertTrue(os.path.islink(os.path.join(self.home, ".config", "direnv", "lib", "swarmbox-nix-direnv.sh")))
        self.assertNotIn("updated", self.stack("recipes").stderr, "once only")
        self.assertFalse(self.calls("nix"), "no reinstall: nothing but files")

    def test_a_box_that_is_not_set_up_has_nothing_to_refresh(self):
        self.assertNotIn("updated", self.stack("recipes").stderr)
        self.assertFalse(os.path.exists(os.path.join(self.home, ".config", "direnv")))

    def test_init_writes_the_current_stamped_envrc(self):
        self.init()
        text = self.read(self.proj, ".envrc")
        self.assertIn("# swarmbox-stack envrc v%d" % MOD.ENVRC_VERSION, text)
        self.assertEqual(json.loads(self.stack("info", "--json").stdout)["envrc"], "current")

    def test_an_older_template_is_reported_and_upgrade_replaces_it_keeping_the_trust(self):
        self.init()
        write(os.path.join(self.proj, ".envrc"), MOD.ENVRC_OLD[1])
        by = {c["check"]: c for c in json.loads(self.stack("doctor", "--json").stdout)["checks"]}
        self.assertEqual(by[".envrc current"]["status"], "warn")
        self.assertIn("swarmbox stack upgrade", by[".envrc current"]["fix"])
        open(self.log, "w").close()
        r = self.stack("upgrade")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("v1 -> v%d" % MOD.ENVRC_VERSION, r.stderr)
        self.assertEqual(self.read(self.proj, ".envrc"), MOD.ENVRC)
        self.assertTrue(self.calls("direnv allow %s" % self.proj), "it was trusted, it stays trusted")
        self.assertIn("is current", self.stack("upgrade").stderr)

    def test_an_envrc_edited_by_hand_is_never_touched(self):
        self.init()
        mine = MOD.ENVRC_OLD[2] + "export MINE=1\n"
        write(os.path.join(self.proj, ".envrc"), mine)
        r = self.stack("upgrade")
        self.assertEqual(r.returncode, 1)
        self.assertIn("edited by hand", r.stderr)
        self.assertEqual(self.read(self.proj, ".envrc"), mine)
        self.assertEqual(json.loads(self.stack("info", "--json").stdout)["envrc"], "custom")


class Status(Base):
    """The one JSON of Settings > Stacks: doctor's state, the programs, the store from Nix's database, the known projects."""

    def status(self, **extra):
        r = self.stack("status", "--json", **extra)
        self.assertEqual(r.returncode, 0, r.stderr)
        return json.loads(r.stdout)

    def test_before_the_setup_it_says_so_and_lists_nothing(self):
        out = self.status()
        self.assertEqual(out["state"], "not-set-up")
        self.assertEqual(out["projects"], [])
        self.assertEqual(out["nix"], "2.35.6")

    def test_a_set_up_box_reports_the_store_and_every_project_direnv_was_told_about(self):
        self.init("flutter")
        allow = os.path.join(self.home, ".local", "share", "direnv", "allow")
        write(os.path.join(allow, "h1"), os.path.join(self.proj, ".envrc") + "\n")
        write(os.path.join(allow, "h2"), os.path.join(self.home, "gone", ".envrc") + "\n")   # a project deleted since: left out
        write(os.path.join(self.home, ".config", "direnv", "lib", "swarmbox-nix-direnv.sh"), "")
        out = self.status(BASH_ENV=os.path.join(ROOT, "container", "config", "stack-env.sh"))
        self.assertEqual(out["state"], "ready")
        self.assertEqual(out["store"]["used"], 1610612736, "the sum of the paths' sizes, from Nix's database")
        self.assertEqual([p["path"] for p in out["projects"]], [self.proj])
        self.assertTrue(out["projects"][0]["trusted"])
        self.assertTrue(out["projects"][0]["built"])
        self.assertIn("Flutter 3.50", out["projects"][0]["recipe"])
        self.assertEqual(out["projects"][0]["envrc"], "current")

    def test_a_project_is_named_by_its_repository_part_and_worktree(self):
        genv = dict(os.environ, GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_SYSTEM="/dev/null", GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@x",
                    GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@x")
        git = lambda cwd, *a: subprocess.run(["git", "-c", "gc.auto=0", "-c", "maintenance.auto=0", *a], cwd=cwd, env=genv, check=True, capture_output=True)
        repo = os.path.join(self.home, "shop")
        write(os.path.join(repo, "mobile", ".envrc"), MOD.ENVRC)
        git(repo, "init", "-q", "--template=", "-b", "main")
        git(repo, "add", "-A")
        git(repo, "commit", "-q", "-m", "x")
        wt = os.path.join(self.home, "wts", "sb-wt-1234")
        git(repo, "worktree", "add", "-q", "-b", "sb/wt-1234", wt)
        self.set_up_fakes()
        allow = os.path.join(self.home, ".local", "share", "direnv", "allow")
        write(os.path.join(allow, "a"), os.path.join(repo, "mobile", ".envrc") + "\n")
        write(os.path.join(allow, "b"), os.path.join(wt, "mobile", ".envrc") + "\n")
        by = {p["path"]: p for p in self.status()["projects"]}
        main_p, wt_p = by[os.path.join(repo, "mobile")], by[os.path.join(wt, "mobile")]
        self.assertEqual((main_p["repo"], main_p["part"], main_p["branch"], main_p["worktree"]), ("shop", "mobile", "main", None))
        self.assertEqual((wt_p["repo"], wt_p["part"], wt_p["branch"], wt_p["worktree"]), ("shop", "mobile", "sb/wt-1234", "sb-wt-1234"))

    def test_a_folder_given_after_json_is_listed_even_when_nobody_trusted_it(self):
        self.set_up_fakes()
        clone = os.path.join(self.home, "clone")
        write(os.path.join(clone, ".envrc"), "use devenv\n")
        out = self.stack("status", "--json", clone, "/nonexistent", "relative/dir")
        projects = json.loads(out.stdout)["projects"]
        self.assertEqual([p["path"] for p in projects], [os.path.realpath(clone)])
        self.assertFalse(projects[0]["trusted"])

    def test_it_takes_only_json(self):
        self.assertEqual(self.stack("status").returncode, 2)


class Adopt(Base):
    """A new worktree: its projects are trusted when they are trusted in the source checkout with the same environment files."""

    GENV = {"GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_SYSTEM": "/dev/null", "GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@x",
            "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@x"}

    def git(self, cwd, *args):
        subprocess.run(["git", "-c", "gc.auto=0", "-c", "maintenance.auto=0", *args], cwd=cwd, env=dict(os.environ, **self.GENV),
                       check=True, capture_output=True)

    def setUp(self):
        super().setUp()
        self.set_up_fakes()
        self.src = os.path.join(self.home, "repo")
        for part in ("mobile", "site"):
            write(os.path.join(self.src, part, ".envrc"), "use devenv\n")
            write(os.path.join(self.src, part, "devenv.nix"), "{ %s }\n" % part)
        self.git(self.src, "init", "-q", "--template=", "-b", "main")
        self.git(self.src, "add", "-A")
        self.git(self.src, "commit", "-q", "-m", "x")
        self.dst = os.path.join(self.home, "wt")
        self.git(self.src, "worktree", "add", "-q", "-b", "wt", self.dst)
        with open(os.path.join(self.state, "allowed"), "w") as f:       # the fake direnv's allow list: mobile only
            f.write(os.path.join(self.src, "mobile") + "\n")

    def adopt(self):
        r = self.stack("adopt", self.src, self.dst)
        self.assertEqual(r.returncode, 0, r.stderr)
        return {p["project"]: p for p in json.loads(r.stdout)["projects"]}

    def test_a_trusted_project_with_the_same_files_is_trusted_and_the_others_say_why(self):
        got = self.adopt()
        self.assertTrue(got["mobile"]["trusted"])
        self.assertIn("direnv allow %s" % os.path.join(self.dst, "mobile"), "\n".join(self.calls("direnv allow")))
        self.assertFalse(got["site"]["trusted"])
        self.assertIn("not trusted", got["site"]["reason"])

    def test_a_project_changed_in_the_branch_stays_untrusted(self):
        write(os.path.join(self.dst, "mobile", "devenv.nix"), "{ changed }\n")
        got = self.adopt()
        self.assertFalse(got["mobile"]["trusted"])
        self.assertIn("differ", got["mobile"]["reason"])
        self.assertFalse(self.calls("direnv allow"))

    def test_a_project_new_in_the_branch_stays_untrusted(self):
        write(os.path.join(self.dst, "api", ".envrc"), "use devenv\n")
        self.git(self.dst, "add", "-A")
        self.git(self.dst, "commit", "-q", "-m", "api")
        self.assertIn("new in this branch", self.adopt()["api"]["reason"])

    def test_before_the_setup_nothing_is_trusted(self):
        os.unlink(os.path.join(self.nix, "var", "swarmbox", "pins"))
        r = self.stack("adopt", self.src, self.dst)
        self.assertEqual(json.loads(r.stdout)["projects"], [])
        self.assertFalse(self.calls("direnv allow"))


class DirenvConfig(unittest.TestCase):
    """setup's direnv files, called in-process: the lib link always, direnv.toml only when it is absent or SwarmBox wrote it."""

    @classmethod
    def setUpClass(cls):
        spec = importlib.util.spec_from_file_location("swarmbox_stack_cfg", SCRIPT)
        cls.mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(cls.mod)

    def setUp(self):
        self.cfg = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.cfg, ignore_errors=True)
        patcher = mock.patch.dict(os.environ, {"XDG_CONFIG_HOME": self.cfg})
        patcher.start()
        self.addCleanup(patcher.stop)
        self.toml = os.path.join(self.cfg, "direnv", "direnv.toml")

    def read(self):
        with open(self.toml) as f:
            return f.read()

    def test_a_missing_or_own_file_is_written_with_a_short_warning_time(self):
        self.mod.write_direnv_config()
        self.assertIn('warn_timeout = "20s"', self.read())
        self.assertTrue(os.path.islink(os.path.join(self.cfg, "direnv", "lib", "swarmbox-nix-direnv.sh")))
        write(self.toml, self.mod.DIRENV_TOML_MARK + " old\n[global]\nwarn_timeout = \"30m\"\n")
        self.mod.write_direnv_config()
        self.assertIn('warn_timeout = "20s"', self.read(), "the file of an older setup is brought up to date")

    def test_a_file_of_the_user_is_left_alone(self):
        write(self.toml, "[global]\nwarn_timeout = \"5m\"\n")
        self.mod.write_direnv_config()
        self.assertEqual(self.read(), "[global]\nwarn_timeout = \"5m\"\n")


class Gc(Base):
    def test_gc_collects_then_optimises_unless_asked_not_to(self):
        self.set_up_fakes()
        self.assertEqual(self.stack("gc").returncode, 0)
        self.assertEqual(self.calls("nix store"), ["nix store gc", "nix store optimise"])
        open(self.log, "w").close()
        self.assertEqual(self.stack("gc", "--no-optimise").returncode, 0)
        self.assertEqual(self.calls("nix store"), ["nix store gc"])

    def test_gc_before_setup_is_not_available(self):
        self.assertEqual(self.stack("gc").returncode, 3)


def global_nix(a, env):
    """A nix for `global`, in this process ((exit code, what it prints)): the profile is a JSON file beside the profile link (FAKE_PKGS says which package
    has which version at which revision; a package it does not name does not build), and every call is logged."""
    with open(env["FAKE_LOG"], "a") as f:
        f.write("nix " + " ".join(a) + "\n")
    pkgs = json.loads(env["FAKE_PKGS"])

    def parse():
        """[(rev, attr, comps)] of the installables of a build or an add"""
        if "--expr" in a:
            e = a[a.index("--expr") + 1]
            rev, attr = re.search(r'nixpkgs/([0-9a-f]{40})".*?in p\.(\S+)\.withExtraComponents', e).groups()
            return [(rev, attr, re.findall(r'"([^"]+)"', e.split("[", 1)[1]))]
        return [(re.match(r"github:NixOS/nixpkgs/([0-9a-f]{40})#(.+)$", x).groups() + ([],)) for x in a if x.startswith("github:")]
    if a[0] == "build":
        return (0 if all(attr in pkgs.get(rev, {}) for rev, attr, _ in parse()) else 1), ""
    p = a[a.index("--profile") + 1]
    elems = {}
    if os.path.exists(p + ".fake.json"):
        with open(p + ".fake.json") as f:
            elems = json.load(f)
    if a[:2] == ["profile", "list"]:
        return 0, json.dumps({"version": 3, "elements": elems})
    if a[:2] == ["profile", "wipe-history"]:
        return 0, ""
    if a[:2] == ["profile", "add"]:
        for rev, attr, comps in parse():
            e = {"storePaths": ["/nix/store/%s-%s-%s" % ("a" * 32, attr.split(".")[-1], pkgs[rev][attr])]}
            if not comps:
                e.update(attrPath="legacyPackages.x86_64-linux." + attr, originalUrl="github:NixOS/nixpkgs/" + rev)
            elems[attr.split(".")[-1]] = e
    elif a[:2] == ["profile", "remove"]:
        for n in a[4:]:
            elems.pop(n)
    else:
        raise AssertionError("a nix call this fake does not know: %r" % (a,))
    with open(p + ".fake.json", "w") as f:
        json.dump(elems, f)
    n = len([f for f in os.listdir(os.path.dirname(p)) if f.endswith("-link")]) + 1
    os.makedirs("%s-%d-link" % (p, n))
    if os.path.lexists(p):
        os.unlink(p)
    os.symlink(os.path.basename(p) + "-%d-link" % n, p)
    return 0, ""


REAL_RUN = subprocess.run


def run_with_global_nix(argv, *args, **kw):
    """subprocess.run whose `nix` is global_nix (that the script starts a real program of its profile is seen by the Init, AddRemove and Gc tests)"""
    if argv[0] != "nix":
        return REAL_RUN(argv, *args, **kw)
    rc, out = global_nix(list(argv[1:]), kw["env"])
    return subprocess.CompletedProcess(argv, rc, out if kw.get("stdout") else None, "" if kw.get("stderr") else None)


REV1, REV2 = "1" * 40, "2" * 40


BROTLI = {}   # the text of a channel index -> its brotli, as Node compresses it


@unittest.skipUnless(shutil.which("node"), "node is needed to unpack the package index")
class Global(Base):
    """`swarmbox-stack global`: packages of the whole box from a file:// channel whose index Node compresses as the real one."""

    def setUp(self):
        super().setUp()
        self.set_up_fakes()
        self.channel = os.path.join(self.tmp, "channel")
        self.glob = os.path.join(self.nix, "var", "swarmbox", "global")
        self.pkgs = {REV1: {"hello": "2.12", "google-cloud-sdk": "594.0.0", "jq": "1.8.2"},
                     REV2: {"hello": "2.13", "google-cloud-sdk": "595.0.0", "jq": "1.8.2"}}
        self.publish(REV1)

    def publish(self, rev):
        """The channel at a release: its revision, and its packages.json.br (one unfree package, one of another platform)."""
        both = ["x86_64-linux", "aarch64-linux"]
        meta = lambda desc, prog=None, **kw: dict(description=desc, platforms=both, **({"mainProgram": prog} if prog else {}), **kw)
        packages = {"google-cloud-sdk": {"version": self.pkgs[rev]["google-cloud-sdk"], "meta": meta("Google Cloud command line interface", "gcloud")},
                    "gcloud-ish": {"version": "1", "meta": meta("Not gcloud but says gcloud")},
                    "hello": {"version": self.pkgs[rev]["hello"], "meta": meta("Program that produces a familiar, friendly greeting", "hello")},
                    "jq": {"version": "1.8.2", "meta": meta("JSON processor", "jq")},
                    "steam": {"version": "1", "meta": meta("Games", "steam", unfree=True)},
                    "macos-only": {"version": "1", "meta": dict(description="x", platforms=["aarch64-darwin"])}}
        # the order of the real file: a number and other keys around "packages"
        text = json.dumps({"version": 2, "packages": packages, "commit": rev}, indent=1)
        os.makedirs(self.channel, exist_ok=True)
        write(os.path.join(self.channel, "git-revision"), rev)
        if text not in BROTLI:   # Node compresses each distinct index once per run: the same text gives the same bytes
            BROTLI[text] = subprocess.run(["node", "-e", "const z=require('zlib'),fs=require('fs');fs.writeSync(1,z.brotliCompressSync(fs.readFileSync(0)))"],
                                          input=text.encode(), capture_output=True, check=True).stdout
        with open(os.path.join(self.channel, "packages.json.br"), "wb") as f:
            f.write(BROTLI[text])

    def g(self, *args):
        with mock.patch.object(subprocess, "run", run_with_global_nix):
            return self.stack("global", *args, SWARMBOX_STACK_CHANNEL="file://" + self.channel, FAKE_PKGS=json.dumps(self.pkgs),
                              PATH="%s:/usr/bin:/bin" % os.path.dirname(shutil.which("node")))

    def listed(self):
        r = self.g("list", "--json")
        self.assertEqual(r.returncode, 0, r.stderr)
        return {p["attr"]: p for p in json.loads(r.stdout)["packages"]}

    def test_a_search_downloads_the_index_and_finds_a_package_by_the_program_it_runs(self):
        r = self.g("search", "gcloud", "--json")
        self.assertEqual(r.returncode, 0, r.stderr)
        found = [x["attr"] for x in json.loads(r.stdout)["results"]]
        self.assertEqual(found, ["google-cloud-sdk", "gcloud-ish"])
        with open(os.path.join(self.home, ".cache", "swarmbox", "packages", "index.tsv")) as f:
            index = f.read()
        self.assertTrue(index.startswith("#swarmbox-packages v1\t" + REV1), index[:80])
        self.assertNotIn("steam", index)
        self.assertNotIn("macos-only", index)
        r = self.g("search", "google-cloud-sdk.components.gke-gcloud-auth-plugin", "--json")
        self.assertEqual(json.loads(r.stdout)["results"][0]["description"], "a component of google-cloud-sdk")

    def test_add_installs_from_the_index_revision_and_an_unknown_name_changes_nothing(self):
        self.assertEqual(self.g("add", "hello").returncode, 0)
        self.assertEqual(self.calls("nix profile add"), ["nix profile add --profile %s github:NixOS/nixpkgs/%s#hello" % (self.glob, REV1)])
        p = self.listed()["hello"]
        self.assertEqual((p["version"], p["revision"], p["outdated"], p["description"]), ("2.12", REV1, False, "Program that produces a familiar, friendly greeting"))
        r = self.g("add", "no-such-thing")
        self.assertEqual(r.returncode, 1)
        self.assertIn("not a nixpkgs package", r.stderr)
        self.assertEqual(len(self.calls("nix profile add")), 1)
        self.assertEqual(self.g("add", "hello").returncode, 0, "already there")
        self.assertEqual(len(self.calls("nix profile add")), 1)

    def test_a_newer_index_marks_what_changed_and_update_installs_only_that_again(self):
        self.assertEqual(self.g("add", "hello", "jq").returncode, 0)
        self.publish(REV2)
        self.assertEqual(self.g("refresh").returncode, 0)
        pkgs = self.listed()
        self.assertEqual((pkgs["hello"]["outdated"], pkgs["hello"]["available"]), (True, "2.13"))
        self.assertFalse(pkgs["jq"]["outdated"], "the same version at another revision is not newer")
        open(self.log, "w").close()
        r = self.g("update")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual([c for c in self.calls("nix profile") if " list " not in c], ["nix profile remove --profile %s hello" % self.glob,
                                                     "nix profile add --profile %s github:NixOS/nixpkgs/%s#hello" % (self.glob, REV2),
                                                     "nix profile wipe-history --profile %s" % self.glob])
        self.assertEqual(self.listed()["hello"]["version"], "2.13")
        self.assertIn("up to date", self.g("update").stderr)

    def test_a_gcloud_component_rebuilds_it_with_withextracomponents_and_update_keeps_it(self):
        comp = "google-cloud-sdk.components.gke-gcloud-auth-plugin"
        self.assertEqual(self.g("add", "google-cloud-sdk").returncode, 0)
        r = self.g("add", comp)
        self.assertEqual(r.returncode, 0, r.stderr)
        add = self.calls("nix profile add")[-1]
        self.assertIn('--impure --expr let p = (builtins.getFlake "github:NixOS/nixpkgs/%s")' % REV1, add)
        self.assertIn('p.google-cloud-sdk.withExtraComponents (map (c: p.google-cloud-sdk.components.${c}) [ "gke-gcloud-auth-plugin" ])', add)
        p = self.listed()["google-cloud-sdk"]
        self.assertEqual((p["components"], p["revision"], p["version"]), (["gke-gcloud-auth-plugin"], REV1, "594.0.0"))
        self.publish(REV2)
        self.assertEqual(self.g("refresh").returncode, 0)
        self.assertEqual(self.g("update").returncode, 0)
        p = self.listed()["google-cloud-sdk"]
        self.assertEqual((p["components"], p["revision"], p["version"]), (["gke-gcloud-auth-plugin"], REV2, "595.0.0"))
        self.assertEqual(self.g("remove", comp).returncode, 0)
        self.assertEqual(self.calls("nix profile add")[-1], "nix profile add --profile %s github:NixOS/nixpkgs/%s#google-cloud-sdk" % (self.glob, REV2))
        self.assertEqual(self.listed()["google-cloud-sdk"]["components"], [])

    def test_remove_takes_a_package_out_and_one_not_installed_is_an_error(self):
        self.assertEqual(self.g("add", "hello", "jq").returncode, 0)
        self.assertEqual(self.g("remove", "jq").returncode, 0)
        self.assertEqual(list(self.listed()), ["hello"])
        r = self.g("remove", "jq")
        self.assertEqual(r.returncode, 1)
        self.assertIn("not installed for the whole box: jq", r.stderr)
        for bad in ("rm -rf", "a;b", "$(id)"):
            self.assertEqual(self.g("add", bad).returncode, 2, bad)

    def test_the_index_is_read_as_a_stream_whatever_the_chunks(self):
        text = json.dumps({"version": 12345, "packages": {"a": {"version": "1"}, "b.c": {"version": "2", "meta": {"x": [1, 2]}}}, "n": 678})
        for size in (1, 2, 3, 7, len(text)):
            chunks = iter([text[i:i + size] for i in range(0, len(text), size)])
            got = list(MOD.iter_index_packages(chunks))
            self.assertEqual(got, [("a", {"version": "1"}), ("b.c", {"version": "2", "meta": {"x": [1, 2]}})], size)


if __name__ == "__main__":
    unittest.main()
