"""The Browser page through the real gateway (routes-browser.mjs): its routes and its websocket pipe to Chromium.

The real createGateway() on 127.0.0.1:0 with a fake HerdrClient, the worktree's real swarmbox-browser (SWARMBOX_BROWSER_BIN) and, as
Chromium, a small python server that answers the DevTools endpoints (/json/version, /json/list, /json/new, /json/close) and records the
request of a page's websocket before it answers 101. Everything in mktemp folders, on random ports of 127.0.0.1.

Run: python3 -W error tests/fast/test_browser_web.py
"""
import json
import os
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT, stage_herdr_web  # noqa: E402

CLI = os.path.join(ROOT, "container", "scripts", "swarmbox-browser.py")

# Chromium's DevTools endpoints, enough for the routes: pages in memory, the websocket's request written to $RECORD
FAKE_CHROMIUM = r"""
import http.server, json, os, sys, uuid
port = int([a for a in sys.argv if a.startswith("--remote-debugging-port=")][0].split("=")[1])
pages = [{"id": "AAAA1111BBBB2222", "type": "page", "title": "blank", "url": "about:blank"},
         {"id": "CCCC3333DDDD4444", "type": "service_worker", "title": "sw", "url": "https://x/sw.js"}]
class H(http.server.BaseHTTPRequestHandler):
    def reply(self, body, code=200):
        self.send_response(code); self.end_headers(); self.wfile.write(json.dumps(body).encode())
    def do_PUT(self):
        if self.path.startswith("/json/new?"):
            from urllib.parse import unquote
            p = {"id": uuid.uuid4().hex.upper()[:16], "type": "page", "title": "", "url": unquote(self.path[len("/json/new?"):])}
            pages.append(p); return self.reply(p)
        self.reply({}, 404)
    def do_GET(self):
        if self.path == "/json/version": return self.reply({"Browser": "Fake/1"})
        if self.path == "/json/list": return self.reply(pages)
        if self.path.startswith("/json/close/"):
            pid = self.path.rsplit("/", 1)[1]
            if any(p["id"] == pid for p in pages):
                pages[:] = [p for p in pages if p["id"] != pid]; self.send_response(200); self.end_headers(); return
            return self.reply({}, 404)
        if self.path.startswith("/devtools/page/"):
            with open(os.environ["RECORD"], "w") as f:
                json.dump({"path": self.path, "headers": {k.lower(): v for k, v in self.headers.items()}}, f)
            self.send_response(101); self.send_header("Upgrade", "websocket"); self.send_header("Connection", "Upgrade"); self.end_headers()
            self.wfile.flush(); self.close_connection = True; return
        self.reply({}, 404)
    def log_message(self, *a): pass
http.server.ThreadingHTTPServer(("127.0.0.1", port), H).serve_forever()
"""

HARNESS = r"""
import assert from 'node:assert/strict';
import fs from 'node:fs';
import net from 'node:net';
import { EventEmitter } from 'node:events';
import { createGateway } from SERVER_PATH;
import { httpRequest } from './http-client.mjs';
import { setBrowserSizeLog } from './routes-browser.mjs';

class FakeHc extends EventEmitter {
  constructor() { super(); this.proc = {}; }
  listSnapshot() { return []; }
  async call() { return { terminals: [] }; }
  close() {}
}
const gw = createGateway({ hc: new FakeHc() });
await new Promise((resolve) => gw.server.listen(0, '127.0.0.1', resolve));
const port = gw.server.address().port;
const base = `http://127.0.0.1:${port}`;
// the harness runs under node --lite-mode, as the box runs the server: no fetch there (http-client.mjs says why)
async function api(method, p, body) {
  const r = await httpRequest(`${base}${p}`, { method, headers: { 'Content-Type': 'application/json', Origin: base },
    body: body === undefined ? undefined : JSON.stringify(body) });
  let data = {};
  try { data = r.json(); } catch (_) {}
  return { status: r.status, data };
}
// a raw upgrade request: the status line the gateway answers
function upgrade(path, origin) {
  return new Promise((resolve) => {
    const s = net.connect(port, '127.0.0.1', () => {
      s.write(`GET ${path} HTTP/1.1\r\nHost: 127.0.0.1:${port}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n`
        + `Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\nOrigin: ${origin}\r\nCookie: CF_Authorization=secret\r\n\r\n`);
    });
    let got = '';
    s.on('data', (d) => { got += d; if (got.includes('\r\n')) { resolve(got.split('\r\n')[0]); s.destroy(); } });
    s.on('close', () => resolve(got.split('\r\n')[0]));
    s.on('error', () => resolve(''));
  });
}
try {
  // the page itself, alone in a browser tab
  const res = await httpRequest(`${base}/browser`);
  assert.equal(res.status, 200);
  // its script by the digest of its content: a tunnel that caches the script for hours cannot serve an old one with a new page
  assert.match(res.text, /src="\/browser\.js\?v=[\w-]{12}"/);
  assert.equal(res.headers['cache-control'], 'no-store');

  // nothing runs before somebody looks
  let r = await api('GET', '/api/browser');
  assert.equal(r.status, 200);
  assert.equal(r.data.running, false);
  assert.deepEqual(r.data.tabs, []);
  assert.equal(r.data.mode, 'shared');

  // the page starts it; the tabs are Chromium's pages, not its workers
  r = await api('POST', '/api/browser/start', {});
  assert.equal(r.status, 200, JSON.stringify(r.data));
  assert.equal(r.data.running, true);
  r = await api('GET', '/api/browser');
  assert.deepEqual(r.data.tabs, [{ id: 'AAAA1111BBBB2222', title: 'blank', url: 'about:blank' }]);

  // a new tab opens an http(s) address or about:blank, nothing else
  for (const url of ['javascript:alert(1)', 'file:///etc/passwd', 'chrome://settings']) {
    r = await api('POST', '/api/browser/tabs', { url });
    assert.equal(r.status, 400, url);
  }
  r = await api('POST', '/api/browser/tabs', { url: 'https://example.com/a b' });
  assert.equal(r.status, 200, JSON.stringify(r.data));
  assert.equal(r.data.url, 'https://example.com/a%20b');
  const made = r.data.id;
  r = await api('GET', '/api/browser');
  assert.equal(r.data.tabs.length, 2);

  // closing: an id that is not one never reaches Chromium; a real one closes
  r = await api('DELETE', '/api/browser/tabs/..%2Fjson%2Fversion');
  assert.equal(r.status, 400);
  r = await api('DELETE', `/api/browser/tabs/${made}`);
  assert.equal(r.status, 200);
  r = await api('DELETE', `/api/browser/tabs/${made}`);
  assert.equal(r.status, 404);

  // the agents' steps: the journal's entries after `since`, oldest first
  const journal = process.env.JOURNAL;
  fs.mkdirSync(journal.replace(/\/[^/]+$/, ''), { recursive: true });
  fs.writeFileSync(journal, [
    JSON.stringify({ at: 1000, kind: 'call', id: 1, tool: 'navigate_page', term: 't3', args: { url: 'https://a' } }),
    'not json',
    JSON.stringify({ at: 2000, kind: 'result', id: 1, tool: 'navigate_page', term: 't3', ok: true, ms: 40 }),
  ].join('\n') + '\n');
  r = await api('GET', '/api/browser/activity');
  assert.deepEqual(r.data.entries.map((e) => e.kind), ['call', 'result']);
  r = await api('GET', '/api/browser/activity?since=1000');
  assert.deepEqual(r.data.entries.map((e) => e.at), [2000]);

  // the screencast's websocket: piped to the page's DevTools socket, without the Studio's origin or cookies
  assert.match(await upgrade('/ws/browser/AAAA1111BBBB2222', base), /^HTTP\/1\.[01] 101 /);
  const rec = JSON.parse(fs.readFileSync(process.env.RECORD, 'utf8'));
  assert.equal(rec.path, '/devtools/page/AAAA1111BBBB2222');
  assert.equal(rec.headers.origin, undefined);
  assert.equal(rec.headers.cookie, undefined);
  assert.match(rec.headers.host, /^127\.0\.0\.1:\d+$/);
  assert.equal(rec.headers.upgrade, 'websocket');
  // another site's page cannot open it, nor can a target that is not an id
  fs.unlinkSync(process.env.RECORD);
  assert.equal(await upgrade('/ws/browser/AAAA1111BBBB2222', 'https://evil.example'), 'HTTP/1.1 403 Forbidden');
  assert.equal(await upgrade('/ws/browser/..%2F..', base), 'HTTP/1.1 400 Bad Request');
  assert.ok(!fs.existsSync(process.env.RECORD));

  // the size log: known events with short plain values, nothing that could name a site
  setBrowserSizeLog(process.env.JOURNAL + '.size');
  r = await api('POST', '/api/browser/size-log', { entries: [
    { event: 'refit', fields: { want: '1172x749@2', page: '390x700@3_z1', url: 'https://secret.example/', 'Bad Key': 1 } }, { event: 'other', fields: {} }, null] });
  assert.equal(r.status, 200);
  const sized = fs.readFileSync(process.env.JOURNAL + '.size', 'utf8').trim().split('\n');
  assert.equal(sized.length, 1);
  assert.match(sized[0], / refit want=1172x749@2 page=390x700@3_z1 via=direct/);
  assert.ok(!/secret|Bad/.test(sized[0]), sized[0]);

  // the mode is shared or isolated
  r = await api('POST', '/api/browser/mode', { mode: 'everything' });
  assert.equal(r.status, 400);

  // Settings > Browser: idle minutes and the profile, saved by swarmbox-browser; the answer is the new status
  r = await api('POST', '/api/browser/settings', { idleMinutes: 30, profile: 'kept' });
  assert.equal(r.status, 200, JSON.stringify(r.data));
  assert.deepEqual([r.data.idleMinutes, r.data.profile, r.data.runningProfile], [30, 'kept', 'fresh']);
  const saved = JSON.parse(fs.readFileSync(process.env.XDG_CONFIG_HOME + '/swarmbox/browser.json', 'utf8'));
  assert.deepEqual([saved.mode, saved.idleMinutes, saved.profile], ['shared', 30, 'kept']);
  for (const bad of [{}, { idleMinutes: -1 }, { idleMinutes: 2.5 }, { idleMinutes: '5' }, { profile: 'shared' }, { idleMinutes: 5, profile: 'x' }]) {
    r = await api('POST', '/api/browser/settings', bad);
    assert.equal(r.status, 400, JSON.stringify(bad));
  }
  assert.equal(JSON.parse(fs.readFileSync(process.env.XDG_CONFIG_HOME + '/swarmbox/browser.json', 'utf8')).idleMinutes, 30);
  console.log('BROWSER_WEB_OK');
} catch (e) {
  console.error(e);
  process.exitCode = 1;
} finally {
  gw.server.close();
  process.exit(process.exitCode || 0);
}
"""


def free_port():
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    p = s.getsockname()[1]
    s.close()
    return p


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class BrowserGateway(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-browserweb.")
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def stop_browser(self, env):
        subprocess.run([sys.executable, "-S", CLI, "stop"], env=env, capture_output=True, timeout=30)
        try:   # a run that failed half-way: whatever is left of the supervisor's group
            with open(os.path.join(self.tmp, "run", "browser", "chromium.pid")) as f:
                os.kill(int(f.read()), signal.SIGKILL)
        except (OSError, ValueError):
            pass

    def test_routes(self):
        web = os.path.join(self.tmp, "web")
        ws = os.path.join(web, "node_modules", "ws")
        os.makedirs(ws)
        stage_herdr_web(web)
        os.makedirs(os.path.join(web, "public"), exist_ok=True)
        for name in ("browser.html", "browser.js"):
            shutil.copyfile(os.path.join(ROOT, "container", "web", "herdr", "public", name), os.path.join(web, "public", name))
        with open(os.path.join(ws, "package.json"), "w") as f:
            json.dump({"name": "ws", "type": "module", "main": "index.js"}, f)
        with open(os.path.join(ws, "index.js"), "w") as f:
            f.write("import { EventEmitter } from 'node:events';\n"
                    "export class WebSocketServer extends EventEmitter { constructor() { super(); this.clients = new Set(); } close() {} }\n")
        chromium = os.path.join(self.tmp, "chromium")
        with open(chromium, "w") as f:
            f.write("#!%s\n%s" % (sys.executable, FAKE_CHROMIUM))
        os.chmod(chromium, 0o755)
        browser = os.path.join(self.tmp, "swarmbox-browser")
        with open(browser, "w") as f:
            f.write("#!/bin/sh\nexec %s -S %s \"$@\"\n" % (sys.executable, CLI))
        os.chmod(browser, 0o755)
        home = os.path.join(self.tmp, "home")
        cfg = os.path.join(home, ".config", "swarmbox")
        os.makedirs(cfg)
        with open(os.path.join(cfg, "browser.json"), "w") as f:
            json.dump({"mode": "shared", "idleMinutes": 10, "port": free_port()}, f)
        run = os.path.join(web, "run.mjs")
        with open(run, "w") as f:
            f.write(HARNESS.replace("SERVER_PATH", json.dumps(os.path.join(web, "server.mjs"))))
        env = {
            "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
            "HOME": home,
            "XDG_CONFIG_HOME": os.path.join(home, ".config"),
            "XDG_DATA_HOME": os.path.join(home, ".local", "share"),
            "XDG_STATE_HOME": os.path.join(home, ".local", "state"),
            "SB_RUN_DIR": os.path.join(self.tmp, "run"),
            "SWARMBOX_TEST_RUN_DIR": os.path.join(self.tmp, "run"),
            "SWARMBOX_TEST_CHROMIUM": chromium,
            "SWARMBOX_BROWSER_BIN": browser,
            "RECORD": os.path.join(self.tmp, "record.json"),
            "JOURNAL": os.path.join(self.tmp, "run", "browser", "activity.jsonl"),
        }
        self.addCleanup(self.stop_browser, env)
        # --lite-mode: the flag the box runs the Studio with (mux/herdr.sh); without it, a fetch that fails in the box passed here
        p = subprocess.run(["node", "--lite-mode", run], env=env, capture_output=True, text=True, timeout=90)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout, p.stderr))
        self.assertIn("BROWSER_WEB_OK", p.stdout)


if __name__ == "__main__":
    unittest.main(verbosity=2)
