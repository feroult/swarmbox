"""A long loop keeps the user's words (G35): 8 hours of a 1-minute schedule (480 quiet runs) and 3 questions of the user. The service's
prune keeps the user's goals and the ends of each range of runs, the store sends the runs as ranges with true counts, and the phone gets
the same window.

Run: python3 tests/fast/test_sysop_long_loop.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import contract  # noqa: E402
import sysop_support  # noqa: E402,F401  (the sysop library path)
from helpers import ROOT  # noqa: E402
from swarmbox_sysop import service  # noqa: E402

HERDR = os.path.join(ROOT, "container", "web", "herdr")
QUESTIONS = {60: "how is alpha?", 240: "is beta done?", 420: "anything new on the merge?"}   # asked after these runs


def write_loop(goals, now):
    """480 quiet runs of 'Watch', one a minute, and a question after runs 60, 240 and 420; each folder's mtime is when it ended."""
    def put(gid, g):
        d = os.path.join(goals, gid)
        os.makedirs(d)
        with open(os.path.join(d, "state.json"), "w", encoding="utf-8") as f:
            json.dump(g, f)
        os.utime(d, (g["ended"], g["ended"]))
    for n in range(1, 481):
        t = now - (481 - n) * 60
        calls = [{"t": t + 1, "tool": "box_state", "args": {}, "ok": True, "is_error": False, "summary": "x" * 200}]
        put("a1-%03d" % n, {"id": "a1-%03d" % n, "source": "schedule", "session": "default", "automation": "a1", "automation_name": "Watch",
                            "run": n, "every": 60, "text": "[automation a1 (every 1 min, run %d)]\nlook at alpha and beta" % n,
                            "state": "done", "quiet": True, "created": t, "started": t, "ended": t + 5, "summary": "Nothing new.",
                            "calls": calls, "say": []})
        if n in QUESTIONS:
            put("u%03d" % n, {"id": "u%03d" % n, "source": "web", "session": "default", "text": QUESTIONS[n], "state": "done",
                              "created": t + 30, "started": t + 30, "ended": t + 40, "summary": "Answer to: " + QUESTIONS[n],
                              "calls": [], "say": []})


def read(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def prune(goals, now):
    entries = sorted(((n, os.path.getmtime(os.path.join(goals, n)), read(os.path.join(goals, n, "state.json"))) for n in os.listdir(goals)),
                     key=lambda e: (e[1], e[0]))
    for name in service.prune_plan(entries, now):
        shutil.rmtree(os.path.join(goals, name))


@unittest.skipUnless(shutil.which("node"), "needs node")
class LongLoop(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-long-loop-")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.sysop = os.path.join(self.tmp, "state", "swarmbox", "sysop")
        self.goals = os.path.join(self.sysop, "goals")
        self.now = time.time()
        write_loop(self.goals, self.now)
        hist = [{"run": 431 + i, "goal": "a1-%03d" % (431 + i), "t": self.now - (50 - i) * 60, "state": "done", "quiet": True,
                 "summary": "Nothing new."} for i in range(50)]
        with open(os.path.join(self.sysop, "automations.json"), "w", encoding="utf-8") as f:
            json.dump({"seq": 1, "items": [{"id": "a1", "kind": "schedule", "state": "active", "name": "Watch", "prompt": "look at alpha and beta",
                                            "every": 60, "runs": 480, "next": self.now + 30, "history": hist}]}, f)
        os.makedirs(os.path.join(self.tmp, "run", "sysop"))
        with open(os.path.join(self.tmp, "run", "sysop", "status.json"), "w", encoding="utf-8") as f:
            json.dump({"pid": os.getpid(), "bus": "connected", "current": "", "queue": []}, f)

    def node(self, js):
        env = dict(os.environ, SB_RUN_DIR=os.path.join(self.tmp, "run"), XDG_STATE_HOME=os.path.join(self.tmp, "state"), HOME=self.tmp)
        p = subprocess.run(["node", "--input-type=module", "-e", js], capture_output=True, text=True, env=env, timeout=30)
        self.assertEqual(p.returncode, 0, p.stderr)
        return json.loads(p.stdout)

    def test_the_users_goals_outlive_480_timer_runs_and_only_the_ends_of_each_range_stay(self):
        prune(self.goals, self.now)
        names = set(os.listdir(self.goals))
        self.assertTrue({"u060", "u240", "u420"} <= names)
        ends = {"a1-001", "a1-060", "a1-061", "a1-240", "a1-241", "a1-420", "a1-421"}           # the first and last runs of each stretch
        self.assertEqual({n for n in names if n.startswith("a1-")} - ends, {"a1-%03d" % n for n in range(431, 481)})   # and the newest 50

    def test_the_snapshot_holds_the_users_turns_and_the_runs_as_ranges_with_true_counts_under_150_kb(self):
        prune(self.goals, self.now)
        got = self.node(r"""
import { readSysopSnapshot } from %s;
import { mobileSnapshot } from %s;
const s = readSysopSnapshot([]);
const phone = mobileSnapshot({ home: '/home/agent', terminals: [], sysop: s }, { seq: 'e1:1', now: Date.now(), env: {} });
console.log(JSON.stringify({ bytes: Buffer.byteLength(JSON.stringify(s)), phone,
  turns: s.turns.map((t) => [t.id, t.run || t.reply, t.folded || 0]) }));
""" % (json.dumps(os.path.join(HERDR, "sysop-store.mjs")), json.dumps(os.path.join(HERDR, "mobile-dto.mjs"))))
        self.assertEqual(got["turns"], [
            ["a1-001", 1, 0], ["a1-060", 60, 58], ["u060", "Answer to: how is alpha?", 0],
            ["a1-061", 61, 0], ["a1-240", 240, 178], ["u240", "Answer to: is beta done?", 0],
            ["a1-241", 241, 0], ["a1-420", 420, 178], ["u420", "Answer to: anything new on the merge?", 0],
            ["a1-421", 421, 0], ["a1-480", 480, 58]])
        self.assertLess(got["bytes"], 150 * 1024, got["bytes"])
        self.assertEqual([g["goal_id"] for g in got["phone"]["sysop"]["goals"]], [t[0] for t in got["turns"]])   # the same window
        self.assertEqual(contract.errors("snapshot", got["phone"]), [])

    def test_the_phone_drops_quiet_runs_before_the_users_turns(self):
        got = self.node(r"""
import { phoneWindow } from %s;
const run = (n) => ({ id: 'r' + n, automation: 'a1', state: 'done', quiet: true });
const turns = [{ id: 'u1', state: 'done' }, ...Array.from({ length: 20 }, (_, i) => run(i + 1)), { id: 'u2', state: 'done' }, run(21)];
console.log(JSON.stringify(phoneWindow(turns).map((t) => t.id)));
""" % json.dumps(os.path.join(HERDR, "mobile-dto.mjs")))
        self.assertEqual(len(got), 15)
        self.assertEqual((got[0], got[-2], got[-1]), ("u1", "u2", "r21"))


if __name__ == "__main__":
    unittest.main(verbosity=2)
