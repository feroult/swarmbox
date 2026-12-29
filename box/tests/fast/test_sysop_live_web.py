"""Fast tests of a turn being written, from the gateway to the page (docs/bots.md): the gateway's relay (each piece reaches every page at once,
a page that connects gets the turn so far, a change of the bot brings the snapshot, a slow page gets its pieces held and joined), and what the
page draws of them (public/sysoplive.js).

The real createGateway() with an in-memory fake HerdrClient, fake event sockets and a fake link to the bots; everything in a mktemp.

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
import { EventEmitter } from 'node:events';
import { createGateway } from './server.mjs';
import { botsOf, joined } from './bots-link.mjs';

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
// the link to the bots (bots-link.mjs), told by the test what the service says
const bots = { ...botsOf({}), start() {}, watched: false, watch(on) { this.watched = on; }, notes: [], written: [],
  panel() { return { ...botsOf({}).panel([]), up: true, notes: this.notes }; },
  begun() { return this.written.length ? [{ turn: 'g7', events: this.written }] : []; },
  writes(...events) { const mine = events.map((e) => ({ seq: (this.seq = (this.seq || 0) + 1), ...e })); this.written = joined([...this.written, ...mine]); this.live({ turn: 'g7', events: mine, whole: false }); } };
const gw = createGateway({ hc: new FakeHc(), bots, sysopPollMs: 60000 });   // the timer of the snapshot is not waited for
const page = (id) => { const ws = new FakeWs(); gw.wss.emit('connection', ws, {}, new URL(`http://127.0.0.1:7681/ws/events?clientId=${id}`)); return ws; };
const live = (ws) => ws.sent.filter((m) => m.type === 'sysop_events');
const until = async (ok, what) => { for (let i = 0; i < 300 && !ok(); i++) await new Promise((r) => setTimeout(r, 10)); assert.ok(ok(), what); };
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
    def test_a_turn_being_written_reaches_every_page_at_once_and_a_new_page_gets_it_so_far(self):
        run_node(self, r"""
bots.written = [{ seq: 0, type: 'state', state: 'running' }];
const a = page('a');
try {
  assert.deepEqual([live(a).length, live(a)[0].gid, live(a)[0].replay, live(a)[0].events.map((e) => e.type)], [1, 'g7', true, ['state']], 'a page that connects gets the turn so far');
  bots.writes({ type: 'say.delta', block: 't1', text: 'Tu' });
  bots.writes({ type: 'say.delta', block: 't1', text: 'do' });
  assert.deepEqual(live(a).slice(1).map((m) => [m.replay, m.events[0].text]), [[undefined, 'Tu'], [undefined, 'do']], 'at once, each piece');
  const b = page('b');
  assert.deepEqual(live(b).map((m) => m.events.map((e) => e.text)), [[undefined, 'Tudo']], 'one replay, joined');
  // a change of the view brings one snapshot for a burst of them, and none when nothing in it changed
  const snaps = () => a.sent.filter((m) => m.type === 'sysop').length;
  const before = snaps();
  bots.notes = [{ name: 'n', preview: 'x', at: 1 }];
  bots.changed(); bots.changed(); bots.changed();
  await until(() => snaps() > before, 'the snapshot comes');
  assert.deepEqual(a.sent.filter((m) => m.type === 'sysop').at(-1).sysop.notes, bots.notes);
  bots.changed();
  await new Promise((r) => setTimeout(r, 80));
  assert.equal(snaps(), before + 1);
  // a slow page: its pieces are held and come joined once its buffer drains; the others do not wait for it
  a.bufferedAmount = 5 << 20;
  const n = live(a).length;
  bots.writes({ type: 'text.delta', block: 'm1', text: 'a' });
  bots.writes({ type: 'text.delta', block: 'm1', text: 'b' });
  assert.deepEqual([live(a).length, live(b).slice(-2).map((m) => m.events[0].text)], [n, ['a', 'b']]);
  a.bufferedAmount = 0;
  await until(() => live(a).length > n, 'what was held goes once the buffer drains');
  assert.deepEqual(live(a).slice(n).flatMap((m) => m.events).map((e) => e.text), ['ab']);
} finally {
  gw.shutdown();
}
""")

    def test_the_bot_is_told_that_somebody_watches_only_while_a_page_is_open_and_a_closed_page_leaves_nothing_behind(self):
        run_node(self, r"""
assert.equal(bots.watched, false);
const [a, slow] = [page('a'), page('slow')];
try {
  assert.equal(bots.watched, true);
  slow.bufferedAmount = 5 << 20;
  bots.writes({ type: 'text.delta', block: 'm1', text: 'hi' });
  assert.ok(slow._drain && slow._held);
  slow.emit('close');
  assert.deepEqual([slow._drain, slow._held, bots.watched], [null, null, true]);
  a.emit('close');
  assert.equal(bots.watched, false);
} finally {
  gw.shutdown();
}
""")


if __name__ == "__main__":
    unittest.main()
