"""The mobile API /m/v1 through the real gateway: there from the start, pairing without a code (m-v1 1.8), the device's
login by a signed nonce, a token for the snapshot, unpairing, and every answer valid against the contract (contracts/m-v1).

The real createGateway() on 127.0.0.1:0 with a fake HerdrClient (two tabs with base-36 addresses) and a hermetic HOME; the
real swarmbox-mobile lists and unpairs. The harness prints each answer; this test checks it against the schemas.

Run: python3 tests/fast/test_mobile_web.py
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

HARNESS = r"""
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { EventEmitter } from 'node:events';
import http from 'node:http';
import { createGateway } from SERVER_PATH;
import { createMobileSide } from MOBILE_PATH;
import { verifySignature } from AUTH_PATH;

const { subtle } = globalThis.crypto;
const home = process.env.HOME;
const terminals = [
  { address: 't1k', name: 'claude', title: 'x', cwd: `${home}/shop-api`, state: 'live', argv: ['claude'],
    foreground: { name: '2.1.332', cwd: `${home}/shop-api` }, labels: { 'swarmbox.title': 'Auth Retry Fix' },
    status: { app: 'claude-code', state: 'working', progress: 83, msg: 'pytest -q' }, status_ms: 1796032682000, created_ms: 1 },
  { address: 't1m', name: 'shell', title: 'bash', cwd: `${home}/notes`, state: 'live', argv: ['bash', '-l'],
    foreground: { name: 'bash', cwd: `${home}/notes` }, labels: {}, status: null, created_ms: 2 },
];
class FakeHc extends EventEmitter {
  constructor() { super(); this.proc = {}; }
  listSnapshot() { return terminals; }
  async call() { return { terminals }; }
  close() {}
}

let clock = Date.now();
const gw = createGateway({ hc: new FakeHc(), mobile: createMobileSide({ now: () => clock, version: '0.9.0' }) });
await new Promise((resolve) => gw.server.listen(0, '127.0.0.1', resolve));
const out = (schema, data) => console.log(`RESP ${schema} ${JSON.stringify(data)}`);
/** A call as the app makes it (node's fetch is a browser's: it sends Sec-Fetch-Mode, which the box refuses). */
async function call(method, p, { body, token, origin } = {}) {
  const headers = { 'Content-Type': 'application/json' };
  if (token) headers.Authorization = `Bearer ${token}`;
  if (origin) headers.Origin = origin;
  return raw(method, `/m/v1${p}`, { headers, body: body === undefined ? undefined : JSON.stringify(body) });
}
/** A request sent as written: fetch would resolve %2e%2e, and adds the browser's headers never. */
function raw(method, p, { headers = {}, body } = {}) {
  return new Promise((resolve, reject) => {
    const r = http.request({ host: '127.0.0.1', port: gw.server.address().port, method, path: p, headers }, (res) => {
      let text = '';
      res.on('data', (c) => { text += c; });
      res.on('end', () => {
        let data = null;
        try { data = JSON.parse(text); } catch (_) {}
        if (data && data.error) out('error', data);
        resolve({ status: res.statusCode, data, headers: { get: (h) => res.headers[h.toLowerCase()] } });
      });
    });
    r.on('error', reject);
    r.end(body);
  });
}
const cli = (...args) => execFileSync(process.env.PYTHON, [process.env.CLI, ...args], { env: process.env, encoding: 'utf8' });
async function key() {
  const pair = await subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
  const spki = Buffer.from(await subtle.exportKey('spki', pair.publicKey)).toString('base64url');
  const sign = async (m) => Buffer.from(await subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, pair.privateKey, new TextEncoder().encode(m))).toString('base64url');
  return { spki, sign };
}

try {
  // No phone yet: /m/v1 is there for one to pair (no code), and /meta announces the code's deprecation.
  let r = await call('GET', '/meta');
  assert.equal(r.status, 200);
  out('meta', r.data);
  const boxId = r.data.box_id;
  assert.match(boxId, /^bx_/);
  assert.deepEqual(r.data.deprecations.map((d) => d.field), ['pair-request.code']);
  assert.equal((await call('GET', '/meta', { origin: 'http://evil.example' })).data.error.code, 'bad_origin');
  assert.equal((await call('GET', '/nowhere')).data.error.code, 'not_found');
  // A browser is refused by its fetch metadata too (a DNS-rebound page sends no foreign Origin on a GET).
  assert.equal((await raw('GET', '/m/v1/meta', { headers: { 'Sec-Fetch-Site': 'same-origin' } })).data.error.code, 'bad_origin');
  // Only plain paths: nothing under /m/ reaches a Studio route, however it decodes.
  for (const p of ['/m/v1/%2e%2e/%2e%2e/api/state', '/M/v1/..%2f..%2fapi/state', '/m/v1/meta%5c', '/m/x/../../api/state']) {
    const t = await raw('GET', p);
    assert.equal(t.status, 404, p);
    assert.equal(t.data, null, p);
  }
  // Bodies: not JSON, not an object, too large; a refusal of the contract each time, never a 500.
  const post = { 'Content-Type': 'application/json' };
  for (const [body, code] of [['{', 'bad_body'], ['null', 'bad_body'], ['[]', 'bad_body'], ['', 'bad_body'],
    [JSON.stringify({ code: 'x'.repeat(9000) }), 'too_large']]) {
    assert.equal((await raw('POST', '/m/v1/pair', { headers: post, body })).data?.error?.code, code, body.slice(0, 20));
  }
  // A device name with a control or format character is refused (it is printed in a terminal).
  const named = await key();
  for (const name of ['Ph\u001b[2Jone', 'Phone\u202e']) {
    const t = await call('POST', '/pair', { body: { device_public_key: named.spki, device_name: name, platform: 'ios' } });
    assert.equal(t.data.error.code, 'bad_body', JSON.stringify(name));
  }

  // Pairing: a P-256 key, no code; from the box's host, so the device is paired_by local.
  const phone = await key();
  const pairBody = { device_public_key: phone.spki, device_name: 'Phone', platform: 'ios' };
  r = await call('POST', '/pair', { body: { ...pairBody, device_public_key: 'MCowBQYDK2VwAyEA' } });
  assert.equal(r.data.error.code, 'bad_body');
  r = await call('POST', '/pair', { body: pairBody });
  assert.equal(r.status, 200, JSON.stringify(r.data));
  out('pair-response', r.data);
  const device = r.data.device_id;
  const devicesFile = path.join(home, '.local', 'state', 'swarmbox', 'mobile', 'devices.json');
  assert.equal(fs.statSync(devicesFile).mode & 0o777, 0o600);
  assert.equal(JSON.parse(fs.readFileSync(devicesFile, 'utf8')).devices[0].paired_by, 'local');

  // Login: no token, a wrong signature, a nonce used twice, then the device key's signature.
  assert.equal((await call('GET', '/snapshot')).data.error.code, 'bad_token');
  r = await call('POST', '/auth/challenge', { body: { device_id: device } });
  out('auth-challenge', r.data);
  const other = await key();
  const message = (n) => `${n}.${device}.${boxId}`;
  r = await call('POST', '/auth/token', { body: { device_id: device, nonce: r.data.nonce, signature: await other.sign(message(r.data.nonce)) } });
  assert.equal(r.data.error.code, 'bad_signature');
  const challenge = (await call('POST', '/auth/challenge', { body: { device_id: device } })).data;
  const signed = { device_id: device, nonce: challenge.nonce, signature: await phone.sign(message(challenge.nonce)) };
  r = await call('POST', '/auth/token', { body: signed });
  assert.equal(r.status, 200, JSON.stringify(r.data));
  out('auth-token', r.data);
  const token = r.data.access_token;
  assert.equal((await call('POST', '/auth/token', { body: signed })).data.error.code, 'bad_challenge', 'a nonce works once');

  // The snapshot, with the token.
  r = await call('GET', '/snapshot', { token });
  assert.equal(r.status, 200, JSON.stringify(r.data));
  out('snapshot', r.data);
  assert.deepEqual(r.data.agents.map((a) => [a.agent_id, a.kind, a.state, a.cwd]), [
    ['t1k', 'claude', 'working', '~/shop-api'], ['t1m', 'shell', 'idle', '~/notes']]);

  // A token ends after 15 minutes.
  clock += 16 * 60 * 1000;
  assert.equal((await call('GET', '/snapshot', { token })).data.error.code, 'token_expired');
  clock = Date.now();

  // Unpaired from the box: its next call is refused.
  const again = (await call('POST', '/auth/challenge', { body: { device_id: device } })).data;
  const token2 = (await call('POST', '/auth/token', { body: { device_id: device, nonce: again.nonce, signature: await phone.sign(message(again.nonce)) } })).data.access_token;
  const tablet = await key();
  const tabletId = (await call('POST', '/pair', { body: { ...pairBody, device_public_key: tablet.spki } })).data.device_id;
  assert.match(cli('devices'), new RegExp(`${device} .* seen 20`), 'a login notes last_seen');
  cli('revoke', device);
  assert.equal((await call('GET', '/snapshot', { token: token2 })).data.error.code, 'device_revoked');

  // A flood of wrong guesses (strangers' device ids) runs out the failures' budget: guessing slows down, a paired device's
  // login does not.
  let limited = null;
  for (let i = 0; i < 40 && !limited; i += 1) {
    const t = await call('POST', '/auth/challenge', { body: { device_id: `d_${String(i).padStart(8, '0')}` } });
    if (t.status === 429) limited = t;
  }
  assert.ok(limited, 'the failures budget ran out');
  assert.ok(Number(limited.headers.get('retry-after')) >= 1);
  const guessed = await call('POST', '/pair', { body: { ...pairBody, device_public_key: tablet.spki } });
  assert.equal(guessed.status, 429, 'pairing waits too');
  const tc = await call('POST', '/auth/challenge', { body: { device_id: tabletId } });
  assert.equal(tc.status, 200, JSON.stringify(tc.data));
  const tm = `${tc.data.nonce}.${tabletId}.${boxId}`;
  const tt = await call('POST', '/auth/token', { body: { device_id: tabletId, nonce: tc.data.nonce, signature: await tablet.sign(tm) } });
  assert.equal(tt.status, 200, JSON.stringify(tt.data));
  // A paired device's own logins have a budget too.
  let own = null;
  for (let i = 0; i < 40 && !own; i += 1) {
    const t = await call('POST', '/auth/challenge', { body: { device_id: tabletId } });
    if (t.status === 429) own = t;
  }
  assert.ok(own, 'the device budget ran out');
  clock += 61 * 1000;
  assert.equal((await call('POST', '/pair', { body: { ...pairBody, device_public_key: 'MCowBQYDK2VwAyEA' } })).data.error.code, 'bad_body',
    'a minute later a wrong key is answered again');
  clock = Date.now() + 61 * 1000;

  // The last phone unpaired: it hears so, and /m/v1 stays there for the next phone to pair.
  cli('revoke', tabletId);
  clock = Date.now() + 31 * 24 * 3600 * 1000;
  assert.equal((await call('POST', '/auth/challenge', { body: { device_id: tabletId } })).data.error.code, 'device_revoked');
  assert.equal((await call('GET', '/meta')).status, 200);

  // The contract's vector: both sides verify it, and refuse the changed message.
  const vector = JSON.parse(fs.readFileSync(process.env.VECTOR, 'utf8'));
  assert.equal(await verifySignature(vector.public_key, vector.message, vector.signature), true);
  assert.equal(await verifySignature(vector.public_key, vector.refused_message, vector.signature), false);

  // mobile.enabled=0: not there.
  const off = createGateway({ hc: new FakeHc(), mobile: createMobileSide({ env: { SWARMBOX_MOBILE_ENABLED: '0' } }) });
  await new Promise((resolve) => off.server.listen(0, '127.0.0.1', resolve));
  const offR = await new Promise((resolve) => http.get(`http://127.0.0.1:${off.server.address().port}/m/v1/meta`, resolve));
  assert.equal(offR.statusCode, 404);
  offR.resume();
  off.server.close();
  console.log('MOBILE_WEB_OK');
} catch (err) {
  console.error(err);
  process.exitCode = 1;
} finally {
  gw.server.close();
  process.exit(process.exitCode || 0);
}
"""


@unittest.skipUnless(shutil.which("node"), "needs node")
class MobileWebTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-mobile-web-")
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def test_pairing_login_and_the_snapshot_through_the_gateway(self):
        web = os.path.join(self.tmp, "web")
        ws = os.path.join(web, "node_modules", "ws")
        os.makedirs(ws)
        stage_herdr_web(web)
        with open(os.path.join(ws, "package.json"), "w") as f:
            json.dump({"name": "ws", "type": "module", "main": "index.js"}, f)
        with open(os.path.join(ws, "index.js"), "w") as f:
            f.write("import { EventEmitter } from 'node:events';\n"
                    "export class WebSocketServer extends EventEmitter { constructor() { super(); this.clients = new Set(); } close() {} }\n")
        run = os.path.join(web, "run.mjs")
        with open(run, "w") as f:
            f.write(HARNESS.replace("SERVER_PATH", json.dumps(os.path.join(web, "server.mjs")))
                    .replace("MOBILE_PATH", json.dumps(os.path.join(web, "routes-mobile.mjs")))
                    .replace("AUTH_PATH", json.dumps(os.path.join(web, "mobile-auth.mjs"))))
        home = os.path.join(self.tmp, "home")
        os.makedirs(home)
        env = {
            "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
            "HOME": home,
            "XDG_CONFIG_HOME": os.path.join(home, ".config"),
            "XDG_DATA_HOME": os.path.join(home, ".local", "share"),
            "XDG_STATE_HOME": os.path.join(home, ".local", "state"),
            "SB_RUN_DIR": os.path.join(self.tmp, "run"),
            "SWARMBOX_TEST_VOICE_PORT": "1",  # no voice service: never the live box's
            "PYTHON": sys.executable,
            "CLI": CLI,
            "VECTOR": os.path.join(contract.VECTORS, "auth-signature.json"),
            "SWARMBOX_IMAGE_ADDONS_DIR": os.path.join(ROOT, "container", "addons"),  # the agents' registry
        }
        p = subprocess.run(["node", run], env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout, p.stderr))
        self.assertIn("MOBILE_WEB_OK", p.stdout)
        self.assertRegex(p.stdout, r"mobile: paired d_[0-9a-f]+ \(\"Phone\", ios\); unpair: swarmbox mobile revoke d_")
        answers = [line.split(" ", 2) for line in p.stdout.splitlines() if line.startswith("RESP ")]
        self.assertEqual(
            {name for _, name, _ in answers},
            {"meta", "error", "pair-response", "auth-challenge", "auth-token", "snapshot"},
        )
        for _, name, body in answers:
            self.assertEqual(contract.errors(name, json.loads(body)), [], f"{name}: {body}")

    def test_mobile_stack_is_lazy_loaded_until_paired_or_first_mobile_request(self):
        web = os.path.join(self.tmp, "web-lazy")
        ws = os.path.join(web, "node_modules", "ws")
        os.makedirs(ws)
        stage_herdr_web(web)
        with open(os.path.join(ws, "package.json"), "w") as f:
            json.dump({"name": "ws", "type": "module", "main": "index.js"}, f)
        with open(os.path.join(ws, "index.js"), "w") as f:
            f.write("import { EventEmitter } from 'node:events';\n"
                    "export class WebSocketServer extends EventEmitter { constructor() { super(); this.clients = new Set(); } close() {} }\n")
        # Instrument the staged mobile modules to detect whether they were imported.
        for mod, flag in (("routes-mobile.mjs", "__ROUTES_MOBILE_LOADED"), ("mobile-events.mjs", "__MOBILE_EVENTS_LOADED")):
            mod_path = os.path.join(web, mod)
            with open(mod_path) as f:
                src = f.read()
            with open(mod_path, "w") as f:
                f.write(f"globalThis.{flag} = (globalThis.{flag} || 0) + 1;\n" + src)
        harness = r"""
import assert from 'node:assert/strict';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { EventEmitter } from 'node:events';
import { createGateway } from './server.mjs';

class FakeHc extends EventEmitter {
  constructor() { super(); this.proc = {}; }
  listSnapshot() { return []; }
  async call() { return { terminals: [] }; }
  close() {}
}
class FakeWs extends EventEmitter {
  constructor() { super(); this.readyState = 1; this.sent = []; }
  send(raw) { this.sent.push(raw); }
  ping() {}
  close() { this.readyState = 3; }
}
function req(port, p) {
  return new Promise((resolve, reject) => {
    const r = http.request({ host: '127.0.0.1', port, method: 'GET', path: p }, (res) => {
      let body = '';
      res.on('data', (c) => { body += c; });
      res.on('end', () => resolve({ status: res.statusCode, body }));
    });
    r.on('error', reject);
    r.end();
  });
}

// 1. Idle gateway with no paired devices: mobile modules are NOT loaded.
assert.equal(globalThis.__ROUTES_MOBILE_LOADED, undefined, 'static import of routes-mobile must be absent');
assert.equal(globalThis.__MOBILE_EVENTS_LOADED, undefined, 'static import of mobile-events must be absent');
const gw = createGateway({ hc: new FakeHc(), sysopPollMs: 60000, liveFallbackMs: 60000 });
await new Promise((resolve) => gw.server.listen(0, '127.0.0.1', resolve));
const { port } = gw.server.address();
try {
  // Web Studio /ws/events manages watching.json without loading the mobile stack.
  const watchingFile = path.join(process.env.SB_RUN_DIR, 'mobile', 'watching.json');
  const studioWs = new FakeWs();
  gw.wss.emit('connection', studioWs, {}, new URL(`http://127.0.0.1:${port}/ws/events`));
  assert.equal(fs.existsSync(watchingFile), true, 'watching.json created on studio connect');
  assert.equal(globalThis.__ROUTES_MOBILE_LOADED, undefined, 'studio /ws/events must not load routes-mobile');
  assert.equal(globalThis.__MOBILE_EVENTS_LOADED, undefined, 'studio /ws/events must not load mobile-events');

  // Path traversal under /m/ fails closed with 404 and does NOT load mobile stack.
  const trav = await req(port, '/m/v1/%2e%2e/%2e%2e/api/state');
  assert.equal(trav.status, 404);
  assert.equal(globalThis.__ROUTES_MOBILE_LOADED, undefined, 'invalid /m/ path must not trigger mobile load');

  // Concurrent first /m/v1/meta requests share a single initialization promise and return identical epoch.
  const [r1, r2] = await Promise.all([req(port, '/m/v1/meta'), req(port, '/m/v1/meta')]);
  assert.equal(r1.status, 200);
  assert.equal(r2.status, 200);
  assert.equal(JSON.parse(r1.body).epoch, JSON.parse(r2.body).epoch, 'concurrent requests share one mobile instance');
  assert.equal(globalThis.__ROUTES_MOBILE_LOADED, 1);
  assert.equal(globalThis.__MOBILE_EVENTS_LOADED, 1);

  // Handed-off studio socket still removes watching.json cleanly on disconnect.
  assert.equal(fs.existsSync(watchingFile), true, 'watching.json stays alive after handoff');
  studioWs.emit('close');
  assert.equal(fs.existsSync(watchingFile), false, 'watching.json removed when handed-off studio socket closes');
} finally {
  gw.shutdown();
}
console.log('LAZY_MOBILE_OK');
"""
        run = os.path.join(web, "run_lazy.mjs")
        with open(run, "w") as f:
            f.write(harness)
        home = os.path.join(self.tmp, "home-lazy")
        os.makedirs(home)
        env = {
            "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
            "HOME": home,
            "XDG_CONFIG_HOME": os.path.join(home, ".config"),
            "XDG_DATA_HOME": os.path.join(home, ".local", "share"),
            "XDG_STATE_HOME": os.path.join(home, ".local", "state"),
            "SB_RUN_DIR": os.path.join(self.tmp, "run-lazy"),
            "SWARMBOX_TEST_VOICE_PORT": "1",
            "SWARMBOX_IMAGE_ADDONS_DIR": os.path.join(ROOT, "container", "addons"),
        }
        p = subprocess.run(["node", run], cwd=web, env=env, capture_output=True, text=True, timeout=30)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout, p.stderr))
        self.assertIn("LAZY_MOBILE_OK", p.stdout)


if __name__ == "__main__":
    unittest.main(verbosity=2)
