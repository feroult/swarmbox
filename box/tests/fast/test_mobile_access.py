"""Who paired a phone through Cloudflare Access (plan D-n): pairing needs no code (m-v1 1.8), and the gateway keeps the
person of Cf-Access-Jwt-Assertion on the device, checked against the team's keys, issuer, audience and times, and only
when the host told the box about its Access application (mobile-access.json); otherwise, or with a forged assertion, the
device is the box host's (paired_by local), never someone's.

The real createGateway() on 127.0.0.1:0 with a fake HerdrClient and a hermetic HOME; the team's key set is a fake (an RSA
key made here), handed to the checker instead of fetching it. Every answer is checked against the contract.

Run: python3 tests/fast/test_mobile_access.py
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
from helpers import stage_herdr_web  # noqa: E402

HARNESS = r"""
import assert from 'node:assert/strict';
import { generateKeyPairSync, sign } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { EventEmitter } from 'node:events';
import http from 'node:http';
import { createGateway } from SERVER_PATH;
import { createMobileSide } from MOBILE_PATH;
import { accessConfigFile, createAccessVerifier } from ACCESS_PATH;
import { MAX_DEVICES } from STORE_PATH;

const { subtle } = globalThis.crypto;
class FakeHc extends EventEmitter {
  constructor() { super(); this.proc = {}; }
  listSnapshot() { return []; }
  async call() { return { terminals: [] }; }
  close() {}
}

const TEAM = 'devbox.cloudflareaccess.com';
const AUD = 'aud4mobile0000000000000000000000';
const team = generateKeyPairSync('rsa', { modulusLength: 2048 });
const stranger = generateKeyPairSync('rsa', { modulusLength: 2048 });
let fetches = 0;
const fetchJwks = async (t) => {
  fetches += 1;
  assert.equal(t, TEAM, 'the keys of the configured team only');
  return { keys: [{ ...team.publicKey.export({ format: 'jwk' }), kid: 'k1', alg: 'RS256', use: 'sig' }] };
};
const now = Math.floor(Date.now() / 1000);
function jwt(claims, { key = team.privateKey, kid = 'k1', alg = 'RS256' } = {}) {
  const part = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const head = `${part({ alg, kid, typ: 'JWT' })}.${part({ iss: `https://${TEAM}`, aud: [AUD], email: 'fer@example.com',
    sub: 'u-1', iat: now - 5, nbf: now - 5, exp: now + 600, ...claims })}`;
  return `${head}.${sign('RSA-SHA256', Buffer.from(head), key).toString('base64url')}`;
}

const file = accessConfigFile(process.env);
const mobile = createMobileSide({ version: '0.9.0', access: createAccessVerifier({ file, fetchJwks }) });
const gw = createGateway({ hc: new FakeHc(), mobile });
await new Promise((resolve) => gw.server.listen(0, '127.0.0.1', resolve));
const out = (schema, data) => console.log(`RESP ${schema} ${JSON.stringify(data)}`);
function call(method, p, { body, headers = {} } = {}) {
  return new Promise((resolve, reject) => {
    const r = http.request({ host: '127.0.0.1', port: gw.server.address().port, method, path: `/m/v1${p}`,
      headers: { 'Content-Type': 'application/json', ...headers } }, (res) => {
      let text = '';
      res.on('data', (c) => { text += c; });
      res.on('end', () => {
        let data = null;
        try { data = JSON.parse(text); } catch (_) {}
        if (data && data.error) out('error', data);
        resolve({ status: res.statusCode, data });
      });
    });
    r.on('error', reject);
    r.end(body === undefined ? undefined : JSON.stringify(body));
  });
}
// Each pairing is a new phone, with a key of its own (the same key again is the device it already is).
let pairKey;
const fresh = async (extra = {}) => {
  pairKey = await subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
  const spki = Buffer.from(await subtle.exportKey('spki', pairKey.publicKey)).toString('base64url');
  return { device_public_key: spki, device_name: 'Phone', platform: 'android', ...extra };
};
const pair = async (assertion) =>
  call('POST', '/pair', { body: await fresh(), headers: assertion ? { 'Cf-Access-Jwt-Assertion': assertion } : {} });

try {
  const devicesFile = path.join(process.env.XDG_STATE_HOME, 'swarmbox', 'mobile', 'devices.json');
  const last = () => JSON.parse(fs.readFileSync(devicesFile, 'utf8')).devices.at(-1);
  // Not told about Access, nothing paired: /m/v1 is there, and a phone pairs without a code, as the box host's; an
  // assertion the box cannot check names nobody.
  let r = await call('GET', '/meta');
  assert.equal(r.status, 200);
  out('meta', r.data);
  for (const assertion of [null, jwt({})]) {
    r = await pair(assertion);
    assert.equal(r.status, 200, JSON.stringify(r.data));
    out('pair-response', r.data);
    assert.equal(last().paired_by, 'local');
    assert.equal(last().email, null);
  }

  // Told: an assertion that is not Access's for this box pairs as the box host's, never as the person it names.
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, JSON.stringify({ team_domain: TEAM, aud: [AUD] }));
  const forged = {
    'another key': jwt({}, { key: stranger.privateKey }),
    'another audience': jwt({ aud: ['someone-elses-app-0000000000'] }),
    'another team': jwt({ iss: 'https://evil.cloudflareaccess.com' }),
    'ended': jwt({ exp: now - 3600 }),
    'not yet': jwt({ nbf: now + 3600 }),
    'no one': jwt({ email: undefined, sub: undefined }),
    'another algorithm': jwt({}, { alg: 'none' }),
    'an unknown key id': jwt({}, { kid: 'k9' }),
    'not a JWT': 'abc.def',
  };
  for (const [why, assertion] of Object.entries(forged)) {
    r = await pair(assertion);
    assert.equal(r.status, 200, why);
    assert.equal(last().paired_by, 'local', why);
    assert.equal(last().email, null, why);
  }
  // The team's keys are kept: one fetch for all of them, the unknown key id included (at most one more a minute).
  assert.equal(fetches, 1);

  // Access's assertion: paired, with whose it is, and the device logs in as any other.
  r = await pair(jwt({}));
  assert.equal(r.status, 200, JSON.stringify(r.data));
  out('pair-response', r.data);
  const device = last();
  assert.equal(device.paired_by, 'access');
  assert.equal(device.email, 'fer@example.com');
  r = await call('POST', '/auth/challenge', { body: { device_id: device.device_id } });
  const signature = Buffer.from(await subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, pairKey.privateKey,
    new TextEncoder().encode(`${r.data.nonce}.${device.device_id}.${mobile.store.boxId()}`))).toString('base64url');
  r = await call('POST', '/auth/token', { body: { device_id: device.device_id, nonce: r.data.nonce, signature } });
  assert.equal(r.status, 200, JSON.stringify(r.data));
  r = await call('GET', '/snapshot', { headers: { Authorization: `Bearer ${r.data.access_token}` } });
  assert.equal(r.status, 200);

  // An old app's code is ignored: it pairs as without one.
  r = await call('POST', '/pair', { body: await fresh({ code: 'k2Jf8QxM1pZ7vT0aYb3RcA' }), headers: { 'Cf-Access-Jwt-Assertion': jwt({}) } });
  assert.equal(r.status, 200, JSON.stringify(r.data));
  assert.equal(last().paired_by, 'access');

  // The cap: a box with MAX_DEVICES phones paired refuses one more, says how to make room, and pairs it once there is.
  const kept = JSON.parse(fs.readFileSync(devicesFile, 'utf8')).devices;
  const filler = Array.from({ length: MAX_DEVICES - kept.length }, (_, i) => ({ ...kept[0], device_id: `d_fill${i}`, public_key: `fill${i}` }));
  fs.writeFileSync(devicesFile, JSON.stringify({ schema: 1, devices: [...kept, ...filler] }));
  r = await pair(jwt({}));
  assert.equal(r.status, 422, JSON.stringify(r.data));
  assert.equal(r.data.error.code, 'blocked_action');
  assert.equal(r.data.error.retryable, false);
  assert.match(r.data.error.message, /swarmbox mobile revoke/);
  assert.equal(JSON.parse(fs.readFileSync(devicesFile, 'utf8')).devices.length, MAX_DEVICES, 'nothing added');
  const full = JSON.parse(fs.readFileSync(devicesFile, 'utf8'));
  full.devices[full.devices.length - 1] = { ...full.devices.at(-1), revoked: true, revoked_at: new Date().toISOString() };
  fs.writeFileSync(devicesFile, JSON.stringify(full));
  r = await pair(jwt({}));
  assert.equal(r.status, 200, JSON.stringify(r.data));
  console.log('MOBILE_ACCESS_OK');
} catch (err) {
  console.error(err);
  process.exitCode = 1;
} finally {
  gw.server.close();
  process.exit(process.exitCode || 0);
}
"""


@unittest.skipUnless(shutil.which("node"), "needs node")
class MobileAccessTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-mobile-access-")
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def test_a_device_is_someones_only_by_access_assertion(self):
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
                    .replace("ACCESS_PATH", json.dumps(os.path.join(web, "mobile-access.mjs")))
                    .replace("STORE_PATH", json.dumps(os.path.join(web, "mobile-store.mjs"))))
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
        }
        p = subprocess.run(["node", run], env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout, p.stderr))
        self.assertIn("MOBILE_ACCESS_OK", p.stdout)
        self.assertRegex(p.stdout, r"mobile: paired d_[0-9a-f]+ \(\"Phone\", android\) through Access as \"fer@example.com\"")
        answers = [line.split(" ", 2) for line in p.stdout.splitlines() if line.startswith("RESP ")]
        self.assertEqual({name for _, name, _ in answers}, {"meta", "pair-response", "error"})
        for _, name, body in answers:
            self.assertEqual(contract.errors(name, json.loads(body)), [], f"{name}: {body}")


if __name__ == "__main__":
    unittest.main(verbosity=2)
