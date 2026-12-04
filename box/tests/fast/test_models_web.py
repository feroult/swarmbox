"""Settings > Local models through the real gateway: GET /api/models hands over `swarmbox-models status --json` (or available: false
when the addon is not installed: the shim on PATH is never run, it would install it), POST /api/models/<name>/fetch|remove run as the
job of the models (tune too), a name that is not in the catalogue is refused, and so is deleting the model the settings use.
POST /api/models/<name>/params and /api/models/headroom hand over `swarmbox-models params` (a key that is not one runs nothing), and
POST /api/models/settings applies models.* in the box (`swarmbox-models use`, then `swarmbox-addon prepare`). POST /api/models/add
runs `swarmbox-models add [--name NAME] -- REF` as that job (an address is never taken for an option). GET /api/models/search and
/api/models/files hand over `swarmbox-models search|files --json -- ARG` (a query is never an option; a bad repository runs nothing). POST
/api/models/unload runs `swarmbox-models stop` (a service that is not running: model_unload_failed). The models.* host keys are in
/api/config like the voice.* ones.

The real createGateway() on 127.0.0.1:0 with a fake HerdrClient and a fake swarmbox-models (SWARMBOX_TEST_MODELS_BIN) that logs its
arguments.

Run: python3 tests/fast/test_models_web.py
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
const log = process.env.FAKE_LOG;
const calls = () => (fs.existsSync(log) ? fs.readFileSync(log, 'utf8').split('\n').filter(Boolean).filter((c) => c !== 'status --json') : []);
async function api(method, p) {
  const r = await fetch(`${base}${p}`, { method, headers: { 'Content-Type': 'application/json', Origin: base }, body: method === 'POST' ? '{}' : undefined });
  return { status: r.status, data: await r.json().catch(() => ({})) };
}
try {
  if (process.env.MODE === 'absent') {
    assert.deepEqual((await api('GET', '/api/models')).data, { available: false });
    const r = await api('POST', '/api/models/qwen3-4b/fetch');
    assert.equal(r.status, 409);
    assert.equal(r.data.error, 'models_not_installed');
  } else {
    let r = await api('GET', '/api/models');
    assert.equal(r.status, 200, JSON.stringify(r.data));
    assert.equal(r.data.available, true);
    assert.equal(r.data.model, 'qwen3-8b');
    assert.deepEqual(r.data.models.map((m) => [m.name, m.downloaded]), [['qwen3-4b', false], ['qwen3-8b', true]]);
    assert.deepEqual((await api('GET', '/api/config')).data.models.settings['models.idle'], { value: '60', default: '600', custom: true });

    assert.equal((await api('POST', '/api/models/nosuch/fetch')).status, 404);
    r = await api('POST', '/api/models/qwen3-8b/remove');
    assert.equal(r.status, 409);
    assert.equal(r.data.error, 'model_in_use');
    assert.deepEqual(calls(), [], 'a refused action runs nothing');

    r = await api('POST', '/api/models/qwen3-4b/fetch');
    assert.equal(r.status, 202);
    let job = r.data.job;
    assert.equal(job.target, 'qwen3-4b');
    while (job.state === 'running') {
      await new Promise((resolve) => setTimeout(resolve, 20));
      job = (await api('GET', `/api/jobs/${job.id}`)).data;
    }
    assert.equal(job.state, 'ok', JSON.stringify(job));
    assert.equal(job.message, 'swarmbox-models: qwen3-4b is downloaded');
    assert.equal((await api('GET', '/api/models')).data.models[0].downloaded, true);
    assert.deepEqual(calls(), ['fetch qwen3-4b']);

    const post = async (p, body) => {
      const x = await fetch(`${base}${p}`, { method: 'POST', headers: { 'Content-Type': 'application/json', Origin: base }, body: JSON.stringify(body) });
      return { status: x.status, data: await x.json().catch(() => ({})) };
    };
    assert.equal((await post('/api/models/add', { ref: 'a b.gguf' })).data.error, 'bad_model_ref');
    assert.equal((await post('/api/models/add', { ref: 'o/r/x.gguf', name: 'Bad Name' })).data.error, 'bad_model_name');
    r = await post('/api/models/add', { ref: '--name=x', name: 'tiny' });
    assert.equal(r.status, 202);
    job = r.data.job;
    while (job.state === 'running') {
      await new Promise((resolve) => setTimeout(resolve, 20));
      job = (await api('GET', `/api/jobs/${job.id}`)).data;
    }
    assert.equal(job.state, 'ok');
    assert.equal(job.message, 'swarmbox-models: tiny is added');
    assert.deepEqual(calls().slice(1), ['add --name tiny -- --name=x']);

    // the parameters of a model and the headroom: kept by swarmbox-models, answered with the plan; a key that is not one runs nothing
    assert.equal((await post('/api/models/qwen3-4b/params', { params: { speed: 9 } })).data.error, 'bad_model_params');
    assert.equal((await post('/api/models/qwen3-4b/params', { params: { kv: 'q8 0' } })).status, 400);
    r = await post('/api/models/qwen3-4b/params', { params: { n_cpu_moe: 4, ubatch: null } });
    assert.equal(r.status, 200, JSON.stringify(r.data));
    assert.equal(r.data.plan.context, 65536);
    assert.equal((await post('/api/models/headroom', { headroom_mb: 1024 })).status, 200);
    r = await post('/api/models/qwen3-4b/tune', {});
    assert.equal(r.status, 202);
    job = r.data.job;
    while (job.state === 'running') {
      await new Promise((resolve) => setTimeout(resolve, 20));
      job = (await api('GET', `/api/jobs/${job.id}`)).data;
    }
    assert.equal(job.state, 'ok');
    assert.equal(job.message, 'swarmbox-models: qwen3-4b: kept GPU');
    assert.equal(job.progress, 'swarmbox-models: qwen3-4b: kept GPU', 'a detail line is not a progress line');
    assert.deepEqual(job.detail, { configs: [{ state: 'running' }], phase: 'loading' });
    assert.deepEqual(calls().slice(2), ['params qwen3-4b --set n_cpu_moe=4 --set ubatch=auto', 'params --headroom 1024', 'tune qwen3-4b --progress-json']);

    // Cancel: the tuning gets SIGTERM and ends as cancelled; a job that ended cannot be cancelled
    fs.writeFileSync(`${process.env.FAKE_DIR}/slow-tune`, '');
    job = (await post('/api/models/qwen3-4b/tune', {})).data.job;
    while (!job.detail) {
      await new Promise((resolve) => setTimeout(resolve, 20));
      job = (await api('GET', `/api/jobs/${job.id}`)).data;
    }
    assert.equal(job.cancellable, true);
    assert.equal((await post(`/api/jobs/${job.id}/cancel`, {})).status, 200);
    while (job.state === 'running') {
      await new Promise((resolve) => setTimeout(resolve, 20));
      job = (await api('GET', `/api/jobs/${job.id}`)).data;
    }
    assert.equal(job.error, 'job_cancelled', JSON.stringify(job));
    assert.equal(job.message, 'swarmbox-models: cancelled: nothing was changed');
    assert.equal((await post(`/api/jobs/${job.id}/cancel`, {})).status, 409);
    fs.unlinkSync(`${process.env.FAKE_DIR}/slow-tune`);

    // models.* chosen in the box: applied by swarmbox-models use, then the addons prepared again (OpenCode's config); no host command
    assert.equal((await post('/api/models/settings', { model: 'a b' })).status, 400);
    r = await post('/api/models/settings', { model: 'qwen3-4b', idle: null });
    assert.equal(r.status, 200, JSON.stringify(r.data));
    assert.equal(r.data.available, true);
    assert.deepEqual(calls().slice(6), ['use --model qwen3-4b --idle host']);
    assert.deepEqual(fs.readFileSync(process.env.FAKE_ADDON_LOG, 'utf8').split('\n').filter(Boolean), ['prepare']);

    // a search of the Hub and the models of one repository: handed over as they are; a query is never an option, a bad repository runs nothing
    r = await api('GET', `/api/models/search?q=${encodeURIComponent('--json qwen')}`);
    assert.equal(r.status, 200, JSON.stringify(r.data));
    assert.equal(r.data.results[0].repo, 'o/r-GGUF');
    assert.equal((await api('GET', '/api/models/search?q=')).data.error, 'bad_model_search');
    assert.equal((await api('GET', '/api/models/files?repo=..%2Fx')).data.error, 'bad_model_search');
    assert.equal((await api('GET', '/api/models/files?repo=o%2Fr-GGUF')).data.recommended, 'https://huggingface.co/o/r-GGUF/blob/main/m.gguf');
    assert.deepEqual(calls().slice(7), ['search --json -- --json qwen', 'files --json -- o/r-GGUF']);

    // Unload: swarmbox-models stop, then the status; a service that is not running is an error code the page words
    r = await post('/api/models/unload', {});
    assert.equal(r.status, 200, JSON.stringify(r.data));
    assert.equal(r.data.available, true);
    fs.writeFileSync(`${process.env.FAKE_DIR}/service-down`, '');
    r = await post('/api/models/unload', {});
    assert.equal(r.status, 500);
    assert.deepEqual(r.data, { error: 'model_unload_failed', message: 'the model could not be unloaded: the service is not running' });
    assert.deepEqual(calls().slice(9), ['stop', 'stop']);
  }
  console.log('MODELS_WEB_OK');
} catch (e) {
  console.error(e);
  process.exitCode = 1;
} finally {
  gw.server.close();
  process.exit(process.exitCode || 0);
}
"""

FAKE_MODELS = r"""#!/bin/sh
echo "$*" >> "$FAKE_LOG"
case "$1" in
status)
  if [ -f "$FAKE_DIR/have" ]; then d=true; else d=false; fi
  printf '{"settings": {"model": "auto", "device": "auto", "context": "auto", "idle": 60}, "gpu": {"free_mb": 9000, "total_mb": 16303},
    "engines": {"gpu": true, "cpu": false}, "device": "gpu", "problem": "", "model": "qwen3-8b", "auto": "qwen3-8b",
    "models": [{"name": "qwen3-4b", "size": 1, "context": 32768, "need_mb": 7689, "downloaded": %s},
               {"name": "qwen3-8b", "size": 2, "context": 32768, "need_mb": 10102, "downloaded": true}],
    "service": {"running": false, "url": "http://127.0.0.1:1/v1", "loaded": false, "loaded_model": null, "loaded_device": null}}\n' "$d" ;;
add) echo "swarmbox-models: tiny is added" >&2 ;;
use) ;;
stop) if [ -f "$FAKE_DIR/service-down" ]; then echo "swarmbox-models: the service is not running" >&2; exit 1; fi
  echo "swarmbox-models: the model is unloaded" >&2 ;;
search) echo '{"query": "q", "results": [{"repo": "o/r-GGUF", "score": 90}]}' ;;
files) echo '{"repo": "o/r-GGUF", "models": [], "recommended": "https://huggingface.co/o/r-GGUF/blob/main/m.gguf"}' ;;
params) echo '{"headroom_mb": 2048, "params": {"n_cpu_moe": 4}, "plan": {"context": 65536}}' ;;
tune)
  echo "swarmbox-models: config 1/2: GPU" >&2
  echo 'swarmbox-models: @tune {"configs": [{"state": "running"}], "phase": "loading"}' >&2
  if [ -f "$FAKE_DIR/slow-tune" ]; then
    trap 'echo "swarmbox-models: cancelled: nothing was changed" >&2; exit 130' TERM
    while :; do sleep 0.1; done
  fi
  echo "swarmbox-models: qwen3-4b: kept GPU" >&2 ;;
fetch) echo "swarmbox-models: $2: 50% of 2.5 GB" >&2; : > "$FAKE_DIR/have"; echo "swarmbox-models: $2 is downloaded" >&2 ;;
esac
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class ModelsSettingsGateway(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-modelsweb.")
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
        self.fake = os.path.join(self.tmp, "swarmbox-models")
        with open(self.fake, "w") as f:
            f.write(FAKE_MODELS)
        os.chmod(self.fake, 0o755)
        self.fake_addon = os.path.join(self.tmp, "swarmbox-addon")
        with open(self.fake_addon, "w") as f:
            f.write('#!/bin/sh\necho "$*" >> "$FAKE_ADDON_LOG"\n')
        os.chmod(self.fake_addon, 0o755)

    def gateway(self, models_bin, mode):
        home = os.path.join(self.tmp, "home")
        env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": home, "XDG_CONFIG_HOME": os.path.join(home, ".config"),
               "XDG_DATA_HOME": os.path.join(home, ".local", "share"), "XDG_STATE_HOME": os.path.join(home, ".local", "state"),
               "SB_RUN_DIR": os.path.join(self.tmp, "run"), "SWARMBOX_TEST_MODELS_BIN": models_bin, "MODE": mode,
               "SWARMBOX_MODELS_IDLE": "60", "SWARMBOX_TEST_ADDON_BIN": self.fake_addon, "FAKE_ADDON_LOG": os.path.join(self.tmp, "addon.log"), "FAKE_LOG": os.path.join(self.tmp, "models.log"), "FAKE_DIR": self.tmp}
        p = subprocess.run(["node", self.run_mjs], env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout, p.stderr))
        self.assertIn("MODELS_WEB_OK", p.stdout)

    def test_status_download_and_what_is_refused(self):
        self.gateway(self.fake, "present")

    def test_not_installed_says_so_and_downloads_nothing(self):
        self.gateway("", "absent")


if __name__ == "__main__":
    unittest.main(verbosity=2)
