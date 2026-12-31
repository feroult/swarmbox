"""Settings, the page (web/app/settings.js, settings-find.js): the search over the settings, the words of a setting behind its sign, and
a choice the box refuses.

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
    def test_what_a_setting_does_is_behind_its_sign_and_stays_open_over_a_redraw(self):
        got = sj.run_node(self, r"""
state.settingsOpen = true; state.settingsSection = 'appearance';
settings.renderSettingsBody();
const sign = () => document.querySelectorAll('.s-why')[0];
const open = () => sign().getAttribute('aria-expanded');
const seen = [open()];
await sign().click(); seen.push(open());
settings.renderSettingsBody(); seen.push(open());
await sign().click(); seen.push(open());
console.log(JSON.stringify(seen));
""")
        self.assertEqual(got, ["false", "true", "true", "false"])

    def test_a_refused_choice_goes_back_to_the_value_of_the_box(self):
        got = sj.run_node(self, r"""
let refuse;
const c = settings.makeChoice('x', [{ id: 'a', label: 'A' }, { id: 'b', label: 'B' }], 'a', () => new Promise((_, no) => { refuse = no; }));
c.value = 'b';
const saving = Promise.resolve(c.fire('change')).catch(() => {});
const waits = [c.value, c.classList.contains('is-pending')];
refuse(new Error('no')); await saving; await tick(5);
console.log(JSON.stringify({ waits, after: [c.value, c.classList.contains('is-pending')] }));
""")
        self.assertEqual(got["waits"], ["b", True])
        self.assertEqual(got["after"], ["a", False])


if __name__ == "__main__":
    unittest.main(verbosity=2)
