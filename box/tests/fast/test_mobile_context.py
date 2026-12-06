"""The mobile API's repository context (contracts/m-v1 1.14, capability repos.context: GET /repos/{repo}/context and
POST /repos/{repo}/context/rewrite) through the real gateway, on real Git repositories and the sysop's digests folder in a
mktemp HOME, with a fake swarmbox-sysop: ready, writing, failed and cut digests, the refusals (no_such_repo, no_context,
bad_body, an unsigned rewrite), and Rewrite running the sysop's context --force on the repository, signed and audited.
Every /m/v1 answer is checked against the contract.

Run: python3 tests/fast/test_mobile_context.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import contract  # noqa: E402
from helpers import ROOT, stage_herdr_web  # noqa: E402
from waiting import wait_until  # noqa: E402

WEB = os.path.join(ROOT, "container", "web", "herdr")
MODULES = [p for p in ("/usr/local/share/swarmbox/herdr-web/node_modules", os.path.join(WEB, "node_modules"))
           if os.path.isdir(os.path.join(p, "ws"))]

HARNESS = r"""
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { EventEmitter } from 'node:events';
import { createGateway } from './server.mjs';
import { commandSignedText } from './mobile-auth.mjs';
import { folderId } from './mobile-dto.mjs';
import { createMobileSide } from './routes-mobile.mjs';

const { subtle } = globalThis.crypto;
const state = path.join(process.env.XDG_STATE_HOME, 'swarmbox');
const digests = path.join(state, 'sysop', 'digests');
const repo = process.env.REPO;
const bare = process.env.BARE_REPO;
const repoId = folderId(`repo:${repo}`);
const bareId = folderId(`repo:${bare}`);
const nowS = () => Math.floor(Date.now() / 1000);
const out = (schema, data) => console.log(`RESP ${schema} ${JSON.stringify(data)}`);
// the sysop's key of a repository: its Git common folder's SHA-1 (digest.py repo_of)
const keyOf = (top) => createHash('sha1').update(fs.realpathSync(path.join(top, '.git'))).digest('hex').slice(0, 16);
const KEY = keyOf(repo);
const KEY2 = keyOf(bare);
const events = path.join(state, 'sysop', 'system_events.jsonl');
const event = (e) => fs.appendFileSync(events, JSON.stringify({ kind: 'autocontext', ...e }) + '\n');

const terminals = [
  { address: 't1q', name: 'claude', cwd: repo, state: 'live', argv: ['claude'], labels: { 'swarmbox.agent': 'claude', 'swarmbox.repo': repo }, created_ms: 1 },
  { address: 't2q', name: 'claude', cwd: bare, state: 'live', argv: ['claude'], labels: { 'swarmbox.agent': 'claude', 'swarmbox.repo': bare }, created_ms: 2 },
];
class FakeHc extends EventEmitter {
  constructor() { super(); this.proc = {}; this.terminals = new Map(terminals.map((t) => [t.address, t])); }
  listSnapshot() { return [...this.terminals.values()]; }
  async call() { return { ok: true, terminals: this.listSnapshot() }; }
  close() {}
}
const mobile = createMobileSide({ env: { ...process.env, SWARMBOX_TEST_VOICE_PORT: '1' }, version: '0.9.0', log: () => {} });
const gw = createGateway({ hc: new FakeHc(), mobile, sysopPollMs: 60000, liveFallbackMs: 60000 });
await new Promise((r) => gw.server.listen(0, '127.0.0.1', r));
const port = gw.server.address().port;

function req(method, p, { body, headers = {} } = {}) {
  const raw = body === undefined ? Buffer.alloc(0) : Buffer.isBuffer(body) ? body : Buffer.from(JSON.stringify(body));
  return new Promise((resolve, reject) => {
    const r = http.request({ host: '127.0.0.1', port, method, path: p, headers: { ...(raw.length ? { 'Content-Type': 'application/json' } : {}), ...headers } }, (res) => {
      const c = [];
      res.on('data', (x) => c.push(x));
      res.on('end', () => {
        const text = Buffer.concat(c).toString('utf8');
        let json = null;
        try { json = JSON.parse(text); } catch (_) {}
        if (p.startsWith('/m/v1/') && json && json.error && typeof json.error === 'object') out('error', json);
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

const kp = await subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
const paired = await req('POST', '/m/v1/pair', { body: { device_public_key: b64u(await subtle.exportKey('spki', kp.publicKey)), device_name: 'Pixel', platform: 'android' } });
assert.equal(paired.status, 200, paired.text);
const { device_id: deviceId, box_id: boxId } = paired.json;
const ch = await req('POST', '/m/v1/auth/challenge', { body: { device_id: deviceId } });
const tok = await req('POST', '/m/v1/auth/token', { body: { device_id: deviceId, nonce: ch.json.nonce, signature: await sign(kp.privateKey, `${ch.json.nonce}.${deviceId}.${boxId}`) } });
const auth = { Authorization: `Bearer ${tok.json.access_token}` };
const get = (p) => req('GET', p, { headers: auth });
let keySeq = 0;
async function cmd(p, body, { unsigned = false } = {}) {
  const raw = body === undefined ? Buffer.alloc(0) : Buffer.from(JSON.stringify(body));
  const key = `ctxkey${String(++keySeq).padStart(16, '0')}`;
  const ts = nowS();
  const sig = await sign(kp.privateKey, commandSignedText({ method: 'POST', path: p, body: raw, key, ts, deviceId, boxId }));
  return req('POST', p, { body: raw, headers: { ...auth, ...(unsigned ? {} : { 'X-SB-Signature': `v1 ts=${ts} key=${key} sig=${sig}` }) } });
}
const code = (r) => r.json && r.json.error && r.json.error.code;
const ok = (r, schema, status = 200) => { assert.equal(r.status, status, r.text); out(schema, r.json); return r.json; };
const ctxOf = (id) => `/m/v1/repos/${id}/context`;

// ---- the capability, with the sysop's addon
const meta = ok(await req('GET', '/m/v1/meta'), 'meta');
assert.ok(meta.capabilities.includes('repos.context'), JSON.stringify(meta.capabilities));

// ---- refusals: no token, an unknown repository, one with no digest yet
assert.equal((await req('GET', ctxOf(repoId))).status, 401);
assert.equal(code(await get(ctxOf('f_0000000000000000'))), 'no_such_repo');
assert.equal(code(await get(ctxOf(repoId))), 'no_context');

// ---- ready: the digest's text, when it was written and from which commit
fs.mkdirSync(path.join(digests, 'repos'), { recursive: true });
fs.writeFileSync(path.join(digests, 'repos', `${KEY}.json`), JSON.stringify({ base: 'a'.repeat(40), at: nowS() - 3600, repo: 'proj', top: repo }));
fs.writeFileSync(path.join(digests, 'repos', `${KEY}.md`), '## Purpose\nA calculator.\n');
const ready = ok(await get(ctxOf(repoId)), 'repo-context');
assert.deepEqual([ready.repo, ready.name, ready.state, ready.text, ready.truncated, ready.base_commit, ready.error],
  [repoId, 'proj', 'ready', '## Purpose\nA calculator.\n', false, 'a'.repeat(12), null]);
assert.ok(ready.age_sec >= 3599 && ready.age_sec < 3700, String(ready.age_sec));
assert.ok(Math.abs(Date.parse(ready.written_at) / 1000 - (nowS() - 3600)) < 5, ready.written_at);

// ---- a digest over 256 KiB comes cut, and says so
fs.writeFileSync(path.join(digests, 'repos', `${KEY}.md`), 'x'.repeat(300 * 1024));
const cut = ok(await get(ctxOf(repoId)), 'repo-context');
assert.deepEqual([cut.text.length, cut.truncated], [256 * 1024, true]);
fs.writeFileSync(path.join(digests, 'repos', `${KEY}.md`), '## Purpose\nA calculator.\n');

// ---- writing again: the last text stays readable while the sysop writes the new one
event({ phase: 'started', key: KEY, repo: 'proj', commit: 'b'.repeat(12), ts: nowS(), top: repo });
const writing = ok(await get(ctxOf(repoId)), 'repo-context');
assert.deepEqual([writing.state, writing.text], ['writing', '## Purpose\nA calculator.\n']);

// ---- a first write that failed: no text, no time, the sysop's error
event({ phase: 'failed', key: KEY2, repo: 'bare', commit: 'c'.repeat(12), ts: nowS(), top: bare, error: 'the model did not answer' });
const failed = ok(await get(ctxOf(bareId)), 'repo-context');
assert.deepEqual([failed.state, failed.text, failed.written_at, failed.age_sec, failed.base_commit, failed.error],
  ['failed', null, null, null, null, 'the model did not answer']);

// ---- rewrite: signed, an empty object, the sysop's context --force on the repository, 202
assert.equal(code(await cmd(`${ctxOf(repoId)}/rewrite`, {}, { unsigned: true })), 'bad_signature');
assert.equal(code(await cmd(`${ctxOf(repoId)}/rewrite`, { key: KEY })), 'bad_body');
assert.equal(code(await cmd(`${ctxOf('f_0000000000000000')}/rewrite`, {})), 'no_such_repo');
const log = process.env.FAKE_SYSOP_LOG;
ok(await cmd(`${ctxOf(bareId)}/rewrite`, {}), 'ack', 202);
for (let i = 0; i < 1000 && !fs.existsSync(log); i++) await new Promise((r) => setTimeout(r, 10));
assert.deepEqual(fs.readFileSync(log, 'utf8').trim().split('\n'), ['context', '--force', bare]);
assert.equal((await req('GET', `${ctxOf(repoId)}/rewrite`, { headers: auth })).status, 404, 'rewrite is a POST');

const audited = fs.readFileSync(path.join(state, 'sysop', 'events.jsonl'), 'utf8').trim().split('\n').map((l) => JSON.parse(l));
const rw = audited.find((e) => e.event === 'mobile.repo.context_rewrite');
assert.ok(rw, 'the rewrite is audited');
assert.equal(rw.folder_id, bareId);

gw.shutdown();
console.log('MOBILE_CONTEXT_OK');
process.exit(0);
"""

FAKE_SYSOP = """#!/bin/sh
echo $$ >> "$FAKE_SYSOP_LOG.pids"
{ for a in "$@"; do printf '%s\\n' "$a"; done; } > "$FAKE_SYSOP_LOG.tmp"
mv "$FAKE_SYSOP_LOG.tmp" "$FAKE_SYSOP_LOG"
"""


def running(pid):
    """a process that is alive and not a zombie"""
    try:
        with open("/proc/%d/stat" % pid) as f:
            return f.read().rsplit(")", 1)[1].split()[0] != "Z"
    except (OSError, IndexError):
        try:
            os.kill(pid, 0)
        except OSError:
            return False
        return not os.path.isdir("/proc/self")


def git_env(home):
    return {
        "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
        "HOME": home,
        "GIT_AUTHOR_NAME": "Ada",
        "GIT_AUTHOR_EMAIL": "ada@example.com",
        "GIT_COMMITTER_NAME": "Ada",
        "GIT_COMMITTER_EMAIL": "ada@example.com",
        "GIT_CONFIG_GLOBAL": "/dev/null",
        "GIT_CONFIG_SYSTEM": "/dev/null",
        "GIT_CONFIG_COUNT": "1",
        "GIT_CONFIG_KEY_0": "init.defaultBranch", "GIT_CONFIG_VALUE_0": "main",
    }


@unittest.skipUnless(shutil.which("node") and shutil.which("git") and MODULES, "needs node, git and the ws module")
class MobileContextTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-mobile-context-")
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def test_read_and_rewrite_a_repository_context(self):
        home = os.path.join(self.tmp, "home")
        os.makedirs(home)
        env = {
            **git_env(home),
            "XDG_CONFIG_HOME": os.path.join(home, ".config"),
            "XDG_DATA_HOME": os.path.join(home, ".local", "share"),
            "XDG_STATE_HOME": os.path.join(home, ".local", "state"),
            "SB_RUN_DIR": os.path.join(self.tmp, "run"),
            "SWARMBOX_IMAGE_ADDONS_DIR": os.path.join(ROOT, "container", "addons"),
            "FAKE_SYSOP_LOG": os.path.join(self.tmp, "sysop.log"),
        }
        repos = {}
        for name in ("proj", "bare"):
            d = os.path.join(home, name)
            os.makedirs(d)
            for args in (["init", "-q"], ["commit", "-q", "--allow-empty", "-m", "init"]):
                subprocess.run(["git", *args], cwd=d, env=env, check=True, capture_output=True)
            repos[name] = d

        web = os.path.join(self.tmp, "web")
        stage_herdr_web(web)
        os.symlink(MODULES[0], os.path.join(web, "node_modules"))
        with open(os.path.join(web, "run.mjs"), "w") as f:
            f.write(HARNESS)
        sysop = os.path.join(self.tmp, "fake-sysop")
        with open(sysop, "w") as f:
            f.write(FAKE_SYSOP)
        os.chmod(sysop, 0o755)
        env.update({"REPO": repos["proj"], "BARE_REPO": repos["bare"], "SWARMBOX_TEST_SYSOP_BIN": sysop})

        p = subprocess.run(["node", "--preserve-symlinks", "run.mjs"], cwd=web, env=env, capture_output=True, text=True,
                           timeout=60)
        # the rewrite starts the sysop in the background: it may still be exiting after its log is in place
        try:
            with open(env["FAKE_SYSOP_LOG"] + ".pids") as f:
                pids = [int(x) for x in f.read().split()]
        except OSError:
            pids = []
        wait_until(lambda: not any(running(x) for x in pids), 10)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout[-6000:], p.stderr[-6000:]))
        self.assertIn("MOBILE_CONTEXT_OK", p.stdout)
        answers = [line.split(" ", 2) for line in p.stdout.splitlines() if line.startswith("RESP ")]
        self.assertEqual({name for _, name, _ in answers}, {"meta", "repo-context", "ack", "error"})
        for _, name, body in answers:
            self.assertEqual(contract.errors(name, json.loads(body)), [], f"{name}: {body}")


if __name__ == "__main__":
    unittest.main(verbosity=2)
