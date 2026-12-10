"""Settings > MCP through the real gateway (routes-mcp.mjs): what each route runs of swarmbox-mcp, and what it answers.

The real createGateway() on 127.0.0.1:0 with a fake HerdrClient and a fake swarmbox-mcp (SWARMBOX_MCP_BIN) that logs its arguments and
standard input and prints canned JSON. Secrets and configs go on standard input, never on the command line; a name the box would refuse
never reaches the command; Connect builds the redirect URI from the origin the browser sent, only when it names this very host; the
OAuth callback finishes the login and answers a page with the result escaped, under a policy that allows only the Studio's own script.

Run: python3 -W error tests/fast/test_mcp_web.py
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
const port = gw.server.address().port;
const base = `http://127.0.0.1:${port}`;
const log = process.env.FAKE_MCP_LOG;
const calls = () => (fs.existsSync(log) ? fs.readFileSync(log, 'utf8').split('\n').filter(Boolean).map((l) => JSON.parse(l)) : []);
const last = () => calls().pop();
const reset = () => { if (fs.existsSync(log)) fs.unlinkSync(log); };
async function api(method, p, body) {
  const r = await fetch(`${base}${p}`, { method, headers: { 'Content-Type': 'application/json', Origin: base },
    body: body === undefined ? undefined : JSON.stringify(body) });
  return { status: r.status, data: await r.json().catch(() => ({})) };
}
try {
  // the list is the command's own JSON
  let r = await api('GET', '/api/mcp');
  assert.equal(r.status, 200);
  assert.deepEqual(r.data.servers.map((s) => s.name), ['demo']);
  assert.deepEqual(last().argv, ['list', '--json']);

  // add: the name on the command line, the config and the secrets on standard input only
  reset();
  r = await api('POST', '/api/mcp/servers', { name: 'gh', config: { url: 'https://x.example/mcp', headers: { Authorization: 'Bearer ${secret:T}' } },
    secrets: { T: 'sekrit-value' } });
  assert.equal(r.status, 200, JSON.stringify(r.data));
  let c = last();
  assert.deepEqual(c.argv, ['add', 'gh', '--json']);
  assert.ok(!c.argv.join(' ').includes('sekrit'), 'a secret on the command line');
  assert.deepEqual(JSON.parse(c.stdin), { config: { url: 'https://x.example/mcp', headers: { Authorization: 'Bearer ${secret:T}' } },
    replace: false, secrets: { T: 'sekrit-value' } });

  // a secret alone: its value on standard input
  reset();
  r = await api('POST', '/api/mcp/servers/gh/secret', { key: 'T', value: 'v2' });
  assert.equal(r.status, 200);
  c = last();
  assert.deepEqual(c.argv, ['secret', 'gh', 'T', '--json']);
  assert.equal(c.stdin, 'v2\n');

  // a name the box refuses never reaches the command
  reset();
  for (const [m, p, b] of [['POST', '/api/mcp/servers', { name: 'Bad Name', config: {} }], ['POST', '/api/mcp/servers/..%2Fx/enable', {}],
                           ['POST', '/api/mcp/servers/gh/secret', { key: 'no-dash', value: 'x' }]]) {
    r = await api(m, p, b);
    assert.equal(r.status, 400, p);
  }
  assert.equal(calls().length, 0);

  // Connect: the redirect URI from the origin the browser sent, only when it names this host
  r = await api('POST', '/api/mcp/servers/gh/login', { origin: 'https://evil.example' });
  assert.equal(r.status, 400);
  assert.equal(r.data.error, 'bad_origin');
  assert.equal(calls().length, 0);
  r = await api('POST', '/api/mcp/servers/gh/login', { origin: base });
  assert.equal(r.status, 200);
  assert.equal(r.data.url, 'https://auth.example/authorize?x=1');
  assert.deepEqual(last().argv, ['login', 'gh', '--redirect-uri', `${base}/api/mcp/oauth/callback`, '--json']);

  // a refusal of swarmbox-mcp: its code and message, as a 4xx
  reset();
  fs.writeFileSync(process.env.FAKE_MCP_FAIL, 'exists');
  r = await api('POST', '/api/mcp/servers', { name: 'gh', config: { url: 'https://x.example/mcp' } });
  assert.equal(r.status, 409);
  assert.deepEqual(r.data, { error: 'exists', message: 'there is already <b>one</b>' });
  fs.writeFileSync(process.env.FAKE_MCP_FAIL, 'not_found');
  r = await api('POST', '/api/mcp/servers/nope/remove', {});
  assert.equal(r.status, 404);
  fs.unlinkSync(process.env.FAKE_MCP_FAIL);

  // a test that ran is an answer, also when the server failed it
  fs.writeFileSync(process.env.FAKE_MCP_TESTFAIL, '1');
  r = await api('POST', '/api/mcp/servers/demo/test', {});
  assert.equal(r.status, 200);
  assert.equal(r.data.ok, false);
  assert.equal(r.data.error, 'no answer');
  fs.unlinkSync(process.env.FAKE_MCP_TESTFAIL);

  // the callback: finishes the login, the page escapes what it shows and runs only the Studio's own script
  reset();
  let res = await fetch(`${base}/api/mcp/oauth/callback?state=abcdefgh12345678&code=c0de&iss=https%3A%2F%2Fauth.example`);
  let html = await res.text();
  assert.equal(res.status, 200);
  assert.deepEqual(last().argv, ['login-finish', '--json', '--state=abcdefgh12345678', '--code=c0de', '--iss=https://auth.example']);
  assert.match(html, /data-ok="1"/);
  assert.match(html, /&lt;gh&gt;/);
  assert.ok(!html.includes('<gh>'));
  assert.match(html, /<script src="\/mcp-callback\.js"><\/script>/);
  assert.match(res.headers.get('content-security-policy'), /script-src 'self'/);
  fs.writeFileSync(process.env.FAKE_MCP_FAIL, 'denied');
  res = await fetch(`${base}/api/mcp/oauth/callback?state=abcdefgh12345678&error=access_denied&error_description=no`);
  html = await res.text();
  assert.equal(res.status, 400);
  assert.deepEqual(last().argv.slice(0, 4), ['login-finish', '--json', '--state=abcdefgh12345678', '--error=access_denied']);
  assert.match(html, /data-ok="0"/);
  assert.match(html, /there is already &lt;b&gt;one&lt;\/b&gt;/);
  fs.unlinkSync(process.env.FAKE_MCP_FAIL);
  // a state this box could not have made: no command at all
  reset();
  res = await fetch(`${base}/api/mcp/oauth/callback?state=<x>&code=1`);
  assert.equal(res.status, 400);
  assert.equal(calls().length, 0);

  // a cross-origin POST is refused before any route
  const x = await fetch(`${base}/api/mcp/servers/gh/remove`, { method: 'POST', headers: { Origin: 'https://evil.example' }, body: '{}' });
  assert.equal(x.status, 403);
  console.log('MCP_WEB_OK');
} catch (e) {
  console.error(e);
  process.exitCode = 1;
} finally {
  gw.server.close();
  process.exit(process.exitCode || 0);
}
"""

FAKE_MCP = r"""#!/usr/bin/env python3
import json, os, sys
argv = sys.argv[1:]
stdin = "" if argv and argv[0] in ("list", "login", "login-finish", "test", "remove", "enable", "disable", "logout") else sys.stdin.read()
with open(os.environ["FAKE_MCP_LOG"], "a") as f:
    f.write(json.dumps({"argv": argv, "stdin": stdin}) + "\n")
fail = os.environ["FAKE_MCP_FAIL"]
if os.path.exists(fail) and argv[0] != "test":
    code = open(fail).read().strip()
    print(json.dumps({"ok": False, "error": code, "message": "there is already <b>one</b>"}))
    sys.exit(1)
if argv[0] == "list":
    print(json.dumps({"servers": [{"name": "demo", "state": "ready"}], "catalog": []}))
elif argv[0] == "login":
    print(json.dumps({"ok": True, "url": "https://auth.example/authorize?x=1", "state": "s"}))
elif argv[0] == "login-finish":
    print(json.dumps({"ok": True, "name": "<gh>"}))
elif argv[0] == "test":
    if os.path.exists(os.environ["FAKE_MCP_TESTFAIL"]):
        print(json.dumps({"ok": False, "error": "no answer", "tools": [], "name": "demo"}))
        sys.exit(1)
    print(json.dumps({"ok": True, "tools": [{"name": "t"}], "name": "demo"}))
else:
    print(json.dumps({"ok": True, "server": {"name": argv[1] if len(argv) > 1 else ""}}))
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class McpSettingsGateway(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-mcpweb.")
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def test_routes(self):
        web = os.path.join(self.tmp, "web")
        ws = os.path.join(web, "node_modules", "ws")
        os.makedirs(ws)
        stage_herdr_web(web)
        with open(os.path.join(ws, "package.json"), "w") as f:
            json.dump({"name": "ws", "type": "module", "main": "index.js"}, f)
        with open(os.path.join(ws, "index.js"), "w") as f:
            f.write("import { EventEmitter } from 'node:events';\n"
                    "export class WebSocketServer extends EventEmitter { constructor() { super(); this.clients = new Set(); } close() {} }\n")
        fake = os.path.join(self.tmp, "swarmbox-mcp")
        with open(fake, "w") as f:
            f.write(FAKE_MCP.replace("#!/usr/bin/env python3", "#!" + sys.executable))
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
            "SWARMBOX_MCP_BIN": fake,
            "FAKE_MCP_LOG": os.path.join(self.tmp, "mcp.log"),
            "FAKE_MCP_FAIL": os.path.join(self.tmp, "fail"),
            "FAKE_MCP_TESTFAIL": os.path.join(self.tmp, "testfail"),
        }
        p = subprocess.run(["node", run], env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout, p.stderr))
        self.assertIn("MCP_WEB_OK", p.stdout)


if __name__ == "__main__":
    unittest.main(verbosity=2)
