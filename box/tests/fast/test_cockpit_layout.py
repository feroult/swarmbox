"""The terminal cockpit's layout and widths: computeLayout at common sizes, wide text, and the pane following the layout.

Pure functions of cockpit-ansi.mjs under node; the pane tests run cockpit.mjs with the real @xterm/headless of the image (skipped where it is
not installed). Run: python3 tests/fast/test_cockpit_layout.py
"""
import glob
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
MODULES = [p for p in ("/usr/local/share/swarmbox/herdr-web/node_modules", os.path.join(WEB, "node_modules")) if os.path.isdir(os.path.join(p, "@xterm", "headless"))]

FAM = "\U0001F468‍\U0001F469‍\U0001F467"

PURE = r"""
import * as A from './cockpit-ansi.mjs';
const out = { layout: {}, width: {} };
const box = (b) => b && [b.x, b.w];
for (const [w, h] of [[40, 12], [72, 20], [80, 24], [124, 40], [200, 60]]) {
  for (const priority of ['sidebar', 'sysop']) {
    const L = A.computeLayout(w, h, { sidebarOpen: true, sysopOpen: true, priority });
    out.layout[`${w}x${h}:${priority}`] = { W: L.W, H: L.H, sidebar: box(L.sidebar), pane: [L.pane.x, L.pane.w, L.pane.innerW, L.pane.h], sysop: box(L.sysop) };
  }
}
out.clamp = A.computeLayout(30, 8).W + 'x' + A.computeLayout(30, 8).H;
const fam = '\u{1F468}‍\u{1F469}‍\u{1F467}';
const samples = { ascii: 'a', cjk: '漢', fullwidth: 'Ａ', decomposed: 'é', family: fam, flag: '\u{1F1E7}\u{1F1F7}', heartVs16: '❤️',
  heartText: '❤', sunVs16: '☀️', skin: '\u{1F44D}\u{1F3FD}', smile: '\u{1F600}', combining: '́', hangul: '한' };
for (const [k, s] of Object.entries(samples)) out.width[k] = A.visibleWidth(s);
const mixed = 'Olá 漢字 ' + fam + ' \u{1F1E7}\u{1F1F7} ❤️ café ok';
out.rows = [10, 17, 25, 40].map((w) => A.visibleWidth(A.buildRow(w, '', [{ text: mixed, style: '\x1b[1m' }])));
out.clip = [6, 7, 9].map((w) => A.clipText('漢字漢字漢字', w));
out.clipFamily = A.clipText('ab' + fam + fam, 5);
out.wrap = A.wrapText('漢字漢字漢字 ' + fam + fam + ' ok', 6, 6);
out.wrapWidths = out.wrap.map((l) => A.visibleWidth(l));
console.log(JSON.stringify(out));
"""

PANE = r"""
import { Cockpit } from './cockpit.mjs';
import xt from '@xterm/headless';
""" + PURE.replace("console.log(JSON.stringify(out));", "") + r"""
function make(cols) {
  const stdout = { write() { stdout.frames += 1; }, frames: 0, columns: cols, rows: 30, on() {} };
  const c = new Cockpit({ stdin: { on() {}, setRawMode() {}, resume() {} }, stdout, hc: { on() {}, listSnapshot() { return []; } }, resizeDebounceMs: 10 });
  c.sidebarPref = false;
  const resizes = [];
  const L = c.layout();
  c.xterm = new xt.Terminal({ cols: L.pane.innerW, rows: L.pane.h, allowProposedApi: true });
  c.xtermCols = L.pane.innerW; c.xtermRows = L.pane.h;
  c.stream = { write() {}, resize: (w, h) => resizes.push([w, h]) };
  return { c, resizes, stdout };
}
{
  const { c, resizes } = make(100);
  const before = c.layout().pane.innerW;
  c.sysop = { ...c.sysop, pending: { id: 'x', summary: 'rm' } };   // the panel auto-opens on a pending action
  c.render(); c.render();
  out.pending = { before, after: c.layout().pane.innerW, resizes, buffer: c.xterm.cols };
}
{
  const { c, resizes } = make(100);
  c.focus = 'goal'; c.render();
  const inGoal = c.xterm.cols;
  c.focus = 'terminal'; c.render();   // leaving the goal box by Esc, Enter or a click
  out.goal = { inGoal, resizes, buffer: c.xterm.cols };
}
{
  const { c, resizes, stdout } = make(100);
  for (let i = 0; i < 10; i++) { stdout.columns = 101 + i * 3; c._onResize(); }
  await new Promise((r) => setImmediate(r));
  const framesAtOnce = stdout.frames;
  const resizesAtOnce = resizes.length;
  await new Promise((r) => setTimeout(r, 40));
  out.storm = { framesAtOnce, resizesAtOnce, resizes, final: c.layout().pane.innerW, buffer: c.xterm.cols };
}
console.log(JSON.stringify(out));
"""


OUT = {}


def setUpModule():
    tmp = tempfile.mkdtemp(prefix="cockpit-layout-")
    unittest.addModuleCleanup(shutil.rmtree, tmp, True)
    if not shutil.which("node"):
        return
    if MODULES:   # one node run for both classes: the pure functions and the pane, from a copy that can find @xterm/headless
        for f in glob.glob(os.path.join(WEB, "*.mjs")):
            shutil.copy(f, tmp)
        os.symlink(MODULES[0], os.path.join(tmp, "node_modules"))
        OUT.update(run_node(tmp, PANE, tmp, as_file=True))
    else:
        OUT.update(run_node(WEB, PURE, tmp))


def run_node(cwd, script, env_tmp, as_file=False):
    env = dict(os.environ, HOME=env_tmp, XDG_CONFIG_HOME=env_tmp, XDG_STATE_HOME=env_tmp, XDG_DATA_HOME=env_tmp, SB_RUN_DIR=env_tmp,
               SB_BUS_SOCKET=os.path.join(env_tmp, "bus.sock"))
    if as_file:
        with open(os.path.join(cwd, "harness.mjs"), "w", encoding="utf-8") as f:
            f.write(script)
        cmd = ["node", "harness.mjs"]
    else:
        cmd = ["node", "--input-type=module", "-e", script]
    r = subprocess.run(cmd, cwd=cwd, env=env, capture_output=True, text=True, timeout=30)
    if r.returncode != 0:
        raise RuntimeError(r.stderr)
    return json.loads(r.stdout.strip().splitlines()[-1])


@unittest.skipUnless(shutil.which("node"), "node is not installed")
class CockpitLayoutTest(unittest.TestCase):
    out = OUT

    def test_compute_layout_at_common_sizes(self):
        L = self.out["layout"]
        # 40x12: no room for either side box
        self.assertEqual(L["40x12:sidebar"], {"W": 40, "H": 12, "sidebar": None, "pane": [0, 40, 40, 10], "sysop": None})
        # 72x20: the Sysop panel needs 78 columns; giving it the priority does not take the sidebar away for nothing
        for p in ("sidebar", "sysop"):
            self.assertEqual(L[f"72x20:{p}"], {"W": 72, "H": 20, "sidebar": [0, 19], "pane": [20, 52, 50, 18], "sysop": None})
        # from 80 columns both boxes fit beside the 30-column minimum, whatever the priority
        for size, side, panel, pane in (("80x24", [0, 19], [54, 26], [20, 33, 33, 22]), ("124x40", [0, 24], [90, 34], [25, 64, 62, 38]),
                                        ("200x60", [0, 25], [164, 36], [26, 137, 135, 58])):
            for p in ("sidebar", "sysop"):
                self.assertEqual(L[f"{size}:{p}"]["sidebar"], side)
                self.assertEqual(L[f"{size}:{p}"]["sysop"], panel)
                self.assertEqual(L[f"{size}:{p}"]["pane"], pane)
        self.assertEqual(self.out["clamp"], "40x12")

    def test_wide_emoji_flags_and_zwj_take_two_columns_and_combining_marks_none(self):
        self.assertEqual(self.out["width"], {"ascii": 1, "cjk": 2, "fullwidth": 2, "decomposed": 1, "family": 2, "flag": 2, "heartVs16": 2,
                                             "heartText": 1, "sunVs16": 2, "skin": 2, "smile": 2, "combining": 0, "hangul": 2})

    def test_a_row_of_mixed_text_is_exactly_the_box_width(self):
        self.assertEqual(self.out["rows"], [10, 17, 25, 40])

    def test_clip_and_wrap_count_wide_characters(self):
        self.assertEqual(self.out["clip"], ["漢字…", "漢字漢…", "漢字漢字…"])
        self.assertEqual(self.out["clipFamily"], "ab" + FAM + "…")
        self.assertEqual(self.out["wrap"], ["漢字漢", "字漢字", FAM + FAM, "ok"])
        self.assertTrue(all(w <= 6 for w in self.out["wrapWidths"]))


@unittest.skipUnless(shutil.which("node") and MODULES, "node or @xterm/headless is not installed")
class CockpitPaneFollowsLayoutTest(unittest.TestCase):
    out = OUT

    def test_the_sysop_panel_opening_on_a_pending_action_resizes_the_pane_once(self):
        o = self.out["pending"]
        self.assertLess(o["after"], o["before"])
        self.assertEqual(o["resizes"], [[o["after"], 28]])
        self.assertEqual(o["buffer"], o["after"])

    def test_leaving_the_goal_box_gives_the_pane_its_width_back(self):
        o = self.out["goal"]
        self.assertEqual(len(o["resizes"]), 2)
        self.assertEqual(o["resizes"][0][0], o["inGoal"])
        self.assertGreater(o["buffer"], o["inGoal"])
        self.assertEqual(o["resizes"][1][0], o["buffer"])

    def test_a_resize_storm_sends_one_resize_with_the_final_size_and_draws_at_once(self):
        o = self.out["storm"]
        self.assertGreaterEqual(o["framesAtOnce"], 1)
        self.assertEqual(o["resizesAtOnce"], 0)
        self.assertEqual(o["resizes"], [[o["final"], 28]])
        self.assertEqual(o["buffer"], o["final"])


if __name__ == "__main__":
    unittest.main()
