"""One run, one time and one wording, on every surface (G75): a schedule's run is shown with the clock time it ended at in the chat (its
row's line, its news sub-line, its opened list), in Now (the last run, the opened runs) and in Events (the notify's run line), never the
time it started; and the sentence it sent the user with notify reads the same in the chat, in Now and in Events.

Real programs: the gateway's store (sysop-store.mjs readSysopSnapshot) over a sysop state folder, then the panel's three modules under Node,
over the small fake document of test_sysop_labels.py, fed that one snapshot.
Run with: python3 -W error tests/fast/test_sysop_one_time.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_sysop_labels import DOM, APP, STORE  # noqa: E402
from test_sysop_mission import EXTRA  # noqa: E402

NOW = 1_800_000_000          # the fake document's clock (Date.now), on a minute
# each run starts 50 s into a minute and ends 20 s into the next: a page that shows `started` says another minute
RUNS = [(1, NOW - 600), (2, NOW - 420), (3, NOW - 240)]
NEWS = 'Watch: `beta` now shows "build failed: 3 tests red".'


def state_folder(test):
    tmp = tempfile.mkdtemp(prefix="swarmbox-test-onetime-")
    test.addCleanup(shutil.rmtree, tmp, True)
    sysop = os.path.join(tmp, "state", "swarmbox", "sysop")
    history = []
    for n, minute in RUNS:
        started, ended = minute + 50, minute + 80
        news = n == 3
        g = {"source": "schedule", "automation": "a1", "automation_name": "Watch", "automation_kind": "schedule", "run": n, "every": 60,
             "text": "check alpha and beta", "state": "done", "created": started, "started": started, "ended": ended,
             "quiet": n == 2, "summary": ("Change in beta: it now shows the failure." if news else
                                          "Baseline saved: alpha and beta idle." if n == 1 else "")}
        if news:
            g["calls"] = [{"tool": "notify", "args": {"text": NEWS, "level": "info"}, "t": started + 10, "ok": True}]
        os.makedirs(os.path.join(sysop, "goals", "r%d" % n))
        with open(os.path.join(sysop, "goals", "r%d" % n, "state.json"), "w", encoding="utf-8") as f:
            json.dump(g, f)
        history.append({"run": n, "goal": "r%d" % n, "t": ended, "state": "done", "quiet": g["quiet"], "summary": g["summary"]})
    with open(os.path.join(sysop, "automations.json"), "w", encoding="utf-8") as f:
        json.dump({"items": [{"id": "a1", "kind": "schedule", "state": "active", "name": "Watch", "every": 60, "next": NOW + 60, "runs": 3,
                              "prompt": "check alpha and beta", "history": history}]}, f)
    # the sysop's notify event: sent at the run's 10th second (another minute than its end), with the goal that sent it
    with open(os.path.join(sysop, "system_events.jsonl"), "w", encoding="utf-8") as f:
        f.write(json.dumps({"id": "ev_1_ab", "ts": RUNS[2][1] + 60, "kind": "notify", "text": NEWS, "level": "info", "goal": "r3",
                            "source": "schedule"}) + "\n")
    os.makedirs(os.path.join(tmp, "run", "sysop"))
    with open(os.path.join(tmp, "run", "sysop", "status.json"), "w", encoding="utf-8") as f:
        json.dump({"pid": os.getpid(), "bus": "connected", "current": "", "queue": []}, f)
    return dict(os.environ, SB_RUN_DIR=os.path.join(tmp, "run"), XDG_STATE_HOME=os.path.join(tmp, "state"), HOME=tmp)


BODY = r"""
const { readSysopSnapshot } = await import(%(store)s);
const { fmtClock } = await import('./sysop-context.js');
{ const { createRequire } = await import('node:module'); const m = createRequire(process.cwd() + '/')('../tabrefs.js'); if (m && m.parse) window.SbTabRefs = m; }
await import('./sysop-mission.js');
state.agentReg = { list: [], byId: new Map(), byName: new Map(), shellNames: new Set(['bash']) };
state.terminals = [];
const snap = readSysopSnapshot([]);
const runs = %(runs)s;
const ended = Object.fromEntries(runs.map(([n, m]) => [n, fmtClock((m + 80) * 1000)]));
const started = Object.fromEntries(runs.map(([n, m]) => [n, fmtClock((m + 50) * 1000)]));
// the chat: the row's line, its news sub-line, and its opened list
const feed = document.getElementById('sysop-feed');
chat.renderSysopFeed(snap);
feed.querySelector('.run-line').click();
const row = feed.querySelector('.run-group');
const chatOut = { line: row.querySelector('.run-line').textContent, subAt: row.querySelector('.run-sub-at').textContent,
  news: row.querySelector('.run-sub-text').textContent, list: row.querySelectorAll('.run-list li .run-word').map((e) => e.textContent) };
// Now: the last run, then the opened runs
const box = document.getElementById('sysop-now');
state.sysopView = 'now'; events.setSysopView('now'); events.renderEvents(snap);
const nowLast = box.querySelector('.sysop-now-last').textContent.replace(/ /g, ' ');
box.querySelector('.sysop-now-toggle').click();
const nowRuns = box.querySelectorAll('.sysop-now-run').map((r) => ({ t: r.querySelector('.sysop-now-run-t').textContent,
  w: r.querySelector('.sysop-now-run-w').textContent }));
// Events: the notify, its run, its time
events.setSysopView('events'); events.renderEvents(snap);
const ev = document.getElementById('sysop-events').querySelector('.sysop-auto-ev');
const sub = ev.querySelector('.sysop-sysev-sub');
const evOut = { sub: sub.textContent, text: ev.querySelector('.sysop-sysev-text').textContent.slice(0, -sub.textContent.length),
  title: ev.querySelector('.sysop-sysev-time').title };
console.log(JSON.stringify({ ended, started, chat: chatOut, nowLast, nowRuns, ev: evOut, goalIds: JSON.stringify(snap.events).includes('"goal"') }));
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class OneRunOneTime(unittest.TestCase):
    def test_the_chat_now_and_events_show_a_run_at_the_time_it_ended_and_its_news_in_the_same_words(self):
        env = state_folder(self)
        dom = DOM.replace("const { state } = await import('./state.js');", EXTRA + "const { state } = await import('./state.js');")
        body = BODY % {"store": json.dumps(STORE), "runs": json.dumps(RUNS)}
        r = subprocess.run(["node", "--input-type=module", "-e", dom + body], cwd=APP, env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(r.returncode, 0, r.stderr)
        got = json.loads(r.stdout.strip().splitlines()[-1])
        end, start = got["ended"], got["started"]
        self.assertNotEqual(end["3"], start["3"], "the fixture's runs end in another minute than they start")
        c = got["chat"]
        self.assertTrue(c["line"].rstrip("▸▾ ").endswith(end["3"]), c["line"])          # "… · last <when run 3 ended>"
        self.assertEqual(c["subAt"], end["3"])
        self.assertEqual(c["list"], ["run 1 · " + end["1"], "run 2 · " + end["2"]])      # run 3 is the sub-line, not listed again
        self.assertIn(" · %s · " % end["3"], got["nowLast"])
        self.assertEqual([x["t"] for x in got["nowRuns"]], [end["3"], end["2"], end["1"]])
        self.assertEqual(got["ev"]["sub"], "Watch · run 3 · " + end["3"])
        self.assertEqual(got["ev"]["title"], end["3"])
        for shown in (c["line"], c["subAt"], got["nowLast"], got["ev"]["sub"]):
            self.assertNotIn(start["3"], shown)
        # one wording: the notify's sentence, not the reply's account of it ("Change in beta: …")
        words = 'Watch: beta now shows "build failed: 3 tests red".'
        self.assertEqual(c["news"], words)
        self.assertEqual(got["ev"]["text"], words)
        self.assertEqual(got["nowRuns"][0]["w"], words)
        self.assertTrue(got["nowLast"].endswith(words), got["nowLast"])
        self.assertFalse(got["goalIds"], "the snapshot's events carry no goal id")

    def test_the_answer_of_a_follow_up_is_a_turn_and_its_quiet_or_running_one_a_row(self):
        """the sysop comes back with what the user asked for: folded in a row like a loop's run, the answer was not on the page"""
        env = state_folder(self)
        for n, extra in ((1, {"summary": "It fails on the clock."}), (2, {"summary": "Said already.", "quiet": True})):
            p = os.path.join(env["XDG_STATE_HOME"], "swarmbox", "sysop", "goals", "r%d" % n, "state.json")
            with open(p, encoding="utf-8") as f:
                g = json.load(f)
            g.update({"source": "trigger", "automation": "a%d" % (n + 1), "automation_kind": "trigger", "follow": True, "quiet": False}, **extra)
            with open(p, "w", encoding="utf-8") as f:
                json.dump(g, f)
        body = """
const { readSysopSnapshot } = await import(%s);
const turns = readSysopSnapshot([]).turns;
const shape = (list) => chat.foldRuns(list).map((x) => (x.row ? `row ${x.runs.map((r) => r.id)}` : `turn ${x.id}`));
console.log(JSON.stringify([shape(turns), shape([{ ...turns[0], running: true, state: 'running' }])]));
""" % json.dumps(STORE)
        r = subprocess.run(["node", "--input-type=module", "-e", DOM + body], cwd=APP, env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(r.returncode, 0, r.stderr)
        ended, live = json.loads(r.stdout.strip().splitlines()[-1])
        self.assertIn("turn r1", ended)
        self.assertNotIn("turn r2", ended)
        self.assertEqual(live, ["row r1"])


if __name__ == "__main__":
    unittest.main()
