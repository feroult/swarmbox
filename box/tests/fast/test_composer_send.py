"""A failed send keeps what the user typed (public/app/composer-send.js composerSender, G52): the composer is cleared only after the
Sysop took the goal; a failure keeps the text with the cursor at its end and shows "Not sent · <reason>" with Retry until a send works
or the text changes; one request at a time. And the Sysop's header dot turns --warn, titled Offline, while the events socket is down
(public/app/connection.js syncConnection).

Real programs: the page modules under node, with plain objects for the elements and a fetch-like stub.
Run with: python3 -W error tests/fast/test_composer_send.py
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

# a composer of plain objects; `answers` is the queue of what each post does: 'reject' (no network), a status, or 'hold' (stays out
# until release() is called)
SETUP = r"""
const { composerSender } = await import('./composer-send.js');
const input = { value: '', disabled: false, sel: null, setSelectionRange(a, b) { this.sel = [a, b]; } };
const line = { hidden: true };
const lineText = { textContent: '' };
const btn = { disabled: false };
const posts = [];
const answers = [];
let release = null;
const post = async (goal) => {
  posts.push(goal);
  const a = answers.shift();
  if (a === 'reject') return { ok: false, offline: true, reason: 'No connection' };
  if (a === 'hold') { await new Promise((r) => { release = r; }); return { ok: true }; }
  if (a >= 200 && a < 300) return { ok: true };
  return { ok: false, reason: `The box answered ${a}` };
};
const c = composerSender({ input, line, lineText, buttons: () => [btn], post, head: () => 'Not sent' });
const view = () => ({ value: input.value, sel: input.sel, hidden: line.hidden, text: lineText.textContent, posts: posts.slice() });
"""


def run_node(test, body, cwd=APP, setup=SETUP):
    r = subprocess.run(["node", "--input-type=module", "-e", setup + body + "\nprocess.exit(0);\n"], cwd=cwd, capture_output=True,
                       text=True, timeout=30)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class ComposerSend(unittest.TestCase):
    def test_a_network_failure_keeps_the_text_and_retry_sends_it_once_then_clears(self):
        got = run_node(self, r"""
input.value = 'teste offline';
answers.push('reject', 200);
const failed = { ok: await c.send(), ...view() };
const retried = { ok: await c.retry(), ...view() };
console.log(JSON.stringify({ failed, retried }));
""")
        self.assertEqual(got["failed"], {"ok": False, "value": "teste offline", "sel": [13, 13], "hidden": False,
                                         "text": "Not sent · No connection", "posts": ["teste offline"]})
        self.assertEqual(got["retried"], {"ok": True, "value": "", "sel": [13, 13], "hidden": True, "text": "",
                                          "posts": ["teste offline", "teste offline"]})

    def test_a_503_keeps_the_text_with_its_reason(self):
        got = run_node(self, r"""
input.value = 'run the checks';
answers.push(503);
await c.send();
console.log(JSON.stringify(view()));
""")
        self.assertEqual((got["value"], got["hidden"], got["text"]), ("run the checks", False, "Not sent · The box answered 503"))

    def test_editing_the_text_hides_the_line_and_an_unchanged_text_keeps_it(self):
        got = run_node(self, r"""
input.value = 'deploy';
answers.push('reject');
await c.send();
c.edited();
const same = line.hidden;
input.value = 'deploy now';
c.edited();
console.log(JSON.stringify({ same, edited: line.hidden, unsent: c.unsent }));
""")
        self.assertEqual(got, {"same": False, "edited": True, "unsent": None})

    def test_a_second_press_while_the_request_is_out_sends_nothing_and_words_typed_meanwhile_stay(self):
        got = run_node(self, r"""
input.value = 'first';
answers.push('hold');
const out = c.send();
await Promise.resolve();
const during = { pending: c.pending, btn: btn.disabled, second: await c.send() };
input.value = 'first and more';
release();
await out;
console.log(JSON.stringify({ during, after: { pending: c.pending, btn: btn.disabled, value: input.value, posts } }));
""")
        self.assertEqual(got["during"], {"pending": True, "btn": True, "second": False})
        self.assertEqual(got["after"], {"pending": False, "btn": False, "value": "and more", "posts": ["first"]})

    def test_a_text_kept_offline_is_sent_by_itself_when_the_connection_is_back(self):
        got = run_node(self, r"""
input.value = 'check the tabs';
answers.push('reject', 200);
await c.send();
const sent = await c.online();
console.log(JSON.stringify({ sent, ...view() }));
""")
        self.assertEqual((got["sent"], got["value"], got["hidden"], got["posts"]), (True, "", True, ["check the tabs"] * 2))

    def test_the_automatic_resend_happens_once_and_a_second_failure_waits_for_retry(self):
        got = run_node(self, r"""
input.value = 'check the tabs';
answers.push('reject', 'reject');
await c.send();
await c.online();
const again = await c.online();
console.log(JSON.stringify({ again, ...view() }));
""")
        self.assertEqual((got["again"], got["hidden"], got["text"], len(got["posts"])), (False, False, "Not sent · No connection", 2))

    def test_the_connection_back_sends_nothing_after_a_non_network_failure_or_an_edit(self):
        got = run_node(self, r"""
input.value = 'a';
answers.push(503);
await c.send();
const after503 = await c.online();
input.value = 'b';
answers.push('reject');
await c.send();
input.value = 'b edited';
const afterEdit = await c.online();
console.log(JSON.stringify({ after503, afterEdit, posts }));
""")
        self.assertEqual(got, {"after503": False, "afterEdit": False, "posts": ["a", "b"]})


# the page's state module with only the Sysop's dot drawn
DOT_SETUP = r"""
const dot = { dataset: { state: 'idle' }, title: 'Sysop: ready', attrs: {}, setAttribute(k, v) { this.attrs[k] = v; } };
globalThis.document = { getElementById: (id) => (id === 'sysop-dot' ? dot : null), documentElement: { classList: { add() {} } } };
const { state } = await import('./state.js');
const { syncConnection } = await import('./connection.js');
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class SysopDotWhileOffline(unittest.TestCase):
    def test_the_dot_warns_offline_while_the_events_socket_is_down_and_gets_its_title_back(self):
        got = run_node(self, r"""
state.eventsConnected = true;
syncConnection();
state.eventsConnected = false;
syncConnection();
const down = { conn: dot.dataset.conn || '', title: dot.title, label: dot.attrs['aria-label'] };
state.eventsConnected = true;
syncConnection();
console.log(JSON.stringify({ down, up: { conn: dot.dataset.conn || '', title: dot.title, label: dot.attrs['aria-label'] } }));
""", setup=DOT_SETUP)
        self.assertEqual(got["down"]["conn"], "down")
        self.assertNotEqual(got["down"]["title"], "Sysop: ready")
        self.assertEqual(got["down"]["label"], got["down"]["title"])
        self.assertEqual(got["up"], {"conn": "", "title": "Sysop: ready", "label": "Sysop: ready"})


if __name__ == "__main__":
    unittest.main()
