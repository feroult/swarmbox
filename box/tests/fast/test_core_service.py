"""swarmbox-core as the box runs it: the launcher, the terminals through the real `swarmbox-tabs watch` on a fake herdr-core, and the real Chat
engine with the fake agent. What the core does with its neighbours is in test_core_*.mjs; this is that they fit together.

Run: python3 tests/fast/test_core_service.py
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
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "container", "scripts"))
import swarmbox_core  # noqa: E402
from api_support import AUTHOR, Unix, launcher  # noqa: E402
from chat_support import chat_world  # noqa: E402
from helpers import ROOT  # noqa: E402
from tabs_support import TABS_PATH, FakeHc  # noqa: E402
from waiting import wait_until  # noqa: E402

class Watch(unittest.TestCase):
    """swarmbox-tabs watch"""

    def setUp(self):
        self.ft = FakeHc()
        self.addCleanup(self.ft.close)
        self.ft.term("t1", "one", labels={"swarmbox.session": "ses_0123456789", "swarmbox.agent": "claude"},
                     foreground={"name": "claude", "argv": ["claude", "-c"]})
        self.ft.save()

    def test_once_it_is_the_list_with_what_the_core_needs(self):
        rc, o, _ = self.ft.cli("watch", "--once")
        self.assertEqual([rc, len(o["tabs"])], [0, 1])
        row = o["tabs"][0]
        self.assertEqual([row["tab"], row["session"], row["argv"], row["created_ms"], "chat" in row], ["t1", "ses_0123456789", ["claude", "-c"], 1000, False])
        self.assertGreater(self.ft.cli("watch", "--once")[1]["at"], o["at"])

    def test_it_says_each_change_and_ends_with_its_input(self):
        p = subprocess.Popen([sys.executable, "-S", TABS_PATH, "watch"], env=self.ft.env(), stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        self.addCleanup(p.stdout.close)
        self.addCleanup(p.kill)
        self.assertEqual(len(json.loads(p.stdout.readline())["tabs"]), 1)
        self.assertEqual(self.ft.cli("open", "--name", "two")[0], 0)
        self.assertEqual([t["name"] for t in json.loads(p.stdout.readline())["tabs"]], ["one", "two"])
        self.ft.load()
        self.ft.state["passing"] = [["t1", {"state": "working"}], ["t1", {"state": "idle"}]]
        self.ft.save()
        self.assertEqual([[x["tab"], x["status"]["state"]] for x in json.loads(p.stdout.readline())["passed"]], [["t1", "working"], ["t1", "idle"]])
        p.stdin.close()
        self.assertEqual(p.wait(10), 0)

    def test_without_herdr_core_it_says_so_and_ends(self):
        self.ft.state["down"] = True
        self.ft.save()
        rc, o, _ = self.ft.cli("watch", stdin=b"")
        self.assertEqual([rc, o["err"]], [4, "no_session"])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Service(unittest.TestCase):
    def setUp(self):
        self.ft = FakeHc()
        self.addCleanup(self.ft.close)
        self.ft.term("t1", "shell")
        self.ft.save()
        bin_dir = os.path.join(self.ft.dir, "bin")
        os.mkdir(bin_dir)
        for name in ("swarmbox-tabs", "swarmbox-agents"):
            with open(os.path.join(bin_dir, name), "w") as f:
                f.write('#!/bin/sh\nexec %s -S %s "$@"\n' % (sys.executable, os.path.join(ROOT, "container", "scripts", name + ".py")))
            os.chmod(os.path.join(bin_dir, name), 0o755)
        more = {k: v for k, v in self.ft.env().items() if k in ("FAKE_HC_STATE", "SB_TABS_BIN")}
        self.dir, self.env = chat_world(self, REAL_TABS="1", SWARMBOX_CHAT_TABS_CMD=os.path.join(bin_dir, "swarmbox-tabs"), **more)
        self.env["PATH"] = bin_dir + ":" + self.env["PATH"]
        self.env.update(SWARMBOX_TEST_LIB=os.path.join(ROOT, "container", "scripts"), SWARMBOX_TEST_BLOCKS_DIR=os.path.join(ROOT, "container"),
                        SWARMBOX_TEST_RUN_DIR=self.env["SB_RUN_DIR"])
        self.start()

    def start(self):
        log = open(os.path.join(self.dir, "core.log"), "a")
        self.addCleanup(log.close)
        self.p = subprocess.Popen(["bash", launcher(self, "core"), "run"], env=self.env, stdin=subprocess.DEVNULL, stdout=log, stderr=log)
        self.addCleanup(self.p.wait)
        self.addCleanup(self.p.terminate)
        self.sock = os.path.join(self.dir, "run", "core", "box.sock")
        self.assertTrue(wait_until(lambda: self.get("")["api"], 10), "the core did not start")

    def call(self, method, path, body=None, shape=None):
        c = Unix(self.sock)
        try:
            c.request(method, "/v1" + path, None if body is None else json.dumps(body))
            r = c.getresponse()
            o = json.loads(r.read())
        finally:
            c.close()
        self.assertEqual(r.status, 200, o)
        if shape:
            self.assertEqual(contract.errors(shape, o, "box-v1"), [])
        return o

    def get(self, path, shape=None):
        return self.call("GET", path, shape=shape)

    def change(self, path, **body):
        self.n = getattr(self, "n", 0) + 1
        return self.call("POST", path, dict(body, request={"id": "req_%010d" % (time.time_ns() % 10**9 + self.n), "author": AUTHOR}), "done")

    def until(self, sid, state):
        self.assertTrue(wait_until(lambda: self.get("/sessions/" + sid)["state"] == state, 15), "never %s: %s" % (state, self.get("/sessions/" + sid)))
        return self.get("/sessions/" + sid, "session")

    def test_a_program_in_python_asks_the_core(self):
        box = swarmbox_core.Core({"SB_RUN_DIR": self.env["SB_RUN_DIR"]}, client="test")
        wait_until(box.sessions)
        sid = self.change("/sessions", agent="demo", view="chat", folder={"root": "box", "path": self.dir[1:] + "/work"}, worktree=None, mode=None, model=None,
                          title="The api", resume=None, context=True, keep=True, message=None)["session"]["id"]
        found = {s["id"]: s for s in box.sessions()}[sid]
        self.assertEqual([found["title"], swarmbox_core.place_path(found["folder"], "/nowhere")], ["The api", self.dir + "/work"])
        with self.assertRaises(swarmbox_core.CoreError) as no:
            box.act(sid, "park")          # a chat is kept as it is
        self.assertEqual([no.exception.code, no.exception.status < 500], ["unsupported", True])
        self.assertEqual(box.act(sid, "close")["state"], "closed")
        with self.assertRaises(swarmbox_core.CoreError) as gone:
            swarmbox_core.Core({"SB_RUN_DIR": self.dir + "/nothing"}).sessions()
        self.assertEqual(gone.exception.code, "unavailable")

    def test_everything_a_client_does_with_no_studio(self):
        hello = self.get("", "hello")
        self.assertIn("chat", {a["id"]: a for a in hello["agents"]}["demo"]["views"])
        shell = wait_until(lambda: self.get("/sessions", "session-list")["sessions"])[0]
        self.assertEqual([shell["agent"], shell["view"], shell["title"]], [None, "terminal", "shell"])
        r = self.change("/sessions", agent="demo", view="chat", folder={"root": "box", "path": self.dir[1:] + "/work"}, worktree=None, mode="default", model=None,
                        title="The api", resume=None, context=True, keep=True, message={"text": "hello there", "images": []})
        sid = r["session"]["id"]
        self.assertIn("hello there", wait_until(lambda: self.until(sid, "idle")["last_reply"]))
        # the same session in the agent's own terminal, and back
        self.assertEqual(self.change("/sessions/%s/actions" % sid, action="to_terminal")["session"]["view"], "terminal")
        self.assertEqual(len(self.get("/sessions")["sessions"]), 2)
        self.assertEqual(self.change("/sessions/%s/actions" % sid, action="to_chat")["session"]["view"], "chat")
        self.change("/sessions/%s/messages" % sid, content={"text": "again", "images": []}, when="now")
        self.assertTrue(wait_until(lambda: "again" in (self.get("/sessions/" + sid)["last_reply"] or ""), 15))
        # a terminal of its own, and its state from the program in it
        t = self.change("/sessions", agent="demo", view="terminal", folder={"root": "home", "path": ""}, worktree=None, mode=None, model=None, title=None, resume=None, context=True, keep=True, message=None)["session"]
        self.ft.load()
        row = next(x for x in self.ft.state["terminals"] if x["labels"].get("swarmbox.session") == t["id"])
        row.update(reported=True, status={"state": "working", "app": "demo"})
        self.ft.state["passing"] = [[row["address"], row["status"]]]
        self.ft.save()
        self.until(t["id"], "working")
        page = self.get("/events?after=%s" % hello["journal"]["oldest"], "event-page")
        self.assertIn(("session.turn_started", t["id"]), [(e["type"], e["session_id"]) for e in page["events"]])
        # stopped and started again it knows them all, and says nothing twice
        self.p.terminate()
        self.assertEqual(self.p.wait(10), 0)
        self.assertFalse(os.path.exists(self.sock))
        self.start()
        self.assertEqual({s["id"] for s in self.get("/sessions")["sessions"]}, {shell["id"], sid, t["id"]})
        time.sleep(0.3)      # nothing to wait for: that nothing comes
        self.assertEqual(self.get("/events?after=" + page["cursor"])["events"], [])
        for s in (sid, t["id"]):
            self.assertEqual(self.change("/sessions/%s/actions" % s, action="close")["session"]["state"], "closed")
        self.assertIsNone(self.ft.t(row["address"]))


class Launcher(unittest.TestCase):
    def run_it(self, *args, **env):
        return subprocess.run(["bash", launcher(self, "core"), *args], env=dict({"PATH": os.environ["PATH"], "HOME": "/nonexistent", "SWARMBOX_TEST_RUN_DIR": "/nonexistent",
                                                                  "SWARMBOX_TEST_LIB": os.path.join(ROOT, "container", "scripts")}, **env), capture_output=True, text=True)

    def test_usage_and_a_restart_without_a_supervisor(self):
        self.assertEqual([self.run_it().returncode, self.run_it("fly").returncode, self.run_it("--help").returncode], [2, 2, 0])
        r = self.run_it("restart")
        self.assertEqual([r.returncode, "no core supervisor" in r.stderr], [1, True])


if __name__ == "__main__":
    unittest.main()
