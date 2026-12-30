"""The environment of a fast test (support/clean_env.py): nothing of the box the suite runs in reaches it.

Run: python3 tests/fast/test_clean_env.py
"""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import clean_env  # noqa: E402


class CleanEnv(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp(prefix="sbclean-")
        self.addCleanup(shutil.rmtree, self.dir, True)

    def programs(self, folder, *names):
        d = os.path.join(self.dir, folder)
        os.makedirs(d)
        for n in names:
            with open(os.path.join(d, n), "w") as f:
                f.write("#!/bin/sh\n")
            os.chmod(f.name, 0o755)
        return d

    def place(self, **env):
        p = clean_env.Place(env)
        self.addCleanup(p.remove)
        return p.cleaned(env)

    def test_what_is_of_the_box_and_of_its_agents_stays_out_and_the_switches_of_the_suite_stay(self):
        got = self.place(PATH="/usr/bin", LANG="pt_BR.UTF-8", SB_STATE_DIR="/live", SB_RUN_DIR="/live", SWARMBOX_NAME="live", XDG_STATE_HOME="/live", GH_TOKEN="x",
                         CLAUDECODE="1", HOME="/live", SWARMBOX_TEST_REAL="1", SB_TEST_HC_PROCESS="1", PYTHONWARNINGS="error")
        home = got.pop("HOME")
        self.assertEqual(os.listdir(home), [])
        guard, _, rest = got["PATH"].partition(":")
        self.assertEqual([sorted(os.listdir(guard)), rest], [sorted(clean_env.REAL), "/usr/bin"])
        self.assertEqual(got, {"PATH": got["PATH"], "LANG": "pt_BR.UTF-8", "SWARMBOX_TEST_REAL": "1", "SB_TEST_HC_PROCESS": "1", "PYTHONWARNINGS": "error", clean_env.DONE: "1"})

    def test_a_folder_with_programs_of_the_box_among_others_gives_only_the_others(self):
        mixed, plain, guard = self.programs("mixed", "hc", "herdr-core", "swarmbox", "jq"), self.programs("plain", "other"), self.programs(".claude/guard", "rm")
        os.symlink(clean_env.BOX_PROGRAMS + "bin/swarmbox-open", os.path.join(mixed, "xdg-open"))
        path = self.place(PATH=":".join([guard, clean_env.BOX_PROGRAMS + "shims", mixed, plain, "/not/there"]))["PATH"]
        self.assertEqual([shutil.which(n, path=path) for n in ("hc", "herdr-core", "swarmbox", "xdg-open", "rm")], [None] * 5)
        self.assertEqual(os.path.realpath(shutil.which("jq", path=path)), os.path.realpath(os.path.join(mixed, "jq")))
        self.assertEqual(shutil.which("other", path=path), os.path.join(plain, "other"))

    def test_a_call_that_gets_past_the_fake_of_a_test_fails_and_is_told(self):
        p = clean_env.Place({"PATH": "/usr/bin:/bin"})
        self.addCleanup(p.remove)
        self.assertEqual(p.reached(), [])
        fakes = self.programs("fakes", "podman")
        run = lambda: subprocess.run(["sh", "-c", "podman pull x"], env={"PATH": fakes + ":" + p.path}, cwd=self.dir, capture_output=True, text=True)
        self.assertEqual((run().returncode, p.reached()), (0, []))
        os.chmod(os.path.join(fakes, "podman"), 0o644)      # a fake that cannot be run: the shell goes on along PATH
        r = run()
        self.assertEqual((r.returncode, p.reached()), (125, ["podman pull x (in %s)" % self.dir]), r.stderr)

    def test_this_very_test_runs_in_it(self):
        self.assertEqual([k for k in os.environ if k.startswith("SB_") and not k.startswith("SB_TEST_")], [])
        self.assertIsNone(shutil.which("hc"))
        self.assertIn("sbhome-", os.environ["HOME"])

    def test_a_copy_of_a_test_in_another_folder_is_kept_from_the_box_too_and_a_slow_test_is_not(self):
        support = os.path.dirname(os.path.abspath(clean_env.__file__))
        said = {}
        for where in ("old", "slow"):
            os.mkdir(os.path.join(self.dir, where))
            t = os.path.join(self.dir, where, "test_x.py")
            with open(t, "w") as f:
                f.write("import os, sys\nsys.path.insert(0, %r)\nimport clean_env\nprint(os.environ.get('SB_STATE_DIR'))\n" % support)
            r = subprocess.run([sys.executable, t], env={"PATH": os.environ["PATH"], "HOME": self.dir, "SB_STATE_DIR": "/live"}, capture_output=True, text=True)
            said[where] = (r.returncode, r.stdout.strip())
        self.assertEqual(said, {"old": (0, "None"), "slow": (0, "/live")})


if __name__ == "__main__":
    unittest.main()
