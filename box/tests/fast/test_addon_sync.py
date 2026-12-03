"""`swarmbox-addon sync`: a pinned addon follows the version the image names.

After `swarmbox update` the image may name another VERSION than the workspace holds. sync installs it, carries the KEEP folders
(downloaded data) into the new version, deletes the old one and then prepares the addon; `prepare` leaves a behind addon alone until
then. Fake installers only (addon_support); HOME, both manifest levels and the lock are temp paths.
Run with: python3 -W error tests/fast/test_addon_sync.py
"""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from addon_support import MANAGED, Base, make_addon  # noqa: E402

# The installer writes models/ only when it is not there (as voice and local-models do), counting the downloads, and a prepare.sh
# that records each run.
INSTALL = MANAGED + r"""if [ ! -f "$ADDON_PREFIX/models/m.bin" ]; then
    mkdir -p "$ADDON_PREFIX/models"
    echo "model of $ADDON_VERSION" > "$ADDON_PREFIX/models/m.bin"
    echo x >> "$FAKE_COUNT.download"
fi
"""
PREPARE = '#!/bin/bash\necho "prepared $(readlink "$HOME/.local/share/swarmbox/addons/demo/current")" >> "$FAKE_REC.prepare"\n'


class Sync(Base):
    def setUp(self):
        super().setUp()
        self.d = self.managed(installer=INSTALL, VERSION="1.0.0", KEEP='"models"')
        with open(os.path.join(self.d, "prepare.sh"), "w") as f:
            f.write(PREPARE)
        self.assertEqual(self.addon("install", "demo").returncode, 0)

    def env(self, **extra):
        e = super().env(**extra)
        e.update(FAKE_REC=self.rec, FAKE_COUNT=self.count, SWARMBOX_TEST_NODE_MAJOR="24", SWARMBOX_TEST_LIBC="glibc")
        return e

    def bump(self, version="2.0.0"):
        make_addon(self.image, "demo", install=None, COMMANDS='"demo"', VERSION=version, KEEP='"models"')

    def read(self, *p):
        with open(os.path.join(*p)) as f:
            return f.read()

    def prepared(self):
        p = self.rec + ".prepare"
        return self.read(p).splitlines() if os.path.exists(p) else []

    def test_update_keeps_the_data_and_deletes_the_old_version(self):
        self.bump()
        r = self.addon("sync")
        self.assertEqual(r.returncode, 0, r.stderr)
        root = os.path.join(self.addons, "demo")
        self.assertEqual(os.readlink(os.path.join(root, "current")), "2.0.0")
        self.assertFalse(os.path.exists(os.path.join(root, "1.0.0")))
        # the model of the first install, not downloaded again
        self.assertEqual(self.read(root, "2.0.0", "models", "m.bin"), "model of 1.0.0\n")
        self.assertEqual(len(self.read(self.count + ".download").split()), 1)
        self.assertEqual(self.prepared()[-1], "prepared 2.0.0")

    def test_nothing_behind_is_a_quiet_no_op(self):
        before = self.installs()
        r = self.addon("sync")
        self.assertEqual((r.returncode, r.stderr), (0, ""))
        self.assertEqual(self.installs(), before)

    def test_prepare_waits_for_the_update(self):
        self.bump()
        n = len(self.prepared())
        r = self.addon("prepare")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("demo waits for its update (1.0.0 to 2.0.0)", r.stderr)
        self.assertEqual(len(self.prepared()), n)

    def test_a_failed_update_keeps_the_old_version_with_its_data_and_still_prepares_it(self):
        self.bump()
        r = self.addon("sync", FAKE_FAIL="1")
        self.assertEqual(r.returncode, 1)
        self.assertIn("demo stays at 1.0.0", r.stderr)
        root = os.path.join(self.addons, "demo")
        self.assertEqual(os.readlink(os.path.join(root, "current")), "1.0.0")
        self.assertEqual(self.read(root, "1.0.0", "models", "m.bin"), "model of 1.0.0\n")
        self.assertFalse(os.path.exists(os.path.join(root, "2.0.0")))
        self.assertEqual(self.prepared()[-1], "prepared 1.0.0")

    def test_an_update_cut_short_does_not_lose_the_data(self):
        self.bump()
        root = os.path.join(self.addons, "demo")
        # the box stopped during an update: the models had moved into the new folder, which has no record yet
        os.makedirs(os.path.join(root, "2.0.0"))
        os.rename(os.path.join(root, "1.0.0", "models"), os.path.join(root, "2.0.0", "models"))
        r = self.addon("sync")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.read(root, "2.0.0", "models", "m.bin"), "model of 1.0.0\n")
        self.assertEqual(len(self.read(self.count + ".download").split()), 1)

    def test_install_of_a_behind_addon_is_its_update(self):
        self.bump()
        r = self.addon("install", "demo")
        self.assertEqual(r.returncode, 0, r.stderr)
        root = os.path.join(self.addons, "demo")
        self.assertEqual(sorted(os.listdir(root)), ["2.0.0", "current"])
        self.assertEqual(self.read(root, "2.0.0", "models", "m.bin"), "model of 1.0.0\n")

    def test_doctor_reports_and_fixes_a_pending_update(self):
        self.bump()
        r = self.addon("doctor")
        self.assertEqual(r.returncode, 1)
        self.assertRegex(r.stdout, r"demo\s+update pending\s+1\.0\.0, the image names 2\.0\.0")
        r = self.addon("doctor", "--fix")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(os.readlink(os.path.join(self.addons, "demo", "current")), "2.0.0")


class KeepManifest(Base):
    def test_keep_is_refused_where_it_cannot_apply(self):
        make_addon(self.image, "floating", VERSION="latest", KEEP='"models"')
        make_addon(self.image, "deep", KEEP='"a/b"')
        r = self.addon("validate")
        self.assertEqual(r.returncode, 1)
        self.assertIn("KEEP is for a pinned managed addon", r.stdout)
        self.assertIn("KEEP entry 'a/b' is not a plain folder name", r.stdout)


if __name__ == "__main__":
    unittest.main()
