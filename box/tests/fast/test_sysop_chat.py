"""The Sysop with a conversation of the Chat (docs/chat-mode.md): its own code, which knows no chat, finds one, reads it, prompts it, sees what
it asks and answers it, through the real swarmbox-tabs and the real engine with the fake agent.

Run: python3 tests/fast/test_sysop_chat.py
"""
import os
import shutil
import sys
import time
import unittest
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import sysop_support as ss  # noqa: E402
from chat_support import chat_world  # noqa: E402
from tabs_support import TABS_PATH, FakeHc  # noqa: E402

from swarmbox_sysop import mcpserver, paths, sentinel, tabsclient  # noqa: E402


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class SysopOnAChat(unittest.TestCase):
    def setUp(self):
        self.ft = FakeHc()
        self.addCleanup(self.ft.close)
        self.ft.term("t1", "shell")
        self.ft.save()
        self.dir, env = chat_world(self)
        self.e = ss.Env()
        self.addCleanup(self.e.cleanup)
        # the registry of agents of this process is that of the chat's world: its agent is `demo`
        names = {k: v for k, v in env.items() if k.startswith("SWARMBOX_TEST_")}
        p = mock.patch.dict(os.environ, names)
        p.start()
        self.addCleanup(p.stop)
        self.tabs = tabsclient.Tabs(cmd=[sys.executable, "-S", TABS_PATH], env=dict(env, FAKE_HC_STATE=self.ft.state_path, SB_TABS_BIN=self.ft.bin))
        self.tabs.record_prompt = lambda *a: True       # the Studio's, which is not here
        self.tab = self.tabs.call(["open", "--agent", "demo", "--cwd", self.dir + "/work", "--chat", "--title", "The api"])["tab"]
        self.pth = self.e.paths.make()

    def state(self, want):
        end = time.monotonic() + 15
        while time.monotonic() < end:
            row = next(t for t in self.tabs.list_tabs() if t["tab"] == self.tab)
            if (row.get("status") or {}).get("state") == want:
                return row
            time.sleep(0.05)
        self.fail("the chat is not %s: %r" % (want, row))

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

    def test_the_sentinel_sees_its_turns_and_what_it_asks(self):
        seen = []

        class Bus:
            def request(self, req, timeout=None):
                seen.append((req["topic"], req["body"]))
                return {"ok": True, "delivered": 1}
        s = sentinel.Sentinel(Bus(), self.pth, tabs=self.tabs)
        s.poll_once()
        self.tabs.send(self.tab, run="ask")
        self.state("blocked")
        s.poll_once()
        dialog = next(b["dialog"] for t, b in seen if b["event"] == "agent.dialog.opened")
        self.assertEqual([o["label"] for o in dialog["options"]], ["Allow", "Deny"])
        self.assertIn("make it", dialog["title"])
        self.tabs.send(self.tab, input="2")
        self.state("done")
        s.poll_once()
        self.assertIn("agent.dialog.resolved", [b["event"] for t, b in seen])
        self.tabs.send(self.tab, run="slow")
        self.state("working")
        s.poll_once()
        self.tabs.send(self.tab, input="{Esc}")
        self.state("done")
        s.poll_once()
        self.assertEqual([b["event"] for t, b in seen][-5:], ["start", "agent.turn.started", "agent.activity", "status", "agent.turn.ended"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
