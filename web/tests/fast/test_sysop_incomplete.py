"""A turn that did not finish never reads "Done" (G74): a goal the sysop ended as incomplete (no accepted `done`: the brain stopped, or the
CLI refused every call it made by a bare name) keeps its code in the snapshot beside its last words, and its refused calls are failed steps
(bots/goals/shape.mjs). The panel draws a warn foot "Didn't finish" with one "Try again" (G59's guard: one request), and
the phone's strip never says how a turn ended while that turn's own foot is on screen (web/app/sysop-chat.js syncLiveStrip).

Real programs: the store and the panel's modules under Node, over the small fake document of test_sysop_labels.py.
Run with: python3 -W error tests/fast/test_sysop_incomplete.py
"""
import os
import shutil
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_sysop_labels import run_node, store_turns  # noqa: E402

INCOMPLETE = """{ id: 'g1', source: 'web', prompt: 'make a schedule called Watch', state: 'failed', running: false, error_code: 'incomplete',
  reply: "The scheduling tool isn't available in this session.", started: now - 9000, ended: now - 2000, notes: [], actions: [
    { ts: now - 9000, ok: false, outcome: 'failed', fn: 'schedule', code: 'unknown_name', fields: {}, summary: 'refused: unknown name',
      act: { fn: 'schedule', args: {} } },
    { ts: now - 9000, ok: false, outcome: 'failed', fn: 'done', code: 'unknown_name', fields: {}, summary: 'refused: unknown name',
      act: { fn: 'done', args: {} } }] }"""

# the phone's strip, which state.js looks up by id when it is imported
STRIP = r"""
for (const id of ['sysop-live-strip', 'sysop-live-strip-text']) {
  const el = new El0(id === 'sysop-live-strip' ? 'div' : 'span');
  el.id = id;
  body.appendChild(el);
}
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class TurnThatDidNotFinish(unittest.TestCase):
    def test_the_store_keeps_the_incomplete_code_beside_the_last_words_and_the_refused_calls_are_failed_steps(self):
        turns = store_turns(self, {"automations": []}, {
            "g1": {"source": "web", "text": "make a schedule called Watch", "state": "failed", "error_code": "incomplete",
                   "error": "the brain ended its turn without calling done (it called schedule, done by the bare names, which the CLI refused)",
                   "summary": "The scheduling tool isn't available.", "brain": {"refused_tools": ["schedule", "done"]}},
            "g2": {"source": "web", "text": "list the tabs", "state": "failed", "error_code": "incomplete", "summary": "",
                   "error": "the brain ended its turn without calling done"},
            "g3": {"source": "web", "text": "make Pulse", "state": "done", "summary": "Pulse runs every 10 minutes.",
                   "brain": {"retried": ["schedule"], "refused_tools": ["schedule"]}},
        })
        by = {t["id"]: t for t in turns}
        g1, g2, g3 = by["g1"], by["g2"], by["g3"]
        self.assertEqual((g1["error_code"], g1["reply"]), ("incomplete", "The scheduling tool isn't available."))
        self.assertEqual([(a["fn"], a["ok"], a.get("code")) for a in g1["actions"]], [("schedule", False, "unknown_name"), ("done", False, "unknown_name")])
        self.assertEqual((g2["error_code"], bool(g2.get("error_raw"))), ("incomplete", True))
        # a retry that recovered is a plain Done: the refused attempt did nothing and is not a step
        self.assertEqual((g3["error_code"], g3["actions"]), ("", []))

    def test_it_shows_a_warn_foot_and_its_failed_steps_never_done_in_both_languages(self):
        got = run_node(self, r"""
const out = {};
for (const loc of ['en-US', 'pt-BR']) {
  I.setLocale(loc);
  chat.renderSysopFeed({ up: true, bus: 'connected', settings: {}, turns: [] });     // a feed drawn again only when its turns change
  chat.renderSysopFeed({ up: true, bus: 'connected', settings: {}, turns: [%s, { ...%s, id: 'g2', reply: 'the brain ended its turn without calling done',
    error_raw: 'the brain ended its turn without calling done', actions: [] }] });
  const feed = document.getElementById('sysop-feed');
  const turn = (id) => feed.children.find((e) => e.dataset.gid === id);
  const foot = (id) => turn(id).querySelector('.turn-foot');
  out[loc] = { state: foot('g1').dataset.state, foot: foot('g1').querySelector('.turn-foot-text').textContent,
    steps: turn('g1').querySelectorAll('.turn-acts li').map((li) => [li.querySelector('.turn-act-words').textContent,
      li.querySelector('.turn-act-open').textContent, li.querySelector('.turn-act-result').textContent]),
    reply: turn('g1').querySelector('.turn-reply').textContent,
    buttons: turn('g1').querySelectorAll('.turn-resend-btn').map((b) => b.textContent),
    // left only the sysop's own English sentence: no reply, the foot says it; and no internals in the steps
    bare: { reply: Boolean(turn('g2').querySelector('.turn-reply')), notes: turn('g2').querySelectorAll('.note').length,
      foot: foot('g2').dataset.state } };
}
console.log(JSON.stringify(out));
""" % (INCOMPLETE, INCOMPLETE))
        en, pt = got["en-US"], got["pt-BR"]
        self.assertEqual((en["state"], en["foot"], pt["foot"]), ("incomplete", "Didn't finish", "Não terminou"))
        self.assertEqual(en["steps"], [["schedule not created", "✕", "Called by a wrong name: nothing was done"],
                                       ["reply not sent", "✕", "Called by a wrong name: nothing was done"]])
        self.assertEqual(pt["steps"][0], ["agendamento não criado", "✕", "Chamada por um nome errado: nada foi feito"])
        self.assertEqual(en["reply"], "The scheduling tool isn't available in this session.")
        self.assertEqual((en["buttons"], pt["buttons"]), (["Try again"], ["Tentar de novo"]))
        self.assertEqual(en["bare"], {"reply": False, "notes": 0, "foot": "incomplete"})

    def test_try_again_sends_the_words_once_and_leaves_a_dim_record(self):
        got = run_node(self, r"""
const { actions } = await import('./state.js');
const posts = [];
let release = null;
actions.sendGoal = async (text, opts) => { posts.push([text, opts && opts.session]); await new Promise((r) => { release = r; }); return true; };
const draw = () => chat.renderSysopFeed({ up: true, bus: 'connected', settings: {}, turns: [%s] });
draw();
const feed = document.getElementById('sysop-feed');
const btn = () => feed.querySelector('.turn-resend-btn');
btn().click();
btn().click();                      // a second quick tap while the first is out
await settle();
const out = posts.length;
release();
await settle();
draw();
console.log(JSON.stringify({ out, posts, row: feed.querySelectorAll('.turn-resend').length, foot: feed.querySelector('.turn-foot-text').textContent, buttons: feed.querySelectorAll('.turn-resend-btn').length }));
""" % INCOMPLETE)
        self.assertEqual((got["out"], got["posts"]), (1, [["make a schedule called Watch", "default"]]))
        self.assertEqual((got["row"], got["foot"], got["buttons"]), (0, "Didn't finish · sent again", 0))   # said in the foot (G81)

    def test_the_phone_strip_never_says_how_a_turn_ended_while_its_foot_is_on_screen(self):
        got = run_node(self, r"""
let _vnow = now;
let _vseq = 0;
let _vtimers = [];
globalThis.setTimeout = (fn, ms = 0, ...a) => {
  const t = { id: ++_vseq, fn: () => fn(...a), at: _vnow + Math.max(0, ms) };
  _vtimers.push(t);
  return t.id;
};
globalThis.clearTimeout = (id) => { _vtimers = _vtimers.filter((t) => t.id !== id); };
const advance = async (ms) => {
  const end = _vnow + ms;
  for (;;) {
    const due = _vtimers.filter((t) => t.at <= end).sort((a, b) => a.at - b.at || a.id - b.id)[0];
    if (!due) break;
    _vtimers = _vtimers.filter((t) => t !== due);
    _vnow = Math.max(_vnow, due.at);
    due.fn();
  }
  _vnow = end;
};
const feed = document.getElementById('sysop-feed');
const strip = document.getElementById('sysop-live-strip');
const text = document.getElementById('sysop-live-strip-text');
let footTop = 100;                  // the feed is 0-400 px: the turn's foot on screen, then scrolled out
El0.prototype.getBoundingClientRect = function () {
  if (this === feed) return { top: 0, bottom: 400, height: 400 };
  return this.className === 'turn-foot' ? { top: footTop, bottom: footTop + 16, height: 16 } : { top: 0, bottom: 0, height: 0 };
};
const running = { id: 'g1', source: 'web', prompt: 'list the tabs', state: 'running', running: true, started: now - 3000, ended: 0,
  actions: [], notes: [], reply: '' };
const done = { ...running, state: 'done', running: false, ended: now, reply: 'Three tabs.' };
const seen = [];
const watch = () => seen.push(text.textContent);
const cycle = async (id) => {
  const r = { ...running, id }, d = { ...done, id };
  chat.renderSysopFeed({ up: true, bus: 'connected', settings: {}, turns: [r] });
  chat.syncLiveStrip(true, [r], 'Thinking…', 3);
  seen.length = 0;
  chat.syncLiveStrip(false, [d], '', 0);
  watch();
  chat.renderSysopFeed({ up: true, bus: 'connected', settings: {}, turns: [d] });
  await advance(400);
  watch();
  return { seen: [...seen], hidden: strip.classList.contains('hidden') };
};
const onScreen = await cycle('g1');
footTop = 900;
const offScreen = await cycle('g2');
console.log(JSON.stringify({ onScreen, offScreen }));
""", dom_extra=STRIP)
        self.assertEqual(got["onScreen"], {"seen": ["", ""], "hidden": True})
        self.assertEqual(got["offScreen"]["seen"][0], "Done · 3s")     # scrolled away from its foot: the strip says it for a moment


if __name__ == "__main__":
    unittest.main()
