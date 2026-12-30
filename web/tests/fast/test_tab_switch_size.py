"""A tab switch resizes nothing in the Web Studio (box/docs/last-prompt.md): the top bar is one row for every tab, with the clock of the
earlier prompts (web/app/ask-bar.js) in it for an agent and not for a shell, and nothing comes or goes under it. A second row that did made
each switch between a shell and an agent send the PTY two resizes, and the agent redrew its screen twice (Claude Code printed its
conversation again). The size itself is measured in box/tests/slow/test_last_prompt_browser.py.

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

BAR_DOM = r"""
El0.prototype.replaceChildren ??= function (...kids) { while (this.childNodes.length) this.removeChild(this.childNodes[0]); for (const k of kids) this.append(k); };
for (const id of ['app', 'term-wrap', 'ask-bar', 'ask-pop', 'btn-asked']) { const el = new El0('div'); el.id = id; body.appendChild(el); }
"""

SWITCH = r"""
const { renderAskBar } = await import('./ask-bar.js');
state.agentReg.byId.set('claude', { id: 'claude', color: '#d97757' });
state.agentReg.byName.set('claude', 'claude');
state.terminals = [
  { address: 't1', argv: ['claude'], foreground: { name: 'claude' }, status: { app: 'claude' }, labels: {} },
  { address: 't2', argv: ['bash', '-l'], foreground: { name: 'bash' }, labels: {} },
];
const steps = {};
for (const [name, addr] of [['none', null], ['agent', 't1'], ['shell', 't2'], ['back', 't1']]) {
  state.activeId = addr;
  renderAskBar();
  steps[name] = !document.getElementById('btn-asked').hidden;
}
console.log(JSON.stringify(steps));
process.exit(0);
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class TabSwitchSize(unittest.TestCase):
    def test_the_clock_is_there_for_an_agent_only(self):
        steps = labels.run_node(self, SWITCH, dom_extra=BAR_DOM)
        self.assertEqual(steps, {"none": False, "agent": True, "shell": False, "back": True})


if __name__ == "__main__":
    unittest.main()
