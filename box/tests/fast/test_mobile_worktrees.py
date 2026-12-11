"""The mobile API's worktree screen (contracts/m-v1 1.9: GET /worktrees/{id} and /diff, POST /worktrees/{id}/push, /sync and
/remove) through the real gateway and the real swarmbox-worktree on real Git repositories: the detail with its commits
(author included), files and the main checkout; the diff, whole and of one file, and a path outside refused; the push of the
main checkout (refused while it is dirty, then followed through the detail until pushed); sync (synced, then a conflict
aborted); remove (refused without confirm and with unmerged commits, then forced, its tab closed, worktree.removed
journalled). Signed commands only, audited. Every /m/v1 answer is checked against the contract.

Run: python3 tests/fast/test_mobile_worktrees.py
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
WT_SCRIPT = os.path.join(ROOT, "container", "scripts", "swarmbox-worktree.py")
MODULES = [p for p in ("/usr/local/share/swarmbox/herdr-web/node_modules", os.path.join(WEB, "node_modules"))
           if os.path.isdir(os.path.join(p, "ws"))]

HARNESS = r"""
import assert from 'node:assert/strict';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { EventEmitter } from 'node:events';
import { createGateway } from './server.mjs';
import { commandSignedText } from './mobile-auth.mjs';
import { createMobileSide } from './routes-mobile.mjs';

const { subtle } = globalThis.crypto;
const home = process.env.HOME;
const state = path.join(home, '.local', 'state', 'swarmbox');
const ids = JSON.parse(process.env.WT_IDS);
const paths = JSON.parse(process.env.WT_PATHS);
const repo = process.env.REPO;
const nowS = () => Math.floor(Date.now() / 1000);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const out = (schema, data) => console.log(`RESP ${schema} ${JSON.stringify(data)}`);
const git = (cwd, ...args) => execFileSync('git', args, { cwd, encoding: 'utf8' }).trim();

// one live agent tab in the conflicting worktree: commit/resolve use it, remove closes it
const terminals = [
  { address: 't2c', name: 'claude', cwd: paths.conflict, state: 'live', argv: ['claude'], labels: { 'swarmbox.agent': 'claude', 'swarmbox.worktree': paths.conflict }, created_ms: 1 },
];
class FakeHc extends EventEmitter {
  constructor() { super(); this.proc = {}; this.terminals = new Map(terminals.map((t) => [t.address, t])); this.calls = []; }
  listSnapshot() { return terminals.filter((t) => this.terminals.has(t.address)); }
  async call(method, params = {}) {
    this.calls.push({ method, params });
    if (method === 'terminal.kill' || method === 'terminal.remove' || method === 'terminal.close') this.terminals.delete(params.terminal);
    return { ok: true, terminals: this.listSnapshot() };
  }
  close() {}
}
const hc = new FakeHc();
const mobile = createMobileSide({ env: { ...process.env, SWARMBOX_TEST_VOICE_PORT: '1' }, version: '0.9.0', log: () => {} });
const gw = createGateway({ hc, mobile, sysopPollMs: 60000, liveFallbackMs: 60000 });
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

const kp = await subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
const paired = await req('POST', '/m/v1/pair', { body: { device_public_key: b64u(await subtle.exportKey('spki', kp.publicKey)), device_name: 'Pixel', platform: 'android' } });
assert.equal(paired.status, 200, paired.text);
const { device_id: deviceId, box_id: boxId } = paired.json;
const ch = await req('POST', '/m/v1/auth/challenge', { body: { device_id: deviceId } });
const tok = await req('POST', '/m/v1/auth/token', { body: { device_id: deviceId, nonce: ch.json.nonce, signature: await sign(kp.privateKey, `${ch.json.nonce}.${deviceId}.${boxId}`) } });
const auth = { Authorization: `Bearer ${tok.json.access_token}` };
const get = (p) => req('GET', p, { headers: auth });
let keySeq = 0;
async function cmd(p, body, { unsigned = false, method = 'POST' } = {}) {
  const raw = body === undefined ? Buffer.alloc(0) : Buffer.from(JSON.stringify(body));
  const key = `wtkey${String(++keySeq).padStart(17, '0')}`;
  const ts = nowS();
  const sig = await sign(kp.privateKey, commandSignedText({ method, path: p, body: raw, key, ts, deviceId, boxId }));
  return req(method, p, { body: raw, headers: { ...auth, ...(unsigned ? {} : { 'X-SB-Signature': `v1 ts=${ts} key=${key} sig=${sig}` }) } });
}
const code = (r) => r.json && r.json.error && r.json.error.code;
const ok = (r, schema, status = 200) => { assert.equal(r.status, status, r.text); out(schema, r.json); return r.json; };

// ---- the detail: two commits ahead, one behind, by their author; the files; the main checkout one ahead of origin
let d = ok(await get(`/m/v1/worktrees/${ids.feature}`), 'worktree-detail');
assert.equal(d.ahead, 2);
assert.equal(d.behind, 1);
assert.deepEqual(d.commits.map((c) => [c.subject, c.author]), [['second', 'Ada'], ['first', 'Ada']]);
assert.deepEqual(d.files.map((f) => [f.path, f.status]), [['feature.txt', 'added']]);
assert.equal(d.can_merge, true);
assert.equal(d.main.branch, 'main');
assert.equal(d.main.upstream, 'origin/main');
assert.equal(d.main.ahead, 1);
assert.equal(d.main.push, null);
assert.equal(code(await get('/m/v1/worktrees/wt_nope')), 'no_such_worktree');
assert.equal((await req('GET', `/m/v1/worktrees/${ids.feature}`)).status, 401);

// ---- the diff: whole, of one file, and a path outside the worktree refused
d = ok(await get(`/m/v1/worktrees/${ids.feature}/diff`), 'diff');
assert.match(d.text, /\+two/);
assert.equal(d.file, null);
d = ok(await get(`/m/v1/worktrees/${ids.feature}/diff?file=feature.txt`), 'diff');
assert.equal(d.file, 'feature.txt');
assert.equal(code(await get(`/m/v1/worktrees/${ids.feature}/diff?file=../../etc/passwd`)), 'bad_request');

// ---- commands are signed
assert.equal(code(await cmd(`/m/v1/worktrees/${ids.feature}/sync`, {}, { unsigned: true })), 'bad_signature');

// ---- push: refused while the main checkout is dirty, then started and followed through the detail
const readme = path.join(repo, 'README.md'), readmeWas = fs.readFileSync(readme, 'utf8');
fs.appendFileSync(readme, 'x');   // a tracked change: an untracked file never holds main
assert.equal(code(await cmd(`/m/v1/worktrees/${ids.feature}/push`)), 'dirty_base');
fs.writeFileSync(readme, readmeWas);
const started = ok(await cmd(`/m/v1/worktrees/${ids.feature}/push`), 'push-job');
assert.equal(started.job.branch, 'main');
for (let i = 0; i < 300; i += 1) {
  d = (await get(`/m/v1/worktrees/${ids.feature}`)).json;
  if (d.main.push && d.main.push.state !== 'pushing') break;
  await sleep(50);
}
out('worktree-detail', d);
assert.equal(d.main.push.state, 'pushed', JSON.stringify(d.main.push));
assert.equal(d.main.push.job_id, started.job.job_id);
assert.equal(d.main.ahead, 0);
assert.equal(git(repo, 'rev-parse', 'origin/main'), git(repo, 'rev-parse', 'main'));

// ---- sync: the base's commit comes in; a conflicting worktree is left as it was, with its files
d = ok(await cmd(`/m/v1/worktrees/${ids.feature}/sync`, {}), 'worktree-sync-result');
assert.deepEqual([d.ok, d.synced, d.mode, d.behind], [true, true, 'merge', 0]);
const before = git(paths.conflict, 'rev-parse', 'HEAD');
d = ok(await cmd(`/m/v1/worktrees/${ids.conflict}/sync`, { rebase: true }), 'worktree-sync-result');
assert.deepEqual([d.ok, d.conflict, d.mode, d.files], [false, true, 'rebase', ['README.md']]);
assert.equal(git(paths.conflict, 'rev-parse', 'HEAD'), before);
assert.equal(code(await cmd(`/m/v1/worktrees/${ids.conflict}/sync`, { rebase: 'yes' })), 'bad_body');

// ---- 1.10 worktree writes: commit (with optional then_merge), resolve with its agent, cancel queued-merge
// feature has no live agent tab -> no_worktree_agent
assert.equal(code(await cmd(`/m/v1/worktrees/${ids.feature}/commit`, {})), 'no_worktree_agent');
assert.equal(code(await cmd(`/m/v1/worktrees/${ids.feature}/resolve`, {})), 'no_worktree_agent');
// conflict has live agent tab t2c, clean, conflicting with main
assert.equal(code(await cmd(`/m/v1/worktrees/${ids.conflict}/commit`, {})), 'nothing_to_commit');
assert.equal(code(await cmd(`/m/v1/worktrees/${ids.conflict}/commit`, { then_merge: true })), 'bad_body');
assert.equal(code(await cmd(`/m/v1/worktrees/${ids.conflict}/commit`, { message: 'nope' })), 'bad_body');
// resolve on conflicting worktree types resolve-conflict prompt into t2c
hc.calls.length = 0;
d = ok(await cmd(`/m/v1/worktrees/${ids.conflict}/resolve`, {}), 'worktree-agent-result');
assert.deepEqual([d.ok, d.agent_id, d.queued, d.goal_id], [true, 't2c', false, null]);
assert.ok(hc.calls.some((c) => c.method === 'terminal.send' && c.params.terminal === 't2c'), JSON.stringify(hc.calls));
// make conflict dirty: resolve is refused with dirty_worktree (details.uncommitted_count), commit works
fs.writeFileSync(path.join(paths.conflict, 'wip.txt'), 'wip\n');
const dirtyResolve = await cmd(`/m/v1/worktrees/${ids.conflict}/resolve`, {});
assert.equal(dirtyResolve.status, 409);
assert.equal(code(dirtyResolve), 'dirty_worktree');
assert.equal(dirtyResolve.json.error.details.uncommitted_count, 1);
d = ok(await cmd(`/m/v1/worktrees/${ids.conflict}/commit`, {}), 'worktree-agent-result');
assert.deepEqual([d.ok, d.agent_id, d.queued, d.goal_id], [true, 't2c', false, null]);
// commit with then_merge queues a merge; resolve preserves queued state; DELETE queued-merge cancels it (idempotent)
d = ok(await cmd(`/m/v1/worktrees/${ids.conflict}/commit`, { then_merge: { squash: true, clean: false } }), 'worktree-agent-result');
assert.deepEqual([d.ok, d.agent_id, d.queued, d.goal_id], [true, 't2c', true, null]);
fs.unlinkSync(path.join(paths.conflict, 'wip.txt'));
d = ok(await cmd(`/m/v1/worktrees/${ids.conflict}/resolve`, {}), 'worktree-agent-result');
assert.deepEqual([d.ok, d.agent_id, d.queued, d.goal_id], [true, 't2c', true, null]);
d = ok(await cmd(`/m/v1/worktrees/${ids.conflict}/queued-merge`, undefined, { method: 'DELETE' }), 'worktree-agent-result');
assert.deepEqual([d.ok, d.agent_id, d.queued, d.goal_id], [true, null, false, null]);
// idempotent second cancel
d = ok(await cmd(`/m/v1/worktrees/${ids.conflict}/queued-merge`, undefined, { method: 'DELETE' }), 'worktree-agent-result');
assert.deepEqual([d.ok, d.agent_id, d.queued, d.goal_id], [true, null, false, null]);

// ---- remove: confirm is required; unmerged commits refuse it; forced, it goes with its tab, and the journal says so
await req('GET', '/api/worktrees'); // the Studio's list: the worktrees no tab uses enter the snapshot
const head = (await get('/m/v1/snapshot')).json.head_seq;
assert.equal(code(await cmd(`/m/v1/worktrees/${ids.feature}/remove`, { force: true })), 'bad_body');
assert.equal(code(await cmd(`/m/v1/worktrees/${ids.feature}/remove`, { confirm: true })), 'unmerged_commits');
ok(await cmd(`/m/v1/worktrees/${ids.feature}/remove`, { confirm: true, force: true }), 'ack');
assert.equal(fs.existsSync(paths.feature), false);
assert.equal(code(await get(`/m/v1/worktrees/${ids.feature}`)), 'no_such_worktree');
await get('/m/v1/snapshot');
const events = mobile.journal.since(head).events || [];
assert.ok(events.some((e) => e.type === 'worktree.removed' && e.data.worktree_id === ids.feature), JSON.stringify(events.map((e) => e.type)));
ok(await cmd(`/m/v1/worktrees/${ids.conflict}/remove`, { confirm: true, force: true }), 'ack');
assert.equal(hc.terminals.has('t2c'), false);

const audited = new Set(fs.readFileSync(path.join(state, 'sysop', 'events.jsonl'), 'utf8').trim().split('\n').map((l) => JSON.parse(l).event));
for (const ev of [
  'mobile.worktree.push',
  'mobile.worktree.sync',
  'mobile.worktree.commit',
  'mobile.worktree.resolve',
  'mobile.worktree.cancel_queued_merge',
  'mobile.worktree.remove',
]) assert.ok(audited.has(ev), ev);

gw.shutdown();
console.log('MOBILE_WORKTREES_OK');
process.exit(0);
"""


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
        "GIT_CONFIG_COUNT": "3",
        "GIT_CONFIG_KEY_0": "maintenance.auto", "GIT_CONFIG_VALUE_0": "false",
        "GIT_CONFIG_KEY_1": "gc.auto", "GIT_CONFIG_VALUE_1": "0",
        "GIT_CONFIG_KEY_2": "init.defaultBranch", "GIT_CONFIG_VALUE_2": "main",
    }


@unittest.skipUnless(shutil.which("node") and shutil.which("git") and MODULES, "needs node, git and the ws module")
class MobileWorktreesTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-mobile-worktrees-")
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def test_detail_diff_push_sync_and_remove(self):
        home = os.path.join(self.tmp, "home")
        os.makedirs(home)
        env = {
            **git_env(home),
            "XDG_CONFIG_HOME": os.path.join(home, ".config"),
            "XDG_DATA_HOME": os.path.join(home, ".local", "share"),
            "XDG_STATE_HOME": os.path.join(home, ".local", "state"),
            "SB_RUN_DIR": os.path.join(self.tmp, "run"),
            "SWARMBOX_IMAGE_ADDONS_DIR": os.path.join(ROOT, "container", "addons"),
            "SWARMBOX_TEST_WORKTREE_BIN": WT_SCRIPT,   # this checkout's, never the box's installed one
        }

        def git(cwd, *args):
            return subprocess.run(["git", *args], cwd=cwd, env=env, check=True, capture_output=True, text=True).stdout.strip()

        def write(p, text):
            with open(p, "w", encoding="utf-8") as f:
                f.write(text)

        def commit(cwd, name, text, msg):
            write(os.path.join(cwd, name), text)
            git(cwd, "add", name)
            git(cwd, "commit", "-q", "-m", msg)

        def create(repo):
            r = subprocess.run([sys.executable, WT_SCRIPT, "create", repo, "--no-copy-env"], env=env, check=True,
                               capture_output=True, text=True)
            return json.loads(r.stdout)["path"]

        origin = os.path.join(self.tmp, "origin.git")
        git(self.tmp, "init", "-q", "--bare", origin)
        repo = os.path.join(home, "proj")
        git(self.tmp, "clone", "-q", origin, repo)
        commit(repo, "README.md", "hello\n", "init")
        git(repo, "push", "-q", "-u", "origin", "main")
        feature, conflict = create(repo), create(repo)
        commit(feature, "feature.txt", "one\n", "first")
        commit(feature, "feature.txt", "one\ntwo\n", "second")
        commit(conflict, "README.md", "theirs\n", "theirs")
        commit(repo, "README.md", "ours\n", "ours")   # main: one ahead of origin, and what both worktrees lack
        listed = json.loads(subprocess.run([sys.executable, WT_SCRIPT, "list"], env=env, check=True, capture_output=True,
                                           text=True).stdout)
        ids = {w["path"]: w["id"] for w in listed}

        web = os.path.join(self.tmp, "web")
        stage_herdr_web(web)
        os.symlink(MODULES[0], os.path.join(web, "node_modules"))
        write(os.path.join(web, "run.mjs"), HARNESS)
        env.update({
            "REPO": repo,
            "WT_IDS": json.dumps({"feature": ids[feature], "conflict": ids[conflict]}),
            "WT_PATHS": json.dumps({"feature": feature, "conflict": conflict}),
        })
        p = subprocess.run(["node", "--preserve-symlinks", "run.mjs"], cwd=web, env=env, capture_output=True, text=True, timeout=120)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout[-6000:], p.stderr[-6000:]))
        self.assertIn("MOBILE_WORKTREES_OK", p.stdout)
        answers = [line.split(" ", 2) for line in p.stdout.splitlines() if line.startswith("RESP ")]
        self.assertEqual({name for _, name, _ in answers},
                         {"worktree-detail", "diff", "push-job", "worktree-sync-result", "worktree-agent-result", "ack", "error"})
        for _, name, body in answers:
            self.assertEqual(contract.errors(name, json.loads(body)), [], f"{name}: {body}")


if __name__ == "__main__":
    unittest.main(verbosity=2)
