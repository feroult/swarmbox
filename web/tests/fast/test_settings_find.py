"""Settings, the page (web/app/settings.js, settings-find.js): the search over the settings, the control a choice gets, and a
choice the box refuses.

Real programs: the page modules under node, on the stub page of test_settings_jobs.py and its fake fetch.
Run with: python3 -W error tests/fast/test_settings_find.py
"""
import os
import shutil
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "box", "tests", "support"))
import test_settings_jobs as sj  # noqa: E402  (only its stub page and runner: its test classes are not imported by name)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Find(unittest.TestCase):
    def test_a_setting_is_found_by_its_name_first_then_by_what_it_does_accents_and_case_aside(self):
        got = sj.run_node(self, r"""
const { findSettings } = await import('./settings-find.js');
const S = { appearance: { title: 'Aparência', sub: 'cores' }, storage: { title: 'Storage', sub: 'free the cursor of the disk' } };
const at = (q) => findSettings(q, S).map((h) => [h.section, h.title]);
console.log(JSON.stringify({ accent: at('APARENCIA'), order: at('cursor'), both: at('cursor blink'), none: at('zzz'), empty: at('  ') }));
""")
        self.assertEqual(got["accent"], [["appearance", ""]], "the section itself")
        self.assertEqual(got["order"][-1], ["storage", ""], "a hit in the words comes after the names")
        self.assertGreaterEqual(len(got["order"]), 3)
        self.assertTrue(got["both"] and all(s == "appearance" for s, _ in got["both"]), got["both"])
        self.assertEqual([got["none"], got["empty"]], [[], []])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Row(unittest.TestCase):
    def test_few_short_values_are_all_in_sight_and_more_or_longer_ones_are_a_list(self):
        got = sj.run_node(self, r"""
const made = (...labels) => settings.makeChoice('x', labels.map((label, id) => ({ id, label })), 0, () => {}).getAttribute('role') === 'group';
console.log(JSON.stringify([made('Ask', 'Isolate', 'Share'), made('1', '2', '3', '4'), made('Same as interface', 'English', 'Português (Brasil)'), made('only')]));
""")
        self.assertEqual(got, [True, False, False, False])

    def test_a_refused_choice_goes_back_to_the_value_of_the_box(self):
        got = sj.run_node(self, r"""
const refused = async (labels, pick, value) => {
  let refuse;
  const c = settings.makeChoice('x', labels.map((label, i) => ({ id: 'ab'[i] || label, label })), 'a', () => new Promise((_, no) => { refuse = no; }));
  const saving = Promise.resolve(pick(c)).catch(() => {});
  const waits = [value(c), c.classList.contains('is-pending')];
  refuse(new Error('no')); await saving; await tick(5);
  return { waits, after: [value(c), c.classList.contains('is-pending')] };
};
const list = await refused(['A', 'B', 'C', 'D'], (c) => { c.value = 'b'; return c.fire('change'); }, (c) => c.value);
const segs = await refused(['A', 'B'], (c) => c.children[1].click(), (c) => c.children.find((b) => b.getAttribute('aria-pressed') === 'true').getAttribute('data-value'));
console.log(JSON.stringify({ list, segs }));
""")
        for kind in ("list", "segs"):
            self.assertEqual(got[kind]["waits"], ["b", True], kind)
            self.assertEqual(got[kind]["after"], ["a", False], kind)


if __name__ == "__main__":
    unittest.main(verbosity=2)
