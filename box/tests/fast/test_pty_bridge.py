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
  attach(termId, cols, rows, handlers) {
    return new Promise((resolve, reject) => {
      const s = { termId, handlers, writes: [], resizes: [], closed: false, paused: 0, resumed: 0,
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


if __name__ == "__main__":
    unittest.main()
