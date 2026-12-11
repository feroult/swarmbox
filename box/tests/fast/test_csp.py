"""The Studio's Content-Security-Policy and its websocket cap (http-utils.mjs, server.mjs): every page of the Studio (/, /previews,
/usage, /view) sends a strict policy (scripts of the Studio only, no <object>, no <base>, forms and frames of the Studio, and only what
the pages use besides), and a websocket message past the cap closes that socket with 1009 while the server goes on.

Real program: the Node gateway (`createGateway()` of server.mjs) on 127.0.0.1:0 over an in-memory fake HerdrClient, with HOME, XDG_*,
SB_RUN_DIR and SB_BUS_SOCKET in a temporary folder (helpers.isolated_child_env): no hc daemon, nothing of the live box.
Run with: python3 -W error tests/fast/test_csp.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT, isolated_child_env, stage_herdr_web  # noqa: E402

WEB = os.path.join(ROOT, "container", "web", "herdr")

COMMON = r"""
import { EventEmitter } from 'node:events';
import { createGateway } from './server.mjs';
import { WS_MAX_PAYLOAD } from './http-utils.mjs';

class FakeHc extends EventEmitter {
  constructor() { super(); this.proc = {}; this.terminals = new Map(); }
  listSnapshot() { return []; }
  async call() { return {}; }
  close() {}
}
const gw = createGateway({ hc: new FakeHc() });
await new Promise((r) => gw.server.listen(0, '127.0.0.1', r));
const host = `127.0.0.1:${gw.server.address().port}`;
const out = { cap: WS_MAX_PAYLOAD };
"""

PAGES = COMMON + r"""
out.pages = {};
for (const p of ['/', '/previews', '/usage', '/view?path=/tmp/x']) {
  const r = await fetch(`http://${host}${p}`);
  out.pages[p] = { status: r.status, type: r.headers.get('content-type'), csp: r.headers.get('content-security-policy') };
}
out.api = (await fetch(`http://${host}/api/no-such-route`)).headers.get('content-security-policy');
gw.shutdown();
console.log(JSON.stringify(out));
process.exit(0);
"""

SOCKET = COMMON + r"""
const { default: WebSocket } = await import('ws');
const open = () => new Promise((resolve, reject) => {
  const ws = new WebSocket(`ws://${host}/ws/events`, { origin: `http://${host}` });
  ws.on('open', () => resolve(ws));
  ws.on('error', reject);
});
const big = await open();
big.on('error', () => {});
const closed = new Promise((r) => big.on('close', (code) => r(code)));
big.send(Buffer.alloc(WS_MAX_PAYLOAD + 1024 * 1024, 0x61));
out.closeCode = await closed;
const next = await open();              // the server is up: a new socket opens, a page loads
out.nextOpen = next.readyState === WebSocket.OPEN;
next.close();
out.after = (await fetch(`http://${host}/`)).status;
gw.shutdown();
console.log(JSON.stringify(out));
process.exit(0);
"""

# the ws package: the image's herdr-web, or the worktree's after `npm ci` (the offline fast suite has neither: a stub stands in)
MODULES = [p for p in ("/usr/local/share/swarmbox/herdr-web/node_modules", os.path.join(WEB, "node_modules"))
           if os.path.isdir(os.path.join(p, "ws"))]
WS_STUB = ("import { EventEmitter } from 'node:events';\n"
           "export class WebSocketServer extends EventEmitter {\n"
           "  constructor() { super(); this.clients = new Set(); }\n"
           "  handleUpgrade() {}\n  close() {}\n}\n")


def run_gateway(test, script, real_ws):
    """The gateway's modules and the real public/ in a scratch folder, `script` run there with an isolated environment."""
    tmp = tempfile.mkdtemp(prefix="swarmbox-test-csp.")
    test.addCleanup(shutil.rmtree, tmp, True)
    web = os.path.join(tmp, "web")
    stage_herdr_web(web, shared=False)
    os.symlink(os.path.join(WEB, "public"), os.path.join(web, "public"))
    if real_ws:
        os.symlink(MODULES[0], os.path.join(web, "node_modules"))
    else:
        ws = os.path.join(web, "node_modules", "ws")
        os.makedirs(ws)
        with open(os.path.join(ws, "package.json"), "w") as f:
            json.dump({"name": "ws", "type": "module", "main": "index.js"}, f)
        with open(os.path.join(ws, "index.js"), "w") as f:
            f.write(WS_STUB)
    with open(os.path.join(web, "run.mjs"), "w") as f:
        f.write(script)
    r = subprocess.run(["node", "run.mjs"], cwd=web, env=isolated_child_env(os.path.join(tmp, "home")), capture_output=True, text=True,
                       timeout=60)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout.strip().splitlines()[-1])


def directives(csp):
    out = {}
    for part in csp.split(";"):
        words = part.split()
        if words:
            out[words[0]] = words[1:]
    return out


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class StudioPolicy(unittest.TestCase):
    def test_every_page_sends_the_strict_policy_with_only_what_the_pages_use_and_the_api_keeps_the_frame_policy(self):
        got = run_gateway(self, PAGES, real_ws=False)
        for path, page in got["pages"].items():
            with self.subTest(path=path):
                self.assertEqual((page["status"], page["type"]), (200, "text/html; charset=utf-8"))
                d = directives(page["csp"])
                host = next(w for w in d["connect-src"] if w.startswith("ws://"))[len("ws://"):]
                self.assertTrue(host.startswith("127.0.0.1:"), host)
                self.assertEqual(d.pop("default-src"), ["'self'"])
                self.assertEqual(d.pop("script-src"), ["'self'"])
                self.assertEqual(d.pop("object-src"), ["'none'"])
                self.assertEqual(d.pop("base-uri"), ["'none'"])
                self.assertEqual(d.pop("form-action"), ["'self'"])
                self.assertEqual(d.pop("frame-ancestors"), ["'self'"])
                self.assertEqual(d.pop("connect-src"), ["'self'", "ws://" + host, "wss://" + host])
                self.assertEqual(d.pop("img-src"), ["'self'", "data:", "blob:"])
                self.assertEqual(d.pop("style-src"), ["'self'", "'unsafe-inline'"])
                self.assertEqual(d.pop("frame-src")[0], "'self'")
                self.assertEqual(d.pop("media-src"), ["'self'"])
                self.assertEqual(d, {}, "nothing else is allowed")
        self.assertEqual(got["api"], "frame-ancestors 'self'")

    @unittest.skipUnless(MODULES, "needs the ws package (the image's herdr-web, or npm ci in container/web/herdr)")
    def test_a_websocket_message_past_the_cap_closes_that_socket_with_1009_and_the_server_goes_on(self):
        got = run_gateway(self, SOCKET, real_ws=True)
        self.assertGreater(got["cap"], 20 * 1024 * 1024, "a pasted text as large as an image still passes")
        self.assertEqual(got["closeCode"], 1009)
        self.assertTrue(got["nextOpen"])
        self.assertEqual(got["after"], 200)


if __name__ == "__main__":
    unittest.main()
