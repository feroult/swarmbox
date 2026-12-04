"""Settings > Stacks and Settings > Packages through the real gateway (docs/stacks-design.md): GET /api/stacks hands over
`swarmbox-stack status --json`, POST /api/stacks/setup and /api/stacks/gc run those two commands and carry their last lines; a known
project (one of the status list, no other path) can be reviewed (its environment files as text) and trusted, built, upgraded or
untrusted. GET /api/packages and /api/packages/search hand over `swarmbox-stack global list` and `search`; installing, removing,
updating and refreshing take package names only. Each action is the job of the stacks (jobs.mjs): the POST answers 202 and the job
ends with the command's last lines. A project in an orphan folder of the worktree root (`swarmbox-worktree scan`) is marked, cannot
be trusted, and POST /api/stacks/orphan removes that folder (an orphan one only).

The real createGateway() on 127.0.0.1:0 with a fake HerdrClient, a fake swarmbox-stack (SWARMBOX_TEST_STACK_BIN) and a fake
swarmbox-worktree (SWARMBOX_TEST_WORKTREE_BIN) that log their arguments; a second run points SWARMBOX_TEST_STACK_BIN at a program that does not exist (an image without stacks).

Run: python3 tests/fast/test_stacks_web.py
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
from helpers import stage_herdr_web  # noqa: E402

HARNESS = r"""
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { EventEmitter } from 'node:events';
import { createGateway } from SERVER_PATH;

class FakeHc extends EventEmitter {
  constructor() { super(); this.proc = {}; }
  listSnapshot() { return []; }
  async call() { return { terminals: [] }; }
  close() {}
}
const gw = createGateway({ hc: new FakeHc() });
await new Promise((resolve) => gw.server.listen(0, '127.0.0.1', resolve));
const base = `http://127.0.0.1:${gw.server.address().port}`;
const log = process.env.FAKE_STACK_LOG;
const calls = () => (fs.existsSync(log) ? fs.readFileSync(log, 'utf8').split('\n').filter(Boolean) : []);
async function post(p, body) {
  const r = await fetch(`${base}${p}`, { method: 'POST', headers: { 'Content-Type': 'application/json', Origin: base }, body: JSON.stringify(body) });
  return { status: r.status, data: await r.json().catch(() => ({})) };
}
async function api(method, p) {
  const r = await fetch(`${base}${p}`, { method, headers: { 'Content-Type': 'application/json', Origin: base }, body: method === 'POST' ? '{}' : undefined });
  return { status: r.status, data: await r.json().catch(() => ({})) };
}
// done(r): follow the job a POST started to its end
async function done(r) {
  assert.equal(r.status, 202, JSON.stringify(r.data));
  let job = r.data.job;
  while (job.state === 'running') {
    await new Promise((resolve) => setTimeout(resolve, 20));
    job = (await api('GET', `/api/jobs/${job.id}`)).data;
  }
  return job;
}
try {
  if (process.env.MODE === 'absent') {
    const r = await api('GET', '/api/stacks');
    assert.equal(r.status, 200);
    assert.equal(r.data.available, false);
    assert.equal((await api('GET', '/api/packages')).data.available, false);
  } else {
    let r = await api('GET', '/api/stacks');
    assert.equal(r.status, 200, JSON.stringify(r.data));
    assert.equal(r.data.available, true);
    assert.equal(r.data.state, 'ready');
    const proj = process.env.PROJ;
    assert.equal(r.data.projects[0].path, proj);
    assert.equal(r.data.projects[0].agent_active, false);
    assert.equal(r.data.projects[0].orphan, null);
    let job = await done(await api('POST', '/api/stacks/setup'));
    assert.equal(job.state, 'ok');
    assert.equal(job.message, 'swarmbox-stack: ready');
    job = await done(await api('POST', '/api/stacks/gc'));
    assert.equal(job.state, 'ok');
    for (const p of ['/api/stacks/trust', '/api/stacks/init', '/api/stacks/untrust']) {
      assert.equal((await api('POST', p)).status, 404, `${p} is not an action of the box (a project's are under /api/stacks/project)`);
    }
    assert.deepEqual(calls().map((c) => c.split(' ').slice(0, 2).join(' ')), ['status --json', 'setup', 'gc']);
    // a project in an orphan folder of the worktree root (swarmbox-worktree scan): named by where it sits, never trusted, and its
    // folder (only an orphan one) can be removed
    const orphan = process.env.ORPHAN;
    const op = (await api('GET', '/api/stacks')).data.projects.find((p) => p.path === `${orphan}/mobile`);
    assert.deepEqual([op.orphan, op.repo, op.worktree, op.part], [orphan, 'shop', 'sb-wt-dead', 'mobile']);
    assert.equal((await post('/api/stacks/project', { path: op.path, action: 'trust' })).status, 409);
    assert.equal((await post('/api/stacks/orphan', { path: proj })).status, 404, 'not an orphan');
    assert.deepEqual(await post('/api/stacks/orphan', { path: orphan }), { status: 200, data: { ok: true, path: orphan } });
    assert.deepEqual(fs.readFileSync(process.env.FAKE_WT_LOG, 'utf8').split('\n').filter(Boolean).filter((c) => c !== 'scan'),
      [`remove-orphan ${orphan}`]);

    // a project: its environment files to review before Trust, then the actions on it, on a known path only
    r = await api('GET', `/api/stacks/review?path=${encodeURIComponent(proj)}`);
    assert.equal(r.status, 200);
    assert.deepEqual(r.data.files.map((f) => [f.name, f.text]), [['.envrc', 'use devenv\n'], ['devenv.nix', '{ }\n']]);
    for (const action of ['trust', 'build', 'upgrade', 'untrust']) {
      job = await done(await post('/api/stacks/project', { path: proj, action }));
      assert.equal(job.state, 'ok', `${action}: ${JSON.stringify(job)}`);
      assert.equal(job.target, proj);
    }
    assert.deepEqual(calls().filter((c) => !c.startsWith('status')).slice(2), [`trust ${proj}`, `build ${proj}`, `upgrade ${proj}`, `untrust ${proj}`]);
    assert.equal((await post('/api/stacks/project', { path: '/etc', action: 'trust' })).status, 404, 'only a known project');
    assert.equal((await api('GET', '/api/stacks/review?path=%2Fetc')).status, 404);
    assert.equal((await post('/api/stacks/project', { path: proj, action: 'init' })).status, 400);

    // Settings > Packages: the list and a search are reads; add, remove, update and refresh are jobs of the stacks, on names only
    r = await api('GET', '/api/packages');
    assert.equal(r.status, 200);
    assert.equal(r.data.available, true);
    assert.deepEqual(r.data.packages.map((p) => p.attr), ['jq']);
    r = await api('GET', `/api/packages/search?q=${encodeURIComponent('gcloud  -sdk')}`);
    assert.equal(r.status, 200);
    assert.equal(r.data.results[0].attr, 'google-cloud-sdk');
    for (const q of ['a;b', '', '$(id)']) assert.equal((await api('GET', `/api/packages/search?q=${encodeURIComponent(q)}`)).status, 400, q);
    for (const [p, body] of [['add', {}], ['add', { packages: ['rm -rf'] }], ['remove', { packages: [] }], ['refresh', { packages: ['jq'] }]]) {
      assert.equal((await post(`/api/packages/${p}`, body)).status, 400, `${p} ${JSON.stringify(body)}`);
    }
    for (const [action, names] of [['add', ['google-cloud-sdk.components.gke-gcloud-auth-plugin']], ['update', []], ['remove', ['jq']], ['refresh', []]]) {
      job = await done(await post(`/api/packages/${action}`, { packages: names }));
      assert.equal(job.state, 'ok', `${action}: ${JSON.stringify(job)}`);
      assert.equal(job.target, '@packages');
    }
    assert.deepEqual(calls().filter((c) => c.startsWith('global')), ['global list --json', 'global search --json --limit 12 gcloud sdk',
      'global add google-cloud-sdk.components.gke-gcloud-auth-plugin', 'global update', 'global remove jq', 'global refresh']);
    fs.writeFileSync(process.env.FAKE_STACK_FAIL, '1');
    job = await done(await api('POST', '/api/stacks/gc'));
    assert.equal(job.state, 'failed');
    assert.equal(job.error, 'stack_gc_failed');
    assert.match(job.message, /store is busy/);
  }
  console.log('STACKS_WEB_OK');
} catch (e) {
  console.error(e);
  process.exitCode = 1;
} finally {
  gw.server.close();
  process.exit(process.exitCode || 0);
}
"""

FAKE_STACK = """#!/bin/sh
echo "$*" >> "$FAKE_STACK_LOG"
if [ "$1" = status ]; then
  printf '{"state": "ready", "nix": "2.35.6", "programs": "devenv direnv nix-direnv", "store": {"used": 1, "free": 2}, "problems": [],
        "kvm": false, "projects": [{"path": "%s", "repo": "shop", "part": "mobile", "recipe": "Flutter", "trusted": false, "built": false},
        {"path": "%s/mobile", "repo": null, "part": null, "recipe": "Flutter", "trusted": false, "built": false}]}' "$PROJ" "$ORPHAN"
  exit 0
fi
if [ "$1 $2" = "global list" ]; then echo '{"set_up": true, "index": null, "packages": [{"attr": "jq", "version": "1.8.2"}]}'; exit 0; fi
if [ "$1 $2" = "global search" ]; then echo '{"query": "gcloud", "total": 1, "results": [{"attr": "google-cloud-sdk"}]}'; exit 0; fi
if [ -f "$FAKE_STACK_FAIL" ]; then echo "swarmbox-stack: the store is busy" >&2; exit 1; fi
echo "swarmbox-stack: ready" >&2
"""

FAKE_WT = """#!/bin/sh
echo "$*" >> "$FAKE_WT_LOG"
if [ "$1" = scan ]; then printf '{"worktrees": [], "orphans": ["%s"], "adopted": []}' "$ORPHAN"; exit 0; fi
if [ "$1" = remove-orphan ]; then printf '{"ok": true, "path": "%s"}' "$2"; exit 0; fi
echo '{"err": "usage", "msg": "unknown"}'; exit 2
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class StacksSettingsGateway(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-stacksweb.")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        web = os.path.join(self.tmp, "web")
        ws = os.path.join(web, "node_modules", "ws")
        os.makedirs(ws)
        stage_herdr_web(web)
        with open(os.path.join(ws, "package.json"), "w") as f:
            json.dump({"name": "ws", "type": "module", "main": "index.js"}, f)
        with open(os.path.join(ws, "index.js"), "w") as f:
            f.write("import { EventEmitter } from 'node:events';\n"
                    "export class WebSocketServer extends EventEmitter { constructor() { super(); this.clients = new Set(); } close() {} }\n")
        self.run_mjs = os.path.join(web, "run.mjs")
        with open(self.run_mjs, "w") as f:
            f.write(HARNESS.replace("SERVER_PATH", json.dumps(os.path.join(web, "server.mjs"))))
        self.proj = os.path.join(self.tmp, "home", "shop", "mobile")
        os.makedirs(self.proj)
        for name, text in ((".envrc", "use devenv\n"), ("devenv.nix", "{ }\n")):
            with open(os.path.join(self.proj, name), "w") as f:
                f.write(text)
        self.fake = os.path.join(self.tmp, "swarmbox-stack")
        with open(self.fake, "w") as f:
            f.write(FAKE_STACK)
        os.chmod(self.fake, 0o755)
        self.fake_wt = os.path.join(self.tmp, "swarmbox-worktree")
        with open(self.fake_wt, "w") as f:
            f.write(FAKE_WT)
        os.chmod(self.fake_wt, 0o755)
        self.orphan = os.path.join(self.tmp, "home", ".local", "share", "swarmbox", "worktrees", "shop", "sb-wt-dead")

    def gateway(self, stack_bin, mode):
        home = os.path.join(self.tmp, "home")
        env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": home, "XDG_CONFIG_HOME": os.path.join(home, ".config"),
               "XDG_DATA_HOME": os.path.join(home, ".local", "share"), "XDG_STATE_HOME": os.path.join(home, ".local", "state"),
               "SB_RUN_DIR": os.path.join(self.tmp, "run"), "SWARMBOX_TEST_STACK_BIN": stack_bin, "MODE": mode,
               "FAKE_STACK_LOG": os.path.join(self.tmp, "stack.log"), "FAKE_STACK_FAIL": os.path.join(self.tmp, "fail"), "PROJ": self.proj,
               "SWARMBOX_TEST_WORKTREE_BIN": self.fake_wt, "FAKE_WT_LOG": os.path.join(self.tmp, "wt.log"), "ORPHAN": self.orphan}
        p = subprocess.run(["node", self.run_mjs], env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout, p.stderr))
        self.assertIn("STACKS_WEB_OK", p.stdout)

    def test_status_setup_and_gc_and_nothing_else(self):
        self.gateway(self.fake, "present")

    def test_an_image_without_stacks_says_so(self):
        self.gateway(os.path.join(self.tmp, "no-such-program"), "absent")


if __name__ == "__main__":
    unittest.main(verbosity=2)
