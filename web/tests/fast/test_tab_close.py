"""Closing a tab in the Web Studio (web/app/tabs.js closeTab, web/app/worktrees.js requestCloseTab): a tab mid-turn arms its ✕
first and a second press ends it; an idle tab closes at once; a worktree with work to keep opens its popover before any arming.

Real programs: the page modules under node, with no page drawn and a fake fetch that records the calls.
Run with: python3 -W error tests/fast/test_tab_close.py
"""
import json
import os
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "box", "tests", "support"))
from helpers import WEB  # noqa: E402
from _node_runner import run_node_script  # noqa: E402

APP = os.path.join(WEB, "app")

# a working agent, an idle agent, an agent blocked on a dialog the sentinel saw, and an idle shell; a fetch that answers the worktree
# status from `globalThis.wt` and records every call
SETUP = r"""
const node = () => ({
  style: { setProperty() {} }, dataset: {}, classList: { add() {}, remove() {}, toggle() {} },
  setAttribute() {}, addEventListener() {}, append() {}, appendChild() {}, prepend() {}, querySelector: () => null,
});
globalThis.document = { activeElement: null, getElementById: () => null, createElement: node, querySelector: () => null, querySelectorAll: () => [] };
const calls = [];
globalThis.wt = { dirty: false, ahead: 0 };
globalThis.fetch = async (url, opts = {}) => {
  const { action } = JSON.parse(opts.body || '{}');
  if (opts.method !== 'POST' && !url.startsWith('/box/v1/worktrees/status')) return { ok: true, json: async () => ({ state: { worktrees: [] } }) };
  calls.push(action ? `${action} ${url.replace('/box/v1/', '').replace('/actions', '')}` : url.replace('/box/v1/', ''));
  return { ok: true, json: async () => (action ? { result: {} } : { state: globalThis.wt }) };
};
const { state } = await import('./state.js');
const tabs = await import('./tabs.js');
state.terminals = [
  { address: 'busy', name: 'api-server', status: { state: 'working' }, labels: {} },
  { address: 'idle', name: 'docs', status: { state: 'idle' }, labels: {} },
  { address: 'dlg', name: 'web', status: { state: 'blocked' }, labels: {} },
  { address: 'sh', name: 'shell-1', labels: {} },
  { address: 'wt', name: 'shop', status: { state: 'working' }, labels: { 'swarmbox.worktree': '/w/shop-x', 'swarmbox.branch': 'sb/wt-x' } },
];
const { theFeed } = await import('./feed.js');
for (const x of state.terminals) theFeed().facts.screens.set(x.address, { tab: x.address, session: `ses_${x.address}`, worktree: x.labels['swarmbox.worktree'] ? { path: x.labels['swarmbox.worktree'] } : null });
const term = (id) => state.terminals.find((x) => x.address === id);
const press = (id) => tabs.closeTab(term(id));
const take = () => calls.splice(0);
"""


def run_node(test, body):
    script = SETUP + body + "\nprocess.exit(0);\n"
    r = run_node_script(script, cwd=APP, timeout=30)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class TabClose(unittest.TestCase):
    def test_only_a_tab_mid_turn_arms_and_an_armed_press_lasts_until_its_deadline(self):
        got = run_node(self, r"""
const arm = { id: 'busy', until: 1000 };
console.log(JSON.stringify({
  needs: ['busy', 'idle', 'dlg', 'sh'].map((id) => tabs.closeNeedsArm(term(id))),
  idle: tabs.closeStep(null, 'idle', false, 0),
  first: tabs.closeStep(null, 'busy', true, 0),
  again: tabs.closeStep(arm, 'busy', true, 999),
  late: tabs.closeStep(arm, 'busy', true, 1000),
  other: tabs.closeStep(arm, 'dlg', true, 10),
}));
""")
        self.assertEqual(got["needs"], [True, False, True, False])
        self.assertEqual([got["idle"], got["first"], got["again"], got["late"], got["other"]], ["close", "arm", "close", "arm", "arm"])

    def test_a_busy_tab_ends_on_the_second_press_an_idle_one_on_the_first(self):
        got = run_node(self, r"""
await press('idle');
const idle = take();
await press('busy');
const first = { calls: take(), armed: tabs.closeArmedId() };
await press('busy');
const second = { calls: take(), armed: tabs.closeArmedId() };
await press('dlg');
tabs.disarmClose();
await press('dlg');
const disarmed = { calls: take(), armed: tabs.closeArmedId() };
console.log(JSON.stringify({ idle, first, second, disarmed }));
""")
        self.assertEqual(got["idle"], ["close sessions/ses_idle"])
        self.assertEqual(got["first"], {"calls": [], "armed": "busy"})
        self.assertEqual(got["second"], {"calls": ["close sessions/ses_busy"], "armed": ""})
        self.assertEqual(got["disarmed"], {"calls": [], "armed": "dlg"})

    def test_a_worktree_with_work_opens_its_popover_before_any_arming(self):
        got = run_node(self, r"""
globalThis.wt = { dirty: true, ahead: 0 };
await press('wt').catch(() => {}); // the popover has no page to draw on
const dirty = { calls: take(), armed: tabs.closeArmedId() };
globalThis.wt = { dirty: false, ahead: 0 };
await press('wt');
const clean = { calls: take(), armed: tabs.closeArmedId() };
await press('wt');
const confirmed = take();
console.log(JSON.stringify({ dirty, clean, confirmed }));
""")
        self.assertEqual(got["dirty"], {"calls": ["worktrees/status?worktree=%2Fw%2Fshop-x"], "armed": ""})
        self.assertEqual(got["clean"], {"calls": ["worktrees/status?worktree=%2Fw%2Fshop-x"], "armed": "wt"})
        self.assertEqual(got["confirmed"], ["worktrees/status?worktree=%2Fw%2Fshop-x", "close sessions/ses_wt", "tidy worktrees"])

    def test_a_shell_closes_at_once_while_an_agent_is_in_its_worktree(self):
        got = run_node(self, r"""
globalThis.wt = { dirty: true, ahead: 2, uncommitted_count: 1, path: '/w/shop-x' };
const { labels } = term('wt');
term('wt').agent = 'claude';
state.agentReg.byName.set('claude', 'claude');
state.terminals.push({ address: 'wtsh', name: 'shell-2', labels });
theFeed().facts.screens.set('wtsh', { tab: 'wtsh', session: 'ses_wtsh', worktree: { path: '/w/shop-x' } });
await press('wtsh');
const shell = take();
const made = [];
document.createElement = () => { const n = node(); made.push(n); return n; };
await press('wt'); // the agent, with only the shell beside it: the worktree is asked about
const asked = made.some((n) => n.textContent === 'Close this agent?');
console.log(JSON.stringify({ shell, asked, agent: take() }));
""")
        self.assertEqual(got["shell"], ["close sessions/ses_wtsh", "tidy worktrees"])
        self.assertTrue(got["asked"], "its window")
        self.assertEqual(got["agent"], ["worktrees/status?worktree=%2Fw%2Fshop-x"])


if __name__ == "__main__":
    unittest.main()
