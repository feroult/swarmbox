"""The environment fingerprint at `doctor`, `doctor --fix`, `link --user` and in the shim.

Policy under test: ARCH differs: the shim refuses (exit 69), doctor says `needs reinstall`. NODE_MAJOR or LIBC
differs: the shim warns once per entry and runs, doctor still lists `needs reinstall` (it is the audit view; the addon may work).
The running environment is forced with SWARMBOX_TEST_ARCH, SWARMBOX_TEST_NODE_MAJOR and SWARMBOX_TEST_LIBC.
Run with: python3 -W error tests/fast/test_addon_doctor.py
"""
import fcntl
import os
import shutil
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from addon_support import ShimBase, tree_hash  # noqa: E402


def rows(out):
    res = {}
    for line in out.splitlines()[1:]:
        parts = line.split(None, 1)
        if parts:
            res[parts[0]] = parts[1] if len(parts) > 1 else ""
    return res


class DoctorBase(ShimBase):
    def env(self, **extra):
        e = super().env(**extra)
        e.setdefault("SWARMBOX_TEST_NODE_MAJOR", "24")
        e.setdefault("SWARMBOX_TEST_LIBC", "glibc")
        return e

    def fleet(self):
        """demo (managed, installed), selfy (self, installed), ghost (managed, never installed)."""
        self.managed()
        self.selfy()
        self.managed("ghost")
        for n in ("demo", "selfy"):
            self.assertEqual(self.addon("install", n).returncode, 0)


class Doctor(DoctorBase):
    @classmethod
    def setUpClass(cls):
        super().setUpClass()
        tpl = DoctorBase()
        tpl.setUp()
        cls.addClassCleanup(tpl.doCleanups)
        tpl.fleet()
        cls._tpl = tpl

    def setUp(self):
        for attr in ("base", "home", "image", "user", "tmp", "lock", "rec", "count", "calls", "addons", "ishims", "ushims", "args"):
            setattr(self, attr, getattr(self._tpl, attr))

    def fleet(self):
        pass

    def test_all_matching_is_ok_and_missing_is_not_a_failure(self):
        self.fleet()
        r = self.addon("doctor")
        self.assertEqual(r.returncode, 0, r.stderr)
        t = rows(r.stdout)
        self.assertTrue(t["demo"].startswith("ok"), r.stdout)
        self.assertTrue(t["selfy"].startswith("ok"), r.stdout)
        self.assertTrue(t["ghost"].startswith("missing"), r.stdout)

    def test_different_arch_needs_reinstall_for_managed_and_self(self):
        self.fleet()
        r = self.addon("doctor", SWARMBOX_TEST_ARCH="arm64")
        self.assertEqual(r.returncode, 1)
        t = rows(r.stdout)
        for n in ("demo", "selfy"):
            self.assertTrue(t[n].startswith("needs reinstall"), r.stdout)
            self.assertIn("ARCH amd64 -> arm64", t[n])
        self.assertTrue(t["ghost"].startswith("missing"))

    def test_different_node_major_and_libc_need_reinstall_in_the_listing(self):
        self.fleet()
        r = self.addon("doctor", SWARMBOX_TEST_NODE_MAJOR="22")
        self.assertEqual(r.returncode, 1)
        self.assertIn("NODE_MAJOR 24 -> 22", rows(r.stdout)["demo"])
        r = self.addon("doctor", SWARMBOX_TEST_LIBC="musl")
        self.assertEqual(r.returncode, 1)
        self.assertIn("LIBC glibc -> musl", rows(r.stdout)["selfy"])

class DoctorFix(DoctorBase):
    def test_fix_reinstalls_only_the_addons_that_need_it(self):
        self.fleet()
        selfy_before = tree_hash(os.path.join(self.addons, "selfy"))
        # a second managed addon that stays ok under the new node: install it under node 22 so it matches
        self.managed("steady")
        self.assertEqual(self.addon("install", "steady", SWARMBOX_TEST_NODE_MAJOR="22").returncode, 0)
        steady_before = tree_hash(os.path.join(self.addons, "steady"))
        n = self.installs()
        r = self.addon("doctor", "--fix", SWARMBOX_TEST_NODE_MAJOR="22")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        # demo and selfy were installed under 24: both are reinstalled; steady is untouched
        self.assertEqual(self.installs(), n + 2)
        self.assertEqual(tree_hash(os.path.join(self.addons, "steady")), steady_before)
        self.assertNotEqual(tree_hash(os.path.join(self.addons, "selfy")), selfy_before)
        self.assertFalse(os.path.exists(os.path.join(self.addons, "ghost")))  # missing is not installed by --fix
        r = self.addon("doctor", SWARMBOX_TEST_NODE_MAJOR="22")
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertEqual(self.addon("doctor", "--fix", SWARMBOX_TEST_NODE_MAJOR="22").returncode, 0)
        self.assertEqual(self.installs(), n + 2)  # nothing left to fix: no installer ran

    def test_fix_respects_the_lock(self):
        self.managed()                                  # one addon to fix is enough: --fix takes the lock only when there is work
        self.assertEqual(self.addon("install", "demo").returncode, 0)
        locks = self.lock[:-len(".lock")] + ".locks"   # addon.<name>: the lock of one addon
        os.makedirs(locks, exist_ok=True)
        with open(os.path.join(locks, "addon.demo"), "a") as f:
            fcntl.flock(f, fcntl.LOCK_EX)
            r = self.addon("doctor", "--fix", SWARMBOX_TEST_NODE_MAJOR="22", SWARMBOX_TEST_LOCK_WAIT="0.05")
        self.assertEqual(r.returncode, 1)
        self.assertIn("another install of demo is running", r.stderr)


class ShimFingerprint(DoctorBase):
    @classmethod
    def setUpClass(cls):
        super().setUpClass()
        tpl = DoctorBase()
        tpl.setUp()
        cls.addClassCleanup(tpl.doCleanups)
        tpl.setup_demo()
        assert tpl.addon("install", "demo").returncode == 0
        assert tpl.addon("install", "selfy").returncode == 0
        cls._tpl = tpl

    def setUp(self):
        for attr in ("base", "home", "image", "user", "tmp", "lock", "rec", "count", "calls", "addons", "ishims", "ushims", "args"):
            setattr(self, attr, getattr(self._tpl, attr))
        shutil.rmtree(self.warned_dir(), ignore_errors=True)
        shutil.rmtree(self.ushims, ignore_errors=True)
        os.makedirs(self.ushims)

    def installed(self):
        pass

    def warned_dir(self):
        return os.path.join(self.home, ".local", "state", "swarmbox", "addon-warned")

    # The fingerprint gate is in `swarmbox-addon run`, which the shim execs whatever shell ran it: the shim under every interpreter is
    # test_addon_shim.py::Lifecycle, so these run the shim by its shebang only.
    def test_arch_mismatch_refuses_and_does_not_execute(self):
        self.installed()
        for name in ("demo", "selfy"):
            with self.subTest(addon=name):
                r = self.call(os.path.join(self.ishims, name), "arg", SWARMBOX_TEST_ARCH="arm64")
                self.assertEqual(r.returncode, 69, r.stderr)
                self.assertEqual(r.stdout, "")
                self.assertIn("amd64", r.stderr)
                self.assertIn("arm64", r.stderr)
                self.assertIn("swarmbox-addon install %s --force" % name, r.stderr)

    def test_node_mismatch_warns_once_per_entry_and_runs(self):
        self.installed()
        demo = os.path.join(self.ishims, "demo")
        r1 = self.call(demo, "one", SWARMBOX_TEST_NODE_MAJOR="22")
        self.assertEqual(r1.returncode, 0, r1.stderr)
        self.assertEqual(r1.stdout, "[one]\n")
        self.assertEqual(r1.stderr.count("NODE_MAJOR"), 1, r1.stderr)
        self.assertIn("24", r1.stderr)
        r2 = self.call(demo, "two", SWARMBOX_TEST_NODE_MAJOR="22")
        self.assertEqual(r2.returncode, 0)
        self.assertEqual(r2.stdout, "[two]\n")
        self.assertNotIn("NODE_MAJOR", r2.stderr)
        # another addon has its own marker (a new entry, where link --user clears the markers, is the test below)
        other = self.call(os.path.join(self.ishims, "selfy"), "x", SWARMBOX_TEST_NODE_MAJOR="22")
        self.assertEqual(other.stderr.count("NODE_MAJOR"), 1, other.stderr)

    def test_a_project_node_first_on_path_is_not_a_different_environment(self):
        self.installed()
        bins = os.path.join(self.base, "node-bins")
        for sub, major in (("image", "24"), ("project", "22")):
            os.makedirs(os.path.join(bins, sub), exist_ok=True)
            node = os.path.join(bins, sub, "node")
            with open(node, "w") as f:
                f.write("#!/bin/sh\necho v%s.1.0\n" % major)
            os.chmod(node, 0o755)
        e = self.env(SWARMBOX_TEST_NODE_BIN=os.path.join(bins, "image", "node"))
        del e["SWARMBOX_TEST_NODE_MAJOR"]
        e["PATH"] = os.path.join(bins, "project") + ":" + e["PATH"]
        r = self.call(os.path.join(self.ishims, "demo"), "x", env=e)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertNotIn("NODE_MAJOR", r.stderr)

    def test_link_user_warns_per_addon_marks_it_and_the_shim_stays_quiet_until_the_next_entry(self):
        self.installed()
        r = self.addon("link", "--user", SWARMBOX_TEST_NODE_MAJOR="22")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stderr.count("NODE_MAJOR"), 2, r.stderr)   # demo and selfy
        self.assertIn("linked the user level", r.stdout)
        shim = self.call(os.path.join(self.ishims, "demo"), "x", SWARMBOX_TEST_NODE_MAJOR="22")
        self.assertEqual(shim.returncode, 0)
        self.assertNotIn("NODE_MAJOR", shim.stderr)
        # the next entry: link --user starts over
        r = self.addon("link", "--user", SWARMBOX_TEST_NODE_MAJOR="22")
        self.assertEqual(r.stderr.count("NODE_MAJOR"), 2, r.stderr)

if __name__ == "__main__":
    unittest.main(verbosity=2)
