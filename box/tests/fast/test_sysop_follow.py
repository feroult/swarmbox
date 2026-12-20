"""The Studio goes to the agent the Sysop just prompted (public/app/sysop-follow.js, wired in sysop-chat.js onSysopEvents): a live
call.end that names the tab it typed into (`prompted`) closes the phone's Sysop sheet, shows that agent and its newest lines; on a desktop
the side panel stays. It never takes the page from the user: not for a timer's run, a replay, a hidden page, a closed Sysop, a tab the page
does not list, nor (desktop) while a terminal has the keys and the agent is another tab.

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
const { promptedTab, followPrompt } = await import('./sysop-follow.js');
// what followPrompt did, in order; frame() runs its callback at once
function run(over = {}) {
  const did = [];
  const env = {
    source: 'web', hidden: false, mobile: true, sheetOpen: true, panelOpen: false, terminalFocused: false, activeId: 't1',
    known: (a) => ['t1', 't2'].includes(a),
    closeSheet: () => did.push('closeSheet'), exitFocus: () => did.push('exitFocus'), reveal: (a) => did.push('reveal ' + a),
    connect: (a) => did.push('connect ' + a), jumpToLive: () => did.push('jump'), focusTerminal: () => did.push('focus'),
    frame: (fn) => fn(),
    ...over,
  };
  const went = followPrompt(over.address === undefined ? 't2' : over.address, env);
  return { went, did };
}
const out = {
  phone: run(),
  phoneClosed: run({ sheetOpen: false }),
  desktop: run({ mobile: false, panelOpen: true }),
  desktopClosed: run({ mobile: false, panelOpen: false }),
  desktopTyping: run({ mobile: false, panelOpen: true, terminalFocused: true }),
  desktopTypingSame: run({ mobile: false, panelOpen: true, terminalFocused: true, activeId: 't2' }),
  schedule: run({ source: 'schedule' }),
  trigger: run({ source: 'trigger' }),
  voice: run({ source: 'voice' }),
  hidden: run({ hidden: true }),
  unknown: run({ address: 't9' }),
  tabs: [
    { type: 'call.end', fn: 'run', ok: true, prompted: 't2' },
    { type: 'call.end', fn: 'run', ok: false, prompted: 't2' },
    { type: 'call.end', fn: 'run', ok: true },
    { type: 'call', fn: 'run', prompted: 't2' },
    { type: 'call.end', fn: 'run', ok: true, prompted: 2 },
  ].map(promptedTab),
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
registerActions({
  isMobileLayout: () => true,
  setMobileSysop: (open) => { did.push('sheet ' + open); dom.appEl.dataset.mobileSysop = open ? '1' : '0'; },
  exitSysopFocus: () => did.push('exitFocus'),
  revealTab: (a) => did.push('reveal ' + a),
  connectPty: (a) => { did.push('connect ' + a); state.activeId = a; },
  jumpToLive: () => did.push('jump'),
  focusTerminalIfDesktop: () => {},
});
state.terminals = [{ address: 't1' }, { address: 't2' }];
state.activeId = 't1';
dom.appEl.dataset.mobileSysop = '1';
const end = (seq, prompted) => ({ seq, type: 'call.end', id: 'c' + seq, fn: 'run', ok: true, summary: 'sent.', prompted });
const steps = {};
// a page that connects in the middle of the goal gets what happened so far as a replay: it does not move
chat.onSysopEvents({ gid: 'g1', replay: true, events: [end(1, 't2')] });
await settle();
steps.replay = did.splice(0);
// live: the sheet closes, the agent shows, its newest lines; the same event again (a push that overlaps) does nothing more
chat.onSysopEvents({ gid: 'g1', events: [{ seq: 2, type: 'call', id: 'c2', fn: 'run', args: { tab: 't2', command: 'fix it' } }, end(3, 't2')] });
await settle();
chat.onSysopEvents({ gid: 'g1', events: [end(3, 't2')] });
await settle();
steps.live = did.splice(0);
// the sheet is closed now: the next prompt of the goal leaves the page where the user is
chat.onSysopEvents({ gid: 'g1', events: [end(4, 't1')] });
await settle();
steps.closed = did.splice(0);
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
        self.assertEqual(self.got["phone"], {"went": True, "did": ["closeSheet", "reveal t2", "connect t2", "jump", "jump", "focus"]})

    def test_on_a_desktop_the_side_panel_stays_and_a_sysop_in_focus_steps_aside(self):
        self.assertEqual(self.got["desktop"], {"went": True, "did": ["exitFocus", "reveal t2", "connect t2", "jump", "jump", "focus"]})

    def test_a_desktop_terminal_with_the_keys_keeps_them_unless_it_is_the_agent_itself(self):
        self.assertEqual(self.got["desktopTyping"], {"went": False, "did": []})
        self.assertEqual(self.got["desktopTypingSame"], {"went": True, "did": ["exitFocus", "reveal t2", "jump", "jump", "focus"]})

    def test_a_closed_sysop_leaves_the_page_where_it_is(self):
        self.assertEqual(self.got["phoneClosed"], {"went": False, "did": []})
        self.assertEqual(self.got["desktopClosed"], {"went": False, "did": []})

    def test_a_timer_run_a_hidden_page_or_an_unknown_tab_leave_it_too(self):
        for case in ("schedule", "trigger", "hidden", "unknown"):
            self.assertEqual(self.got[case], {"went": False, "did": []}, case)
        self.assertTrue(self.got["voice"]["went"], "a spoken goal is the user's")

    def test_only_a_successful_end_that_names_a_tab_is_a_prompt(self):
        self.assertEqual(self.got["tabs"], ["t2", "", "", "", ""])

    def test_the_panel_follows_a_live_prompt_once_and_never_a_replay(self):
        steps = labels.run_node(self, WIRED, dom_extra=labels.LIVE_DOM + WIRED_DOM)
        self.assertEqual(steps["replay"], [])
        self.assertEqual(steps["live"], ["sheet false", "reveal t2", "connect t2", "jump", "jump"])
        self.assertEqual(steps["closed"], [])


if __name__ == "__main__":
    unittest.main()
