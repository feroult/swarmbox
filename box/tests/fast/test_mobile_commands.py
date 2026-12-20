"""The mobile API's commands and the sysop-first parts of the gateway (box/docs/sysop-design.md, "Tab summaries"; contracts/m-v1
1.3), through the real gateway: the signed commands (goal, stop, approvals, questions, summary, send, voice) with each
refusal of the token, the scope, the signature (missing, garbled, stale, replayed, another key's, a changed body) and the
step-up; the Lens's screen (redacted text from swarmbox-tabs, capped, 304 on the same sig); watching.json while a phone
watches; the sysop's summaries in the snapshot and as one agent.updated; the `blocked` tab event beside the old ones, which
autoname ignores; the contract's command vector. Every /m/v1 answer is checked against the contract.

The real createGateway() on 127.0.0.1:0 with a fake HerdrClient, fake swarmbox-sysop / swarmbox-tabs / swarmbox-bus
programs that log what they were asked, a fake voice service (node http on 127.0.0.1:0), a hermetic HOME and run folder,
and the real swarmbox-mobile.

Run: python3 tests/fast/test_mobile_commands.py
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
           if os.path.isdir(os.path.join(p, "ws"))]
SYSOP_LIB = os.path.join(ROOT, "container", "addons", "sysop", "lib")

# A fake program: logs {"name", "argv", "stdin"} as one JSON line, then answers what <fake>/<name>.json says for its first
# argument ({"rc", "out", "err"}), else rc 0 and a default answer.
FAKE = r"""#!/usr/bin/env python3
import json, os, sys
name = os.path.basename(sys.argv[0])
fake = os.environ["FAKE_DIR"]
stdin = sys.stdin.read()
with open(os.path.join(fake, "calls.jsonl"), "a") as f:
    f.write(json.dumps({"name": name, "argv": sys.argv[1:], "stdin": stdin}) + "\n")
plan = {}
try:
    with open(os.path.join(fake, name + ".json")) as f:
        plan = json.load(f).get(sys.argv[1] if len(sys.argv) > 1 else "", {})
except (OSError, ValueError):
    pass
default = {"goal": "g_42", "summarize": '{"ok": true}', "send": '{"ok": true, "tab": "t1k", "pane": "t1k", "submitted": true}'}
out = plan.get("out")
if out is None and name == "tabs" and sys.argv[1:2] == ["screen"]:
    with open(os.path.join(fake, "screen.json")) as f:
        out = f.read()
if out is None and name == "tabs" and sys.argv[1:2] == ["redact-styled"]:
    import subprocess
    out = subprocess.run([sys.executable, os.environ["REAL_TABS"], "redact-styled"], input=stdin, capture_output=True, text=True).stdout
if out is None:
    out = default.get(sys.argv[1] if len(sys.argv) > 1 else "", "")
sys.stdout.write(out)
sys.stderr.write(plan.get("err", ""))
sys.exit(plan.get("rc", 0))
"""

HARNESS = r"""
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { EventEmitter } from 'node:events';
import WebSocket from 'ws';
import { createGateway } from './server.mjs';
import { commandSignedText, parseSignatureHeader, verifySignature } from './mobile-auth.mjs';
import { createMobileSide } from './routes-mobile.mjs';
import { readSysopSnapshot } from './sysop-store.mjs';

const { subtle } = globalThis.crypto;
const home = process.env.HOME;
const fake = process.env.FAKE_DIR;
const run = process.env.SB_RUN_DIR;
const state = path.join(home, '.local', 'state', 'swarmbox');
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
// Polls `ok` every 20 ms until it holds (true) or `ms` pass (false): waits only as long as the gateway takes.
const until = async (ok, ms = 5000) => {
  for (const end = Date.now() + ms; Date.now() < end; await sleep(20)) if (ok()) return true;
  return ok();
};
const out = (schema, data) => console.log(`RESP ${schema} ${JSON.stringify(data)}`);
const nowS = () => Math.floor(Date.now() / 1000);

// The sysop is up (its status names this process, alive) with a goal that holds a high-risk action and asks a question.
const sysopRun = path.join(run, 'sysop');
fs.mkdirSync(sysopRun, { recursive: true });
fs.writeFileSync(path.join(sysopRun, 'status.json'), JSON.stringify({
  pid: process.pid, current: 'g_7', bus: 'connected',
  queue: [{ id: 'g_8', source: 'web', text: 'check deploy logs', queued: nowS() }],
  settings: { autonomy: 'confirm-risky' },
}));
const goalDir = path.join(state, 'sysop', 'goals', 'g_7');
fs.mkdirSync(goalDir, { recursive: true });
fs.writeFileSync(path.join(goalDir, 'state.json'), JSON.stringify({
  state: 'running', text: 'clean the build', source: 'app',
  client_id: '01937d6b-4a20-7c10-8a11-123456789abc', created: nowS(), started: nowS(),
}));
fs.writeFileSync(path.join(goalDir, 'calls.jsonl'), JSON.stringify({ t: nowS(), ['too' + 'l']: 'read_tab', args: { tab: 't1k' }, ok: true }) + '\n');
fs.writeFileSync(path.join(goalDir, 'pending_action.json'), JSON.stringify({ id: 'g_7:p1', mode: 'approve', kind: 'input', risk: 'high', tab: 't1k', text: 'rm -rf build/', deadline: nowS() + 600, reasons: ['rm'] }));
fs.writeFileSync(path.join(goalDir, 'pending_question.json'), JSON.stringify({ id: 'q3', goal: 'g_7', question: 'Which branch?', options: ['main', 'dev'], deadline: nowS() + 600 }));
const summariesFile = path.join(state, 'sysop', 'summaries.json');
const summary = (text) => ({ text, attention: 'waiting', at: '2026-11-30T14:02:11Z', trigger: 'turn', state: 'working', prompt: 1 });
fs.writeFileSync(summariesFile, JSON.stringify({ schema: 1, tabs: {
  t1k: summary('Ran the retry tests: 140 of 142 pass. It asks whether to raise the limit.'),
  t1m: { ...summary('x'), attention: 'maybe' },
} }));

const terminals = [
  { address: 't1k', name: 'claude', title: 'x', cwd: `${home}/shop-api`, state: 'live', argv: ['claude'],
    foreground: { name: '2.1.332', cwd: `${home}/shop-api` }, labels: { 'swarmbox.title': 'Auth Retry Fix' },
    status: { app: 'claude-code', state: 'working', progress: 83, msg: 'pytest -q' }, status_ms: 1796032682000, created_ms: 1 },
  { address: 't1m', name: 'codex', title: 'codex', cwd: `${home}/notes`, state: 'live', argv: ['codex'],
    foreground: { name: 'codex', cwd: `${home}/notes` }, labels: {}, status: { state: 'blocked', kind: 'permission', msg: 'Allow?' }, created_ms: 2 },
  { address: 't1p', name: 'shell', title: 'bash', cwd: `${home}/notes`, state: 'live', argv: ['bash', '-l'],
    foreground: { name: 'bash', cwd: `${home}/notes` }, labels: { 'swarmbox.title': 'Notes' }, status: null, created_ms: 3 },
];
class FakeHc extends EventEmitter {
  constructor() { super(); this.proc = {}; this.terminals = new Map(); }
  listSnapshot() { return terminals; }
  async call() { return { terminals }; }
  // An attach stream that records what it is told: its size, focus and close (the full-screen terminal's hold).
  async attach(terminal, cols, rows, handlers = {}) {
    const st = { terminal, sizes: [[cols, rows]], focus: [], closed: false, paint: (t) => handlers.onData?.(Buffer.from(t)) };
    streams.push(st);
    return { write() {}, resize: (c, r) => st.sizes.push([c, r]), focus: (f) => st.focus.push(f), close: () => { st.closed = true; } };
  }
  close() {}
}
const streams = [];

// The voice service: health, and /voice/audio answering what `voiceAnswer` says; it keeps what it was sent.
let voiceAnswer = { status: 200, body: { ok: true, state: 'sent' } };
const heard = [];
const voice = http.createServer((req, res) => {
  const chunks = [];
  req.on('data', (c) => chunks.push(c));
  req.on('end', () => {
    if (req.url === '/voice/health') {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      return res.end('{"ok":true,"language":"en","model":"small"}');
    }
    heard.push({ method: req.method, url: req.url, headers: req.headers, body: Buffer.concat(chunks) });
    res.writeHead(voiceAnswer.status, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify(voiceAnswer.body));
  });
});
await new Promise((resolve) => voice.listen(0, '127.0.0.1', resolve));
const voicePort = voice.address().port;

const hc = new FakeHc();
const mobile = createMobileSide({ env: { ...process.env, SWARMBOX_TEST_VOICE_PORT: String(voicePort) }, version: '0.9.0', log: () => {}, watchRenewMs: 100 });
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
        if (p.startsWith('/m/v1/') && data && data.error) out('error', data);
        resolve({ status: res.statusCode, data, text });
      });
    });
    r.on('error', reject);
    r.end(body);
  });
}
async function key() {
  const pair = await subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
  const spki = Buffer.from(await subtle.exportKey('spki', pair.publicKey)).toString('base64url');
  const sign = async (m) => Buffer.from(await subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, pair.privateKey, new TextEncoder().encode(m))).toString('base64url');
  return { spki, sign };
}
const b64key = () => Buffer.from(globalThis.crypto.getRandomValues(new Uint8Array(16))).toString('base64url');

/** A paired, logged-in device: its id, key and token (with `scopes` when given: written in devices.json before the login). */
async function device(scopes) {
  const k = await key();
  const p = await raw('POST', '/m/v1/pair', { headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ device_public_key: k.spki, device_name: 'Phone', platform: 'ios' }) });
  assert.equal(p.status, 200, p.text);
  const { device_id: id, box_id: boxId } = p.data;
  if (scopes) {
    const file = path.join(state, 'mobile', 'devices.json');
    const d = JSON.parse(fs.readFileSync(file, 'utf8'));
    d.devices.find((x) => x.device_id === id).scopes = scopes;
    fs.writeFileSync(file, JSON.stringify(d));
  }
  const ch = await raw('POST', '/m/v1/auth/challenge', { headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ device_id: id }) });
  const sig = await k.sign(`${ch.data.nonce}.${id}.${boxId}`);
  const t = await raw('POST', '/m/v1/auth/token', { headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ device_id: id, nonce: ch.data.nonce, signature: sig }) });
  assert.equal(t.status, 200, t.text);
  return { id, key: k, token: t.data.access_token, boxId };
}

/** A command as the app sends it: the token and X-SB-Signature over the method, the path as sent, the body and the rest. */
async function cmd(dev, method, p, body, o = {}) {
  const bytes = Buffer.isBuffer(body) ? body : Buffer.from(body === undefined ? '' : typeof body === 'string' ? body : JSON.stringify(body));
  const ts = o.ts ?? nowS();
  const k = o.key ?? b64key();
  const signer = o.signer ?? dev.key;
  const signed = commandSignedText({ method, path: p, body: o.signedBody ?? bytes, key: k, ts, deviceId: dev.id, boxId: dev.boxId });
  const sig = await signer.sign(signed);
  const headers = { 'Content-Type': o.type ?? 'application/json' };
  if (o.token !== false) headers.Authorization = `Bearer ${o.token ?? dev.token}`;
  if (o.header !== false) headers['X-SB-Signature'] = o.header ?? `v1 ts=${ts} key=${k}${o.stepUp ? ' step_up=1' : ''} sig=${sig}`;
  return raw(method, p, { headers, body: bytes });
}
const calls = () => {
  try { return fs.readFileSync(path.join(fake, 'calls.jsonl'), 'utf8').split('\n').filter(Boolean).map((l) => JSON.parse(l)); } catch (_) { return []; }
};
const lastCall = (name) => calls().filter((c) => c.name === name).pop();
const plan = (name, p) => fs.writeFileSync(path.join(fake, `${name}.json`), JSON.stringify(p));
const activeTab = () => { try { return fs.readFileSync(path.join(run, 'herdr-active-tab'), 'utf8').trim(); } catch (_) { return null; } };
const code = (r) => r.data && r.data.error && r.data.error.code;
const ack = (r, status = 200) => { assert.equal(r.status, status, r.text); out('ack', r.data); };

try {
  // ---- The contract's vector: the signed text, the header, the signature; the changed body is refused.
  const vector = JSON.parse(fs.readFileSync(process.env.VECTOR, 'utf8'));
  const text = commandSignedText({ method: vector.method, path: vector.path, body: Buffer.from(vector.body), key: vector.key,
    ts: vector.ts, deviceId: vector.device_id, boxId: vector.box_id });
  assert.equal(text, vector.signed_text);
  assert.deepEqual(parseSignatureHeader(vector.header), { ts: vector.ts, key: vector.key, stepUp: false, sig: vector.signature });
  assert.equal(await verifySignature(vector.public_key, text, vector.signature), true);
  const refused = commandSignedText({ method: vector.method, path: vector.path, body: Buffer.from(vector.refused_body), key: vector.key,
    ts: vector.ts, deviceId: vector.device_id, boxId: vector.box_id });
  assert.equal(await verifySignature(vector.public_key, refused, vector.signature), false);
  for (const bad of ['v1 ts=1 key=short sig=x', `v2 ts=1 key=${vector.key} sig=${vector.signature}`, `v1 ts=1 key=${vector.key} step_up=0 sig=${vector.signature}`,
    `v1  ts=1 key=${vector.key} sig=${vector.signature}`, '', undefined]) assert.equal(parseSignatureHeader(bad), null, String(bad));
  assert.equal(parseSignatureHeader(`v1 ts=5 key=${vector.key} step_up=1 sig=${vector.signature}`).stepUp, true);

  const phone = await device();
  const reader = await device(['read']);
  const lowly = await device(['read', 'goal', 'approve']);

  // ---- meta: the sysop is up, its summaries, v1.6 capabilities, the box's speech (the voice service answers its health).
  let r = await raw('GET', '/m/v1/meta');
  out('meta', r.data);
  assert.equal(r.data.api_version, '1.18');
  assert.deepEqual(r.data.capabilities, ['sysop', 'sysop.activity', 'repos.context', 'summaries', 'terminal.size', 'terminal.stream', 'worktrees', 'worktrees.detail', 'worktrees.push', 'worktrees.commit', 'repos.main', 'agents.manage', 'agents.new_folder', 'dialogs', 'briefing', 'push.relay', 'files', 'previews', 'usage', 'previews.manage', 'agents.park', 'box.settings', 'box.admin', 'voice.box_stt', 'voice.transcribe']);
  // The files need their own scope (files.read), which a device without it is refused.
  r = await raw('GET', '/m/v1/files/stat?path=~', { headers: { Authorization: `Bearer ${lowly.token}` } });
  assert.equal(code(r), 'scope_denied');

  // ---- Refusals before anything runs.
  const goal = { text: 'run the tests here and tell me what fails', agent_hint: 't1k' };
  assert.equal(code(await cmd(phone, 'POST', '/m/v1/sysop/goals', goal, { token: false })), 'bad_token');
  r = await cmd(reader, 'POST', '/m/v1/sysop/goals', goal);
  assert.equal(r.status, 403); assert.equal(code(r), 'scope_denied');
  r = await cmd(phone, 'POST', '/m/v1/sysop/goals', goal, { header: false });
  assert.equal(r.status, 403); assert.equal(code(r), 'bad_signature');
  r = await cmd(phone, 'POST', '/m/v1/sysop/goals', goal, { header: 'v1 ts=12 key=nope sig=nope' });
  assert.equal(r.status, 403); assert.equal(code(r), 'bad_signature');
  r = await cmd(phone, 'POST', '/m/v1/sysop/goals', goal, { ts: nowS() - 120 });
  assert.equal(r.status, 401); assert.equal(code(r), 'stale_signature');
  r = await cmd(phone, 'POST', '/m/v1/sysop/goals', goal, { ts: nowS() + 120 });
  assert.equal(code(r), 'stale_signature');
  r = await cmd(phone, 'POST', '/m/v1/sysop/goals', goal, { signer: reader.key });
  assert.equal(r.status, 403); assert.equal(code(r), 'bad_signature', 'another device\'s key');
  r = await cmd(phone, 'POST', '/m/v1/sysop/goals', goal, { signedBody: Buffer.from(JSON.stringify({ ...goal, text: 'push it' })) });
  assert.equal(code(r), 'bad_signature', 'a changed body');
  r = await cmd(phone, 'POST', '/m/v1/sysop/goals?x=1', goal, { signedBody: undefined, header: undefined });
  assert.equal(r.status, 200, 'the query is part of what is signed, as sent');
  assert.equal(calls().filter((c) => c.name === 'sysop').length, 1, 'no refused command ran');
  r = await cmd(phone, 'POST', '/m/v1/sysop/goals', 'x'.repeat(9000));
  assert.equal(r.status, 413); assert.equal(code(r), 'too_large');
  for (const body of [{ text: '' , agent_hint: null }, { text: 'x' }, { text: 'x', agent_hint: 'bad id' }, { text: 'x', agent_hint: null, client_id: null }, { text: 'x', agent_hint: null, client_id: 'not-uuidv7' }, { text: 'x', agent_hint: null, extra: 1 }, '[1]', '{']) {
    r = await cmd(phone, 'POST', '/m/v1/sysop/goals', body);
    assert.equal(r.status, 400, JSON.stringify(body)); assert.equal(code(r), 'bad_body');
  }

  // ---- A goal: the hint becomes the active tab, the text goes on stdin, optional client_id forwards --client-id, the sysop's goal id comes back; a key once.
  const once = b64key();
  r = await cmd(phone, 'POST', '/m/v1/sysop/goals', goal, { key: once });
  ack(r);
  assert.equal(r.data.goal_id, 'g_42');
  assert.deepEqual(lastCall('sysop').argv, ['goal', '--source', 'app', '--', '-']);
  assert.equal(lastCall('sysop').stdin, `${goal.text}\n`);
  assert.equal(activeTab(), 't1k');
  const cid = '01937d6b-4a20-7c10-8a11-123456789abc';
  ack(await cmd(phone, 'POST', '/m/v1/sysop/goals', { text: 'check status', agent_hint: null, client_id: cid }));
  assert.deepEqual(lastCall('sysop').argv, ['goal', '--source', 'app', '--client-id', cid, '--', '-']);
  r = await cmd(phone, 'POST', '/m/v1/sysop/goals', goal, { key: once });
  assert.equal(r.status, 409); assert.equal(code(r), 'idempotency_conflict');
  r = await cmd(phone, 'POST', '/m/v1/sysop/goals', { text: 'what is going on', agent_hint: 't9z' });
  ack(r);
  assert.equal(activeTab(), 't1k', 'an agent the box does not have is no hint');
  r = await cmd(phone, 'POST', '/m/v1/sysop/goals', { text: 'and now', agent_hint: null });
  ack(r);
  plan('sysop', { goal: { rc: 3, out: '', err: 'swarmbox-sysop: no subscriber' } });
  r = await cmd(phone, 'POST', '/m/v1/sysop/goals', { text: 'again', agent_hint: null });
  assert.equal(r.status, 503); assert.equal(code(r), 'sysop_down');
  plan('sysop', { goal: { rc: 7, out: '' } });
  r = await cmd(phone, 'POST', '/m/v1/sysop/goals', { text: 'again', agent_hint: null });
  assert.equal(r.status, 423); assert.equal(code(r), 'sysop_busy_queue_full');
  plan('sysop', {});

  // ---- Stop.
  r = await cmd(phone, 'POST', '/m/v1/sysop/stop', {});
  ack(r);
  assert.equal(r.data.goal_id, null);
  assert.deepEqual(lastCall('sysop').argv, ['stop']);
  ack(await cmd(phone, 'POST', '/m/v1/sysop/stop'), 200);

  // ---- Approvals: only the held one; allow of a high risk needs approve.high and step-up; percent-encoded <gid>:p<seq> works.
  r = await cmd(phone, 'POST', '/m/v1/approvals/g_7%3Ap0', { decision: 'allow' });
  assert.equal(r.status, 409); assert.equal(code(r), 'approval_expired');
  r = await cmd(phone, 'POST', '/m/v1/approvals/g_7%3Ap1', { decision: 'maybe' });
  assert.equal(code(r), 'bad_body');
  r = await cmd(phone, 'POST', '/m/v1/approvals/g_7%3Ap1', { decision: 'allow' });
  assert.equal(r.status, 403); assert.equal(code(r), 'step_up_required');
  r = await cmd(lowly, 'POST', '/m/v1/approvals/g_7%3Ap1', { decision: 'allow' }, { stepUp: true });
  assert.equal(r.status, 403); assert.equal(code(r), 'scope_denied');
  r = await cmd(reader, 'POST', '/m/v1/approvals/g_7%3Ap1', { decision: 'cancel' });
  assert.equal(code(r), 'scope_denied');
  const before = calls().length;
  ack(await cmd(phone, 'POST', '/m/v1/approvals/g_7%3Ap1', { decision: 'allow' }, { stepUp: true }));
  assert.equal(calls().length, before + 1);
  assert.deepEqual(lastCall('sysop').argv, ['approve', '--id', 'g_7:p1', '--by', phone.id]);
  ack(await cmd(lowly, 'POST', '/m/v1/approvals/g_7:p1', { decision: 'cancel' }));
  assert.deepEqual(lastCall('sysop').argv, ['veto', '--id', 'g_7:p1', '--by', lowly.id]);
  // Atomic mismatch on CLI (exit 8 / approval_expired) returns 409 approval_expired.
  plan('sysop', { approve: { rc: 8, out: '', err: 'swarmbox-sysop: approval_expired: that action is no longer waiting' } });
  r = await cmd(phone, 'POST', '/m/v1/approvals/g_7%3Ap1', { decision: 'allow' }, { stepUp: true });
  assert.equal(r.status, 409); assert.equal(code(r), 'approval_expired');
  // Studio /api/sysop/{approve,veto} pass --id and --by web and return 409 approval_expired on mismatch.
  r = await raw('POST', '/api/sysop/approve', { headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ id: 'g_7:p1' }) });
  assert.equal(r.status, 409); assert.equal(r.data.error, 'approval_expired');
  assert.deepEqual(lastCall('sysop').argv, ['approve', '--id', 'g_7:p1', '--by', 'web']);
  plan('sysop', {});
  r = await raw('POST', '/api/sysop/veto', { headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ id: 'g_7:p1' }) });
  assert.equal(r.status, 200);
  assert.deepEqual(lastCall('sysop').argv, ['veto', '--id', 'g_7:p1', '--by', 'web']);

  // ---- Questions: only the open one.
  r = await cmd(phone, 'POST', '/m/v1/questions/q9', { answer: 'main' });
  assert.equal(r.status, 409); assert.equal(code(r), 'already_decided');
  r = await cmd(phone, 'POST', '/m/v1/questions/q3', { answer: '' });
  assert.equal(code(r), 'bad_body');
  ack(await cmd(phone, 'POST', '/m/v1/questions/q3', { answer: 'main' }));
  assert.deepEqual(lastCall('sysop').argv, ['answer', '--id', 'q3', '--', 'main']);

  // ---- A summary now: 202, the sysop's summarize; its refusals.
  r = await cmd(reader, 'POST', '/m/v1/agents/t1k/summary', {});
  ack(r, 202);
  assert.deepEqual(lastCall('sysop').argv, ['summarize', 't1k']);
  r = await cmd(phone, 'POST', '/m/v1/agents/t9z/summary', {});
  assert.equal(r.status, 404); assert.equal(code(r), 'no_such_agent');
  plan('sysop', { summarize: { rc: 2, out: '{"ok": false, "err": "off", "msg": "sysop.summaries is off"}' } });
  r = await cmd(phone, 'POST', '/m/v1/agents/t1k/summary', {});
  assert.equal(r.status, 409); assert.equal(code(r), 'summaries_off');
  plan('sysop', { summarize: { rc: 3, out: '{"ok": false, "err": "not_running", "msg": "nobody makes summaries"}' } });
  r = await cmd(phone, 'POST', '/m/v1/agents/t1k/summary', {});
  assert.equal(r.status, 503); assert.equal(code(r), 'sysop_down');
  plan('sysop', {});

  // ---- Send straight to a tab: swarmbox-tabs send, the text on stdin; into a blocked agent, step-up; its refusals pass through.
  ack(await cmd(phone, 'POST', '/m/v1/agents/t1k/send', { mode: 'run', text: '-rf not an option' }));
  assert.deepEqual(lastCall('tabs').argv, ['send', 't1k', '--run', '-']);
  assert.equal(lastCall('tabs').stdin, '-rf not an option\n');
  r = await cmd(phone, 'POST', '/m/v1/agents/t1m/send', { mode: 'input', text: '{Enter}' });
  assert.equal(r.status, 403); assert.equal(code(r), 'step_up_required');
  ack(await cmd(phone, 'POST', '/m/v1/agents/t1m/send', { mode: 'input', text: '{Enter}' }, { stepUp: true }));
  assert.deepEqual(lastCall('tabs').argv, ['send', 't1m', '--input', '-']);
  // A prompt typed in the app (input to an agent not in a dialog) goes to the Studio's last-prompt bar; the answer to t1m's dialog does not.
  for (const t of terminals) hc.terminals.set(t.address, t);
  ack(await cmd(phone, 'POST', '/m/v1/agents/t1k/send', { mode: 'input', text: 'roda os testes da API' }));
  ack(await cmd(phone, 'POST', '/m/v1/agents/t1m/send', { mode: 'input', text: 'yes, allow it' }, { stepUp: true }));
  const promptsOf = async (tab) => (await (await fetch(`http://127.0.0.1:${port}/api/tabs/${tab}/prompts`)).json()).prompts;
  assert.deepEqual((await promptsOf('t1k')).map((p) => [p.text, p.src]), [['roda os testes da API', 'mobile']]);
  assert.deepEqual(await promptsOf('t1m'), []);
  hc.terminals.clear();
  r = await cmd(lowly, 'POST', '/m/v1/agents/t1k/send', { mode: 'run', text: 'hi' });
  assert.equal(code(r), 'scope_denied');
  r = await cmd(phone, 'POST', '/m/v1/agents/t9z/send', { mode: 'run', text: 'hi' });
  assert.equal(code(r), 'no_such_agent');
  r = await cmd(phone, 'POST', '/m/v1/agents/t1k/send', { mode: 'type', text: 'hi' });
  assert.equal(code(r), 'bad_body');
  for (const [err, status] of [['busy_tab', 409], ['dialog_open', 409], ['slash_refused', 422], ['no_session', 503]]) {
    plan('tabs', { send: { rc: err === 'no_session' ? 4 : 1, out: JSON.stringify({ err, msg: `the tabs say ${err}` }) } });
    r = await cmd(phone, 'POST', '/m/v1/agents/t1k/send', { mode: 'run', text: '/compact' });
    assert.equal(r.status, status, err); assert.equal(code(r), err);
  }
  plan('tabs', {});

  // ---- The Lens's screen: swarmbox-tabs screen (already redacted), no escapes, capped, 304 on the same sig.
  const long = 'y'.repeat(2500);
  const rows = Array.from({ length: 250 }, (_, i) => `row ${i}`);
  rows[240] = '\u001b[31mFAILED\u001b[0m tests/test_retry.py';
  rows[241] = 'API_KEY=[REDACTED]';
  rows[242] = long;
  fs.writeFileSync(path.join(fake, 'screen.json'), JSON.stringify({ tab: 't1k', pane: 't1k', text: rows.join('\n'), alternate: false }));
  const screenGet = (dev, q) => raw('GET', `/m/v1/agents/t1k/screen${q}`, { headers: { Authorization: `Bearer ${dev.token}` } });
  r = await screenGet(phone, '');
  assert.equal(r.status, 200, r.text);
  out('screen', r.data);
  assert.deepEqual(lastCall('tabs').argv, ['screen', 't1k', '--lines', '80']);
  assert.equal(r.data.lines.length, 80);
  r = await screenGet(phone, '?lines=200');
  out('screen', r.data);
  assert.equal(r.data.lines.length, 200);
  assert.equal(r.data.lines[190], 'FAILED tests/test_retry.py');
  assert.equal(r.data.lines[191], 'API_KEY=[REDACTED]');
  assert.equal(r.data.lines[192].length, 2000);
  assert.equal(r.data.alt_screen, false);
  const sig = r.data.sig;
  r = await screenGet(phone, `?lines=200&since=${sig}`);
  assert.equal(r.status, 304);
  assert.equal(r.text, '');
  r = await screenGet(phone, `?lines=200&since=0000000000000000`);
  assert.equal(r.status, 200);
  for (const q of ['?lines=0', '?lines=201', '?lines=x']) assert.equal(code(await screenGet(phone, q)), 'bad_request', q);
  assert.equal(code(await screenGet(reader, '')), 'scope_denied');
  r = await raw('GET', '/m/v1/agents/t9z/screen', { headers: { Authorization: `Bearer ${phone.token}` } });
  assert.equal(r.status, 404); assert.equal(code(r), 'no_such_agent');
  assert.equal(code(await raw('GET', '/m/v1/agents/t1k/screen')), 'bad_token');

  // ---- The full-screen terminal (1.4): the phone sizes the PTY through its own focused stream, renews, gives it back.
  r = await cmd(phone, 'PUT', '/m/v1/agents/t1k/size', { cols: 52, rows: 41 });
  assert.equal(r.status, 200, r.text);
  out('ack', r.data);
  assert.equal(streams.length, 1);
  assert.deepEqual([streams[0].terminal, streams[0].sizes[0], streams[0].focus], ['t1k', [52, 41], [true]]);
  r = await cmd(phone, 'PUT', '/m/v1/agents/t1k/size', { cols: 60, rows: 30 });
  assert.equal(r.status, 200, r.text);
  assert.equal(streams.length, 1, 'a renewal is the same stream');
  assert.deepEqual(streams[0].sizes.at(-1), [60, 30], 'a new size resizes it');
  // In colour (1.5): what the held stream painted, through swarmbox-tabs redact-styled (the same secrets filter).
  streams[0].paint('\u001b[1;32mok\u001b[0m API_KEY=\u001b[31mhunter2hunter2\u001b[0m\r\n$ ');
  await new Promise((resolve) => setTimeout(resolve, 50));
  r = await screenGet(phone, '');
  assert.equal(r.status, 200, r.text);
  out('screen', r.data);
  assert.equal(lastCall('tabs').argv[0], 'redact-styled');
  assert.deepEqual(r.data.lines, ['ok API_KEY=[REDACTED]', '$']);
  assert.deepEqual(r.data.styles, [[{ at: 0, len: 2, fg: 2, bold: true }, { at: 11, len: 10, fg: 1 }], []]);
  for (const bad of [{ cols: 12, rows: 30 }, { cols: 52.5, rows: 30 }, { cols: 52 }, { cols: 52, rows: 30, x: 1 }]) {
    assert.equal(code(await cmd(phone, 'PUT', '/m/v1/agents/t1k/size', bad)), 'bad_body', JSON.stringify(bad));
  }
  assert.equal(code(await cmd(phone, 'PUT', '/m/v1/agents/t9z/size', { cols: 52, rows: 41 })), 'no_such_agent');
  assert.equal(code(await cmd(reader, 'PUT', '/m/v1/agents/t1k/size', { cols: 52, rows: 41 })), 'scope_denied');
  assert.equal(code(await cmd(phone, 'PUT', '/m/v1/agents/t1k/size', { cols: 52, rows: 41 }, { header: false })), 'bad_signature');
  r = await cmd(phone, 'DELETE', '/m/v1/agents/t1k/size');
  assert.equal(r.status, 200, r.text);
  assert.equal(streams[0].closed, true, 'given back: the stream closes, herdr-core applies another stream size');
  r = await screenGet(phone, '');
  assert.equal(lastCall('tabs').argv[0], 'screen', 'given back: the plain screen again');
  assert.equal(r.data.styles, undefined);

  // ---- Voice: the WAV to the voice service as the front forwards it; its answer as a voice-result.
  const wav = Buffer.concat([Buffer.from('RIFF$\u0000\u0000\u0000WAVEfmt '), Buffer.alloc(4000, 7)]);
  const voicePath = '/m/v1/voice/audio?agent_hint=t1m';
  r = await cmd(phone, 'POST', voicePath, wav, { type: 'audio/wav' });
  assert.equal(r.status, 200, r.text);
  out('voice-result', r.data);
  assert.deepEqual([r.data.ok, r.data.state, r.data.message], [true, 'sent', null]);
  const got = heard.pop();
  assert.equal(got.url, '/voice/audio');
  assert.equal(got.headers.host, `127.0.0.1:${voicePort}`);
  assert.equal(got.headers['content-type'], 'audio/wav');
  assert.equal(got.headers.origin, undefined);
  assert.ok(got.body.equals(wav), 'the recording byte for byte');
  assert.equal(activeTab(), 't1m', 'the hint is the active tab');
  voiceAnswer = { status: 503, body: { ok: false, state: 'no_listener', message: 'Nobody is listening.' } };
  r = await cmd(phone, 'POST', '/m/v1/voice/audio', wav, { type: 'audio/wav' });
  out('voice-result', r.data);
  assert.deepEqual([r.status, r.data.ok, r.data.state, r.data.message], [200, false, 'no_listener', 'Nobody is listening.']);
  voiceAnswer = { status: 400, body: { error: 'stt_bad_audio', message: 'The audio could not be read.' } };
  r = await cmd(phone, 'POST', '/m/v1/voice/audio', wav, { type: 'audio/wav' });
  assert.equal(r.status, 400); assert.equal(code(r), 'stt_bad_audio');
  r = await cmd(phone, 'POST', '/m/v1/voice/audio', wav, { type: 'application/json' });
  assert.equal(r.status, 415);
  r = await cmd(phone, 'POST', '/m/v1/voice/audio', Buffer.alloc(2 * 1024 * 1024 + 1), { type: 'audio/wav' });
  assert.equal(r.status, 413); assert.equal(code(r), 'too_large');
  r = await cmd(phone, 'POST', '/m/v1/voice/audio', wav, { type: 'audio/wav', signedBody: Buffer.alloc(10) });
  assert.equal(code(r), 'bad_signature', 'the hash is over the raw bytes');
  r = await cmd(reader, 'POST', '/m/v1/voice/audio', wav, { type: 'audio/wav' });
  assert.equal(code(r), 'scope_denied');
  await new Promise((resolve) => voice.close(resolve));
  r = await cmd(phone, 'POST', '/m/v1/voice/audio', wav, { type: 'audio/wav' });
  assert.equal(r.status, 503); assert.equal(code(r), 'voice_unavailable');

  // ---- Summaries, step.agent_id, approval.action, client_id, and Studio sysop.queue in the snapshot.
  const studioSysop = readSysopSnapshot(terminals);
  assert.deepEqual(studioSysop.queue.map((q) => ({ id: q.id, text: q.text })), [{ id: 'g_8', text: 'check deploy logs' }]);
  r = await raw('GET', '/m/v1/snapshot', { headers: { Authorization: `Bearer ${phone.token}` } });
  out('snapshot', r.data);
  const byId = Object.fromEntries(r.data.agents.map((a) => [a.agent_id, a]));
  assert.deepEqual(byId.t1k.summary, summary('Ran the retry tests: 140 of 142 pass. It asks whether to raise the limit.'));
  assert.equal(byId.t1m.summary, null);
  assert.equal(byId.t1p.summary, null);
  const g7 = r.data.sysop.goals.find((g) => g.goal_id === 'g_7');
  assert.equal(g7.client_id, '01937d6b-4a20-7c10-8a11-123456789abc');
  assert.equal(g7.steps[0].agent_id, 't1k');
  assert.equal(r.data.pending.approvals[0].action, 'input');

  // ---- watching.json while a phone watches; a new summary is one agent.updated.
  const watching = path.join(run, 'mobile', 'watching.json');
  assert.equal(fs.existsSync(watching), false);
  const socket = (token) => {
    const ws = new WebSocket(`ws://127.0.0.1:${port}/m/v1/events/ws`, { headers: { Authorization: `Bearer ${token}` } });
    ws.frames = [];
    ws.on('message', (raw) => {
      const f = JSON.parse(String(raw));
      ws.frames.push(f);
      if (f.type === 'ping') ws.send(JSON.stringify({ type: 'pong' }));
    });
    ws.closed = new Promise((resolve) => ws.on('close', resolve));
    ws.hello = new Promise((resolve) => ws.on('message', (raw) => { if (JSON.parse(String(raw)).type === 'hello') resolve(); }));
    return ws;
  };
  const a = socket(phone.token);
  await a.hello;
  assert.equal(fs.statSync(watching).mode & 0o777, 0o600);
  assert.equal(fs.statSync(path.dirname(watching)).mode & 0o777, 0o700);
  const first = JSON.parse(fs.readFileSync(watching, 'utf8'));
  assert.deepEqual(Object.keys(first), ['until']);
  assert.ok(Math.abs(first.until - (nowS() + 30)) <= 2, JSON.stringify(first));
  // Renewed: an `until` set back in the past comes forward again on the next renewal (without waiting a second to tick).
  fs.writeFileSync(watching, JSON.stringify({ until: 0 }));
  const readUntil = () => { try { return JSON.parse(fs.readFileSync(watching, 'utf8')).until; } catch (_) { return 0; } };
  await until(() => readUntil() >= first.until);
  assert.ok(readUntil() >= first.until, 'renewed');
  const b = socket(reader.token);
  await b.hello;
  // Quiet for a sysop poll plus the journal's debounce (100 + 150 ms): what the earlier steps set going has reached `a`.
  for (let n = a.frames.length, more = true; more; n = a.frames.length) { await sleep(250); more = a.frames.length !== n; }
  a.frames.length = 0;
  fs.writeFileSync(summariesFile, JSON.stringify({ schema: 1, tabs: { t1k: summary('Tests pass now: 142 of 142. Nothing waits.') } }));
  const agentUpdated = () => a.frames.filter((f) => f.type === 'agent.updated');
  await until(() => agentUpdated().length > 0, 4000);
  // One: a second would come a sysop poll plus the journal's debounce (100 + 150 ms) later.
  await sleep(400);
  const updated = agentUpdated();
  for (const f of a.frames.filter((x) => x.seq)) out('event', f);
  assert.equal(updated.length, 1, JSON.stringify(a.frames));
  assert.equal(updated[0].data.agent_id, 't1k');
  assert.equal(updated[0].data.summary.text, 'Tests pass now: 142 of 142. Nothing waits.');
  a.close();
  await a.closed;
  await sleep(100);
  assert.equal(fs.existsSync(watching), true, 'another phone still watches');
  b.close();
  await b.closed;
  await until(() => !fs.existsSync(watching), 2000);
  assert.equal(fs.existsSync(watching), false, 'the last one closed');

  // ---- The blocked tab event: once per transition, beside the old ones (unchanged).
  const t1p = terminals[2];
  const busCalls = () => calls().filter((c) => c.name === 'bus');
  const t1pEvents = () => busCalls().map((c) => ({ argv: c.argv, body: JSON.parse(c.stdin) })).filter((e) => e.body.tab === 't1p');
  // Each step waits for the events it should bring (in order: one fake bus at a time); a step that brings none goes on at once,
  // and an extra event it wrongly brought has landed by the time the next step's own one has.
  const step = async (st, count) => {
    t1p.status = st ? { state: st } : null;
    hc.emit('hc-event', { event: { type: 'status', terminal: 't1p' } });
    await until(() => t1pEvents().length >= count, 5000);
  };
  await step('working', 1);
  await step('blocked', 2);
  await step('blocked', 2);
  await step('working', 3);
  await step('done', 4);
  await step('blocked', 5);
  await sleep(200);
  const events = t1pEvents();
  for (const e of events) {
    assert.deepEqual(e.argv, ['pub', '--allow-none', '--source', 'gateway', 'tab.events', '-']);
    assert.deepEqual(Object.keys(e.body), ['event', 'tab', 'cwd', 'agent', 'state', 'title', 'title_source']);
    assert.equal(e.body.title, 'Notes');
  }
  assert.deepEqual(events.map((e) => [e.body.event, e.body.state]),
    [['start', 'working'], ['blocked', 'blocked'], ['start', 'working'], ['status', 'done'], ['blocked', 'blocked']]);

  // ---- On shutdown watching.json goes.
  const c = socket(phone.token);
  await c.hello;
  assert.equal(fs.existsSync(watching), true);
  mobile.stop();
  await c.closed;
  assert.equal(fs.existsSync(watching), false);

  // ---- mobile.enabled=0: no command is there.
  const off = createGateway({ hc: new FakeHc(), mobile: createMobileSide({ env: { SWARMBOX_MOBILE_ENABLED: '0' } }) });
  await new Promise((resolve) => off.server.listen(0, '127.0.0.1', resolve));
  const offR = await new Promise((resolve) => {
    const q = http.request({ host: '127.0.0.1', port: off.server.address().port, method: 'POST', path: '/m/v1/sysop/goals' }, resolve);
    q.end('{}');
  });
  assert.equal(offR.statusCode, 404);
  offR.resume();
  off.shutdown();
  console.log('MOBILE_COMMANDS_OK');
} catch (err) {
  console.error(err);
  process.exitCode = 1;
} finally {
  gw.shutdown();
  try { voice.close(); } catch (_) {}
  process.exit(process.exitCode || 0);
}
"""


@unittest.skipUnless(shutil.which("node") and MODULES, "needs node and the ws module (the image's herdr-web)")
class MobileCommandsTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-mobile-commands-")
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def test_commands_screen_watching_summaries_and_the_blocked_event(self):
        web = os.path.join(self.tmp, "web")
        stage_herdr_web(web)
        os.symlink(MODULES[0], os.path.join(web, "node_modules"))
        with open(os.path.join(web, "run.mjs"), "w", encoding="utf-8") as f:
            f.write(HARNESS)
        fake = os.path.join(self.tmp, "fake")
        os.makedirs(fake)
        bins = {}
        for name in ("sysop", "tabs", "bus"):
            bins[name] = os.path.join(fake, name)
            with open(bins[name], "w", encoding="utf-8") as f:
                f.write(FAKE)
            os.chmod(bins[name], 0o755)
        home = os.path.join(self.tmp, "home")
        os.makedirs(home)
        env = {
            "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
            "HOME": home,
            "XDG_CONFIG_HOME": os.path.join(home, ".config"),
            "XDG_DATA_HOME": os.path.join(home, ".local", "share"),
            "XDG_STATE_HOME": os.path.join(home, ".local", "state"),
            "SB_RUN_DIR": os.path.join(self.tmp, "run"),
            "SWARMBOX_TEST_SYSOP_BIN": bins["sysop"],
            "SWARMBOX_TEST_TABS_BIN": bins["tabs"],
            "REAL_TABS": os.path.join(ROOT, "container", "scripts", "swarmbox-tabs.py"),
            "SWARMBOX_TEST_BUS_BIN": bins["bus"],
            "SWARMBOX_TEST_VOICE_PORT": "1",
            "FAKE_DIR": fake,
            "PYTHON": sys.executable,
            "VECTOR": os.path.join(contract.VECTORS, "command-signature.json"),
            "SWARMBOX_IMAGE_ADDONS_DIR": os.path.join(ROOT, "container", "addons"),
        }
        p = subprocess.run(["node", "--preserve-symlinks", "run.mjs"], cwd=web, env=env, capture_output=True, text=True, timeout=120)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout[-6000:], p.stderr[-6000:]))
        self.assertIn("MOBILE_COMMANDS_OK", p.stdout)
        answers = [line.split(" ", 2) for line in p.stdout.splitlines() if line.startswith("RESP ")]
        self.assertEqual({name for _, name, _ in answers}, {"meta", "error", "ack", "screen", "voice-result", "snapshot", "event"})
        for _, name, body in answers:
            self.assertEqual(contract.errors(name, json.loads(body)), [], f"{name}: {body}")

    def test_wave3_deterministic_commands_lease_and_voice_preview(self):
        web = os.path.join(self.tmp, "herdr-w3")
        stage_herdr_web(web)
        os.symlink(MODULES[0], os.path.join(web, "node_modules"))
        with open(os.path.join(web, "run_w3.mjs"), "w", encoding="utf-8") as f:
            f.write(WAVE3_HARNESS)
        fake = os.path.join(self.tmp, "fake-w3")
        os.makedirs(fake)
        bins = {}
        for name in ("sysop", "tabs", "bus"):
            bins[name] = os.path.join(fake, name)
            with open(bins[name], "w", encoding="utf-8") as f:
                f.write(FAKE)
            os.chmod(bins[name], 0o755)
        home = os.path.join(self.tmp, "home-w3")
        os.makedirs(home)
        env = {
            "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
            "HOME": home,
            "XDG_CONFIG_HOME": os.path.join(home, ".config"),
            "XDG_DATA_HOME": os.path.join(home, ".local", "share"),
            "XDG_STATE_HOME": os.path.join(home, ".local", "state"),
            "SB_RUN_DIR": os.path.join(self.tmp, "run-w3"),
            "SWARMBOX_TEST_SYSOP_BIN": bins["sysop"],
            "SWARMBOX_TEST_TABS_BIN": bins["tabs"],
            "REAL_TABS": os.path.join(ROOT, "container", "scripts", "swarmbox-tabs.py"),
            "SWARMBOX_TEST_BUS_BIN": bins["bus"],
            "SWARMBOX_TEST_VOICE_PORT": "1",
            "FAKE_DIR": fake,
            "PYTHON": sys.executable,
            "SWARMBOX_IMAGE_ADDONS_DIR": os.path.join(ROOT, "container", "addons"),
        }
        p = subprocess.run(["node", "--preserve-symlinks", "run_w3.mjs"], cwd=web, env=env, capture_output=True, text=True, timeout=120)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout[-6000:], p.stderr[-6000:]))
        self.assertIn("WAVE3_COMMANDS_OK", p.stdout)


WAVE3_HARNESS = r"""
import assert from 'node:assert/strict';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { EventEmitter } from 'node:events';
import { createGateway } from './server.mjs';
import { commandSignedText } from './mobile-auth.mjs';
import { createMobileSide } from './routes-mobile.mjs';

const { subtle } = globalThis.crypto;
const home = process.env.HOME;
const fake = process.env.FAKE_DIR;
const run = process.env.SB_RUN_DIR;
const state = path.join(home, '.local', 'state', 'swarmbox');
const nowS = () => Math.floor(Date.now() / 1000);

// Set up sysop with a pending high-risk approval (for the step-up lease security test)
const sysopRun = path.join(run, 'sysop');
fs.mkdirSync(sysopRun, { recursive: true });
fs.writeFileSync(path.join(sysopRun, 'status.json'), JSON.stringify({
  pid: process.pid, current: 'g_9', bus: 'connected',
  queue: [], settings: { autonomy: 'confirm-risky' },
}));
const goalDir = path.join(state, 'sysop', 'goals', 'g_9');
fs.mkdirSync(goalDir, { recursive: true });
fs.writeFileSync(path.join(goalDir, 'state.json'), JSON.stringify({
  state: 'running', text: 'deploy', source: 'app', created: nowS(), started: nowS(),
}));
fs.writeFileSync(path.join(goalDir, 'pending_action.json'), JSON.stringify({
  id: 'g_9:p1', mode: 'approve', kind: 'run', risk: 'high', tab: 't1k',
  command: 'rm -rf /tmp/x', deadline: nowS() + 600, reasons: ['rm'],
}));

// Set up sentinel.json with open dialogs on t1k and t2m
const sentinelFile = path.join(sysopRun, 'sentinel.json');
fs.writeFileSync(sentinelFile, JSON.stringify({
  schema: 1,
  dialogs: {
    t1k: {
      dialog_id: 'dlg_t1k_1',
      kind: 'permission',
      title: 'Run shell command',
      detail: 'git push origin main',
      risk: 'medium',
      options: [
        { option_id: 'allow_once', label: 'Allow once', key: '1', style: 'primary' },
        { option_id: 'deny', label: 'Deny', key: '3', style: 'danger' },
      ],
      fallback: null,
    },
    t2m: {
      dialog_id: 'dlg_t2m_1',
      kind: 'permission',
      title: 'Write file',
      detail: 'edit config',
      risk: 'low',
      options: [
        { option_id: 'allow_once', label: 'Allow', key: 'y', style: 'primary' },
      ],
      fallback: null,
    },
  },
  stalled: {},
  pulses: {},
}));

// Set up a parked pin on disk
const pinsDir = path.join(home, '.config', 'swarmbox');
fs.mkdirSync(pinsDir, { recursive: true });
const parkedCwd = path.join(home, 'proj');
fs.mkdirSync(parkedCwd, { recursive: true });
fs.writeFileSync(path.join(pinsDir, 'pins.json'), JSON.stringify({
  version: 1,
  pins: [
    { id: 'p_112233', title: 'parked-claude', agent: 'shell', cwd: parkedCwd, resume: 'continue', autostart: false, created_at: nowS(), updated_at: nowS() },
  ],
}));

// Fake voice server supporting /voice/audio?mode=preview
const voiceCalls = [];
let voiceReply = { status: 200, body: { ok: true, state: 'transcribed', text: 'run the tests', confidence: 0.93, risky_hint: false, message: null } };
const voiceSrv = http.createServer((req, res) => {
  const chunks = [];
  req.on('data', (c) => chunks.push(c));
  req.on('end', () => {
    voiceCalls.push({ method: req.method, url: req.url, bytes: Buffer.concat(chunks).length });
    if (req.url === '/voice/health') {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      return res.end(JSON.stringify({ ok: true }));
    }
    res.writeHead(voiceReply.status, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify(voiceReply.body));
  });
});
await new Promise((r) => voiceSrv.listen(0, '127.0.0.1', r));
const voicePort = voiceSrv.address().port;

// Fake HerdrClient supporting terminal.run, terminal.label, terminal.interrupt, terminal.kill
class FakeHc extends EventEmitter {
  constructor() {
    super();
    this.nextId = 3;
    this.calls = [];
    this.terminals = new Map([
      ['t1k', { address: 't1k', name: 'claude', cwd: home, state: 'live', status: { state: 'blocked', kind: 'permission', msg: 'push?' }, labels: { 'swarmbox.title': 'work', 'swarmbox.agent': 'claude' } }],
      ['t2m', { address: 't2m', name: 'codex', cwd: home, state: 'live', status: { state: 'blocked', kind: 'permission', msg: 'write?' }, labels: { 'swarmbox.title': 'other', 'swarmbox.agent': 'codex' } }],
    ]);
  }
  listSnapshot() { return [...this.terminals.values()]; }
  async call(method, params) {
    this.calls.push({ method, params });
    if (method === 'terminal.run') {
      const addr = `t${this.nextId++}x`;
      const term = { address: addr, name: params.name, cwd: params.cwd, state: 'live', status: { state: 'idle' }, labels: params.labels || {} };
      this.terminals.set(addr, term);
      return { terminal: term };
    }
    if (method === 'terminal.label') {
      const t = this.terminals.get(params.terminal);
      if (t) t.labels = { ...(t.labels || {}), ...(params.labels || {}) };
      return { ok: true };
    }
    if (method === 'terminal.interrupt') {
      return { ok: true };
    }
    if (method === 'terminal.kill' || method === 'terminal.remove') {
      this.terminals.delete(params.terminal);
      return { ok: true };
    }
    return { ok: true };
  }
  close() {}
}

// Fake runWorktreeCmd: clean merge for wt_clean, merge_conflict for wt_conflict
const wtCalls = [];
const wtList = [
  { id: 'wt_clean', path: '/tmp/wt-clean', branch: 'feat/clean', base: 'main', repo_root: parkedCwd, repo_name: 'proj', ahead: 2, can_merge: true, conflict_files: [], created_at: nowS() },
  { id: 'wt_conflict', path: '/tmp/wt-conflict', branch: 'feat/conflict', base: 'main', repo_root: parkedCwd, repo_name: 'proj', ahead: 1, can_merge: false, conflict_files: ['app.py'], created_at: nowS() },
];
async function fakeRunWt(args) {
  wtCalls.push(args);
  if (args[0] === 'list') return wtList;
  if (args[0] === 'merge' && args[1] === '/tmp/wt-clean') {
    return { ok: true, merged: true, branch: 'feat/clean', base: 'main', repo_root: parkedCwd };
  }
  if (args[0] === 'merge' && args[1] === '/tmp/wt-conflict') {
    const err = new Error('merge conflict with main in: app.py');
    err.code = 'merge_conflict';
    err.data = { conflict_files: ['app.py'] };
    throw err;
  }
  return { ok: true };
}

const hc = new FakeHc();
const mobile = createMobileSide({ env: { ...process.env, SWARMBOX_TEST_VOICE_PORT: String(voicePort) } });
const gw = createGateway({ hc, mobile, runWorktreeCmd: fakeRunWt, sysopPollMs: 60000, liveFallbackMs: 60000 });
await new Promise((r) => gw.server.listen(0, '127.0.0.1', r));
const port = gw.server.address().port;

async function req(method, urlPath, { body, headers = {} } = {}) {
  const raw = body === undefined ? Buffer.alloc(0) : Buffer.isBuffer(body) ? body : Buffer.from(JSON.stringify(body));
  const h = { ...headers };
  if (raw.length && !h['Content-Type']) h['Content-Type'] = 'application/json';
  return new Promise((resolve, reject) => {
    const r = http.request({ host: '127.0.0.1', port, method, path: urlPath, headers: h }, (res) => {
      const c = [];
      res.on('data', (x) => c.push(x));
      res.on('end', () => {
        const text = Buffer.concat(c).toString('utf8');
        let json = null;
        try { json = JSON.parse(text); } catch (_) {}
        resolve({ status: res.statusCode, json, text });
      });
    });
    r.on('error', reject);
    if (raw.length) r.write(raw);
    r.end();
  });
}

const b64u = (buf) => Buffer.from(buf).toString('base64url');
const sign = async (priv, text) => b64u(await subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, priv, new TextEncoder().encode(text)));

// Pair device
const kp = await subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
const pub = b64u(await subtle.exportKey('spki', kp.publicKey));
const paired = await req('POST', '/m/v1/pair', { body: { device_public_key: pub, device_name: 'Pixel', platform: 'android' } });
assert.equal(paired.status, 200);
const { device_id: deviceId, box_id: boxId } = paired.json;
const ch = await req('POST', '/m/v1/auth/challenge', { body: { device_id: deviceId } });
const tok = await req('POST', '/m/v1/auth/token', {
  body: { device_id: deviceId, nonce: ch.json.nonce, signature: await sign(kp.privateKey, `${ch.json.nonce}.${deviceId}.${boxId}`) },
});
const access = tok.json.access_token;

let keySeq = 0;
async function cmd(method, urlPath, { body, stepUp = false, contentType } = {}) {
  const raw = body === undefined ? Buffer.alloc(0) : Buffer.isBuffer(body) ? body : Buffer.from(JSON.stringify(body));
  const key = `w3key${String(++keySeq).padStart(17, '0')}`;
  const ts = nowS();
  const sig = await sign(kp.privateKey, commandSignedText({ method, path: urlPath, body: raw, key, ts, deviceId, boxId }));
  const sigHeader = `v1 ts=${ts} key=${key}${stepUp ? ' step_up=1' : ''} sig=${sig}`;
  const headers = { Authorization: `Bearer ${access}`, 'X-SB-Signature': sigHeader };
  if (contentType) headers['Content-Type'] = contentType;
  return req(method, urlPath, { body: raw, headers });
}

const callsLog = () => {
  try {
    return fs.readFileSync(path.join(fake, 'calls.jsonl'), 'utf8').trim().split('\n').filter(Boolean).map((l) => JSON.parse(l));
  } catch (_) { return []; }
};
const auditLines = () => fs.readFileSync(path.join(state, 'sysop', 'events.jsonl'), 'utf8').trim().split('\n').filter(Boolean).map((l) => JSON.parse(l));

// 1. Deterministic POST /m/v1/agents, rename, interrupt, close (0 sysop calls)
let r = await cmd('POST', '/m/v1/agents', { body: { kind: 'shell', cwd: '~', title: 'quick-shell' } });
assert.equal(r.status, 201, r.text);
assert.equal(r.json.ok, true);
assert.match(r.json.agent_id, /^t[0-9a-z]+$/);
const createdId = r.json.agent_id;

r = await cmd('POST', `/m/v1/agents/${createdId}/rename`, { body: { title: 'renamed-shell' } });
assert.equal(r.status, 200, r.text);
assert.equal(hc.terminals.get(createdId).labels['swarmbox.title'], 'renamed-shell');

r = await cmd('POST', `/m/v1/agents/${createdId}/interrupt`, { body: {} });
assert.equal(r.status, 200, r.text);
assert.ok(hc.calls.some((c) => c.method === 'terminal.interrupt' && c.params.terminal === createdId));

r = await cmd('POST', `/m/v1/agents/${createdId}/close`, { body: {} });
assert.equal(r.status, 200, r.text);
assert.equal(hc.terminals.has(createdId), false);

// 1b. POST /m/v1/agents with new_folder (1.18): the folder made (git init in it), then the tab there; all or nothing
r = await cmd('POST', '/m/v1/agents', { body: { kind: 'claude', cwd: '~/clients/acme-landing', new_folder: { git_init: true } } });
assert.equal(r.status, 201, r.text);
const inNew = hc.terminals.get(r.json.agent_id);
assert.equal(inNew.cwd, path.join(home, 'clients', 'acme-landing'));
assert.ok(fs.statSync(path.join(home, 'clients', 'acme-landing', '.git')).isDirectory());
const madeAudit = auditLines().filter((e) => e.event === 'mobile.agent.create').pop();
assert.ok(JSON.stringify(madeAudit).includes('"git_init":true'), JSON.stringify(madeAudit));
r = await cmd('POST', '/m/v1/agents', { body: { kind: 'shell', cwd: '~/clients/acme-landing', new_folder: { git_init: false } } });
assert.equal(r.status, 409, r.text);
assert.equal(r.json.error.code, 'folder_exists');
for (const bad of [
  { kind: 'claude', new_folder: { git_init: true } },
  { kind: 'claude', cwd: '~/clients/x', new_folder: { git_init: true }, worktree_choice: 'new' },
  { kind: 'claude', cwd: '~/clients/x', new_folder: { git_init: 'yes' } },
  { kind: 'claude', cwd: '~/clients/x', new_folder: { git_init: true, template: 'react' } },
]) {
  r = await cmd('POST', '/m/v1/agents', { body: bad });
  assert.equal(r.status, 400, JSON.stringify(bad));
  assert.equal(r.json.error.code, 'bad_body');
}
assert.equal(fs.existsSync(path.join(home, 'clients', 'x')), false, 'a refused body makes nothing');
// the tab does not open: the folder goes with it
const hcCall = hc.call;
hc.call = async (method, params) => { if (method === 'terminal.run') throw new Error('herdr is not answering'); return hcCall.call(hc, method, params); };
r = await cmd('POST', '/m/v1/agents', { body: { kind: 'shell', cwd: '~/teams/red/api', new_folder: { git_init: true } } });
hc.call = hcCall;
assert.equal(r.status >= 500, true, r.text);
assert.equal(fs.existsSync(path.join(home, 'teams')), false, 'no folder without its tab');

// 2. Deterministic POST /m/v1/parked/:pin_id/wake
r = await cmd('POST', '/m/v1/parked/p_112233/wake', { body: {} });
assert.equal(r.status, 200, r.text);
assert.equal(r.json.ok, true);
assert.equal(r.json.already_live, false);
assert.match(r.json.agent_id, /^t[0-9a-z]+$/);
const wokeId = r.json.agent_id;
r = await cmd('POST', '/m/v1/parked/p_112233/wake', { body: {} });
assert.equal(r.status, 200, r.text);
assert.equal(r.json.already_live, true);
assert.equal(r.json.agent_id, wokeId);

// 3. Deterministic POST /m/v1/worktrees/:id/merge (clean + conflict without dirtying repo)
r = await cmd('POST', '/m/v1/worktrees/wt_clean/merge', { body: {} });
assert.equal(r.status, 200, r.text);
assert.equal(r.json.ok, true);
assert.equal(r.json.merged, true);
assert.equal(r.json.conflict, false);
assert.deepEqual(r.json.files, []);

r = await cmd('POST', '/m/v1/worktrees/wt_conflict/merge', { body: {} });
assert.equal(r.status, 200, r.text);
assert.equal(r.json.ok, false);
assert.equal(r.json.merged, false);
assert.equal(r.json.conflict, true);
assert.deepEqual(r.json.files, ['app.py']);

// 4. Deterministic POST /m/v1/sysop/reset and PATCH /m/v1/sysop/config
r = await cmd('POST', '/m/v1/sysop/reset', { body: {} });
assert.equal(r.status, 200, r.text);
assert.equal(r.json.ok, true);

r = await cmd('PATCH', '/m/v1/sysop/config', { body: { autonomy: 'confirm-all' } });
assert.equal(r.status, 200, r.text);
assert.equal(r.json.ok, true);
const snapAfterCfg = await req('GET', '/m/v1/snapshot', { headers: { Authorization: `Bearer ${access}` } });
assert.equal(snapAfterCfg.status, 200);
assert.equal(snapAfterCfg.json.sysop.autonomy, 'confirm-all');

r = await cmd('PATCH', '/m/v1/sysop/config', { body: { autonomy: 'bogus' } });
assert.equal(r.status, 400);
assert.equal(r.json.error.code, 'bad_body');

// Verify 0 calls to swarmbox-sysop CLI for all deterministic operations above!
assert.equal(callsLog().filter((c) => c.name === 'sysop').length, 0, 'deterministic ops must not invoke sysop brain');

// 5. POST /m/v1/agents/:id/dialog/:option_id + 30s step-up lease + SECURITY INVARIANT
// Without step_up=1 -> 403 step_up_required
r = await cmd('POST', '/m/v1/agents/t1k/dialog/allow_once', { body: { dialog_id: 'dlg_t1k_1' }, stepUp: false });
assert.equal(r.status, 403, r.text);
assert.equal(r.json.error.code, 'step_up_required');

// With step_up=1 but mismatched dialog_id -> 409 dialog_expired (no lease granted)
r = await cmd('POST', '/m/v1/agents/t1k/dialog/allow_once', { body: { dialog_id: 'dlg_stale_99' }, stepUp: true });
assert.equal(r.status, 409, r.text);
assert.equal(r.json.error.code, 'dialog_expired');

// With step_up=1 and matching dialog_id -> 200 ok + grants 30s lease for (deviceId, t1k)
r = await cmd('POST', '/m/v1/agents/t1k/dialog/allow_once', { body: { dialog_id: 'dlg_t1k_1' }, stepUp: true });
assert.equal(r.status, 200, r.text);
assert.equal(r.json.ok, true);

// Follow-up dialog & send on SAME (deviceId, t1k) WITHOUT step_up=1 -> 200 ok via lease!
r = await cmd('POST', '/m/v1/agents/t1k/dialog/deny', { body: { dialog_id: 'dlg_t1k_1' }, stepUp: false });
assert.equal(r.status, 200, r.text);
r = await cmd('POST', '/m/v1/agents/t1k/send', { body: { mode: 'input', text: '1' }, stepUp: false });
assert.equal(r.status, 200, r.text);

// Follow-up dialog on DIFFERENT agent (t2m) WITHOUT step_up=1 -> 403 step_up_required!
r = await cmd('POST', '/m/v1/agents/t2m/dialog/allow_once', { body: { dialog_id: 'dlg_t2m_1' }, stepUp: false });
assert.equal(r.status, 403, r.text);
assert.equal(r.json.error.code, 'step_up_required');

// SECURITY TEST: Active dialog lease on (deviceId, t1k) MUST NOT authorize POST /m/v1/approvals/:id (risk=high)!
r = await cmd('POST', '/m/v1/approvals/g_9%3Ap1', { body: { decision: 'allow' }, stepUp: false });
assert.equal(r.status, 403, r.text);
assert.equal(r.json.error.code, 'step_up_required');

// 6. POST /m/v1/voice/transcribe (preview mode: returns text + confidence, no goal published) + meta capability
const metaRes = await req('GET', '/m/v1/meta');
assert.equal(metaRes.status, 200);
assert.ok(metaRes.json.capabilities.includes('voice.box_stt'), 'meta missing voice.box_stt');
assert.ok(metaRes.json.capabilities.includes('voice.transcribe'), 'meta missing voice.transcribe');

const fakeWav = Buffer.from('RIFFxxxxWAVEfmt ');
r = await cmd('POST', '/m/v1/voice/transcribe', { body: fakeWav, contentType: 'audio/wav' });
assert.equal(r.status, 200, r.text);
assert.equal(r.json.ok, true);
assert.equal(r.json.text, 'run the tests');
assert.equal(r.json.confidence, 0.93);
assert.equal(r.json.risky_hint, false);
assert.equal(r.json.state, 'transcribed');
assert.equal(voiceCalls[voiceCalls.length - 1].url, '/voice/audio?mode=preview');

voiceReply = { status: 200, body: { ok: false, state: 'nothing_heard', text: '', confidence: 0.0, risky_hint: false, message: 'Nothing heard.' } };
r = await cmd('POST', '/m/v1/voice/transcribe', { body: fakeWav, contentType: 'audio/wav' });
assert.equal(r.status, 200, r.text);
assert.equal(r.json.ok, false);
assert.equal(r.json.state, 'nothing_heard');
assert.equal(r.json.text, '');
assert.equal(r.json.confidence, 0);

// Verify audit entries were recorded for all deterministic mutations
const audited = new Set(auditLines().map((e) => e.event));
for (const ev of ['mobile.agent.create', 'mobile.agent.rename', 'mobile.agent.interrupt', 'mobile.agent.close',
  'mobile.parked.wake', 'mobile.worktree.merge', 'mobile.sysop.reset', 'mobile.sysop.config', 'mobile.dialog.respond']) {
  assert.ok(audited.has(ev), `missing audit event ${ev}`);
}

voiceSrv.close();
gw.shutdown();
console.log('WAVE3_COMMANDS_OK');
"""


@unittest.skipUnless(os.path.isdir(SYSOP_LIB), "needs the sysop addon")
class AutonameIgnoresBlockedTests(unittest.TestCase):
    """The gateway's new `blocked` tab event is not one autoname acts on (it takes start, turn, status and cwd)."""

    def test_blocked_is_ignored(self):
        if SYSOP_LIB not in sys.path:
            sys.path.insert(0, SYSOP_LIB)
        from swarmbox_sysop import autoname  # noqa: E402

        class Tabs:
            def __getattr__(self, name):
                raise AssertionError("autoname read the tabs for a blocked event: %s" % name)

        tmp = tempfile.mkdtemp(prefix="swarmbox-test-autoname-blocked-")
        self.addCleanup(shutil.rmtree, tmp, True)
        named = []
        namer = autoname.AutoNamer(bus=None, paths=None, tabs=Tabs(), namer=lambda *a, **k: named.append(a) or "X",
                                   clock=lambda: 1000.0, requests=lambda agent, cwd: [])
        body = {"event": "blocked", "tab": "t1", "cwd": tmp, "agent": "claude", "state": "blocked", "title": "", "title_source": ""}
        self.assertIsNone(namer.handle_event({"body": body}))
        self.assertEqual(named, [])


if __name__ == "__main__":
    unittest.main(verbosity=2)
