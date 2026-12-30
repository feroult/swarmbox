"""The Web Studio's connection to the box (web/app/connection.js): what shows, by what is up and since when (connView,
connNextChangeIn), and the one card that says it, with the steps of an outage, the probe, Retry now and a box that restarts.

Real program: the ES module run directly under Node.
Run with: python3 -W error tests/fast/test_conn_state.py
"""
import json
import os
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "box", "tests", "support"))
from helpers import WEB  # noqa: E402
from _node_runner import run_node_script  # noqa: E402

APP = os.path.join(WEB, "app")

UP = {"eventsUp": True, "everUp": True, "ptyUp": True, "hasActive": True}
DOWN = {"eventsUp": False, "everUp": True, "ptyUp": False, "hasActive": True, "eventsDownAt": 1000, "ptyDownAt": 1000}
BOOT = {"eventsUp": False, "everUp": False, "ptyUp": False, "hasActive": False, "eventsDownAt": 1000}
ALONE = dict(UP, ptyUp=False, ptyDownAt=1000)
PROBE = dict(UP, probeAt=1000)

# name -> (snapshot, now, (card, terminal), ms to the next change): times in ms, the outage or recovery started at 1000
CASES = {
    "healthy": (UP, 5000, ("none", "live"), None),
    "booting": (BOOT, 4999, ("none", "live"), 50),              # the boot screen speaks before the first connection
    "slow_start": (BOOT, 5000, ("waiting", "live"), 6000),
    "blip": (DOWN, 3999, ("none", "live"), 50),                 # under three seconds: nothing flashes
    "waiting": (DOWN, 4000, ("waiting", "offline"), 7000),
    "retry": (DOWN, 11000, ("retry", "offline"), 110000),
    "lost": (DOWN, 121000, ("lost", "offline"), None),
    "retried": (dict(DOWN, retryAt=121000), 121001, ("waiting", "offline"), 9999),   # the steps start over, the card stays
    "events_only_down": (dict(UP, eventsUp=False, eventsDownAt=1000), 4200, ("waiting", "live"), 6800),
    "terminal_blip": (ALONE, 3400, ("none", "live"), 600),      # a tab switch never flashes the dimmed terminal
    "terminal_alone": (ALONE, 4000, ("none", "alone"), None),   # the box answers: that terminal's own notice, no card
    "terminal_after_events": (dict(ALONE, eventsUpAt=60000, backAt=60000), 60400, ("back", "offline"), 1600),
    "no_tab": (dict(UP, ptyUp=False, hasActive=False), 5000, ("none", "live"), None),
    "back": (dict(UP, backAt=1000), 1100, ("back", "live"), 1900),
    "back_over": (dict(UP, backAt=1000), 3000, ("none", "live"), None),
    # a probe of the open events socket (conn-probe.js): the same steps, and the terminal stays live: keys go on into its socket
    "probe_early": (PROBE, 3900, ("none", "live"), 100),
    "probe_waiting": (PROBE, 4000, ("waiting", "live"), 7000),
    "probe_retry": (PROBE, 20000, ("retry", "live"), 101000),
    # a phone cut the sockets of the page it hid: nothing is said to nobody, and the silence counts from the return, with more patience
    "hidden": (dict(DOWN, hidden=True), 500000, ("none", "live"), None),
    "returned": (dict(DOWN, shownAt=500000), 505999, ("none", "live"), 50),
    "returned_and_still_down": (dict(DOWN, shownAt=500000), 506000, ("waiting", "offline"), 4000),
    "down_long_after_the_return": (dict(DOWN, shownAt=1000, eventsDownAt=9000, ptyDownAt=9000), 12000, ("waiting", "offline"), 7000),
    "restarting": (dict(DOWN, restarting=True), 500000, ("restart", "offline"), None),
}

# The page's module with the card, the terminal and a clock of its own; card() is what the person sees and hears.
CARD = r"""
let now = 1_800_000_000_000;
Date.now = () => now;
const timers = new Map(); let ids = 0;
globalThis.setTimeout = (fn, ms) => { timers.set(++ids, { fn, at: now + ms }); return ids; };
globalThis.clearTimeout = (id) => timers.delete(id);
const run = (ms) => {
  const end = now + ms;
  for (;;) {
    const due = [...timers].filter(([, x]) => x.at <= end).sort((a, b) => a[1].at - b[1].at)[0];
    if (!due) break;
    timers.delete(due[0]); now = due[1].at; due[1].fn();
  }
  now = end;
};
const node = () => ({ dataset: {}, hidden: true, on: {}, writes: 0, words: '', isConnected: true, focused: 0,
  classes: new Set(), classList: { toggle() {} }, setAttribute() {},
  get textContent() { return this.words; }, set textContent(v) { this.words = v; this.writes += 1; },
  addEventListener(k, fn) { this.on[k] = fn; }, focus() { this.focused += 1; document.activeElement = this; }, getClientRects: () => [] });
const els = Object.fromEntries(['conn-card', 'conn-text', 'conn-hint', 'conn-retry', 'conn-reload', 'term-wrap'].map((id) => [id, node()]));
els['conn-card'].contains = (n) => n === els['conn-retry'] || n === els['conn-reload'];
globalThis.document = { getElementById: (id) => els[id] || null, activeElement: null, documentElement: { classList: { add() {} } } };
const { state } = await import('./state.js');
const c = await import('./connection.js');
const card = () => [els['conn-card'].dataset.state || 'none', els['conn-text'].words, els['conn-hint'].words,
  ['conn-retry', 'conn-reload'].filter((id) => !els[id].hidden).join('+')];
const net = (up) => { state.eventsConnected = up; state.ptyConnected = up; c.syncConnection(); };
state.activeId = 't1';
net(true);
"""
WAITING = "No answer from the box. Waiting for the connection…"


def run_node(test, body, *args):
    r = run_node_script(body, cwd=APP, argv=args, timeout=30)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout.strip().splitlines()[-1])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class ConnState(unittest.TestCase):
    def test_what_shows_and_when_it_changes_next(self):
        got = run_node(self, r"""
import { connView, connNextChangeIn } from './connection.js';
const out = {};
for (const [name, [s, now]] of Object.entries(JSON.parse(process.argv[1]))) {
  const v = connView(s, now);
  out[name] = [[v.card, v.terminal], connNextChangeIn(s, now)];
}
console.log(JSON.stringify(out));
""", json.dumps(CASES))
        self.assertEqual(got, {k: [list(c[2]), c[3]] for k, c in CASES.items()})


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class ConnCard(unittest.TestCase):
    def test_an_outage_goes_through_its_steps_by_itself_and_ends_with_a_word(self):
        got = run_node(self, CARD + r"""
const seen = [];
net(false); run(2900); seen.push(card());
run(200); seen.push(card());
run(7000); seen.push(card());
run(110000); seen.push(card());
net(true); seen.push(card());
run(2000); seen.push(card());
console.log(JSON.stringify({ seen, writes: els['conn-text'].writes }));
""")
        self.assertEqual(got["seen"], [
            ["none", "", "", ""],
            ["waiting", WAITING, "", ""],
            ["retry", WAITING, "", "conn-retry"],
            ["lost", "No connection to the box.", "Still trying: check the box and your network.", "conn-retry+conn-reload"],
            ["back", "Back online", "", ""],
            ["none", "", "", ""],
        ])
        self.assertEqual(got["writes"], 4)   # the live region is written once per state, not when only a button comes

    def test_a_blip_shows_nothing_at_all(self):
        got = run_node(self, CARD + r"""
net(false); run(2900); net(true); const after = card(); run(5000);
console.log(JSON.stringify({ after, writes: els['conn-text'].writes }));
""")
        self.assertEqual(got, {"after": ["none", "", "", ""], "writes": 0})

    def test_a_phone_opened_again_that_reconnects_in_time_shows_nothing(self):
        got = run_node(self, CARD + r"""
document.visibilityState = 'hidden'; c.syncConnection(); net(false); run(600000);
document.visibilityState = 'visible'; c.syncConnection(); const atOnce = card()[0]; run(5000); net(true); run(5000);
console.log(JSON.stringify({ atOnce, writes: els['conn-text'].writes }));
""")
        self.assertEqual(got, {"atOnce": "none", "writes": 0})

    def test_a_silent_socket_let_go_is_one_outage_from_its_probe_on(self):
        got = run_node(self, CARD + r"""
c.setConnProbe(now); run(30000); const before = card();
state.eventsConnected = false; c.syncConnection(); c.setConnProbe(null);   // the order of conn-probe.js: onGiveUp, then onEnd
const after = card(); run(90000);
console.log(JSON.stringify({ before: before[0], after: after[0], writes: els['conn-text'].writes, late: card()[0] }));
""")
        self.assertEqual(got, {"before": "retry", "after": "retry", "writes": 2, "late": "lost"})

    def test_retry_starts_the_steps_over_and_gives_the_focus_back(self):
        got = run_node(self, CARD + r"""
let pressed = 0;
c.initConnectionCard({ retry: () => { pressed += 1; c.restartConnClock(); } });
net(false); run(10000);
const field = node();
els['conn-card'].on.focusin({ relatedTarget: field }); els['conn-retry'].focus();
els['conn-retry'].on.click();
const now1 = card(); run(10000);
console.log(JSON.stringify({ pressed, state: now1[0], buttons: now1[3], focused: field.focused, again: card()[0] }));
""")
        self.assertEqual(got, {"pressed": 1, "state": "waiting", "buttons": "", "focused": 1, "again": "retry"})

    def test_keys_held_back_are_told_in_the_card(self):
        got = run_node(self, CARD + r"""
net(false); run(3000); c.noteTypingHeld(); const held = card(); net(true); const back = card(); run(3000); net(false); run(3000);
console.log(JSON.stringify([held[2], back[2], card()[2]]));
""")
        self.assertEqual(got, ["Typing is paused until it is back.", "", ""])

    def test_a_box_that_restarts_has_its_own_words_and_no_button(self):
        got = run_node(self, CARD + r"""
c.setBoxRestarting(true); const up = card(); net(false); run(200000); const down = card(); c.setBoxRestarting(false);
console.log(JSON.stringify({ up, down, after: card()[0] }));
""")
        words = ["restart", "The box is restarting. It comes back by itself…", "", ""]
        self.assertEqual(got, {"up": words, "down": words, "after": "lost"})


if __name__ == "__main__":
    unittest.main()
