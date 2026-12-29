"""swarmbox-bots as the box runs it: the launcher and the real sysop beside it, whose brain is the fake claude. What the service does with an engine
is in test_bots_*.mjs; this is that the two fit together.

Run: python3 tests/fast/test_bots_service.py
"""
import json
import os
import shutil
import subprocess
import sys
import time
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from api_support import launcher  # noqa: E402
from bots_support import BotsWorld  # noqa: E402
from waiting import wait_until  # noqa: E402


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Service(BotsWorld):
    def test_everything_a_client_does_with_a_bot_with_no_studio_and_no_bus(self):
        self.assertEqual([self.view()["bot"][k] for k in ("state", "installed")], ["off", True])
        self.assertEqual(self.change("POST", "threads/default/messages", ok=503, text="x", spoken=False, command=None)["error"]["retryable"], True)
        self.run_sysop()
        since = self.call("GET", "", shape="hello")["journal"]["head"]

        # it asks before what is risky, and what is answered here is what it does
        self.script({"tool": "say", "args": {"text": "cleaning"}}, {"tool": "run", "args": {"tab": "@1", "command": "rm -rf build"}}, {"tool": "done", "args": {"summary": "The build is clean"}})
        a = self.change("POST", "threads/default/messages", text="clean the build", spoken=False, command=None)["turn_id"]
        v = self.until(lambda v: v["bot"]["state"] == "waiting", "it never asked")
        ask = v["threads"][0]["asks"][0]
        self.assertEqual([ask["kind"], ask["text"], ask["tab"], ask["turn_id"], self.tabs.sent], ["approval", "rm -rf build", "@1", a, []])
        self.change("POST", "answers", ask_id=ask["id"], decision="allow")
        v = self.until(lambda v: v["bot"]["state"] == "idle" and v["turns"][-1]["state"] == "done", "it never ended")
        t = self.turn(a)
        self.assertEqual([t["reply"], t["source"], [s["action"]["name"] for s in t["steps"]], [d["by"] for d in t["decisions"]]], ["The build is clean", "cli", ["run"], ["cli"]])
        self.assertEqual(len(self.tabs.sent), 1)
        types = [e["type"] for e in self.call("GET", "/events?after=" + since, shape="event-page")["events"]]
        self.assertEqual(types, ["bot.turn_started", "bot.waiting", "bot.answered", "bot.turn_ended"])

        # a setting chosen here is the one it works by; a question of it is answered
        s = v["blocks"]["settings"]
        self.change("PATCH", "settings", revision=s["revision"], values={"autonomy": "full-auto"})
        self.script({"tool": "ask", "args": {"question": "which tab?", "options": ["one", "two"]}}, {"tool": "run", "args": {"tab": "@1", "command": "rm -rf dist"}}, {"tool": "done", "args": {"summary": "ok"}})
        b = self.change("POST", "threads/default/messages", text="and now", spoken=True, command=None)["turn_id"]
        v = self.until(lambda v: v["threads"][0]["asks"], "it never asked what it wanted to know")
        ask = v["threads"][0]["asks"][0]
        self.assertEqual([ask["kind"], ask["text"], ask["options"]], ["question", "which tab?", ["one", "two"]])
        self.change("POST", "answers", ask_id=ask["id"], text="one")
        self.until(lambda v: self.turn(b)["state"] == "done", "it never ended")
        self.assertEqual([len(self.tabs.sent), self.turn(b)["source"], self.turn(b)["decisions"]], [2, "voice", []])

        # another thread, which asks before anything by its own setting, stopped while it waits
        self.script({"tool": "run", "args": {"tab": "@1", "command": "ls"}})
        sid = self.change("POST", "threads", name="The API", scope=None, autonomy="confirm-all")["thread_id"]
        c = self.change("POST", "threads/%s/messages" % sid, text="wait", spoken=False, command=None)["turn_id"]
        self.until(lambda v: self.turn(c)["state"] == "waiting", "it never began")
        self.change("POST", "threads/%s/actions" % sid, action="stop", turn_id=c)
        self.until(lambda v: self.turn(c)["state"] == "stopped", "it never stopped")
        self.assertEqual(self.turn(c)["stopped_by"], "user")

        # the service goes and comes back: the same view, nothing told twice
        before, page = self.view(), self.call("GET", "/events?after=" + since, shape="event-page")
        self.bots.terminate()
        self.assertEqual(self.bots.wait(10), 0)
        self.bots = self.start(["bash", launcher(self, "bots"), "run"], "bots.log")
        self.assertTrue(wait_until(lambda: os.path.exists(self.sock), 10))
        self.assertEqual(self.view()["turns"], before["turns"])
        self.assertEqual(self.call("GET", "/events?after=" + page["cursor"], shape="event-page")["events"], [])


if __name__ == "__main__":
    unittest.main()
