"""Fast tests of the trace of Speak (container/web/herdr/voice-events.mjs): POST /api/voice/event of the Web Studio gateway writes one line per
event of the page (voice.js reportVoice) to voice-client.log in the box's state folder, and nothing else gets in.

The real Node `createGateway()` on 127.0.0.1:0 with an in-memory fake HerdrClient, its state folder in a mktemp HOME (nothing of the live box).

Run: python3 tests/fast/test_voice_events.py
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

NODE_HARNESS = r"""
import { EventEmitter } from 'node:events';
import { createGateway } from './server.mjs';

class FakeHc extends EventEmitter {
  constructor() { super(); this.proc = {}; }
  listSnapshot() { return []; }
  async call() { return { terminals: [] }; }
  close() {}
}
const gw = createGateway({ hc: new FakeHc() });
await new Promise((r) => gw.server.listen(0, '127.0.0.1', r));
const base = `http://127.0.0.1:${gw.server.address().port}`;
const post = async (body, raw = null) => {
  const r = await fetch(`${base}/api/voice/event`, { method: 'POST', body: raw !== null ? raw : JSON.stringify(body),
    headers: { 'Content-Type': 'application/json', Origin: base, 'User-Agent': 'Mozilla/5.0 (iPhone; CPU iPhone OS 26_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.1 Mobile/15E148 Safari/604.1' } });
  return r.status;
};
const out = [];
out.push(await post({ event: 'mic_error', engine: 'box', error: 'NotAllowedError', permission: 'prompt', app: true, health: 'answered' }));
out.push(await post({ event: 'start', engine: 'box', error: 'two words', words: 'what I said', app: 'yes', mic_ms: 840, audio_ms: 'long' }));
out.push(await post({ event: 'rm -rf' }));
out.push(await post(null, '{not json'));
out.push(await post({ event: 'start', engine: 'x'.repeat(100) }));
out.push(await post({ event: 'start', engine: 'x'.repeat(8192) }));
gw.shutdown();
console.log(JSON.stringify(out));
process.exit(0);
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class VoiceEvents(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="voice-events-")
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)
        self.home = os.path.join(self.tmp, "home")
        os.makedirs(self.home)

    def stage(self):
        """server.mjs and its modules in the scratch folder, with a zero-dependency `ws` stub (offline CI has no npm packages)."""
        web = os.path.join(self.tmp, "web")
        ws = os.path.join(web, "node_modules", "ws")
        os.makedirs(ws)
        stage_herdr_web(web)
        with open(os.path.join(ws, "package.json"), "w") as f:
            json.dump({"name": "ws", "type": "module", "main": "index.js"}, f)
        with open(os.path.join(ws, "index.js"), "w") as f:
            f.write("import { EventEmitter } from 'node:events';\n"
                    "export class WebSocketServer extends EventEmitter {\n"
                    "  constructor() { super(); this.clients = new Set(); }\n"
                    "  handleUpgrade() {}\n  close() {}\n}\n")
        with open(os.path.join(web, "run.mjs"), "w") as f:
            f.write(NODE_HARNESS)
        return web

    def test_each_event_of_the_page_is_one_line_of_plain_values_and_nothing_else_gets_in(self):
        web = self.stage()
        state = os.path.join(self.home, ".local", "state")
        env = {"PATH": os.environ.get("PATH", "/usr/local/bin:/usr/bin:/bin"), "HOME": self.home,
               "XDG_CONFIG_HOME": os.path.join(self.home, ".config"), "XDG_DATA_HOME": os.path.join(self.home, ".local", "share"),
               "XDG_STATE_HOME": state, "SB_RUN_DIR": os.path.join(self.tmp, "run"),
               "SWARMBOX_IMAGE_ADDONS_DIR": os.path.join(ROOT, "container", "addons")}
        p = subprocess.run(["node", "run.mjs"], cwd=web, env=env, capture_output=True, text=True, timeout=30)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertEqual(json.loads(p.stdout.strip().splitlines()[-1]), [200, 200, 400, 400, 200, 413])
        with open(os.path.join(state, "swarmbox", "voice-client.log")) as f:
            lines = [ln.split(" ", 1)[1] for ln in f.read().splitlines()]
        self.assertEqual(lines[0], 'mic_error engine=box error=NotAllowedError permission=prompt health=answered app=yes via=direct '
                                   'ip=127.0.0.1 ua="Safari 26 iOS"')
        # a value that is not one plain word, a field it does not know, a long one: left out, never written
        self.assertEqual(lines[1], 'start engine=box mic_ms=840 via=direct ip=127.0.0.1 ua="Safari 26 iOS"')
        self.assertEqual(lines[2], 'start via=direct ip=127.0.0.1 ua="Safari 26 iOS"')
        self.assertEqual(len(lines), 3)


if __name__ == "__main__":
    unittest.main()
