"""The terminal view's own words and timing (web/app/terminal.js): the lines the server's control messages write into xterm,
in the interface language and reduced to printable text, the reconnect wait with full jitter, staggered per session, its slow pace
once a session has been down for a minute, and the events socket's doubling wait.

Real programs: the module's pure helpers under node.
Run with: python3 -W error tests/fast/test_terminal_lines.py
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


def run_node(test, body):
    js = "const term = await import('./terminal.js');\nconst i18n = await import('./i18n.js');\n" + body
    r = run_node_script(js, cwd=APP, timeout=30)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class TerminalLines(unittest.TestCase):
    def test_the_server_lines_are_worded_in_each_language_and_its_text_is_printable_and_capped(self):
        got = run_node(self, r"""
const hostile = 'boom\x1b]0;owned\x07\x1b[2J\u009b31m\r\nnext' + 'x'.repeat(500);
const en = { error: term.serverLine({ type: 'error', message: 'no such pane' }), closed: term.serverLine({ type: 'closed' }) };
i18n.setLocale('pt-BR');
const pt = { error: term.serverLine({ type: 'error', message: 'no such pane' }), closed: term.serverLine({ type: 'closed' }) };
const clean = term.printableLine(hostile);
console.log(JSON.stringify({ en, pt, clean, other: term.serverLine({ type: 'resized' }) }));
""")
        self.assertEqual(got["en"], {"error": "\r\n\x1b[31m[error] no such pane\x1b[0m", "closed": "\r\n\x1b[2m[terminal closed]\x1b[0m"})
        self.assertEqual(got["pt"], {"error": "\r\n\x1b[31m[erro] no such pane\x1b[0m", "closed": "\r\n\x1b[2m[terminal fechado]\x1b[0m"})
        self.assertIsNone(got["other"])
        self.assertEqual(len(got["clean"]), 300)
        self.assertTrue(got["clean"].startswith("boom ]0;owned [2J 31m next"), got["clean"][:40])
        self.assertFalse(any(ord(c) < 0x20 or 0x7F <= ord(c) <= 0x9F for c in got["clean"]))

    def test_the_reconnect_wait_is_jittered_up_to_the_cap_and_the_active_session_goes_first(self):
        got = run_node(self, r"""
const at = (r) => () => r;
const span = (cap, rank) => [term.reconnectDelay(cap, rank, at(0)), term.reconnectDelay(cap, rank, at(0.999999))];
console.log(JSON.stringify({ first: span(400, 0), active: span(3000, 0), over: span(9000, 0), second: span(3000, 1),
  third: span(3000, 2), mid: term.reconnectDelay(1000, 0, at(0.5)) }));
""")
        self.assertEqual(got["first"], [400, 400])
        self.assertEqual(got["active"], [400, 3000])
        self.assertEqual(got["over"], [400, 3000])
        self.assertEqual(got["mid"], 700)
        self.assertEqual(got["second"], [3250, 5850])
        self.assertEqual(got["third"], [3500, 6100])
        self.assertGreater(got["second"][0], got["active"][1])


    def test_a_session_down_for_a_minute_tries_every_30_s_and_the_events_socket_doubles_up_to_a_minute(self):
        got = run_node(self, r"""
const at = (r) => () => r;
const slow = (rank, down) => [term.sessionRetryDelay(3000, rank, down, at(0)), term.sessionRetryDelay(3000, rank, down, at(0.999999))];
console.log(JSON.stringify({ early: slow(0, 59999), late: slow(0, 60000), lateSecond: slow(1, 600000),
  events: [0, 1, 2, 3, 5, 6, 40].map((n) => term.eventsRetryDelay(n)) }));
""")
        self.assertEqual(got["early"], [400, 3000])
        self.assertEqual(got["late"], [30000, 35000])
        self.assertEqual(got["lateSecond"], [30250, 35250])
        self.assertEqual(got["events"], [1200, 2400, 4800, 9600, 38400, 60000, 60000])


if __name__ == "__main__":
    unittest.main(verbosity=2)
