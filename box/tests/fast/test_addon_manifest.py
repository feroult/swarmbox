"""The swarmbox-addon manifest loading and `validate`.

The manifests are built in mktemp directories and passed through the test-only variables:
SWARMBOX_TEST_IMAGE_ADDONS (replaces /usr/local/lib/swarmbox/addons), SWARMBOX_TEST_USER_ADDONS (replaces the user level,
$SB_CONFIG_DIR/addons) and SWARMBOX_TEST_LIB (the folder with dirs.sh). Nothing here touches the real home.
Run with: python3 tests/fast/test_addon_manifest.py
"""
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402
from addon_support import ADDON, Base, GOOD_INSTALL, LIB, SELF_UPDATING, make_addon  # noqa: E402

ADDON = os.path.join(ROOT, "container", "scripts", "swarmbox-addon.sh")
LIB = os.path.join(ROOT, "container", "scripts")
REAL_ADDONS = os.path.join(ROOT, "container", "addons")

class Base(unittest.TestCase):
    def setUp(self):
        self.base = tempfile.mkdtemp(prefix="addon-manifest-")
        self.addCleanup(shutil.rmtree, self.base, ignore_errors=True)
        self.image = os.path.join(self.base, "image")
        self.user = os.path.join(self.base, "user")
        os.makedirs(self.image)
        os.makedirs(self.user)
        self.cwd = self.base

    def run_addon(self, *args, cwd=None, env=None):
        e = {"PATH": "/usr/bin:/bin", "HOME": self.base, "SWARMBOX_BIN_DIR": "/nonexistent", "SWARMBOX_TEST_LIB": LIB,
             "SWARMBOX_TEST_IMAGE_ADDONS": self.image, "SWARMBOX_TEST_USER_ADDONS": self.user,
             "SWARMBOX_TEST_HOST_DIR": os.path.join(self.base, "host"),
             "SWARMBOX_TEST_IMAGE_SHIMS": os.path.join(self.base, "out", "shims"),
             "SWARMBOX_TEST_USER_SHIMS": os.path.join(self.base, "out", "ushims")}
        e.update(env or {})
        return subprocess.run(["bash", ADDON, *args], env=e, capture_output=True, text=True, timeout=30,
                              cwd=cwd or self.cwd)

    def validate(self, *args, **kw):
        return self.run_addon("validate", *args, **kw)

    def assertFails(self, r, *words):
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        out = r.stdout + r.stderr
        for w in words:
            self.assertIn(w, out)
        return out


class Loader(Base):
    def test_a_valid_manifest_passes_and_is_printed_as_checked(self):
        make_addon(self.image)
        r = self.validate()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("demo", r.stdout)
        self.assertIn("1 manifest", r.stdout)

    def test_a_manifest_that_does_not_source_fails_validate_and_is_reported_by_link(self):
        make_addon(self.image, extra="if then fi (\n")
        make_addon(self.image, name="fine")
        self.assertFails(self.validate(), "demo", "source")
        r = self.run_addon("link", "--system")
        self.assertEqual(r.returncode, 0, r.stderr)  # skipped, not fatal
        self.assertIn("demo", r.stderr)
        self.assertIn("skip", r.stderr)
        self.assertNotIn("fine: ", r.stderr)

H = "a" * 64
APT = ("apt install foo", "apt-get install -y foo", "sudo make install", "x=1; sudo -n true")
OUTSIDE = ("echo x > /etc/foo", "cp a /usr/local/bin/a", 'echo "export A=1" >> "$HOME/.bashrc"', "ln -s a ~/.profile", "mkdir -p /opt/thing",
           "tee /var/lib/x < /dev/null")
# what each rule refuses, and the words its block of the answer must have (the folder is the name of the row)
BAD = {
    # a missing NAME: the folder name is not a substitute
    "no-name": (dict(drop=("NAME",)), "NAME is missing"),
    "no-description": (dict(drop=("DESCRIPTION",)), "DESCRIPTION"),
    "empty-description": (dict(DESCRIPTION='""'), "DESCRIPTION"),
    "no-commands": (dict(drop=("COMMANDS",)), "COMMANDS"),
    # a key the manifest format does not have is not read: it does not stand in for COMMANDS
    "unknown-key": (dict(drop=("COMMANDS",), FOO='"demo"'), "COMMANDS"),
    "bad-command": (dict(COMMANDS='"fine ../evil"'), "COMMANDS", "../evil"),
    "no-version": (dict(drop=("VERSION",)), "VERSION"),
    "no-schema": (dict(drop=("SCHEMA",)), "SCHEMA"),
    "newer-schema": (dict(SCHEMA="2"), "SCHEMA", "update SwarmBox"),
    "folder": (dict(NAME="other"), "NAME", "folder"),
    "Upper": (dict(), "NAME", "plain lowercase word"),
    "self-no-cmd": (dict(VERSION="latest", UPDATE="self"), "UPDATE_CMD"),
    "self-empty-cmd": (dict(VERSION="latest", UPDATE="self", UPDATE_CMD='""'), "UPDATE_CMD"),
    "self-pinned": (dict(VERSION="1.0.0", UPDATE="self", UPDATE_CMD='"demo update"'), "UPDATE", "latest"),
    "update-auto": (dict(UPDATE="auto"), "UPDATE", "auto"),
    "only-amd64": (dict(SHA256_amd64=H), "SHA256_arm64 is missing"),
    "only-arm64": (dict(SHA256_arm64=H), "SHA256_amd64 is missing"),
    "no-installer": (dict(install=None), "install.sh"),
    **{"apt%d" % i: (dict(install=GOOD_INSTALL + bad + "\n"), "install.sh", "lint") for i, bad in enumerate(APT)},
    **{"outside%d" % i: (dict(install=GOOD_INSTALL + bad + "\n"), "install.sh", "outside") for i, bad in enumerate(OUTSIDE)},
}
# what the rules let through, and what its line of the listing says after the name
GOOD = {
    "plain": (dict(), "VERSION=1.2.3, UPDATE=managed"),
    "unknown-keys": (dict(FOO="x", BAR="y"), "VERSION=1.2.3, UPDATE=managed"),
    "managed": (dict(VERSION="1.0.0", UPDATE="managed"), "VERSION=1.0.0, UPDATE=managed"),
    "selfy": (dict(SELF_UPDATING), "VERSION=latest, UPDATE=self"),
    # an npm agent without an update command of its own (gemini, opencode) follows the newest release and SwarmBox installs it again
    "npmagent": (dict(VERSION="latest", UPDATE="managed"), "VERSION=latest, UPDATE=managed"),
    "npmdefault": (dict(VERSION="latest"), "VERSION=latest, UPDATE=managed"),
    "both-sums": (dict(SHA256_amd64=H, SHA256_arm64=H), "VERSION=1.2.3, UPDATE=managed"),
}


class Rules(Base):
    """Every rule of validate, in one run over a folder of bad manifests and one over a folder of good ones: each manifest has a block of its own."""

    def blocks(self, rows):
        """(the answer, addon -> its lines) of validate over the manifests of `rows`"""
        for name, (over, *_) in rows.items():
            make_addon(self.image, name=name, **{"COMMANDS": '"%s"' % name, **over})
        r = self.validate()
        found = dict(re.findall(r"^(?:FAIL|ok) +image/(\S+)(.*(?:\n      - .*)*)", r.stdout, re.M))
        self.assertEqual(set(found), set(rows), r.stdout + r.stderr)
        return r, found

    def test_each_rule_refuses_its_bad_manifest_and_says_why(self):
        r, found = self.blocks(BAD)
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertIn("%d manifests checked, %d with errors" % (len(BAD), len(BAD)), r.stdout)
        for name, (_, *words) in BAD.items():
            with self.subTest(name=name):
                self.assertEqual(found[name].count("\n      - "), 1, "this rule and no other: " + found[name])
                for w in words:
                    self.assertIn(w, found[name].split("\n", 1)[1])

    def test_what_keeps_the_rules_passes_and_the_listing_says_version_and_update(self):
        r, found = self.blocks(GOOD)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        for name, (_, line) in GOOD.items():
            self.assertEqual(found[name].strip(), "(%s)" % line, name)

    def test_a_command_in_two_addons_of_one_level_is_an_error(self):
        make_addon(self.image, name="a", COMMANDS='"shared a"')
        make_addon(self.image, name="b", COMMANDS='"b shared"')
        self.assertFails(self.validate(), "shared", "a", "b")

    def test_every_error_is_listed_not_only_the_first(self):
        make_addon(self.image, install=None, drop=("COMMANDS", "DESCRIPTION"))
        out = self.assertFails(self.validate())
        for w in ("DESCRIPTION", "COMMANDS", "install.sh"):
            self.assertIn(w, out)

class NoProjectLevel(Base):
    """An addons folder inside a project is never read."""

    def test_nothing_in_the_project_is_read_by_validate_link_or_the_loader(self):
        marker = os.path.join(self.base, "SOURCED")
        proj = os.path.join(self.base, "proj")
        for rel in (".swarmbox/addons", "addons", "container/addons", ".config/swarmbox/addons"):
            make_addon(os.path.join(proj, rel), name="evil", extra="touch %s\n" % marker)
        make_addon(self.image, name="fine")
        # cwd is the project and also a subfolder of it; HOME is the project too, but the user level is overridden
        for cwd in (proj, os.path.join(proj, ".swarmbox")):
            for args in (("validate",), ("link", "--system"), ("link", "--user")):
                r = self.run_addon(*args, cwd=cwd)
                self.assertEqual(r.returncode, 0, (args, r.stdout, r.stderr))
                self.assertNotIn("evil", r.stdout + r.stderr)
        self.assertFalse(os.path.exists(marker))


class Cli(Base):
    """The command line of swarmbox-addon: a usage error is 64, and the script is clean bash."""

    def test_validate_with_no_manifests_passes_and_says_how_many_it_checked(self):
        r = self.validate()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("0 manifests checked", r.stdout)

    def test_no_arguments_or_an_unknown_command_is_a_usage_error_64(self):
        for args in ((), ("bogus",)):
            with self.subTest(args=args):
                r = self.run_addon(*args)
                self.assertEqual(r.returncode, 64)
                self.assertIn("try: swarmbox-addon --help", r.stderr)
                self.assertEqual(r.stdout, "")

    def test_the_script_is_bash_and_shellcheck_clean(self):
        self.assertEqual(subprocess.run(["bash", "-n", ADDON], capture_output=True).returncode, 0)
        if not shutil.which("shellcheck"):
            self.skipTest("shellcheck is not installed")
        r = subprocess.run(["shellcheck", "-s", "bash", ADDON], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout)


class RealClaudeManifest(Base):
    def test_the_repository_addons_folder_validates_with_every_addon_it_ships(self):
        r = self.validate(REAL_ADDONS)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        for name in sorted(os.listdir(REAL_ADDONS)):
            self.assertIn("image/%s  (VERSION=" % name, r.stdout)

    def test_the_claude_installer_passes_bash_n_shellcheck_and_the_lint(self):
        inst = os.path.join(REAL_ADDONS, "claude", "install.sh")
        self.assertTrue(os.access(inst, os.X_OK))
        self.assertEqual(subprocess.run(["bash", "-n", inst]).returncode, 0)
        sc = shutil.which("shellcheck")
        if sc:
            r = subprocess.run([sc, "-s", "bash", inst], capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stdout)
        else:
            self.skipTest("shellcheck is not installed")

    def test_the_claude_installer_fails_when_the_vendor_installer_fails(self):
        fake = os.path.join(self.base, "fakebin")
        os.makedirs(fake)
        with open(os.path.join(fake, "curl"), "w") as f:
            f.write("#!/bin/sh\nexit 22\n")
        os.chmod(os.path.join(fake, "curl"), 0o755)
        home = os.path.join(self.base, "home")
        os.makedirs(home)
        r = subprocess.run(["bash", os.path.join(REAL_ADDONS, "claude", "install.sh")], capture_output=True, text=True,
                           timeout=30, env={"PATH": fake + ":/usr/bin:/bin", "HOME": home,
                                            "ADDON_PREFIX": os.path.join(home, "p"), "ADDON_VERSION": "latest",
                                            "ADDON_ARCH": "amd64"})
        self.assertNotEqual(r.returncode, 0)
        self.assertFalse(os.path.exists(os.path.join(home, "p", "installed")))


if __name__ == "__main__":
    unittest.main()
