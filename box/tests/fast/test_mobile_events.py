"""WS /m/v1/events/ws through the real gateway: a paired device's socket greets, resumes from a seq or resets, follows the
box live, answers pings, and ends when the token does, when the device is unpaired, when the phone falls silent, or when
it reads too slowly to keep up; a browser or a call without a token never opens one, and gets the REST routes' error
body and headers. Every frame, event and refusal is checked against the contract.

The real createGateway() on 127.0.0.1:0 with a fake HerdrClient whose tabs the harness changes, the image's `ws` module,
a hermetic HOME and the real swarmbox-mobile to unpair.

Run: python3 tests/fast/test_mobile_events.py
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
from helpers import ROOT, stage_herdr_web  # noqa: E402

CLI = os.path.join(ROOT, "container", "scripts", "swarmbox-mobile.py")
WEB = os.path.join(ROOT, "container", "web", "herdr")
MODULES = [p for p in ("/usr/local/share/swarmbox/herdr-web/node_modules", os.path.join(WEB, "node_modules"))
           if os.path.isdir(os.path.join(p, "ws"))]

HARNESS = r"""
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { EventEmitter } from 'node:events';
import WebSocket from 'ws';
import { createGateway } from './server.mjs';
import {
  CLOSE_REVOKED, CLOSE_SILENT, CLOSE_TOKEN_ENDED, MAX_BUFFERED_BYTES, createPulseBroadcaster, sendOrShed,
} from './mobile-events.mjs';
import { AuthError } from './mobile-auth.mjs';
import { createMobileSide } from './routes-mobile.mjs';

const { subtle } = globalThis.crypto;
const home = process.env.HOME;
const terminals = [
  { address: 't1k', name: 'claude', title: 'x', cwd: `${home}/shop-api`, state: 'live', argv: ['claude'],
    foreground: { name: '2.1.332', cwd: `${home}/shop-api` }, labels: { 'swarmbox.title': 'Auth Retry Fix' },
    status: { app: 'claude-code', state: 'working', progress: 10, msg: 'pytest -q' }, status_ms: 1796032682000, created_ms: 1 },
];
class FakeHc extends EventEmitter {
  constructor() { super(); this.proc = {}; }
  listSnapshot() { return terminals; }
  async call() { return { terminals }; }
  close() {}
}
const hc = new FakeHc();
let clock = Date.now();
const mobile = createMobileSide({ now: () => clock, version: '0.9.0', beatMs: 200, log: () => {} });
const gw = createGateway({ hc, mobile, sysopPollMs: 80 });
await new Promise((resolve) => gw.server.listen(0, '127.0.0.1', resolve));
const port = gw.server.address().port;
const out = (schema, data) => console.log(`RESP ${schema} ${JSON.stringify(data)}`);
const cli = (...args) => execFileSync(process.env.PYTHON, [process.env.CLI, ...args], { env: process.env, encoding: 'utf8' });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
// Polls `ok` every 20 ms until it holds or `ms` pass: waits only as long as the gateway takes.
const until = async (ok, ms = 3000) => {
  for (const end = Date.now() + ms; Date.now() < end; await sleep(20)) if (ok()) return true;
  return ok();
};

function call(method, p, body, token) {
  return new Promise((resolve, reject) => {
    const headers = { 'Content-Type': 'application/json' };
    if (token) headers.Authorization = `Bearer ${token}`;
    const r = http.request({ host: '127.0.0.1', port, method, path: `/m/v1${p}`, headers }, (res) => {
      let text = '';
      res.on('data', (c) => { text += c; });
      res.on('end', () => resolve({ status: res.statusCode, data: JSON.parse(text) }));
    });
    r.on('error', reject);
    r.end(body === undefined ? undefined : JSON.stringify(body));
  });
}

/** A socket as the app opens it: it answers the box's pings, and keeps every frame. */
function open({ since, token, headers = {}, protocols, answer = true } = {}) {
  const url = `ws://127.0.0.1:${port}/m/v1/events/ws${since ? `?since=${since}` : ''}`;
  const ws = new WebSocket(url, protocols, { headers: token ? { Authorization: `Bearer ${token}`, ...headers } : headers });
  ws.frames = [];
  ws.closed = new Promise((resolve) => ws.on('close', (code) => resolve(code)));
  ws.refused = new Promise((resolve) => ws.on('unexpected-response', (_req, res) => resolve(res.statusCode)));
  ws.on('error', () => {});
  ws.on('message', (raw) => {
    const f = JSON.parse(String(raw));
    ws.frames.push(f);
    out(f.seq ? 'event' : 'frame', f);
    if (answer && f.type === 'ping') ws.send(JSON.stringify({ type: 'pong' }));
  });
  ws.next = async (pred, ms = 3000) => {
    const until = Date.now() + ms;
    for (;;) {
      const f = ws.frames.find(pred);
      if (f) return f;
      if (Date.now() > until) throw new Error(`no frame came: ${JSON.stringify(ws.frames)}`);
      await sleep(20);
    }
  };
  return ws;
}

/** An upgrade the box refuses, as plain HTTP: its status, headers and JSON body (checked against error.schema.json). */
function refusal(headers) {
  return new Promise((resolve, reject) => {
    const r = http.request({ host: '127.0.0.1', port, path: '/m/v1/events/ws', headers: {
      Connection: 'Upgrade', Upgrade: 'websocket', 'Sec-WebSocket-Version': '13', 'Sec-WebSocket-Key': 'dGhlIHNhbXBsZSBub25jZQ==',
      ...headers } });
    r.on('upgrade', () => reject(new Error('the socket opened')));
    r.on('response', (res) => {
      let text = '';
      res.on('data', (c) => { text += c; });
      res.on('end', () => {
        const data = JSON.parse(text);
        out('error', data);
        resolve({ status: res.statusCode, headers: res.headers, data });
      });
    });
    r.on('error', reject);
    r.end();
  });
}

function change(progress) {
  terminals[0].status = { ...terminals[0].status, progress };
  hc.emit('snapshot');
}

try {
  // Pair a device and log in.
  const pair = await subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
  const spki = Buffer.from(await subtle.exportKey('spki', pair.publicKey)).toString('base64url');
  const sign = async (m) => Buffer.from(await subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, pair.privateKey, new TextEncoder().encode(m))).toString('base64url');
  const { device_id: device, box_id: boxId } = (await call('POST', '/pair', { device_public_key: spki, device_name: 'Phone', platform: 'android' })).data;
  const login = async () => {
    const c = (await call('POST', '/auth/challenge', { device_id: device })).data;
    return (await call('POST', '/auth/token', { device_id: device, nonce: c.nonce, signature: await sign(`${c.nonce}.${device}.${boxId}`) })).data.access_token;
  };
  let token = await login();

  // A slow phone: a socket whose unsent frames pass MAX_BUFFERED_BYTES is closed (the app resyncs from its last seq), on
  // the socket's own sends and on the pulses' broadcast alike; one that keeps up is sent to.
  const fake = (bufferedAmount, readyState = 1) => ({ bufferedAmount, readyState, sent: 0, closed: null,
    send() { this.sent += 1; }, close(code) { this.closed = code; } });
  for (const [buffered, state, sent, closed] of [
    [0, 1, 1, null],
    [MAX_BUFFERED_BYTES, 1, 1, null],
    [MAX_BUFFERED_BYTES + 1, 1, 0, CLOSE_SILENT],
    [MAX_BUFFERED_BYTES + 1, 3, 0, null],
  ]) {
    const one = fake(buffered, state);
    assert.equal(sendOrShed(one, '{}'), sent === 1, `buffered ${buffered}`);
    assert.deepEqual([one.sent, one.closed], [sent, closed], `buffered ${buffered}, state ${state}`);
  }
  const quick = fake(0);
  const slow = fake(4 * MAX_BUFFERED_BYTES);
  createPulseBroadcaster({ sockets: new Set([quick, slow]) })({ t1k: { kind: 'edit', label: 'Editing', at: 1 } });
  assert.deepEqual([quick.sent, quick.closed, slow.sent, slow.closed], [1, null, 0, CLOSE_SILENT]);

  // The box's first look at its tabs pins the agent (session-hub): let it settle (the pin labels the tab; the snapshot
  // and the socket's hello journal what changed before they answer).
  hc.emit('snapshot');
  assert.ok(await until(() => terminals[0].labels['swarmbox.pin_id']), 'the agent is pinned');
  let settled = false;
  for (const end = Date.now() + 3000; !settled && Date.now() < end; await sleep(20)) {
    const seen = (await call('GET', '/snapshot', undefined, token)).data;
    settled = seen.agents.some((a) => a.pin_id) && mobile.head() === seen.head_seq;
  }
  assert.ok(settled, 'the pin is journalled');

  // Hello at the journal's head, then the box live.
  const snapshot = (await call('GET', '/snapshot', undefined, token)).data;
  const ws = open({ token, since: snapshot.head_seq });
  const hello = await ws.next((f) => f.type === 'hello');
  assert.equal(hello.head_seq, snapshot.head_seq);
  assert.equal(hello.epoch, snapshot.epoch);
  change(20);
  const live = await ws.next((f) => f.type === 'agent.status');
  assert.equal(live.data.progress, 20);
  assert.equal(live.seq, `${snapshot.epoch}:${Number(snapshot.head_seq.split(':')[1]) + 1}`);
  assert.equal((await call('GET', '/snapshot', undefined, token)).data.head_seq, live.seq, 'the snapshot and the journal agree');

  // Non-journalled agent.pulse ControlFrame: delivered live without incrementing journal seq.
  const sentinelDir = path.join(process.env.SB_RUN_DIR, 'sysop');
  fs.mkdirSync(sentinelDir, { recursive: true });
  const sentinelFile = path.join(sentinelDir, 'sentinel.json');
  fs.writeFileSync(sentinelFile, JSON.stringify({
    schema: 1,
    updated: 1733071200.5,
    dialogs: {},
    stalled: {},
    pulses: { t1k: { kind: 'test', label: 'Running pytest (12/14)', progress: 85, at: 1733071200.5 } },
  }));
  const pulse = await ws.next((f) => f.type === 'agent.pulse');
  assert.equal(pulse.agent_id, 't1k');
  assert.equal(pulse.kind, 'test');
  assert.equal(pulse.label, 'Running pytest (12/14)');
  assert.equal(pulse.progress, 85);
  assert.equal(Object.prototype.hasOwnProperty.call(pulse, 'seq'), false, 'agent.pulse must not carry seq');
  assert.equal(Object.prototype.hasOwnProperty.call(pulse, 'v'), false, 'agent.pulse must not carry v');
  assert.equal((await call('GET', '/snapshot', undefined, token)).data.head_seq, live.seq, 'agent.pulse must not increment journal seq');

  ws.send(JSON.stringify({ type: 'ping' }));
  await ws.next((f) => f.type === 'pong');
  ws.close();
  await ws.closed;

  // Web Studio /ws/events keeps watching.json alive even with zero mobile sockets connected.
  assert.ok(await until(() => !fs.existsSync(mobile.watchingFile)), 'watching.json removed when last mobile socket closed');
  const studioWs = new WebSocket(`ws://127.0.0.1:${port}/ws/events`, { headers: { Origin: `http://127.0.0.1:${port}` } });
  const studioOpen = new Promise((resolve, reject) => {
    studioWs.once('message', () => resolve());
    studioWs.once('error', reject);
  });
  const studioClosed = new Promise((resolve) => studioWs.once('close', resolve));
  await studioOpen;
  assert.equal(fs.existsSync(mobile.watchingFile), true, 'watching.json active while Web Studio /ws/events is connected');
  const wData = JSON.parse(fs.readFileSync(mobile.watchingFile, 'utf8'));
  assert.ok(typeof wData.until === 'number' && wData.until > Math.floor(Date.now() / 1000));
  studioWs.close();
  await studioClosed;
  assert.ok(await until(() => !fs.existsSync(mobile.watchingFile)), 'watching.json removed when last Web Studio socket closed');

  // Away, then back: the missed event first.
  change(30);
  assert.ok(await until(() => mobile.head() !== live.seq), 'journalled while no socket is open');
  const back = open({ token, since: live.seq });
  const missed = await back.next((f) => f.type === 'agent.status');
  assert.equal(missed.data.progress, 30);
  back.close();
  await back.closed;

  // Another epoch's seq (a restarted box): reset.
  const old = open({ token, since: 'e7:10460' });
  assert.equal((await old.next((f) => f.type === 'reset')).reason, 'new_epoch');
  old.close();

  // The web's way: the token in the subprotocols.
  const web = open({ protocols: ['swarmbox.v1', `bearer.${token}`] });
  await web.next((f) => f.type === 'hello');
  assert.equal(web.protocol, 'swarmbox.v1');
  web.close();

  // A phone that falls silent is let go.
  const silent = open({ token, answer: false });
  assert.equal(await silent.closed, CLOSE_SILENT);

  // The token's end ends the socket: log in again.
  const ending = open({ token });
  await ending.next((f) => f.type === 'hello');
  clock += 16 * 60 * 1000;
  assert.equal(await ending.closed, CLOSE_TOKEN_ENDED);
  clock = Date.now();

  // Unpaired: the socket ends.
  token = await login();
  const revoked = open({ token });
  await revoked.next((f) => f.type === 'hello');
  cli('revoke', device);
  assert.equal(await revoked.closed, CLOSE_REVOKED);

  // Every refusal of the upgrade answers as the REST routes do: the contract's error body, a sentence, the same headers,
  // and Retry-After when it is a budget's.
  const realAuth = mobile.auth.authenticate;
  const failing = (err) => () => { throw err; };
  for (const [why, headers, status, code, stub] of [
    ['no token', {}, 401, 'bad_token'],
    ['an unknown token', { Authorization: 'Bearer nope' }, 401, 'token_expired'],
    ['an unpaired device', { Authorization: `Bearer ${token}` }, 403, 'device_revoked'],
    ['a page', { Authorization: `Bearer ${token}`, Origin: 'http://localhost:7681' }, 403, 'bad_origin'],
    ['a fetch', { Authorization: `Bearer ${token}`, 'Sec-Fetch-Site': 'same-origin' }, 403, 'bad_origin'],
    ['a spent budget', { Authorization: 'Bearer x' }, 429, 'rate_limited',
      failing(new AuthError(429, 'rate_limited', 'too many failed calls: wait', { retryable: true, retryAfter: 42 }))],
    ['a failure inside', { Authorization: 'Bearer x' }, 500, 'internal', failing(new Error('disk on fire'))],
  ]) {
    mobile.auth.authenticate = stub || realAuth;
    const r = await refusal(headers);
    assert.equal(r.status, status, why);
    assert.equal(r.data.error.code, code, why);
    assert.notEqual(r.data.error.message, code, `${why}: a sentence, not the code`);
    assert.doesNotMatch(r.data.error.message, /disk on fire/, `${why}: never the inside of a failure`);
    assert.equal(r.data.error.retryable, status === 429 || status === 500, why);
    assert.equal(r.headers['retry-after'], status === 429 ? '42' : undefined, why);
    assert.equal(r.headers['cache-control'], 'no-store', why);
    assert.equal(r.headers['x-content-type-options'], 'nosniff', why);
    assert.equal(r.data.seq, mobile.head(), why);
  }
  mobile.auth.authenticate = realAuth;
  console.log('MOBILE_EVENTS_OK');
} catch (err) {
  console.error(err);
  process.exitCode = 1;
} finally {
  gw.shutdown();
  process.exit(process.exitCode || 0);
}
"""


@unittest.skipUnless(shutil.which("node") and MODULES, "needs node and the ws module (the image's herdr-web)")
class MobileEventsTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-mobile-events-")
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def test_the_events_socket(self):
        web = os.path.join(self.tmp, "web")
        stage_herdr_web(web)
        os.symlink(MODULES[0], os.path.join(web, "node_modules"))
        run = os.path.join(web, "run.mjs")
        with open(run, "w", encoding="utf-8") as f:
            f.write(HARNESS)
        home = os.path.join(self.tmp, "home")
        os.makedirs(home)
        env = {
            "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
            "HOME": home,
            "XDG_CONFIG_HOME": os.path.join(home, ".config"),
            "XDG_DATA_HOME": os.path.join(home, ".local", "share"),
            "XDG_STATE_HOME": os.path.join(home, ".local", "state"),
            "SB_RUN_DIR": os.path.join(self.tmp, "run"),
            "PYTHON": sys.executable,
            "CLI": CLI,
            "SWARMBOX_IMAGE_ADDONS_DIR": os.path.join(ROOT, "container", "addons"),
        }
        p = subprocess.run(["node", "--preserve-symlinks", run], cwd=web, env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout[-4000:], p.stderr[-4000:]))
        self.assertIn("MOBILE_EVENTS_OK", p.stdout)
        answers = [line.split(" ", 2) for line in p.stdout.splitlines() if line.startswith("RESP ")]
        self.assertEqual({name for _, name, _ in answers}, {"frame", "event", "error"})
        for _, name, body in answers:
            self.assertEqual(contract.errors(name, json.loads(body)), [], f"{name}: {body}")


if __name__ == "__main__":
    unittest.main(verbosity=2)
