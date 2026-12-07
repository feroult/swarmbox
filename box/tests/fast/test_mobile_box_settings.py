"""The mobile API's box settings (contracts/m-v1 1.12: GET and PATCH /box/settings, capability box.settings) through the real
gateway: the read of the languages, the default agent, the worktree mode and the facts (fake swarmbox-stack and swarmbox-box);
the signed, scoped and audited write to the same files as the Studio (language.json, worktree-prefs.json, session-prefs.json),
its refusals, and every /m/v1 answer validated against the 1.12 schemas.

Run: python3 tests/fast/test_mobile_box_settings.py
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

FAKE_STACK = """#!/bin/sh
[ "$1 $2 $3" = "global list --json" ] || exit 2
echo '{"set_up": true, "profile": "/nix/var/global", "index": null, "packages": [{"attr": "ripgrep"}, {"attr": "jq"}, {"attr": "htop"}]}'
"""
FAKE_BOX = """#!/bin/sh
[ "$1" = "status" ] || exit 2
echo '{"reachable": true, "status": {"warden": "on", "image": {"current": "localhost/swarmbox:0.42.0", "previous": null}}, "origin": null}'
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
import { defaultAgent } from './agents.mjs';

const { subtle } = globalThis.crypto;
const home = process.env.HOME;
const configDir = path.join(home, '.config', 'swarmbox');
const stateDir = path.join(home, '.local', 'state', 'swarmbox');
const auditFile = path.join(stateDir, 'sysop', 'events.jsonl');
const readJson = (name) => JSON.parse(fs.readFileSync(path.join(configDir, name), 'utf8'));
const nowS = () => Math.floor(Date.now() / 1000);
const out = (schema, data) => console.log(`RESP ${schema} ${JSON.stringify(data)}`);
fs.mkdirSync(configDir, { recursive: true });
fs.mkdirSync(path.join(stateDir, 'sysop'), { recursive: true });
fs.writeFileSync(path.join(configDir, 'session-prefs.json'), JSON.stringify({ boot_mode: 'parked' }));

class FakeHc extends EventEmitter {
  constructor() { super(); this.proc = {}; }
  listSnapshot() { return []; }
  async call() { return { ok: true, terminals: [] }; }
  close() {}
}
const mobile = createMobileSide({ env: { ...process.env, SWARMBOX_TEST_VOICE_PORT: '1' }, version: '0.42.0', log: () => {} });
const gw = createGateway({ hc: new FakeHc(), mobile, sysopPollMs: 60000, liveFallbackMs: 60000 });
await new Promise((r) => gw.server.listen(0, '127.0.0.1', r));
const port = gw.server.address().port;

function req(method, p, { body, headers = {} } = {}) {
  const raw = body === undefined ? Buffer.alloc(0) : Buffer.isBuffer(body) ? body : Buffer.from(JSON.stringify(body));
  return new Promise((resolve, reject) => {
    const r = http.request({ host: '127.0.0.1', port, method, path: p,
      headers: { ...(raw.length ? { 'Content-Type': 'application/json', 'Content-Length': String(raw.length) } : {}), ...headers } }, (res) => {
      const c = [];
      res.on('data', (x) => c.push(x));
      res.on('end', () => {
        const text = Buffer.concat(c).toString('utf8');
        let json = null;
        try { json = JSON.parse(text); } catch (_) {}
        if (json && json.error) out('error', json);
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
  const { device_id: deviceId, box_id: boxId } = paired.json;
  if (scopes) {
    const devFile = path.join(stateDir, 'mobile', 'devices.json');
    const doc = JSON.parse(fs.readFileSync(devFile, 'utf8'));
    doc.devices.find((x) => x.device_id === deviceId).scopes = scopes;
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
async function patch(body, { dev = phone, unsigned = false } = {}) {
  const p = '/m/v1/box/settings';
  const raw = Buffer.from(JSON.stringify(body));
  const key = `bskey${String(++keySeq).padStart(17, '0')}`;
  const ts = nowS();
  const sig = await sign(dev.priv, commandSignedText({ method: 'PATCH', path: p, body: raw, key, ts, deviceId: dev.deviceId, boxId: dev.boxId }));
  return req('PATCH', p, { body: raw, headers: { ...dev.auth, ...(unsigned ? {} : { 'X-SB-Signature': `v1 ts=${ts} key=${key} sig=${sig}` }) } });
}
const code = (r) => r.json && r.json.error && r.json.error.code;
const ok = (r, schema) => { assert.equal(r.status, 200, r.text); out(schema, r.json); return r.json; };

try {
  const meta = ok(await req('GET', '/m/v1/meta'), 'meta');
  assert.equal(meta.api_version, '1.15');
  assert.ok(meta.capabilities.includes('box.settings'));

  // ---- the read: what the Studio's files and the box say
  assert.equal(code(await req('GET', '/m/v1/box/settings')), 'bad_token');
  let s = ok(await req('GET', '/m/v1/box/settings', { headers: reader.auth }), 'box-settings');
  assert.equal(s.agent_language, 'auto');
  assert.equal(s.ui_language, 'auto');
  assert.equal(s.worktree_mode, 'ask');
  assert.equal(s.default_agent, 'claude');
  assert.deepEqual(s.agents.map((a) => a.id).sort(), ['claude', 'opencode']);
  assert.deepEqual(s.facts, {
    version: '0.42.0', commit: s.facts.commit, image: 'localhost/swarmbox:0.42.0', voice_model: 'small', packages: 3,
    local_models: null, addons: 3,
  });

  // ---- the write's gates and refusals
  assert.equal(code(await patch({ agent_language: 'pt-BR' }, { dev: reader })), 'scope_denied');
  assert.equal(code(await patch({ agent_language: 'pt-BR' }, { unsigned: true })), 'bad_signature');
  assert.equal(code(await patch({})), 'bad_body');
  assert.equal(code(await patch({ theme: 'nord' })), 'bad_body');
  assert.equal(code(await patch({ ui_language: 'es-ES' })), 'bad_body');
  assert.equal(code(await patch({ worktree_mode: 'auto' })), 'bad_body');
  assert.equal(code(await patch({ default_agent: 'gcloud' })), 'unknown_agent');
  assert.equal(code(await patch({ default_agent: 'codex' })), 'unknown_agent', 'an agent not installed');
  assert.equal(fs.existsSync(path.join(configDir, 'language.json')), false, 'a refused write changes nothing');

  // ---- the write: the same files as the Studio, and the answer is the settings after it
  s = ok(await patch({ agent_language: 'pt-BR', ui_language: 'en-US' }), 'box-settings');
  assert.equal(s.agent_language, 'pt-BR');
  assert.equal(s.ui_language, 'en-US');
  assert.equal(readJson('language.json').agent, 'pt-BR');
  assert.equal((await req('GET', '/m/v1/meta')).json.ui_language, 'en-US');

  for (const [wire, box] of [['new', 'auto'], ['same', 'off'], ['ask', 'ask']]) {
    s = ok(await patch({ worktree_mode: wire }), 'box-settings');
    assert.equal(s.worktree_mode, wire);
    assert.equal(readJson('worktree-prefs.json').mode, box);
  }

  s = ok(await patch({ default_agent: 'opencode' }), 'box-settings');
  assert.equal(s.default_agent, 'opencode');
  assert.deepEqual(readJson('session-prefs.json'), { boot_mode: 'parked', default_agent: 'opencode' });
  assert.equal(defaultAgent(process.env), 'opencode', 'the box choice wins over the host AGENT everywhere');

  const audited = fs.readFileSync(auditFile, 'utf8').trim().split('\n').map((l) => JSON.parse(l)).filter((e) => e.event === 'mobile.box.settings');
  assert.equal(audited.length, 5, "one audit entry per accepted write, none for a refused one");
  console.log('MOBILE_BOX_SETTINGS_OK');
} finally {
  mobile.stop();
  gw.server.close();
  gw.hub?.stop?.();
}
"""


@unittest.skipUnless(shutil.which("node") and MODULES, "needs node and the ws module")
class MobileBoxSettingsTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-mobile-box-settings-")
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def fake(self, name, text):
        p = os.path.join(self.tmp, name)
        with open(p, "w", encoding="utf-8") as f:
            f.write(text)
        os.chmod(p, stat.S_IRWXU)
        return p

    def test_read_and_write_the_box_settings(self):
        home = os.path.join(self.tmp, "home")
        data = os.path.join(home, ".local", "share", "swarmbox", "addons")
        for name, sub in (("claude", "self"), ("opencode", "current"), ("voice", "current")):
            os.makedirs(os.path.join(data, name, sub))
            open(os.path.join(data, name, sub, ".swarmbox-env"), "w").close()
        image_state = os.path.join(self.tmp, "image-state")
        os.makedirs(image_state)

        web = os.path.join(self.tmp, "web")
        stage_herdr_web(web)
        os.symlink(MODULES[0], os.path.join(web, "node_modules"))
        with open(os.path.join(web, "run.mjs"), "w", encoding="utf-8") as f:
            f.write(HARNESS)
        addons = os.path.join(ROOT, "container", "addons")
        env = {
            **os.environ,
            "HOME": home,
            "XDG_CONFIG_HOME": os.path.join(home, ".config"),
            "XDG_DATA_HOME": os.path.join(home, ".local", "share"),
            "XDG_STATE_HOME": os.path.join(home, ".local", "state"),
            "SB_RUN_DIR": os.path.join(self.tmp, "run"),
            "SWARMBOX_IMAGE_ADDONS_DIR": addons,
            "SWARMBOX_TEST_IMAGE_ADDONS": addons,
            "SWARMBOX_TEST_USER_ADDONS": os.path.join(self.tmp, "no-user-addons"),
            "SWARMBOX_TEST_IMAGE_STATE": image_state,
            "SWARMBOX_TEST_STACK_BIN": self.fake("fake-stack", FAKE_STACK),
            "SWARMBOX_TEST_BOX_BIN": self.fake("fake-box", FAKE_BOX),
            "SWARMBOX_TEST_MODELS_BIN": "",
            "SWARMBOX_AGENT": "claude",
            "SWARMBOX_WITH": "",
            "SWARMBOX_VOICE_STT_MODEL": "small",
        }
        p = subprocess.run(["node", "--preserve-symlinks", "run.mjs"], cwd=web, env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout[-6000:], p.stderr[-6000:]))
        self.assertIn("MOBILE_BOX_SETTINGS_OK", p.stdout)
        answers = [line.split(" ", 2) for line in p.stdout.splitlines() if line.startswith("RESP ")]
        self.assertEqual({name for _, name, _ in answers}, {"meta", "box-settings", "error"})
        for _, name, body in answers:
            self.assertEqual(contract.errors(name, json.loads(body)), [], f"{name}: {body}")


if __name__ == "__main__":
    unittest.main()
