"""The stuck detector (docs/stuck-detector.md): a working agent whose status and transcript have not moved for SWARMBOX_STUCK_MINUTES is
"possibly stuck". swarmbox_agents.py meets the vectors of
tests/support/fixtures/stuck/cases.json; `swarmbox-tabs list` and `swarmbox-tabs stuck` show it against a fake hc. Nothing here acts on a tab. Run with: python3 tests/fast/test_stuck_detector.py"""
import contextlib
import importlib.util
import io
import json
import os
import shutil
import sys
import tempfile
import time
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402
from tabs_support import FakeHc  # noqa: E402

SCRIPTS = os.path.join(ROOT, "container", "scripts")
CASES = os.path.join(ROOT, "tests", "support", "fixtures", "stuck", "cases.json")

spec = importlib.util.spec_from_file_location("swarmbox_agents", os.path.join(SCRIPTS, "swarmbox_agents.py"))
A = importlib.util.module_from_spec(spec)
spec.loader.exec_module(A)

with open(CASES, encoding="utf-8") as _f:
    VEC = json.load(_f)

def replay(case):
    """A case of VEC["activity"] through next_seen and stuck_of, as swarmbox-tabs looks at a tab: herdr-core's status_ms
    moves only with the state."""
    cur = sms = seen = None
    out = []
    for now, st, want in case["steps"]:
        if st:
            if (cur or {}).get("state") != st.get("state"):
                sms = now
            cur = st
        if want == "unseen":
            out.append("unseen")
            continue
        seen = A.next_seen(seen, cur, sms, now)
        out.append(A.stuck_of(cur, sms, None, now, 60000, seen["ms"]))
    return out


class Binding:
    """A run folder with the session bindings the statusline writes: <run>/tabs/<tab>.session.json naming a transcript."""

    def __init__(self, test):
        self.run = tempfile.mkdtemp(prefix="sbstuck-")
        test.addCleanup(shutil.rmtree, self.run, True)
        os.makedirs(os.path.join(self.run, "tabs"))

    def bind(self, tab, mtime_s=None, transcript=True):
        tp = os.path.join(self.run, "%s.jsonl" % tab)
        if transcript:
            with open(tp, "w") as f:
                f.write("{}\n")
            if mtime_s is not None:
                os.utime(tp, (mtime_s, mtime_s))
        with open(os.path.join(self.run, "tabs", "%s.session.json" % tab), "w") as f:
            json.dump({"tab": tab, "session_id": "s-" + tab, "transcript_path": tp}, f)
        return tp


class TestVectors(unittest.TestCase):
    def setUp(self):
        self.b = Binding(self)
        self.b.bind("t1", mtime_s=1700000000)
        self.b.bind("t2", transcript=False)                         # a binding whose transcript is gone
        with open(os.path.join(self.b.run, "tabs", "t3.session.json"), "w") as f:
            f.write("not json")
        self.tabs = ["t1", "t2", "t3", "t9", "../etc/passwd", ""]
        self.want_mtime = [1700000000000, None, None, None, None, None]

    def python_results(self):
        return {
            "threshold": [A.stuck_threshold_ms({} if env is None else {"SWARMBOX_STUCK_MINUTES": env}, minutes) for env, minutes, _ in VEC["threshold"]],
            "stuck": [A.stuck_of(st, sms, ams, now, th) for st, sms, ams, now, th, _ in VEC["stuck"]],
            "mtime": [A.transcript_mtime_ms(tab, {"SB_RUN_DIR": self.b.run}) for tab in self.tabs],
            "activity": [replay(c) for c in VEC["activity"]],
        }

    def check(self, got, who):
        self.assertEqual(got["threshold"], [w for _, _, w in VEC["threshold"]], who)
        self.assertEqual(got["stuck"], [w for *_, w in VEC["stuck"]], who)
        self.assertEqual(got["mtime"], self.want_mtime, who)
        for case, steps in zip(VEC["activity"], got["activity"]):
            self.assertEqual(steps, [w for *_, w in case["steps"]], "%s: %s" % (who, case["name"]))

    def test_python_meets_the_vectors(self):
        self.check(self.python_results(), "python")


class TestTabsCli(unittest.TestCase):
    def setUp(self):
        self.ft = FakeHc()
        self.addCleanup(self.ft.close)
        now = int(time.time() * 1000)
        old = now - 30 * 60 * 1000
        self.ft.term("t1", "quiet", status={"state": "working", "app": "claude"}, reported=True, status_ms=old)
        self.ft.term("t2", "busy", status={"state": "working", "app": "claude"}, reported=True, status_ms=old)
        self.ft.term("t3", "waiting", status={"state": "idle", "app": "claude"}, reported=True, status_ms=old)
        self.ft.term("t4", "fresh", status={"state": "working", "app": "claude"}, reported=True, status_ms=now)
        self.ft.term("t5", "shell")
        self.ft.save()
        # t2's transcript was written a moment ago: the agent is busy, not stuck
        tp = os.path.join(self.ft.dir, "t2.jsonl")
        with open(tp, "w") as f:
            f.write("{}\n")
        os.makedirs(os.path.join(self.ft.dir, "tabs"), exist_ok=True)
        with open(os.path.join(self.ft.dir, "tabs", "t2.session.json"), "w") as f:
            json.dump({"session_id": "s2", "transcript_path": tp}, f)
        self.old = old

    def cli(self, *args, **env):
        """`swarmbox-tabs ARGS` in this process, against the same fake."""
        main, out, err = type(self.ft.driver()).list_tabs.__globals__["main"], io.StringIO(), io.StringIO()
        with mock.patch.dict(os.environ, self.ft.env(**env), clear=True), contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            rc = main(list(args))
        return rc, json.loads(out.getvalue()), err.getvalue()

    def test_list_marks_only_the_working_agent_silent_past_the_threshold(self):
        rows = {r["tab"]: r for r in self.ft.driver().list_tabs()}
        self.assertEqual(rows["t1"]["stuck"]["since_ms"], self.old)
        self.assertGreaterEqual(rows["t1"]["stuck"]["idle_s"], 30 * 60 - 5)
        for tab in ("t2", "t3", "t4", "t5"):
            self.assertNotIn("stuck", rows[tab], tab)

    def test_the_stuck_command_lists_them_and_takes_a_threshold(self):
        rc, out, err = self.ft.cli("stuck")
        self.assertEqual((rc, [r["tab"] for r in out]), (0, ["t1"]), err)
        rc, out, _ = self.cli("stuck", "--minutes", "60")
        self.assertEqual((rc, out), (0, []))
        rc, out, _ = self.cli("stuck", SWARMBOX_STUCK_MINUTES="0")
        self.assertEqual((rc, out), (0, []), "0 turns the detector off")
        rc, out, _ = self.cli("stuck", "--minutes", "0")
        self.assertEqual((rc, out["err"]), (2, "usage"))

    def test_a_new_progress_between_two_lists_is_activity(self):
        # herdr-core keeps the first report's status_ms; the new progress is seen through <run>/tabs/t1.status-seen.json
        self.assertIn("stuck", self.ft.driver().list_tabs()[0])
        with self.ft.change() as state:
            state["terminals"][0]["status"]["progress"] = 40
        rows = {r["tab"]: r for r in self.ft.driver().list_tabs()}
        self.assertNotIn("stuck", rows["t1"])

    def test_the_detector_never_acts_on_a_tab(self):
        self.ft.driver().list_tabs()
        self.assertEqual(self.cli("stuck")[0], 0)
        acting = [a for _, a in self.ft.calls() if a[:1] and a[0] not in ("ls", "get")]
        self.assertEqual(acting, [])


if __name__ == "__main__":
    unittest.main()
