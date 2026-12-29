"""The Sysop with a conversation of the Chat (docs/chat-mode.md): its own code, which knows no chat, finds one, reads it, prompts it and answers
what it asks, through the real core and engine with the fake agent.

Run: python3 tests/fast/test_sysop_chat.py
"""
import os
import shutil
import sys
import unittest
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import sysop_support as ss  # noqa: E402
from core_support import CoreWorld  # noqa: E402
from waiting import wait_until  # noqa: E402

from swarmbox_sysop import mcpserver, paths, tabsclient  # noqa: E402


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class SysopOnAChat(CoreWorld):
    def setUp(self):
        super().setUp()
        self.e = ss.Env()
        self.addCleanup(self.e.cleanup)
        # the registry of agents of this process is that of the chat's world: its agent is `demo`
        p = mock.patch.dict(os.environ, {k: v for k, v in self.env.items() if k.startswith("SWARMBOX_TEST_")})
        p.start()
        self.addCleanup(p.stop)
        self.tabs = tabsclient.Tabs(env=self.env)
        self.tabs.record_prompt = lambda *a: True       # the Studio's, which is not here
        session = self.change("/sessions", agent="demo", view="chat", folder={"root": "box", "path": self.dir[1:] + "/work"}, worktree=None, mode=None, model=None,
                              title="The api", resume=None, context=True, keep=True, message=None)["session"]["id"]
        self.tab = next(r["tab"] for r in self.tabs.list_tabs() if r.get("session") == session)
        self.pth = self.e.paths.make()

    def state(self, want):
        row = {}

        def there():
            row.update(next(t for t in self.tabs.list_tabs() if t["tab"] == self.tab))
            return (row.get("status") or {}).get("state") == want
        self.assertTrue(wait_until(there, 15), "the chat is not %s: %r" % (want, row))

    def test_the_brain_reads_prompts_and_answers_it(self):
        ctx = mcpserver.Context({"goal": "g1", "source": "voice", "goal_dir": paths.private_dir(self.pth.goal_dir("g1")), "audit": self.pth.audit,
                                 "autonomy": "full-auto", "countdown": 0, "approval_timeout": 5, "max_steps": 50, "deadline": None})
        srv = mcpserver.Server(ctx, tabs=self.tabs)
        srv.settle_args = {"quiet": 0.05, "cap": 0.5, "step": 0.05}

        def ok(name, **args):
            text, err = srv.call(name, args)
            self.assertFalse(err, text)
            return text
        self.assertIn("The api", ok("box_state"))
        ok("run", tab="The api", command="ask")
        self.state("blocked")
        self.assertIn("1. Allow", ok("read_tab", tab="The api"))
        text, err = srv.call("run", {"tab": "The api", "command": "go on"})
        self.assertTrue(err)
        self.assertIn("dialog_open", text)
        ok("input", tab="The api", text="1{Enter}")
        self.state("done")
        self.assertIn("It is made.", ok("read_agent_activity", tab="The api"))


if __name__ == "__main__":
    unittest.main(verbosity=2)
