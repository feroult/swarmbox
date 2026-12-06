"""The mobile API's box administration and sysop settings (contracts/m-v1 1.14, capability box.admin; 04-contracts §4.11) through
the real gateway, with fake swarmbox-stack, swarmbox-box, swarmbox-addon, swarmbox-models and swarmbox-worktree: the box.admin scope
(never a default, given at pairing only while the owner opened it, taken back at once), step-up on every call, the confirms the box
enforces, jobs (busy, followed, cancelled), the restart answered before it runs, stacks, packages, addons and local models; PATCH
/sysop/config's 1.14 fields written where the sysop reads them, and meta.sysop. Every /m/v1 answer is validated against the schemas.

Run: python3 tests/fast/test_mobile_admin.py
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

FAKE_STACK = r"""#!/bin/sh
echo "stack $*" >> "$FAKE_LOG"
case "$1" in
status) cat <<EOF
{"state": "ready", "nix": "2.24.9", "programs": "x", "store": {"used": 1000, "free": 2000}, "problems": [], "kvm": false,
 "projects": [{"path": "$HOME/proj", "recipe": "flutter", "trusted": false, "built": false, "packages": [], "android": false,
  "envrc": "ok", "envrc_version": 1, "repo": "proj", "part": null, "branch": "main", "worktree": null}]}
EOF
;;
global)
  case "$2" in
  list) echo '{"set_up": true, "profile": "/nix/g", "index": null, "packages": [{"attr": "ripgrep", "version": "14.1", "description": "fast grep"}, {"attr": "bad name"}]}' ;;
  search) echo '{"query": "rip", "total": 1, "results": [{"attr": "ripgrep", "version": "14.1", "program": "rg", "description": "fast grep", "installed": true}]}' ;;
  *) echo "global $3" >&2; sleep 0.4 ;;
  esac ;;
trust|build) echo "$1 of $2" >&2; sleep 0.4 ;;
gc) echo "freed 10 MB" >&2 ;;
esac
"""
FAKE_BOX = r"""#!/bin/sh
echo "box $1 asked" >> "$FAKE_LOG"
sleep 0.4
echo "box $1 ran" >> "$FAKE_LOG"
"""
FAKE_ADDON = r"""#!/bin/sh
echo "addon $*" >> "$FAKE_LOG"
[ "$1" = where ] && exit 1
exit 0
"""
FAKE_MODELS = r"""#!/bin/sh
echo "models $*" >> "$FAKE_LOG"
case "$1" in
status) echo '{"settings": {"model": "qwen3-8b"}, "gpu": {"free_mb": 8000, "total_mb": 24000}, "device": "gpu", "problem": null,
  "model": "qwen3-8b", "service": {"running": true, "loaded": true, "loaded_model": "qwen3-8b"},
  "models": [{"name": "qwen3-8b", "size": 5000000000, "context": 32768, "need_mb": 7000, "downloaded": true},
             {"name": "gemma-3-4b", "size": 3000000000, "context": 8192, "need_mb": 4000.5, "downloaded": false}]}' ;;
fetch) echo "downloading $2" >&2; sleep 0.3 ;;
search) echo '{"query": "qwen", "weights": {}, "results": [{"repo": "Qwen/Qwen3-8B-GGUF", "score": 87.4, "downloads": 10, "likes": 2}]}' ;;
engine) [ "$2" = update ] && sleep 0.3 ;;
esac
exit 0
"""
FAKE_WORKTREE = """#!/bin/sh
echo '{"worktrees": [], "orphans": []}'
"""

COMMON = r"""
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
const stateDir = path.join(home, '.local', 'state', 'swarmbox');
const auditFile = path.join(stateDir, 'sysop', 'events.jsonl');
const nowS = () => Math.floor(Date.now() / 1000);
const out = (schema, data) => console.log(`RESP ${schema} ${JSON.stringify(data)}`);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const fakeLog = () => (fs.existsSync(process.env.FAKE_LOG) ? fs.readFileSync(process.env.FAKE_LOG, 'utf8') : '');
fs.mkdirSync(path.join(stateDir, 'sysop'), { recursive: true });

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
const devFile = path.join(stateDir, 'mobile', 'devices.json');
function setScopes(deviceId, scopes) {
  const doc = JSON.parse(fs.readFileSync(devFile, 'utf8'));
  doc.devices.find((x) => x.device_id === deviceId).scopes = scopes;
  fs.writeFileSync(devFile, JSON.stringify(doc, null, 2));
}
async function makeDevice(scopes = null) {
  const kp = await subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
  const paired = await req('POST', '/m/v1/pair', {
    body: { device_public_key: b64u(await subtle.exportKey('spki', kp.publicKey)), device_name: 'Phone', platform: 'ios' },
  });
  out('pair-response', paired.json);
  const { device_id: deviceId, box_id: boxId } = paired.json;
  if (scopes) setScopes(deviceId, scopes);
  const ch = await req('POST', '/m/v1/auth/challenge', { body: { device_id: deviceId } });
  const tok = await req('POST', '/m/v1/auth/token', {
    body: { device_id: deviceId, nonce: ch.json.nonce, signature: await sign(kp.privateKey, `${ch.json.nonce}.${deviceId}.${boxId}`) },
  });
  return { deviceId, boxId, paired: paired.json, priv: kp.privateKey, auth: { Authorization: `Bearer ${tok.json.access_token}` } };
}
let keySeq = 0;
/** A signed call (step-up by default) of `dev`. */
async function cmd(dev, method, p, body = undefined, { stepUp = true, unsigned = false } = {}) {
  const raw = body === undefined ? Buffer.alloc(0) : Buffer.from(JSON.stringify(body));
  const key = `adkey${String(++keySeq).padStart(17, '0')}`;
  const ts = nowS();
  const sig = await sign(dev.priv, commandSignedText({ method, path: p, body: raw, key, ts, deviceId: dev.deviceId, boxId: dev.boxId }));
  const header = `v1 ts=${ts} key=${key}${stepUp ? ' step_up=1' : ''} sig=${sig}`;
  return req(method, p, { body: raw.length ? raw : undefined, headers: { ...dev.auth, ...(unsigned ? {} : { 'X-SB-Signature': header }) } });
}
const code = (r) => r.json && r.json.error && r.json.error.code;
const answer = (r, status, schema) => { assert.equal(r.status, status, r.text); out(schema, r.json); return r.json; };
const audited = (event) => (fs.existsSync(auditFile) ? fs.readFileSync(auditFile, 'utf8').trim().split('\n') : [])
  .filter(Boolean).map((l) => JSON.parse(l)).filter((e) => e.event === event);
"""

ADMIN = COMMON + r"""
try {
  const meta = answer(await req('GET', '/m/v1/meta'), 200, 'meta');
  assert.ok(meta.capabilities.includes('box.admin'));

  // ---- the scope: never a default; given at pairing only while the owner opened it, to one phone; taken back at once
  const plain = await makeDevice();
  assert.ok(!plain.paired.scopes.includes('box.admin'));
  assert.equal(code(await cmd(plain, 'GET', '/m/v1/jobs')), 'scope_denied');
  fs.writeFileSync(path.join(stateDir, 'mobile', 'admin-pairing.json'), JSON.stringify({ until: new Date(Date.now() + 60000).toISOString() }));
  const admin = await makeDevice();
  assert.ok(admin.paired.scopes.includes('box.admin'), 'paired while the owner allowed it');
  assert.equal(fs.existsSync(path.join(stateDir, 'mobile', 'admin-pairing.json')), false, 'one phone per opening');
  const next = await makeDevice();
  assert.ok(!next.paired.scopes.includes('box.admin'));

  // ---- step-up and the signature, on reads too
  assert.equal(code(await cmd(admin, 'GET', '/m/v1/jobs', undefined, { stepUp: false })), 'step_up_required');
  assert.equal(code(await cmd(admin, 'GET', '/m/v1/jobs', undefined, { unsigned: true })), 'bad_signature');
  answer(await cmd(admin, 'GET', '/m/v1/jobs'), 200, 'job-list');

  // ---- the confirms the box enforces: nothing runs, nothing is audited without confirm: true
  const before = fakeLog();
  for (const [p, body] of [['/m/v1/box/restart', {}], ['/m/v1/stacks/gc', { confirm: false }], ['/m/v1/packages/ripgrep', { action: 'remove' }],
    ['/m/v1/models/gemma-3-4b', { action: 'remove' }], ['/m/v1/models/engine', { action: 'reset' }],
    ['/m/v1/jobs/00000000-0000-0000-0000-000000000000/cancel', {}]]) {
    assert.equal(code(await cmd(admin, 'POST', p, body)), 'confirm_required', p);
  }
  assert.equal(fakeLog(), before, 'a refused write runs nothing');
  assert.equal(audited('mobile.admin.box.restart').length, 0);

  // ---- stacks: the list with ~ paths, trust as a job, busy while it runs, followed to its end
  const stacks = answer(await cmd(admin, 'GET', '/m/v1/stacks'), 200, 'stack-list');
  assert.equal(stacks.state, 'ready');
  assert.deepEqual(stacks.projects.map((p) => p.path), ['~/proj']);
  assert.equal(code(await cmd(admin, 'POST', '/m/v1/stacks/project', { path: '~/nope', action: 'trust' })), 'unknown_project');
  assert.equal(code(await cmd(admin, 'POST', '/m/v1/stacks/project', { path: '~/proj', action: 'untrust' })), 'bad_body');
  const trust = answer(await cmd(admin, 'POST', '/m/v1/stacks/project', { path: '~/proj', action: 'trust' }), 202, 'job').job;
  assert.equal(trust.state, 'running');
  const busy = answer(await cmd(admin, 'POST', '/m/v1/stacks/gc', { confirm: true }), 409, 'error');
  assert.equal(busy.error.code, 'job_busy');
  assert.equal(busy.error.details.job.id, trust.id);
  assert.equal(answer(await cmd(admin, 'GET', '/m/v1/stacks'), 200, 'stack-list').running_job.id, trust.id);
  async function done(id) {
    for (let i = 0; i < 100; i++) {
      const j = answer(await cmd(admin, 'GET', `/m/v1/jobs/${id}`), 200, 'job').job;
      if (j.state !== 'running') return j;
      await sleep(50);
    }
    throw new Error(`job ${id} never ended`);
  }
  const trusted = await done(trust.id);
  assert.equal(trusted.state, 'ok');
  assert.match(trusted.log_tail, new RegExp(`trust of ${home}/proj`));
  assert.ok(fakeLog().includes(`stack trust ${home}/proj`));
  assert.equal((await done(answer(await cmd(admin, 'POST', '/m/v1/stacks/gc', { confirm: true }), 202, 'job').job.id)).state, 'ok');
  assert.equal(code(await cmd(admin, 'GET', '/m/v1/jobs/00000000-0000-0000-0000-000000000000')), 'job_lost');

  // ---- packages
  const pkgs = answer(await cmd(admin, 'GET', '/m/v1/packages'), 200, 'package-list');
  assert.deepEqual(pkgs.packages.map((p) => p.name), ['ripgrep'], 'a name the contract cannot carry is left out');
  answer(await cmd(admin, 'GET', '/m/v1/packages/search?q=rip'), 200, 'package-search-result');
  assert.equal(code(await cmd(admin, 'GET', '/m/v1/packages/search?q=%24%28x%29')), 'bad_search');
  assert.equal(code(await cmd(admin, 'POST', '/m/v1/packages/ba%20d', { action: 'add' })), 'bad_packages');
  const add = answer(await cmd(admin, 'POST', '/m/v1/packages/jq', { action: 'add' }), 202, 'job').job;
  assert.equal((await done(add.id)).state, 'ok');
  assert.ok(fakeLog().includes('stack global add jq'));
  await done(answer(await cmd(admin, 'POST', '/m/v1/packages/jq', { action: 'remove', confirm: true }), 202, 'job').job.id);

  // ---- addons
  const addons = answer(await cmd(admin, 'GET', '/m/v1/addons'), 200, 'addon-list').addons;
  const voice = addons.find((a) => a.name === 'voice');
  assert.equal(voice.installed, true);
  assert.equal(voice.restarts_service, true);
  assert.equal(code(await cmd(admin, 'POST', '/m/v1/addons/nope', { action: 'enable' })), 'unknown_addon');
  assert.equal(code(await cmd(admin, 'POST', '/m/v1/addons/codex', { action: 'disable' })), 'addon_remove_refused');
  assert.equal((await done(answer(await cmd(admin, 'POST', '/m/v1/addons/codex', { action: 'enable' }), 202, 'job').job.id)).state, 'ok');
  assert.ok(fakeLog().includes('addon install codex'));

  // ---- local models
  const models = answer(await cmd(admin, 'GET', '/m/v1/models'), 200, 'model-list');
  assert.equal(models.active_model, 'qwen3-8b');
  assert.deepEqual(models.models.map((x) => [x.id, x.loaded, x.is_default]), [['qwen3-8b', true, true], ['gemma-3-4b', false, false]]);
  answer(await cmd(admin, 'GET', '/m/v1/models/search?q=qwen'), 200, 'model-search-result');
  assert.equal(code(await cmd(admin, 'POST', '/m/v1/models/nope', { action: 'unload' })), 'unknown_model');
  assert.equal(code(await cmd(admin, 'POST', '/m/v1/models/qwen3-8b', { action: 'remove', confirm: true })), 'model_in_use');
  answer(await cmd(admin, 'POST', '/m/v1/models/qwen3-8b', { action: 'unload' }), 200, 'ack');
  answer(await cmd(admin, 'POST', '/m/v1/models/qwen3-8b', { action: 'default' }), 200, 'ack');
  assert.ok(fakeLog().includes('models use --model qwen3-8b'));
  const load = answer(await cmd(admin, 'POST', '/m/v1/models/gemma-3-4b', { action: 'load' }), 202, 'job').job;
  assert.equal(load.action, 'load');
  assert.equal((await done(load.id)).state, 'ok');
  assert.ok(fakeLog().includes('models fetch gemma-3-4b') && fakeLog().includes('models use --model gemma-3-4b'), 'downloaded, then the model in use');
  await done(answer(await cmd(admin, 'POST', '/m/v1/models/add', { ref: 'Qwen/Qwen3-8B-GGUF/q4.gguf', name: 'qwen-q4' }), 202, 'job').job.id);
  assert.equal(code(await cmd(admin, 'POST', '/m/v1/models/add', { ref: 'a b' })), 'bad_model_ref');
  const engine = answer(await cmd(admin, 'POST', '/m/v1/models/engine', { action: 'update', backend: 'basalt' }), 202, 'job').job;
  assert.equal(engine.cancellable, true);
  const cancelled = answer(await cmd(admin, 'POST', `/m/v1/jobs/${engine.id}/cancel`, { confirm: true }), 200, 'job').job;
  assert.equal(cancelled.id, engine.id);
  assert.equal((await done(engine.id)).state, 'cancelled');
  assert.equal(code(await cmd(admin, 'POST', `/m/v1/jobs/${engine.id}/cancel`, { confirm: true })), 'job_not_cancellable');
  answer(await cmd(admin, 'POST', '/m/v1/models/engine', { action: 'reset', confirm: true }), 200, 'ack');
  assert.equal(code(await cmd(admin, 'POST', '/m/v1/models/engine', { action: 'update', backend: 'cuda' })), 'bad_engine_backend');

  // ---- restart: answered (202) before swarmbox-box has run, so the app sees the drop and reconnects
  const restart = answer(await cmd(admin, 'POST', '/m/v1/box/restart', { confirm: true }), 202, 'job').job;
  assert.equal(restart.state, 'running');
  assert.ok(!fakeLog().includes('box restart ran'), 'the answer came before the restart');
  assert.equal(code(await cmd(admin, 'POST', '/m/v1/box/restart', { confirm: true })), 'job_busy');
  assert.equal((await done(restart.id)).state, 'ok');
  assert.equal(audited('mobile.admin.box.restart').length, 1, 'audited once, the busy one too is not a second restart');

  answer(await cmd(admin, 'GET', '/m/v1/jobs'), 200, 'job-list');

  // ---- taken back: at the next call, not at the next login
  setScopes(admin.deviceId, admin.paired.scopes.filter((s) => s !== 'box.admin'));
  assert.equal(code(await cmd(admin, 'GET', '/m/v1/jobs')), 'scope_denied');
  console.log('MOBILE_ADMIN_OK');
} finally {
  mobile.stop();
  gw.server.close();
  gw.hub?.stop?.();
}
"""

SYSOP = COMMON + r"""
const cfgFile = path.join(stateDir, 'sysop', 'config.json');
try {
  const phone = await makeDevice();
  let meta = answer(await req('GET', '/m/v1/meta'), 200, 'meta');
  assert.deepEqual(meta.sysop, {
    autonomy: 'full-auto', brain: 'custom', model: 'auto', countdown: 2.5, autoname: false, autocontext: true, summaries: 'auto',
    brains: ['auto', 'claude', 'custom'], models: ['auto', 'sonnet'],
  }, 'the Studio\'s settings (a command template reads as custom)');

  for (const body of [{}, { brain: 'custom' }, { brain: 'codex' }, { model: 'gpt-9' }, { countdown: 31 }, { countdown: 1.5 },
    { autoname: 'yes' }, { summaries: 'sometimes' }, { theme: 'nord' }]) {
    assert.equal(code(await cmd(phone, 'PATCH', '/m/v1/sysop/config', body, { stepUp: false })), 'bad_body', JSON.stringify(body));
  }
  assert.equal(fs.existsSync(cfgFile), false, 'a refused write changes nothing');

  answer(await cmd(phone, 'PATCH', '/m/v1/sysop/config', { brain: 'claude', model: 'sonnet', countdown: 0, autoname: true,
    autocontext: false, summaries: 'off' }, { stepUp: false }), 200, 'ack');
  const written = JSON.parse(fs.readFileSync(cfgFile, 'utf8'));
  assert.deepEqual([written.brain, written.model, written.countdown, written.autoname, written.autocontext, written.summaries, written.updated_by],
    ['claude', 'sonnet', 0, true, false, 'off', phone.deviceId]);
  answer(await cmd(phone, 'PATCH', '/m/v1/sysop/config', { autonomy: 'confirm-all' }, { stepUp: false }), 200, 'ack');
  assert.equal(JSON.parse(fs.readFileSync(cfgFile, 'utf8')).brain, 'claude', 'a write keeps what it does not change');

  meta = answer(await req('GET', '/m/v1/meta'), 200, 'meta');
  assert.deepEqual(meta.sysop, {
    autonomy: 'confirm-all', brain: 'claude', model: 'sonnet', countdown: 0, autoname: true, autocontext: false, summaries: 'off',
    brains: ['auto', 'claude'], models: ['auto', 'sonnet'],
  });
  assert.ok(!meta.capabilities.includes('summaries'), 'summaries off');
  assert.equal(audited('mobile.sysop.config').length, 2);
  console.log('MOBILE_SYSOP_CONFIG_OK');
} finally {
  mobile.stop();
  gw.server.close();
  gw.hub?.stop?.();
}
"""


@unittest.skipUnless(shutil.which("node") and MODULES, "needs node and the ws module")
class MobileAdminTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-mobile-admin-")
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def fake(self, name, text):
        p = os.path.join(self.tmp, name)
        with open(p, "w", encoding="utf-8") as f:
            f.write(text)
        os.chmod(p, stat.S_IRWXU)
        return p

    def run_harness(self, script, marker, env_over=None):
        home = os.path.join(self.tmp, "home")
        data = os.path.join(home, ".local", "share", "swarmbox", "addons")
        for name, sub in (("claude", "self"), ("voice", "current")):
            os.makedirs(os.path.join(data, name, sub))
            open(os.path.join(data, name, sub, ".swarmbox-env"), "w").close()
        image_state = os.path.join(self.tmp, "image-state")
        os.makedirs(image_state)
        web = os.path.join(self.tmp, "web")
        stage_herdr_web(web)
        os.symlink(MODULES[0], os.path.join(web, "node_modules"))
        with open(os.path.join(web, "run.mjs"), "w", encoding="utf-8") as f:
            f.write(script)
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
            "SWARMBOX_TEST_ADDON_BIN": self.fake("fake-addon", FAKE_ADDON),
            "SWARMBOX_TEST_MODELS_BIN": self.fake("fake-models", FAKE_MODELS),
            "SWARMBOX_TEST_WORKTREE_BIN": self.fake("fake-worktree", FAKE_WORKTREE),
            "FAKE_LOG": os.path.join(self.tmp, "fake.log"),
            "SWARMBOX_AGENT": "claude",
            "SWARMBOX_WITH": "",
            **(env_over or {}),
        }
        for k in [k for k in env if k.startswith("SWARMBOX_SYSOP_") and k not in (env_over or {})]:
            del env[k]
        p = subprocess.run(["node", "--preserve-symlinks", "run.mjs"], cwd=web, env=env, capture_output=True, text=True, timeout=90)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout[-6000:], p.stderr[-6000:]))
        self.assertIn(marker, p.stdout)
        answers = [line.split(" ", 2) for line in p.stdout.splitlines() if line.startswith("RESP ")]
        for _, name, body in answers:
            self.assertEqual(contract.errors(name, json.loads(body)), [], f"{name}: {body}")
        return {name for _, name, _ in answers}

    def test_box_administration(self):
        seen = self.run_harness(ADMIN, "MOBILE_ADMIN_OK")
        self.assertTrue({"job", "job-list", "stack-list", "package-list", "package-search-result", "addon-list", "model-list",
                         "model-search-result", "ack", "error"} <= seen, seen)

    def test_sysop_settings(self):
        self.run_harness(SYSOP, "MOBILE_SYSOP_CONFIG_OK", {
            "SWARMBOX_SYSOP_BRAIN": "claude -p {mcp_config}",
            "SWARMBOX_SYSOP_COUNTDOWN": "2.5",
            "SWARMBOX_SYSOP_AUTONAME": "0",
        })


if __name__ == "__main__":
    unittest.main()
