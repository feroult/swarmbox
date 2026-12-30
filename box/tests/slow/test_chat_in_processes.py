"""The tests of the Chat that keep the holder and the agent in memory (tests/support/chat/memory_holder.mjs), once more with their real processes:
what the memory says and what a box does must not drift apart. Needs node only.
Run with: python3 tests/slow/test_chat_in_processes.py
"""
import os
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import clean_env  # noqa: E402
from helpers import ROOT  # noqa: E402

FILES = ("test_chat_engine.mjs", "test_core_chat.mjs", "test_core_closed.mjs", "test_t3_box.mjs", "test_t3_fall.mjs")


@unittest.skipUnless(shutil.which("node"), "needs node")
class InProcesses(unittest.TestCase):
    def test_the_same_tests_pass_with_real_processes(self):
        place = clean_env.Place(os.environ)
        self.addCleanup(place.remove)
        env = dict(place.cleaned(os.environ), SWARMBOX_TEST_CHAT_REAL="1", SWARMBOX_RUNNER_PARALLEL="1", SWARMBOX_TEST_SUITE="1")
        for name in FILES:
            with self.subTest(name):
                r = subprocess.run(["node", "--test-reporter=tap", os.path.join(ROOT, "tests", "fast", name)], env=env, capture_output=True, text=True, timeout=120)
                self.assertEqual(r.returncode, 0, r.stdout[-6000:] + r.stderr[-2000:])


if __name__ == "__main__":
    unittest.main()
