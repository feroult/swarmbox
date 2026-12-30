"""The environment of a fast test (support/clean_env.py): nothing of the box the suite runs in reaches it.

Run: python3 tests/fast/test_clean_env.py
"""
import os
import shutil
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
        self.assertEqual(got, {"PATH": "/usr/bin", "LANG": "pt_BR.UTF-8", "SWARMBOX_TEST_REAL": "1", "SB_TEST_HC_PROCESS": "1", "PYTHONWARNINGS": "error", clean_env.DONE: "1"})

    def test_a_folder_with_programs_of_the_box_among_others_gives_only_the_others(self):
        mixed, plain, guard = self.programs("mixed", "hc", "herdr-core", "swarmbox", "jq"), self.programs("plain", "other"), self.programs(".claude/guard", "rm")
        os.symlink(clean_env.BOX_PROGRAMS + "bin/swarmbox-open", os.path.join(mixed, "xdg-open"))
        path = self.place(PATH=":".join([guard, clean_env.BOX_PROGRAMS + "shims", mixed, plain, "/not/there"]))["PATH"]
        self.assertEqual([shutil.which(n, path=path) for n in ("hc", "herdr-core", "swarmbox", "xdg-open", "rm")], [None] * 5)
        self.assertEqual(os.path.realpath(shutil.which("jq", path=path)), os.path.realpath(os.path.join(mixed, "jq")))
        self.assertEqual(shutil.which("other", path=path), os.path.join(plain, "other"))

    def test_this_very_test_runs_in_it(self):
        self.assertEqual([k for k in os.environ if k.startswith("SB_") and not k.startswith("SB_TEST_")], [])
        self.assertIsNone(shutil.which("hc"))
        self.assertIn("sbhome-", os.environ["HOME"])


if __name__ == "__main__":
    unittest.main()
