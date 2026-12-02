#!/usr/bin/env python3
"""The stack command, container/scripts/swarmbox-stack.py (docs/stacks-design.md, section 12), with fake nix, devenv and direnv.

Every test runs the real script as a child process in a mktemp tree: HOME and XDG_* there, /nix replaced by a folder (accepted as the
volume through SWARMBOX_STACK_ALLOW_EPHEMERAL or a fake mountinfo), the image's real pins and recipes. The fake programs record their
calls; the fake direnv keeps the allowed folders in a file and answers `status --json` like the real one (allowed 0, else 1). The real
install of Nix is covered by tests/slow/test_stack_real.py.

Run: python3 tests/fast/test_stack.py
"""
import hashlib
import importlib.util
import io
import json
import os
import shutil
import subprocess
import sys
import tarfile
import tempfile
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
  exec) [ -n "${FAKE_BUILD_FAIL:-}" ] && { echo "build failed" >&2; exit 1; }; mkdir -p "$2/.devenv" && ln -sfn "$FAKE_STATE" "$2/.devenv/profile" ;;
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
        return subprocess.run([sys.executable, SCRIPT] + list(args), cwd=cwd or self.proj, env=self.env(**extra), capture_output=True,
                              text=True, timeout=TIMEOUT, stdin=subprocess.DEVNULL)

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
    def test_no_command_and_an_unknown_one_are_usage_errors(self):
        self.assertEqual(self.stack().returncode, 2)
        r = self.stack("frobnicate")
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
        self.assertTrue(self.calls("direnv exec %s true" % self.proj), "init builds the environment")
        self.assertIn("ready", r.stderr)

    def test_the_envrc_is_quiet_and_only_the_build_asks_for_the_progress(self):
        self.init()
        envrc = self.read(self.proj, ".envrc")
        self.assertIn("use devenv --quiet", envrc)
        self.assertIn('if [ -n "${SWARMBOX_STACK_VERBOSE:-}" ]; then use devenv\n', envrc)
        self.assertIn("grep -vE '^[\u2022\u2713] Running '", envrc, "only the task progress lines are dropped")
        self.assertTrue(self.calls("direnv exec %s true" % self.proj)[0].endswith("verbose=1"))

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
        self.assertIn("swarmbox-stack init", by["set up"]["fix"])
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
        self.assertIn("swarmbox-stack gc", by["disk"]["fix"])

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
        self.assertIn("swarmbox-stack upgrade", by[".envrc current"]["fix"])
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


if __name__ == "__main__":
    unittest.main()
