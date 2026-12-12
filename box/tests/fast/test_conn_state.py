"""The Web Studio's connection state (public/app/state.js connView / connNextChangeIn): events up/down x PTY up/down x time elapsed.

Real program: the ES module run directly under Node.
Run with: python3 -W error tests/fast/test_conn_state.py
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

# name -> (snapshot, now): times in ms, the outage or recovery started at 1000
CASES = {
    "healthy": ({"eventsUp": True, "everUp": True, "ptyUp": True, "hasActive": True}, 5000),
    "booting": ({"eventsUp": False, "everUp": False, "ptyUp": False, "hasActive": False, "eventsDownAt": 1000}, 1500),
    "slow_start": ({"eventsUp": False, "everUp": False, "ptyUp": False, "hasActive": False, "eventsDownAt": 1000}, 5000),
    "lost": ({"eventsUp": False, "everUp": True, "ptyUp": False, "hasActive": True, "eventsDownAt": 1000, "ptyDownAt": 1000}, 1001),
    "lost_9s": ({"eventsUp": False, "everUp": True, "ptyUp": False, "hasActive": True, "eventsDownAt": 1000, "ptyDownAt": 1000}, 10999),
    "stuck": ({"eventsUp": False, "everUp": True, "ptyUp": False, "hasActive": True, "eventsDownAt": 1000, "ptyDownAt": 1000}, 11000),
    "events_only_down": ({"eventsUp": False, "everUp": True, "ptyUp": True, "hasActive": True, "eventsDownAt": 1000}, 1200),
    "pty_blip": ({"eventsUp": True, "everUp": True, "ptyUp": False, "hasActive": True, "ptyDownAt": 1000}, 1400),
    "pty_down": ({"eventsUp": True, "everUp": True, "ptyUp": False, "hasActive": True, "ptyDownAt": 1000}, 2600),
    "no_tab": ({"eventsUp": True, "everUp": True, "ptyUp": False, "hasActive": False}, 5000),
    "back": ({"eventsUp": True, "everUp": True, "ptyUp": False, "hasActive": True, "backAt": 1000, "ptyDownAt": 1000}, 1100),
    "back_over": ({"eventsUp": True, "everUp": True, "ptyUp": True, "hasActive": True, "backAt": 1000}, 3000),
    # a probe of the open events socket (conn-probe.js) sent at 1000 and not answered yet
    "probe_early": ({"eventsUp": True, "everUp": True, "ptyUp": True, "hasActive": True, "probeAt": 1000}, 2000),
    "waiting": ({"eventsUp": True, "everUp": True, "ptyUp": True, "hasActive": True, "probeAt": 1000}, 2500),
    "waiting_long": ({"eventsUp": True, "everUp": True, "ptyUp": True, "hasActive": True, "probeAt": 1000}, 20000),
    "probe_but_down": ({"eventsUp": False, "everUp": True, "ptyUp": False, "hasActive": True, "eventsDownAt": 1000, "ptyDownAt": 1000,
                        "probeAt": 1000}, 2500),
}


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class ConnState(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        js = r"""
import { connView, connNextChangeIn } from './state.js';
const cases = JSON.parse(process.argv[1]);
const out = {};
for (const [name, [snap, now]] of Object.entries(cases)) out[name] = { ...connView(snap, now), next: connNextChangeIn(snap, now) };
console.log(JSON.stringify(out));
"""
        r = subprocess.run(["node", "--input-type=module", "-e", js, json.dumps(CASES)], cwd=APP, capture_output=True, text=True, timeout=30)
        if r.returncode != 0:
            raise AssertionError(r.stderr)
        cls.got = json.loads(r.stdout)

    def view(self, name):
        g = self.got[name]
        return g["banner"], g["pill"], g["terminal"]

    def test_views(self):
        expected = {
            "healthy": ("none", "ok", "live"),
            "booting": ("none", "ok", "live"),       # the boot screen speaks before the first connection
            "slow_start": ("lost", "ok", "live"),
            "lost": ("lost", "ok", "offline"),       # at once: the banner and the terminal
            "lost_9s": ("lost", "ok", "offline"),
            "stuck": ("stuck", "ok", "offline"),     # after 10 s: what to check, Retry now
            "events_only_down": ("lost", "ok", "live"),
            "pty_blip": ("none", "warn", "live"),    # a tab switch or blip never flashes the offline terminal
            "pty_down": ("none", "warn", "offline"),
            "no_tab": ("none", "ok", "live"),
            "back": ("back", "warn", "live"),
            "back_over": ("none", "ok", "live"),
            "probe_early": ("none", "ok", "live"),  # an answer within 1.5 s shows nothing
            "waiting": ("waiting", "ok", "live"),   # neutral words, and the terminal stays live: keys go on into its socket
            "waiting_long": ("waiting", "ok", "live"),
            "probe_but_down": ("lost", "ok", "offline"),  # a socket that closed speaks for itself
        }
        self.assertEqual({k: self.view(k) for k in expected}, expected)

    def test_next_change_wakes_for_each_timed_step_and_sleeps_when_steady(self):
        self.assertEqual(self.got["lost"]["next"], 1499)      # the earliest step ahead: the PTY grace
        self.assertEqual(self.got["lost_9s"]["next"], 50)     # the hint 1 ms away, at the floor of a wake-up
        self.assertEqual(self.got["back"]["next"], 1400)
        self.assertIsNone(self.got["stuck"]["next"])
        self.assertIsNone(self.got["healthy"]["next"])
        self.assertIsNone(self.got["back_over"]["next"])
        self.assertEqual(self.got["probe_early"]["next"], 500)  # the banner shows 1.5 s after the probe
        self.assertIsNone(self.got["waiting"]["next"])

if __name__ == "__main__":
    unittest.main()
