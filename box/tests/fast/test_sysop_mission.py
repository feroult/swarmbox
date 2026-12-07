"""The Sysop panel's Now view (public/app/sysop-mission.js, G13, G47): what runs, without asking the chat. From a snapshot fixture: a row
per schedule with its cadence in words, its last run and its next one, opening to what it does and its last runs folded into ranges (its
prompt behind a closed Instructions disclosure), with
one quiet action (Pause or Resume) and Cancel in its ⋯ menu; a failed last run with its mark and reason; the ended schedules in a dim
Ended group; a row per agent that needs you (Answer), is stuck (Ask sysop), works or is done (the ones that need you first), only the
ones that ask for something where the sidebar lists them; "Nothing running" when there is nothing. The store gives the page an automation's name, cadence and last runs (sysop-store.mjs readAutomations). The Events list is not
drawn again on the clock: its times move in place and it keeps its scroll.

Real programs: the panel's modules and the gateway's store under Node, over the small fake document of test_sysop_labels.py.
Run with: python3 -W error tests/fast/test_sysop_mission.py
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_sysop_labels import DOM, APP, STORE  # noqa: E402

# the Now view's elements, and an agent registry that knows Claude Code's OSC 7501 name
EXTRA = r"""
for (const id of ['sysop-now', 'sysop-tab-chat', 'sysop-tab-now', 'sysop-tab-events', 'term-toast']) {
  const el = new El0(id.startsWith('sysop-tab') ? 'button' : 'div');
  el.id = id;
  panel.appendChild(el);
}
"""
SETUP = r"""
state.agentReg = { list: [], byId: new Map([['claude', { id: 'claude', name: 'Claude Code' }]]), byName: new Map([['claude-code', 'claude'], ['claude', 'claude']]), shellNames: new Set(['bash']) };
const mission = await import('./sysop-mission.js');
const box = document.getElementById('sysop-now');
const MIN = 60000;
const hist = Array.from({ length: 12 }, (_, i) => ({ run: i + 26, t: now - (12 - i) * 2 * MIN, state: i === 3 ? 'failed' : 'done',
  quiet: i !== 3 && i !== 11, summary: i === 11 ? 'tests green, 214 passed' : '' }));
const auto = { id: 'a2', kind: 'schedule', state: 'active', name: 'Test watch', every: 120, cron: '', at: 0, runs: 37, next: now + 90 * 1000,
  prompt: 'Check the tests tab and say one line about it.', history: hist, last_run: hist[11] };
const agent = (address, name, status, extra = {}) => ({ address, name, labels: { 'swarmbox.title': name }, status, status_ms: now - 2 * MIN, ...extra });
const snap = (automations) => ({ up: true, bus: 'connected', settings: {}, events: [], notes: [], automations });
const show = (s) => { state.sysopView = 'now'; events.setSysopView('now'); events.renderEvents(s); };
// a line's separators read as " · " here, whether one may break beside it or it holds to its words ("\u00a0·\u00a0")
const flat = (s) => s.replace(/\u00a0·\u00a0/g, ' · ');
const rows = () => box.querySelectorAll('.sysop-now-row').map((r) => flat(r.textContent));
"""



class QuietWord(unittest.TestCase):
    def test_a_quiet_run_is_worded_from_one_key_in_the_chat_and_now(self):
        """G83: the row, the line quiet schedules share and Now say a quiet run with runs_nothing_new, and no other key says it"""
        with open(os.path.join(APP, "i18n", "sysop.js"), encoding="utf-8") as f:
            words = f.read()
        for word in ("nothing new", "nada de novo"):
            self.assertEqual(len(re.findall(rf"^\s+\w+: '{word}',$", words, re.M)), 1, word)
            self.assertIn(f"runs_nothing_new: '{word}',", words)
        for old in ("no change", "nada mudou", "nada novo"):
            self.assertNotRegex(words, rf": '{old}',", old)
        for js in ("sysop-chat.js", "sysop-mission.js"):
            with open(os.path.join(APP, js), encoding="utf-8") as f:
                src = f.read()
            self.assertIn("'sysop.runs_nothing_new'", src, js)
            self.assertNotRegex(src, r"sysop\.(runs_no_change|now_quiet)", js)

@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class NowView(unittest.TestCase):
    def run_now(self, body):
        dom = DOM.replace("const { state } = await import('./state.js');", EXTRA + "const { state } = await import('./state.js');")
        r = subprocess.run(["node", "--input-type=module", "-e", dom + SETUP + body], cwd=APP, capture_output=True, text=True, timeout=60)
        self.assertEqual(r.returncode, 0, r.stderr)
        return json.loads(r.stdout.strip().splitlines()[-1])

    def test_a_schedule_row_says_when_it_runs_its_last_run_and_the_next_and_opens_to_its_runs_as_ranges(self):
        got = self.run_now(r"""
const calls = [];
globalThis.fetch = async (url, o) => { calls.push([url, JSON.parse(o.body)]); return { ok: true, json: async () => ({}) }; };
state.terminals = [];
show(snap([auto]));
const row = box.querySelector('.sysop-now-auto');
const closed = { text: flat(row.querySelector('.sysop-now-toggle').textContent + row.querySelector('.sysop-now-meta').textContent), expanded: row.querySelector('.sysop-now-toggle').getAttribute('aria-expanded'),
  more: Boolean(row.querySelector('.sysop-now-more')), buttons: row.querySelectorAll('button').map((b) => b.textContent).slice(1) };
row.querySelector('.sysop-now-toggle').click();
const tog = box.querySelector('.sysop-now-toggle');
tog.focus();
// a new snapshot with a new run: the row stays open and the focus stays on its toggle
// a quiet run reads the chat's quiet word, whatever its summary says (G83)
const run38 = { run: 38, t: now, state: 'done', quiet: true, summary: 'No changes since the last notice.' };
show(snap([{ ...auto, runs: 38, history: [...hist.slice(1), run38], last_run: run38 }]));
const open = box.querySelector('.sysop-now-auto');
const runs = open.querySelectorAll('.sysop-now-run').map((r) => r.textContent);
const out = { closed, expanded: open.querySelector('.sysop-now-toggle').getAttribute('aria-expanded'), runs,
  failed: open.querySelectorAll('.sysop-now-run.is-failed').length, prompt: Boolean(open.querySelector('.sysop-now-prompt')),
  focus: document.activeElement.className, head: flat(open.querySelector('.sysop-now-last').textContent) };
open.querySelector('.sysop-now-btn').click();
await settle();
out.calls = calls;
I.setLocale('pt-BR');
events.setSysopView('now');
out.pt = box.querySelectorAll('.sysop-now-sub').map((x) => flat(x.textContent));
console.log(JSON.stringify(out));
process.exit(0);   // the undo toast's timer
""")
        c = got["closed"]
        self.assertEqual(c["expanded"], "false")
        self.assertFalse(c["more"])
        self.assertEqual(c["buttons"], ["Pause", "⋯"], "one quiet action, and Cancel in the ⋯ menu")
        self.assertRegex(c["text"], r"^Test watchevery 2 min · next .+run 37 · [A-Z][a-z]{2} \d+ \d\d:\d\d [AP]M · tests green, 214 passed$")
        self.assertEqual(got["expanded"], "true")
        # runs 27–38: the quiet ones in a row fold into a range, the run with news and the failed one stand alone
        self.assertEqual(len(got["runs"]), 5, got["runs"])
        self.assertTrue(got["runs"][0].startswith("run 38") and got["runs"][0].endswith("nothing new"), got["runs"][0])
        self.assertTrue(got["runs"][1].startswith("run 37") and got["runs"][1].endswith("tests green, 214 passed"), got["runs"][1])
        self.assertTrue(got["runs"][2].startswith("runs 30–36") and got["runs"][2].endswith("nothing new"), got["runs"][2])
        self.assertTrue(got["runs"][3].startswith("run 29"), got["runs"][3])
        self.assertTrue(got["runs"][4].startswith("runs 27–28"), got["runs"][4])
        self.assertEqual(got["failed"], 1)
        self.assertFalse(got["prompt"], "the prompt waits behind Instructions")
        self.assertEqual(got["focus"], "sysop-now-toggle")
        # the run's clock time, as the chat's row and Events say it (G75), never "now"
        self.assertRegex(got["head"], r"^run 38 · [A-Z][a-z]{2} \d+ \d\d:\d\d [AP]M · nothing new$")
        self.assertEqual(got["calls"], [["/api/sysop/automation", {"id": "a2", "action": "pause"}]])
        self.assertTrue(got["pt"][0].startswith("a cada 2 min · próxima "), got["pt"])
        self.assertRegex(got["pt"][1], r"^execução 38 · \d+ de [a-z]{3}\.? \d\d:\d\d · nada de novo$")

    def test_an_open_row_shows_what_it_does_and_no_word_of_the_brain_until_instructions_is_opened(self):
        """G50: the prompt is the brain's own text (tool names, quiet=true, note "…"); the open row shows `about`, else the user's words"""
        got = self.run_now(r"""
state.terminals = [];
const prompt = 'Use read_tab and box_state on alpha, update note "watch-state", then call done with quiet=true when nothing changed.';
const a = { ...auto, prompt, about: 'Olha os testes a cada 2 min e avisa quando falham', asked: 'fica de olho nos testes' };
const b = { ...auto, id: 'a3', name: 'Old', prompt, about: '', asked: 'watch the docs build' };
I.setLocale('pt-BR');
show(snap([a, b]));
for (const t of box.querySelectorAll('.sysop-now-toggle')) t.click();
const rowOf = (id) => box.querySelector(`.sysop-now-row[data-auto="${id}"]`);
const out = { closed: [rowOf('a2').textContent, rowOf('a3').textContent], about: rowOf('a2').querySelector('.sysop-now-about').textContent,
  fallback: rowOf('a3').querySelector('.sysop-now-about').textContent };
const disc = rowOf('a2').querySelector('.sysop-now-disc');
out.disc = [disc.textContent, disc.getAttribute('aria-expanded')];
disc.click();
out.opened = [rowOf('a2').querySelector('.sysop-now-disc').getAttribute('aria-expanded'), rowOf('a2').querySelector('.sysop-now-prompt').textContent,
  rowOf('a2').querySelector('.sysop-now-asked').textContent, document.activeElement.className];
console.log(JSON.stringify(out));
""")
        for text in got["closed"]:
            for word in ("read_tab", "box_state", "quiet=", "done", 'note "', "watch-state", "call "):
                self.assertNotIn(word, text)
        self.assertEqual(got["about"], "Olha os testes a cada 2 min e avisa quando falham")
        self.assertEqual(got["fallback"], "Você pediu: “watch the docs build”", "an automation without `about`: the user's words")
        self.assertEqual(got["disc"], ["Instruções", "false"])
        self.assertEqual(got["opened"][0], "true")
        self.assertTrue(got["opened"][1].startswith("Use read_tab"))
        self.assertEqual(got["opened"][2], "Você pediu: “fica de olho nos testes”")
        self.assertIn("sysop-now-disc", got["opened"][3], "the focus stays on the disclosure after its redraw")

    def test_events_starts_with_the_timeline_and_the_notes_wait_under_memory_with_readable_titles(self):
        got = self.run_now(r"""
state.terminals = [];
const ev = { id: 'ev1', kind: 'automation', phase: 'skipped', auto: 'a2', why: 'its last goal still runs', ts: now - 2 * MIN };
const s = { ...snap([]), events: [ev], notes: [{ name: 'watch-state', preview: 'alpha idle, beta working', at: now - MIN }] };
state.sysopView = 'events';
events.setSysopView('events');
events.renderEvents(s);
const evBox = document.getElementById('sysop-events');
const all = { notes: evBox.querySelectorAll('.sysop-note').length, first: evBox.querySelector('.sysop-ev-list').children[0].className };
evBox.querySelector('[data-chip="memory"]').click();
const note = evBox.querySelector('.sysop-note');
console.log(JSON.stringify({ all, memory: { events: evBox.querySelectorAll('.sysop-auto-ev').length, title: note.querySelector('.sysop-sysev-text').textContent,
  slug: note.querySelector('.sysop-note-slug').textContent, body: note.querySelector('.sysop-note-body').textContent } }));
""")
        self.assertEqual(got["all"], {"notes": 0, "first": "sysop-ev-section"}, "All: the timeline, no notes")
        self.assertEqual(got["memory"]["events"], 0)
        self.assertTrue(got["memory"]["title"].startswith("Watch state watch-state"), got["memory"]["title"])
        self.assertEqual(got["memory"]["slug"], "watch-state")
        self.assertEqual(got["memory"]["body"], "alpha idle, beta working")

    def test_the_events_note_about_agent_cards_shows_only_when_an_agent_has_a_card(self):
        got = self.run_now(r"""
const ev = { id: 'ev1', kind: 'automation', phase: 'skipped', auto: 'a2', why: 'its last goal still runs', ts: now - 2 * MIN };
const s = { ...snap([]), events: [ev] };
state.sysopView = 'events';
events.setSysopView('events');
const evBox = document.getElementById('sysop-events');
const foot = () => evBox.querySelectorAll('.sysop-ev-foot').length;
state.terminals = [{ address: 't9', name: 'bash', labels: { 'swarmbox.title': 'shell' }, argv: ['bash'] }];
events.renderEvents(s);
const shell = foot();
state.terminals = [agent('t1', 'api', { app: 'claude-code', state: 'working' })];
events.renderEvents(s);
console.log(JSON.stringify({ shell, agent: foot() }));
""")
        self.assertEqual(got, {"shell": 0, "agent": 1})

    def test_an_event_that_says_one_thing_is_one_line_with_no_box_and_one_with_more_keeps_its_rule(self):
        got = self.run_now(r"""
state.terminals = [];
const evs = [{ id: 'ev1', kind: 'notify', level: 'info', text: 'alpha printed build failed', ts: now - 2 * MIN },
  { id: 'ev2', kind: 'automation', phase: 'refused', of: 'schedule', why: 'Schedules run at most once a minute', ts: now - MIN }];
state.sysopView = 'events';
events.setSysopView('events');
events.renderEvents({ ...snap([]), events: evs });
const evRows = document.getElementById('sysop-events').querySelectorAll('.sysop-auto-ev');
console.log(JSON.stringify(evRows.map((r) => [r.querySelector('.sysop-sysev-sub') ? 'sub' : '', r.classList.contains('is-line')])));
""")
        self.assertEqual(sorted(map(tuple, got)), [("", True), ("sub", False)])

    def test_every_event_has_one_structure_its_time_on_the_first_line_and_its_buttons_under_the_text(self):
        got = self.run_now(r"""
state.terminals = [];
const ended = { ...auto, name: 'Pulse', state: 'ended', ended: now - MIN };
const evs = [{ id: 'n1', kind: 'notify', level: 'info', text: 'alpha printed build failed', ts: now - 2 * MIN },
  { id: 'c1', kind: 'automation', phase: 'cancelled', auto: 'a2', name: 'Pulse', runs: 5, why_code: 'cancelled_user', ts: now - MIN },
  { id: 'x1', kind: 'autocontext', phase: 'made', repo: 'web', key: 'k1', took: 12, ts: now - 3 * MIN },
  { id: 'r1', kind: 'autoname', tab: 'gone', old_title: 'bash', new_title: 'tests', ts: now - 4 * MIN },
  { id: 'o1', kind: 'other', text: 'bus reconnected', ts: now - 5 * MIN }];
state.sysopView = 'events';
events.setSysopView('events');
events.renderEvents({ ...snap([ended]), events: evs });
const kids = (el) => (el ? el.children.map((c) => c.className.split(' ')[0]) : null);
const evBox = document.getElementById('sysop-events');
console.log(JSON.stringify(evBox.querySelectorAll('.sysop-sysev').map((r) => ({ body: kids(r.querySelector('.sysop-sysev-body')),
  meta: kids(r.querySelector('.sysop-sysev-meta')), line: r.classList.contains('is-line') }))));
""")
        self.assertEqual(len(got), 5, got)
        for row in got:
            # the icon column, the text column, the time at the right of the first line: never under the text, never beside a button
            self.assertEqual(row["body"][-1], "sysop-sysev-time", row)
            self.assertEqual(row["body"], ["sysop-sysev-ico", "sysop-sysev-text", "sysop-sysev-time"], row)
            self.assertNotIn("sysop-sysev-time", row["meta"] or [], row)
            self.assertEqual(row["line"], row["meta"] is None, "a row with a line under its text keeps its rule")
        self.assertIn(["sysop-sysev-edit"], [r["meta"] for r in got], "Undo, View, Forget: the buttons are under the text")

    def test_cancel_shows_an_undo_toast_and_leaves_the_row_dim_and_undo_calls_restore(self):
        got = self.run_now(r"""
const calls = [];
globalThis.fetch = async (url, o) => { calls.push(JSON.parse(o.body).action); return { ok: true, json: async () => ({}) }; };
state.terminals = [];
show(snap([auto]));
box.querySelector('.sysop-now-menu-btn').click();
const item = document.activeElement;
const menu = { item: item.textContent, role: item.getAttribute('role'), expanded: box.querySelector('.sysop-now-menu-btn').getAttribute('aria-expanded') };
item.click();
await settle();
// the snapshot after the cancel: the row stays, dim, with Undo in place of its actions; the toast stays through the redraw
show(snap([{ ...auto, state: 'ended', why: 'cancelled by the user', ended: now }]));
const row = box.querySelector('.sysop-now-auto');
const out = { menu, toast: box.querySelector('.sysop-undo').textContent, focus: document.activeElement.textContent, last: box.lastChild.className,
  cls: row.className, acts: row.querySelectorAll('.sysop-now-btn').map((b) => b.textContent), count: box.querySelector('.sysop-now-count') };
box.querySelector('.sysop-undo-btn').click();
await settle();
out.calls = calls;
out.after_undo = box.querySelectorAll('.sysop-undo').map((el) => el.textContent);
// after 10 s the cancelled row leaves the live ones for the Ended group
now += 11000;
show(snap([{ ...auto, state: 'ended', why: 'cancelled by the user', ended: now - 11000 }]));
out.after = box.querySelectorAll('.sysop-now-auto').length - box.querySelectorAll('.sysop-now-ended .sysop-now-auto').length;
console.log(JSON.stringify(out));
process.exit(0);
""")
        self.assertEqual(got["menu"], {"item": "Cancel schedule", "role": "menuitem", "expanded": "true"},
                         "Cancel is in the ⋯ menu, which takes the focus")
        self.assertEqual(got["toast"], "Cancelled Test watchUndo")
        self.assertEqual(got["focus"], "Undo", "the focus moves to the toast's Undo")
        self.assertEqual(got["last"], "sysop-undo")
        self.assertIn("is-cancelled", got["cls"])
        self.assertEqual(got["acts"], ["Undo"])
        self.assertIsNone(got["count"], "a cancelled row is not counted as running")
        self.assertEqual(got["calls"], ["cancel", "restore"])
        self.assertEqual(got["after_undo"], ["Restored Test watch"], "Undo answers with the same toast, without its button")
        self.assertEqual(got["after"], 0)

    def test_pause_resume_restore_and_a_refusal_answer_in_the_panel_never_in_the_terminal_pane(self):
        got = self.run_now(r"""
let ok = true;
globalThis.fetch = async () => ({ ok, json: async () => (ok ? {} : { error: 'no such automation' }) });
state.terminals = [];
show(snap([auto]));
const pause = box.querySelector('.sysop-now-btn');
pause.focus();
pause.click();
await settle();
const toast = () => { const el = box.querySelector('.sysop-undo'); return el && [el.textContent, el.getAttribute('role'), box.lastChild === el]; };
const out = { pause: toast(), focus: document.activeElement === pause, term: document.getElementById("term-toast").childNodes.length };
// the next snapshot draws the row again: the toast stays at the foot
show(snap([{ ...auto, state: 'paused' }]));
out.redrawn = toast();
await mission.automationAction('a2', 'resume'); out.resume = toast();
await mission.automationAction('a2', 'restore'); out.restore = toast();
ok = false;
await mission.automationAction('a2', 'pause'); out.refused = toast();
out.count = box.querySelectorAll('.sysop-undo').length;
// Events' Undo answers at the foot of Events, and stays there through its redraw
ok = true;
events.setSysopView('events');
await mission.automationAction('a2', 'restore');
events.renderEvents({ ...snap([auto]), events: [{ id: 'x', kind: 'automation', phase: 'skipped', auto: 'a2', ts: now }] });
const evBox = document.getElementById('sysop-events');
out.events = evBox.lastChild.className;
out.term2 = document.getElementById("term-toast").childNodes.length;
console.log(JSON.stringify(out));
process.exit(0);
""")
        self.assertEqual(got["pause"], ["Paused Test watch", "status", True])
        self.assertTrue(got["focus"], "a toast without Undo leaves the focus on Pause")
        self.assertEqual(got["redrawn"], ["Paused Test watch", "status", True])
        self.assertEqual(got["resume"][0], "Resumed Test watch", "a caller without the name gets it from the snapshot")
        self.assertEqual(got["restore"][0], "Restored Test watch")
        self.assertEqual(got["refused"][1:], ["alert", True])
        self.assertEqual(got["count"], 1, "one toast at a time")
        self.assertEqual(got["events"], "sysop-undo")
        self.assertEqual((got["term"], got["term2"]), (0, 0), "nothing from Now in the terminal pane")

    def test_a_now_toast_sits_just_under_its_schedule_s_row_and_stays_there_through_a_redraw(self):
        got = self.run_now(r"""
globalThis.fetch = async () => ({ ok: true, json: async () => ({}) });
state.terminals = [];
const other = { ...auto, id: 'a3', name: 'Pulse' };
// rows of 80 px from the top of the list, scrolled 40 px
box.scrollTop = 40;
El0.prototype.getBoundingClientRect = function () {
  if (this === box) return { top: 100, bottom: 600, left: 0, width: 300 };
  const all = box.querySelectorAll('.sysop-now-row');
  const i = all.indexOf(this);
  return { top: 120 + i * 80 - box.scrollTop, bottom: 200 + i * 80 - box.scrollTop, left: 12, width: 276 };
};
show(snap([auto, other]));
box.querySelectorAll('.sysop-now-btn')[1].click();
await settle();
const el = box.querySelector('.sysop-undo');
const at = () => [el.className, el.style.top, el.style.left, el.style.width];
const first = at();
show(snap([auto, { ...other, state: 'paused' }]));
console.log(JSON.stringify({ text: el.textContent, first, redrawn: at() }));
process.exit(0);
""")
        # the second row's foot is at 200 + 80 - 40 - 100 = 140 in the box, + its scroll 40, + the 4 px gap
        self.assertEqual(got["text"], "Paused Pulse")
        self.assertEqual(got["first"], ["sysop-undo is-anchored", "184px", "12px", "276px"])
        self.assertEqual(got["redrawn"], got["first"])

    def test_events_says_a_brain_pause_once_in_the_box_language_and_its_head_counts_schedules_by_state(self):
        """G65: the breaker's pause and its notify are one line, worded by the page (the toast too), and the head never says "running"
        for a paused schedule"""
        got = self.run_now(r"""
state.terminals = [];
const { fmtClock } = await import('./sysop-context.js');
const { dom } = await import('./state.js');
const until = now + 60 * MIN;
const held = (id, name) => ({ ...auto, id, name, state: 'paused', paused_by: 'brain', why: 'brain: out of quota', paused_until: until });
const autos = [held('a1', 'Pulse'), held('a3', 'Watch')];
const evs = [
  { id: 'ev_1_aa', kind: 'notify', level: 'warn', code: 'brain_paused_quota', auto: 'Pulse, Watch', until, ts: now - MIN,
    text: "The sysop's brain is out of quota: 2 automations paused (Pulse, Watch). They resume after the next goal that succeeds." },
  { id: 'ev_2_bb', kind: 'automation', phase: 'paused', auto: 'Pulse, Watch', why: 'brain: out of quota', why_code: 'brain_quota',
    notify: 'ev_1_aa', until, ts: now - MIN },
];
const evBox = document.getElementById('sysop-events');
state.sysopView = 'events';
events.setSysopView('events');
const out = {};
for (const l of ['en-US', 'pt-BR']) {
  I.setLocale(l);
  events.setSysopView('events');
  events.renderEvents({ ...snap(autos), events: evs });
  dom.termToastEl = document.createElement('div');
  chat.showSysopNotice(evs[0]);
  out[l] = { time: fmtClock(until), lines: evBox.querySelectorAll('.sysop-auto-ev').map((r) => r.querySelector('.sysop-sysev-text').textContent),
    head: evBox.querySelector('.sysop-ev-to-now').textContent, toast: dom.termToastEl.firstChild.textContent,
    heads: [[{ ...auto }], [{ ...auto }, autos[0]], [{ ...auto }, { ...auto, id: 'a4' }]].map((a) => events.automationsLinkText(a)) };
}
console.log(JSON.stringify(out));
""")
        en, pt = got["en-US"], got["pt-BR"]
        self.assertEqual(en["lines"], ["Paused Pulse, WatchThe Sysop is out of quota until %s · they resume after the next goal that works"
                                       .replace("The", "the") % en["time"]], "one line for the pause and its notify")
        self.assertEqual(pt["lines"], ["Pausou Pulse, Watcho Sysop está sem cota até %s · voltam depois do próximo objetivo que funcionar"
                                       % pt["time"]])
        self.assertEqual((en["head"], pt["head"]), ("2 schedules paused · see Now", "2 agendamentos pausados · veja em Agora"))
        self.assertEqual(en["heads"], ["1 schedule running · see Now", "1 running, 1 paused · see Now", "2 schedules running · see Now"])
        self.assertEqual(pt["heads"], ["1 agendamento rodando · veja em Agora", "1 rodando, 1 pausado · veja em Agora",
                                       "2 agendamentos rodando · veja em Agora"])
        self.assertEqual(pt["toast"], "Sysop: O Sysop está sem cota até %s, então os timers estão pausados. Eles voltam depois do "
                                      "próximo objetivo que funcionar." % pt["time"])
        self.assertNotIn("automations paused", en["toast"])

    def test_now_says_who_paused_each_row_shows_the_brain_banner_and_after_resume_no_stale_breaker_error(self):
        """G65: a paused row says why and by whom; while the brain breaker holds the timers one line at the top says so; once it
        resumed them, a run that failed because of it is said as the breaker's, without the error mark"""
        got = self.run_now(r"""
state.terminals = [];
const { fmtClock } = await import('./sysop-context.js');
const until = now + 60 * MIN;
const fail = { run: 3, t: now - 5 * MIN, state: 'failed', quiet: false, summary: '', error_code: 'brain_paused_quota' };
const mk = (id, name, extra) => ({ ...auto, id, name, history: [fail], last_run: fail, ...extra });
const held = [mk('a1', 'Pulse', { state: 'paused', paused_by: 'brain', why: 'brain: out of quota', paused_until: until }),
  mk('a2', 'Mine', { state: 'paused', paused_by: 'user' }), mk('a3', 'Theirs', { state: 'paused', paused_by: 'sysop' }),
  mk('a4', 'Phone', { state: 'paused', paused_by: 'phone' })];
const why = () => box.querySelectorAll('.sysop-now-auto').map((r) => flat(r.querySelector('.sysop-now-when').textContent));
const banner = () => { const b = box.querySelector('.sysop-now-brain'); return b ? flat(b.textContent) : null; };
show(snap(held));
const out = { time: fmtClock(until), en: { why: why(), banner: banner(), first: box.querySelector('.sysop-now-row').classList.contains('sysop-now-brain') } };
I.setLocale('pt-BR');
show(snap(held));
out.pt = { time: fmtClock(until), why: why(), banner: banner(), held: flat(box.querySelector('.sysop-now-found').textContent) };
const back = now - MIN;
const resumed = [mk('a1', 'Pulse', { state: 'active', brain_back: back })];
show(snap(resumed));
out.resumed = { banner: banner(), last: flat(box.querySelector('.sysop-now-last').textContent), marks: box.querySelectorAll('.sysop-now-fail').length,
  back: fmtClock(back) };
I.setLocale('en-US');
show(snap(resumed));
out.resumedEn = flat(box.querySelector('.sysop-now-last').textContent);
console.log(JSON.stringify(out));
""")
        en, pt = got["en"], got["pt"]
        self.assertEqual([w.split(" · ", 1)[1] for w in en["why"]],
                         ["paused · out of quota", "paused by you", "paused by the Sysop", "paused from the phone"])
        self.assertEqual([w.split(" · ", 1)[1] for w in pt["why"]],
                         ["pausado · sem cota", "pausado por você", "pausado pelo Sysop", "pausado pelo celular"])
        self.assertEqual(en["banner"], "!Sysop out of quota until %stimers paused · they resume after the next goal that works" % got["time"])
        self.assertTrue(en["first"], "the banner is the first line of Now")
        self.assertEqual(pt["banner"], "!Sysop sem cota até %stimers pausados · voltam depois do próximo objetivo que funcionar" % pt["time"])
        self.assertEqual(pt["held"], "Sysop sem cota", "while held, the run says only its cause: the brain line says the rest")
        r = got["resumed"]
        self.assertIsNone(r["banner"], "the banner goes on resume")
        self.assertEqual(r["marks"], 0, "no error mark for the breaker's run")
        self.assertTrue(r["last"].startswith("execução 3 · "), r["last"])
        self.assertTrue(r["last"].endswith(" · pausado enquanto o Sysop estava sem cota · retomado às %s" % r["back"]), r["last"])
        self.assertRegex(got["resumedEn"], r"^run 3 · .+ · paused while the Sysop was out of quota · resumed .*\d")

    def test_events_has_one_line_per_cancel_with_runs_and_who_and_undo_for_ten_minutes(self):
        got = self.run_now(r"""
state.terminals = [];
const ev = (phase, extra = {}) => ({ id: 'e' + phase, kind: 'automation', phase, auto: 'a2', name: 'Pulse', runs: 5, ts: now - MIN, ...extra });
const ended = { ...auto, name: 'Pulse', state: 'ended', why: 'cancelled by the user', ended: now - MIN };
const evs = [ev('cancelled', { why_code: 'cancelled_user' }), ev('ended', { id: 'e2', why_code: 'max_runs', ts: now - 2 * MIN }),
  ev('cancelled', { id: 'e3', why_code: 'cancelled_phone', ts: now - 3 * MIN })];
state.sysopView = 'events';
events.setSysopView('events');
events.renderEvents({ ...snap([ended]), events: evs });
const evBox = document.getElementById('sysop-events');
const lines = () => evBox.querySelectorAll('.sysop-auto-ev').map((r) => r.querySelector('.sysop-sysev-text').textContent
  + '|' + r.querySelectorAll('.sysop-sysev-edit').map((b) => b.textContent).join(','));
const out = { en: lines() };
I.setLocale('pt-BR');
events.renderEvents({ ...snap([ended]), events: evs.slice(0, 1) });
out.pt = lines();
I.setLocale('en-US');
now += 10 * MIN;
events.renderEvents({ ...snap([ended]), events: evs.slice(0, 1) });
out.later = lines();
console.log(JSON.stringify(out));
""")
        self.assertEqual(sorted(got["en"]), sorted(["Cancelled Pulse5 runs · by you|Undo", "Ended Pulse5 runs|",
                                                    "Cancelled Pulse5 runs · from the phone|"]), "Undo only on the cancel it restores")
        self.assertEqual(got["pt"], ["Pulse cancelado5 execuções · por você|Desfazer"])
        self.assertEqual(got["later"], ["Cancelled Pulse5 runs · by you|"], "after 10 minutes no Undo")

    def test_agents_that_need_you_come_first_a_stuck_one_says_for_how_long_and_idle_ones_and_shells_have_no_row(self):
        got = self.run_now(r"""
state.terminals = [
  agent('t1', 'api', { app: 'claude-code', state: 'working', msg: 'refactoring the router' }),
  agent('t2', 'docs', { app: 'claude-code', state: 'blocked' }),
  agent('t3', 'tests', { app: 'claude-code', state: 'working', msg: 'running tests' }),
  agent('t4', 'old', { app: 'claude-code', state: 'idle' }),
  agent('t5', 'shell', null, { foreground: { name: 'bash' } }),
  agent('t6', 'web', { app: 'claude-code', state: 'done' }),
];
state.stuck = { t3: { since_ms: now - 12 * MIN } };
show(snap([]));
const out = { rows: rows(), classes: box.querySelectorAll('.sysop-now-row').map((r) => r.className),
  count: box.querySelector('.sysop-now-count').textContent };
now += 2 * MIN;
mission.tickTimes(box);
out.later = box.querySelector('.sysop-now-agent.is-stuck .sysop-now-ago').textContent;
console.log(JSON.stringify(out));
""")
        self.assertEqual([c.split()[-1] for c in got["classes"]], ["is-blocked", "is-stuck", "is-working", "is-done"])
        self.assertEqual(got["rows"][0], "!docsneeds you2m agoAnswer")
        self.assertEqual(got["rows"][1], "◷testsstuckNo progress for 12 minAsk sysop")
        self.assertEqual(got["rows"][2], "⚡apiworking2m ago · refactoring the router")
        self.assertEqual(got["count"], "4")
        self.assertEqual(got["later"], "No progress for 14 min")

    def test_with_nothing_running_it_says_so_in_the_box_language(self):
        got = self.run_now(r"""
state.terminals = [agent('t4', 'old', { app: 'claude-code', state: 'idle' })];
show(snap([{ ...auto, state: 'ended' }]));
const en = box.textContent;
I.setLocale('pt-BR');
events.setSysopView('now');
console.log(JSON.stringify({ en, pt: box.querySelector('.sysop-now-empty-title').textContent, rows: rows().length }));
""")
        self.assertTrue(got["en"].startswith("Nothing running"), got["en"])
        self.assertEqual(got["pt"], "Nada rodando")
        self.assertEqual(got["rows"], 0)

    def test_the_view_tabs_move_with_the_arrows_and_keep_one_tab_stop(self):
        got = self.run_now(r"""
events.initSysopEvents();
events.setSysopView('chat');
const tabs = ['sysop-tab-chat', 'sysop-tab-now', 'sysop-tab-events'].map((id) => document.getElementById(id));
const key = (el, k) => { for (const fn of el.listeners.keydown || []) fn({ key: k, preventDefault() {} }); };
key(tabs[0], 'ArrowRight');
const a = [state.sysopView, document.activeElement.id, tabs.map((x) => x.getAttribute('tabindex'))];
key(tabs[1], 'End');
const b = [state.sysopView, document.activeElement.id];
key(tabs[2], 'ArrowRight');
console.log(JSON.stringify({ a, b, c: state.sysopView, hidden: box.classList.contains('hidden') }));
process.exit(0);
""")
        self.assertEqual(got["a"], ["now", "sysop-tab-now", ["-1", "0", "-1"]])
        self.assertEqual(got["b"], ["events", "sysop-tab-events"])
        self.assertEqual(got["c"], "chat")
        self.assertTrue(got["hidden"])

    def test_the_events_list_is_not_drawn_again_on_the_clock_and_keeps_its_scroll(self):
        got = self.run_now(r"""
state.terminals = [];
const ev = { id: 'ev1', kind: 'automation', phase: 'skipped', auto: 'a2', why: 'its last goal still runs', ts: now - 2 * MIN };
const s = { ...snap([auto]), events: [ev] };
state.sysopView = 'events';
events.setSysopView('events');
events.renderEvents(s);
const evBox = document.getElementById('sysop-events');
const list = evBox.querySelector('.sysop-ev-list');
list.scrollTop = 120;
const row = evBox.querySelector('.sysop-auto-ev');
now += 5 * MIN;
events.renderEvents({ ...s });
const same = evBox.querySelector('.sysop-auto-ev') === row;
mission.tickTimes(evBox);
const time = row.querySelector('.sysop-sysev-time').textContent;
// new data: drawn again, at the same scroll
events.renderEvents({ ...s, events: [ev, { ...ev, id: 'ev2', ts: now }] });
console.log(JSON.stringify({ same, time, top: evBox.querySelector('.sysop-ev-list').scrollTop, link: evBox.querySelector('.sysop-ev-to-now').textContent,
  autoCards: evBox.querySelectorAll('.sysop-now-auto').length }));
""")
        self.assertTrue(got["same"])
        self.assertEqual(got["time"], "7m ago")
        self.assertEqual(got["top"], 120)
        self.assertEqual(got["link"], "1 schedule running · see Now")
        self.assertEqual(got["autoCards"], 0)

    def test_a_run_limit_takes_the_end_date_s_place_and_an_end_date_reads_until_and_never_breaks(self):
        got = self.run_now(r"""
state.terminals = [];
const day = new Date(now); day.setDate(day.getDate() + 7);
const sub = () => box.querySelector('.sysop-now-sub');
const out = {};
for (const loc of ['en-US', 'pt-BR']) {
  I.setLocale(loc);
  show(snap([{ ...auto, max_runs: 6, runs: 4, expires: day.getTime() }]));
  const limit = sub().textContent;
  show(snap([{ ...auto, max_runs: 6, runs: 0, history: [], last_run: null, expires: day.getTime() }]));
  const first = sub().textContent;
  show(snap([{ ...auto, max_runs: 0, expires: day.getTime() }]));
  out[loc] = { limit, first, until: sub().querySelectorAll('.sysop-now-word').map((p) => p.textContent).pop() };
}
console.log(JSON.stringify(out));
""")
        en, pt = got["en-US"], got["pt-BR"]
        self.assertRegex(en["limit"], r"^every 2 min · next .+ · 4 of 6 runs$")
        self.assertRegex(pt["limit"], r"^a cada 2 min · próxima .+ · 4 de 6 execuções$")
        self.assertTrue(en["first"].endswith(" · stops after 6 runs") and pt["first"].endswith(" · para após 6 execuções"), got)
        # the day's own words never break: "until Dec 14", "até 14 dez." (no "de"), in a part kept whole on its line
        self.assertRegex(en["until"], r"^until [A-Z][a-z]{2}\xa0\d{1,2}$")
        self.assertRegex(pt["until"], r"^até \d{1,2}\xa0[a-zç]{3}\.$")

    def test_a_run_limit_counts_the_runs_that_ended_and_count_and_says_how_many_failed(self):
        """G82: "N of 6" is the runs that ended and count, whatever runs now (run 4 queued after run 3: 3 of 6); the end says 6 runs and the
        2 that failed (the host's and the brain's, made again), in Now and Events, in both languages"""
        got = self.run_now(r"""
state.terminals = [];
const q = { ...auto, max_runs: 6, runs: 4, counted: 3, ok_runs: 3, failed_runs: 0 };
const fin = { ...auto, id: 'a7', name: 'Pulse', state: 'ended', max_runs: 6, runs: 8, counted: 6, ok_runs: 6, failed_runs: 2, ended: now - MIN };
const evs = [{ id: 'e1', kind: 'automation', phase: 'ended', auto: 'a7', name: 'Pulse', runs: 8, counted: 6, ok_runs: 6, failed_runs: 2,
  max_runs: 6, why_code: 'max_runs', ts: now - MIN }];
const out = {};
for (const loc of ['en-US', 'pt-BR']) {
  I.setLocale(loc);
  show(snap([q]));
  const queued = flat(box.querySelector('.sysop-now-sub').textContent);
  show({ ...snap([fin]), events: evs });
  const end = flat(box.querySelector('.sysop-now-ended .sysop-now-sub').textContent);
  state.sysopView = 'events';
  events.setSysopView('events');
  events.renderEvents({ ...snap([fin]), events: evs });
  const ev = document.getElementById('sysop-events').querySelector('.sysop-auto-ev .sysop-sysev-text').textContent;
  out[loc] = { queued, end, ev };
}
console.log(JSON.stringify(out));
""")
        en, pt = got["en-US"], got["pt-BR"]
        self.assertTrue(en["queued"].endswith(" · 3 of 6 runs") and pt["queued"].endswith(" · 3 de 6 execuções"), got)
        self.assertRegex(en["end"], r"^ended .+ · after 6 runs · 2 failed$")
        self.assertRegex(pt["end"], r"^encerrado .+ · depois de 6 execuções · 2 falharam$")
        self.assertEqual((en["ev"], pt["ev"]), ("Ended Pulse6 runs · 2 failed", "Encerrou Pulse6 execuções · 2 falharam"))

    def test_a_separator_never_ends_or_starts_a_line_and_the_end_of_a_schedule_is_its_second_line(self):
        got = self.run_now(r"""
state.terminals = [];
const day = new Date(now); day.setDate(day.getDate() + 7);
show(snap([{ ...auto, expires: day.getTime() }]));
const when = box.querySelector('.sysop-now-when');
const texts = (el) => (el.nodeType === 3 ? [el.textContent] : el.childNodes.flatMap(texts));
const parts = when.querySelector('.sysop-now-parts').children.map((p) => [p.className,
  p.className.startsWith('sysop-now-part') ? p.children.map((c) => [c.className, c.textContent]) : null]);
console.log(JSON.stringify({ parts, last: texts(box.querySelector('.sysop-now-last')) }));
""")
        parts = got["parts"]
        self.assertEqual([p[0] for p in parts], ["sysop-now-part is-cadence", "sysop-now-part", "sysop-now-break", "sysop-now-part"],
                         "every 2 min · next … / until …: the end on a line of its own")
        words = [p[1] for p in parts if p[1]]
        # each part is its separator, then its words: the first has none, every other one's " · " goes with it (and is clipped at a line start)
        self.assertEqual([w[0][1] for w in words], ["", " · ", " · "])
        self.assertTrue(all([c for c, _ in w] == ["sysop-now-sep", "sysop-now-word"] and "·" not in w[1][1] for w in words), words)
        # the last run's line: single separators held to the words beside them, so it wraps inside its words, never beside a "·"
        self.assertEqual([x for x in got["last"] if "·" in x], ["\xa0·\xa0", "\xa0·\xa0"])
        with open(os.path.join(APP, "..", "app.css"), encoding="utf-8") as f:
            css = f.read()
        for rule in (".sysop-now-when { display: block; overflow: hidden; }", ".sysop-now-parts { display: flex; flex-wrap: wrap; margin-left: -3ch; }",
                     ".sysop-now-sep { flex: 0 0 3ch;", ".sysop-now-part { display: flex; white-space: nowrap;"):
            self.assertIn(rule, css, "the separator that starts a line is clipped, a part never breaks")

    def test_the_store_gives_the_page_an_automation_s_name_cadence_and_its_last_thirty_runs(self):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, True)
        items = [{"id": "a2", "kind": "schedule", "state": "active", "name": "Test watch", "prompt": "p", "every": 120, "runs": 12,
                  "next": 2e9, "expires": 2e9, "history": [{"run": i, "t": 1.8e9 + i, "state": "done", "quiet": True, "summary": ""}
                                                            for i in range(1, 41)]},
                 {"id": "a3", "kind": "trigger", "state": "active", "name": "Docs", "prompt": "q", "tab": "t2", "label": "docs",
                  "when": "blocked", "runs": 0},
                 {"id": "a4", "kind": "schedule", "state": "active", "name": "Pulse", "prompt": "r", "every": 60, "runs": 8, "max_runs": 6,
                  "counted": 5, "ok_runs": 5, "failed_runs": 2}]
        with open(os.path.join(d, "automations.json"), "w") as f:
            json.dump({"items": items}, f)
        js = "const { readAutomations } = await import(%s); console.log(JSON.stringify(readAutomations(%s)));" % (
            json.dumps("file://" + STORE), json.dumps(d))
        r = subprocess.run(["node", "--input-type=module", "-e", js], capture_output=True, text=True, timeout=30)
        self.assertEqual(r.returncode, 0, r.stderr)
        a2, a3, a4 = json.loads(r.stdout)
        self.assertEqual([(a["counted"], a["ok_runs"], a["failed_runs"]) for a in (a2, a4)], [(12, 12, 0), (5, 5, 2)],
                         "G82: the counts, and a record kept before them counts its fired runs")
        self.assertEqual((a2["name"], a2["every"], len(a2["history"]), a2["history"][0]["run"], a2["history"][-1]["t"]),
                         ("Test watch", 120, 30, 11, 1.8e12 + 40000))
        self.assertEqual((a3["when"], a3["label"], a3["history"]), ("blocked", "docs", []))

    def test_an_open_row_folds_runs_that_repeat_a_reply_into_ranges_and_shows_all_on_request(self):
        got = self.run_now(r"""
state.terminals = [];
// runs 1–5 say "pulse ok" (the store marks 2–5 same_as_prev), 6 says another thing, 7–8 repeat it, 9–20 more ranges
const say = (run, summary, same) => ({ run, t: now - (30 - run) * MIN, state: 'done', quiet: false, summary, same_as_prev: same });
const h = [1, 2, 3, 4, 5].map((n) => say(n, 'pulse ok', n > 1)).concat([say(6, 'No change: api still stalled', false), say(7, 'No change: api still stalled', true),
  say(8, 'No change: api still stalled', true)]);
for (let n = 9; n <= 20; n++) h.push(n % 2 ? say(n, 'beta idle', false) : { run: n, t: now - (30 - n) * MIN, state: 'done', quiet: true, summary: '' });
const a = { ...auto, id: 'a5', name: 'Pulse', runs: 20, history: h, last_run: h[h.length - 1] };
show(snap([a]));
box.querySelector('.sysop-now-toggle').click();
const items = () => box.querySelectorAll('.sysop-now-run').map((r) => [r.querySelector('.sysop-now-run-n').textContent, r.querySelector('.sysop-now-run-w').textContent]);
const first = items();
const all = box.querySelector('.sysop-now-all');
const label = all && all.textContent;
all.click();
console.log(JSON.stringify({ first, label, every: items(), older: box.querySelectorAll('.sysop-now-older').length }));
""")
        self.assertEqual(len(got["first"]), 5, "a cap of ranges, then Show all")
        self.assertEqual(got["label"], "Show all 20")
        self.assertEqual(got["every"][-2:], [["runs 6–8", "No change: api still stalled"], ["runs 1–5", "pulse ok"]])
        self.assertEqual(len(got["every"]), 14)
        self.assertEqual(got["older"], 0, "every run is listed: no word of older runs")

    def test_a_schedule_with_300_runs_opens_to_its_last_runs_as_ranges_each_run_once_capped_until_show_all_and_says_the_older_exist(self):
        """G61: the record keeps 50 of 300 runs (automations.HISTORY); the store sends the last 30 and the open row folds them into ranges,
        at most 5 before Show all, then every run from 271 to 300 exactly once, newest first"""
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, True)
        news = {275: "beta finished: 214 tests passed", 296: "alpha merged g07"}

        def run(n):
            if n == 290:
                return {"run": n, "t": 1.8e9 + n * 120, "state": "failed", "quiet": False, "summary": ""}
            said = news.get(n) or ("pulse ok" if 280 <= n <= 285 else "")
            return {"run": n, "t": 1.8e9 + n * 120, "state": "done", "quiet": not said, "summary": said}
        with open(os.path.join(d, "automations.json"), "w") as f:
            json.dump({"items": [{"id": "a1", "kind": "schedule", "state": "active", "name": "Pulse", "prompt": "p", "every": 120,
                                  "runs": 300, "next": 2e9, "expires": 2e9, "history": [run(n) for n in range(251, 301)]}]}, f)
        got = self.run_now(r"""
const { readAutomations } = await import(%s);
state.terminals = [];
const autos = readAutomations(%s, 1.8e9 + 301 * 120);
show(snap(autos));
const word = box.querySelector('.sysop-now-row').textContent;
box.querySelector('.sysop-now-toggle').click();
const items = () => box.querySelectorAll('.sysop-now-run').map((r) => r.querySelector('.sysop-now-run-n').textContent);
const first = items();
const older = () => box.querySelector('.sysop-now-older').textContent;
const olderEn = older();
box.querySelector('.sysop-now-all').click();
const out = { word, sent: autos[0].history.length, first, every: items(), olderEn, olderAll: older() };
I.setLocale('pt-BR');
show(snap(autos));                                // the row stays open across a redraw
out.olderPt = older();
console.log(JSON.stringify(out));
""" % (json.dumps("file://" + STORE), json.dumps(d)))
        self.assertEqual((got["olderEn"], got["olderAll"], got["olderPt"]), ("Last 30 of 300 runs",) * 2 + ("Últimas 30 de 300 execuções",),
                         "the 270 older runs are said under the list, Show all or not")
        self.assertEqual(got["sent"], 30)
        self.assertIn("run 300", got["word"])
        self.assertLessEqual(len(got["first"]), 5)
        runs = []
        for label in got["every"]:          # newest range first, each run in one range
            nums = [int(x) for x in re.findall(r"\d+", label)]
            runs += list(range(nums[-1], nums[0] - 1, -1))
        self.assertEqual(runs, list(range(300, 270, -1)), got["every"])

    def test_answer_opens_the_agent_that_needs_you_and_ask_sysop_fills_the_composer_only_on_a_tap(self):
        got = self.run_now(r"""
const { actions } = await import('./state.js');
const went = [];
const asked = [];
const keys = [];
actions.connectPty = (a) => went.push(a);
actions.askSysop = (text) => asked.push(text);
actions.focusTerminalIfDesktop = (o) => keys.push(o || null);
state.activeId = 't9';
state.terminals = [agent('t2', 'docs', { app: 'claude-code', state: 'blocked' }), agent('t3', 'tests', { app: 'claude-code', state: 'working' })];
state.stuck = { t3: { since_ms: now - 12 * MIN } };
show(snap([]));
const before = [went.length, asked.length];
const btn = (tab) => box.querySelector(`.sysop-now-agent[data-tab="${tab}"] .sysop-now-btn`);
const labels = [btn('t2').getAttribute('aria-label'), btn('t3').getAttribute('aria-label')];
btn('t2').click();
btn('t3').click();
console.log(JSON.stringify({ before, went, asked, labels, keys }));
""")
        self.assertEqual(got["before"], [0, 0], "nothing moves before the tap")
        self.assertEqual(got["went"], ["t2"])
        self.assertEqual(got["keys"], [{"user": True}], "Answer hands the keys to the agent's terminal, even from the composer (G67)")
        self.assertEqual(len(got["asked"]), 1)
        self.assertIn("tests", got["asked"][0])
        self.assertEqual(got["labels"], ["Answer · docs", "Ask sysop · tests"])

    def test_where_the_sidebar_lists_the_agents_now_keeps_the_ones_that_ask_for_something_and_counts_the_rest(self):
        got = self.run_now(r"""
const { dom } = await import('./state.js');
dom.appEl = document.createElement('div');
state.terminals = [agent('t1', 'api', { app: 'claude-code', state: 'working' }), agent('t2', 'docs', { app: 'claude-code', state: 'blocked' }),
  agent('t3', 'web', { app: 'claude-code', state: 'working' })];
dom.appEl.dataset.sidebarOpen = '1';
show(snap([]));
const side = { rows: box.querySelectorAll('.sysop-now-agent').map((r) => r.dataset.tab), count: box.querySelector('.sysop-now-working').textContent };
dom.appEl.dataset.sidebarOpen = '0';
mission.resetMission();
show(snap([]));
console.log(JSON.stringify({ side, closed: box.querySelectorAll('.sysop-now-agent').map((r) => r.dataset.tab), line: Boolean(box.querySelector('.sysop-now-working')) }));
""")
        self.assertEqual(got["side"], {"rows": ["t2"], "count": "2 agents working · in the sidebar"})
        self.assertEqual(got["closed"], ["t2", "t1", "t3"])
        self.assertFalse(got["line"])

    def test_an_ended_schedule_stays_a_day_in_a_dim_ended_group_with_its_runs_and_why(self):
        got = self.run_now(r"""
state.terminals = [];
const gone = { ...auto, id: 'a7', name: 'Pulse', state: 'ended', runs: 5, ended: now - 3600000, why: 'it ran 5 times' };
const old = { ...auto, id: 'a8', name: 'Old', state: 'ended', runs: 2, ended: now - 25 * 3600000 };
const evs = [{ id: 'e1', kind: 'automation', phase: 'ended', auto: 'a7', name: 'Pulse', runs: 5, why_code: 'max_runs', ts: now - 3600000 }];
show({ ...snap([auto, gone, old]), events: evs });
const g = box.querySelector('.sysop-now-ended');
console.log(JSON.stringify({ head: g.querySelector('.sysop-now-section').textContent, names: g.querySelectorAll('.sysop-now-name').map((n) => n.textContent),
  sub: g.querySelector('.sysop-now-sub').textContent, acts: g.querySelectorAll('button').map((b) => b.className),
  live: box.querySelector('.sysop-now-group .sysop-now-count').textContent }));
""")
        self.assertEqual(got["head"], "Ended1")
        self.assertEqual(got["names"], ["Pulse"], "older than a day: gone")
        self.assertRegex(got["sub"], r"^ended .+ · after 5 runs$", "the count once")
        self.assertEqual(got["acts"], ["sysop-now-toggle"], "an ended schedule has no action")
        self.assertEqual(got["live"], "1")

    def test_a_schedule_whose_last_run_failed_has_an_error_mark_and_the_reason_in_the_page_language(self):
        got = self.run_now(r"""
state.terminals = [];
const bad = { run: 4, t: now - MIN, state: 'failed', quiet: false, summary: 'the sysop service was stopped', error_code: 'service_stopped' };
const lost = { run: 5, t: now, state: 'lost', quiet: false, summary: 'cut short by a restart', error_code: 'lost_run' };
show(snap([{ ...auto, history: [bad], last_run: bad }, { ...auto, id: 'a3', name: 'Two', history: [bad, lost], last_run: lost }]));
const lines = () => box.querySelectorAll('.sysop-now-last').map((l) => [l.querySelectorAll('.sysop-now-fail').length, l.querySelector('.sysop-now-found').textContent]);
const en = lines();
I.setLocale('pt-BR');
events.setSysopView('now');
console.log(JSON.stringify({ en, pt: lines() }));
""")
        self.assertEqual(got["en"], [[1, "The Sysop service was stopped."], [1, "Cut short by a restart of the Sysop."]])
        self.assertEqual(got["pt"][0], [1, "O serviço do Sysop foi parado."])

    def test_the_menu_closes_with_escape_and_gives_the_focus_back_to_its_button(self):
        got = self.run_now(r"""
state.terminals = [];
show(snap([auto]));
box.querySelector('.sysop-now-menu-btn').click();
const opened = Boolean(box.querySelector('.sysop-now-menu'));
for (const fn of box.querySelector('.sysop-now-menu').listeners.keydown) fn({ key: 'Escape', preventDefault() {}, stopPropagation() {} });
console.log(JSON.stringify({ opened, menu: Boolean(box.querySelector('.sysop-now-menu')), focus: document.activeElement.className,
  expanded: box.querySelector('.sysop-now-menu-btn').getAttribute('aria-expanded') }));
""")
        self.assertEqual(got, {"opened": True, "menu": False, "focus": "sysop-now-menu-btn", "expanded": "false"})

    def test_the_store_marks_a_run_that_repeats_the_last_reply_and_keeps_a_failed_run_s_code(self):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, True)
        h = [{"run": 1, "t": 1.8e9, "state": "done", "summary": "Pulse ok at 03:06."},
             {"run": 2, "t": 1.8e9 + 60, "state": "done", "summary": "pulse ok at 03:07"},
             {"run": 3, "t": 1.8e9 + 120, "state": "done", "summary": "pulse late"},
             {"run": 4, "t": 1.8e9 + 180, "state": "failed", "summary": "the sysop service was stopped", "error_code": "service_stopped"}]
        with open(os.path.join(d, "automations.json"), "w") as f:
            json.dump({"items": [{"id": "a2", "kind": "schedule", "state": "active", "name": "Pulse", "every": 60, "runs": 4, "history": h}]}, f)
        js = "const { readAutomations } = await import(%s); console.log(JSON.stringify(readAutomations(%s)[0].history));" % (
            json.dumps("file://" + STORE), json.dumps(d))
        r = subprocess.run(["node", "--input-type=module", "-e", js], capture_output=True, text=True, timeout=30)
        self.assertEqual(r.returncode, 0, r.stderr)
        runs = json.loads(r.stdout)
        self.assertEqual([bool(x.get("same_as_prev")) for x in runs], [False, True, False, False])
        self.assertEqual(runs[3].get("error_code"), "service_stopped")


if __name__ == "__main__":
    unittest.main()
