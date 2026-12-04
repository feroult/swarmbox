"""Settings > System > Box through the real gateway (routes-box.mjs, docs/warden-design.md): GET /api/box runs `swarmbox-box status
--json` (with --cached unless ?fresh=1) and adds the gateway's instance; each POST /api/box/<verb> is a job of `swarmbox-box <verb>`,
whose exit code becomes the job's error (3 no warden, 4 busy). The real createGateway() on 127.0.0.1:0 with a fake HerdrClient and a
fake swarmbox-box (SWARMBOX_TEST_BOX_BIN) that logs its arguments.

Run: python3 tests/fast/test_box_web.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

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
const log = process.env.FAKE_BOX_LOG;
const calls = () => (fs.existsSync(log) ? fs.readFileSync(log, 'utf8').split('\n').filter(Boolean) : []);
async function api(method, p, body = {}, origin = base) {
  const r = await fetch(`${base}${p}`, { method, headers: { 'Content-Type': 'application/json', Origin: origin }, body: method === 'POST' ? JSON.stringify(body) : undefined });
  return { status: r.status, data: await r.json().catch(() => ({})) };
}
async function act(p, body) {
  const r = await api('POST', p, body);
  if (r.status !== 202) return r;
  let job = r.data.job;
  while (job.state === 'running') {
    await new Promise((resolve) => setTimeout(resolve, 20));
    job = (await api('GET', `/api/jobs/${job.id}`)).data;
  }
  return { status: r.status, data: job };
}
try {
  // status: cached by default (polling does not wake the host), fresh on demand; the instance names this gateway
  let r = await api('GET', '/api/box');
  assert.equal(r.status, 200, JSON.stringify(r.data));
  assert.equal(r.data.status.warden, 'on');
  assert.match(r.data.instance, /^[0-9a-f-]{36}$/);
  assert.equal(r.data.job, null);
  await api('GET', '/api/box?fresh=1');
  assert.deepEqual(calls(), ['status --json --cached', 'status --json']);

  // a status that is no JSON is a 502 with the command's words
  fs.writeFileSync(process.env.FAKE_BOX_BADSTATUS, '1');
  r = await api('GET', '/api/box');
  assert.equal(r.status, 502);
  assert.equal(r.data.error, 'box_status_failed');
  fs.unlinkSync(process.env.FAKE_BOX_BADSTATUS);

  // each verb runs swarmbox-box with it; rebuild passes the path and --no-cache
  r = await act('/api/box/restart');
  assert.equal(r.data.state, 'ok', JSON.stringify(r.data));
  assert.equal(r.data.result.instance.length, 36);
  r = await act('/api/box/rebuild', { from: '/home/agent/swarmbox', noCache: true });
  assert.equal(r.data.state, 'ok');
  assert.deepEqual(calls().slice(3), ['restart', 'rebuild --from /home/agent/swarmbox --no-cache']);

  // exit 3 and 4 become the job's error
  fs.writeFileSync(process.env.FAKE_BOX_RC, '3');
  r = await act('/api/box/reset');
  assert.equal(r.data.state, 'failed');
  assert.equal(r.data.error, 'box_no_warden');
  assert.match(r.data.message, /swarmbox warden on/);
  fs.writeFileSync(process.env.FAKE_BOX_RC, '4');
  assert.equal((await act('/api/box/release')).data.error, 'box_busy');
  fs.unlinkSync(process.env.FAKE_BOX_RC);

  // refused before anything runs: an unknown verb, a path that could be an option, a cross-origin call
  const before = calls().length;
  assert.equal((await api('POST', '/api/box/explode')).status, 404);
  assert.equal((await api('POST', '/api/box/rebuild', { from: '--help' })).data.error, 'bad_box_path');
  assert.equal((await api('POST', '/api/box/rebuild', { from: '/a\nb' })).status, 400);
  assert.equal((await api('POST', '/api/box/restart', {}, 'https://evil.example')).status, 403);
  assert.equal(calls().length, before, 'a refused call runs nothing');
  console.log('BOX_WEB_OK');
} catch (e) {
  console.error(e);
  process.exitCode = 1;
} finally {
  gw.server.close();
  process.exit(process.exitCode || 0);
}
"""

FAKE_BOX = """#!/bin/sh
echo "$*" >> "$FAKE_BOX_LOG"
if [ "$1" = status ]; then
  if [ -f "$FAKE_BOX_BADSTATUS" ]; then echo "swarmbox-box: broken" >&2; exit 1; fi
  echo '{"reachable": null, "socket": true, "status": {"warden": "on"}, "origin": null, "checkout": null}'
  exit 0
fi
rc=0; [ -f "$FAKE_BOX_RC" ] && rc=$(cat "$FAKE_BOX_RC")
[ "$rc" = 3 ] && echo "swarmbox-box: to do it from the box, run swarmbox warden on on the host" >&2
echo "swarmbox-box: accepted" >&2
exit "$rc"
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class BoxSettingsGateway(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-boxweb.")
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def test_box_routes(self):
        web = os.path.join(self.tmp, "web")
        ws = os.path.join(web, "node_modules", "ws")
        os.makedirs(ws)
        stage_herdr_web(web)
        with open(os.path.join(ws, "package.json"), "w") as f:
            json.dump({"name": "ws", "type": "module", "main": "index.js"}, f)
        with open(os.path.join(ws, "index.js"), "w") as f:
            f.write("import { EventEmitter } from 'node:events';\n"
                    "export class WebSocketServer extends EventEmitter { constructor() { super(); this.clients = new Set(); } close() {} }\n")
        fake = os.path.join(self.tmp, "swarmbox-box")
        with open(fake, "w") as f:
            f.write(FAKE_BOX)
        os.chmod(fake, 0o755)
        run = os.path.join(web, "run.mjs")
        with open(run, "w") as f:
            f.write(HARNESS.replace("SERVER_PATH", json.dumps(os.path.join(web, "server.mjs"))))
        home = os.path.join(self.tmp, "home")
        env = {
            "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
            "HOME": home,
            "XDG_CONFIG_HOME": os.path.join(home, ".config"),
            "XDG_DATA_HOME": os.path.join(home, ".local", "share"),
            "XDG_STATE_HOME": os.path.join(home, ".local", "state"),
            "SB_RUN_DIR": os.path.join(self.tmp, "run"),
            "SWARMBOX_TEST_BOX_BIN": fake,
            "FAKE_BOX_LOG": os.path.join(self.tmp, "box.log"),
            "FAKE_BOX_RC": os.path.join(self.tmp, "rc"),
            "FAKE_BOX_BADSTATUS": os.path.join(self.tmp, "bad"),
        }
        p = subprocess.run(["node", run], env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout, p.stderr))
        self.assertIn("BOX_WEB_OK", p.stdout)


if __name__ == "__main__":
    unittest.main(verbosity=2)
