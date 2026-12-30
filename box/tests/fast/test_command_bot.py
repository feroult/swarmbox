"""The group `bot` of the command of the box, against the real bots service and sysop.

Run: python3 tests/fast/test_command_bot.py
"""
import os
import shutil
import socket
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from bots_support import BotsWorld  # noqa: E402
from command_support import OneBox, main  # noqa: E402
from helpers import ROOT  # noqa: E402
from waiting import wait_until  # noqa: E402


def _listening(path):
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    try:
        s.connect(path)
        return True
    except OSError:
        return False
    finally:
        s.close()


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Bots(OneBox, unittest.TestCase):
    WORLD = BotsWorld

    def run_sysop(self):
        self.world.run_sysop()
        # sysop writes status.json before binding control.sock; wait until control.sock listens
        # so subsequent `bot ask` calls never race with startup under heavy parallelism.
        sock = os.path.join(self.world.e.paths.run, "control.sock")
        self.assertTrue(wait_until(lambda: _listening(sock), 10), "sysop control socket did not listen")

    def test_the_main_bot_is_asked_allowed_answered_and_stopped(self):
        self.run_sysop()
        self.assertIn("(main)", self.ok("bot"))
        self.world.script({"tool": "run", "args": {"tab": "@1", "command": "rm -rf build"}}, {"tool": "done", "args": {"summary": "The build is clean"}})
        rc, out, _ = self.cli("bot", "ask", "clean the build", "--wait")
        self.assertEqual([rc, "it waits for you: rm -rf build" in out], [1, True], out)
        self.assertIn("waits:", self.ok("bot", "show"))
        self.assertEqual(self.ok("bot", "allow"), "allowed: rm -rf build")
        self.world.until(lambda v: v["bot"]["state"] == "idle", "it never ended")
        self.no("nothing_asked", "bot", "deny")
        self.world.script({"tool": "done", "args": {"summary": "nothing to do"}})
        self.assertEqual(self.ok("bot", "ask", "-", "--wait", stdin="look around\n"), "nothing to do")
        self.assertRegex(self.ok("bot", "thread", "new", "Shop"), "^.+$")
        self.assertIn("Shop", self.ok("bot", "thread"))
        self.assertEqual(self.ok("bot", "routine"), "none")

    def test_the_command_knows_no_bot_by_name(self):
        with open(os.path.join(ROOT, "container", "cli", "swarmbox_cli", "bot.py")) as f:
            self.assertNotIn("sysop", f.read().split('"""', 2)[2].lower())
        self.addCleanup(self.ok, "bot", "main", "sysop")
        self.assertEqual(self.ok("bot", "main", "none"), "done")
        self.no("no_main_bot", "bot", "ask", "x")


class AddonGroups(unittest.TestCase):
    def test_an_addon_brings_its_own_group(self):
        self.assertLessEqual({"t3", "voice", "model"}, set(main.groups({})))
        self.assertNotIn("t3", main.groups({"SWARMBOX_IMAGE_ADDONS_DIR": "/nowhere"}))


if __name__ == "__main__":
    unittest.main(verbosity=2)
