"""Settings > Containers through the real gateway (docs/nested-podman.md, "Freeing space"): GET /api/containers hands over
`swarmbox-podman status --json` ({ available: false } on an image without it); POST /api/containers/prune and /remove run
`prune WHAT` and `rm KIND NAME...` as THE job of the containers (jobs.mjs), which ends with the command's last lines, its failure too.
The refusals of a bad kind or name are in test_api_errors.py.

The real createGateway() on 127.0.0.1:0 with a fake HerdrClient and a fake swarmbox-podman (SWARMBOX_TEST_CONTAINERS_BIN) that
logs its arguments.

Run: python3 tests/fast/test_containers_web.py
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
const log = process.env.FAKE_LOG;
const calls = () => (fs.existsSync(log) ? fs.readFileSync(log, 'utf8').split('\n').filter(Boolean) : []);
async function api(method, p, body) {
  const r = await fetch(`${base}${p}`, { method, headers: { 'Content-Type': 'application/json', Origin: base },
    body: method === 'POST' ? JSON.stringify(body || {}) : undefined });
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
    const r = await api('GET', '/api/containers');
    assert.deepEqual([r.status, r.data], [200, { available: false }]);
  } else {
    const r = await api('GET', '/api/containers');
    assert.equal(r.status, 200, JSON.stringify(r.data));
    assert.deepEqual(r.data.prune, { stopped: 2, dangling: 0, unused: 1, volumes: 0 });
    assert.deepEqual(r.data.api, { mode: 'on-demand', running: false, supervised: true }, 'the mode of the API service comes with the status');
    let a = await api('POST', '/api/containers/api', { mode: 'always' });
    assert.deepEqual([a.status, a.data.api.mode], [200, 'always']);
    a = await api('POST', '/api/containers/api', { mode: 'sometimes' });
    assert.deepEqual([a.status, a.data.error], [400, 'bad_api_mode']);
    let job = await done(await api('POST', '/api/containers/prune', { what: 'all' }));
    assert.deepEqual([job.state, job.key, job.target, job.message], ['ok', 'containers', 'all', 'freed 1.2 GB']);
    job = await done(await api('POST', '/api/containers/remove', { kind: 'container', names: ['mongo'] }));
    assert.deepEqual([job.state, job.error, job.message], ['failed', 'containers_remove_failed', 'container mongo: mongo is running: stop it first']);
    assert.deepEqual(calls(), ['status --json', 'api --json', 'api always', 'api --json', 'prune all', 'rm container mongo']);
  }
  console.log('CONTAINERS_WEB_OK');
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
if [ "$1" = status ]; then echo '{"available": true, "prune": {"stopped": 2, "dangling": 0, "unused": 1, "volumes": 0}}'; exit 0; fi
if [ "$1" = api ] && [ "$2" = --json ]; then cat "$FAKE_LOG.mode" 2>/dev/null || echo '{"mode": "on-demand", "running": false, "supervised": true}'; exit 0; fi
if [ "$1" = api ]; then echo "{\\"mode\\": \\"$2\\", \\"running\\": true, \\"supervised\\": true}" > "$FAKE_LOG.mode"; exit 0; fi
if [ "$1" = prune ]; then echo "swarmbox-podman: removing" >&2; echo "swarmbox-podman: freed 1.2 GB" >&2; exit 0; fi
echo "swarmbox-podman: container mongo: mongo is running: stop it first" >&2
exit 1
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class ContainersSettingsGateway(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-containersweb.")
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
        self.fake = os.path.join(self.tmp, "swarmbox-podman")
        with open(self.fake, "w") as f:
            f.write(FAKE)
        os.chmod(self.fake, 0o755)

    def gateway(self, bin_path, mode):
        home = os.path.join(self.tmp, "home")
        env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": home, "XDG_CONFIG_HOME": os.path.join(home, ".config"),
               "XDG_DATA_HOME": os.path.join(home, ".local", "share"), "XDG_STATE_HOME": os.path.join(home, ".local", "state"),
               "SB_RUN_DIR": os.path.join(self.tmp, "run"), "SWARMBOX_TEST_CONTAINERS_BIN": bin_path, "MODE": mode,
               "FAKE_LOG": os.path.join(self.tmp, "containers.log")}
        p = subprocess.run(["node", self.run_mjs], env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout, p.stderr))
        self.assertIn("CONTAINERS_WEB_OK", p.stdout)

    def test_status_prune_and_a_refused_removal(self):
        self.gateway(self.fake, "present")

    def test_an_image_without_swarmbox_containers_says_so(self):
        self.gateway(os.path.join(self.tmp, "no-such-program"), "absent")


if __name__ == "__main__":
    unittest.main(verbosity=2)
