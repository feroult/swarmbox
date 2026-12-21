"""The Studio goes to the tab the Sysop types into (public/app/sysop-follow.js, wired in sysop-chat.js onSysopEvents): a live `typing`,
sent just before the text, closes the phone's Sysop sheet, shows that agent or shell and its newest lines. A desktop
never moves, whatever its panel and focus. Nor does a phone for a timer's run, a replay, a hidden page, a closed sheet or a tab the page
does not list.

Real programs: the module under Node with a recording env; the wiring through sysop-chat.js over test_sysop_labels.py's fake document.
Run: python3 -W error tests/fast/test_sysop_follow.py
"""
import json
import os
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402
import test_sysop_labels as labels  # noqa: E402

APP = os.path.join(ROOT, "container", "web", "herdr", "public", "app")

PURE = r"""
const { typingTab, followPrompt } = await import('./sysop-follow.js');
// what followPrompt did, in order; frame() runs its callback at once
function run(over = {}) {
  const did = [];
  const env = {
    source: 'web', hidden: false, mobile: true, sheetOpen: true, activeId: 't1',
    known: (a) => ['t1', 't2'].includes(a),
    closeSheet: () => did.push('closeSheet'), reveal: (a) => did.push('reveal ' + a),
    connect: (a) => did.push('connect ' + a), jumpToLive: () => did.push('jump'),
    frame: (fn) => fn(),
    ...over,
  };
  const went = followPrompt(over.address === undefined ? 't2' : over.address, env);
  return { went, did };
}
const out = {
  phone: run(),
  phoneClosed: run({ sheetOpen: false }),
  phoneSame: run({ activeId: 't2' }),
  // a desktop page: its Sysop panel open or closed, the agent another tab or the one shown
  desktop: [run({ mobile: false }), run({ mobile: false, sheetOpen: false }), run({ mobile: false, activeId: 't2' })],
  schedule: run({ source: 'schedule' }),
  trigger: run({ source: 'trigger' }),
  voice: run({ source: 'voice' }),
  hidden: run({ hidden: true }),
  unknown: run({ address: 't9' }),
  tabs: [
    { type: 'typing', id: 'c1', tab: 't2' },
    { type: 'call', fn: 'run', tab: 't2' },
    { type: 'typing', id: 'c1', tab: 2 },
  ].map(typingTab),
};
console.log(JSON.stringify(out));
"""

# the page's #app (state.js reads it at import) and its terminal area, before the panel's modules load
WIRED_DOM = r"""
for (const id of ['app', 'term-wrap']) { const el = new El0('div'); el.id = id; body.appendChild(el); }
"""

WIRED = r"""
const { registerActions, dom } = await import('./state.js');
const did = [];
let mobile = false;
registerActions({
  isMobileLayout: () => mobile,
  setMobileSysop: (open) => { did.push('sheet ' + open); dom.appEl.dataset.mobileSysop = open ? '1' : '0'; },
  exitSysopFocus: () => did.push('exitFocus'),
  revealTab: (a) => did.push('reveal ' + a),
  connectPty: (a) => { did.push('connect ' + a); state.activeId = a; },
  jumpToLive: () => did.push('jump'),
  focusTerminalIfDesktop: () => {},
});
state.terminals = [{ address: 't1' }, { address: 't2' }];
state.activeId = 't1';
dom.appEl.dataset.sysopOpen = '1';
const typing = (seq, tab) => ({ seq, type: 'typing', id: 'c' + tab, tab });
const end = (seq, tab) => ({ seq, type: 'call.end', id: 'c' + tab, fn: 'run', ok: true, summary: 'sent.' });
const steps = {};
// a desktop page with its Sysop panel open, the composer in hand: a live prompt leaves it as it was
document.getElementById('goal-input').focus();
chat.onSysopEvents({ gid: 'g0', events: [typing(1, 't2')] });
await settle();
steps.desktop = { did: did.splice(0), active: state.activeId, panel: dom.appEl.dataset.sysopOpen };
mobile = true;
dom.appEl.dataset.mobileSysop = '1';
// a page that connects in the middle of the goal gets what happened so far as a replay: it does not move
chat.onSysopEvents({ gid: 'g1', replay: true, events: [typing(1, 't2')] });
await settle();
steps.replay = did.splice(0);
// live: the sheet closes, the agent shows, its newest lines; the same event again (a push that overlaps) does nothing more
chat.onSysopEvents({ gid: 'g1', events: [{ seq: 2, type: 'call', id: 'c2', fn: 'run', args: { tab: 't2', command: 'fix it' } }, typing(3, 't2')] });
await settle();
chat.onSysopEvents({ gid: 'g1', events: [typing(3, 't2')] });
await settle();
steps.live = did.splice(0);
// the sheet is closed now: the next prompt of the goal leaves the page where the user is
chat.onSysopEvents({ gid: 'g1', events: [typing(4, 't1')] });
await settle();
steps.closed = did.splice(0);
// the sheet opened again while the run settles: its end does not close it
dom.appEl.dataset.mobileSysop = '1';
chat.onSysopEvents({ gid: 'g1', events: [end(5, 't1')] });
await settle();
steps.reopened = did.splice(0);
// a tab opened a moment ago, not listed yet: the page goes there when its run ends
chat.onSysopEvents({ gid: 'g1', events: [typing(6, 't3')] });
await settle();
steps.unlisted = did.splice(0);
state.terminals = [...state.terminals, { address: 't3' }];
chat.onSysopEvents({ gid: 'g1', events: [end(7, 't3')] });
await settle();
steps.listed = did.splice(0);
console.log(JSON.stringify(steps));
process.exit(0);
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Follow(unittest.TestCase):
    got = None

    @classmethod
    def setUpClass(cls):
        r = subprocess.run(["node", "--input-type=module", "-e", PURE], cwd=APP, capture_output=True, text=True, timeout=60)
        if r.returncode != 0:
            raise AssertionError(r.stderr)
        cls.got = json.loads(r.stdout.strip().splitlines()[-1])

    def test_on_a_phone_the_sheet_closes_and_the_agent_shows_its_newest_lines(self):
        self.assertEqual(self.got["phone"], {"went": True, "did": ["closeSheet", "reveal t2", "connect t2", "jump", "jump"]})
        self.assertEqual(self.got["phoneSame"], {"went": True, "did": ["closeSheet", "reveal t2", "jump", "jump"]})

    def test_a_desktop_never_moves(self):
        self.assertEqual(self.got["desktop"], [{"went": False, "did": []}] * 3)

    def test_a_closed_sheet_leaves_the_phone_where_it_is(self):
        self.assertEqual(self.got["phoneClosed"], {"went": False, "did": []})

    def test_a_timer_run_a_hidden_page_or_an_unknown_tab_leave_it_too(self):
        for case in ("schedule", "trigger", "hidden", "unknown"):
            self.assertEqual(self.got[case], {"went": False, "did": []}, case)
        self.assertTrue(self.got["voice"]["went"], "a spoken goal is the user's")

    def test_only_a_typing_event_names_a_tab(self):
        self.assertEqual(self.got["tabs"], ["t2", "", ""])

    def test_a_phone_follows_a_live_prompt_once_never_a_replay_and_a_desktop_never(self):
        steps = labels.run_node(self, WIRED, dom_extra=labels.LIVE_DOM + WIRED_DOM)
        self.assertEqual(steps["desktop"], {"did": [], "active": "t1", "panel": "1"}, "a desktop never moves")
        self.assertEqual(steps["replay"], [])
        self.assertEqual(steps["live"], ["sheet false", "reveal t2", "connect t2", "jump", "jump"])
        self.assertEqual(steps["closed"], [])
        self.assertEqual(steps["reopened"], [])
        self.assertEqual(steps["unlisted"], [])
        self.assertEqual(steps["listed"], ["sheet false", "reveal t3", "connect t3", "jump", "jump"])


if __name__ == "__main__":
    unittest.main()
