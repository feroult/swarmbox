"""Fast tests for the Web Studio's PTY bridge (container/web/herdr/pty-bridge.mjs) on its own: a socket that closes while its attach
is in flight leaves no ghost client or owner, input sent during the attach is replayed, a slow socket stops crediting hc, and a
terminal's tracked modes go with it.

Zero real `hc` daemon, zero network: a fake hc and fake sockets, driven from Node, with the bridge's timers shortened.
Run: python3 tests/fast/test_pty_bridge.py
"""
import os
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

BRIDGE = os.path.join(ROOT, "container", "web", "herdr", "pty-bridge.mjs")

HARNESS = r"""
import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
// the bridge's hydration, resize and drain timers, shortened (never a real wait of their length)
const realSetTimeout = globalThis.setTimeout;
const realSetInterval = globalThis.setInterval;
globalThis.setTimeout = (fn, ms, ...a) => realSetTimeout(fn, Math.min(Number(ms) || 0, 2), ...a);
globalThis.setInterval = (fn, ms, ...a) => realSetInterval(fn, Math.min(Number(ms) || 0, 2), ...a);
const { createPtyBridge, WS_HIGH_WATER_BYTES } = await import(process.env.PTY_BRIDGE_MODULE);
const mode = process.argv.at(-1);
const tick = (n = 10) => new Promise((r) => realSetTimeout(r, n));

class FakeWs extends EventEmitter {
  constructor() { super(); this.readyState = 1; this.sent = []; this.bufferedAmount = 0; }
  send(d) { this.sent.push(d); }
  close() { if (this.readyState === 3) return; this.readyState = 3; this.emit('close'); }
  json() { return this.sent.filter((d) => typeof d === 'string').map((d) => JSON.parse(d)); }
}
const terminals = new Map([['t1', { address: 't1', name: 'shell', state: 'live', cols: 100, rows: 30 }]]);
const attaches = [];
// each attach waits until the test lets it go (go()), so the test can act while it is in flight
const hc = {
  terminals,
  attach(termId, cols, rows, handlers, history) {
    return new Promise((resolve, reject) => {
      const s = { termId, handlers, history, writes: [], resizes: [], closed: false, paused: 0, resumed: 0,
        write(b) { s.writes.push(Buffer.from(b).toString()); }, resize(c, r) { s.resizes.push([c, r]); }, focus() {},
        close() { s.closed = true; }, pause() { s.paused++; }, resume() { s.resumed++; } };
      attaches.push({ s, go: () => (terminals.has(termId) ? resolve(s) : reject(new Error('no such terminal'))) });
    });
  },
};
const bridge = createPtyBridge({ hc, eventClients: new Set(), writeActiveTab() {} });
const open = (q, term = 't1') => {
  const ws = new FakeWs();
  const done = bridge.handlePtyConnection(ws, new URL(`http://x/ws/pty/${term}?${q}`));
  return { ws, done, a: attaches.at(-1) };
};
const msg = (ws, m) => ws.emit('message', Buffer.from(JSON.stringify(m)), false);

if (mode === 'ghost') {
  // A opens the terminal (it owns the PTY) and closes while hc.attach is still in flight
  const A = open('cols=120&rows=40&clientId=a');
  A.ws.close();
  // B can resize at once: A left no owner behind
  const B = open('cols=90&rows=25&clientId=b&focused=0&reconnect=1');
  B.a.go();
  await B.done;
  await tick(); // hydrated
  msg(B.ws, { type: 'resize', cols: 150, rows: 45, seq: 7 });
  await tick(); // the resize mask let go
  const r = B.ws.json().filter((m) => m.type === 'resized').at(-1);
  assert.ok(r && r.owner === true, JSON.stringify(B.ws.json()));
  assert.deepEqual(B.a.s.resizes.at(-1), [150, 45]);
  // A's stream, when it arrives, is closed at once
  A.a.go();
  await A.done;
  assert.equal(A.a.s.closed, true, 'the stream of a socket that closed during its attach leaked');
} else if (mode === 'queue') {
  // keystrokes sent during the attach are replayed in order after it; past the page's cap of 64 the rest is refused, said once
  const C = open('cols=100&rows=30&clientId=c');
  msg(C.ws, { type: 'input', data: 'l' });
  C.ws.emit('message', Buffer.from('s'), true);
  for (let i = 0; i < 70; i++) msg(C.ws, { type: 'input', data: '.' });
  const refused = C.ws.json().filter((m) => m.type === 'error');
  assert.equal(refused.length, 1, JSON.stringify(refused));
  // the page's ping is answered at once, also while attaching, and never typed into the terminal
  msg(C.ws, { type: 'ping' });
  assert.equal(C.ws.sent.at(-1), '{"type":"pong"}');
  C.a.go();
  await C.done;
  assert.equal(C.a.s.writes.join(''), 'ls' + '.'.repeat(62));
} else if (mode === 'pressure') {
  // a slow socket (a phone on a poor link) stops crediting hc for its stream until it drains below half; a fast one is not slowed
  const slow = open('cols=100&rows=30&clientId=s');
  slow.a.go();
  await slow.done;
  const fast = open('cols=100&rows=30&clientId=f&focused=0&reconnect=1');
  fast.a.go();
  await fast.done;
  await tick(); // both hydrated
  slow.ws.bufferedAmount = WS_HIGH_WATER_BYTES + 1;
  slow.a.s.handlers.onData(Buffer.from('lots of output\r\n'));
  fast.a.s.handlers.onData(Buffer.from('lots of output\r\n'));
  assert.equal(slow.a.s.paused, 1);
  assert.equal(fast.a.s.paused, 0);
  slow.a.s.handlers.onData(Buffer.from('more\r\n'));
  assert.equal(slow.a.s.paused, 1, 'paused once while over the mark');
  slow.ws.bufferedAmount = WS_HIGH_WATER_BYTES / 2 + 1;
  await tick();
  assert.equal(slow.a.s.resumed, 0, 'resumed above half the mark');
  slow.ws.bufferedAmount = 0;
  await tick();
  assert.equal(slow.a.s.resumed, 1);
  slow.ws.close();
  fast.ws.close();
} else if (mode === 'modes') {
  // the modes a terminal's program set are tracked while it lives, and dropped when it is gone and nobody here is attached
  const D = open('cols=100&rows=30&clientId=d');
  D.a.go();
  await D.done;
  D.a.s.handlers.onData(Buffer.from('\x1b[?1049h'));
  assert.equal(bridge.termModeCount(), 1);
  terminals.delete('t1');
  bridge.onSizeEvent({ type: 'removed', terminal: 't1' });
  assert.equal(bridge.termModeCount(), 1, 'dropped while a socket is still attached');
  D.ws.close();
  assert.equal(bridge.termModeCount(), 0);
  // an attach to a terminal that is not there leaves nothing either
  const E = open('cols=100&rows=30&clientId=e', 'gone');
  E.a.go();
  await E.done;
  assert.equal(bridge.termModeCount(), 0);
} else if (mode === 'history') {
  // the attach asks herdr-core for the page's scrollback setting, not hc-client's 500 lines: a reconnect (a phone waking, a
  // reload) resets the page's terminal and refills it from this replay alone
  const asked = (q) => {
    const X = open(`cols=100&rows=30&clientId=h${attaches.length}${q}`);
    X.ws.close();
    return X.a.s.history;
  };
  assert.equal(asked('&history=6000'), 6000);
  assert.equal(asked(''), 3000, 'a page that names no setting gets the default one');
  assert.equal(asked('&history=999999'), 10000, 'at most the largest setting');
  assert.equal(asked('&history=-5'), 0);
  assert.equal(asked('&history=junk'), 3000);
} else if (mode === 'replies') {
  // every page attached to a terminal answers its program's queries: an answer from a page that does not own the PTY is not typing
  const named = [];
  const b = createPtyBridge({ hc, eventClients: new Set(), writeActiveTab(a, how) { named.push([a, how.by, how.reason]); } });
  const join = async (q) => {
    const ws = new FakeWs();
    const done = b.handlePtyConnection(ws, new URL(`http://x/ws/pty/t1?cols=100&rows=30&${q}`));
    attaches.at(-1).go();
    await done;
    return ws;
  };
  const owner = await join('clientId=busy');
  const idle = await join('clientId=idle&focused=0');
  named.length = 0;
  const replies = ['\x1b[?1;2c', '\x1b[>0;276;0c', '\x1b[0n', '\x1b[4;7R', '\x1b[?4;7R', '\x1b[?2026;2$y', '\x1b[4;1$y', '\x1b[?1u', '\x1b[8;30;100t',
    '\x1b]11;rgb:1e1e/1e1e/2e2e\x1b\\', '\x1b]4;1;rgb:ff/00/00\x07', '\x1bP1$r0m\x1b\\', '\x1bP>|xterm.js\x1b\\', '\x1b[?2026;2$y\x1b[>0;276;0c'];
  for (const data of replies) {
    msg(idle, { type: 'input', data });
    idle.emit('message', Buffer.from(data), true);
    assert.deepEqual(named, [], JSON.stringify(data));
  }
  // keys are typing: a letter, an arrow, Shift+Enter of the kitty keyboard
  for (const data of ['a', '\x1b[A', '\x1b[13;2u']) {
    msg(owner, { type: 'focus', focused: true, claim: true });
    named.length = 0;
    msg(idle, { type: 'input', data });
    assert.deepEqual(named, [['t1', 'idle', 'input']], JSON.stringify(data));
  }
} else if (mode.startsWith('herdr-')) {
  // herdr-core's sizing of a PTY, as measured with hc 0.1.21: an attach, a resize frame, focus(true) and ANY write on a stream that
  // is not focus(false) (a mouse or focus report, a query's reply) apply that stream's size; closing a stream applies a remaining one's
  const pty = { cols: 200, rows: 120, winches: [] };
  const streams = [];
  const apply = (s) => {
    if (s.cols === pty.cols && s.rows === pty.rows) return;
    pty.cols = s.cols; pty.rows = s.rows; pty.winches.push(`${s.cols}x${s.rows}`);
  };
  const pend = [];
  const model = {
    terminals: new Map([['t8', { address: 't8', state: 'live', cols: 200, rows: 120 }], ['t9', { address: 't9', state: 'live', cols: 200, rows: 120 }]]),
    attach(termId, cols, rows, handlers) {
      return new Promise((resolve) => {
        const s = { termId, cols, rows, focused: true, handlers,
          write() { if (s.focused) apply(s); }, resize(c, r) { s.cols = c; s.rows = r; apply(s); }, focus(f) { s.focused = f; if (f) apply(s); },
          close() { streams.splice(streams.indexOf(s), 1); const rest = streams.filter((x) => x.termId === 't9').at(-1); if (rest && termId === 't9') apply(rest); },
          pause() {}, resume() {} };
        pend.push(() => { streams.push(s); if (termId === 't9') apply(s); resolve(s); });
      });
    },
  };
  const b = createPtyBridge({ hc: model, eventClients: new Set(), writeActiveTab() {} });
  const open = async (q, term = 't9', land = true) => {
    const ws = new FakeWs();
    const done = b.handlePtyConnection(ws, new URL(`http://x/ws/pty/${term}?${q}`));
    const go = pend.at(-1);
    if (land) { go(); await done; await tick(); }
    return { ws, done, go };
  };
  const aligned = () => streams.filter((s) => s.termId === 't9').every((s) => s.cols === pty.cols && s.rows === pty.rows);
  if (mode === 'herdr-stale') {
    // The live box's case: a second window (W) sees the new tab as a background pane before the active device (M) claims it, so W's
    // stream joins at the PTY's first size (200x120); M then claims 127x28. W's page reports the mouse, focus and a query's reply:
    // the PTY keeps M's size (it flipped to 200x120 and back at each report, and the program redrew each time)
    await open('cols=90&rows=30&clientId=m', 't8');
    const W = await open('cols=236&rows=32&clientId=w&focused=0');
    assert.deepEqual(pty.winches, []);
    await open('cols=127&rows=28&clientId=m&focused=0');
    assert.deepEqual(pty.winches, ['127x28']);
    W.ws.emit('message', Buffer.from('\x1b[<35;5;5M'), true);
    msg(W.ws, { type: 'input', data: '\x1b[I' });
    msg(W.ws, { type: 'input', data: '\x1b[?62;22c' });
    msg(W.ws, { type: 'focus', focused: true, cols: 236, rows: 32 });
    assert.deepEqual(pty.winches, ['127x28'], 'a window that does not own the PTY resized it');
    assert.ok(aligned());
    // W types: now it owns the PTY, at its own size
    msg(W.ws, { type: 'input', data: 'x' });
    assert.deepEqual(pty.winches, ['127x28', '236x32']);
  } else if (mode === 'herdr-handoff') {
    // the owner goes: the PTY takes the size of the window that shows the tab and was active last, which is told it owns it; a
    // background pane never takes it
    const D = await open('cols=120&rows=40&clientId=d');
    const P = await open('cols=60&rows=20&clientId=p');
    await open('cols=200&rows=50&clientId=b&focused=0');
    assert.deepEqual(pty.winches, ['120x40', '60x20']);
    assert.ok(aligned());
    P.ws.close();
    await tick();
    assert.deepEqual(pty.winches, ['120x40', '60x20', '120x40']);
    assert.ok(aligned());
    const last = D.ws.json().filter((m) => m.type === 'resized').at(-1);
    assert.ok(last && last.owner === true && last.cols === 120, JSON.stringify(D.ws.json()));
    // the owner goes and only a background pane is left: nothing moves
    D.ws.close();
    await tick();
    assert.deepEqual(pty.winches, ['120x40', '60x20', '120x40']);
  } else if (mode === 'herdr-inflight') {
    // a window's attach is in flight while another one claims the PTY: when it lands (and gives the PTY the size it asked), the
    // PTY goes back to the owner's size, and stays there
    await open('cols=90&rows=30&clientId=m', 't8');
    const W = await open('cols=236&rows=32&clientId=w&focused=0', 't9', false);
    await open('cols=127&rows=28&clientId=m&focused=0');
    W.go();
    await W.done;
    await tick();
    assert.deepEqual([pty.cols, pty.rows], [127, 28]);
    assert.ok(aligned());
    W.ws.emit('message', Buffer.from('\x1b[<35;5;5M'), true);
    assert.deepEqual([pty.cols, pty.rows], [127, 28]);
  }
}
console.log('ok');
"""


class PtyBridgeTest(unittest.TestCase):
    def setUp(self):
        if not shutil.which("node"):
            self.skipTest("node is not installed")

    def run_case(self, mode):
        env = dict(os.environ, PTY_BRIDGE_MODULE=BRIDGE)
        p = subprocess.run(["node", "--input-type=module", "-e", HARNESS, "--", mode],
                           capture_output=True, text=True, env=env, timeout=30)
        self.assertEqual((p.returncode, p.stdout.strip()), (0, "ok"), p.stdout + p.stderr)

    def test_a_socket_closed_during_its_attach_leaves_no_ghost_owner(self):
        self.run_case("ghost")

    def test_input_sent_during_the_attach_is_replayed_or_refused(self):
        self.run_case("queue")

    def test_a_slow_socket_stops_crediting_hc_until_it_drains(self):
        self.run_case("pressure")

    def test_a_terminals_modes_go_with_it(self):
        self.run_case("modes")

    def test_the_attach_asks_for_the_pages_scrollback(self):
        self.run_case("history")

    def test_a_terminals_own_replies_never_name_the_active_tab(self):
        self.run_case("replies")

    def test_a_window_that_does_not_own_the_pty_never_resizes_it(self):
        self.run_case("herdr-stale")

    def test_the_owner_going_hands_the_size_to_the_last_active_window(self):
        self.run_case("herdr-handoff")

    def test_an_attach_that_lands_late_gives_the_pty_back_its_size(self):
        self.run_case("herdr-inflight")


if __name__ == "__main__":
    unittest.main()
