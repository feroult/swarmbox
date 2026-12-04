"""What an agent card says (public/app/card-status.js): the agent axis, the work axis, the next step, and when a worktree tab's status
is read again.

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

JS = r"""
import { agentAxis, agentTitle, AGENT_GLYPH, workAxis, nextStep, wtStatusDue, wtStatusOf, wtStatusVersion, WT_STATUS_TTL_MS } from './card-status.js';
import TABS from './i18n/tabs.js';
const input = JSON.parse(process.argv[1]);
const out = {};
out.agent = input.agent.map(([s, o]) => agentAxis(s, o));
out.title = input.title.map(([a, bg]) => { const k = agentTitle(a, bg); return [k.key, k.vars.n ?? null]; });
// every tooltip agentTitle can name has its words (en-US; test_ui_i18n.py keeps the other locales in step)
out.titleMissing = [...Object.keys(AGENT_GLYPH), 'idle_background'].filter((k) => !(`agent_title_${k}` in TABS['en-US']));
out.work = input.work.map((st) => { const w = workAxis(st); return w && [w.key, w.n]; });
out.next = input.next.map(([a, st]) => { const s = nextStep(a, workAxis(st)); return s && s.key; });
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
console.log(JSON.stringify(out));
"""


def wt(**kw):
    d = dict(WT)
    d.update(kw)
    return d


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class CardStatus(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.input = {
            "agent": [["blocked", {}], ["error", {}], ["stalled", {}], ["working", {"stuck": True}], ["working", {}],
                      ["idle", {"starting": True}], ["done", {}], ["idle", {}], ["done", {"stuck": True}], ["blocked", {"starting": True}]],
            "title": [["done", 0], ["idle", 0], ["idle", 2], ["done", 2], ["idle", None]],
            "work": [None, {"error": "not_a_worktree"}, wt(dirty=True, uncommitted_count=3, ahead=2), wt(dirty=True),
                     wt(ahead=2, can_merge=False, conflict_files=["a.css"]), wt(ahead=4), wt(behind=5), wt()],
            "next": [["blocked", wt(dirty=True)], ["error", None], ["stuck", wt(ahead=1)], ["working", wt(dirty=True)],
                     ["starting", None], ["done", wt(dirty=True)], ["idle", wt(ahead=1, can_merge=False)], ["done", wt(ahead=1)],
                     ["idle", wt(ahead=1, main_dirty=True)], ["idle", wt()], ["done", None], ["idle", None]],
            "due": [[None, "idle", 0], [{"pending": True, "at": 0, "agent": "idle"}, "idle", 10 ** 9],
                    [{"at": 1000, "agent": "working"}, "done", 1001], [{"at": 0, "agent": "working"}, "working", 10 ** 9],
                    [{"at": 1000, "agent": "idle"}, "idle", 1000 + 59999], [{"at": 1000, "agent": "idle"}, "idle", 1000 + 60000]],
            "wt": wt(ahead=2),
        }
        r = subprocess.run(["node", "--input-type=module", "-e", JS, json.dumps(cls.input)], cwd=APP, capture_output=True, text=True,
                           timeout=30)
        if r.returncode != 0:
            raise AssertionError(r.stderr)
        cls.got = json.loads(r.stdout)

    def test_agent_axis(self):
        # stalled and the stuck detector are one state; needing you or an error wins over starting; stuck only while working
        self.assertEqual(self.got["agent"], ["blocked", "error", "stuck", "stuck", "working", "starting", "done", "idle", "done",
                                             "blocked"])

    def test_agent_title(self):
        # done and idle get their own words; idle with background jobs (IDLE ⟳n) says its turn is over and how many still run
        self.assertEqual(self.got["title"], [["done", None], ["idle", None], ["idle_background", 2], ["done", None], ["idle", None]])
        self.assertEqual(self.got["titleMissing"], [])

    def test_work_axis(self):
        # dirty wins over commits ahead; a conflict needs commits ahead; behind alone is still "in base"
        self.assertEqual(self.got["work"], [None, None, ["dirty", 3], ["dirty", 1], ["conflict", 2], ["unmerged", 4], ["merged", 0],
                                            ["merged", 0]])

    def test_next_step(self):
        self.assertEqual(self.got["next"], ["blocked", "error", "stuck", None, None, "commit", "resolve", "merge", "base_dirty",
                                            "close", "read", None])

    def test_when_a_status_is_read_again(self):
        self.assertEqual(self.got["ttl"], 60000)
        # first sight; never twice at once; a turn just ended; never mid-turn; then once a minute
        self.assertEqual(self.got["due"], [True, False, True, False, False, True])

    def test_cache_reads_two_at_a_time_and_redraws_on_change(self):
        g = self.got
        self.assertEqual(g["firstWave"], 2)
        self.assertEqual(g["asked"], ["t:1", "t:2", "t:3", "t:4"])
        self.assertEqual(g["changes"], 4)
        self.assertEqual(g["version"], 4)
        self.assertEqual(g["known"], 2)
        self.assertEqual(g["askedAgain"], 4)   # a fresh status is not read again


if __name__ == "__main__":
    unittest.main()
