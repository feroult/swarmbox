"""Words of the Sysop panel (G15): automations by name, never a bare id, and every surface worded from fields in the box language.
- The run line, the queued strip, the Events automation rows and the Now view, in pt-BR from the fields the sysop writes
  (automations.run_fields, event_fields), with no English cadence word ("every", "run", "until", "next") and no id like "a2".
- A timer run never changes the composer (placeholder, Send, Stop, Esc): its quiet Stop is on its schedule's row (G53).
- The autonomy policy is a word of the page's language, not "full-auto".
- automations.why_code names each reason an automation ends, so the page can word it.

Real programs: the panel's modules and the gateway's store under Node, over the small fake document of test_sysop_labels.py, and the
sysop's automations module.
Run with: python3 -W error tests/fast/test_sysop_words.py
"""
import json
import os
import re
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_sysop_labels import DOM, APP, STORE  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "container", "addons", "sysop", "lib"))
from swarmbox_sysop import automations as A  # noqa: E402

ENGLISH = re.compile(r"\b(every|run|runs|until|next|ends?|expired|queued|done|skipped|ran|schedule|trigger|automation)\b", re.I)
EXTRA = r"""
for (const [tag, id] of [['div', 'sysop-now'], ['button', 'sysop-tab-chat'], ['button', 'sysop-tab-now'], ['button', 'sysop-tab-events'],
  ['button', 'btn-sysop-stop'], ['span', 'send-label']]) {
  const el = new El0(tag);
  el.id = id;
  panel.appendChild(el);
}
const word = new El0('span');
word.dataset.i18n = 'page.stop';
document.getElementById('btn-sysop-stop').appendChild(word);
// renderSysop draws the whole panel: any other element it looks up is a hidden div (as in test_sysop_labels.py)
document.getElementById = (id) => body.querySelector('#' + id) ||
  (() => { const el = new El0('div'); el.id = id; el.classList.add('hidden'); panel.appendChild(el); return el; })();
"""


def run_node(test, body):
    dom = DOM.replace("const { state } = await import('./state.js');", EXTRA + "const { state } = await import('./state.js');")
    r = subprocess.run(["node", "--input-type=module", "-e", dom + body], cwd=APP, capture_output=True, text=True, timeout=60)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout.strip().splitlines()[-1])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class WordsFromFields(unittest.TestCase):
    def test_every_automation_surface_in_pt_br_is_worded_from_fields_by_name(self):
        got = run_node(self, r'''
const { systemEventRow } = await import(%s);
I.setLocale('pt-BR');
const MIN = 60000;
const auto = { id: 'a2', kind: 'schedule', state: 'active', name: 'Vigia dos testes', every: 7200, cron: '', at: 0, runs: 3,
  next: now + 30 * MIN, expires: now + 7 * 24 * 60 * MIN, prompt: 'olhe os testes', history: [], last_run: null };
// what the sysop writes (service.auto_event, automations.event_fields), through the store
const ev = (phase, extra) => systemEventRow({ id: 'ev_' + phase, kind: 'automation', phase, auto: 'a2', ts: now / 1000 - 60,
  text: 'a2 [active] "Vigia dos testes", every 2 h, 3 runs, next 02:27, until 2026-12-14 10:00: olhe os testes', ...extra });
const evs = [ev('skipped', { name: 'Vigia dos testes', of: 'schedule', every: 7200, why: 'its last goal still runs', why_code: 'still_running' }),
  ev('ended', { name: 'Vigia dos testes', of: 'schedule', every: 7200, runs: 3, why: 'done: 3 runs', why_code: 'max_runs' }),
  ev('ended', { name: 'Porta da beta', of: 'trigger', when: 'idle', label: 'beta', why: 'expired', why_code: 'expired' }),
  // written before events had names: the live automation's name
  ev('skipped', { why: 'its last goal still runs' })];
const snap = { up: true, bus: 'connected', settings: { autonomy: 'full-auto' }, events: evs, notes: [], automations: [auto],
  turns: [{ id: 'r1', source: 'schedule', automation: 'a2', automation_name: 'Vigia dos testes', automation_kind: 'schedule', run: 3,
    every: 7200, prompt: 'olhe os testes', state: 'done', running: false, quiet: false, started: now - MIN, ended: now - MIN + 4000,
    actions: [], notes: [], reply: 'Dois testes falharam.' }] };
state.sysopView = 'events';
events.setSysopView('events');
events.renderEvents(snap);
const out = { events: document.getElementById('sysop-events').querySelectorAll('.sysop-auto-ev').map((r) => r.querySelector('.sysop-sysev-text').textContent).reverse() };   // newest first: back to the order written
events.setSysopView('now');
out.now = document.getElementById('sysop-now').querySelector('.sysop-now-meta').textContent;
const { cadence } = await import('./sysop-mission.js');
out.trigger = cadence({ kind: 'trigger', when: 'idle', label: '2:beta' });      // a label of hc reads as the tab's name
chat.renderSysopFeed(snap);
out.line = document.getElementById('sysop-feed').querySelector('.run-line').textContent;
chat.renderSysopQueue([{ id: 'g9', source: 'schedule', text: '[automation a2 (every 2 h, run 4, until 2026-12-14 10:00)]\nolhe os testes',
  automation_name: 'Vigia dos testes', run: 4 }, { id: 'g10', source: 'trigger', text: '[automation a7 (on tab beta, run 2)]\nx' }]);
out.queue = document.getElementById('sysop-queue-bar').querySelectorAll('.sysop-queue-text').map((x) => x.textContent);
console.log(JSON.stringify(out));
''' % json.dumps(STORE))
        ev = got["events"]
        self.assertEqual(ev[0], "Pulou uma execução de Vigia dos testesa execução anterior ainda rodava · a cada 2 h")
        self.assertEqual(ev[1], "Encerrou Vigia dos testes3 execuções", "an end says its runs (G44), once: not \"depois de 3\" again")
        self.assertEqual(ev[2], "Encerrou Porta da betao prazo acabou")
        self.assertTrue(ev[3].startswith("Pulou uma execução de Vigia dos testes"), ev[3])
        self.assertRegex(got["now"], r"^a cada 2 h · próxima .* · até \d+\xa0\w+\.")
        self.assertEqual(got["trigger"], "quando beta ficar ociosa")
        self.assertIn("Vigia dos testes", got["line"])
        self.assertEqual(got["queue"], ["Vigia dos testes · execução 4", "Gatilho · execução 2"])
        for text in ev + [got["now"], got["line"]] + got["queue"]:
            self.assertNotRegex(text.replace("Vigia dos testes", ""), ENGLISH)
            self.assertNotRegex(text, r"\ba\d+\b")

    def test_a_timer_run_leaves_the_composer_as_it_is_and_its_stop_is_on_its_row(self):
        got = run_node(self, r"""
const posts = [];
globalThis.fetch = (url, opts) => { posts.push([url, JSON.parse(opts.body)]); return Promise.resolve({ ok: true, json: async () => ({}) }); };
const run = { id: 'r1', source: 'schedule', automation: 'a2', automation_name: 'Vigia', run: 4, every: 60, prompt: 'p', state: 'running',
  running: true, started: now - 2000, ended: 0, actions: [], notes: [], reply: '', live_action: 'Thinking…' };
const ended = { ...run, state: 'done', running: false, ended: now, quiet: true };
const mine = { ...run, id: 'g1', source: 'web', automation: '', automation_name: '', prompt: 'list the tabs' };
const prior = { ...mine, id: 'g0', state: 'done', running: false, ended: now - 5000, reply: 'ok' };
const snap = (turns, st) => ({ up: true, bus: 'connected', state: st, settings: { autonomy: 'confirm-risky' }, turns, events: [] });
const input = document.getElementById('goal-input');
const look = () => { const b = document.getElementById('btn-sysop-stop');
  return { ph: input.placeholder, send: document.getElementById('send-label').textContent, stop: !b.classList.contains('hidden'),
    running: document.getElementById('sysop-composer').dataset.running || '0', label: b.getAttribute('aria-label') }; };
const rowStop = () => { const b = document.getElementById('sysop-feed').querySelector('.run-stop');
  return b && { text: b.textContent, label: b.getAttribute('aria-label') }; };
chat.renderSysop(snap([prior], 'idle'));
const before = look();
chat.renderSysop(snap([prior, run], 'working'));
const during = look();
const stopOnRow = rowStop();
const esc = chat.composerEscape('');
document.getElementById('sysop-feed').querySelector('.run-stop').click();
chat.renderSysop(snap([prior, ended], 'idle'));
const after = { ...look(), rowStop: rowStop() };
chat.renderSysop(snap([prior, mine], 'working'));
const own = look();
const ownEsc = chat.composerEscape('');
const typedEsc = chat.composerEscape('half a question');
I.setLocale('pt-BR');
chat.renderSysop(snap([prior, run], 'working'));
const pt = rowStop();
chat.renderSysop({ up: true, bus: 'connected', state: 'idle', settings: { autonomy: 'confirm-risky' }, turns: [], events: [] });
console.log(JSON.stringify({ before, during, after, stopOnRow, esc, own, ownEsc, typedEsc, pt, posts,
  policy: document.getElementById('sysop-feed').querySelector('.sysop-empty-policy').textContent }));
""")
        self.assertEqual(got["during"], got["before"], "a timer run starting changes nothing in the composer")
        self.assertEqual({k: v for k, v in got["after"].items() if k != "rowStop"}, got["before"], "nor does its end")
        self.assertFalse(got["before"]["stop"])
        self.assertEqual(got["stopOnRow"]["text"], "Stop")
        self.assertIn("Vigia", got["stopOnRow"]["label"])
        self.assertIsNone(got["after"]["rowStop"], "the row's Stop goes with the run")
        self.assertFalse(got["esc"], "Esc in the composer is not a stop for a timer run")
        self.assertEqual((got["own"]["send"], got["own"]["stop"], got["own"]["running"]), ("Queue", True, "1"))
        self.assertTrue(got["own"]["ph"].startswith("Redirect or queue"), got["own"]["ph"])
        self.assertEqual((got["ownEsc"], got["typedEsc"]), (True, False))
        self.assertEqual([p["goal_id"] for _, p in got["posts"]], ["r1", "g1"], "the row's Stop stops that run; Esc the user's own goal")
        self.assertEqual(got["pt"]["text"], "Parar")
        self.assertEqual(got["policy"], "Autonomia · Confirma o arriscado")


class WhyCodes(unittest.TestCase):
    def test_each_reason_an_automation_ends_or_pauses_has_a_code(self):
        now = 1_800_000_000.0
        d = {"items": [], "seq": 0}
        ended = []
        x = A.new_schedule(d, now, "p", every="1m", max_runs=2)
        A.ran(x, now)
        A.ran(x, now + 60)
        for n in (1, 2):
            A.record_run(d, x["id"], {"run": n, "t": now + 61, "state": "done"})
        A.expire(d, now + 62)                          # a limit ends when its last run ended (G82)
        ended.append(x["why"])
        y = A.new_schedule(d, now, "p", at="in 1m")
        A.ran(y, now + 60)
        ended.append(y["why"])
        z = A.new_schedule(d, now, "p", every="1m", expires="2m")
        A.expire(d, now + 200)
        ended.append(z["why"])
        for who in ("the user", "the sysop (goal g1)"):
            c = A.new_schedule(d, now, "p", every="1m")
            A.set_state(d, c["id"], "cancel", now, who=who)
            ended.append(c["why"])
        codes = [A.why_code(w) for w in ended] + [A.why_code(w) for w in ("brain: not logged in", "brain: out of quota",
                                                                         "its last goal still runs", "the queue is full")]
        self.assertEqual(codes, ["max_runs", "ran_once", "expired", "cancelled_user", "cancelled_sysop", "brain_login", "brain_quota",
                                 "still_running", "queue_full"])
        self.assertEqual(A.why_code("something new"), "")
        f = A.event_fields(x)
        self.assertEqual((f["name"], f["of"], f["every"], f["runs"], f["max_runs"], f["why_code"]), ("Schedule every 1 min", "schedule", 60.0, 2, 2, "max_runs"))


if __name__ == "__main__":
    unittest.main()
