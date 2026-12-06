"""WS /m/v1/agents/{id}/terminal/ws (m-v1 1.13) through the real gateway: the app's live terminal carries the bytes of the
stream its PUT /size holds, never a stream of its own. A paired device's socket greets, stays quiet until the device
holds the tab, then gets a replay (the tab's history and screen in colour, from the headless xterm) and the live bytes
in order, a size frame when the PTY takes another size, and a new replay after the next hold; it ends when the tab
closes. A token without terminal.read, an unknown tab, or no token never opens one. Every text frame and refusal is
checked against the contract. And the replay itself, from a real @xterm/headless: history, alternate screen, cursor.

The real createGateway() on 127.0.0.1:0 with a fake HerdrClient whose attach streams the harness paints, the image's
`ws` and `@xterm/headless` modules, and a hermetic HOME.

Run: python3 tests/fast/test_mobile_terminal_stream.py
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

WEB = os.path.join(ROOT, "container", "web", "herdr")
MODULES = [p for p in ("/usr/local/share/swarmbox/herdr-web/node_modules", os.path.join(WEB, "node_modules"))
           if os.path.isdir(os.path.join(p, "ws")) and os.path.isdir(os.path.join(p, "@xterm", "headless"))]

HARNESS = r"""
import assert from 'node:assert/strict';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { EventEmitter } from 'node:events';
import WebSocket from 'ws';
import headless from '@xterm/headless';
import { createGateway } from './server.mjs';
import { commandSignedText } from './mobile-auth.mjs';
import { CLOSE_TAB_GONE } from './mobile-events.mjs';
import { replayOf } from './pty-bridge.mjs';
import { createMobileSide } from './routes-mobile.mjs';

const { subtle } = globalThis.crypto;
const home = process.env.HOME;
const state = path.join(home, '.local', 'state', 'swarmbox');
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const until = async (ok, ms = 5000) => {
  for (const end = Date.now() + ms; Date.now() < end; await sleep(20)) if (ok()) return true;
  return ok();
};
const out = (schema, data) => console.log(`RESP ${schema} ${JSON.stringify(data)}`);
const nowS = () => Math.floor(Date.now() / 1000);

const terminals = [
  { address: 't1k', name: 'claude', title: 'x', cwd: `${home}/shop-api`, state: 'live', argv: ['claude'],
    foreground: { name: '2.1.332', cwd: `${home}/shop-api` }, labels: { 'swarmbox.title': 'Auth Retry Fix' },
    status: { app: 'claude-code', state: 'working', progress: 10, msg: 'pytest -q' }, status_ms: 1796032682000, created_ms: 1 },
];
const streams = [];
class FakeHc extends EventEmitter {
  constructor() { super(); this.proc = {}; this.terminals = new Map(); }
  listSnapshot() { return terminals; }
  async call() { return { terminals }; }
  // An attach stream the harness paints (what herdr-core would send), which records its sizes and close.
  async attach(terminal, cols, rows, handlers = {}) {
    const st = { terminal, sizes: [[cols, rows]], closed: false, paint: (t) => handlers.onData?.(Buffer.from(t)) };
    streams.push(st);
    return { write() {}, resize: (c, r) => st.sizes.push([c, r]), focus() {}, close: () => { st.closed = true; } };
  }
  close() {}
}
const hc = new FakeHc();
const mobile = createMobileSide({ version: '0.9.0', log: () => {}, beatMs: 200 });
const gw = createGateway({ hc, mobile, sysopPollMs: 100 });
await new Promise((resolve) => gw.server.listen(0, '127.0.0.1', resolve));
const port = gw.server.address().port;

function raw(method, p, { headers = {}, body } = {}) {
  return new Promise((resolve, reject) => {
    const r = http.request({ host: '127.0.0.1', port, method, path: p, headers }, (res) => {
      const chunks = [];
      res.on('data', (c) => chunks.push(c));
      res.on('end', () => {
        const text = Buffer.concat(chunks).toString('utf8');
        let data = null;
        try { data = JSON.parse(text); } catch (_) {}
        resolve({ status: res.statusCode, data, text });
      });
    });
    r.on('error', reject);
    r.end(body);
  });
}
const json = { 'Content-Type': 'application/json' };
async function device(scopes) {
  const pair = await subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
  const spki = Buffer.from(await subtle.exportKey('spki', pair.publicKey)).toString('base64url');
  const sign = async (m) => Buffer.from(await subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, pair.privateKey, new TextEncoder().encode(m))).toString('base64url');
  const p = await raw('POST', '/m/v1/pair', { headers: json, body: JSON.stringify({ device_public_key: spki, device_name: 'Phone', platform: 'ios' }) });
  assert.equal(p.status, 200, p.text);
  const { device_id: id, box_id: boxId } = p.data;
  if (scopes) {
    const file = path.join(state, 'mobile', 'devices.json');
    const d = JSON.parse(fs.readFileSync(file, 'utf8'));
    d.devices.find((x) => x.device_id === id).scopes = scopes;
    fs.writeFileSync(file, JSON.stringify(d));
  }
  const ch = await raw('POST', '/m/v1/auth/challenge', { headers: json, body: JSON.stringify({ device_id: id }) });
  const t = await raw('POST', '/m/v1/auth/token', { headers: json,
    body: JSON.stringify({ device_id: id, nonce: ch.data.nonce, signature: await sign(`${ch.data.nonce}.${id}.${boxId}`) }) });
  assert.equal(t.status, 200, t.text);
  return { id, boxId, sign, token: t.data.access_token };
}
async function cmd(dev, method, p, body) {
  const bytes = Buffer.from(body === undefined ? '' : JSON.stringify(body));
  const ts = nowS();
  const k = Buffer.from(globalThis.crypto.getRandomValues(new Uint8Array(16))).toString('base64url');
  const sig = await dev.sign(commandSignedText({ method, path: p, body: bytes, key: k, ts, deviceId: dev.id, boxId: dev.boxId }));
  return raw(method, p, { headers: { ...json, Authorization: `Bearer ${dev.token}`, 'X-SB-Signature': `v1 ts=${ts} key=${k} sig=${sig}` }, body: bytes });
}

/** The app's socket: text frames (checked against the contract) and binary frames, in the order they came. */
function open(dev, agent = 't1k') {
  const ws = new WebSocket(`ws://127.0.0.1:${port}/m/v1/agents/${agent}/terminal/ws`, { headers: { Authorization: `Bearer ${dev.token}` } });
  ws.got = [];
  ws.closed = new Promise((resolve) => ws.on('close', (code) => resolve(code)));
  ws.on('error', () => {});
  ws.on('message', (data, isBinary) => {
    if (isBinary) return ws.got.push({ bytes: data.toString('utf8') });
    const f = JSON.parse(String(data));
    out('terminal-frame', f);
    ws.got.push(f);
    if (f.type === 'ping') ws.send(JSON.stringify({ type: 'pong' }));
  });
  ws.bytesAfter = (i) => ws.got.slice(i + 1).filter((g) => g.bytes !== undefined).map((g) => g.bytes).join('');
  ws.index = (pred) => ws.got.findIndex(pred);
  return ws;
}
function refusal(dev, agent) {
  return new Promise((resolve, reject) => {
    const headers = { Connection: 'Upgrade', Upgrade: 'websocket', 'Sec-WebSocket-Version': '13', 'Sec-WebSocket-Key': 'dGhlIHNhbXBsZSBub25jZQ==' };
    if (dev) headers.Authorization = `Bearer ${dev.token}`;
    const r = http.request({ host: '127.0.0.1', port, path: `/m/v1/agents/${agent}/terminal/ws`, headers });
    r.on('upgrade', () => reject(new Error('the socket opened')));
    r.on('response', (res) => {
      let text = '';
      res.on('data', (c) => { text += c; });
      res.on('end', () => { const data = JSON.parse(text); out('error', data); resolve({ status: res.statusCode, data }); });
    });
    r.on('error', reject);
    r.end();
  });
}

try {
  // The replay of a real headless xterm: the history and the screen in colour, then the alternate screen of a
  // full-screen program, then the cursor; written into a fresh terminal of that size it shows the same.
  const Term = headless.Terminal;
  const src = new Term({ cols: 30, rows: 4, scrollback: 50, allowProposedApi: true });
  await new Promise((r) => src.write('one\r\n\x1b[31mtwo\x1b[0m\r\nthree\r\nfour\r\nfive\r\nsix', r));
  let r = replayOf(src);
  assert.equal(r.alt, false);
  assert.match(r.text, /\x1b\[0;38;5;1mtwo\x1b\[0m/, 'its colours, as SGR');
  const copy = new Term({ cols: 30, rows: 4, scrollback: 50, allowProposedApi: true });
  await new Promise((res) => copy.write(r.text, res));
  const textOf = (t) => { const b = t.buffer.active; const o = []; for (let y = 0; y < b.length; y++) o.push(b.getLine(y).translateToString(true)); return o; };
  assert.deepEqual(textOf(copy), textOf(src), 'the history and the screen');
  assert.deepEqual([copy.buffer.active.cursorX, copy.buffer.active.cursorY], [3, 3], 'the cursor where it was');
  await new Promise((res) => src.write('\x1b[?1049h\x1b[H\x1b[2Jvim here\x1b[2;5H', res));
  r = replayOf(src);
  assert.equal(r.alt, true);
  const alt = new Term({ cols: 30, rows: 4, scrollback: 50, allowProposedApi: true });
  await new Promise((res) => alt.write(r.text, res));
  assert.equal(alt.buffer.active.type, 'alternate');
  assert.equal(alt.buffer.active.getLine(0).translateToString(true), 'vim here');
  assert.deepEqual([alt.buffer.active.cursorX, alt.buffer.active.cursorY], [4, 1]);
  assert.equal(alt.buffer.normal.getLine(alt.buffer.normal.baseY + 3).translateToString(true), 'six', 'the history under it');

  // The box's first look at its tabs.
  hc.emit('snapshot');
  await sleep(150);
  const phone = await device();
  const reader = await device(['read']);

  // Refusals before it opens: the REST routes' error bodies.
  for (const [why, dev, agent, status, code] of [
    ['no token', null, 't1k', 401, 'bad_token'],
    ['no terminal.read', reader, 't1k', 403, 'scope_denied'],
    ['no such tab', phone, 't9z', 404, 'no_such_agent'],
  ]) {
    const res = await refusal(dev, agent);
    assert.equal(res.status, status, why);
    assert.equal(res.data.error.code, code, why);
  }

  // Hello, then quiet: the device holds nothing yet (the socket attaches nothing of its own).
  const ws = open(phone);
  assert.ok(await until(() => ws.got.some((f) => f.type === 'hello')));
  assert.deepEqual(ws.got[0], { type: 'hello', agent_id: 't1k', heartbeat_s: 25 });
  await sleep(150);
  assert.equal(streams.length, 0, 'no stream until the hold');
  assert.equal(ws.got.filter((f) => f.type !== 'ping').length, 1);

  // The hold: its stream paints the tab (herdr-core's replay of the attach), and the socket gets a replay of it.
  let res = await cmd(phone, 'PUT', '/m/v1/agents/t1k/size', { cols: 52, rows: 41 });
  assert.equal(res.status, 200, res.text);
  assert.equal(streams.length, 1);
  streams[0].paint('$ pytest -q\r\n\x1b[32m140 passed\x1b[0m');
  assert.ok(await until(() => ws.got.some((f) => f.type === 'replay')), JSON.stringify(ws.got));
  let at = ws.index((f) => f.type === 'replay');
  assert.deepEqual(ws.got[at], { type: 'replay', cols: 52, rows: 41 });
  // live bytes after the replay, in order
  streams[0].paint('\r\n\x1b[31m2 failed\x1b[0m');
  streams[0].paint('\r\n$ ');
  assert.ok(await until(() => ws.bytesAfter(at).endsWith('\r\n$ ')), JSON.stringify(ws.got));
  const after = ws.bytesAfter(at);
  assert.ok(after.includes('140 passed'), 'the replay repaints what came before the socket looked');
  assert.ok(after.indexOf('140 passed') < after.indexOf('2 failed') && after.indexOf('2 failed') < after.lastIndexOf('$ '), after);
  assert.equal(after.split('2 failed').length, 2, 'each byte once');

  // Another size (the phone turned): a size frame, and the same stream.
  res = await cmd(phone, 'PUT', '/m/v1/agents/t1k/size', { cols: 90, rows: 20 });
  assert.equal(res.status, 200, res.text);
  assert.ok(await until(() => ws.got.some((f) => f.type === 'size')));
  assert.deepEqual(ws.got.find((f) => f.type === 'size'), { type: 'size', cols: 90, rows: 20 });
  assert.equal(streams.length, 1);

  // Given back: quiet; the next hold is a new stream, and a new replay.
  res = await cmd(phone, 'DELETE', '/m/v1/agents/t1k/size');
  assert.equal(res.status, 200, res.text);
  assert.equal(streams[0].closed, true);
  streams[0].paint('lost');
  res = await cmd(phone, 'PUT', '/m/v1/agents/t1k/size', { cols: 52, rows: 41 });
  assert.equal(streams.length, 2);
  streams[1].paint('again');
  assert.ok(await until(() => ws.got.filter((f) => f.type === 'replay').length === 2));
  at = ws.got.findLastIndex((f) => f.type === 'replay');
  assert.ok(await until(() => ws.bytesAfter(at).includes('again')));
  assert.ok(!ws.got.some((g) => g.bytes && g.bytes.includes('lost')), 'nothing from a stream given back');

  // A second socket of the same device, opened while it holds: a replay at once.
  const ws2 = open(phone);
  assert.ok(await until(() => ws2.got.some((f) => f.type === 'replay')));
  assert.ok(await until(() => ws2.bytesAfter(ws2.index((f) => f.type === 'replay')).includes('again')));
  ws2.close();

  // The tab closes: the socket ends with 4404.
  terminals.length = 0;
  hc.emit('snapshot');
  assert.equal(await Promise.race([ws.closed, sleep(4000).then(() => 'open')]), CLOSE_TAB_GONE);
  console.log('TERMINAL_STREAM_OK');
} catch (err) {
  console.error(err);
  process.exitCode = 1;
} finally {
  gw.shutdown();
  process.exit(process.exitCode || 0);
}
"""


@unittest.skipUnless(shutil.which("node") and MODULES, "needs node, ws and @xterm/headless (the image's herdr-web)")
class MobileTerminalStreamTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-mobile-terminal-")
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def test_the_terminal_socket(self):
        web = os.path.join(self.tmp, "web")
        stage_herdr_web(web)
        os.symlink(MODULES[0], os.path.join(web, "node_modules"))
        with open(os.path.join(web, "run.mjs"), "w", encoding="utf-8") as f:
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
            "SWARMBOX_IMAGE_ADDONS_DIR": os.path.join(ROOT, "container", "addons"),
        }
        p = subprocess.run(["node", "--preserve-symlinks", "run.mjs"], cwd=web, env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout[-6000:], p.stderr[-6000:]))
        self.assertIn("TERMINAL_STREAM_OK", p.stdout)
        answers = [line.split(" ", 2) for line in p.stdout.splitlines() if line.startswith("RESP ")]
        self.assertEqual({name for _, name, _ in answers}, {"terminal-frame", "error"})
        for _, name, body in answers:
            self.assertEqual(contract.errors(name, json.loads(body)), [], f"{name}: {body}")


if __name__ == "__main__":
    unittest.main(verbosity=2)
