"""A user's goal the box dropped can be sent again in one tap (public/app/sysop-chat.js renderResendRow, G59): a turn that failed as
lost, queue_full or service_stopped has "Send again" (its words, once, to its session) and "Edit" (into the composer, not sent); once
sent again it stays as a dim record that says so. A timer run cut short has neither, and its row reads "failed: cut short by a restart".

Real programs: the panel's modules under Node, over the small fake document of test_sysop_labels.py, with a stub for the page's send.
Run with: python3 -W error tests/fast/test_sysop_resend.py
"""
import os
import shutil
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_sysop_labels import run_node, RUNS  # noqa: E402

SETUP = RUNS + r"""
const { actions } = await import('./state.js');
const posts = [];
let release = null;
actions.sendGoal = async (text, opts) => { posts.push([text, opts && opts.session]); await new Promise((r) => { release = r; }); return true; };
const lost = { id: 'g1', source: 'web', prompt: 'merge g07 when green', state: 'failed', running: false, error_code: 'lost',
  reply: 'the sysop restarted', started: now - 60000, ended: now - 50000, actions: [], notes: [] };
const cut = run(2, { state: 'failed', quiet: false, error_code: 'lost', reply: 'the sysop restarted' });
const draw = (turns) => chat.renderSysopFeed({ up: true, bus: 'connected', settings: {}, turns });
const btns = () => feed.querySelectorAll('.turn-resend-btn');
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class ResendLostGoal(unittest.TestCase):
    def test_send_again_sends_once_and_leaves_a_dim_record_and_a_timer_run_has_no_buttons(self):
        got = run_node(self, SETUP + r"""
draw([lost, cut]);
const before = { words: btns().map((b) => b.textContent), reply: feed.querySelector('.turn-reply').textContent,
  runNews: feed.querySelectorAll('.run-news').map((e) => e.textContent), runFail: feed.querySelectorAll('.run-fail').map((e) => e.textContent) };
btns()[0].click();
btns()[0].click();                      // a second quick tap while the first is out
await settle();
const out = posts.length;
release();
await settle();
const row = feed.querySelector('.turn-resend').textContent;
draw([lost, cut, { ...lost, id: 'g2', state: 'running', running: true, error_code: '', reply: '' }]);
const turn = feed.children.find((e) => e.dataset.gid === 'g1');
console.log(JSON.stringify({ ...before, out, posts, row, redrawn: feed.querySelector('.turn-resend').textContent, dim: turn.dataset.resent,
  buttons: btns().length }));
""")
        self.assertEqual(got["words"], ["Send again", "Edit"])                     # only the user's turn: the run has none
        self.assertEqual(got["reply"], "Lost when the Sysop restarted.")
        self.assertEqual(got["runNews"], [])                                       # the run: a dim line of its row, no paragraph (G79)
        self.assertEqual(got["runFail"], ["failed: cut short by a restart"])
        self.assertEqual((got["out"], got["posts"]), (1, [["merge g07 when green", "default"]]))
        self.assertEqual((got["row"], got["redrawn"], got["dim"], got["buttons"]), ("Sent again", "Sent again", "1", 0))

    def test_edit_puts_the_words_in_the_composer_without_sending(self):
        got = run_node(self, SETUP + r"""
let filled = 0;
actions.composerFilled = () => { filled += 1; };
const input = document.getElementById('goal-input');
input.value = '';
draw([{ ...lost, error_code: 'queue_full' }]);
btns()[1].click();
console.log(JSON.stringify({ value: input.value, filled, posts: posts.length, focus: document.activeElement === input }));
""")
        self.assertEqual(got, {"value": "merge g07 when green", "filled": 1, "posts": 0, "focus": True})


if __name__ == "__main__":
    unittest.main()
