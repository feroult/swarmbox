"""`swarmbox-addon refresh`: an addon that follows the newest release (managed, VERSION=latest) and ships newest.sh is installed again
when newest.sh names a newer release than the one installed; the new install is built beside the one in use and swapped in, so a failed
one leaves it in place. Fake installers only (addon_support); HOME, both manifest levels and the lock are temp paths.
Run with: python3 -W error tests/fast/test_addon_refresh.py
"""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from addon_support import MANAGED, Base  # noqa: E402

# the installer records the release it got in the install, as npm does in package.json
INSTALL = MANAGED + 'echo "$FAKE_RELEASE" > "$ADDON_PREFIX/release"\n'
# newest.sh: the installed release (read from the install) and the newest one ($FAKE_NEWEST; FAKE_OFFLINE: it cannot tell)
NEWEST = '#!/bin/bash\n[ -z "${FAKE_OFFLINE:-}" ] || exit 1\necho "$(cat "$ADDON_PREFIX/release") $FAKE_NEWEST"\n'


class Refresh(Base):
    def setUp(self):
        super().setUp()
        self.d = self.managed(installer=INSTALL, VERSION="latest")
        with open(os.path.join(self.d, "newest.sh"), "w") as f:
            f.write(NEWEST)
        r = self.addon("install", "demo", FAKE_RELEASE="1.0.0")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.cur = os.path.join(self.addons, "demo", "latest")

    def release(self):
        with open(os.path.join(self.cur, "release")) as f:
            return f.read().strip()

    def test_a_newer_release_is_installed_and_said_on_stdout(self):
        r = self.addon("refresh", FAKE_RELEASE="1.1.0", FAKE_NEWEST="1.1.0")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stdout, "updated demo 1.0.0 1.1.0\n")
        self.assertEqual(self.release(), "1.1.0")
        self.assertEqual(sorted(os.listdir(os.path.join(self.addons, "demo"))), ["current", "latest"])

    def test_the_newest_release_installed_or_offline_installs_nothing(self):
        before = self.installs()
        for extra in ({"FAKE_NEWEST": "1.0.0"}, {"FAKE_OFFLINE": "1"}):
            r = self.addon("refresh", **extra)
            self.assertEqual((r.returncode, r.stdout), (0, ""), r.stderr)
        self.assertIn("cannot tell whether demo has a newer release", r.stderr)
        self.assertEqual(self.installs(), before)

    def test_a_failed_update_keeps_the_install_in_use(self):
        open_file = open(os.path.join(self.cur, "bin", "demo"))   # a running session's file stays the same file
        self.addCleanup(open_file.close)
        r = self.addon("refresh", FAKE_NEWEST="1.1.0", FAKE_FAIL="1")
        self.assertEqual((r.returncode, r.stdout), (1, "failed demo\n"), r.stderr)
        self.assertEqual(self.release(), "1.0.0")
        self.assertEqual(sorted(os.listdir(os.path.join(self.addons, "demo"))), ["current", "latest"])
        self.assertEqual(self.addon("run", "demo", "demo", "--", "x").stdout, "[x]\n")

    def test_a_pinned_addon_may_not_ship_newest_sh(self):
        self.managed(installer=INSTALL, VERSION="1.0.0")
        r = self.addon("validate", self.image)
        self.assertEqual(r.returncode, 1)
        self.assertIn("newest.sh is for a managed addon with VERSION=latest", r.stdout + r.stderr)


if __name__ == "__main__":
    unittest.main()
