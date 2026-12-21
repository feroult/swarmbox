"""The terminal on a phone, through node: the keyboard that goes over the terminal (public/app/kb-overlay.js: the size kept, how far the
terminal slides) and the selection view's mapping back to the buffer (public/app/term-select.js: columns of wide characters, the cells
selected for the smart copy). The pinned row of terminal keys takes the same freeze. The browser side (no resize reaches the PTY, Paste, a long press, the
system's selection) is in
tests/slow/test_studio_browser.py.

One node process answers every case; each test reads its own part.
Run: python3 tests/fast/test_phone_terminal.py
"""
import json
import os
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

PUBLIC = os.path.join(ROOT, "container", "web", "herdr", "public")

SCRIPT = r"""
const kb = await import('./app/kb-overlay.js');
const sel = await import('./app/term-select.js');
const { dom, state } = await import('./app/state.js');
const out = {};

// ---- how far the terminal slides: 700 px tall, 400 px left in view, rows of 20 px (max 300)
const shift = (cursorY, atBottom = true, visibleH = 400) => kb.kbShift({ hostH: 700, visibleH, rowH: 20, cursorY, atBottom });
out.shift = {
  roomy: shift(30, true, 700),
  bottom: shift(33),
  justBelow: shift(16),
  top: shift(0),
  high: shift(5),
  scrolledBack: shift(0, false),
};

// ---- the size kept while the keyboard is up
globalThis.window = { innerWidth: 390 };
globalThis.requestAnimationFrame = () => 1;
const host = { clientHeight: 700, offsetHeight: 700, style: {} };
dom.appEl = { dataset: {} };
dom.terminalHostEl = host;
state.mobileKbOpen = false;
kb.noteRestSize();
const snap = () => ({ freeze: dom.appEl.dataset.kbFreeze || '0', height: host.style.height || '' });
state.mobileKbOpen = true;
host.clientHeight = 380;
kb.syncKbOverlay();
out.up = snap();
kb.noteRestSize();
state.mobileKbOpen = false;
kb.syncKbOverlay();
out.down = snap();
state.mobileKbOpen = true;
window.innerWidth = 844;
kb.syncKbOverlay();
out.turned = snap();
window.innerWidth = 1280;
state.mobileKbOpen = false;
host.clientHeight = 500;
kb.noteRestSize();
window.innerWidth = 390;
state.mobileKbOpen = true;
kb.syncKbOverlay();
out.deskSizeIgnored = snap();

// ---- the row of terminal keys pinned without the keyboard: the same freeze, and the size it leaves is never taken as the rest size
state.mobileKbOpen = false;
dom.appEl.dataset.mobileKeys = '0';
kb.syncKbOverlay();
host.clientHeight = 700;
kb.noteRestSize();
dom.appEl.dataset.mobileKeys = '1';
host.clientHeight = 656;
kb.syncKbOverlay();
out.keysPinned = snap();
kb.noteRestSize();
dom.appEl.dataset.mobileKeys = '0';
kb.syncKbOverlay();
out.keysUnpinned = snap();
dom.appEl.dataset.mobileKeys = '1';
kb.syncKbOverlay();
out.keysAgain = snap();

// ---- columns of a row with a wide character: a, 世 (two cells), b, then blanks
const cells = [['a', 1], ['世', 2], ['', 0], ['b', 1], ['', 1], ['', 1]];
const line = { getCell: (x) => (x < cells.length ? { getChars: () => cells[x][0], getWidth: () => cells[x][1] } : undefined) };
out.cols = sel.rowColumns(line, 6);
const buf = { getLine: () => line };
out.points = [0, 1, 2, 3, 9].map((i) => sel.bufferPoint(buf, 6, 4, i).x);

// ---- the cells selected in the terminal for the smart copy, in either direction, and the selection dropped after
const calls = [];
const term = {
  cols: 10,
  select: (x, y, n) => calls.push(['select', x, y, n]),
  clearSelection: () => calls.push(['clear']),
  getSelection: () => 'abc',
  buffer: { active: {} },
};
out.forward = sel.smartTextOf(term, { x: 2, y: 3 }, { x: 5, y: 4 });
out.backward = sel.smartTextOf(term, { x: 5, y: 4 }, { x: 2, y: 3 });
out.empty = sel.smartTextOf(term, { x: 5, y: 4 }, { x: 5, y: 4 });
out.calls = calls;
console.log(JSON.stringify(out));
"""


@unittest.skipUnless(shutil.which("node"), "node is not installed")
class PhoneTerminal(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        p = subprocess.run(["node", "--input-type=module", "-e", SCRIPT], cwd=PUBLIC, capture_output=True, text=True, timeout=30,
                           env={"PATH": os.environ.get("PATH", "/usr/bin:/bin")})
        if p.returncode != 0:
            raise AssertionError(p.stderr)
        cls.got = json.loads(p.stdout.strip().splitlines()[-1])

    def test_the_terminal_slides_to_keep_the_cursor_in_view(self):
        # no overflow: no slide; a cursor at the bottom (an agent's prompt): the whole 300 px; a cursor just below the hidden part:
        # still 300; a cursor at the top of a fresh screen: none; a cursor in the hidden part: its row and the one above in view;
        # scrolled back through history: the bottom of the view
        self.assertEqual(self.got["shift"], {"roomy": 0, "bottom": 300, "justBelow": 300, "top": 0, "high": 80, "scrolledBack": 300})

    def test_the_keyboard_keeps_the_size_the_terminal_had_without_it(self):
        self.assertEqual(self.got["up"], {"freeze": "1", "height": "700px"})

    def test_the_keyboard_going_down_gives_the_terminal_back_its_own_size(self):
        self.assertEqual(self.got["down"], {"freeze": "0", "height": ""})

    def test_a_turned_phone_is_not_frozen(self):
        self.assertEqual(self.got["turned"], {"freeze": "0", "height": ""})

    def test_a_size_taken_at_a_desk_width_is_not_kept(self):
        self.assertEqual(self.got["deskSizeIgnored"], {"freeze": "1", "height": "700px"})

    def test_the_pinned_row_of_keys_keeps_the_terminal_size_too(self):
        self.assertEqual(self.got["keysPinned"], {"freeze": "1", "height": "700px"})
        self.assertEqual(self.got["keysUnpinned"], {"freeze": "0", "height": ""})
        self.assertEqual(self.got["keysAgain"], {"freeze": "1", "height": "700px"}, "the size with the row is never the rest size")

    def test_a_wide_character_takes_two_columns(self):
        self.assertEqual(self.got["cols"], [0, 1, 3, 4, 5])
        # offsets 0..2 are a, 世, b; 3 is just after b; past the row is its end
        self.assertEqual(self.got["points"], [0, 1, 3, 4, 6])

    def test_the_same_cells_are_selected_in_the_terminal_whatever_the_direction(self):
        self.assertEqual(self.got["forward"], "abc")
        self.assertEqual(self.got["backward"], "abc")
        self.assertEqual(self.got["empty"], "")
        # from (2, 3) to (5, 4) on 10 columns: 13 cells; each read drops the selection
        self.assertEqual(self.got["calls"], [["select", 2, 3, 13], ["clear"], ["select", 2, 3, 13], ["clear"]])


if __name__ == "__main__":
    unittest.main()
