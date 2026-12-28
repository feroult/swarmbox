"""The chat adapters against the real agents (tests/support/chat/real.sh): the conformance suite of each agent, and the endurance cases, with
scripted models and no login. It needs the agents installed: CI's weekly job installs the newest ones (.github/workflows/ci.yml).

Run by hand: CHAT_BIN_DIR=~/.local/bin SWARMBOX_TEST_REAL_AGENTS=1 python3 tests/slow/test_chat_real.py
"""
import os
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

SCRIPT = os.path.join(ROOT, "tests", "support", "chat", "real.sh")
BIN_DIR = os.environ.get("CHAT_BIN_DIR") or os.path.expanduser("~/.local/bin")


@unittest.skipUnless(os.environ.get("SWARMBOX_TEST_REAL_AGENTS") == "1", "needs the real agents: SWARMBOX_TEST_REAL_AGENTS=1, CHAT_BIN_DIR")
@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class RealAgents(unittest.TestCase):
    def check(self, what, *programs):
        for p in programs:
            if not os.path.exists(os.path.join(BIN_DIR, p)):
                self.skipTest("no %s in %s" % (p, BIN_DIR))
        p = subprocess.run(["sh", SCRIPT, what], env=dict(os.environ, CHAT_BIN_DIR=BIN_DIR), stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                           universal_newlines=True, timeout=300)
        print(p.stdout)
        self.assertEqual(p.returncode, 0, p.stdout)

    def test_claude(self):
        self.check("claude", "claude")

    def test_agy(self):
        self.check("agy", "agy")

    def test_endurance(self):
        self.check("endurance", "claude", "agy")


if __name__ == "__main__":
    unittest.main()
