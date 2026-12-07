"""A user's goal the box dropped can be sent again in one tap (public/app/sysop-chat.js renderResendRow, G59): a turn that failed as
lost, queue_full or service_stopped has "Send again" (its words, once, to its session) and "Edit" (into the composer, not sent); once
sent again it stays as a dim record that says so. A timer run cut short has neither, and its row reads "cut short by a restart" (G80).

Real programs: the panel's modules under Node, over the small fake document of test_sysop_labels.py, with a stub for the page's send.
Run with: python3 -W error tests/fast/test_sysop_resend.py
"""
import os
import re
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
        self.assertEqual(got["reply"], "Cut short by a restart of the Sysop.")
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
// a language switch reloads the page, which keeps the words it showed (G85): each language draws a goal of its own
for (const loc of ['en-US', 'pt-BR']) { I.setLocale(loc); quota.id = 'u2' + loc; draw([]); drawQ(); out[loc] = turnOf(quota.id); }
btns()[0].click();
btns()[0].click();                      // G59's guard: a second tap while the first is out
await settle();
release();
await settle();
console.log(JSON.stringify({ ...out, posts, after: turnOf(quota.id) }));
""")
        en, pt = got["en-US"], got["pt-BR"]
        self.assertRegex(en["reply"], r"^The Sysop is out of quota until .*\d\d:\d\d [AP]M\.$")   # when quota comes back
        self.assertRegex(pt["reply"], r"^O Sysop está sem cota até .*\d\d:\d\d\.$")
        self.assertEqual((en["foot"], pt["foot"]), ("Failed<1s", "Falhou<1s"))     # a failure at once still says how long
        self.assertEqual((en["buttons"], pt["buttons"]), (["Try again"], ["Tentar de novo"]))   # its words were fine: no Edit
        self.assertEqual(en["steps"], 0)                                       # no step ran: no "▸ 1 step"
        self.assertEqual(en["title"], "")                                      # never what the brain wrote (G84)
        self.assertEqual(got["posts"], [["is beta ok?", "default"]])
        self.assertEqual((got["after"]["foot"], got["after"]["buttons"]), ("Falhou · enviado de novo<1s", []))

    def test_a_quota_failure_says_one_cause_and_one_time_and_once_the_sysop_works_again_a_dim_line_is_added_under_it(self):
        """G84: the failed turn's sentence and the runs' line give one cause and one time (when quota comes back), never a second time
        for the pause, never "timers". G85: after the next goal that worked the sentence is the same element with the same words, and
        "quota back <time>" is appended under it once; the schedules' resume changes nothing more"""
        got = run_node(self, QUOTA + r"""
const out = {};
const rep = () => user(quota.id).querySelector('.turn-reply');
const words = () => rep().childNodes.filter((n) => n.className !== 'turn-reply-after').map((n) => n.textContent).join('');
const after = () => rep().querySelectorAll('.turn-reply-after').map((n) => n.textContent);
for (const loc of ['en-US', 'pt-BR']) {
  I.setLocale(loc);
  quota.id = 'u2' + loc;            // a language switch reloads the page: a goal of its own
  drawQ();
  const el = rep(), node = el.firstChild.firstChild;
  const before = [words(), after(), failLine()];
  drawQ([ok]);                          // the next goal that worked
  const afterOk = [words(), after(), failLine()];
  drawQ([ok], [resumed]);
  out[loc] = { before, afterOk, after: [words(), after(), failLine()], same: rep() === el && rep().firstChild.firstChild === node,
    text: feed.textContent, back: I.t('sysop.fail_back_quota', { time: new Intl.DateTimeFormat(loc, { hour: '2-digit', minute: '2-digit' }).format(new Date(ok.started)) }) };
}
console.log(JSON.stringify(out));
""")
        en, pt = got["en-US"], got["pt-BR"]
        self.assertRegex(en["before"][2], r"^failed: out of quota until \d\d?:\d\d [AP]M · schedules paused$")
        self.assertRegex(pt["before"][2], r"^falhou: sem cota até \d\d:\d\d · agendamentos pausados$")
        self.assertRegex(pt["back"], r"^cota de volta às \d\d:\d\d$")
        for g in (en, pt):
            self.assertEqual(g["before"][1], [])
            self.assertEqual(g["afterOk"], [g["before"][0], [g["back"]], g["before"][2]])   # the sentence kept, the line added once
            self.assertEqual(g["after"], g["afterOk"])
            self.assertTrue(g["same"], "the same element and text node")
            self.assertEqual(len(re.findall(r"\d\d?:\d\d", g["before"][2])), 1)       # one time on the line
            self.assertNotRegex(g["text"].lower(), r"timer")

if __name__ == "__main__":
    unittest.main()
