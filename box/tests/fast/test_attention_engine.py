"""Wave 4 Attention Engine, Push Dispatcher, Read-Sync & N4 Briefing tests.

Verifies end-to-end through the real createGateway() on 127.0.0.1:0:
  - Reading a tab on Web Studio (/ws/events presence) emits `read.synced` to Mobile immediately (< 2s)
    and projects `seen_seq` + `seen_agents` on GET /m/v1/snapshot; Mobile `ack` syncs `seen_seq`.
  - P1 dialog resolved within grace emits 0 pushes; P1 dialog viewed in foreground emits 0 pushes;
    P1 dialog unresolved & unviewed emits 1 push and auto-revokes on resolution.
  - 3 P2 long-task completions within coalescing window emit exactly 1 consolidated push; P3 short tasks emit 0 pushes.
  - P0 high-risk approval dispatches immediately (bypass_dnd=true) with a `cancel`-only token bound to `approval_id`:
      * `cancel`-only token CANNOT `allow` (403 scope_denied) and CANNOT veto a different approval_id.
      * `cancel`-only token CAN veto the bound approval_id once (replay rejected) and emits `notification.revoked`.
      * Resolving a P0 approval on Web Studio (POST /api/sysop/veto) emits silent `notification.revoked`.
  - Pluggable HTTP push relay (SWARMBOX_PUSH_RELAY_URL) + POST /m/v1/push/register delivers real HTTP POSTs.
  - GET /m/v1/briefing (?since=<seq>) and `sysop.notify` (from system_events.jsonl) conform to v1.6 contracts.

Run: python3 tests/fast/test_attention_engine.py
"""
import json
import os
import shutil
import stat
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

FAKE_SYSOP = """#!/usr/bin/env python3
import glob, json, os, sys
log = os.environ["FAKE_SYSOP_LOG"]
with open(log, "a", encoding="utf-8") as f:
    f.write(json.dumps(sys.argv[1:]) + "\\n")
goals_dir = os.path.join(os.environ["XDG_STATE_HOME"], "swarmbox", "sysop", "goals")
if len(sys.argv) >= 2 and sys.argv[1] in ("approve", "veto"):
    for pfile in glob.glob(os.path.join(goals_dir, "*", "pending_action.json")):
        os.remove(pfile)
    print("ok")
    sys.exit(0)
print("ok")
"""

HARNESS = r"""
import assert from 'node:assert/strict';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { EventEmitter } from 'node:events';
import WebSocket from 'ws';
import { createGateway } from './server.mjs';
import { createMobileSide } from './routes-mobile.mjs';

const { subtle } = globalThis.crypto;
const home = process.env.HOME;
const stateSysop = path.join(process.env.XDG_STATE_HOME, 'swarmbox', 'sysop');
const runSysop = path.join(process.env.SB_RUN_DIR, 'sysop');
fs.mkdirSync(stateSysop, { recursive: true });
fs.mkdirSync(runSysop, { recursive: true });

// Keep sysop "up" in run/sysop/status.json so readSysopSnapshot sees goals, pending_action.json, and system_events.jsonl.
fs.writeFileSync(path.join(runSysop, 'status.json'), JSON.stringify({
  pid: process.pid,
  bus: 'connected',
  state: 'idle',
  current: '',
  sentence: '',
  settings: { autonomy: 'confirm-risky' },
}));

let terminals = [
  { address: 't1', name: 'claude', title: 'auth', cwd: `${home}/api`, state: 'live', argv: ['claude'],
    foreground: { name: 'claude', cwd: `${home}/api` }, labels: { 'swarmbox.title': 'Auth PKCE' },
    status: { app: 'claude-code', state: 'idle', msg: '' }, status_ms: 1796032682000, created_ms: 1 },
  { address: 't2', name: 'claude', title: 'billing', cwd: `${home}/api`, state: 'live', argv: ['claude'],
    foreground: { name: 'claude', cwd: `${home}/api` }, labels: { 'swarmbox.title': 'Billing' },
    status: { app: 'claude-code', state: 'idle', msg: '' }, status_ms: 1796032682000, created_ms: 2 },
  { address: 't3', name: 'claude', title: 'docs', cwd: `${home}/api`, state: 'live', argv: ['claude'],
    foreground: { name: 'claude', cwd: `${home}/api` }, labels: { 'swarmbox.title': 'Docs' },
    status: { app: 'claude-code', state: 'idle', msg: '' }, status_ms: 1796032682000, created_ms: 3 },
];

class FakeHc extends EventEmitter {
  constructor() { super(); this.proc = {}; }
  listSnapshot() { return terminals; }
  async call() { return { terminals }; }
  close() {}
}

// Local mock push relay to prove SWARMBOX_PUSH_RELAY_URL HTTP POST works E2E.
const relayReceived = [];
const relayServer = http.createServer((req, res) => {
  const chunks = [];
  req.on('data', (c) => chunks.push(c));
  req.on('end', () => {
    try { relayReceived.push(JSON.parse(Buffer.concat(chunks).toString('utf8'))); } catch (_) {}
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end('{"ok":true}');
  });
});
await new Promise((resolve) => relayServer.listen(0, '127.0.0.1', resolve));
const relayPort = relayServer.address().port;

const hc = new FakeHc();
let clock = Date.now();
const pushes = [];
const mobile = createMobileSide({
  now: () => clock,
  version: '0.9.0',
  beatMs: 5000,
  log: () => {},
  p1GraceMs: 80,
  p2CoalesceMs: 80,
  longTaskMs: 120_000,
  relayUrl: `http://127.0.0.1:${relayPort}/push`,
  onPush: (p) => pushes.push(p),
});
const gw = createGateway({ hc, mobile, sysopPollMs: 60 });
await new Promise((resolve) => gw.server.listen(0, '127.0.0.1', resolve));
const port = gw.server.address().port;
const out = (schema, data) => console.log(`RESP ${schema} ${JSON.stringify(data)}`);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function call(method, p, body, headers = {}) {
  return new Promise((resolve, reject) => {
    const h = { 'Content-Type': 'application/json', ...headers };
    const r = http.request({ host: '127.0.0.1', port, method, path: p, headers: h }, (res) => {
      let text = '';
      res.on('data', (c) => { text += c; });
      res.on('end', () => {
        let data = null;
        try { data = JSON.parse(text); } catch (_) { data = text; }
        resolve({ status: res.statusCode, data });
      });
    });
    r.on('error', reject);
    r.end(body === undefined ? undefined : JSON.stringify(body));
  });
}

function openMobileWs(token) {
  const ws = new WebSocket(`ws://127.0.0.1:${port}/m/v1/events/ws`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  ws.frames = [];
  ws.on('error', () => {});
  ws.on('message', (raw) => {
    const f = JSON.parse(String(raw));
    ws.frames.push(f);
    out(f.seq ? 'event' : 'frame', f);
  });
  ws.next = async (pred, ms = 2000) => {
    const until = Date.now() + ms;
    for (;;) {
      const f = ws.frames.find(pred);
      if (f) return f;
      if (Date.now() > until) throw new Error(`timeout waiting for frame; got ${JSON.stringify(ws.frames)}`);
      await sleep(15);
    }
  };
  return ws;
}

function openStudioWs() {
  const ws = new WebSocket(`ws://127.0.0.1:${port}/ws/events`, {
    headers: { Origin: `http://127.0.0.1:${port}` },
  });
  ws.ready = new Promise((resolve, reject) => {
    ws.on('open', resolve);
    ws.on('error', reject);
  });
  return ws;
}

async function waitFor(pred, ms = 2000, msg = 'condition') {
  const until = Date.now() + ms;
  for (;;) {
    if (pred()) return;
    if (Date.now() > until) throw new Error(`timeout waiting for ${msg}`);
    await sleep(15);
  }
}

function writeSentinel(obj) {
  const file = path.join(runSysop, 'sentinel.json');
  const tmp = `${file}.${Date.now()}.${Math.random().toString(16).slice(2)}.tmp`;
  fs.writeFileSync(tmp, JSON.stringify({ schema: 1, ...obj }));
  fs.renameSync(tmp, file);
}

function writePending(pendingObj, goalId = 'g42') {
  const gdir = path.join(stateSysop, 'goals', goalId);
  fs.mkdirSync(gdir, { recursive: true });
  const nowSec = Math.floor(Date.now() / 1000);
  fs.writeFileSync(path.join(gdir, 'state.json'), JSON.stringify({
    id: goalId,
    source: 'app',
    prompt: 'check staging',
    state: pendingObj ? 'waiting_approval' : 'running',
    started: nowSec - 5,
    created: nowSec - 5,
  }));
  const pfile = path.join(gdir, 'pending_action.json');
  if (!pendingObj) {
    if (fs.existsSync(pfile)) fs.unlinkSync(pfile);
  } else {
    fs.writeFileSync(pfile, JSON.stringify(pendingObj));
  }
  fs.writeFileSync(path.join(runSysop, 'status.json'), JSON.stringify({
    pid: process.pid,
    bus: 'connected',
    state: pendingObj ? 'allow?' : 'idle',
    current: goalId,
    sentence: '',
    settings: { autonomy: 'confirm-risky' },
  }));
}

try {
  // Pair a device and log in.
  const pair = await subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
  const spki = Buffer.from(await subtle.exportKey('spki', pair.publicKey)).toString('base64url');
  const sign = async (m) => Buffer.from(await subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, pair.privateKey, new TextEncoder().encode(m))).toString('base64url');
  const { device_id: deviceId, box_id: boxId } = (await call('POST', '/m/v1/pair', { device_public_key: spki, device_name: 'Phone', platform: 'android' })).data;
  const c = (await call('POST', '/m/v1/auth/challenge', { device_id: deviceId })).data;
  const token = (await call('POST', '/m/v1/auth/token', {
    device_id: deviceId, nonce: c.nonce, signature: await sign(`${c.nonce}.${deviceId}.${boxId}`),
  })).data.access_token;
  const authHdr = { Authorization: `Bearer ${token}` };

  // 0. Check /m/v1/meta advertises 'briefing' and 'push.relay' + register push token.
  const metaRes = await call('GET', '/m/v1/meta');
  assert.equal(metaRes.status, 200);
  out('meta', metaRes.data);
  assert.ok(metaRes.data.capabilities.includes('briefing'), 'meta missing briefing');
  assert.ok(metaRes.data.capabilities.includes('push.relay'), 'meta missing push.relay');

  const regRes = await call('POST', '/m/v1/push/register', { token: 'fcm-test-token-123', platform: 'android' }, authHdr);
  assert.equal(regRes.status, 200);
  assert.equal(regRes.data.registered, true);

  // Connect Mobile WS and Web Studio WS.
  const mws = openMobileWs(token);
  const hello = await mws.next((f) => f.type === 'hello');
  const sws = openStudioWs();
  await sws.ready;

  // 1. Reading a tab on Web Studio emits `read.synced` to Mobile immediately (< 2s) and projects seen_seq/seen_agents.
  const t0 = Date.now();
  sws.send(JSON.stringify({ type: 'presence', state: 'foreground', agent_id: 't1' }));
  const synced = await mws.next((f) => f.type === 'read.synced' && f.seen_agents && f.seen_agents.t1);
  assert.ok(Date.now() - t0 < 2000, 'read.synced took >= 2s');
  assert.ok(synced.seen_agents.t1, 'seen_agents missing t1');

  const snapRes = await call('GET', '/m/v1/snapshot', undefined, authHdr);
  assert.equal(snapRes.status, 200);
  out('snapshot', snapRes.data);
  assert.ok(snapRes.data.seen_agents && snapRes.data.seen_agents.t1, 'snapshot missing seen_agents.t1');

  // Mobile ack advances seen_seq and broadcasts read.synced.
  const ackSeq = `${mobile.epoch}:99`;
  mws.send(JSON.stringify({ type: 'ack', seq: ackSeq }));
  const ackSynced = await mws.next((f) => f.type === 'read.synced' && f.seen_seq === ackSeq);
  assert.equal(ackSynced.seen_seq, ackSeq);

  // Put Web Studio in background so P1 tests are not suppressed by studio presence.
  sws.send(JSON.stringify({ type: 'presence', state: 'background' }));
  await sleep(30);

  // 2a. P1 dialog resolved within grace window -> 0 pushes!
  pushes.length = 0;
  writeSentinel({
    dialogs: {
      t2: {
        dialog_id: 'dlg_fast_1',
        kind: 'permission',
        title: 'Run tests',
        detail: 'pytest -q',
        risk: 'medium',
        options: [{ id: 'allow', label: 'Allow', style: 'primary' }],
        fallback: null,
      },
    },
  });
  mobile.journal.update();
  await sleep(10); // < p1GraceMs (80ms)
  writeSentinel({ dialogs: {} });
  mobile.journal.update();
  await sleep(120); // wait past grace (a push would fire from the grace timer, which expires first)
  assert.equal(pushes.length, 0, `fast-resolved P1 dialog should emit 0 pushes, got ${JSON.stringify(pushes)}`);

  // 2b. P1 dialog while Mobile is foreground viewing that agent_id -> 0 pushes!
  mws.send(JSON.stringify({ type: 'presence', state: 'foreground', agent_id: 't2' }));
  await sleep(20);
  writeSentinel({
    dialogs: {
      t2: {
        dialog_id: 'dlg_viewed_1',
        kind: 'permission',
        title: 'Viewed dialog',
        detail: 'git status',
        risk: 'medium',
        options: [{ id: 'allow', label: 'Allow', style: 'primary' }],
        fallback: null,
      },
    },
  });
  mobile.journal.update();
  await sleep(130); // past grace
  assert.equal(pushes.length, 0, `foreground-viewed P1 dialog should emit 0 pushes, got ${JSON.stringify(pushes)}`);
  // Clear dialog and background mobile.
  writeSentinel({ dialogs: {} });
  mobile.journal.update();
  mws.send(JSON.stringify({ type: 'presence', state: 'background' }));
  await sleep(20);

  // 2c. P1 dialog unviewed & unresolved past grace -> 1 P1 push, then resolving emits notification.revoked!
  writeSentinel({
    dialogs: {
      t2: {
        dialog_id: 'dlg_slow_1',
        kind: 'permission',
        title: 'Deploy check',
        detail: 'npm test',
        risk: 'medium',
        options: [{ id: 'allow', label: 'Allow', style: 'primary' }],
        fallback: null,
      },
    },
  });
  mobile.journal.update();
  await waitFor(() => pushes.some((p) => p.type === 'push' && p.severity === 'p1' && p.target_id === 'dlg_slow_1'), 1000, 'P1 push');
  writeSentinel({ dialogs: {} });
  mobile.journal.update();
  await waitFor(() => pushes.some((p) => p.type === 'notification.revoked' && p.target_id === 'dlg_slow_1'), 1000, 'P1 dialog revocation');

  // 3. 3 P2 long-task completions within coalescing window -> exactly 1 consolidated push!
  pushes.length = 0;
  for (const t of terminals) t.status = { app: 'claude-code', state: 'working', msg: 'building' };
  mobile.journal.update();
  // Advance virtual clock by 3 minutes (>= longTaskMs = 2 min)
  clock += 180_000;
  for (const t of terminals) t.status = { app: 'claude-code', state: 'done', msg: 'all green' };
  mobile.journal.update();
  await waitFor(() => pushes.length >= 1, 1000, 'coalesced P2 push');
  await sleep(100); // past another coalescing window: no second push
  const p2Pushes = pushes.filter((p) => p.type === 'push' && p.severity === 'p2');
  assert.equal(p2Pushes.length, 1, `expected 1 coalesced P2 push, got ${JSON.stringify(p2Pushes)}`);
  assert.equal(p2Pushes[0].count, 3, `expected count=3, got ${p2Pushes[0].count}`);

  // P3 short task (< 2 min) -> 0 pushes!
  pushes.length = 0;
  terminals[0].status = { app: 'claude-code', state: 'working', msg: 'quick lint' };
  mobile.journal.update();
  clock += 10_000; // 10s < 120s
  terminals[0].status = { app: 'claude-code', state: 'done', msg: 'lint ok' };
  mobile.journal.update();
  await sleep(130); // past the coalescing window a P2 would wait
  assert.equal(pushes.length, 0, `short P3 task should emit 0 pushes, got ${JSON.stringify(pushes)}`);

  // 4a. P0 high-risk approval -> immediate push (bypass_dnd=true) with cancel-only token.
  pushes.length = 0;
  writePending({
    id: 'apr_web_veto_1',
    mode: 'approve',
    kind: 'run',
    risk: 'high',
    tab: 't1',
    text: 'rm -rf tmp/test-db',
    deadline: Math.floor(clock / 1000) + 120,
    reasons: ['destructive'],
  });
  mobile.journal.update();
  await waitFor(() => pushes.some((p) => p.type === 'push' && p.severity === 'p0' && p.approval_id === 'apr_web_veto_1'), 1000, 'P0 push');
  const p0Push = pushes.find((p) => p.type === 'push' && p.severity === 'p0' && p.approval_id === 'apr_web_veto_1');
  assert.equal(p0Push.bypass_dnd, true);
  const cancelToken1 = p0Push.actions[0].cancel_token;
  assert.ok(cancelToken1 && cancelToken1.startsWith('cncl_'));

  // Cancel-only token MUST NEVER permit `allow`!
  const allowAttempt = await call('POST', '/m/v1/approvals/apr_web_veto_1', { decision: 'allow' }, { 'X-SB-Cancel-Token': cancelToken1 });
  assert.equal(allowAttempt.status, 403);
  assert.equal(allowAttempt.data.error.code, 'scope_denied');

  // Cancel-only token MUST NEVER apply to a different approval_id!
  const wrongIdAttempt = await call('POST', '/m/v1/approvals/apr_other_999', { decision: 'cancel' }, { 'X-SB-Cancel-Token': cancelToken1 });
  assert.equal(wrongIdAttempt.status, 403);
  assert.equal(wrongIdAttempt.data.error.code, 'scope_denied');

  // Resolving P0 on Web Studio (POST /api/sysop/veto) emits silent `notification.revoked`!
  const webVeto = await call(
    'POST',
    '/api/sysop/veto',
    { id: 'apr_web_veto_1' },
    { Origin: `http://127.0.0.1:${port}`, Host: `127.0.0.1:${port}` },
  );
  assert.equal(webVeto.status, 200);
  await waitFor(() => pushes.some((p) => p.type === 'notification.revoked' && p.target_id === 'apr_web_veto_1'), 1000, 'P0 web revocation');
  const rev = pushes.find((p) => p.type === 'notification.revoked' && p.target_id === 'apr_web_veto_1');
  assert.equal(rev.silent, true);

  // 4b. Second P0 approval vetoed directly via Lock Screen `cancel`-only token (single-use).
  pushes.length = 0;
  writePending({
    id: 'apr_lockscreen_2',
    mode: 'approve',
    kind: 'run',
    risk: 'high',
    tab: 't1',
    text: 'git push --force',
    deadline: Math.floor(clock / 1000) + 120,
    reasons: ['force push'],
  });
  mobile.journal.update();
  const p0Push2 = pushes.find((p) => p.type === 'push' && p.severity === 'p0' && p.approval_id === 'apr_lockscreen_2');
  const cancelToken2 = p0Push2.actions[0].cancel_token;
  const cancelOk = await call('POST', '/m/v1/approvals/apr_lockscreen_2', { decision: 'cancel' }, { Authorization: `Cancel ${cancelToken2}` });
  assert.equal(cancelOk.status, 200);
  assert.ok(pushes.some((p) => p.type === 'notification.revoked' && p.target_id === 'apr_lockscreen_2'));
  // Replay of used cancel token is rejected (401 bad_token).
  const replay = await call('POST', '/m/v1/approvals/apr_lockscreen_2', { decision: 'cancel' }, { Authorization: `Cancel ${cancelToken2}` });
  assert.equal(replay.status, 401);

  // Verify HTTP push relay actually received POSTed dispatches.
  await waitFor(() => relayReceived.length >= 2, 1000, 'HTTP push relay receipt');
  assert.ok(relayReceived.some((r) => r.type === 'notification.revoked'), 'relay did not receive notification.revoked');

  // 5. GET /m/v1/briefing (?since=<seq>) conforms to v1.6 briefing.schema.json & feeds sysop.sentence <= 160 chars.
  terminals[0].status = { app: 'claude-code', state: 'working', msg: 'running tests' };
  terminals[1].status = { app: 'claude-code', state: 'done', msg: 'migrated oauth' };
  writePending({
    id: 'apr_briefing_3',
    mode: 'approve',
    kind: 'run',
    risk: 'high',
    tab: 't1',
    text: 'drop staging table',
    deadline: Math.floor(clock / 1000) + 120,
    reasons: ['destructive'],
  });
  mobile.journal.update();
  const briefRes = await call('GET', `/m/v1/briefing?since=${encodeURIComponent(hello.head_seq)}`, undefined, authHdr);
  assert.equal(briefRes.status, 200);
  out('briefing', briefRes.data);
  assert.ok(briefRes.data.headline.length > 0 && briefRes.data.headline.length <= 160);
  assert.equal(briefRes.data.since_seq, hello.head_seq);
  assert.ok(briefRes.data.needs_you.some((x) => x.kind === 'approval' && x.id === 'apr_briefing_3'));
  assert.ok(briefRes.data.working.some((x) => x.agent_id === 't1'));
  assert.ok(briefRes.data.completed.some((x) => x.agent_id === 't2'));

  // When sysop is idle (empty sentence), sysop.sentence is fed with the N4 briefing headline (<= 160 chars).
  fs.writeFileSync(path.join(runSysop, 'status.json'), JSON.stringify({
    pid: process.pid,
    bus: 'connected',
    state: 'idle',
    current: '',
    sentence: '',
    settings: { autonomy: 'confirm-risky' },
  }));
  fs.writeFileSync(path.join(stateSysop, 'goals', 'g42', 'state.json'), JSON.stringify({
    id: 'g42',
    source: 'app',
    prompt: 'check staging',
    state: 'done',
    started: Math.floor(Date.now() / 1000) - 60,
    ended: Math.floor(Date.now() / 1000) - 30,
  }));
  const snapWithSentence = await call('GET', '/m/v1/snapshot', undefined, authHdr);
  assert.ok(snapWithSentence.data.sysop.sentence.length > 0 && snapWithSentence.data.sysop.sentence.length <= 160);
  assert.ok(snapWithSentence.data.sysop.sentence.includes('finished') || snapWithSentence.data.sysop.sentence.includes('working'));

  // 6. sysop.notify from system_events.jsonl projects into mobile-journal.mjs and routes P0/P2 pushes.
  pushes.length = 0;
  const nowSec = Math.floor(clock / 1000);
  fs.writeFileSync(
    path.join(stateSysop, 'system_events.jsonl'),
    [
      JSON.stringify({ id: 'n_urgent_1', kind: 'notify', ts: nowSec, level: 'urgent', text: 'Disk 98% full' }),
      JSON.stringify({ id: 'n_ok_2', kind: 'notify', ts: nowSec, level: 'ok', text: 'Nightly backup complete' }),
    ].join('\n') + '\n',
  );
  mobile.journal.update();
  const evUrgent = await mws.next((f) => f.type === 'sysop.notify' && f.data && f.data.level === 'urgent');
  assert.equal(evUrgent.data.severity, 'p0');
  const evOk = await mws.next((f) => f.type === 'sysop.notify' && f.data && f.data.level === 'ok');
  assert.equal(evOk.data.severity, 'p2');
  assert.ok(pushes.some((p) => p.type === 'push' && p.severity === 'p0' && p.kind === 'sysop.notify' && p.bypass_dnd === true));

  mws.close();
  sws.close();
} finally {
  gw.shutdown();
  relayServer.close();
}
"""


class AttentionEngineTests(unittest.TestCase):
    def test_attention_engine_read_sync_pushes_and_briefing(self):
        if not MODULES:
            self.skipTest("no ws module beside herdr-web")
        with tempfile.TemporaryDirectory(prefix="swarmbox-test-attention-") as d:
            home = os.path.join(d, "home")
            state = os.path.join(d, "state")
            run_dir = os.path.join(d, "run")
            web = os.path.join(d, "web")
            os.makedirs(home, exist_ok=True)
            os.makedirs(state, exist_ok=True)
            os.makedirs(run_dir, exist_ok=True)
            stage_herdr_web(web)
            os.symlink(MODULES[0], os.path.join(web, "node_modules"))
            fake_sysop = os.path.join(d, "fake-sysop")
            with open(fake_sysop, "w", encoding="utf-8") as f:
                f.write(FAKE_SYSOP)
            os.chmod(fake_sysop, stat.S_IRWXU)
            with open(os.path.join(web, "run.mjs"), "w", encoding="utf-8") as f:
                f.write(HARNESS)

            env = {
                **os.environ,
                "HOME": home,
                "XDG_STATE_HOME": state,
                "SB_RUN_DIR": run_dir,
                "SWARMBOX_TEST_SYSOP_BIN": fake_sysop,
                "FAKE_SYSOP_LOG": os.path.join(d, "sysop.log"),
                "PYTHON": sys.executable,
            }
            p = subprocess.run(["node", os.path.join(web, "run.mjs")], env=env, capture_output=True, text=True, timeout=30)
            self.assertEqual(p.returncode, 0, f"stdout:\n{p.stdout[-4000:]}\nstderr:\n{p.stderr[-4000:]}")

            checked = {}
            for line in p.stdout.splitlines():
                if not line.startswith("RESP "):
                    continue
                _, schema, raw = line.split(" ", 2)
                checked[schema] = checked.get(schema, 0) + 1
                # Validate against contracts/m-v1/schemas/<schema>.schema.json when present
                schema_path = os.path.join(contract.SCHEMAS, f"{schema}.schema.json")
                if os.path.exists(schema_path):
                    errs = contract.errors(schema, json.loads(raw))
                    self.assertEqual(errs, [], f"{schema} contract violation: {errs}\npayload: {raw}")

            self.assertGreaterEqual(checked.get("meta", 0), 1)
            self.assertGreaterEqual(checked.get("snapshot", 0), 1)
            self.assertGreaterEqual(checked.get("briefing", 0), 1)
            self.assertGreaterEqual(checked.get("frame", 0), 2)
            self.assertGreaterEqual(checked.get("event", 0), 2)


ENGINE = r"""
import { createAttentionEngine } from %s;
const sent = [];
const engine = createAttentionEngine({ env: {}, p1GraceMs: 0, p2CoalesceMs: 0, onPush: (p) => sent.push(p) });
const settle = () => new Promise((resolve) => setTimeout(resolve, 5));
const ids = Array.from({ length: 100 }, (_, i) => `t${i}`);
engine.onJournalEvents(ids.map((id) => ({ type: 'agent.added', data: { agent_id: id, title: `Tab ${id}`, state: 'idle' } })));
for (const id of ids) engine.markRead({ agentId: id });
engine.onJournalEvents([...ids, 'tkeep', 'tnotitle'].map((id) => ({ type: 'agent.stalled', data: { agent_id: id, silent_for_s: 600 } })));
engine.onJournalEvents([{ type: 'approval.pending', data: { approval_id: 'ap1', agent_id: 't0', risk: 'high', text: 'rm' } }]);
await settle();
const stalled = sent.filter((d) => d.kind === 'stalled');
const seenBefore = Object.keys(engine.getReadState().seen_agents).length;
engine.onJournalEvents(ids.map((id) => ({ type: 'agent.removed', data: { agent_id: id } })));
sent.length = 0;
const revokedGone = ids.filter((id) => engine.revokeNotification('stalled', id)).length;
const revokedKept = engine.revokeNotification('stalled', 'tkeep');
engine.onJournalEvents([{ type: 'approval.resolved', data: { approval_id: 'ap1', state: 'cancelled' } }]);
engine.stop();
console.log(JSON.stringify({
  titles: [stalled.find((d) => d.agent_id === 't0').title, stalled.find((d) => d.agent_id === 'tnotitle').title],
  pushes: stalled.length, seenBefore, seenAfter: Object.keys(engine.getReadState().seen_agents).length,
  revokedGone, revokedKept, revoked: sent.map((d) => d.target_kind),
}));
"""


@unittest.skipUnless(shutil.which("node"), "node is not installed")
class AttentionEngineState(unittest.TestCase):
    """createAttentionEngine alone: what it keeps about a tab goes when the tab closes, and a stalled push names the tab by its title."""

    @classmethod
    def setUpClass(cls):
        script = ENGINE % json.dumps(os.path.join(WEB, "attention-engine.mjs"))
        p = subprocess.run(["node", "--input-type=module", "-e", script], capture_output=True, text=True, timeout=30,
                           env={"PATH": os.environ.get("PATH", "/usr/bin:/bin")})
        if p.returncode != 0:
            raise AssertionError(p.stderr)
        cls.got = json.loads(p.stdout.strip().splitlines()[-1])

    def test_a_closed_tab_leaves_nothing_behind(self):
        g = self.got
        self.assertEqual((g["pushes"], g["seenBefore"]), (102, 100))
        self.assertEqual(g["seenAfter"], 0, "the read marks of the 100 closed tabs are gone")
        self.assertEqual(g["revokedGone"], 0, "their notifications are no longer active")
        self.assertTrue(g["revokedKept"], "the tab that is still open keeps its own")

    def test_an_approval_outlives_the_tab_that_asked_until_it_is_resolved(self):
        self.assertEqual(self.got["revoked"], ["stalled", "approval"])

    def test_a_stalled_push_names_the_tab_by_its_title(self):
        self.assertEqual(self.got["titles"], ["Agent Tab t0 stalled", "Agent tnotitle stalled"])


if __name__ == "__main__":
    unittest.main()
