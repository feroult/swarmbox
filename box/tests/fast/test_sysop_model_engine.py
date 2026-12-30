"""The model of the Sysop on the real core and the real Chat engine, with a fake Claude Code shut in for true: two of the goals of test_sysop_model.py, the
one that goes well and the one that is stopped. slow/test_sysop_model_engine_all.py plays all of them here, so that the fake core and the real one cannot
drift apart; what only the real ones can show is in test_sysop_model_falls.py.
Run with: python3 -W error tests/fast/test_sysop_model_engine.py"""
import json
import os
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..", "support")]
import sysop_support as ss  # noqa: E402
from sysop_inproc import mcp_host  # noqa: E402
from sysop_world import NODE, RealWorld, World  # noqa: E402
from test_sysop_model import Scenarios  # noqa: E402
from waiting import alive  # noqa: E402
from swarmbox_sysop import model  # noqa: E402


class _FastHost(RealWorld):
    """Shared chat+core daemons with shorter force-stop timeouts for fast tests."""

    def start(self, *names):
        os.environ.update(
            SWARMBOX_TEST_CHAT_FORCE_MS="40",
            SWARMBOX_TEST_CHAT_TERM_MS="20",
            SWARMBOX_TEST_CHAT_KILL_MS="150",
            SWARMBOX_TEST_CHAT_SUMMARY_MS="1",
            SWARMBOX_TEST_TALK_TOGETHER_MS="1",
        )
        super().start(*names)


class _PerTestRealWorld(World):
    """Fresh Sysop state/tabs/MCP host per test, backed by the class's shared real core + chat engine."""

    def __init__(self, host, end):
        self._host = host
        self.end = end
        self.e = ss.Env()
        end(self.e.cleanup)
        self.dir = host.dir
        saved = dict(os.environ)
        end(lambda: (os.environ.clear(), os.environ.update(saved)))
        self.tabs = ss.FakeTabs(os.path.join(self.e.dir, "tabs.sock"))
        end(self.tabs.stop)
        self.script_file, self.log, self.out = host.script_file, host.log, host.out
        self.mode_file = host.mode_file
        for p in (self.log, self.out, os.path.join(self.dir, "started")):
            try:
                os.unlink(p)
            except FileNotFoundError:
                pass
        self.mode("script")
        os.environ.update(self.e.env, **self.tabs.cmd_env)
        os.environ.update(
            SWARMBOX_TEST_FAKE_CLAUDE_SCRIPT=self.script_file,
            SWARMBOX_TEST_FAKE_CLAUDE_LOG=self.log,
            SWARMBOX_TEST_FAKE_CLAUDE_OUT=self.out,
            SWARMBOX_TEST_FAKE_CLAUDE_MODE="@" + self.mode_file,
        )
        self.paths = self.e.paths.make()
        self.socket = self.paths.mcp_socket("session-default")
        self.agent = model.agent_of("claude")
        self.n, self.said = 0, []
        self.McpHost = mcp_host(self.tabs)       # the waits are those of the host already
        self.core = host.core
        self.model = model.Model(os.path.join(self.paths.state, "model.json"), "default", log=self.said.append, core=self.core)
        end(self._clean_sessions)

    def _clean_sessions(self):
        pids = self._host.holders()
        try:
            for s in self.core.sessions():
                self.core.act(s["id"], "close")
            if os.path.exists(self.log):
                with open(self.log) as f:
                    pids.append(json.load(f)["pid"])
        except (OSError, AttributeError, model.corelib.CoreError):
            pass
        if pids:
            ss.wait_for(lambda: not any(alive(p) for p in pids), 10)
        for p in (self.log, self.out, os.path.join(self.dir, "started")):
            try:
                os.unlink(p)
            except FileNotFoundError:
                pass

    def instructions(self):
        argv = self.heard()["argv"]
        with open(argv[argv.index("--system-prompt-file") + 1]) as f:
            return f.read()


class Engine:
    """What a TestCase with goals of Scenarios needs to play them on the real ones."""
    setUp = Scenarios.setUp

    @classmethod
    def setUpClass(cls):
        cls._host_cleanups = []
        cls._host = _FastHost(lambda fn, *a, **kw: cls._host_cleanups.append((fn, a, kw)))

    @classmethod
    def tearDownClass(cls):
        for fn, a, kw in reversed(cls._host_cleanups):
            fn(*a, **kw)

    def make(self, end):
        return _PerTestRealWorld(self._host, end)


@unittest.skipUnless(NODE, "node not on PATH")
class OnTheEngine(Engine, unittest.TestCase):
    test_a_goal_is_told = Scenarios.test_a_goal_is_told_as_it_happens_and_the_next_one_goes_on_in_the_session
    test_a_stop = Scenarios.test_a_stop_ends_the_turn_and_one_that_goes_on_is_stopped_again


if __name__ == "__main__":
    unittest.main()
