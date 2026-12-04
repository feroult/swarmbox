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


if __name__ == "__main__":
    unittest.main()
