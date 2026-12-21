"""Settings > Storage through the real gateway: GET /api/storage hands over `swarmbox-disk status --json`
({ available: false } on an image without it); POST /api/storage/clean validates the target (400 bad_storage_target),
runs `clean TARGET` as THE job of storage (jobs.mjs key `storage`, 409 job_busy while one runs), and ends with the
command's summary or failure line. Also checks storage-notice.js background polling (`X-SwarmBox-Background: 1`, quiet 503).

The real createGateway() on 127.0.0.1:0 with a fake HerdrClient and a fake swarmbox-disk (SWARMBOX_TEST_DISK_BIN) that
logs its arguments.

Run: python3 tests/fast/test_storage_web.py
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
from helpers import ROOT, stage_herdr_web  # noqa: E402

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
const log = process.env.FAKE_LOG;
const calls = () => (fs.existsSync(log) ? fs.readFileSync(log, 'utf8').split('\n').filter(Boolean) : []);
async function api(method, p, body) {
  const r = await fetch(`${base}${p}`, {
    method,
    headers: { 'Content-Type': 'application/json', Origin: base },
    body: method === 'POST' ? JSON.stringify(body || {}) : undefined,
  });
  return { status: r.status, data: await r.json().catch(() => ({})) };
}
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
    const r = await api('GET', '/api/storage');
    assert.deepEqual([r.status, r.data], [200, { available: false }]);
  } else {
    const r = await api('GET', '/api/storage');
    assert.equal(r.status, 200, JSON.stringify(r.data));
    assert.equal(r.data.available, true);
    assert.equal(r.data.disk.level, 'warn');
    assert.equal(r.data.buckets.caches.reclaimable, 816000000);
    assert.equal(r.data.actions.length, 5);

    const bad = await api('POST', '/api/storage/clean', { target: 'volumes' });
    assert.deepEqual([bad.status, bad.data.error], [400, 'bad_storage_target']);

    // Slow clean verifies busy conflict (409 job_busy) while another storage job runs
    const first = await api('POST', '/api/storage/clean', { target: 'nix' });
    assert.equal(first.status, 202, JSON.stringify(first.data));
    const conflict = await api('POST', '/api/storage/clean', { target: 'caches' });
    assert.equal(conflict.status, 409, JSON.stringify(conflict.data));
    assert.equal(conflict.data.error, 'job_busy');
    assert.equal(conflict.data.job.id, first.data.job.id);
    const firstDone = await done(first);
    assert.deepEqual([firstDone.state, firstDone.key, firstDone.target, firstDone.message],
      ['ok', 'storage', 'nix', 'freed 1.4 GB']);

    const safeDone = await done(await api('POST', '/api/storage/clean', { target: 'safe' }));
    assert.deepEqual([safeDone.state, safeDone.key, safeDone.target, safeDone.message],
      ['ok', 'storage', 'safe', 'freed 1.7 GB']);

    const failDone = await done(await api('POST', '/api/storage/clean', { target: 'worktrees' }));
    assert.deepEqual([failDone.state, failDone.error, failDone.message],
      ['failed', 'storage_clean_failed', 'worktree lock held']);

    assert.deepEqual(calls(), ['status --json', 'clean nix', 'clean safe', 'clean worktrees']);
  }
  console.log('STORAGE_WEB_OK');
} catch (e) {
  console.error(e);
  process.exitCode = 1;
} finally {
  gw.server.close();
  process.exit(process.exitCode || 0);
}
"""

FAKE = """#!/bin/sh
echo "$*" >> "$FAKE_LOG"
if [ "$1" = status ]; then
  cat <<'JSON'
{"disk":{"path":"/home/agent","total":62277025792,"used":52935471923,"free":9341553869,"percent":85.0,"level":"warn"},"buckets":{"containers":{"size":2300000000,"reclaimable":2300000000,"available":true,"detail":"4 images, 0 in use"},"nix":{"size":5400000000,"available":true},"worktrees":{"size":3100000,"reclaimable":0,"count":0,"available":true},"addons":{"size":2100000000},"agents":{"size":1200000000,"reclaimable":900000000,"old_versions":3},"caches":{"size":816000000,"reclaimable":816000000},"system":{"size":41116371923}},"actions":[{"id":"containers","reclaimable":2300000000,"available":true,"safe":false},{"id":"nix","reclaimable":null,"available":true,"safe":false},{"id":"worktrees","reclaimable":0,"available":true,"safe":false},{"id":"agents","reclaimable":900000000,"available":true,"safe":true},{"id":"caches","reclaimable":816000000,"available":true,"safe":true}]}
JSON
  exit 0
fi
if [ "$1" = clean ] && [ "$2" = nix ]; then
  echo "swarmbox-disk: running nix gc" >&2
  sleep 0.25
  echo "swarmbox-disk: freed 1.4 GB" >&2
  exit 0
fi
if [ "$1" = clean ] && [ "$2" = safe ]; then
  echo "freed 1.7 GB"
  exit 0
fi
echo "swarmbox-disk: worktree lock held" >&2
exit 1
"""

NOTICE_HARNESS = r"""
import assert from 'node:assert/strict';

const fetched = [];
let nextResponse = { ok: false, status: 503, json: async () => ({}) };
globalThis.fetch = async (url, opts) => {
  fetched.push({ url, headers: opts && opts.headers ? opts.headers : {} });
  return nextResponse;
};
globalThis.document = {
  visibilityState: 'visible',
  querySelectorAll: () => [],
  querySelector: () => null,
  getElementById: () => null,
};

const { pollStorage, storageNoticeLevel } = await import(NOTICE_PATH);
assert.equal(storageNoticeLevel({ available: true, disk: { level: 'ok' } }), '');
assert.equal(storageNoticeLevel({ available: true, disk: { level: 'warn' } }), 'warn');
assert.equal(storageNoticeLevel({ available: true, disk: { level: 'critical' } }), 'critical');
assert.equal(storageNoticeLevel({ available: false, disk: { level: 'critical' } }), '');

// 503 from a sleeping host is ignored quietly and sends X-SwarmBox-Background: 1
await pollStorage();
assert.equal(fetched.length, 1);
assert.equal(fetched[0].url, '/api/storage');
assert.equal(fetched[0].headers['X-SwarmBox-Background'], '1');

// Hidden tab does not poll at all
globalThis.document.visibilityState = 'hidden';
await pollStorage();
assert.equal(fetched.length, 1);

console.log('STORAGE_NOTICE_OK');
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class StorageSettingsGateway(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-storageweb.")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.web = os.path.join(self.tmp, "web")
        ws = os.path.join(self.web, "node_modules", "ws")
        os.makedirs(ws)
        stage_herdr_web(self.web)
        with open(os.path.join(ws, "package.json"), "w") as f:
            json.dump({"name": "ws", "type": "module", "main": "index.js"}, f)
        with open(os.path.join(ws, "index.js"), "w") as f:
            f.write("import { EventEmitter } from 'node:events';\n"
                    "export class WebSocketServer extends EventEmitter { constructor() { super(); this.clients = new Set(); } close() {} }\n")
        self.run_mjs = os.path.join(self.web, "run.mjs")
        with open(self.run_mjs, "w") as f:
            f.write(HARNESS.replace("SERVER_PATH", json.dumps(os.path.join(self.web, "server.mjs"))))
        self.fake = os.path.join(self.tmp, "swarmbox-disk")
        with open(self.fake, "w") as f:
            f.write(FAKE)
        os.chmod(self.fake, 0o755)

    def gateway(self, bin_path, mode):
        home = os.path.join(self.tmp, "home")
        env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": home, "XDG_CONFIG_HOME": os.path.join(home, ".config"),
               "XDG_DATA_HOME": os.path.join(home, ".local", "share"), "XDG_STATE_HOME": os.path.join(home, ".local", "state"),
               "SB_RUN_DIR": os.path.join(self.tmp, "run"), "SWARMBOX_TEST_DISK_BIN": bin_path, "MODE": mode,
               "FAKE_LOG": os.path.join(self.tmp, "storage.log")}
        p = subprocess.run(["node", self.run_mjs], env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout, p.stderr))
        self.assertIn("STORAGE_WEB_OK", p.stdout)

    def test_status_clean_validation_busy_conflict_and_failure(self):
        self.gateway(self.fake, "present")

    def test_an_image_without_swarmbox_disk_says_so(self):
        self.gateway(os.path.join(self.tmp, "no-such-program"), "absent")

    def test_storage_notice_polls_with_background_header_and_skips_hidden(self):
        notice_path = os.path.join(ROOT, "container", "web", "herdr", "public", "app", "storage-notice.js")
        script = NOTICE_HARNESS.replace("NOTICE_PATH", json.dumps("file://" + notice_path))
        p = subprocess.run(["node", "--input-type=module", "-e", script], capture_output=True, text=True, timeout=30)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout, p.stderr))
        self.assertIn("STORAGE_NOTICE_OK", p.stdout)


if __name__ == "__main__":
    unittest.main(verbosity=2)
