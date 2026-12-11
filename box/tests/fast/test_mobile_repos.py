"""The mobile API's repository writes (contracts/m-v1 1.10: POST /repos/{repo}/main and POST /repos/{repo}/merge-all)
through the real gateway and the real swarmbox-worktree on real Git repositories: main actions (commit, verify,
verify_and_push, push, fix_push, undo_merge with confirm_required), merge-all (confirm_required, dirty_base, merged,
queued, refused reasons uncommitted / nothing_to_merge / blocked / conflict / not_tried), signed and audited. Every
/m/v1 answer is checked against the contract.

Run: python3 tests/fast/test_mobile_repos.py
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
import { folderId } from './mobile-dto.mjs';
import { createMobileSide } from './routes-mobile.mjs';

const { subtle } = globalThis.crypto;
const home = process.env.HOME;
const state = path.join(home, '.local', 'state', 'swarmbox');
const ids = JSON.parse(process.env.WT_IDS);
const paths = JSON.parse(process.env.WT_PATHS);
const repo = process.env.REPO;
const repo2 = process.env.REPO2;
const repoId = folderId(`repo:${repo}`);
const repo2Id = folderId(`repo:${repo2}`);
const nowS = () => Math.floor(Date.now() / 1000);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const out = (schema, data) => console.log(`RESP ${schema} ${JSON.stringify(data)}`);
const git = (cwd, ...args) => execFileSync('git', args, { cwd, encoding: 'utf8' }).trim();

const terminals = [
  { address: 't1q', name: 'claude', cwd: paths.queued, state: 'live', argv: ['claude'], labels: { 'swarmbox.agent': 'claude', 'swarmbox.worktree': paths.queued, 'swarmbox.repo': repo }, created_ms: 1 },
];
class FakeHc extends EventEmitter {
  constructor() { super(); this.proc = {}; this.terminals = new Map(terminals.map((t) => [t.address, t])); this.calls = []; }
  listSnapshot() { return [...this.terminals.values()]; }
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
async function cmd(p, body, { unsigned = false } = {}) {
  const raw = body === undefined ? Buffer.alloc(0) : Buffer.from(JSON.stringify(body));
  const key = `rpkey${String(++keySeq).padStart(17, '0')}`;
  const ts = nowS();
  const sig = await sign(kp.privateKey, commandSignedText({ method: 'POST', path: p, body: raw, key, ts, deviceId, boxId }));
  return req('POST', p, { body: raw, headers: { ...auth, ...(unsigned ? {} : { 'X-SB-Signature': `v1 ts=${ts} key=${key} sig=${sig}` }) } });
}
const code = (r) => r.json && r.json.error && r.json.error.code;
const ok = (r, schema, status = 200) => { assert.equal(r.status, status, r.text); out(schema, r.json); return r.json; };

// ---- refusals: unsigned, unknown repo, bad_body, confirm_required
assert.equal(code(await cmd(`/m/v1/repos/${repoId}/main`, { action: 'commit' }, { unsigned: true })), 'bad_signature');
assert.equal(code(await cmd('/m/v1/repos/f_0000000000000000/main', { action: 'commit' })), 'no_such_repo');
assert.equal(code(await cmd(`/m/v1/repos/${repoId}/main`, { action: 'drop_db' })), 'bad_body');
assert.equal(code(await cmd(`/m/v1/repos/${repoId}/main`, { action: 'commit', repo })), 'bad_body');
assert.equal(code(await cmd(`/m/v1/repos/${repoId}/main`, { action: 'undo_merge' })), 'confirm_required');
assert.equal(code(await cmd(`/m/v1/repos/${repoId}/main`, { action: 'undo_merge', confirm: false })), 'confirm_required');
assert.equal(code(await cmd(`/m/v1/repos/${repoId}/merge-all`, {})), 'confirm_required');
assert.equal(code(await cmd(`/m/v1/repos/${repoId}/merge-all`, { confirm: false })), 'confirm_required');

// ---- main actions: no_main_agent, nothing_to_undo, no_failed_push
assert.equal(code(await cmd(`/m/v1/repos/${repoId}/main`, { action: 'commit' })), 'no_main_agent');
assert.equal(code(await cmd(`/m/v1/repos/${repoId}/main`, { action: 'undo_merge', confirm: true })), 'nothing_to_undo');
assert.equal(code(await cmd(`/m/v1/repos/${repoId}/main`, { action: 'fix_push' })), 'no_failed_push');

// Add a live main agent tab on repo
hc.terminals.set('t9m', { address: 't9m', name: 'claude', cwd: repo, state: 'live', argv: ['claude'], labels: { 'swarmbox.agent': 'claude', 'swarmbox.repo': repo }, created_ms: 2 });
hc.calls.length = 0;
ok(await cmd(`/m/v1/repos/${repoId}/main`, { action: 'commit' }), 'ack');
assert.ok(hc.calls.some((c) => c.method === 'terminal.send' && c.params.terminal === 't9m'), JSON.stringify(hc.calls));

hc.calls.length = 0;
ok(await cmd(`/m/v1/repos/${repoId}/main`, { action: 'verify' }), 'ack');
assert.ok(hc.calls.some((c) => c.method === 'terminal.send' && c.params.terminal === 't9m'));

ok(await cmd(`/m/v1/repos/${repoId}/main`, { action: 'verify_and_push' }), 'ack');

// ---- push on main: dirty_base refused, then push succeeds and is followed through worktree-detail
const readme = path.join(repo, 'README.md'), readmeWas = fs.readFileSync(readme, 'utf8');
fs.appendFileSync(readme, 'x');   // a tracked change: an untracked file never holds main
assert.equal(code(await cmd(`/m/v1/repos/${repoId}/main`, { action: 'push' })), 'dirty_base');
assert.equal(code(await cmd(`/m/v1/repos/${repoId}/merge-all`, { confirm: true })), 'dirty_base');
fs.writeFileSync(readme, readmeWas);

const started = ok(await cmd(`/m/v1/repos/${repoId}/main`, { action: 'push' }), 'push-job');
assert.equal(started.job.branch, 'main');
let d;
for (let i = 0; i < 300; i += 1) {
  d = (await get(`/m/v1/worktrees/${ids.ready}`)).json;
  if (d.main.push && d.main.push.state !== 'pushing') break;
  await sleep(50);
}
out('worktree-detail', d);
assert.equal(d.main.push.state, 'pushed', JSON.stringify(d.main.push));
assert.equal(d.main.push.job_id, started.job.job_id);
assert.equal(git(repo, 'rev-parse', 'origin/main'), git(repo, 'rev-parse', 'main'));

// ---- merge-all on repo: merged (ready), queued (queued), refused (dirty=uncommitted, empty=nothing_to_merge, conflict=blocked)
fs.writeFileSync(path.join(paths.queued, 'q.txt'), 'queued\n');
ok(await cmd(`/m/v1/worktrees/${ids.queued}/commit`, { then_merge: { squash: false, clean: false } }), 'worktree-agent-result');
const headBeforeMerge = git(repo, 'rev-parse', 'HEAD');
const ma = ok(await cmd(`/m/v1/repos/${repoId}/merge-all`, { confirm: true, squash: true, clean: true }), 'merge-all-result');
assert.deepEqual(ma.merged.map((e) => [e.worktree_id, e.reason]), [[ids.ready, null]]);
assert.deepEqual(ma.queued.map((e) => [e.worktree_id, e.reason]), [[ids.queued, 'waits_for_commit']]);
const refusedById = Object.fromEntries(ma.refused.map((e) => [e.worktree_id, e.reason]));
assert.equal(refusedById[ids.dirty], 'uncommitted', JSON.stringify(ma.refused));
assert.equal(refusedById[ids.empty], 'nothing_to_merge', JSON.stringify(ma.refused));
assert.equal(refusedById[ids.conflict], 'blocked', JSON.stringify(ma.refused));
assert.notEqual(git(repo, 'rev-parse', 'HEAD'), headBeforeMerge);

// ---- undo_merge restores main HEAD after the merge
ok(await cmd(`/m/v1/repos/${repoId}/main`, { action: 'undo_merge', confirm: true }), 'ack');
assert.equal(git(repo, 'rev-parse', 'HEAD'), headBeforeMerge);

// ---- fix_push after a refused push (point origin to a non-existent path so push fails)
git(repo, 'remote', 'set-url', 'origin', path.join(home, 'missing-origin.git'));
fs.writeFileSync(path.join(repo, 'pushfail.txt'), 'fail\n');
git(repo, 'add', 'pushfail.txt');
git(repo, 'commit', '-q', '-m', 'unpushable');
ok(await cmd(`/m/v1/repos/${repoId}/main`, { action: 'push' }), 'push-job');
for (let i = 0; i < 300; i += 1) {
  d = (await get(`/m/v1/worktrees/${ids.empty}`)).json;
  if (d.main.push && d.main.push.state !== 'pushing') break;
  await sleep(50);
}
assert.equal(d.main.push.state, 'push_failed', JSON.stringify(d.main.push));
hc.calls.length = 0;
ok(await cmd(`/m/v1/repos/${repoId}/main`, { action: 'fix_push' }), 'ack');
assert.ok(hc.calls.some((c) => c.method === 'terminal.send' && c.params.terminal === 't9m'));

// ---- merge-all stops at the first runtime conflict and marks remaining candidates not_tried
const ma2 = ok(await cmd(`/m/v1/repos/${repo2Id}/merge-all`, { confirm: true }), 'merge-all-result');
assert.equal(ma2.merged.length, 1, JSON.stringify(ma2));
assert.deepEqual(ma2.refused.map((e) => e.reason), ['conflict', 'not_tried'], JSON.stringify(ma2.refused));

const audited = new Set(fs.readFileSync(path.join(state, 'sysop', 'events.jsonl'), 'utf8').trim().split('\n').map((l) => JSON.parse(l).event));
for (const ev of ['mobile.repo.main', 'mobile.repo.merge_all']) assert.ok(audited.has(ev), ev);

gw.shutdown();
console.log('MOBILE_REPOS_OK');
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
class MobileReposTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-mobile-repos-")
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def test_main_actions_and_merge_all(self):
        home = os.path.join(self.tmp, "home")
        os.makedirs(home)
        env = {
            **git_env(home),
            "XDG_CONFIG_HOME": os.path.join(home, ".config"),
            "XDG_DATA_HOME": os.path.join(home, ".local", "share"),
            "XDG_STATE_HOME": os.path.join(home, ".local", "state"),
            "SB_RUN_DIR": os.path.join(self.tmp, "run"),
            "SWARMBOX_IMAGE_ADDONS_DIR": os.path.join(ROOT, "container", "addons"),
            "SWARMBOX_TEST_WORKTREE_BIN": WT_SCRIPT,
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

        def create(repo_dir, branch=None):
            args = [sys.executable, WT_SCRIPT, "create", repo_dir, "--no-copy-env"]
            if branch:
                args.extend(["--branch", branch])
            r = subprocess.run(args, env=env, check=True, capture_output=True, text=True)
            return json.loads(r.stdout)["path"]

        # Repo 1: main actions + mixed merge-all
        origin = os.path.join(self.tmp, "origin.git")
        git(self.tmp, "init", "-q", "--bare", origin)
        repo = os.path.join(home, "proj")
        git(self.tmp, "clone", "-q", origin, repo)
        commit(repo, "README.md", "hello\n", "init")
        git(repo, "push", "-q", "-u", "origin", "main")

        ready = create(repo, "sb/a-ready")
        queued = create(repo, "sb/b-queued")
        dirty = create(repo, "sb/c-dirty")
        empty = create(repo, "sb/d-empty")
        conflict = create(repo, "sb/e-conflict")

        commit(ready, "ready.txt", "ready\n", "ready work")
        write(os.path.join(dirty, "dirty.txt"), "wip\n")
        commit(conflict, "README.md", "theirs\n", "conflict work")
        commit(repo, "README.md", "ours\n", "main ahead")

        # Repo 2: three clean candidates; the first two edit the same line of shared.txt so #2 conflicts after #1 merges,
        # and #3 is marked not_tried.
        repo2 = os.path.join(home, "proj2")
        os.makedirs(repo2)
        git(repo2, "init", "-q")
        commit(repo2, "shared.txt", "base\n", "init")
        c1 = create(repo2, "sb/1-first")
        c2 = create(repo2, "sb/2-second")
        c3 = create(repo2, "sb/3-third")
        commit(c1, "shared.txt", "from-first\n", "first")
        commit(c2, "shared.txt", "from-second\n", "second")
        commit(c3, "shared.txt", "from-third\n", "third")

        listed = json.loads(subprocess.run([sys.executable, WT_SCRIPT, "list"], env=env, check=True, capture_output=True,
                                           text=True).stdout)
        ids = {w["path"]: w["id"] for w in listed}

        web = os.path.join(self.tmp, "web")
        stage_herdr_web(web)
        os.symlink(MODULES[0], os.path.join(web, "node_modules"))
        write(os.path.join(web, "run.mjs"), HARNESS)
        env.update({
            "REPO": repo,
            "REPO2": repo2,
            "WT_IDS": json.dumps({
                "ready": ids[ready],
                "queued": ids[queued],
                "dirty": ids[dirty],
                "empty": ids[empty],
                "conflict": ids[conflict],
            }),
            "WT_PATHS": json.dumps({
                "ready": ready,
                "queued": queued,
                "dirty": dirty,
                "empty": empty,
                "conflict": conflict,
            }),
        })
        p = subprocess.run(["node", "--preserve-symlinks", "run.mjs"], cwd=web, env=env, capture_output=True, text=True, timeout=120)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout[-6000:], p.stderr[-6000:]))
        self.assertIn("MOBILE_REPOS_OK", p.stdout)
        answers = [line.split(" ", 2) for line in p.stdout.splitlines() if line.startswith("RESP ")]
        self.assertEqual({name for _, name, _ in answers},
                         {"ack", "push-job", "merge-all-result", "worktree-agent-result", "worktree-detail", "error"})
        for _, name, body in answers:
            self.assertEqual(contract.errors(name, json.loads(body)), [], f"{name}: {body}")


if __name__ == "__main__":
    unittest.main(verbosity=2)
