"""Desktop Sysop panel layout helpers (public/app/sysop-layout.js): width clamping and storage persistence.

Real program: the ES module run directly under Node.
Run with: python3 -W error tests/fast/test_sysop_layout.py
"""
import json
import os
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

APP = os.path.join(ROOT, "container", "web", "herdr", "public", "app")


def run_node(test, body):
    r = subprocess.run(["node", "--input-type=module", "-e", body], cwd=APP, capture_output=True, text=True, timeout=30)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class SysopLayout(unittest.TestCase):
    def test_clamp_respects_min_max_and_sidebar_width(self):
        got = run_node(self, r"""
import { clampSysopWidth, maxSysopWidth, SYSOP_MIN_WIDTH, SYSOP_DEFAULT_WIDTH } from './sysop-layout.js';
console.log(JSON.stringify({
  too_narrow: clampSysopWidth(120, 1440, true),
  normal: clampSysopWidth(520.4, 1440, true),
  too_wide_with_sidebar: clampSysopWidth(1200, 1440, true),
  too_wide_no_sidebar: clampSysopWidth(1200, 1440, false),
  tiny_viewport: clampSysopWidth(500, 500, true),
  non_number: clampSysopWidth('bad', 1440, true),
  max_with_sb: maxSysopWidth(1440, true),
  max_no_sb: maxSysopWidth(1440, false),
  min_w: SYSOP_MIN_WIDTH,
  def_w: SYSOP_DEFAULT_WIDTH,
}));
""")
        self.assertEqual(got["too_narrow"], got["min_w"])
        self.assertEqual(got["normal"], 520)
        self.assertEqual(got["too_wide_with_sidebar"], 1440 - 262 - 360)
        self.assertEqual(got["too_wide_no_sidebar"], 1440 - 360)
        self.assertEqual(got["tiny_viewport"], 0)       # a phone's width: the mobile layout, never wider than the window
        self.assertEqual(got["non_number"], got["def_w"])
        self.assertGreater(got["max_no_sb"], got["max_with_sb"])

    def test_the_panel_never_takes_the_stage_below_its_minimum_even_under_its_own_minimum(self):
        got = run_node(self, r"""
import { clampSysopWidth, maxSysopWidth, SYSOP_MIN_WIDTH } from './sysop-layout.js';
console.log(JSON.stringify([900, 961, 1024].map((vw) => [vw, maxSysopWidth(vw, true), clampSysopWidth(600, vw, true), SYSOP_MIN_WIDTH])));
""")
        for vw, max_w, clamped, min_w in got:
            self.assertEqual(max_w, vw - 262 - 360)
            self.assertLessEqual(clamped, vw - 262 - 360)
        self.assertLess(got[0][2], got[0][3])       # 900 px with the sidebar: 278 px, under the panel's own minimum

    def test_saved_width_roundtrip_and_invalid_values(self):
        got = run_node(self, r"""
import { readSavedSysopWidth, saveSysopWidth, SYSOP_WIDTH_KEY } from './sysop-layout.js';
const map = new Map();
const store = {
  getItem: (k) => (map.has(k) ? map.get(k) : null),
  setItem: (k, v) => map.set(k, String(v)),
};
const empty = readSavedSysopWidth(store);
saveSysopWidth(store, 480.6);
const saved = readSavedSysopWidth(store);
store.setItem(SYSOP_WIDTH_KEY, '100');
const below_min = readSavedSysopWidth(store);
store.setItem(SYSOP_WIDTH_KEY, 'not-a-number');
const garbage = readSavedSysopWidth(store);
saveSysopWidth(store, 50);
const ignored_small = store.getItem(SYSOP_WIDTH_KEY);
console.log(JSON.stringify({ empty, saved, below_min, garbage, ignored_small }));
""")
        self.assertIsNone(got["empty"])
        self.assertEqual(got["saved"], 481)
        self.assertIsNone(got["below_min"])
        self.assertIsNone(got["garbage"])
        self.assertEqual(got["ignored_small"], "not-a-number")


if __name__ == "__main__":
    unittest.main()
