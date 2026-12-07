"""The Sysop panel's situations (public/app/sysop-layout.js sysopPanelState): from the sysop snapshot's `up`/`bus` and the box config's
install state of the addon, which situation the panel is in and what it shows (title, body, whether the composer takes a goal, the
suggestion chips, the capsule word, the Events tab's empty state).

Real program: the ES module run directly under Node.
Run with: python3 -W error tests/fast/test_sysop_panel_states.py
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


def panel_states(cases):
    body = ("import { sysopPanelState } from './sysop-layout.js';\n"
            "const cases = %s;\n"
            "console.log(JSON.stringify(cases.map(([snap, installed]) => sysopPanelState(snap, installed))));\n" % json.dumps(cases))
    r = subprocess.run(["node", "--input-type=module", "-e", body], cwd=APP, capture_output=True, text=True, timeout=30)
    if r.returncode != 0:
        raise AssertionError(r.stderr)
    return json.loads(r.stdout)


def shown(p):
    return (p["name"], p["title"], p["body"], p["canSend"], p["chips"], p["word"], p["eventsEmpty"])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class SysopPanelStates(unittest.TestCase):
    def test_each_situation_has_its_own_words_and_only_a_running_sysop_takes_goals(self):
        got = panel_states([
            [{"up": True, "bus": "connected"}, True],
            [{"up": True, "bus": ""}, None],            # an older service that does not say: running
            [{"up": True, "bus": "down"}, True],
            [{"up": True, "bus": "stopped"}, None],     # the service ending: installed, whatever the config says yet
            [{"up": False, "bus": ""}, True],
            [{"up": False, "bus": ""}, False],
            [None, False],                              # no snapshot yet
        ])
        self.assertEqual([shown(p) for p in got], [
            ("running", "", "", True, True, "", ""),
            ("running", "", "", True, True, "", ""),
            ("reconnecting", "sysop.panel_reconnecting_title", "sysop.panel_reconnecting_body", False, False,
             "sysop.word_reconnecting", ""),
            ("stopped", "sysop.panel_stopped_title", "sysop.panel_stopped_body", False, False, "sysop.word_offline",
             "sysop.ev_empty_offline"),
            ("stopped", "sysop.panel_stopped_title", "sysop.panel_stopped_body", False, False, "sysop.word_offline",
             "sysop.ev_empty_offline"),
            ("absent", "sysop.panel_absent_title", "sysop.empty_install", False, False, "sysop.word_absent",
             "sysop.ev_empty_absent"),
            ("absent", "sysop.panel_absent_title", "sysop.empty_install", False, False, "sysop.word_absent",
             "sysop.ev_empty_absent"),
        ])
        # a composer that can't send always says why
        self.assertTrue(all(p["reason"] for p in got if not p["canSend"]))

    def test_down_before_the_config_says_whether_it_is_installed_claims_neither(self):
        p, = panel_states([[{"up": False}, None]])
        self.assertEqual(shown(p), ("offline", "sysop.empty_offline", "", False, False, "sysop.word_offline", "sysop.ev_empty_offline"))


def node(body):
    r = subprocess.run(["node", "--input-type=module", "-e", body], cwd=APP, capture_output=True, text=True, timeout=30)
    if r.returncode != 0:
        raise AssertionError(r.stderr)
    return json.loads(r.stdout)


# The composer's box on a 360 px phone, measured in headless Chromium (2026-12-07, G48): 246 px of text at 16 px Inter, about 7.8 px a
# character, so 31 characters; the budget keeps a margin for wide letters.
SHORT_PLACEHOLDER_BUDGET = 28


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class ComposerFits(unittest.TestCase):
    def test_the_placeholder_is_the_longest_of_its_words_that_fits_one_line(self):
        got = node("""import { pickPlaceholder } from './sysop-layout.js';
const fitsIn = (n) => (s) => s.length <= n;
const args = ['Ask Sysop or direct an agent…', 'Ask Sysop…', '(Alt+G)'];
console.log(JSON.stringify([40, 30, 12, 0].map((n) => pickPlaceholder(fitsIn(n), ...args))));""")
        self.assertEqual(got, ["Ask Sysop or direct an agent… (Alt+G)", "Ask Sysop or direct an agent…", "Ask Sysop…", "Ask Sysop…"],
                         "a box not laid out yet (fits nothing) takes the short words")

    def test_the_short_placeholders_fit_one_line_of_a_360_px_phone_in_every_language(self):
        got = node("""import sysop from './i18n/sysop.js';
const keys = ['goal_ask_short', 'goal_redirect_short', 'goal_during_run_short', 'goal_follow_up'];
console.log(JSON.stringify(Object.fromEntries(Object.entries(sysop).map(([loc, tb]) => [loc, keys.map((k) => tb[k])]))));""")
        self.assertIn("pt-BR", got)
        for loc, words in got.items():
            for w in words:
                self.assertLessEqual(len(w), SHORT_PLACEHOLDER_BUDGET, "%s: %r" % (loc, w))


if __name__ == "__main__":
    unittest.main()
