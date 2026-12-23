"""The Web Studio's probe as it comes back into view (public/app/conn-probe.js, docs/power.md "What the person sees while the front
door holds"): a ping on the open events socket, ended by any message; none on a socket that is not open, nor two at once; no answer
in GIVE_UP_MS lets that socket go, and when a terminal's is let go (socketStalled); an input is worth a probe only after a minute without input. Keys typed meanwhile go into the
terminal's open socket, which the browser keeps (terminal.js sendPtyInput).

Real programs: the modules under node, with a fake socket, clock and timers.
Run with: python3 -W error tests/fast/test_conn_probe.py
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

SETUP = r"""
const { createConnProbe, inputWorthAProbe, socketStalled, GIVE_UP_MS, QUIET_MS } = await import('./conn-probe.js');
let now = 1000;
const timers = [];
const log = [];
const sock = { readyState: 1, sent: [], send(d) { this.sent.push(JSON.parse(d)); } };
let current = sock;
const probe = createConnProbe({
  socket: () => current,
  onStart: (at) => log.push(['start', at]),
  onEnd: () => log.push(['end']),
  onGiveUp: (ws) => log.push(['give-up', ws === sock]),
  now: () => now,
  setTimer: (fn, ms) => { const t = { fn, at: now + ms, live: true }; timers.push(t); return t; },
  clearTimer: (t) => { t.live = false; },
});
const run = (ms) => { now += ms; for (const t of timers) if (t.live && t.at <= now) { t.live = false; t.fn(); } };
"""


def run_node(test, body):
    r = subprocess.run(["node", "--input-type=module", "-e", SETUP + body], cwd=APP, capture_output=True, text=True, timeout=30)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout.strip().splitlines()[-1])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class ConnProbe(unittest.TestCase):
    def test_a_ping_waits_for_any_message_and_two_never_overlap(self):
        got = run_node(self, r"""
const first = probe.probe();
const second = probe.probe();          // the focus after the visibilitychange: the same probe
run(1400);
probe.heard();                         // a snapshot, a pong: anything
const after = probe.pending();
run(GIVE_UP_MS);
console.log(JSON.stringify({ first, second, sent: sock.sent, log, after }));
""")
        self.assertEqual(got["first"], True)
        self.assertEqual(got["second"], False)
        self.assertEqual(got["sent"], [{"type": "ping", "id": "p1"}])
        self.assertEqual(got["log"], [["start", 1000], ["end"]])
        self.assertEqual(got["after"], False)

    def test_no_answer_in_time_lets_the_socket_go(self):
        got = run_node(self, r"""
probe.probe();
run(GIVE_UP_MS - 1);
const before = log.length;
run(1);
const again = probe.probe();           // after a give-up a new probe may start (on the new socket, in the page)
console.log(JSON.stringify({ before, log, again, pings: sock.sent.length }));
""")
        self.assertEqual(got["before"], 1)
        self.assertEqual(got["log"][:3], [["start", 1000], ["give-up", True], ["end"]])
        self.assertEqual(got["again"], True)
        self.assertEqual(got["pings"], 2)

    def test_a_socket_that_is_not_open_gets_no_probe_and_a_close_ends_one(self):
        got = run_node(self, r"""
current = { readyState: 0, send() { throw new Error('not open'); } };
const connecting = probe.probe();
current = null;
const none = probe.probe();
current = sock;
probe.probe();
probe.drop();
run(GIVE_UP_MS);
console.log(JSON.stringify({ connecting, none, log }));
""")
        self.assertEqual(got, {"connecting": False, "none": False, "log": [["start", 1000], ["end"]]})

    def test_an_input_is_worth_a_probe_after_a_minute_without_input(self):
        got = run_node(self, r"""
console.log(JSON.stringify([inputWorthAProbe(QUIET_MS - 1), inputWorthAProbe(QUIET_MS), inputWorthAProbe(3600000)]));
""")
        self.assertEqual(got, [False, True, True])

    def test_a_terminals_socket_goes_early_only_when_the_box_is_heard_elsewhere(self):
        got = run_node(self, r"""
const s = (w, at) => socketStalled({ since: 0, ...w }, at);
console.log(JSON.stringify({
  elsewhere: [s({ boxAt: 100 }, 3999), s({ boxAt: 100 }, 4000)],
  justHeard: [s({ boxAt: 9000 }, 10400), s({ boxAt: 9000 }, 10500)],   // a VM that woke: what it held is on its way
  silent: [s({}, 29999), s({}, 30000)],                                // the keys typed into it are kept
  opening: [s({ opening: true }, 11999), s({ opening: true }, 12000)],
  history: [s({ fresh: true, boxAt: 100 }, 20000)],                    // a long history over a slow network
}));
""")
        self.assertEqual(got, {"elsewhere": [False, True], "justHeard": [False, True], "silent": [False, True], "opening": [False, True],
                               "history": [False]})

    def test_keys_typed_while_the_box_is_slow_go_into_the_open_terminal_socket(self):
        r = subprocess.run(["node", "--input-type=module", "-e", r"""
const term = await import('./terminal.js');
// a terminal socket the front door holds: open to the page, nothing comes back
const sent = [];
const sess = { ws: { readyState: 1, send: (d) => sent.push(JSON.parse(d)) }, pendingInput: [] };
term.sendPtyInput('l', sess);
term.sendPtyInput('s\r', sess);
console.log(JSON.stringify({ sent, pending: sess.pendingInput }));
"""], cwd=APP, capture_output=True, text=True, timeout=30)
        self.assertEqual(r.returncode, 0, r.stderr)
        got = json.loads(r.stdout.strip().splitlines()[-1])
        self.assertEqual(got, {"sent": [{"type": "input", "data": "l"}, {"type": "input", "data": "s\r"}], "pending": []})


if __name__ == "__main__":
    unittest.main()
