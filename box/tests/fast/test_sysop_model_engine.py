"""The model of the Sysop on the real core and the real Chat engine, with a fake Claude Code shut in for true: the goals of test_sysop_model.py, and what only the
real ones can show (the process and its walls, a part of the box that dies in the middle of a goal).
Run with: python3 -W error tests/fast/test_sysop_model_engine.py"""
import os
import signal
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..", "support")]
from sysop_world import NODE, RealWorld  # noqa: E402
from swarmbox_sysop import model  # noqa: E402
from test_sysop_model import DONE, SAY, Scenarios, of  # noqa: E402


@unittest.skipUnless(NODE, "node not on PATH")
class OnTheEngine(Scenarios, unittest.TestCase):
    make = RealWorld


@unittest.skipUnless(NODE, "node not on PATH")
class TheEngineItself(unittest.TestCase):
    """What only the real one can show: the process and its walls."""

    @classmethod
    def setUpClass(cls):
        try:
            w = cls.w = RealWorld(cls.addClassCleanup)
            os.environ.pop("SWARMBOX_TEST_ENCLOSE_DIRS")
            # its records are written where it may write
            home = os.path.join(w.dir, "x", "swarmbox", "chat", "c1", "home")
            w.log, w.out = os.path.join(home, "claude.log"), os.path.join(home, "out.jsonl")
            os.environ.update(SWARMBOX_TEST_FAKE_CLAUDE_LOG=w.log, SWARMBOX_TEST_FAKE_CLAUDE_OUT=w.out)
            w.home, w.outside = home, os.path.join(w.dir, "outside.txt")
            for name in ("chat", "core"):
                w.crash(name)
            w.start("chat", "core")
            cls.res, _ = w.goal({"write": w.outside}, {"write": os.path.join(home, "work", "inside.txt")}, {"write": os.path.join(w.paths.goals, "g1", "x")}, SAY, DONE)
        except BaseException:
            cls.doClassCleanups()
            raise

    def test_it_has_its_login_and_a_home_of_its_own_and_nothing_else_of_the_box(self):
        self.assertEqual(self.res.outcome, "done", self.res.error)
        got = self.w.heard()
        self.assertIn("CLAUDE_CODE_OAUTH_TOKEN", got["env_names"])
        for name in ("GH_TOKEN", "SB_RUN_DIR", "XDG_STATE_HOME"):
            self.assertNotIn(name, got["env_names"])
        self.assertEqual((got["home"], got["tmpdir"], got["cwd"], got["claude_config_dir"]), tuple(os.path.join(self.w.home, d).rstrip("/") for d in ("", "tmp", "work", "config")))
        self.assertEqual(os.stat(self.w.home).st_mode & 0o777, 0o700)

    @unittest.skipUnless(model.can_enclose(), "Landlock is not available in this kernel or container")
    def test_it_writes_in_its_home_and_nowhere_else_and_the_server_is_not_shut_in(self):
        ok = {os.path.basename(r["write"]): r["ok"] for r in self.w.written() if "write" in r}
        self.assertEqual(ok, {"outside.txt": False, "inside.txt": True, "x": False})
        self.assertFalse(os.path.exists(self.w.outside))
        with open(self.w.paths.audit) as f:
            self.assertIn('"say"', f.read(), "the server wrote the file of the box")

    def test_the_command_of_an_addon_is_installed_and_found_before_it_is_shut_in(self):
        with open(self.w.addon_calls) as f:
            self.assertEqual(f.read().split("\n")[:3], ["where claude claude", "install claude", "where claude claude"])


@unittest.skipUnless(NODE, "node not on PATH")
class WhenAPartDies(unittest.TestCase):
    def setUp(self):
        self.w = RealWorld(self.addCleanup)

    def test_the_core_and_the_engine_die_in_the_middle_of_a_goal_and_it_ends_well(self):
        w = self.w
        gate, died = os.path.join(w.dir, "gate"), []

        def meanwhile():
            if not died and os.path.exists(os.path.join(w.dir, "here")):
                died.append(1)
                w.crash("core")
                w.crash("chat")
                w.start("chat", "core")
                open(gate, "w").close()
        res, evs = w.goal(SAY, {"touch": os.path.join(w.dir, "here")}, {"waitfile": gate}, {"tool": "box_state"}, DONE, meanwhile=meanwhile)
        self.assertEqual((died, res.outcome, res.summary), ([1], "done", "ready"), res.error)
        self.assertEqual([e["fn"] for e in of(evs, "action.start")], ["say", "box_state", "done"], "each is told once")

    def test_the_agent_dies_alone_and_the_next_goal_takes_its_conversation_up_or_begins_another(self):
        w = self.w
        w.goal(DONE)
        before = w.heard()
        os.kill(before["pid"], signal.SIGKILL)
        self.assertEqual(w.goal(DONE)[0].outcome, "done")
        after = w.heard()
        self.assertEqual(after["argv"][after["argv"].index("--resume") + 1], "session-%d" % before["pid"])
        session = w.model.session
        os.kill(after["pid"], signal.SIGKILL)
        w.mode("badresume")
        res, _ = w.goal(DONE)
        w.mode("script")
        self.assertEqual(res.outcome, "failed")
        self.assertIn("No conversation found", res.error)
        self.assertNotIn(session, w.sessions(), "one that cannot go on is closed: it would fail every goal")


if __name__ == "__main__":
    unittest.main()
