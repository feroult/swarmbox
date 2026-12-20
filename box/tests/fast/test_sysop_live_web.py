"""Fast tests of the sysop's live events in the Web Studio gateway (docs/sysop-design.md, "Streaming"): the incremental tail of a goal's
events.jsonl (GoalEventsTail), the compaction of a replay, the labels an action gets, and the gateway's relay: a line the service appends
reaches every page as a `sysop_events` message at once (inotify), a page that connects gets the goal's events so far, an event that changes
the snapshot brings the snapshot, and a slow page gets its events held and coalesced.

The real hc-client.mjs and createGateway() with an in-memory fake HerdrClient and fake event sockets; run and state folders in a mktemp.

Run: python3 tests/fast/test_sysop_live_web.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT, stage_herdr_web  # noqa: E402

WEB = os.path.join(ROOT, "container", "web", "herdr")

PRELUDE = r"""
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { EventEmitter } from 'node:events';
import { GoalEventsTail, compactEvents, sysopLiveTail } from './hc-client.mjs';

const goalsDir = path.join(process.env.XDG_STATE_HOME, 'swarmbox', 'sysop', 'goals');
let seq = 0;
const line = (type, fields = {}) => JSON.stringify({ seq: ++seq, t: Date.now() / 1000, type, ...fields }) + '\n';
function goal(gid) {
  const d = path.join(goalsDir, gid);
  fs.mkdirSync(d, { recursive: true });
  fs.writeFileSync(path.join(d, 'state.json'), JSON.stringify({ id: gid, source: 'web', text: 'oi', state: 'running', started: Date.now() / 1000 }));
  fs.writeFileSync(path.join(d, 'events.jsonl'), '');
  fs.mkdirSync(path.join(process.env.SB_RUN_DIR, 'sysop'), { recursive: true });
  fs.writeFileSync(path.join(process.env.SB_RUN_DIR, 'sysop', 'status.json'), JSON.stringify({ pid: process.pid, current: gid, queue: [] }));
  return path.join(d, 'events.jsonl');
}
"""


def run_node(test, js):
    """The harness in a scratch copy of the Web Studio modules, with a zero-dependency `ws` stub (offline CI has no npm packages)."""
    if not shutil.which("node"):
        test.skipTest("node is not installed")
    tmp = tempfile.mkdtemp(prefix="swarmbox-test-sysop-live.")
    test.addCleanup(shutil.rmtree, tmp, True)
    web = os.path.join(tmp, "web")
    ws = os.path.join(web, "node_modules", "ws")
    os.makedirs(ws)
    stage_herdr_web(web)
    with open(os.path.join(ws, "package.json"), "w") as f:
        json.dump({"name": "ws", "type": "module", "main": "index.js"}, f)
    with open(os.path.join(ws, "index.js"), "w") as f:
        f.write("import { EventEmitter } from 'node:events';\n"
                "export class WebSocketServer extends EventEmitter {\n"
                "  constructor() { super(); this.clients = new Set(); }\n"
                "  handleUpgrade() {}\n  close() {}\n}\n")
    with open(os.path.join(web, "run.mjs"), "w") as f:
        f.write(PRELUDE + js)
    env = {"PATH": os.environ.get("PATH", "/usr/local/bin:/usr/bin:/bin"), "HOME": tmp, "TEST_TMP": tmp,
           "SB_RUN_DIR": os.path.join(tmp, "run"), "XDG_STATE_HOME": os.path.join(tmp, "state"),
           "XDG_CONFIG_HOME": os.path.join(tmp, "config"), "XDG_DATA_HOME": os.path.join(tmp, "data"),
           "SWARMBOX_IMAGE_ADDONS_DIR": os.path.join(ROOT, "container", "addons")}
    p = subprocess.run(["node", "run.mjs"], cwd=web, capture_output=True, text=True, env=env, timeout=30)
    test.assertEqual(p.returncode, 0, p.stderr)


class Tail(unittest.TestCase):
    def test_new_lines_once_each_even_cut_in_the_middle_and_actions_get_labels(self):
        run_node(self, r"""
const f = goal('g1');
const t = new GoalEventsTail(f, 'g1');
assert.deepEqual(t.poll(), []);
fs.appendFileSync(f, line('state', { state: 'running' }) + line('action.start', { block: 'toolu_1', fn: 'run' }));
const half = line('action.args', { block: 'toolu_1', fn: 'run', args: { tab: 't1', command: 'pytest -q' } });
fs.appendFileSync(f, half.slice(0, 20));
let got = t.poll();
assert.deepEqual(got.map((e) => e.type), ['state', 'action.start'], 'half a line waits');
assert.ok(got[1].live.startsWith('run'), got[1].live);
fs.appendFileSync(f, half.slice(20) + 'not json\n' + line('say.delta', { block: 'toolu_2', text: 'olá' }));
got = t.poll();
assert.deepEqual(got.map((e) => e.type), ['action.args', 'say.delta']);
assert.equal(got[0].label, 'run: pytest -q', 'the same labels the snapshot turns use');
assert.ok(got[0].live.includes('t1'));
assert.deepEqual(t.poll(), []);
// a gateway that starts in the middle of a goal gets it all from the file
const t2 = new GoalEventsTail(f, 'g1');
t2.poll();
assert.equal(t2.events.length, 4);
""")

    def test_a_replay_merges_the_deltas_of_one_block_without_losing_text(self):
        run_node(self, r"""
const ev = [{ seq: 1, type: 'say.delta', block: 'a', text: 'Ol' }, { seq: 2, type: 'say.delta', block: 'a', text: 'á ' },
            { seq: 3, type: 'call', id: 'a', fn: 'say' }, { seq: 4, type: 'text.delta', block: 'b', text: 'x' },
            { seq: 5, type: 'text.delta', block: 'c', text: 'y' }, { seq: 6, type: 'text.delta', block: 'c', text: 'z' }];
assert.deepEqual(compactEvents(ev).map((e) => [e.seq, e.type, e.text]), [[2, 'say.delta', 'Olá '], [3, 'call', undefined],
  [4, 'text.delta', 'x'], [6, 'text.delta', 'yz']]);
""")

    def test_poll_compacts_deltas_incrementally_and_tail_read_handles_large_jsonl(self):
        run_node(self, r"""
import { readJsonlSafe } from './sysop-store.mjs';
const f = goal('g_compact');
const t = new GoalEventsTail(f, 'g_compact');
fs.appendFileSync(f, line('text.delta', { block: 'm1', text: 'Hel' }) + line('text.delta', { block: 'm1', text: 'lo ' }));
let fresh = t.poll();
assert.equal(fresh.length, 2, 'live stream still gets raw deltas');
assert.equal(t.events.length, 1, 'stored events are compacted incrementally');
assert.equal(t.events[0].text, 'Hello ');
fs.appendFileSync(f, line('text.delta', { block: 'm1', text: 'world' }));
fresh = t.poll();
assert.equal(fresh.length, 1);
assert.equal(t.events.length, 1, 'subsequent poll merges into the existing delta');
assert.equal(t.events[0].text, 'Hello world');

// Large (>256 KB) JSONL file: chunked backward tail-read returns exact last N records and invalidates on append.
const big = path.join(process.env.TEST_TMP, 'big.jsonl');
const pad = 'x'.repeat(300);
const lines = [];
for (let i = 1; i <= 1000; i++) lines.push(JSON.stringify({ idx: i, pad }));
fs.writeFileSync(big, lines.join('\n') + '\n');
assert.ok(fs.statSync(big).size > 256 * 1024);
const tail10 = readJsonlSafe(big, 10);
assert.deepEqual(tail10.map((r) => r.idx), [991, 992, 993, 994, 995, 996, 997, 998, 999, 1000]);
fs.appendFileSync(big, JSON.stringify({ idx: 1001, pad }) + '\n');
const tail5 = readJsonlSafe(big, 5);
assert.deepEqual(tail5.map((r) => r.idx), [997, 998, 999, 1000, 1001]);
""")


class PageReducer(unittest.TestCase):
    """public/sysoplive.js: what the panel draws of the running goal from its events"""

    def test_a_goal_as_the_panel_sees_it_and_the_paced_reveal(self):
        if not shutil.which("node"):
            self.skipTest("node is not installed")
        js = r"""
const assert = require('node:assert/strict');
const fs = require('fs'), vm = require('vm');
const ctx = { module: { exports: {} } };
vm.runInNewContext(fs.readFileSync(%s, 'utf8'), ctx);     // as public/tabrefs.js is tested: the file as the page loads it
const R = ctx.module.exports;
const plain = (x) => JSON.parse(JSON.stringify(x));      // objects of the vm's realm, compared by value
const L = { ...R, parts: (g, f) => plain(R.parts(g, f)) };
const g = L.goal();
let n = 0;
const ev = (type, f = {}) => L.apply(g, { seq: ++n, type, ...f });
ev('thinking', { block: 'm1.0', state: 'started' });
assert.equal(L.line(g, 'x'), 'Thinking…');
ev('action.start', { block: 'tA', fn: 'say' });
ev('say.delta', { block: 'tA', text: 'Olhando ' });
ev('say.delta', { block: 'tA', text: 'as abas' });
let p = L.parts(g);
assert.deepEqual(p.notes, [{ kind: 'say', text: '', streaming: true, at: 2 }], 'nothing is revealed before a frame');
assert.equal(p.line, 'Writing a note…');
let frames = 0;
while (L.pace(g, false).more) frames++;
assert.ok(frames >= 1 && frames < 10, 'a short burst is revealed in a few frames: ' + frames);
assert.deepEqual(L.parts(g).notes, [{ kind: 'say', text: 'Olhando as abas', streaming: true, at: 2 }], 'still streaming: the say has not run');
ev('call', { id: 'tA', fn: 'say', args: {} });
ev('say', { text: 'Olhando as abas' });
ev('call.end', { id: 'tA', fn: 'say', ok: true });
assert.deepEqual(L.parts(g).notes, [{ kind: 'say', text: 'Olhando as abas', streaming: false, at: 2 }]);
assert.equal(L.parts(g).line, 'Olhando as abas', 'a say is the live line, not a paragraph');
ev('action.start', { block: 'tB', fn: 'run', live: 'run · ' });
assert.equal(L.parts(g).line, 'Olhando as abas', 'it holds the line while the step after it runs');
ev('action.args', { block: 'tB', fn: 'run', args: { tab: 't1', command: 'make' }, label: 'run: make', live: 'run → t1' });
ev('call', { id: 'tB', fn: 'run', args: {}, label: 'run: make', live: 'run → t1' });
ev('approval', { id: 'tB', state: 'waiting' });
assert.equal(L.parts(g).line, 'Waiting for you · run → t1');
assert.deepEqual(L.parts(g).acts, [{ ok: true, state: 'waiting', label: 'run: make', fn: 'run', outcome: '', summary: '', act: null, at: 8 }]);
ev('approval', { id: 'tB', state: 'denied' });
ev('call.end', { id: 'tB', fn: 'run', ok: false, outcome: 'failed', summary: 'error: refused by the user. Nothing was typed.' });
assert.deepEqual(L.parts(g).acts.map((a) => [a.ok, a.state, a.outcome, a.summary]), [[false, 'refused', 'failed', 'error: refused by the user. Nothing was typed.']],
  'a refused action stays refused, and keeps why');
ev('call', { id: 'tW', fn: 'wait', act: { fn: 'wait', args: { until: 'NEVER', seconds: 5 } } });
ev('call.end', { id: 'tW', fn: 'wait', ok: true, outcome: 'timeout', summary: 'timeout: the text did not appear in 5 s. ' + 's'.repeat(400) });
const w = L.parts(g).acts[1];
assert.deepEqual([w.ok, w.state, w.outcome, w.summary.length, w.act.args.seconds], [true, 'timeout', 'timeout', 200, 5],
  'a wait that timed out is neither ok nor failed, its result cut as calls.jsonl keeps it (it never rewrites when the goal ends)');
ev('call', { id: 'tO', fn: 'box_state' });
ev('call.end', { id: 'tO', fn: 'box_state', ok: false });
assert.equal(L.parts(g).acts[2].outcome, 'failed', 'an older server sends only ok');
assert.equal(L.line(g, 'x'), 'Thinking…', 'the say gave the line back once the step after it ended');
assert.equal(L.line(g, 'run → t1'), 'Thinking…', 'after a call ended, the model is at work: not the old label of the snapshot');
ev('text.delta', { block: 'm2.0', text: 'Vou **ler** `t1`.\nDepois o resto.' });
assert.equal(L.line(g, 'x'), 'Writing…');
ev('text', { block: 'm2.0', text: 'Vou **ler** `t1`.\nDepois o resto.' });
assert.equal(L.line(g, 'x'), 'Vou ler t1.', 'the free text between steps is the live line too: its first line, without marks');
ev('action.start', { block: 'tC', fn: 'done' });
ev('reply.delta', { block: 'tC', text: 'x'.repeat(1000) });
frames = 0;
while (L.pace(g, false).more) frames++;
assert.ok(frames >= 8 && frames <= 40, 'a 1 KB burst takes a few hundred ms at 60 fps, not one frame: ' + frames);
ev('call', { id: 'tC', fn: 'done' });
ev('done', { summary: 'x'.repeat(1000) });
ev('text.delta', { block: 'm9.0', text: 'extra turn after done' });
L.pace(g, true);
assert.equal(L.parts(g).reply.text, 'x'.repeat(1000), 'the summary of done wins over the extra turn');
assert.equal(L.line(g, 'box_state · system'), 'Finishing…', 'after done the line says the goal is finishing, not an old action');
assert.equal(L.apply(g, { seq: 3, type: 'say', text: 'old' }), false, 'an event at or below the last seq is ignored');
""" % json.dumps(os.path.join(WEB, "public", "sysoplive.js"))
        p = subprocess.run(["node", "-e", js], capture_output=True, text=True, timeout=30)
        self.assertEqual(p.returncode, 0, p.stderr)
        with open(os.path.join(WEB, "public", "index.html")) as f:
            html = f.read()
        self.assertLess(html.index('src="/sysoplive.js"'), html.index('src="/app.js"'), "the reducer loads before the page that uses it")

    def test_shown_text_only_grows_and_nothing_after_done_is_shown(self):
        if not shutil.which("node"):
            self.skipTest("node is not installed")
        js = r"""
const assert = require('node:assert/strict');
const fs = require('fs'), vm = require('vm');
const ctx = { module: { exports: {} } };
vm.runInNewContext(fs.readFileSync(%s, 'utf8'), ctx);
const L = ctx.module.exports;
const plain = (x) => JSON.parse(JSON.stringify(x));
// what the turn shows: the reply, and each note of the fold (by where it began); after every event and every frame, each only gains
// text at its end (a note leaves the fold only when the finished reply repeats it)
function play(events) {
  const g = L.goal();
  let seen = {};
  events.forEach((e, i) => {
    L.apply(g, { seq: i + 1, ...e });
    do {
      const p = plain(L.parts(g));
      const now = Object.fromEntries([...p.notes.map((x) => [x.at, x.text]), ...(p.reply ? [['reply', p.reply.text]] : [])]);
      Object.entries(seen).forEach(([k, t]) => assert.ok(now[k] === undefined ? k !== 'reply' && L.repeats(p.reply && !p.reply.streaming ? p.reply.text : '', t)
        : now[k].startsWith(t), `after ${e.type} #${i}: ${JSON.stringify(seen)} -> ${JSON.stringify(now)}`));
      // nor does a Markdown mark show by itself, to vanish when it closes
      Object.values(now).forEach((t) => assert.ok(!/`/.test(t.replace(/`[^`]*`/g, '')) && !/\*\*/.test(t.replace(/\*\*[^*]*\*\*/g, '')), `an open mark: ${t}`));
      seen = now;
    } while (L.pace(g, false).more);
  });
  return plain(L.parts(g));
}
const delta = (type, block, text) => text.match(/.{1,4}/gs).map((t) => ({ type, block, text: t }));
// free text, then a done with another summary (whose authoritative text differs too), then the CLI's extra turn restating it
let p = play([...delta('text.delta', 'm1', 'Vou olhar `alpha` e **beta**.'), { type: 'action.start', block: 'd', fn: 'done' },
  ...delta('reply.delta', 'd', 'Tudo verde.'), { type: 'call', id: 'd', fn: 'done' }, { type: 'done', summary: 'Outra coisa.' },
  ...delta('text.delta', 'm2', 'Resumo: tudo verde.')]);
assert.deepEqual(p.notes, [{ kind: 'text', text: 'Vou olhar `alpha` e **beta**.', streaming: false, at: 1 }], 'the free text is a note of the fold');
assert.deepEqual(p.reply, { text: 'Tudo verde.', streaming: false }, 'the summary is the reply; the text after done is not shown');
// a say, free text, then a done whose summary says the say again: the reply is the only paragraph, and the fold keeps what it adds
const said = [{ type: 'action.start', block: 's', fn: 'say' }, ...delta('say.delta', 's', 'Merged g07, checks green'),
  { type: 'call', id: 's', fn: 'say' }, { type: 'say', text: 'Merged g07, checks green' }, { type: 'call.end', id: 's', ok: true },
  ...delta('text.delta', 'm3', 'Now the tests of g09.'), { type: 'action.start', block: 'd', fn: 'done' },
  ...delta('reply.delta', 'd', 'Merged g07: checks green.')];
p = play(said);
assert.deepEqual([p.notes.map((n) => n.kind), p.reply.streaming], [['say', 'text'], true], 'while done streams, the notes are in the fold');
p = play([...said, { type: 'call', id: 'd', fn: 'done' }, { type: 'done', summary: 'Merged g07: checks green.' }]);
assert.deepEqual([p.notes.map((n) => n.text), p.reply], [['Now the tests of g09.'], { text: 'Merged g07: checks green.', streaming: false }],
  'the say the reply repeats leaves the fold; the reply says it once');
""" % json.dumps(os.path.join(WEB, "public", "sysoplive.js"))
        p = subprocess.run(["node", "-e", js], capture_output=True, text=True, timeout=30)
        self.assertEqual(p.returncode, 0, p.stderr)


class Gateway(unittest.TestCase):
    def test_appended_events_reach_every_page_at_once_and_a_new_page_gets_the_goal_so_far(self):
        run_node(self, r"""
import { createGateway } from './server.mjs';
class FakeHc extends EventEmitter {
  constructor() { super(); this.proc = {}; }
  listSnapshot() { return []; }
  async call() { return { terminals: [] }; }
  close() {}
}
class FakeWs extends EventEmitter {
  constructor() { super(); this.readyState = 1; this.sent = []; this.bufferedAmount = 0; }
  send(raw) { this.sent.push(JSON.parse(raw)); }
  ping() {}
  close() { this.readyState = 3; }
}
const f = goal('g7');
fs.appendFileSync(f, line('state', { state: 'running' }));
// no fallback timer and no 600 ms snapshot timer in this test: inotify and the events must do it all
const gw = createGateway({ hc: new FakeHc(), liveFallbackMs: 60000, sysopPollMs: 60000 });
const a = new FakeWs();
gw.wss.emit('connection', a, {}, new URL('http://127.0.0.1:7681/ws/events?clientId=a'));
const live = (ws) => ws.sent.filter((m) => m.type === 'sysop_events');
const until = async (ok, what) => { for (let i = 0; i < 300 && !ok(); i++) await new Promise((r) => setTimeout(r, 10)); assert.ok(ok(), what); };
try {
  assert.equal(live(a)[0].replay, true, 'a page that connects gets the events so far');
  assert.deepEqual(live(a)[0].events.map((e) => e.type), ['state']);
  const t0 = Date.now();
  fs.appendFileSync(f, line('say.delta', { block: 'toolu_1', text: 'Tu' }) + line('say.delta', { block: 'toolu_1', text: 'do' }));
  await until(() => live(a).some((m) => !m.replay && m.events.some((e) => e.text === 'do')), 'inotify woke the pump');
  assert.ok(Date.now() - t0 < 1500, 'well before any fallback timer');
  const snaps = () => a.sent.filter((m) => m.type === 'sysop').length;
  const before = snaps();
  // the MCP server writes say.jsonl as it emits `say`: the snapshot's notes change, and the event brings that snapshot at once
  fs.writeFileSync(path.join(path.dirname(f), 'say.jsonl'), JSON.stringify({ t: Date.now() / 1000, text: 'Tudo' }) + '\n');
  fs.appendFileSync(f, line('call', { id: 'toolu_1', fn: 'say', args: { text: 'Tudo' } }) + line('say', { text: 'Tudo' }));
  await until(() => snaps() > before, 'a say brings the snapshot (the 600 ms timer is not waited for)');
  const snap = a.sent.filter((m) => m.type === 'sysop').at(-1);
  assert.deepEqual(snap.sysop.turns.at(-1).notes, ['Tudo']);
  // a second page now gets one compacted replay
  const b = new FakeWs();
  gw.wss.emit('connection', b, {}, new URL('http://127.0.0.1:7681/ws/events?clientId=b'));
  const r = live(b).find((m) => m.replay);
  assert.deepEqual(r.events.map((e) => e.type), ['state', 'say.delta', 'call', 'say']);
  assert.equal(r.events[1].text, 'Tudo');
  // a slow page: its events are held and come coalesced once its buffer drains
  a.bufferedAmount = 5 << 20;
  const n = live(a).length;
  fs.appendFileSync(f, line('text.delta', { block: 'm1.0', text: 'a' }));
  await until(() => live(b).some((m) => m.events.some((e) => e.text === 'a')), 'the fast page is not held back');
  fs.appendFileSync(f, line('text.delta', { block: 'm1.0', text: 'b' }));
  await until(() => live(b).some((m) => m.events.some((e) => e.text === 'b')), 'the fast page gets the next one');
  assert.equal(live(a).length, n, 'nothing is sent to a page whose buffer is full');
  a.bufferedAmount = 0;
  await until(() => live(a).length > n, 'the held events go once the buffer drains');
  const held = live(a).slice(n).flatMap((m) => m.events).filter((e) => e.type === 'text.delta');
  assert.deepEqual(held.map((e) => e.text), ['ab'], 'coalesced into one delta');
  const seqs = live(a).filter((m) => !m.replay).flatMap((m) => m.events).map((e) => e.seq);
  assert.deepEqual(seqs, [...seqs].sort((x, y) => x - y));
} finally {
  gw.shutdown();
}
""")

    def test_idle_goal_releases_live_tail_and_close_clears_pending_retry(self):
        run_node(self, r"""
import { createGateway } from './server.mjs';
class FakeHc extends EventEmitter {
  constructor() { super(); this.proc = {}; }
  listSnapshot() { return []; }
  async call() { return { terminals: [] }; }
  close() {}
}
class FakeWs extends EventEmitter {
  constructor() { super(); this.readyState = 1; this.sent = []; this.bufferedAmount = 0; }
  send(raw) { this.sent.push(JSON.parse(raw)); }
  ping() {}
  close() { this.readyState = 3; }
}
const f = goal('g_idle');
fs.appendFileSync(f, line('state', { state: 'running' }));
const gw = createGateway({ hc: new FakeHc(), liveFallbackMs: 40, sysopPollMs: 60000 });
const ws = new FakeWs();
gw.wss.emit('connection', ws, {}, new URL('http://127.0.0.1:7681/ws/events?clientId=idle'));
const until = async (ok, what) => { for (let i = 0; i < 200 && !ok(); i++) await new Promise((r) => setTimeout(r, 10)); assert.ok(ok(), what); };
try {
  assert.ok(sysopLiveTail(), 'live tail exists while goal runs');
  // Simulate slow client so _liveRetry and _livePending are populated, then close socket.
  const slow = new FakeWs();
  slow.bufferedAmount = 5 << 20;
  gw.wss.emit('connection', slow, {}, new URL('http://127.0.0.1:7681/ws/events?clientId=slow'));
  fs.appendFileSync(f, line('text.delta', { block: 'm1', text: 'hi' }));
  await until(() => slow._liveRetry && slow._livePending, 'slow client queued pending events');
  slow.emit('close');
  assert.equal(slow._liveRetry, null, 'close clears _liveRetry timer');
  assert.equal(slow._livePending, null, 'close clears _livePending array');

  // Goal finishes: final event is delivered, then trailing idle poll releases liveTail.
  fs.appendFileSync(f, line('done', { summary: 'all set' }));
  fs.writeFileSync(path.join(process.env.SB_RUN_DIR, 'sysop', 'status.json'), JSON.stringify({ pid: process.pid, current: '', queue: [] }));
  await until(() => ws.sent.some((m) => m.type === 'sysop_events' && m.events.some((e) => e.type === 'done')), 'final done event delivered');
  await until(() => sysopLiveTail() === null, 'liveTail released after idle trailing poll');
} finally {
  gw.shutdown();
}
""")


if __name__ == "__main__":
    unittest.main()
