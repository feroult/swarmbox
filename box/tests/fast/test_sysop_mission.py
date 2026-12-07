"""The Sysop panel's Now view (public/app/sysop-mission.js, G13): what runs, without asking the chat. From a snapshot fixture: a row per
schedule with its cadence in words, its last run and its next one, opening to its last 10 runs and its prompt, with Pause and Cancel
always there; a row per agent that needs you, is stuck, works or is done (the ones that need you first); "Nothing running" when there is
nothing. The store gives the page an automation's name, cadence and last runs (sysop-store.mjs readAutomations). The Events list is not
drawn again on the clock: its times move in place and it keeps its scroll.

Real programs: the panel's modules and the gateway's store under Node, over the small fake document of test_sysop_labels.py.
Run with: python3 -W error tests/fast/test_sysop_mission.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_sysop_labels import DOM, APP, STORE  # noqa: E402

# the Now view's elements, and an agent registry that knows Claude Code's OSC 7501 name
EXTRA = r"""
for (const id of ['sysop-now', 'sysop-tab-chat', 'sysop-tab-now', 'sysop-tab-events']) {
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
const rows = () => box.querySelectorAll('.sysop-now-row').map((r) => r.textContent);
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class NowView(unittest.TestCase):
    def run_now(self, body):
        dom = DOM.replace("const { state } = await import('./state.js');", EXTRA + "const { state } = await import('./state.js');")
        r = subprocess.run(["node", "--input-type=module", "-e", dom + SETUP + body], cwd=APP, capture_output=True, text=True, timeout=60)
        self.assertEqual(r.returncode, 0, r.stderr)
        return json.loads(r.stdout.strip().splitlines()[-1])

    def test_a_schedule_row_says_when_it_runs_its_last_run_and_the_next_and_opens_to_its_last_ten_runs_and_its_prompt(self):
        got = self.run_now(r"""
const calls = [];
globalThis.fetch = async (url, o) => { calls.push([url, JSON.parse(o.body)]); return { ok: true, json: async () => ({}) }; };
state.terminals = [];
show(snap([auto]));
const row = box.querySelector('.sysop-now-auto');
const closed = { text: row.querySelector('.sysop-now-toggle').textContent + row.querySelector('.sysop-now-meta').textContent, expanded: row.querySelector('.sysop-now-toggle').getAttribute('aria-expanded'),
  more: Boolean(row.querySelector('.sysop-now-more')), buttons: row.querySelectorAll('.sysop-now-btn').map((b) => b.textContent) };
row.querySelector('.sysop-now-toggle').click();
const tog = box.querySelector('.sysop-now-toggle');
tog.focus();
// a new snapshot with a new run: the row stays open and the focus stays on its toggle
const run38 = { run: 38, t: now, state: 'done', quiet: true, summary: '' };
show(snap([{ ...auto, runs: 38, history: [...hist.slice(1), run38], last_run: run38 }]));
const open = box.querySelector('.sysop-now-auto');
const runs = open.querySelectorAll('.sysop-now-run').map((r) => r.textContent);
const out = { closed, expanded: open.querySelector('.sysop-now-toggle').getAttribute('aria-expanded'), runs,
  failed: open.querySelectorAll('.sysop-now-run.is-failed').length, prompt: open.querySelector('.sysop-now-prompt').textContent,
  focus: document.activeElement.className, head: open.querySelector('.sysop-now-last').textContent };
open.querySelectorAll('.sysop-now-btn')[0].click();
open.querySelectorAll('.sysop-now-btn')[1].click();
await settle();
out.calls = calls;
I.setLocale('pt-BR');
events.setSysopView('now');
out.pt = box.querySelectorAll('.sysop-now-sub').map((x) => x.textContent);
console.log(JSON.stringify(out));
process.exit(0);   // the undo toast's timer
""")
        c = got["closed"]
        self.assertEqual(c["expanded"], "false")
        self.assertFalse(c["more"])
        self.assertEqual(c["buttons"], ["Pause", "Cancel"])
        self.assertRegex(c["text"], r"^Test watchevery 2 min · next .+run 37 · 2m ago · tests green, 214 passed$")
        self.assertEqual(got["expanded"], "true")
        self.assertEqual(len(got["runs"]), 10)
        self.assertTrue(got["runs"][0].startswith("run 38") and got["runs"][0].endswith("nothing new"), got["runs"][0])
        self.assertTrue(got["runs"][-1].startswith("run 29"), got["runs"][-1])
        self.assertEqual(got["failed"], 1)
        self.assertEqual(got["prompt"], "Check the tests tab and say one line about it.")
        self.assertEqual(got["focus"], "sysop-now-toggle")
        self.assertEqual(got["head"], "run 38 · now · nothing new")
        self.assertEqual(got["calls"], [["/api/sysop/automation", {"id": "a2", "action": "pause"}],
                                        ["/api/sysop/automation", {"id": "a2", "action": "cancel"}]])
        self.assertTrue(got["pt"][0].startswith("a cada 2 min · próxima "), got["pt"])
        self.assertEqual(got["pt"][1], "execução 38 · agora · nada novo")

    def test_cancel_shows_an_undo_toast_and_leaves_the_row_dim_and_undo_calls_restore(self):
        got = self.run_now(r"""
const calls = [];
globalThis.fetch = async (url, o) => { calls.push(JSON.parse(o.body).action); return { ok: true, json: async () => ({}) }; };
state.terminals = [];
show(snap([auto]));
box.querySelectorAll('.sysop-now-btn')[1].click();
await settle();
// the snapshot after the cancel: the row stays, dim, with Undo in place of its actions; the toast stays through the redraw
show(snap([{ ...auto, state: 'ended', why: 'cancelled by the user', ended: now }]));
const row = box.querySelector('.sysop-now-auto');
const out = { toast: box.querySelector('.sysop-undo').textContent, focus: document.activeElement.textContent, last: box.lastChild.className,
  cls: row.className, acts: row.querySelectorAll('.sysop-now-btn').map((b) => b.textContent), count: box.querySelector('.sysop-now-count') };
box.querySelector('.sysop-undo-btn').click();
await settle();
out.calls = calls;
out.gone = !box.querySelector('.sysop-undo');
// after 10 s the cancelled row leaves
now += 11000;
show(snap([{ ...auto, state: 'ended', why: 'cancelled by the user', ended: now - 11000 }]));
out.after = box.querySelectorAll('.sysop-now-auto').length;
console.log(JSON.stringify(out));
process.exit(0);
""")
        self.assertEqual(got["toast"], "Cancelled Test watchUndo")
        self.assertEqual(got["focus"], "Undo", "the focus moves to the toast's Undo")
        self.assertEqual(got["last"], "sysop-undo")
        self.assertIn("is-cancelled", got["cls"])
        self.assertEqual(got["acts"], ["Undo"])
        self.assertIsNone(got["count"], "a cancelled row is not counted as running")
        self.assertEqual(got["calls"], ["cancel", "restore"])
        self.assertTrue(got["gone"])
        self.assertEqual(got["after"], 0)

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
        self.assertEqual(got["rows"][0], "!docsneeds you2m ago")
        self.assertEqual(got["rows"][1], "◷testsstuckNo progress for 12 min")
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
        self.assertEqual(got["link"], "1 schedule or trigger runs: see Now")
        self.assertEqual(got["autoCards"], 0)

    def test_the_store_gives_the_page_an_automation_s_name_cadence_and_its_last_ten_runs(self):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, True)
        items = [{"id": "a2", "kind": "schedule", "state": "active", "name": "Test watch", "prompt": "p", "every": 120, "runs": 12,
                  "next": 2e9, "expires": 2e9, "history": [{"run": i, "t": 1.8e9 + i, "state": "done", "quiet": True, "summary": ""}
                                                            for i in range(1, 13)]},
                 {"id": "a3", "kind": "trigger", "state": "active", "name": "Docs", "prompt": "q", "tab": "t2", "label": "docs",
                  "when": "blocked", "runs": 0}]
        with open(os.path.join(d, "automations.json"), "w") as f:
            json.dump({"items": items}, f)
        js = "const { readAutomations } = await import(%s); console.log(JSON.stringify(readAutomations(%s)));" % (
            json.dumps("file://" + STORE), json.dumps(d))
        r = subprocess.run(["node", "--input-type=module", "-e", js], capture_output=True, text=True, timeout=30)
        self.assertEqual(r.returncode, 0, r.stderr)
        a2, a3 = json.loads(r.stdout)
        self.assertEqual((a2["name"], a2["every"], len(a2["history"]), a2["history"][0]["run"], a2["history"][-1]["t"]),
                         ("Test watch", 120, 10, 3, 1.8e12 + 12000))
        self.assertEqual((a3["when"], a3["label"], a3["history"]), ("blocked", "docs", []))


if __name__ == "__main__":
    unittest.main()
