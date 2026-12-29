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
import contract  # noqa: E402
import sysop_support as ss  # noqa: E402
from api_support import AUTHOR, Unix, launcher  # noqa: E402
from helpers import ROOT  # noqa: E402
from waiting import wait_until  # noqa: E402

SCRIPTS = os.path.join(ROOT, "container", "scripts")


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Service(unittest.TestCase):
    def setUp(self):
        self.e = ss.Env()
        self.addCleanup(self.e.cleanup)
        d = self.e.dir
        self.tabs = ss.FakeTabs(os.path.join(d, "tabs.sock"))
        self.addCleanup(self.tabs.stop)
        self.script_file = os.path.join(d, "script.json")
        bin_dir = os.path.join(d, "bin")
        os.mkdir(bin_dir)
        with open(os.path.join(bin_dir, "swarmbox-sysop"), "w") as f:
            f.write("#!/bin/sh\nPYTHONPATH=%s:%s exec %s -B -m swarmbox_sysop \"$@\"\n" % (ss.LIB, SCRIPTS, sys.executable))
        os.chmod(f.name, 0o755)
        record = os.path.join(self.e.env["HOME"], ".local", "share", "swarmbox", "addons", "sysop", "current")
        os.makedirs(record)
        open(os.path.join(record, ".swarmbox-env"), "w").close()
        self.env = dict(self.e.env, **self.tabs.cmd_env)
        self.env.update(PATH=bin_dir + ":" + self.env["PATH"], XDG_STATE_HOME=self.env["SB_STATE_DIR"], SB_STATE_DIR=os.path.join(self.env["SB_STATE_DIR"], "swarmbox"),
                        SWARMBOX_TEST_LIB=SCRIPTS, SWARMBOX_TEST_BLOCKS_DIR=os.path.join(ROOT, "container"), SWARMBOX_TEST_RUN_DIR=self.env["SB_RUN_DIR"],
                        SWARMBOX_TEST_FAKE_CLAUDE_SCRIPT=self.script_file, SWARMBOX_SYSOP_PRESEED="0", SWARMBOX_SYSOP_AUTONOMY="confirm-risky", SWARMBOX_SYSOP_COUNTDOWN="0")
        self.bots = self.start(["bash", launcher(self, "bots"), "run"], "bots.log")
        self.sock = os.path.join(self.env["SB_RUN_DIR"], "bots", "bots.sock")
        self.assertTrue(wait_until(lambda: os.path.exists(self.sock), 10), "the service did not start")

    def start(self, args, log):
        with open(os.path.join(self.e.dir, log), "a") as f:
            p = subprocess.Popen(args, env=self.env, stdin=subprocess.DEVNULL, stdout=f, stderr=f)
        self.addCleanup(p.wait)
        self.addCleanup(p.terminate)
        return p

    def script(self, *steps):
        with open(self.script_file, "w") as f:
            json.dump(list(steps), f)

    def call(self, method, path, body=None, shape="done", ok=200):
        c = Unix(self.sock)
        try:
            c.request(method, "/v1" + path, None if body is None else json.dumps(body))
            r = c.getresponse()
            o = json.loads(r.read())
        finally:
            c.close()
        self.assertEqual(r.status, ok, o)
        self.assertEqual(contract.errors(shape if ok == 200 else "error", o, "bots-v1"), [])
        return o

    def view(self):
        return self.call("GET", "/bots/sysop", shape="view")

    def change(self, method, path, ok=200, **body):
        self.n = getattr(self, "n", 0) + 1
        return self.call(method, "/bots/sysop/" + path, dict(body, request={"id": "req_%010d" % (time.time_ns() % 10**9 + self.n), "author": AUTHOR}), ok=ok)

    def until(self, fn, what):
        self.assertTrue(wait_until(lambda: fn(self.view()), 15), "%s: %s" % (what, json.dumps(self.view())[:3000]))
        return self.view()

    def turn(self, tid):
        return next(t for t in self.view()["turns"] if t["id"] == tid)

    def test_everything_a_client_does_with_a_bot_with_no_studio_and_no_bus(self):
        self.assertEqual([self.view()["bot"][k] for k in ("state", "installed")], ["off", True])
        self.assertEqual(self.change("POST", "threads/default/messages", ok=503, text="x", spoken=False, command=None)["error"]["retryable"], True)
        self.start([os.path.join(self.e.dir, "bin", "swarmbox-sysop"), "serve", "--log"], "sysop.log")
        self.until(lambda v: v["bot"]["state"] == "idle", "it never came up")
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
