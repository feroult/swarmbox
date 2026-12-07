"""A user's goal the box dropped can be sent again in one tap (public/app/sysop-chat.js renderResendRow, G59): a turn that failed as
lost, queue_full or service_stopped has "Send again" (its words, once, to its session) and "Edit" (into the composer, not sent); once
sent again it stays as a dim record that says so. A timer run cut short has neither, and its row reads "cut short by a restart" (G80).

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
const foot = () => feed.children.find((e) => e.dataset.gid === 'g1').querySelector('.turn-foot-text').textContent;
const row = [feed.querySelectorAll('.turn-resend').length, foot()];
draw([lost, cut, { ...lost, id: 'g2', state: 'running', running: true, error_code: '', reply: '' }]);
const turn = feed.children.find((e) => e.dataset.gid === 'g1');
console.log(JSON.stringify({ ...before, out, posts, row, redrawn: [feed.querySelectorAll('.turn-resend').length, foot()], dim: turn.dataset.resent,
  buttons: btns().length }));
""")
        self.assertEqual(got["words"], ["Send again", "Edit"])                     # only the user's turn: the run has none
        self.assertEqual(got["reply"], "Lost when the Sysop restarted.")
        self.assertEqual(got["runNews"], [])                                       # the run: a dim line of its row, no paragraph (G79)
        self.assertEqual(got["runFail"], ["cut short by a restart"])
        self.assertEqual((got["out"], got["posts"]), (1, [["merge g07 when green", "default"]]))
        # once sent again the buttons go and the foot says it, also after a redraw (G81)
        self.assertEqual((got["row"], got["redrawn"], got["dim"], got["buttons"]), ([0, "Failed · sent again"], [0, "Failed · sent again"], "1", 0))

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


# G81 (G21c fixture: a first run, a baseline with words and no notify, quiet runs, a notify): the user's turn and two schedules fail on
# quota, the breaker pauses the timers; `back` adds the goal that worked after it, and the timers' resume event
QUOTA = SETUP + r"""
const until = now + 2 * 3600000;
const raw = 'the brain exited with status 1: Claude AI usage limit reached|' + Math.floor(until / 1000);
const w = (n, x = {}) => run(n, { id: 'w' + n, automation_name: 'Watch', ...x });
const p = (n, x = {}) => run(n, { id: 'p' + n, automation: 'a2', automation_name: 'Pulse', quiet: false, reply: 'pulse ok', ...x });
const q = (n, code) => ({ state: 'failed', quiet: false, reply: raw, error_raw: raw, error_code: code, error_until: until });
const quota = { id: 'u2', source: 'web', prompt: 'is beta ok?', state: 'failed', running: false, reply: raw, error_raw: raw,
  error_code: 'brain_quota', error_until: until, actions: [], notes: [] };
const turns = [w(1, { quiet: false, reply: 'Baseline saved: alpha and beta are idle\nat an empty bash prompt.' }), p(1), w(2), p(2, { same_as_prev: true }),
  w(3, { quiet: false, actions: [NOTIFIED], reply: 'beta has new output' }), quota, w(4, q(4, 'brain_paused_quota')), p(4, q(4, 'brain_paused_quota'))];
turns.forEach((x, i) => { x.started = now - (20 - i) * 60000; x.ended = x.started + (x.id === 'u2' ? 400 : 4000); });
const ok = { id: 'u3', source: 'web', prompt: 'say hi', state: 'done', running: false, reply: 'Hi.', actions: [], notes: [],
  started: now - 5 * 60000, ended: now - 5 * 60000 + 2000 };
const resumed = { id: 'ev_9_aa', kind: 'automation', phase: 'resumed', auto: 'Watch, Pulse', ts: ok.ended + 50 };
const drawQ = (more = [], events = []) => chat.renderSysopFeed({ up: true, bus: 'connected', settings: {}, turns: turns.concat(more), events });
const user = (id) => feed.children.find((e) => e.dataset.gid === id);
const turnOf = (id) => ({ reply: user(id).querySelector('.turn-reply').textContent, foot: user(id).querySelector('.turn-foot').textContent,
  steps: user(id).querySelectorAll('.turn-acts-toggle').length, buttons: user(id).querySelectorAll('.turn-resend-btn').map((b) => b.textContent),
  title: user(id).querySelector('.turn-reply').title || '' });
const failLine = () => feed.querySelectorAll('.run-fail').map((e) => e.textContent).join(' | ');
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class QuotaFailedTurn(unittest.TestCase):
    def test_a_quota_failed_turn_has_its_time_one_try_again_and_no_empty_steps(self):
        got = run_node(self, QUOTA + r"""
const out = {};
for (const loc of ['en-US', 'pt-BR']) { I.setLocale(loc); draw([]); drawQ(); out[loc] = turnOf('u2'); }
btns()[0].click();
btns()[0].click();                      // G59's guard: a second tap while the first is out
await settle();
release();
await settle();
console.log(JSON.stringify({ ...out, posts, after: turnOf('u2') }));
""")
        en, pt = got["en-US"], got["pt-BR"]
        self.assertRegex(en["reply"], r"^The Sysop is out of quota until .*\d\d:\d\d [AP]M\.$")   # when quota comes back
        self.assertRegex(pt["reply"], r"^O Sysop está sem cota até .*\d\d:\d\d\.$")
        self.assertEqual((en["foot"], pt["foot"]), ("Failed<1s", "Falhou<1s"))     # a failure at once still says how long
        self.assertEqual((en["buttons"], pt["buttons"]), (["Try again"], ["Tentar de novo"]))   # its words were fine: no Edit
        self.assertEqual(en["steps"], 0)                                       # no step ran: no "▸ 1 step"
        self.assertIn("usage limit reached|", en["title"])                     # what the brain wrote stays reachable
        self.assertEqual(got["posts"], [["is beta ok?", "default"]])
        self.assertEqual((got["after"]["foot"], got["after"]["buttons"]), ("Falhou · enviado de novo<1s", []))

    def test_once_the_sysop_works_again_the_old_pause_reads_in_the_past(self):
        got = run_node(self, QUOTA + r"""
const out = {};
for (const loc of ['en-US', 'pt-BR']) {
  I.setLocale(loc);
  drawQ();
  const before = [turnOf('u2').reply, failLine()];
  drawQ([ok]);                          // the next goal that worked
  const afterOk = [turnOf('u2').reply, failLine()];
  drawQ([ok], [resumed]);
  out[loc] = { before, afterOk, after: [turnOf('u2').reply, failLine()], text: feed.textContent };
}
console.log(JSON.stringify(out));
""")
        en, pt = got["en-US"], got["pt-BR"]
        self.assertRegex(en["before"][1], r"failed: out of quota until \d\d?:\d\d [AP]M · timers paused$")
        self.assertRegex(en["afterOk"][0], r"^The Sysop was out of quota\.$")
        self.assertRegex(en["afterOk"][1], r"failed: out of quota until [^·]+ · timers paused until \d\d?:\d\d [AP]M$")
        self.assertRegex(pt["afterOk"][1], r"falhou: sem cota até \d\d:\d\d · timers pausados até \d\d:\d\d$")
        self.assertEqual(pt["afterOk"][0], "O Sysop estava sem cota.")
        self.assertEqual(en["after"], en["afterOk"])                           # the resume event says the same time
        self.assertNotIn("timers estão pausados", pt["text"])
        self.assertNotRegex(pt["text"], r"timers pausados(?! até)")


if __name__ == "__main__":
    unittest.main()
