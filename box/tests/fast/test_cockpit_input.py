"""The terminal cockpit's keyboard and mouse input: the Ctrl+A prefix, the Alt layer, mouse sequences anywhere in a read, the goal editor.

Drives cockpit-input.mjs's handler under node with a fake cockpit (pure functions, no daemon). Run: python3 tests/fast/test_cockpit_input.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

WEB = os.path.join(ROOT, "container", "web", "herdr")

HARNESS = r"""
import * as I from './cockpit-input.mjs';
const out = {};
function fake(extra = {}) {
  const c = {
    log: [], writes: [], focus: 'terminal', prefixMode: false, prefixTimer: null, helpOpen: false, scrollOffset: 0,
    goalDraft: '', goalCursor: 0, closed: false, hitboxes: [], prevRows: [],
    stream: { write: (b) => c.writes.push(Buffer.from(b).toString('latin1')) },
    layout: () => ({ pane: { x: 0, y: 1, w: 80, h: 20, pad: 0, innerW: 80 } }),
    scheduleRender() {}, shutdown: () => c.log.push('quit'),
    _switchIndex: (i) => c.log.push('switch' + i), _cycleTab: (d) => c.log.push('cycle' + d),
    _createTab: (p) => c.log.push('new:' + p), _closeActiveTab: () => c.log.push('close'),
    _toggleSidebar: () => c.log.push('sidebar'), _toggleSysop: () => c.log.push('sysop'),
    _focusGoal: () => c.log.push('goal'), _sysopAction: (a) => c.log.push('sysop:' + a), _cycleTheme: () => c.log.push('theme'),
    _submitGoal: () => c.log.push('submit:' + c.goalDraft), _scroll: (d) => c.log.push('scroll' + d),
    _handleMouse: (b, x, y, p) => c.log.push(`mouse:${b},${x},${y},${p ? 'M' : 'm'}`),
    _enterPrefix: () => I.enterPrefix(c), _clearPrefix: () => I.clearPrefix(c),
    _handlePrefixKey: (b) => I.handlePrefixKey(c, b), _handleAltKey: (ch) => I.handleAltKey(c, ch),
    _handleGoalKey: (b) => I.handleGoalKey(c, b),
    ...extra,
  };
  return c;
}
const feed = (c, ...reads) => { for (const r of reads) I.handleStdin(c, Buffer.from(r, 'latin1')); I.clearPrefix(c); return c; };
const u = (s) => Buffer.from(s, 'utf8').toString('latin1');

for (const [k, seq] of Object.entries({ up: '\x1b[A', home: '\x1b[H', f5: '\x1b[15~', ss3: '\x1bOP', alt: '\x1bx' })) {
  const one = feed(fake(), '\x01' + seq + 'z');
  const two = feed(fake(), '\x01', seq, 'z');
  out['prefix_' + k] = [one.writes, one.log, two.writes, two.log];
}
out.prefixKeys = ['1', 'n', 'p', 'c', 'C', 'x', 'b', 's', 'g', 'a', 'v', 'X', 't', 'q'].map((k) => feed(fake(), '\x01' + k).log.join(' '));
out.prefixHelp = feed(fake(), '\x01?').helpOpen;
out.prefixLiteral = feed(fake(), '\x01\x01').writes;
out.alt = ['\x1b1', '\x1bn', '\x1bb', '\x1bs', '\x1bg', '\x1bt'].map((k) => feed(fake(), k).log.join(' '));
out.altUnbound = feed(fake(), '\x1bq').writes;
out.keyThenMouse = (() => { const c = feed(fake(), 'ab\x1b[<0;5;6Mcd'); return [c.writes, c.log]; })();
out.split = (() => { const c = feed(fake(), 'x\x1b[<0;1', '2;7My'); return [c.writes, c.log]; })();
out.x10 = (() => { const c = feed(fake(), 'k\x1b[M' + String.fromCharCode(32, 33 + 4, 33 + 2) + 'j\x1b[M' + String.fromCharCode(35), String.fromCharCode(33, 33)); return [c.writes, c.log]; })();
out.escAlone = feed(fake(), '\x1b').writes;
out.ctrlAMid = (() => { const c = feed(fake(), 'ls\x01n'); return [c.writes, c.log]; })();

function goal(reads) {
  const c = fake({ focus: 'goal' });
  for (const r of reads) I.handleStdin(c, Buffer.from(u(r), 'latin1'));
  return { draft: c.goalDraft, cursor: c.goalCursor, focus: c.focus, log: c.log };
}
const fam = '\u{1F468}‍\u{1F469}‍\u{1F467}';
out.goalCombining = goal(['aé', '\x7f']);
out.goalFamily = goal(['a' + fam + 'b', '\x1b[D', '\x1b[D', '\x1b[3~']);
out.goalFamilyBack = goal(['a' + fam, '\x7f']);
out.goalLeftMovesGrapheme = goal(['éx', '\x1b[D', '\x1b[D', 'Z']);
out.goalPaste = goal(['first line\r\nsecond\rthird  \n  fourth\r']);
out.goalHomeEnd = goal(['abc', '\x01', 'X', '\x05', 'Y']);
out.goalSubmit = goal(['hi', '\r']);
out.goalEsc = goal(['hi', '\x1b']);
out.goalStripsKeys = goal(['a\x1bOPb\x1b[15~c']);
console.log(JSON.stringify(out));
"""


@unittest.skipUnless(shutil.which("node"), "node is not installed")
class CockpitInputTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp(prefix="cockpit-input-")
        env = dict(os.environ, HOME=cls.tmp, XDG_CONFIG_HOME=cls.tmp, XDG_STATE_HOME=cls.tmp, XDG_DATA_HOME=cls.tmp,
                   SB_RUN_DIR=cls.tmp, SB_BUS_SOCKET=os.path.join(cls.tmp, "bus.sock"))
        r = subprocess.run(["node", "--input-type=module", "-e", HARNESS], cwd=WEB, env=env, capture_output=True, text=True, timeout=30)
        if r.returncode != 0:
            raise RuntimeError(r.stderr)
        cls.out = json.loads(r.stdout.strip().splitlines()[-1])

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, True)

    def test_ctrl_a_then_an_escape_sequence_swallows_the_whole_sequence(self):
        for k in ("up", "home", "f5", "ss3", "alt"):
            one_w, one_log, two_w, two_log = self.out["prefix_" + k]
            self.assertEqual(one_w, ["z"], k)          # never "[A" or "OP" typed into the program
            self.assertEqual(two_w, ["z"], k)          # also when the sequence comes in its own read
            self.assertEqual(one_log + two_log, [], k)

    def test_prefix_keys_keep_their_actions(self):
        self.assertEqual(self.out["prefixKeys"], ["switch0", "cycle1", "cycle-1", "new:shell", "new:agent", "close", "sidebar", "sysop",
                                                   "goal", "sysop:approve", "sysop:veto", "sysop:stop", "theme", "quit"])
        self.assertTrue(self.out["prefixHelp"])
        self.assertEqual(self.out["prefixLiteral"], ["\x01"])

    def test_the_alt_layer_keeps_its_actions(self):
        self.assertEqual(self.out["alt"], ["switch0", "new:shell", "sidebar", "sysop", "goal", "theme"])
        self.assertEqual(self.out["altUnbound"], ["\x1bq"])

    def test_a_key_and_a_mouse_sequence_in_one_read_keep_their_order(self):
        writes, log = self.out["keyThenMouse"]
        self.assertEqual(writes, ["ab", "cd"])
        self.assertEqual(log, ["mouse:0,4,5,M"])

    def test_a_mouse_sequence_split_across_two_reads_is_joined(self):
        writes, log = self.out["split"]
        self.assertEqual(writes, ["x", "y"])
        self.assertEqual(log, ["mouse:0,11,6,M"])

    def test_classic_x10_mouse_is_recognized_anywhere_and_across_reads(self):
        writes, log = self.out["x10"]
        self.assertEqual(writes, ["k", "j"])
        self.assertEqual(log, ["mouse:0,4,2,M", "mouse:3,0,0,m"])

    def test_a_lone_escape_still_reaches_the_program(self):
        self.assertEqual(self.out["escAlone"], ["\x1b"])

    def test_ctrl_a_after_typed_bytes_still_starts_the_prefix(self):
        writes, log = self.out["ctrlAMid"]
        self.assertEqual(writes, ["ls"])
        self.assertEqual(log, ["cycle1"])

    def test_backspace_and_the_cursor_move_by_grapheme(self):
        self.assertEqual(self.out["goalCombining"]["draft"], "a")
        self.assertEqual(self.out["goalFamily"]["draft"], "ab")
        self.assertEqual(self.out["goalFamilyBack"]["draft"], "a")
        self.assertEqual(self.out["goalLeftMovesGrapheme"]["draft"], "Zéx")

    def test_a_pasted_multi_line_text_joins_lines_with_one_space(self):
        g = self.out["goalPaste"]
        self.assertEqual(g["draft"], "first line second third fourth")
        self.assertEqual(g["log"], [])                 # a paste never submits

    def test_goal_editing_keys(self):
        self.assertEqual(self.out["goalHomeEnd"]["draft"], "XabcY")
        self.assertEqual(self.out["goalSubmit"]["log"], ["submit:hi"])
        self.assertEqual(self.out["goalEsc"]["focus"], "terminal")
        self.assertEqual(self.out["goalStripsKeys"]["draft"], "abc")


if __name__ == "__main__":
    unittest.main()
