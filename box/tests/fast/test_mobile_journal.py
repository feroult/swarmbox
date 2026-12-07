"""The mobile journal (container/web/herdr/mobile-journal.mjs): the events that take one contract Snapshot to the next, in
an order the app's reducer can take one by one, each valid against the contract; and the journal's seq, resume and reset.

The design box of the contract (examples/snapshot/the-design-box.json) is changed one way per case; node prints what the
journal makes of it, and the test reads it.

Run: python3 tests/fast/test_mobile_journal.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import contract  # noqa: E402
from helpers import ROOT  # noqa: E402

JOURNAL = os.path.join(ROOT, "container", "web", "herdr", "mobile-journal.mjs")
DTO = os.path.join(ROOT, "container", "web", "herdr", "mobile-dto.mjs")
BOX = os.path.join(contract.EXAMPLES, "snapshot", "the-design-box.json")

HARNESS = r"""
import fs from 'node:fs';
import { createJournal, diffSnapshots } from JOURNAL_PATH;
import { mobileSnapshot } from DTO_PATH;

const box = JSON.parse(fs.readFileSync(process.env.BOX, 'utf8'));
const copy = () => structuredClone(box);
const now = Date.parse('2026-11-30T09:44:00Z');
const out = {};
const diff = (name, change) => {
  const next = copy();
  change(next);
  out[name] = diffSnapshots(box, next, { now });
};
const agent = (s, id) => s.agents.find((a) => a.agent_id === id);
const goal = (s) => s.sysop.goals.find((g) => g.goal_id === 'g42');

diff('nothing', () => {});
diff('status only', (s) => Object.assign(agent(s, 't1'), { progress: 90, message: 'pytest -q · 130 of 142' }));
diff('title and status', (s) => Object.assign(agent(s, 't1'), { title: 'Auth Retry', progress: 90 }));
diff('the active tab moves', (s) => {
  for (const a of s.agents) a.is_active = a.agent_id === 't2';
  s.active_agent_id = 't2';
});
{
  // The active tab moves to an earlier one: the one that stops being active still comes first.
  const from = copy();
  for (const a of from.agents) a.is_active = a.agent_id === 't3';
  const to = copy();
  for (const a of to.agents) a.is_active = a.agent_id === 't1';
  out['the active tab moves back'] = diffSnapshots(from, to, { now });
}
diff('a tab opens and one closes', (s) => {
  s.agents.push({ ...agent(s, 't6'), agent_id: 't7', index: 7, title: 'logs' });
  s.agents = s.agents.filter((a) => a.agent_id !== 't6');
});
diff('a folder changes, one appears with its tab, one goes', (s) => {
  s.folders[0].ahead = 3;
  s.folders.push({ ...s.folders[0], folder_id: 'f_00000000000000aa', name: 'notes', path: '~/notes' });
  s.agents.push({ ...agent(s, 't6'), agent_id: 't8', index: 8, folder_id: 'f_00000000000000aa' });
  const gone = s.folders[1].folder_id;
  s.folders = s.folders.filter((f) => f.folder_id !== gone);
});
diff('a worktree and a parked session change, then go', (s) => {
  s.worktrees[0].ahead = 3;
  s.parked = [];
});
diff('the sysop changes its sentence', (s) => { s.sysop.sentence = 'waiting for you'; });
diff('a goal runs, steps, says and ends', (s) => {
  const g = goal(s);
  g.state = 'done';
  g.reply = 'The build is green.';
  g.steps.push({ ...g.steps[g.steps.length - 1], step_id: 'g42.9', label: 'run shop-api · 142 of 142', state: 'ok' });
});
diff('a new goal', (s) => {
  s.sysop.goals.push({ ...goal(s), goal_id: 'g50', text: 'Rebase the worktree', state: 'queued', steps: [], reply: null });
});
diff('a goal that was waiting runs again', (s) => {
  goal(s).state = 'running'; // the design's g42 waits for its approval
});
const pendingBox = copy();
diff('the approval is allowed', (s) => { s.pending.approvals = []; });
diff('the approval of a stopped goal', (s) => { s.pending.approvals = []; goal(s).state = 'stopped'; });
diff('a question is asked, then answered', (s) => {
  s.pending.questions = [{ ...(s.pending.questions[0] || {}), question_id: 'q9', goal_id: 'g42', text: 'Which tab?', options: [], deadline: null, state: 'pending', answer: null }];
});
out['the approval expired'] = diffSnapshots(pendingBox, (() => { const s = copy(); s.pending.approvals = []; return s; })(),
  { now: Date.parse(box.pending.approvals[0].deadline) + 1000 });

// Live goal.say via internal turn.notes, client_id in origin, and real approval decided_by + outcome.
{
  const cid = '01937d6b-4a20-7c10-8a11-123456789abc';
  const baseStudio = (turn, pending = null) => ({
    home: '/home/agent',
    terminals: [{ address: 't1', name: 'claude', title: 'api', cwd: '/home/agent/api', state: 'live', argv: ['claude'],
      foreground: { name: 'claude', cwd: '/home/agent/api' }, labels: {}, status: { state: 'working' }, created_ms: 1 }],
    sysop: { up: true, bus: 'connected', state: pending ? 'allow?' : 'working', goal_id: 'g99', pending, turns: [turn] },
  });
  const s0 = mobileSnapshot(baseStudio({
    id: 'g99', client_id: cid, source: 'app', prompt: 'check tests', state: 'running', running: true, started: now - 5000,
    actions: [], notes: [], reply: '', approvals: [],
  }), { seq: 'e1:0', now, env: {} });
  const s1 = mobileSnapshot(baseStudio({
    id: 'g99', client_id: cid, source: 'app', prompt: 'check tests', state: 'running', running: true, started: now - 5000,
    actions: [{ ts: now - 3000, ok: true, fn: 'read_tab', tab: 't1', label: 'read tab t1' }],
    notes: ['Running pytest now…'], reply: '', approvals: [],
  }, { id: 'g99:p1', mode: 'approve', kind: 'input', risk: 'high', tab: 't1', text: 'y', deadline: Math.floor(now / 1000) + 60, reasons: ['confirm'] }),
  { seq: 'e1:1', now: now + 1000, env: {} });
  const s2 = mobileSnapshot(baseStudio({
    id: 'g99', client_id: cid, source: 'app', prompt: 'check tests', state: 'running', running: true, started: now - 5000,
    actions: [{ ts: now - 3000, ok: true, fn: 'read_tab', tab: 't1', label: 'read tab t1' }],
    notes: ['Running pytest now…', 'Found 1 failure in auth.'], reply: '',
    approvals: [{ approval_id: 'g99:p1', outcome: 'cancelled', decided_by: 'd_a1b2c3d4' }],
  }), { seq: 'e1:2', now: now + 2000, env: {} });
  out['running goal emits live say and approval'] = diffSnapshots(s0, s1, { now: now + 1000 });
  out['second note and resolved approval with decided_by'] = diffSnapshots(s1, s2, { now: now + 2000 });
  out['snapshot has no leaked notes'] = Object.prototype.hasOwnProperty.call(s1.sysop.goals[0], 'notes');
}

// 1.15: a timer run carries its automation's name, its run number and, at its end, quiet; a typed goal carries none of them.
{
  const studio = (state, quiet) => ({
    home: '/home/agent', terminals: [],
    sysop: { up: true, bus: 'connected', state: 'working', goal_id: 'g70', turns: [
      { id: 'g69', source: 'web', prompt: 'how is the build?', state: 'done', started: now - 9000, ended: now - 8000, reply: 'Green.',
        actions: [], notes: [], approvals: [], quiet: true, run: 3, automation_name: 'stray' },
      { id: 'g70', source: 'schedule', prompt: '[automation a2 (every 1 min, run 4)]\nlook at the tabs', automation: 'a2',
        automation_name: 'TEST LOOP', run: 4, quiet, state, running: state === 'running', started: now - 5000,
        ended: state === 'done' ? now : 0, reply: state === 'done' ? 'Nothing new.' : '', actions: [], notes: [], approvals: [] },
    ] },
  });
  const empty = mobileSnapshot({ home: '/home/agent', terminals: [], sysop: { up: true, bus: 'connected', state: 'idle', turns: [] } },
    { seq: 'e1:0', now, env: {} });
  const running = mobileSnapshot(studio('running', false), { seq: 'e1:1', now, env: {} });
  out['a timer run starts'] = diffSnapshots(empty, running, { now });
  out['a timer run ends quiet'] = diffSnapshots(running, mobileSnapshot(studio('done', true), { seq: 'e1:2', now, env: {} }), { now });
}

// 1.16: a failed goal carries its error code (on the goal and its end); a late timer run says so; a done goal has no code.
// 1.17: the brain's other codes and incomplete; error_until beside brain_quota only.
{
  const studio = (state) => ({
    home: '/home/agent', terminals: [],
    sysop: { up: true, bus: 'connected', state: 'idle', turns: [
      { id: 'g71', source: 'web', prompt: 'run the tests', state, running: state === 'running', started: now - 9000,
        ended: state === 'failed' ? now : 0, reply: state === 'failed' ? 'lost: the sysop restarted' : '', error_code: 'lost',
        actions: [], notes: [], approvals: [] },
      { id: 'g72', source: 'schedule', prompt: 'look', automation: 'a2', run: 5, late: true, state: 'done', started: now - 5000,
        ended: now - 4000, reply: 'Nothing new.', error_code: 'internal', actions: [], notes: [], approvals: [] },
      { id: 'g73', source: 'schedule', prompt: 'look', automation: 'a2', run: 6, state: 'failed', started: now - 3000,
        ended: now - 2000, reply: 'not logged in', error_code: 'brain_paused_quota', actions: [], notes: [], approvals: [] },
      { id: 'g74', source: 'web', prompt: 'watch beta', state: 'failed', started: now - 1500, ended: now - 1000,
        reply: 'I could not set it up.', error_code: 'incomplete', actions: [], notes: [], approvals: [] },
      { id: 'g75', source: 'web', prompt: 'status?', state, running: state === 'running', started: now - 900,
        ended: state === 'failed' ? now : 0, reply: state === 'failed' ? 'the brain: usage limit' : '', error_code: 'brain_quota',
        error_until: Date.parse('2026-12-07T14:00:00Z'), actions: [], notes: [], approvals: [] },
      { id: 'g76', source: 'web', prompt: 'hi', state: 'failed', started: now - 800, ended: now - 700, reply: 'busy',
        error_code: 'brain_overloaded', error_until: Date.parse('2026-12-07T14:00:00Z'), actions: [], notes: [], approvals: [] },
    ] },
  });
  const running = mobileSnapshot(studio('running'), { seq: 'e1:1', now, env: {} });
  const failed = mobileSnapshot(studio('failed'), { seq: 'e1:2', now, env: {} });
  out['a goal fails lost'] = diffSnapshots(running, failed, { now });
  const empty = mobileSnapshot({ home: '/home/agent', terminals: [], sysop: { up: true, bus: 'connected', state: 'idle', turns: [] } },
    { seq: 'e1:0', now, env: {} });
  out['a failed goal and a late run appear'] = diffSnapshots(empty, failed, { now });
}

// Wave 2 v1.6: sentinel dialogs (opened / resolved) and stalled state.
{
  const studioWithSentinel = (sentinel) => ({
    home: '/home/agent',
    terminals: [{ address: 't1', name: 'codex', title: 'api', cwd: '/home/agent/api', state: 'live', argv: ['codex'],
      foreground: { name: 'codex', cwd: '/home/agent/api' }, labels: {}, status: { state: 'working', msg: 'pytest -q' }, created_ms: 1 }],
    sysop: null,
    sentinel,
  });
  const sBase = mobileSnapshot(studioWithSentinel({ dialogs: {}, stalled: {}, pulses: {} }), { seq: 'e1:0', now, env: {} });
  const sDialog = mobileSnapshot(studioWithSentinel({
    dialogs: {
      t1: {
        dialog_id: 'dlg_t1_1733071200_a1b2',
        kind: 'permission',
        title: 'Run shell command',
        detail: 'git push origin main',
        risk: 'medium',
        options: [
          { id: 'allow_once', label: 'Allow once', style: 'primary' },
          { id: 'deny', label: 'Deny', style: 'danger' },
        ],
        fallback: null,
      },
    },
    stalled: {},
    pulses: {},
  }), { seq: 'e1:1', now: now + 1000, env: {} });
  const sStalled = mobileSnapshot(studioWithSentinel({
    dialogs: {},
    stalled: {
      t1: { since: Math.floor(now / 1000) - 600, silent_for_s: 615, last_activity: 'pytest tests/webhooks/' },
    },
    pulses: {},
  }), { seq: 'e1:2', now: now + 2000, env: {} });
  out['sentinel dialog opened'] = diffSnapshots(sBase, sDialog, { now: now + 1000 });
  out['sentinel dialog resolved and stalled'] = diffSnapshots(sDialog, sStalled, { now: now + 2000 });
}

// A turn that is over but left a shell running (the status agents.mjs effectiveStatus gives): idle, with how many still run.
{
  const studio = (status) => ({
    home: '/home/agent',
    terminals: [{ address: 't1', name: 'claude', title: 'api', cwd: '/home/agent/api', state: 'live', argv: ['claude'],
      foreground: { name: 'claude', cwd: '/home/agent/api' }, labels: {}, status: { app: 'claude-code', ...status }, created_ms: 1 }],
    sysop: null,
  });
  const turn = mobileSnapshot(studio({ state: 'working' }), { seq: 'e1:0', now, env: {} });
  const over = mobileSnapshot(studio({ state: 'idle', msg: '1 shell still running', background: 1 }), { seq: 'e1:1', now, env: {} });
  out['a turn ends with a shell running'] = diffSnapshots(turn, over, { now });
  out['a turn starts again'] = diffSnapshots(over, turn, { now });
}

// The Studio's or the cockpit's theme family changes (1.12): box.theme, never for the first look nor an unknown family.
{
  const studio = (theme) => ({ home: '/home/agent', terminals: [], sysop: null, theme });
  const at = (theme) => mobileSnapshot(studio(theme), { seq: 'e1:0', now, env: {} });
  out['the theme changes'] = diffSnapshots(at('catppuccin'), at('nord'), { now });
  out['the same theme'] = diffSnapshots(at('nord'), at('nord'), { now });
  out['a theme the contract does not name'] = diffSnapshots(at('nord'), at('solarized'), { now });
}

// The journal: dense seq, resume, reset.
let state = copy();
let fail = false;
const logs = [];
const j = createJournal({ epoch: 'g1a2b3c4d', read: () => { if (fail) throw new Error('herdr down'); return structuredClone(state); },
  now: () => now, keep: 3, log: (l) => logs.push(l) });
const heard = [];
j.listen((events) => heard.push(...events.map((e) => e.seq)));
j.listen(() => { throw new Error('a listener that breaks'); });
j.update();
const head0 = j.head();
for (const p of [10, 20, 30, 40]) { state = structuredClone(state); agent(state, 't1').progress = p; j.update(); }
fail = true;
const whenDown = j.update();
fail = false;
const snap = j.snapshot();
out.journal = {
  head0, head: j.head(), heard, whenDown, logs,
  snapshotHead: snap.head_seq, snapshotSeq: snap.seq, snapshotEpoch: snap.epoch,
  fromHead: j.since(j.head()), from2: j.since('g1a2b3c4d:2').events.map((e) => e.seq),
  fromStart: j.since('g1a2b3c4d:0'), otherEpoch: j.since('e7:2'), future: j.since('g1a2b3c4d:99'), garbage: j.since('x'),
};
console.log(JSON.stringify(out));
"""


@unittest.skipUnless(shutil.which("node"), "needs node")
class MobileJournalTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        tmp = tempfile.mkdtemp(prefix="swarmbox-test-mobile-journal-")
        cls.addClassCleanup(shutil.rmtree, tmp, True)
        run = os.path.join(tmp, "run.mjs")
        with open(run, "w", encoding="utf-8") as f:
            f.write(HARNESS.replace("JOURNAL_PATH", json.dumps(JOURNAL)).replace("DTO_PATH", json.dumps(DTO)))
        p = subprocess.run(["node", run], env={"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "BOX": BOX},
                           capture_output=True, text=True, timeout=60)
        if p.returncode != 0:
            raise AssertionError(p.stderr)
        cls.out = json.loads(p.stdout)
        with open(BOX, encoding="utf-8") as f:
            cls.box = json.load(f)

    def types(self, case):
        return [e["type"] for e in self.out[case]]

    def test_every_event_is_valid_against_the_contract(self):
        n = 0
        for case, events in self.out.items():
            if case in ("journal", "snapshot has no leaked notes"):
                continue
            for e in events:
                n += 1
                event = {"v": 1, "seq": f"e7:{n}", "ts": "2026-11-30T09:44:00Z", **e}
                self.assertEqual(contract.errors("event", event), [], f"{case}: {json.dumps(event)}")

    def test_no_change_is_no_event(self):
        self.assertEqual(self.out["nothing"], [])

    def test_a_status_only_change_is_agent_status_and_more_is_the_whole_agent(self):
        self.assertEqual(self.types("status only"), ["agent.status"])
        self.assertEqual(self.out["status only"][0]["data"]["progress"], 90)
        self.assertEqual(self.types("title and status"), ["agent.updated"])
        self.assertEqual(self.out["title and status"][0]["data"]["title"], "Auth Retry")

    def test_an_idle_agent_says_how_many_things_its_turn_left_running(self):
        self.assertEqual([(e["type"], e["data"]["state"], e["data"]["background"]) for e in self.out["a turn ends with a shell running"]],
                         [("agent.status", "idle", 1)])
        self.assertEqual([(e["data"]["state"], e["data"]["background"]) for e in self.out["a turn starts again"]], [("working", None)])

    def test_the_tab_that_stops_being_active_comes_before_the_one_that_becomes_it(self):
        events = self.out["the active tab moves"]
        self.assertEqual([(e["type"], e["data"]["is_active"]) for e in events], [("agent.updated", False), ("agent.updated", True)])

    def test_the_order_holds_when_the_active_tab_moves_to_an_earlier_one(self):
        events = self.out["the active tab moves back"]
        self.assertEqual([(e["data"]["agent_id"], e["data"]["is_active"]) for e in events], [("t3", False), ("t1", True)])

    def test_opened_and_closed_tabs(self):
        self.assertEqual(self.types("a tab opens and one closes"), ["agent.added", "agent.removed"])

    def test_a_new_folder_comes_before_its_agents_and_a_gone_one_after_everything(self):
        self.assertEqual(self.types("a folder changes, one appears with its tab, one goes"),
                         ["folder.updated", "folder.updated", "agent.added", "folder.removed"])

    def test_worktrees_and_parked_sessions(self):
        self.assertEqual(self.types("a worktree and a parked session change, then go"), ["worktree.updated", "parked.removed"])

    def test_the_sysop_and_its_goals(self):
        self.assertEqual(self.types("the sysop changes its sentence"), ["sysop.state"])
        self.assertEqual(self.types("a goal runs, steps, says and ends"), ["goal.step", "goal.ended"])
        ended = self.out["a goal runs, steps, says and ends"][1]["data"]
        self.assertEqual(ended, {"goal_id": "g42", "state": "done", "reply": "The build is green."})
        self.assertEqual(self.types("a new goal"), ["goal.created"])
        self.assertEqual(self.types("a goal that was waiting runs again"), ["goal.started"])

    def test_a_timer_run_carries_its_name_run_and_quiet_end_and_a_typed_goal_none(self):
        created = {e["data"]["goal_id"]: e["data"] for e in self.out["a timer run starts"] if e["type"] == "goal.created"}
        self.assertEqual({k: created["g70"].get(k) for k in ("automation_id", "automation_name", "automation_run", "quiet")},
                         {"automation_id": "a2", "automation_name": "TEST LOOP", "automation_run": 4, "quiet": False})
        self.assertFalse({"automation_name", "automation_run", "quiet"} & set(created["g69"]))
        ended = [e["data"] for e in self.out["a timer run ends quiet"] if e["type"] == "goal.ended"]
        self.assertEqual(ended, [{"goal_id": "g70", "state": "done", "reply": "Nothing new.", "quiet": True}])

    def test_a_failed_goal_carries_its_error_code_and_a_late_run_says_so(self):
        ended = [e["data"] for e in self.out["a goal fails lost"] if e["type"] == "goal.ended"]
        self.assertEqual(ended, [{"goal_id": "g71", "state": "failed", "reply": "lost: the sysop restarted", "error_code": "lost"},
                                 {"goal_id": "g75", "state": "failed", "reply": "the brain: usage limit", "error_code": "brain_quota",
                                  "error_until": "2026-12-07T14:00:00Z"}])
        goals = {e["data"]["goal_id"]: e["data"] for e in self.out["a failed goal and a late run appear"] if e["type"] == "goal.created"}
        self.assertEqual(goals["g71"]["error_code"], "lost")
        self.assertTrue(goals["g72"]["late"])
        self.assertNotIn("error_code", goals["g72"], "a done goal has no error code")
        self.assertEqual(goals["g73"]["error_code"], "brain_quota", "the brain breaker's code, as the contract names it")
        g74 = goals["g74"]
        self.assertEqual((g74["state"], g74["reply"], g74.get("error_code")), ("failed", "I could not set it up.", "incomplete"),
                         "a turn that did not finish (G73) is failed on the phone, its words kept, with its 1.17 code")
        self.assertEqual(goals["g76"]["error_code"], "brain_overloaded")
        self.assertNotIn("error_until", goals["g76"], "error_until only beside brain_quota")

    def test_a_held_action_s_end_as_the_snapshots_tell_it(self):
        state = lambda case: [e["data"]["state"] for e in self.out[case] if e["type"] == "approval.resolved"]  # noqa: E731
        self.assertEqual(state("the approval is allowed"), ["allowed"])
        self.assertEqual(state("the approval of a stopped goal"), ["cancelled"])
        self.assertEqual(state("the approval expired"), ["expired"])

    def test_live_goal_say_client_id_and_real_approval_resolution(self):
        self.assertFalse(self.out["snapshot has no leaked notes"])
        ev1 = self.out["running goal emits live say and approval"]
        say1 = [e for e in ev1 if e["type"] == "goal.say"]
        self.assertEqual(len(say1), 1)
        self.assertEqual(say1[0]["data"], {"goal_id": "g99", "text": "Running pytest now…"})
        self.assertEqual(say1[0]["origin"]["client_id"], "01937d6b-4a20-7c10-8a11-123456789abc")
        step1 = [e for e in ev1 if e["type"] == "goal.step"]
        self.assertEqual(step1[0]["data"]["agent_id"], "t1")
        pend1 = [e for e in ev1 if e["type"] == "approval.pending"]
        self.assertEqual(pend1[0]["data"]["action"], "input")

        ev2 = self.out["second note and resolved approval with decided_by"]
        say2 = [e for e in ev2 if e["type"] == "goal.say"]
        self.assertEqual(len(say2), 1)
        self.assertEqual(say2[0]["data"], {"goal_id": "g99", "text": "Found 1 failure in auth."})
        res2 = [e for e in ev2 if e["type"] == "approval.resolved"]
        self.assertEqual(len(res2), 1)
        self.assertEqual(res2[0]["data"], {"approval_id": "g99:p1", "state": "cancelled", "decided_by": "d_a1b2c3d4"})
        self.assertEqual(res2[0]["origin"], {"source": "app", "device_id": "d_a1b2c3d4", "client_id": None})

    def test_a_theme_change_is_box_theme_with_the_new_family(self):
        self.assertEqual(self.out["the theme changes"],
                         [{"type": "box.theme", "subject": {}, "data": {"theme": "nord"},
                           "origin": {"source": "box", "device_id": None, "client_id": None}}])
        self.assertEqual(self.out["the same theme"], [])
        self.assertEqual(self.out["a theme the contract does not name"], [])

    def test_a_question(self):
        self.assertIn("question.pending", self.types("a question is asked, then answered"))

    def test_sentinel_dialog_and_stalled_v16_events(self):
        opened = self.out["sentinel dialog opened"]
        dlg_open = [e for e in opened if e["type"] == "agent.dialog.opened"]
        self.assertEqual(len(dlg_open), 1)
        self.assertEqual(dlg_open[0]["data"]["agent_id"], "t1")
        self.assertEqual(dlg_open[0]["data"]["dialog"]["dialog_id"], "dlg_t1_1733071200_a1b2")
        self.assertEqual(dlg_open[0]["data"]["dialog"]["options"][0]["id"], "allow_once")

        after = self.out["sentinel dialog resolved and stalled"]
        dlg_res = [e for e in after if e["type"] == "agent.dialog.resolved"]
        self.assertEqual(len(dlg_res), 1)
        self.assertEqual(dlg_res[0]["data"], {"agent_id": "t1", "dialog_id": "dlg_t1_1733071200_a1b2", "option_id": None, "by": None})
        stalled = [e for e in after if e["type"] == "agent.stalled"]
        self.assertEqual(len(stalled), 1)
        self.assertEqual(stalled[0]["data"], {"agent_id": "t1", "silent_for_s": 615, "last_activity": "pytest tests/webhooks/"})

    def test_the_journal_s_seq_is_dense_and_its_listeners_hear_each_batch(self):
        j = self.out["journal"]
        self.assertEqual(j["head0"], "g1a2b3c4d:0")
        self.assertEqual(j["head"], "g1a2b3c4d:4")
        self.assertEqual(j["heard"], [f"g1a2b3c4d:{n}" for n in range(1, 5)])
        self.assertEqual((j["snapshotHead"], j["snapshotSeq"], j["snapshotEpoch"]), ("g1a2b3c4d:4", "g1a2b3c4d:4", "g1a2b3c4d"))

    def test_a_box_that_cannot_be_read_and_a_broken_listener_are_logged_not_thrown(self):
        j = self.out["journal"]
        self.assertEqual(j["whenDown"], [])
        self.assertTrue(any("herdr down" in line for line in j["logs"]))
        self.assertTrue(any("listener" in line for line in j["logs"]))

    def test_resume_from_a_seq_or_reset(self):
        j = self.out["journal"]
        self.assertEqual(j["fromHead"], {"events": []})
        self.assertEqual(j["from2"], ["g1a2b3c4d:3", "g1a2b3c4d:4"])
        self.assertEqual(j["fromStart"], {"reset": "too_old"}, "kept 3: the first event is gone")
        self.assertEqual(j["otherEpoch"], {"reset": "new_epoch"})
        self.assertEqual(j["future"], {"reset": "new_epoch"})
        self.assertEqual(j["garbage"], {"reset": "new_epoch"})


if __name__ == "__main__":
    unittest.main(verbosity=2)
