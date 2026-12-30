"""Focus of the Web Studio's modal dialogs (web/app/dialog-focus.js): opening one moves the focus in, Tab cycles inside the top one,
closing gives the focus back to the opener (or the dialog below, or the terminal) and leaves the dialog inert and hidden.

Real programs: the page module under node, over a fake document of nested elements that can take the focus.
Run with: python3 -W error tests/fast/test_dialog_focus.py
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

DOM = r"""
const listeners = {};
class Node {
  constructor(id, tag = 'DIV', attrs = {}) {
    Object.assign(this, { id, tagName: tag, attrs: { ...attrs }, children: [], parent: null, style: {}, inert: false });
    this.tabIndex = 'tabindex' in attrs ? Number(attrs.tabindex) : (['BUTTON', 'INPUT', 'TEXTAREA'].includes(tag) ? 0 : -1);
  }
  add(...kids) { for (const k of kids) { k.parent = this; this.children.push(k); } return this; }
  get isConnected() { let n = this; while (n.parent) n = n.parent; return n === body; }
  contains(n) { for (; n; n = n.parent) if (n === this) return true; return false; }
  all() { return this.children.flatMap((c) => [c, ...c.all()]); }
  hasAttribute(a) { return a in this.attrs; }
  setAttribute(a, v) { this.attrs[a] = String(v); if (a === 'tabindex') this.tabIndex = Number(v); }
  removeAttribute(a) { delete this.attrs[a]; }
  matches(sel) {
    if (sel.includes('role="dialog"') && this.attrs.role === 'dialog') return true;
    if (sel.includes('role="menu"') && this.attrs.role === 'menu') return true;
    return sel.includes('button') && (['BUTTON', 'INPUT', 'TEXTAREA'].includes(this.tagName) || 'tabindex' in this.attrs);
  }
  closest(sel) { for (let n = this; n; n = n.parent) if (sel === '[inert]' ? n.inert : n.matches(sel)) return n; return null; }
  querySelector(sel) { return this.querySelectorAll(sel)[0] || null; }
  querySelectorAll(sel) { return this.all().filter((n) => n.matches(sel)); }
  getClientRects() { return this.parent ? [1] : []; }
  focus() {
    if (!this.isConnected || this.closest('[inert]') || (this.tabIndex < 0 && !('tabindex' in this.attrs))) return;
    document.activeElement = this;
  }
  blur() { if (document.activeElement === this) document.activeElement = body; }
}
const body = new Node('body', 'BODY');
globalThis.getComputedStyle = (n) => ({ visibility: n.style.visibility || 'visible' });
globalThis.document = { body, activeElement: body, getElementById: () => null, addEventListener: (type, fn) => { listeners[type] = fn; } };
const { actions } = await import('./state.js');
const terminal = new Node('terminal', 'TEXTAREA');
actions.focusTerminalIfDesktop = () => terminal.focus();
const D = await import('./dialog-focus.js');
const make = (id, ...kids) => new Node(id, 'DIV', { role: 'dialog' }).add(...kids);
const btn = (id) => new Node(id, 'BUTTON');
const key = (k, shift = false) => { const e = { key: k, shiftKey: shift, preventDefault() { e.prevented = true; } }; listeners.keydown(e); return e; };
const press = () => listeners.pointerdown({});
const at = () => document.activeElement.id;
const opener = btn('opener');
body.add(terminal, opener);
"""


def run_node(test, body):
    r = run_node_script(DOM + body, cwd=APP, timeout=30)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class DialogFocus(unittest.TestCase):
    def test_tab_wraps_at_the_ends_and_comes_in_from_outside(self):
        got = run_node(self, r"""
const [a, b, c] = ['a', 'b', 'c'];
const id = (n) => n || null;
console.log(JSON.stringify([D.trapTarget([a, b, c], c, false), D.trapTarget([a, b, c], a, true), D.trapTarget([a, b, c], b, false),
  D.trapTarget([a, b, c], 'out', false), D.trapTarget([a, b, c], 'out', true), D.trapTarget([], 'out', false)].map(id)));
""")
        self.assertEqual(got, ["a", "c", None, "a", "c", None])

    def test_the_connection_cards_buttons_are_in_the_cycle_after_the_dialogs_last_control(self):
        got = run_node(self, r"""
const { withCard } = await import('./dialog-focus.js');
const items = ['a', 'b', 'c'], card = ['retry', 'reload'];
console.log(JSON.stringify({
  forward: ['a', 'c', 'retry', 'reload'].map((x) => withCard(items, card, x, false)),
  back: ['a', 'c', 'retry', 'reload'].map((x) => withCard(items, card, x, true)),
  none: withCard(items, [], 'c', false),
}));
""")
        # null: the dialog's own cycle goes on
        self.assertEqual(got, {"forward": [None, "retry", "reload", "a"], "back": ["reload", None, "c", "retry"], "none": None})

    def test_the_focus_goes_in_stays_in_and_returns_to_the_opener_and_a_closed_dialog_is_inert_and_hidden(self):
        got = run_node(self, r"""
const dlg = make('dlg', btn('first'), btn('last'));
body.add(dlg);
D.initClosedDialog(dlg);
const closed = { inert: dlg.inert, hidden: dlg.style.visibility };
opener.focus();
key('Enter');
D.openDialog(dlg);
const opened = { at: at(), inert: dlg.inert, hidden: dlg.style.visibility };
document.activeElement = dlg.children[1];
const wrapped = key('Tab').prevented && at();
D.closeDialog(dlg);
console.log(JSON.stringify({ closed, opened, wrapped, back: at(), inert: dlg.inert, hidden: dlg.style.visibility }));
""")
        self.assertEqual(got, {"closed": {"inert": True, "hidden": "hidden"}, "opened": {"at": "first", "inert": False, "hidden": ""},
                               "wrapped": "first", "back": "opener", "inert": True, "hidden": "hidden"})

    def test_a_dialog_opened_with_a_pointer_from_a_button_gives_the_focus_to_the_terminal(self):
        got = run_node(self, r"""
const dlg = make('dlg', btn('inside'));
body.add(dlg);
D.initClosedDialog(dlg);
opener.focus();
press();
D.openDialog(dlg);
D.closeDialog(dlg);
console.log(JSON.stringify(at()));
""")
        self.assertEqual(got, "terminal")

    def test_a_nested_dialog_returns_into_the_one_below_or_to_its_opener_when_it_closed_and_else_to_the_terminal(self):
        got = run_node(self, r"""
const inner = btn('inner-opener');
const settings = make('settings', btn('nav'), inner);
const popover = make('popover', btn('ok'));
body.add(settings, popover);
D.initClosedDialog(settings);
D.initClosedDialog(popover);
opener.focus();
key('Enter');
D.openDialog(settings);
inner.focus();
D.openDialog(popover);
const top = at();
D.closeDialog(popover);
const below = at();
const sheet = make('sheet', btn('dock'));
body.add(sheet);
D.initClosedDialog(sheet);
D.openDialog(sheet, { returnTo: opener });
D.openDialog(popover);
D.closeDialog(sheet);
D.closeDialog(popover);
const chained = at();
inner.focus();
opener.parent.children.splice(opener.parent.children.indexOf(opener), 1);
opener.parent = null;
D.closeDialog(settings);
console.log(JSON.stringify({ top, below, chained, last: at() }));
""")
        self.assertEqual(got, {"top": "ok", "below": "inner-opener", "chained": "opener", "last": "terminal"})


if __name__ == "__main__":
    unittest.main(verbosity=2)
