"""What does not resize the PTY in the Web Studio (web/app/terminal.js, themes.js; box/docs/web-terminal.md, "Terminal sizes"): every resize
makes the agent redraw its screen (Claude Code prints its conversation again), so the page sends one only for a real change of the
room the terminal has.

- a terminal with no room (the Sysop in focus gives the stage zero width) keeps its size: fitting it sized the PTY to the server's
  floor of 20 columns, then back (the size log showed 193x32 -> 20x32 -> 192x32 -> 193x32 at each focus and back);
- the drag of the Sysop panel's edge sends no size on the way, one at its end;
- with the phone's keyboard up (the terminal frozen) the font stays: the short window it leaves read as a turned phone, a smaller
  font, more columns (53x26 -> 62x30 at each keyboard);
- an upright phone is upright with its keyboard up.

Real programs: the modules under node with a stand-in window, terminal and socket.
Run with: python3 -W error tests/fast/test_terminal_resizes.py
"""
import json
import os
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "box", "tests", "support"))
from helpers import WEB  # noqa: E402

PUBLIC = WEB

SCRIPT = r"""
const coarse = { on: false };
globalThis.window = {
  innerWidth: 1600, innerHeight: 1000, devicePixelRatio: 1,
  matchMedia: (q) => ({ matches: q === '(pointer: coarse)' ? coarse.on : false }),
  screen: { orientation: { type: 'landscape-primary' } },
  addEventListener() {},
};
const t = await import('./app/terminal.js');
const th = await import('./app/themes.js');
const kb = await import('./app/kb-overlay.js');
const { state, dom } = await import('./app/state.js');
const out = {};

// a terminal of 193x32 in a pane of 2021x928; the fit gives what proposeDimensions says (the pane's room)
function session(pane) {
  const sent = [];
  const fits = [];
  const term = {
    cols: 193, rows: 32,
    options: { fontSize: 17.5, lineHeight: 1.26 },
    element: { parentElement: pane },
    buffer: { active: { type: 'normal', baseY: 0, viewportY: 0 } },
  };
  const room = () => (pane.clientWidth < 1 ? { cols: 2, rows: 32 } : { cols: Math.floor(pane.clientWidth / 10.47), rows: Math.floor(pane.clientHeight / 29) });
  const sess = {
    address: 't1', term, sent, fits, isOwner: true, lastCols: 193, lastRows: 32, hydrating: false, resizing: false,
    paneEl: { classList: { add() {}, remove() {} } },
    ws: { readyState: 1, send: (m) => sent.push(JSON.parse(m)) },
    fitAddon: {
      proposeDimensions: room,
      fit: () => { const d = room(); fits.push(`${d.cols}x${d.rows}`); term.cols = Math.max(2, d.cols); term.rows = d.rows; },
    },
  };
  return sess;
}
const resizes = (s) => s.sent.filter((m) => m.type === 'resize').map((m) => `${m.cols}x${m.rows}`);

// ---- the Sysop in focus takes the stage (0 px), then gives it back
const pane = { clientWidth: 2021, clientHeight: 928 };
const a = session(pane);
pane.clientWidth = 0;
t.fitSession(a, true);
const whileFocused = { resizes: resizes(a), fits: a.fits.slice(), cols: a.term.cols, needsFit: a.needsFit, collapsed: Boolean(t.paneCollapsed && t.paneCollapsed(a)) };
pane.clientWidth = 2021;
t.fitSession(a, true);
out.focus = { whileFocused, after: { resizes: resizes(a), cols: a.term.cols, needsFit: a.needsFit } };

// ---- a real change of room still resizes
pane.clientWidth = 1705;
t.fitSession(a, true);
out.real = resizes(a);

// ---- the Sysop panel's edge dragged: no fit while it moves, one at the end
let _vnow = 1_800_000_000_000;
let _vseq = 0;
let _vtimers = [];
globalThis.setTimeout = (fn, ms = 0, ...a) => {
  const t = { id: ++_vseq, fn: () => fn(...a), at: _vnow + Math.max(0, ms) };
  _vtimers.push(t);
  return t.id;
};
globalThis.clearTimeout = (id) => { _vtimers = _vtimers.filter((t) => t.id !== id); };
const advance = (ms) => {
  const end = _vnow + ms;
  for (;;) {
    const due = _vtimers.filter((t) => t.at <= end).sort((a, b) => a.at - b.at || a.id - b.id)[0];
    if (!due) break;
    _vtimers = _vtimers.filter((t) => t !== due);
    _vnow = Math.max(_vnow, due.at);
    due.fn();
  }
  _vnow = end;
};
const b = session({ clientWidth: 2021, clientHeight: 928 });
state.tabSessions.set('t1', b);
state.activeId = 't1';
dom.appEl = { dataset: { sysopResizing: '1' } };
b.term.element.parentElement.clientWidth = 1800;
t.scheduleFit();
advance(200);
const during = resizes(b);
dom.appEl.dataset.sysopResizing = '0';
t.scheduleFit();
advance(200);
out.drag = { during, after: resizes(b) };

// ---- the phone: an upright one with its keyboard up (393x333) keeps its font
window.innerWidth = 393; window.innerHeight = 333;
coarse.on = true;
window.screen.orientation.type = 'portrait-primary';
out.portraitKb = (th.isPortrait ? th.isPortrait() : null);
window.screen.orientation.type = 'landscape-primary';
out.turned = (th.isPortrait ? th.isPortrait() : null);
coarse.on = false;                   // a narrow desk window: its own shape
window.innerWidth = 700; window.innerHeight = 900;
out.deskTall = (th.isPortrait ? th.isPortrait() : null);
window.innerWidth = 393; window.innerHeight = 333;
coarse.on = true;
window.screen.orientation.type = 'portrait-primary';
const c = session({ clientWidth: 379, clientHeight: 516 });
c.term.options.fontSize = 12;
dom.appEl = { dataset: { kbFreeze: '1' } };
t.fitSession(c, true);
out.frozenFont = c.term.options.fontSize;
dom.appEl.dataset.kbFreeze = '0';
console.log(JSON.stringify(out));
process.exit(0);
"""


@unittest.skipUnless(shutil.which("node"), "node is not installed")
class TerminalResizes(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        p = subprocess.run(["node", "--input-type=module", "-e", SCRIPT], cwd=PUBLIC, capture_output=True, text=True, timeout=30,
                           env={"PATH": os.environ.get("PATH", "/usr/bin:/bin")})
        if p.returncode != 0:
            raise AssertionError(p.stderr)
        cls.got = json.loads(p.stdout.strip().splitlines()[-1])

    def test_a_terminal_with_no_room_keeps_its_size_and_comes_back_without_a_resize(self):
        self.assertEqual(self.got["focus"]["whileFocused"],
                         {"resizes": [], "fits": [], "cols": 193, "needsFit": True, "collapsed": True})
        self.assertEqual(self.got["focus"]["after"], {"resizes": [], "cols": 193, "needsFit": False})

    def test_a_real_change_of_room_still_resizes(self):
        self.assertEqual(self.got["real"], ["162x32"])

    def test_the_drag_of_the_sysop_edge_resizes_once_at_its_end(self):
        self.assertEqual(self.got["drag"], {"during": [], "after": ["171x32"]})

    def test_an_upright_phone_is_upright_with_its_keyboard_up(self):
        self.assertTrue(self.got["portraitKb"])
        self.assertFalse(self.got["turned"])
        self.assertTrue(self.got["deskTall"], "a narrow desk window goes by its own shape")

    def test_the_font_stays_while_the_keyboard_is_up(self):
        self.assertEqual(self.got["frozenFont"], 12)


if __name__ == "__main__":
    unittest.main()
