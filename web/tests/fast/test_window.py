"""The parts of the windows (web/app/window.js): the button the focus starts on, and a foot only when there is something in it.

Real programs: the page module under node, on the stub page of test_settings_jobs.py.
Run with: python3 -W error tests/fast/test_window.py
"""
import os
import shutil
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "box", "tests", "support"))
import test_settings_jobs as sj  # noqa: E402  (only its stub page and runner: its test classes are not imported by name)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Window(unittest.TestCase):
    def test_the_main_button_is_marked_for_the_focus_and_one_that_destroys_is_not(self):
        got = sj.run_node(self, r"""
const { winButton } = await import('./window.js');
console.log(JSON.stringify(['primary', 'danger', 'quiet', ''].map((kind) => winButton('Go', { kind }).getAttribute('data-main'))));
""")
        self.assertEqual(got, ["", None, None, None])

    def test_there_is_a_foot_only_for_buttons_or_a_hint(self):
        got = sj.run_node(self, r"""
const { makeWindow, winButton } = await import('./window.js');
const foot = (more) => Boolean(makeWindow({ title: 'T', ...more }).querySelector('.win-foot'));
console.log(JSON.stringify([foot({}), foot({ actions: [null] }), foot({ hint: '2 files' }), foot({ actions: winButton('Go') })]));
""")
        self.assertEqual(got, [False, False, True, True])


if __name__ == "__main__":
    unittest.main(verbosity=2)
