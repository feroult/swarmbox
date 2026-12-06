"""The mobile API's 1.10 preview writes, park on close and parked session writes (contracts/m-v1 1.10: POST /previews/{port}/share,
DELETE /previews/{port}, POST /previews/prune, POST /agents/{id}/close {park: true}, PATCH /parked/{pin_id}, DELETE /parked/{pin_id})
through the real gateway with a fake swarmbox-preview and a fake HerdrClient: signed, scoped, audited, confirm-required refusals
on live previews and parked forget, and every /m/v1 answer validated against the 1.10 schemas.

Run: python3 tests/fast/test_mobile_manage.py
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

FAKE_PREVIEW = r"""#!/usr/bin/env python3
import json
import os
import sys

state_file = os.environ["FAKE_PREVIEW_STATE"]
log_file = os.environ["FAKE_PREVIEW_LOG"]

with open(log_file, "a", encoding="utf-8") as f:
    f.write(json.dumps(sys.argv[1:]) + "\n")

with open(state_file, "r", encoding="utf-8") as f:
    state = json.load(f)

args = [a for a in sys.argv[1:] if a != "--json"]
cmd = args[0] if args else ""

if cmd == "add":
    port = int(args[1])
    if port == 7681:
        print("swarmbox-preview: port 7681 is the web port of the box itself: it is never shared as a preview", file=sys.stderr)
        sys.exit(2)
    entry = state["ports"].setdefault(str(port), {"added": 1764490500})
    name = entry.get("name", "")
    labels = ([name] if name else []) + [str(port)]
    urls = [f"https://{l}.{d}/" for d in state.get("domains", []) for l in labels]
    urls += [f"http://{l}.localhost:7681/" for l in labels]
    with open(state_file, "w", encoding="utf-8") as f:
        json.dump(state, f)
    print(json.dumps({"shared": port, "name": name, "urls": urls}))
    sys.exit(0)

if cmd == "rm":
    if args[1:] == ["--down"]:
        down = set(state.get("down", []))
        removed = []
        for k in sorted(list(state["ports"].keys()), key=int):
            if int(k) in down:
                state["ports"].pop(k, None)
                removed.append(int(k))
        with open(state_file, "w", encoding="utf-8") as f:
            json.dump(state, f)
        print(json.dumps({"removed": removed}))
        sys.exit(0)
    port = str(int(args[1]))
    removed = [int(port)] if state["ports"].pop(port, None) is not None else []
    with open(state_file, "w", encoding="utf-8") as f:
        json.dump(state, f)
    print(json.dumps({"removed": removed}))
    sys.exit(0)

print(f"swarmbox-preview: unknown command {cmd}", file=sys.stderr)
sys.exit(2)
"""

HARNESS = r"""
import assert from 'node:assert/strict';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { EventEmitter } from 'node:events';
import { createGateway } from './server.mjs';
import { commandSignedText } from './mobile-auth.mjs';
import { createMobileSide } from './routes-mobile.mjs';
import { createPreviewsGallery } from './previews-gallery.mjs';

const { subtle } = globalThis.crypto;
const home = process.env.HOME;
const configDir = path.join(home, '.config', 'swarmbox');
const stateDir = path.join(home, '.local', 'state', 'swarmbox');
const previewStateFile = process.env.FAKE_PREVIEW_STATE;
const previewLogFile = process.env.FAKE_PREVIEW_LOG;
const auditFile = path.join(stateDir, 'sysop', 'events.jsonl');
const pinsFile = path.join(configDir, 'pins.json');
const nowS = () => Math.floor(Date.now() / 1000);
const out = (schema, data) => console.log(`RESP ${schema} ${JSON.stringify(data)}`);

fs.mkdirSync(configDir, { recursive: true });
fs.mkdirSync(path.join(stateDir, 'sysop'), { recursive: true });
fs.writeFileSync(pinsFile, JSON.stringify({
  schema: 1,
  pins: [
    {
      id: 'p_aa1122',
      title: 'auto-agent',
      title_source: 'user',
      agent: 'claude',
      cwd: home,
      resume: 'continue',
      autostart: true,
      auto: true,
      created_at: 1764490000,
      updated_at: 1764490000,
    },
    {
      id: 'p_bb3344',
      title: 'parked-one',
      title_source: 'user',
      agent: 'claude',
      cwd: home,
      resume: 'continue',
      autostart: false,
      created_at: 1764490100,
      updated_at: 1764490100,
    },
  ],
}, null, 2));

const terminals = [
  {
    address: 't1a',
    name: 'claude',
    cwd: home,
    state: 'live',
    argv: ['claude'],
    labels: { 'swarmbox.agent': 'claude', 'swarmbox.pin_id': 'p_aa1122', 'swarmbox.title': 'auto-agent' },
    created_ms: 1,
  },
];

class FakeHc extends EventEmitter {
  constructor() {
    super();
    this.proc = {};
    this.terminals = new Map(terminals.map((t) => [t.address, t]));
    this.calls = [];
  }
  listSnapshot() { return Array.from(this.terminals.values()); }
  async call(method, params = {}) {
    this.calls.push({ method, params });
    if (method === 'terminal.kill' || method === 'terminal.remove' || method === 'terminal.close') {
      this.terminals.delete(params.terminal);
    }
    return { ok: true, terminals: this.listSnapshot() };
  }
  close() {}
}

function readPreviewState() {
  return JSON.parse(fs.readFileSync(previewStateFile, 'utf8'));
}

const previewsGallery = createPreviewsGallery({
  readRegistry: () => {
    const st = readPreviewState();
    const ports = new Map();
    for (const [k, v] of Object.entries(st.ports || {})) ports.set(Number(k), v);
    return { domains: new Set([...(st.domains || []), 'localhost']), ports };
  },
  owners: () => new Map([
    [5173, { pid: 10, cwd: home, command: 'vite', internal: false }],
    [8000, { pid: 11, cwd: home, command: 'python3 -m http.server', internal: false }],
  ]),
  probe: async (port) => {
    if (port === 5173) return { status: 'up', http_status: 200, latency_ms: 4, title: 'Shop' };
    if (port === 8000) return { status: 'listening', http_status: null, latency_ms: 1500, title: '' };
    return { status: 'down', http_status: null, latency_ms: 2, title: '' };
  },
});

const hc = new FakeHc();
const mobile = createMobileSide({ env: { ...process.env, SWARMBOX_TEST_VOICE_PORT: '1' }, version: '0.9.0', log: () => {} });
const gw = createGateway({ hc, mobile, previewsGallery, sysopPollMs: 60000, liveFallbackMs: 60000 });
await new Promise((r) => gw.server.listen(0, '127.0.0.1', r));
const port = gw.server.address().port;

function req(method, p, { body, headers = {} } = {}) {
  const raw = body === undefined ? Buffer.alloc(0) : Buffer.isBuffer(body) ? body : Buffer.from(JSON.stringify(body));
  return new Promise((resolve, reject) => {
    const r = http.request({
      host: '127.0.0.1',
      port,
      method,
      path: p,
      headers: { ...(raw.length ? { 'Content-Type': 'application/json', 'Content-Length': String(raw.length) } : {}), ...headers },
    }, (res) => {
      const c = [];
      res.on('data', (x) => c.push(x));
      res.on('end', () => {
        const text = Buffer.concat(c).toString('utf8');
        let json = null;
        try { json = JSON.parse(text); } catch (_) {}
        if (p.startsWith('/m/v1/') && json && json.error) out('error', json);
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

async function makeDevice(scopes = null) {
  const kp = await subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
  const paired = await req('POST', '/m/v1/pair', {
    body: { device_public_key: b64u(await subtle.exportKey('spki', kp.publicKey)), device_name: 'Phone', platform: 'ios' },
  });
  assert.equal(paired.status, 200, paired.text);
  const { device_id: deviceId, box_id: boxId } = paired.json;
  if (scopes) {
    const devFile = path.join(stateDir, 'mobile', 'devices.json');
    const doc = JSON.parse(fs.readFileSync(devFile, 'utf8'));
    const d = doc.devices.find((x) => x.device_id === deviceId);
    d.scopes = scopes;
    fs.writeFileSync(devFile, JSON.stringify(doc, null, 2));
  }
  const ch = await req('POST', '/m/v1/auth/challenge', { body: { device_id: deviceId } });
  const tok = await req('POST', '/m/v1/auth/token', {
    body: { device_id: deviceId, nonce: ch.json.nonce, signature: await sign(kp.privateKey, `${ch.json.nonce}.${deviceId}.${boxId}`) },
  });
  return { deviceId, boxId, priv: kp.privateKey, auth: { Authorization: `Bearer ${tok.json.access_token}` } };
}

const phone = await makeDevice();
const reader = await makeDevice(['read']);
let keySeq = 0;
async function cmd(method, p, body, { dev = phone, unsigned = false, noToken = false } = {}) {
  const raw = body === undefined ? Buffer.alloc(0) : Buffer.from(JSON.stringify(body));
  const key = `mgkey${String(++keySeq).padStart(17, '0')}`;
  const ts = nowS();
  const sig = await sign(dev.priv, commandSignedText({ method, path: p, body: raw, key, ts, deviceId: dev.deviceId, boxId: dev.boxId }));
  const headers = {
    ...(noToken ? {} : dev.auth),
    ...(unsigned ? {} : { 'X-SB-Signature': `v1 ts=${ts} key=${key} sig=${sig}` }),
  };
  return req(method, p, { body: raw, headers });
}
const code = (r) => r.json && r.json.error && r.json.error.code;
const ok = (r, schema, status = 200) => { assert.equal(r.status, status, r.text); out(schema, r.json); return r.json; };
const previewCalls = () => fs.existsSync(previewLogFile)
  ? fs.readFileSync(previewLogFile, 'utf8').trim().split('\n').filter(Boolean).map((l) => JSON.parse(l))
  : [];
const auditEvents = () => fs.existsSync(auditFile)
  ? fs.readFileSync(auditFile, 'utf8').trim().split('\n').filter(Boolean).map((l) => JSON.parse(l))
  : [];
const readPinsJson = () => JSON.parse(fs.readFileSync(pinsFile, 'utf8')).pins;

try {
  // ---- meta advertises 1.10 capabilities previews.manage and agents.park
  const meta = ok(await req('GET', '/m/v1/meta'), 'meta');
  assert.ok(meta.capabilities.includes('previews.manage'));
  assert.ok(meta.capabilities.includes('agents.park'));

  // ---- auth, scope and signature gates
  assert.equal(code(await cmd('POST', '/m/v1/previews/8000/share', {}, { noToken: true })), 'bad_token');
  assert.equal(code(await cmd('POST', '/m/v1/previews/8000/share', {}, { dev: reader })), 'scope_denied');
  assert.equal(code(await cmd('POST', '/m/v1/previews/8000/share', {}, { unsigned: true })), 'bad_signature');
  assert.equal(code(await cmd('PATCH', '/m/v1/parked/p_bb3344', { title: 'x' }, { dev: reader })), 'scope_denied');
  assert.equal(code(await cmd('DELETE', '/m/v1/parked/p_bb3344', { confirm: true }, { unsigned: true })), 'bad_signature');

  // ---- POST /previews/{port}/share
  assert.equal(code(await cmd('POST', '/m/v1/previews/0/share', {})), 'bad_port');
  assert.equal(code(await cmd('POST', '/m/v1/previews/70000/share', {})), 'bad_port');
  assert.equal(code(await cmd('POST', '/m/v1/previews/abc/share', {})), 'bad_port');
  assert.equal(code(await cmd('POST', '/m/v1/previews/8000/share', { extra: 1 })), 'bad_body');
  assert.equal(code(await cmd('POST', '/m/v1/previews/7681/share', {})), 'preview_refused');

  let r = ok(await cmd('POST', '/m/v1/previews/8000/share'), 'preview-share-result');
  assert.equal(r.port, 8000);
  assert.equal(r.name, null);
  assert.deepEqual(r.urls, { public: ['https://8000.devbox.example.dev/'], local: ['http://127.0.0.1:8000/'] });

  // named port without public domains
  const stNoDomain = readPreviewState();
  stNoDomain.domains = [];
  fs.writeFileSync(previewStateFile, JSON.stringify(stNoDomain));
  r = ok(await cmd('POST', '/m/v1/previews/5173/share', {}), 'preview-share-result');
  assert.equal(r.port, 5173);
  assert.equal(r.name, 'shop-web');
  assert.deepEqual(r.urls, { public: [], local: ['http://127.0.0.1:5173/'] });

  // ---- DELETE /previews/{port}: confirm required while up or listening; down needs no confirm
  assert.equal(code(await cmd('DELETE', '/m/v1/previews/0', {})), 'bad_port');
  assert.equal(code(await cmd('DELETE', '/m/v1/previews/5173', { confirm: false })), 'bad_body');
  assert.equal(code(await cmd('DELETE', '/m/v1/previews/5173', { force: true })), 'bad_body');
  assert.equal(code(await cmd('DELETE', '/m/v1/previews/9000', {})), 'not_shared');

  const callsBeforeRefusal = previewCalls().length;
  let refused = await cmd('DELETE', '/m/v1/previews/5173', {});
  assert.equal(refused.status, 400);
  assert.equal(code(refused), 'confirm_required');
  assert.deepEqual(refused.json.error.details, { state: 'up' });
  refused = await cmd('DELETE', '/m/v1/previews/8000', {});
  assert.equal(refused.status, 400);
  assert.equal(code(refused), 'confirm_required');
  assert.deepEqual(refused.json.error.details, { state: 'listening' });
  assert.equal(previewCalls().length, callsBeforeRefusal, 'refused deletes must not call swarmbox-preview');

  r = ok(await cmd('DELETE', '/m/v1/previews/5173', { confirm: true }), 'preview-remove-result');
  assert.deepEqual(r.removed, [5173]);

  // down port removes without confirm
  r = ok(await cmd('DELETE', '/m/v1/previews/8080', {}), 'preview-remove-result');
  assert.deepEqual(r.removed, [8080]);

  // ---- POST /previews/prune
  assert.equal(code(await cmd('POST', '/m/v1/previews/prune', { confirm: true })), 'bad_body');
  r = ok(await cmd('POST', '/m/v1/previews/prune'), 'preview-remove-result');
  assert.deepEqual(r.removed, [4321, 8081]);
  r = ok(await cmd('POST', '/m/v1/previews/prune', {}), 'preview-remove-result');
  assert.deepEqual(r.removed, []);

  // ---- POST /agents/{id}/close with park
  assert.equal(code(await cmd('POST', '/m/v1/agents/t1a/close', { park: true, drop_pin: true })), 'bad_body');
  assert.equal(code(await cmd('POST', '/m/v1/agents/t1a/close', { park: true, drop_pin: false })), 'bad_body');
  assert.equal(code(await cmd('POST', '/m/v1/agents/t1a/close', { park: 'yes' })), 'bad_body');
  assert.equal(hc.terminals.has('t1a'), true, 'refused close did not close tab');

  ok(await cmd('POST', '/m/v1/agents/t1a/close', { park: true }), 'ack');
  assert.equal(hc.terminals.has('t1a'), false);
  const parkedAfterClose = readPinsJson().find((p) => p.id === 'p_aa1122');
  assert.ok(parkedAfterClose, 'auto pin kept as parked');
  assert.equal(parkedAfterClose.auto, undefined);
  assert.equal(parkedAfterClose.autostart, false);

  // ---- PATCH /parked/{pin_id}
  assert.equal(code(await cmd('PATCH', '/m/v1/parked/p_000000', { title: 'nope' })), 'no_such_pin');
  assert.equal(code(await cmd('PATCH', '/m/v1/parked/bad_id', { title: 'nope' })), 'no_such_pin');
  assert.equal(code(await cmd('PATCH', '/m/v1/parked/p_bb3344', { title: '   \u0007  ' })), 'bad_body');
  assert.equal(code(await cmd('PATCH', '/m/v1/parked/p_bb3344', { title: 'x'.repeat(61) })), 'bad_body');
  assert.equal(code(await cmd('PATCH', '/m/v1/parked/p_bb3344', { title: 'ok', extra: 1 })), 'bad_body');

  ok(await cmd('PATCH', '/m/v1/parked/p_bb3344', { title: '  auth\tretry,\n second try  ' }), 'ack');
  assert.equal(readPinsJson().find((p) => p.id === 'p_bb3344').title, 'auth retry, second try');

  // ---- DELETE /parked/{pin_id}
  assert.equal(code(await cmd('DELETE', '/m/v1/parked/p_000000', { confirm: true })), 'no_such_pin');
  assert.equal(code(await cmd('DELETE', '/m/v1/parked/p_bb3344', {})), 'confirm_required');
  assert.equal(code(await cmd('DELETE', '/m/v1/parked/p_bb3344', { confirm: false })), 'confirm_required');
  assert.equal(code(await cmd('DELETE', '/m/v1/parked/p_bb3344', { force: true })), 'bad_body');
  assert.ok(readPinsJson().some((p) => p.id === 'p_bb3344'), 'refused forget kept the pin');

  ok(await cmd('DELETE', '/m/v1/parked/p_bb3344', { confirm: true }), 'ack');
  assert.equal(readPinsJson().some((p) => p.id === 'p_bb3344'), false);

  // ---- audit trail covers every mutation
  const events = new Set(auditEvents().map((e) => e.event));
  for (const name of [
    'mobile.preview.share',
    'mobile.preview.remove',
    'mobile.preview.prune',
    'mobile.agent.park',
    'mobile.parked.rename',
    'mobile.parked.forget',
  ]) {
    assert.ok(events.has(name), `missing audit event ${name}`);
  }
  console.log('MOBILE_MANAGE_OK');
} finally {
  mobile.stop();
  gw.server.close();
  gw.hub?.stop?.();
}
"""


@unittest.skipUnless(shutil.which("node") and MODULES, "needs node and the ws module")
class MobileManageTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-mobile-manage-")
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def test_preview_writes_park_and_parked_sessions(self):
        home = os.path.join(self.tmp, "home")
        os.makedirs(home)
        fake_bin = os.path.join(self.tmp, "fake-preview")
        with open(fake_bin, "w", encoding="utf-8") as f:
            f.write(FAKE_PREVIEW)
        os.chmod(fake_bin, stat.S_IRWXU)

        preview_state = os.path.join(self.tmp, "preview-state.json")
        preview_log = os.path.join(self.tmp, "preview-log.jsonl")
        with open(preview_state, "w", encoding="utf-8") as f:
            json.dump({
                "domains": ["devbox.example.dev"],
                "down": [4321, 8080, 8081],
                "ports": {
                    "5173": {"name": "shop-web", "added": 1764490500},
                    "8080": {"name": "api-docs", "added": 1764349320},
                    "4321": {"added": 1764349000},
                    "8081": {"added": 1764349100},
                },
            }, f)

        web = os.path.join(self.tmp, "web")
        stage_herdr_web(web)
        os.symlink(MODULES[0], os.path.join(web, "node_modules"))
        with open(os.path.join(web, "run.mjs"), "w", encoding="utf-8") as f:
            f.write(HARNESS)

        env = {
            **os.environ,
            "HOME": home,
            "XDG_CONFIG_HOME": os.path.join(home, ".config"),
            "XDG_DATA_HOME": os.path.join(home, ".local", "share"),
            "XDG_STATE_HOME": os.path.join(home, ".local", "state"),
            "SB_RUN_DIR": os.path.join(self.tmp, "run"),
            "SWARMBOX_IMAGE_ADDONS_DIR": os.path.join(ROOT, "container", "addons"),
            "SWARMBOX_TEST_PREVIEW_BIN": fake_bin,
            "FAKE_PREVIEW_STATE": preview_state,
            "FAKE_PREVIEW_LOG": preview_log,
        }
        p = subprocess.run(["node", "--preserve-symlinks", "run.mjs"], cwd=web, env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout[-6000:], p.stderr[-6000:]))
        self.assertIn("MOBILE_MANAGE_OK", p.stdout)

        answers = [line.split(" ", 2) for line in p.stdout.splitlines() if line.startswith("RESP ")]
        self.assertEqual(
            {name for _, name, _ in answers},
            {"meta", "preview-share-result", "preview-remove-result", "ack", "error"},
        )
        for _, name, body in answers:
            self.assertEqual(contract.errors(name, json.loads(body)), [], f"{name}: {body}")

    def test_missing_preview_binary_returns_503_unavailable(self):
        home = os.path.join(self.tmp, "home-missing")
        os.makedirs(home)
        web = os.path.join(self.tmp, "web-missing")
        stage_herdr_web(web)
        os.symlink(MODULES[0], os.path.join(web, "node_modules"))
        script = r"""
import assert from 'node:assert/strict';
import http from 'node:http';
import { EventEmitter } from 'node:events';
import { createGateway } from './server.mjs';
import { commandSignedText } from './mobile-auth.mjs';
import { createMobileSide } from './routes-mobile.mjs';

const { subtle } = globalThis.crypto;
class FakeHc extends EventEmitter {
  constructor() { super(); this.proc = {}; this.terminals = new Map(); }
  listSnapshot() { return []; }
  async call() { return { ok: true, terminals: [] }; }
  close() {}
}
const mobile = createMobileSide({ env: { ...process.env, SWARMBOX_TEST_VOICE_PORT: '1' }, version: '0.9.0', log: () => {} });
const gw = createGateway({ hc: new FakeHc(), mobile, sysopPollMs: 60000, liveFallbackMs: 60000 });
await new Promise((r) => gw.server.listen(0, '127.0.0.1', r));
const port = gw.server.address().port;
const req = (method, p, body, headers = {}) => new Promise((resolve, reject) => {
  const raw = body === undefined ? Buffer.alloc(0) : Buffer.from(JSON.stringify(body));
  const r = http.request({ host: '127.0.0.1', port, method, path: p, headers: { ...(raw.length ? { 'Content-Type': 'application/json' } : {}), ...headers } }, (res) => {
    const c = [];
    res.on('data', (x) => c.push(x));
    res.on('end', () => resolve({ status: res.statusCode, json: JSON.parse(Buffer.concat(c).toString('utf8')) }));
  });
  r.on('error', reject);
  if (raw.length) r.write(raw);
  r.end();
});
const b64u = (b) => Buffer.from(b).toString('base64url');
const sign = async (k, t) => b64u(await subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, k, new TextEncoder().encode(t)));
try {
  const kp = await subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
  const p = await req('POST', '/m/v1/pair', { device_public_key: b64u(await subtle.exportKey('spki', kp.publicKey)), device_name: 'Phone', platform: 'ios' });
  const { device_id: deviceId, box_id: boxId } = p.json;
  const ch = await req('POST', '/m/v1/auth/challenge', { device_id: deviceId });
  const tok = await req('POST', '/m/v1/auth/token', { device_id: deviceId, nonce: ch.json.nonce, signature: await sign(kp.privateKey, `${ch.json.nonce}.${deviceId}.${boxId}`) });
  const ts = Math.floor(Date.now() / 1000);
  const key = 'missingkey000000000001';
  const sig = await sign(kp.privateKey, commandSignedText({ method: 'POST', path: '/m/v1/previews/8000/share', body: Buffer.alloc(0), key, ts, deviceId, boxId }));
  const r = await req('POST', '/m/v1/previews/8000/share', undefined, { Authorization: `Bearer ${tok.json.access_token}`, 'X-SB-Signature': `v1 ts=${ts} key=${key} sig=${sig}` });
  assert.equal(r.status, 503);
  assert.equal(r.json.error.code, 'unavailable');
  console.log('RESP error ' + JSON.stringify(r.json));
  console.log('UNAVAILABLE_OK');
} finally {
  mobile.stop();
  gw.server.close();
  gw.hub?.stop?.();
}
"""
        with open(os.path.join(web, "run.mjs"), "w", encoding="utf-8") as f:
            f.write(script)
        env = {
            **os.environ,
            "HOME": home,
            "XDG_CONFIG_HOME": os.path.join(home, ".config"),
            "XDG_DATA_HOME": os.path.join(home, ".local", "share"),
            "XDG_STATE_HOME": os.path.join(home, ".local", "state"),
            "SB_RUN_DIR": os.path.join(self.tmp, "run-missing"),
            "SWARMBOX_IMAGE_ADDONS_DIR": os.path.join(ROOT, "container", "addons"),
            "SWARMBOX_TEST_PREVIEW_BIN": os.path.join(self.tmp, "no-such-preview-bin"),
        }
        p = subprocess.run(["node", "--preserve-symlinks", "run.mjs"], cwd=web, env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout[-4000:], p.stderr[-4000:]))
        self.assertIn("UNAVAILABLE_OK", p.stdout)
        for line in p.stdout.splitlines():
            if line.startswith("RESP "):
                _, name, body = line.split(" ", 2)
                self.assertEqual(contract.errors(name, json.loads(body)), [], f"{name}: {body}")


if __name__ == "__main__":
    unittest.main(verbosity=2)
