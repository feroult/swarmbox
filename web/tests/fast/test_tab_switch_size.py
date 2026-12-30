"""A tab switch resizes nothing in the Web Studio (box/docs/last-prompt.md): the last-prompt bar's row (web/app/ask-bar.js) is there for
every tab, filled for an agent, blank for a shell or no tab, so the terminal under it has one size. A row that came and went made each
switch between a shell and an agent send the PTY two resizes (the claim, measured before the row changed, then the fit after it), and the
agent redrew its screen twice (Claude Code printed its conversation again).

Real programs: the module under node, on the fake DOM of test_sysop_labels.
Run with: python3 -W error tests/fast/test_tab_switch_size.py
"""
import os
import shutil
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "..", "box", "tests", "support"))
sys.path.insert(0, HERE)
import test_sysop_labels as labels  # noqa: E402

IDS = ["app", "term-wrap", "ask-bar", "ask-when", "ask-text", "ask-pop", "ask-jump", "ask-copy", "ask-history", "ask-hist-n"]
BAR_DOM = r"""
El0.prototype.replaceChildren ??= function (...kids) { while (this.childNodes.length) this.removeChild(this.childNodes[0]); for (const k of kids) this.append(k); };
for (const id of %s) { const el = new El0('div'); el.id = id; body.appendChild(el); }
const page = document.getElementById('ask-bar');
page.dataset.blank = '1';
page.setAttribute('aria-hidden', 'true');
page.inert = true;
""" % IDS

SWITCH = r"""
const { renderAskBar } = await import('./ask-bar.js');
state.agentReg.byId.set('claude', { id: 'claude', color: '#d97757' });
state.agentReg.byName.set('claude', 'claude');
state.terminals = [
  { address: 't1', argv: ['claude'], foreground: { name: 'claude' }, status: { app: 'claude' }, labels: {} },
  { address: 't2', argv: ['bash', '-l'], foreground: { name: 'bash' }, labels: {} },
];
const bar = document.getElementById('ask-bar');
const seen = () => ({ hidden: Boolean(bar.hidden), blank: bar.dataset.blank, inert: Boolean(bar.inert), aria: bar.getAttribute('aria-hidden') });
const steps = {};
for (const [name, addr] of [['none', null], ['agent', 't1'], ['shell', 't2'], ['back', 't1']]) {
  state.activeId = addr;
  renderAskBar();
  steps[name] = seen();
}
console.log(JSON.stringify(steps));
process.exit(0);
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class TabSwitchSize(unittest.TestCase):
    def test_the_bar_row_stays_for_every_tab_blank_on_a_shell(self):
        steps = labels.run_node(self, SWITCH, dom_extra=BAR_DOM)
        blank = {"hidden": False, "blank": "1", "inert": True, "aria": "true"}
        filled = {"hidden": False, "blank": "0", "inert": False, "aria": None}
        self.assertEqual(steps["none"], blank)
        self.assertEqual(steps["agent"], filled)
        self.assertEqual(steps["shell"], blank, "a shell keeps the row, blank: the terminal keeps its size")
        self.assertEqual(steps["back"], filled)


if __name__ == "__main__":
    unittest.main()
