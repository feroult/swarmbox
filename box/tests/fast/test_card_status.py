"""What an agent card says (public/app/card-status.js): the agent axis, the work axis, the next step, and when a worktree tab's status
is read again. Table-driven over the matrix of ~/cards-taxonomy.md: one test per function, one subTest per row.

Real program: the ES module run directly under Node.
Run with: python3 -W error tests/fast/test_card_status.py
"""
import json
import os
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

APP = os.path.join(ROOT, "container", "web", "herdr", "public", "app")

# a `swarmbox-worktree status` answer, with only what the case changes
WT = {"ok": True, "base": "main", "dirty": False, "uncommitted_count": 0, "ahead": 0, "behind": 0, "can_merge": True,
      "conflict_files": [], "main_dirty": False}


def wt(**kw):
    d = dict(WT)
    d.update(kw)
    return d


# agentAxis(tState, {stuck, starting}) -> the agent axis. Precedence: needs you > error > stuck > starting > working > done > idle.
AGENT = [
    (("blocked", {}), "blocked"),
    (("error", {}), "error"),
    (("stalled", {}), "stuck"),                            # the sentinel's stalled and the stuck detector are one state
    (("working", {"stuck": True}), "stuck"),
    (("working", {}), "working"),
    (("idle", {"starting": True}), "starting"),
    (("done", {}), "done"),
    (("idle", {}), "idle"),
    (("done", {"stuck": True}), "done"),                   # the detector counts only while working
    (("idle", {"stuck": True}), "idle"),
    (("blocked", {"starting": True}), "blocked"),          # needing you wins over starting
    (("error", {"starting": True}), "error"),
    (("stalled", {"starting": True}), "stuck"),
    (("working", {"stuck": True, "starting": True}), "stuck"),
    (("working", {"starting": True}), "starting"),
    (("done", {"starting": True}), "starting"),
    (("", {}), "idle"),                                    # an unknown or missing state reads as idle
    (("bogus", {}), "idle"),
]

# agentTitle(agent, background) -> [tooltip key, n]: done and idle have their own words; idle with jobs left running says how many
TITLE = [
    (("done", 0), ["done", None]),
    (("idle", 0), ["idle", None]),
    (("idle", 2), ["idle_background", 2]),
    (("done", 2), ["done", None]),                         # only idle shows background jobs
    (("idle", None), ["idle", None]),
    (("idle", 1.5), ["idle", None]),                       # not a count
    (("idle", -1), ["idle", None]),
    (("working", 3), ["working", None]),
]

# workAxis(status) -> [key, n, base, behind, mainDirty, conflict files] or None. Precedence: dirty > conflict > unmerged > merged.
WORK = [
    (None, None),
    ("not a status", None),
    ({"error": "not_a_worktree"}, None),
    (wt(ok=False), None),
    (wt(), ["merged", 0, "main", 0, False, None]),         # new or merged: one git fact, "in main"
    (wt(behind=5), ["merged", 0, "main", 5, False, None]),  # behind alone is a detail of "in main"
    (wt(dirty=True, uncommitted_count=3), ["dirty", 3, "main", 0, False, None]),
    (wt(dirty=True), ["dirty", 1, "main", 0, False, None]),  # dirty with no count is still one file
    (wt(dirty=True, uncommitted_count=3, ahead=2), ["dirty", 3, "main", 0, False, None]),
    (wt(dirty=True, uncommitted_count=2, ahead=2, can_merge=False, conflict_files=["a.css"]), ["dirty", 2, "main", 0, False, None]),
    (wt(ahead=2, can_merge=False, conflict_files=["a.css", ""]), ["conflict", 2, "main", 0, False, ["a.css"]]),
    (wt(ahead=0, can_merge=False), ["merged", 0, "main", 0, False, None]),  # a conflict needs commits ahead
    (wt(ahead=4), ["unmerged", 4, "main", 0, False, None]),
    (wt(ahead=1, main_dirty=True), ["unmerged", 1, "main", 0, True, None]),  # a dirty base changes the next step, not the value
    (wt(ahead=1, behind=3, base="develop"), ["unmerged", 1, "develop", 3, False, None]),
    (wt(ahead=-2), ["merged", 0, "main", 0, False, None]),
]

# The work values the next step is taken from (the rows of the taxonomy's axis B)
WORK_OF = {
    "none": None,
    "dirty": wt(dirty=True, uncommitted_count=2),
    "dirty_ahead": wt(dirty=True, uncommitted_count=1, ahead=2, can_merge=False),
    "conflict": wt(ahead=1, can_merge=False, conflict_files=["a.css"]),
    "unmerged": wt(ahead=1),
    "unmerged_base_dirty": wt(ahead=1, main_dirty=True),
    "merged": wt(),
}
# nextStep(agent, workAxis(status)): every agent state × every work value -> the one next step (None: nothing to do but wait)
#              none    dirty     dirty_ahead conflict   unmerged  unmerged_base_dirty merged
NEXT = {
    "blocked":  ("blocked", "blocked", "blocked", "blocked", "blocked", "blocked", "blocked"),  # needing you beats any work
    "error":    ("error", "error", "error", "error", "error", "error", "error"),
    "stuck":    ("stuck", "stuck", "stuck", "stuck", "stuck", "stuck", "stuck"),
    "working":  (None, None, None, None, None, None, None),                                     # busy: the chip says its words
    "starting": (None, None, None, None, None, None, None),
    "done":     ("read", "commit", "commit", "resolve", "merge", "base_dirty", "close"),
    "idle":     (None, "commit", "commit", "resolve", "merge", "base_dirty", "close"),
}
WORK_COLUMNS = ("none", "dirty", "dirty_ahead", "conflict", "unmerged", "unmerged_base_dirty", "merged")

# wtStatusDue(entry, agent, now): first sight; never twice at once; a turn just ended; never mid-turn; then once a minute; at once
# when expired here (a merge that kept the tab), mid-turn too
DUE = [
    ((None, "idle", 0), True),
    (({"pending": True, "at": 0, "agent": "idle"}, "idle", 10 ** 9), False),
    (({"pending": True, "at": 0, "agent": "working"}, "done", 10 ** 9), False),
    (({"at": 1000, "agent": "working"}, "done", 1001), True),
    (({"at": 1000, "agent": "working"}, "idle", 1001), True),
    (({"at": 0, "agent": "working"}, "working", 10 ** 9), False),
    (({"at": 0, "agent": "idle"}, "working", 10 ** 9), False),
    (({"at": 1000, "agent": "idle"}, "idle", 1000 + 59999), False),
    (({"at": 1000, "agent": "idle"}, "idle", 1000 + 60000), True),
    (({"at": 1000, "agent": "done"}, "done", 1000 + 60000), True),
    (({"at": 1000, "agent": "idle", "stale": True}, "idle", 1001), True),
    (({"at": 1000, "agent": "working", "stale": True}, "working", 1001), True),
    (({"pending": True, "at": 1000, "agent": "idle", "stale": True}, "idle", 1001), False),
]

JS = r"""
import { agentAxis, agentTitle, AGENT_GLYPH, workAxis, nextStep, wtStatusDue, wtStatusOf, wtStatusVersion, expireWtStatus, WT_STATUS_TTL_MS, createUnseenTracker } from './card-status.js';
import TABS from './i18n/tabs.js';
const input = JSON.parse(process.argv[1]);
const out = {};
out.agent = input.agent.map(([s, o]) => agentAxis(s, o));
out.title = input.title.map(([a, bg]) => { const k = agentTitle(a, bg); return [k.key, k.vars.n ?? null]; });
// every tooltip agentTitle can name has its words (en-US; test_ui_i18n.py keeps the other locales in step)
out.titleMissing = [...Object.keys(AGENT_GLYPH), 'idle_background'].filter((k) => !(`agent_title_${k}` in TABS['en-US']));
out.work = input.work.map((st) => { const w = workAxis(st); return w && [w.key, w.n, w.base, w.behind, w.mainDirty, w.files ?? null]; });
out.next = input.next.map(([a, st]) => { const s = nextStep(a, workAxis(st)); return s && s.key; });
// every next step nextStep can name has its words
out.nextMissing = [...new Set(out.next.filter(Boolean))].filter((k) => !(`next_${k}` in TABS['en-US']));
out.due = input.due.map(([entry, agent, now]) => wtStatusDue(entry, agent, now));
out.ttl = WT_STATUS_TTL_MS;
// the cache: three tabs at once, two requests at a time, one redraw per change, nothing read mid-turn
const asked = [];
const release = [];
const fetchFn = (url) => { asked.push(url); return new Promise((res) => release.push(() => res({ ok: true, json: async () => input.wt }))); };
let changes = 0;
const onChange = () => { changes += 1; };
for (const a of ['t:1', 't:2', 't:3']) wtStatusOf(a, 'done', { fetchFn, onChange });
wtStatusOf('t:4', 'working', { fetchFn, onChange });
await new Promise((r) => setTimeout(r, 0));
out.firstWave = asked.length;
while (release.length) { release.shift()(); await new Promise((r) => setTimeout(r, 0)); }
out.asked = asked.map((u) => decodeURIComponent(u.split('/')[3]));
out.changes = changes;
out.version = wtStatusVersion();
out.known = wtStatusOf('t:1', 'done', { fetchFn, onChange }).ahead;
out.askedAgain = asked.length;
// merged and kept: the tab's fresh status is read again at once, and a merge while a read runs reads once more after it
const merged = { ...input.wt, ahead: 0 };
const fetchMerged = () => Promise.resolve({ ok: true, json: async () => merged });
expireWtStatus('t:2');
wtStatusOf('t:2', 'idle', { fetchFn: fetchMerged, onChange });
await new Promise((r) => setTimeout(r, 0));
await new Promise((r) => setTimeout(r, 0));
out.afterMerge = wtStatusOf('t:2', 'idle').ahead;
let midReads = 0;
const slow = () => { midReads += 1; return Promise.resolve({ ok: true, json: async () => input.wt }); };
expireWtStatus('t:3');
wtStatusOf('t:3', 'idle', { fetchFn: slow, onChange });
expireWtStatus('t:3');
await new Promise((r) => setTimeout(r, 0));
await new Promise((r) => setTimeout(r, 0));
wtStatusOf('t:3', 'idle', { fetchFn: slow, onChange });
await new Promise((r) => setTimeout(r, 0));
await new Promise((r) => setTimeout(r, 0));
out.midReads = midReads;
// a 404 (the tab or its worktree is gone) clears the chip instead of keeping the stale status
let goneChanges = 0;
const gone = () => Promise.resolve({ ok: false, status: 404, json: async () => ({ error: 'no_such_tab' }) });
wtStatusOf('t:1', 'done', { fetchFn: gone, onChange: () => { goneChanges += 1; }, now: Date.now() + WT_STATUS_TTL_MS });
await new Promise((r) => setTimeout(r, 0));
await new Promise((r) => setTimeout(r, 0));
out.afterGone = wtStatusOf('t:1', 'done');
out.goneChanges = goneChanges;
// unseen completion tracker: only tabs that finish while unfocused or hidden are marked, and visiting/resuming/closing clears them
const ut = createUnseenTracker();
const snap = (rows, opts) => { ut.update(rows.map(([address, axis]) => ({ address, axis })), opts); return ut.list(); };
out.unseen = [
  snap([['a', 'done'], ['b', 'working'], ['c', 'working']], { activeId: 'a', visible: true }),         // initial load: none
  snap([['a', 'done'], ['b', 'done'], ['c', 'idle']], { activeId: 'a', visible: true }),              // b,c finished in background
  snap([['a', 'done'], ['b', 'done'], ['c', 'idle']], { activeId: 'b', visible: true }),              // visited b -> only c remains
  snap([['a', 'done'], ['b', 'done'], ['c', 'working']], { activeId: 'b', visible: true }),           // c resumed work -> clears
  snap([['a', 'done'], ['b', 'working'], ['c', 'working']], { activeId: 'b', visible: false }),       // page hidden while b works
  snap([['a', 'done'], ['b', 'done'], ['c', 'working']], { activeId: 'b', visible: false }),          // b finished while page hidden
  snap([['a', 'done'], ['b', 'done'], ['c', 'working']], { activeId: 'b', visible: true }),           // page visible again on b -> clears
  snap([['a', 'done'], ['b', 'done'], ['c', 'done']], { activeId: 'b', visible: true }),              // c finished in background
  snap([['a', 'done'], ['b', 'done']], { activeId: 'b', visible: true }),                             // c closed -> pruned
];
console.log(JSON.stringify(out));
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class CardStatus(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.next_rows = [((agent, col), NEXT[agent][i]) for agent in NEXT for i, col in enumerate(WORK_COLUMNS)]
        cls.input = {
            "agent": [list(i) for i, _ in AGENT],
            "title": [list(i) for i, _ in TITLE],
            "work": [i for i, _ in WORK],
            "next": [[agent, WORK_OF[col]] for (agent, col), _ in cls.next_rows],
            "due": [list(i) for i, _ in DUE],
            "wt": wt(ahead=2),
        }
        r = subprocess.run(["node", "--input-type=module", "-e", JS, json.dumps(cls.input)], cwd=APP, capture_output=True, text=True,
                           timeout=30)
        if r.returncode != 0:
            raise AssertionError(r.stderr)
        cls.got = json.loads(r.stdout)

    def check_rows(self, rows, got):
        self.assertEqual(len(got), len(rows))
        for (given, want), value in zip(rows, got):
            with self.subTest(given=given):
                self.assertEqual(value, want)

    def test_agent_axis(self):
        self.check_rows(AGENT, self.got["agent"])

    def test_agent_title(self):
        self.check_rows(TITLE, self.got["title"])
        self.assertEqual(self.got["titleMissing"], [])

    def test_work_axis(self):
        self.check_rows(WORK, self.got["work"])

    def test_next_step(self):
        self.check_rows(self.next_rows, self.got["next"])
        self.assertEqual(self.got["nextMissing"], [])

    def test_when_a_status_is_read_again(self):
        self.assertEqual(self.got["ttl"], 60000)
        self.check_rows(DUE, self.got["due"])

    def test_cache_reads_two_at_a_time_and_redraws_on_change(self):
        g = self.got
        self.assertEqual(g["firstWave"], 2)
        self.assertEqual(g["asked"], ["t:1", "t:2", "t:3", "t:4"])
        self.assertEqual(g["changes"], 4)
        self.assertEqual(g["version"], 4)
        self.assertEqual(g["known"], 2)
        self.assertEqual(g["askedAgain"], 4)   # a fresh status is not read again

    def test_a_merge_that_keeps_the_tab_reads_its_status_again(self):
        self.assertEqual(self.got["afterMerge"], 0)
        self.assertEqual(self.got["midReads"], 2)

    def test_a_404_clears_the_stale_status(self):
        self.assertIsNone(self.got["afterGone"])
        self.assertEqual(self.got["goneChanges"], 1)

    def test_unseen_tracker_marks_background_completions_and_clears_on_visit(self):
        self.assertEqual(self.got["unseen"], [
            [],
            ["b", "c"],
            ["c"],
            [],
            [],
            ["b"],
            [],
            ["c"],
            [],
        ])


if __name__ == "__main__":
    unittest.main()
