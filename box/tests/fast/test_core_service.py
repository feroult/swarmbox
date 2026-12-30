"""swarmbox-core as the box runs it: the launcher, the terminals through the real `swarmbox-tabs watch` on a fake herdr-core, and the real Chat
engine with the fake agent. What the core does with its neighbours is in test_core_*.mjs; this is that they fit together.

Run: python3 tests/fast/test_core_service.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import threading
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import contract  # noqa: E402
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "container", "scripts"))
import swarmbox_core  # noqa: E402
from api_support import AUTHOR, launcher  # noqa: E402
from core_support import CoreWorld  # noqa: E402
from helpers import ROOT  # noqa: E402
from tabs_support import FAKE, TABS_PATH, FakeHc, load_module  # noqa: E402
from waiting import wait_until  # noqa: E402
from warm import Warm  # noqa: E402

class Watch(unittest.TestCase):
    """swarmbox-tabs watch, as a process"""

    @classmethod
    def setUpClass(cls):
        cls.bin = tempfile.TemporaryDirectory(prefix="sbw-", dir="/tmp")
        cls.addClassCleanup(cls.bin.cleanup)
        with open(os.path.join(cls.bin.name, "hc.py"), "w") as f:
            f.write(FAKE)
        warm = Warm(cls.bin.name, {"hc": f.name})      # one start of the fake for the class: which box it plays is in its environment
        cls.addClassCleanup(warm.close)

    def setUp(self):
        self.ft = FakeHc()
        self.addCleanup(self.ft.close)
        self.ft.bin = os.path.join(self.bin.name, "hc")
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
        with self.ft.change() as state:
            state["passing"] = [["t1", {"state": "working"}], ["t1", {"state": "idle"}]]
        passed = []       # on one line or on two: what comes together is said together
        while len(passed) < 2:
            passed += [[x["tab"], x["status"]["state"]] for x in json.loads(p.stdout.readline())["passed"]]
        self.assertEqual(passed, [["t1", "working"], ["t1", "idle"]])
        p.stdin.close()
        self.assertEqual(p.wait(10), 0)

    def test_it_says_which_tab_came_to_the_front(self):
        """that is a file, which no event tells of"""
        self.ft.term("t2", "two")
        self.ft.save()
        d = self.ft.driver()
        d.watch.__func__.__globals__["FRONT_EVERY"] = 0.02      # of this module alone: each driver loads its own
        said, (r, w) = [], os.pipe()
        with open(r, "rb", 0) as stdin:
            t = threading.Thread(target=d.watch, args=(said.append,), kwargs={"stdin": stdin})
            t.start()
            try:
                front = lambda: [[x["name"] for x in o["tabs"] if x["active"]] for o in said]
                self.assertTrue(wait_until(lambda: front() == [["one"]], 10), said)
                d.focus_tab("two")
                self.assertTrue(wait_until(lambda: front() == [["one"], ["two"]], 10), said)
            finally:
                os.close(w)
                t.join(10)
        self.assertFalse(t.is_alive(), "it ends with its input")

    def test_every_change_of_a_terminal_is_kept_without_asking_again(self):
        b = load_module().HerdrBackend(run_dir=self.ft.dir)
        term = {"address": "t1", "name": "one", "created_ms": 5, "cwd": "/work", "cols": 80, "rows": 24, "labels": {}, "argv": ["bash"], "foreground": {"name": "bash", "argv": ["bash"], "cwd": "/work"}, "status": None}
        ev = lambda what, tab, **data: b.heard(json.dumps({"method": "event", "params": {"type": what, "terminal": tab, "data": data}}))
        self.assertEqual([ev("labels", "t1", labels={"a": "b"}), b.following()], [[], False])      # nothing before the list
        b.heard(json.dumps({"terminals": [term]}))
        self.assertEqual(ev("status", "t1", status={"state": "working", "app": "claude"}), [("t1", {"state": "working", "app": "claude"})])
        for what, data in (("labels", {"labels": {"swarmbox.title": "The till"}}), ("foreground", {"name": "vim", "argv": ["vim"], "cwd": "/work/api"}), ("title", {"title": "main.py"}), ("size", {"cols": 120, "rows": 40})):
            self.assertEqual(ev(what, "t1", **data), [])
        tab, = b.list_tabs_raw()
        self.assertEqual([tab.cwd, tab.command], ["/work/api", "vim"])
        more = b.tab_more(tab)
        self.assertEqual([more["size"], more["screen_title"], b.tab_status(tab)["state"]], [[120, 40], "main.py", "working"])
        self.assertEqual(ev("status", "t1", status=None), [("t1", None)])
        ev("created", "t2", **dict(term, address="t2", name="two"))
        ev("removed", "t1")
        ev("title", "t9", title="of nobody")
        self.assertEqual([t.id for t in b.list_tabs_raw()], ["t2"])
        self.assertIsNone(ev("missed", ""), "some were lost: the list begins again")
        self.assertEqual([b.heard("not json"), b.heard("[]")], [[], []])

    def test_without_herdr_core_it_says_so_and_ends(self):
        self.ft.state["down"] = True
        self.ft.save()
        rc, o, _ = self.ft.cli("watch", stdin=b"")
        self.assertEqual([rc, o["err"]], [4, "no_session"])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Service(CoreWorld):
    def test_a_program_in_python_asks_the_core(self):
        box = swarmbox_core.Core({"SB_RUN_DIR": self.env["SB_RUN_DIR"]}, client="test")
        wait_until(box.sessions)
        sid = self.change("/sessions", agent="demo", view="chat", folder={"root": "box", "path": self.dir[1:] + "/work"}, worktree=None, mode=None, model=None,
                          title="The api", resume=None, context=True, keep=True, message=None)["session"]["id"]
        found = {s["id"]: s for s in box.sessions()}[sid]
        self.assertEqual([found["title"], swarmbox_core.place_path(found["folder"], "/nowhere")], ["The api", self.dir + "/work"])
        with self.assertRaises(swarmbox_core.CoreError) as no:
            box.act(sid, "stop_task")     # with no task
        self.assertLess(no.exception.status, 500)
        wait_until(lambda: {s["id"]: s for s in box.sessions()}[sid]["state"] == "idle")
        self.assertEqual([box.act(sid, "park")["state"], box.act(sid, "resume")["state"] != "parked"], ["parked", True])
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
        with self.ft.change() as state:
            row = next(x for x in state["terminals"] if x["labels"].get("swarmbox.session") == t["id"])
            row.update(reported=True, status={"state": "working", "app": "demo"})
            state["passing"] = [[row["address"], row["status"]]]
        self.until(t["id"], "working")
        page = self.get("/events?after=%s" % hello["journal"]["oldest"], "event-page")
        self.assertIn(("session.turn_started", t["id"]), [(e["type"], e["session_id"]) for e in page["events"]])
        # stopped and started again it knows them all, and says nothing twice
        self.p.terminate()
        self.assertEqual(self.p.wait(10), 0)
        self.assertFalse(os.path.exists(self.sock))
        heard = len(self.ft.calls("events"))
        self.start()
        self.assertTrue(wait_until(lambda: len(self.ft.calls("events")) > heard), "it listens to the terminals: what passes before that is not told")
        self.assertEqual({s["id"] for s in self.get("/sessions")["sessions"]}, {shell["id"], sid, t["id"]})
        # one more thing in each of the two that are at work: it is the first that is told of them, after all the new core found
        self.change("/sessions/%s/messages" % sid, content={"text": "the last", "images": []}, when="now")
        with self.ft.change() as state:
            state["passing"].append([row["address"], {"state": "idle", "app": "demo"}])
        told = lambda s: [e["type"] for e in self.get("/events?after=" + page["cursor"])["events"] if e["session_id"] == s and e["type"] != "session.changed"]
        self.assertTrue(wait_until(lambda: "session.turn_ended" in told(sid) and told(t["id"]), 15))
        self.assertEqual([told(shell["id"]), told(sid), told(t["id"])], [[], ["session.turn_started", "session.turn_ended"], ["session.turn_ended"]])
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
