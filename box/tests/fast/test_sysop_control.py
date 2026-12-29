"""The control socket of the sysop (control.py): what the bots service asks it to do, one line in and one line out. A real service that does not run
its loop, with no bus and no brain. The whole path, from bots-v1 to a brain, is in test_bots_service.py.

Run: python3 tests/fast/test_sysop_control.py
"""
import json
import os
import socket
import sys
import threading
import time
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from waiting import wait_until  # noqa: E402
import sysop_support as ss  # noqa: E402

from swarmbox_sysop import automations, connect, control, ipc, notes, service, sessions  # noqa: E402


class Asked:
    def __init__(self):
        self.asks = []

    def handle_ask(self, env):
        self.asks.append(env["body"]["tab"])


class ControlSocket(unittest.TestCase):
    def setUp(self):
        self.env = ss.Env()
        self.addCleanup(self.env.cleanup)
        self.paths = self.env.paths.make()
        self.lines = []
        self.svc = service.Service(self.env.cfg(), self.paths, log=self.lines.append)
        self.summarizer = None
        self.ctl = control.Control(self.svc, summarizer=lambda: self.summarizer)
        self.ctl.start()
        self.addCleanup(self.ctl.stop)

    def ask(self, op, **more):
        return self.say(json.dumps(dict(more, op=op)).encode() + b"\n")

    def say(self, line):
        with socket.socket(socket.AF_UNIX) as s:
            s.settimeout(10)
            s.connect(control.socket_path(self.paths))
            s.sendall(line)
            return json.loads(s.makefile().readline())

    def refused(self, op, **more):
        r = self.ask(op, **more)
        self.assertEqual([r["ok"], bool(r["message"])], [False, True], r)
        return r["code"]

    def goal(self, text="do it", **more):
        return self.ask("goal", text=text, source="web", session="default", **more)

    def serving(self):
        self.assertTrue(self.svc.acquire())
        self.addCleanup(os.close, self.svc.lock_fd)

    def waiting(self, gid, name, **what):
        self.svc._default_slot.current = next(g for g in self.svc.queue if g.id == gid)
        self.svc.status()
        ipc.write_json(os.path.join(self.paths.goal_dir(gid), name), dict({"id": "p1", "goal": gid, "deadline": time.time() + 60}, **what))

    def test_only_its_own_user_can_open_it_and_it_goes_away_with_the_service(self):
        path = control.socket_path(self.paths)
        self.assertEqual(os.stat(path).st_mode & 0o777, 0o600)
        self.ctl.stop()
        self.assertFalse(os.path.exists(path))

    def test_a_goal_is_taken_once_for_who_may_have_asked_before(self):
        a = self.goal(client_id="req_1")["goal"]
        self.assertEqual(self.goal(client_id="req_1", again=True)["goal"], a)
        self.assertNotEqual(self.goal(client_id="req_2", again=True)["goal"], a)
        self.assertEqual([[g.text, g.client_id, g.source] for g in self.svc.queue], [["do it", "req_1", "web"], ["do it", "req_2", "web"]])

    def test_a_goal_that_is_not_taken_says_why(self):
        self.assertEqual(self.refused("goal", text=" ", source="web", session="default"), "bad_request")
        self.assertEqual(self.refused("goal", text="x", source="web", session="nobody"), "bad_request")
        for _ in range(self.svc.cfg.max_goals):
            self.goal()
        self.assertEqual(self.refused("goal", text="x", source="web", session="default"), "queue_full")

    def test_an_approval_is_answered_while_it_waits_and_not_again(self):
        self.serving()
        gid = self.goal()["goal"]
        self.assertEqual(self.refused("decide", id="p1", session="default", allow=True), "already_answered")
        for allow, said in ((True, "approve"), (False, "deny")):
            self.waiting(gid, "pending_action.json", mode="allow")
            self.assertTrue(self.ask("decide", id="p1", session="default", allow=allow, by="cli")["ok"])
            self.assertEqual({k: v for k, v in ipc.read_json(os.path.join(self.paths.goal_dir(gid), "decision.json")).items() if k != "word"}, {"id": "p1", "decision": said, "by": "cli"})
        self.assertEqual(self.refused("decide", id="p2", session="default", allow=True), "already_answered")

    def test_a_question_takes_a_text(self):
        self.serving()
        gid = self.goal()["goal"]
        self.waiting(gid, "pending_question.json", question="which?")
        self.assertEqual(self.refused("answer", id="p2", session="default", text="x"), "already_answered")
        self.assertTrue(self.ask("answer", id="p1", session="default", text=" blue ", by="web")["ok"])
        self.assertEqual(ipc.read_json(os.path.join(self.paths.goal_dir(gid), "answer.json")), {"id": "p1", "answer": "blue", "by": "web"})

    def test_a_thread_from_its_beginning_to_its_archive(self):
        sid = self.ask("session_new", name="The API", scope="repo/api")["session"]
        self.ask("session_set", session=sid, scope=None, autonomy="auto")
        x = sessions.get(self.paths, sid)
        self.assertEqual([x["name"], x["scope"], x["autonomy"]], ["The API", "all", "auto"])
        self.ask("session_clear", session=sid)
        self.assertTrue(ipc.read_json(os.path.join(sessions.session_dir(self.paths, sid), "conversation.json"))["since"])
        for archived in (True, False):
            self.ask("session_archive", session=sid, archived=archived)
            self.assertEqual(sessions.get(self.paths, sid)["archived"], archived)
        self.assertEqual([self.refused("session_archive", session="default", archived=True), self.refused("session_set", session="none", name="x"),
                          self.refused("session_new", name="x", autonomy="odd")], ["bad_request"] * 3)

    def test_routines_and_notes(self):
        aid = automations.update(self.paths, lambda d: automations.new_schedule(d, time.time(), "look", every="10m"))["id"]
        self.assertTrue(self.ask("automation", id=aid, action="pause")["ok"])
        self.assertEqual(automations.load(self.paths)["items"][0]["state"], "paused")
        self.assertEqual([self.refused("automation", id="a99", action="pause"), self.refused("automation", id=aid, action="fly")], ["refused", "refused"])
        notes.write(self.paths, "build", "run make")
        self.assertTrue(self.ask("note_remove", name="build")["ok"])
        self.assertEqual(self.refused("note_remove", name="build"), "bad_request")

    def test_a_login_only_takes_a_code_while_one_waits(self):
        self.assertEqual([self.refused("connect", action="code", code="x"), self.refused("connect", action="odd")], ["not_waiting", "bad_request"])
        self.assertTrue(self.ask("connect", action="cancel")["ok"])
        connect.save(self.env.env, "claude", "CLAUDE_CODE_OAUTH_TOKEN", "not-a-real-token-" + "x" * 40)
        self.assertTrue(connect.saved(self.env.env))
        self.assertTrue(self.ask("connect", action="forget")["ok"])
        self.assertIsNone(connect.saved(self.env.env))

    def test_what_is_turned_off_says_so(self):
        self.assertEqual(self.refused("summarize", tab="t1"), "off")
        self.summarizer = Asked()
        self.assertEqual(self.refused("summarize", tab="not a tab"), "bad_request")
        self.assertTrue(self.ask("summarize", tab="t1")["ok"])
        self.assertEqual(self.summarizer.asks, ["t1"])
        self.assertEqual(self.ask("context_check", dir=self.env.dir), {"ok": True, "need": None, "wait": False, "changes": None, "at": None})
        self.assertEqual(self.refused("context_write", dir=self.env.dir), "not_found")
        self.svc.cfg = self.svc.cfg._replace(autocontext=False)
        self.assertEqual(self.refused("context_write", dir=self.env.dir), "off")

    def test_what_it_does_not_know_and_what_breaks_are_answers_too(self):
        for line in (b"\n", b"[]\n", b"{\n", b'{"op": "__init__"}\n', b'{"op": null}\n'):
            self.assertIn(self.say(line)["code"], ("bad_request",), line)
        self.svc.accept = lambda env: 1 / 0
        self.assertEqual(self.refused("goal", text="x"), "internal")
        self.assertTrue(any("ZeroDivisionError" in x for x in self.lines))
        with socket.socket(socket.AF_UNIX) as slow:            # one that says nothing holds nobody
            slow.connect(control.socket_path(self.paths))
            self.assertEqual(self.refused("odd"), "bad_request")

    def test_a_stop_is_taken_by_the_one_that_runs(self):
        self.assertEqual(self.refused("stop", session="default", goal=None, all=False), "refused")
        gid = self.goal()["goal"]
        self.serving()
        done = threading.Event()
        self.addCleanup(done.set)

        def loop():
            while not done.wait(0.01):
                self.svc.poll_stop()
        threading.Thread(target=loop, daemon=True).start()
        self.assertTrue(self.ask("stop", session="default", goal=gid, all=False)["ok"])
        # taken is not yet written down: the state follows
        self.assertTrue(wait_until(lambda: ipc.read_json(os.path.join(self.paths.goal_dir(gid), "state.json"))["state"] == "stopped", 10))


if __name__ == "__main__":
    unittest.main()
