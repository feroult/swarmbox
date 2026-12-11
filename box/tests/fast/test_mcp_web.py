"""Settings > MCP through the real gateway (routes-mcp.mjs): what each route runs of swarmbox-mcp, and what it answers.

The real createGateway() on 127.0.0.1:0 with a fake HerdrClient and a fake swarmbox-mcp (SWARMBOX_MCP_BIN) that logs its arguments and
standard input and prints canned JSON. Secrets and configs go on standard input, never on the command line; a name the box would refuse
never reaches the command; Connect builds the redirect URI from the origin the browser sent, only when it names this very host; the
OAuth callback finishes the login and answers a page with the result escaped, under a policy that allows only the Studio's own script.
"Find a server" searches a fake MCP Registry (SWARMBOX_MCP_REGISTRY_URL) on 127.0.0.1: what it keeps, in which order, and its cache.
The page's own settings-mcp.js (imported by node, no DOM) turns a registry result into the config it adds, and a server on this computer
into its host.containers.internal URL.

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
from helpers import ROOT, stage_herdr_web  # noqa: E402

HERDR = os.path.join(ROOT, "container", "web", "herdr")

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

# a page of the registry: what it answers for ?search=<first word>, the way registry.modelcontextprotocol.io does (a substring of the name)
REGISTRY_HARNESS = r"""
import assert from 'node:assert/strict';
import http from 'node:http';
import fs from 'node:fs';
import { EventEmitter } from 'node:events';

const remote = (url) => ({ type: 'streamable-http', url });
const entry = (name, extra = {}, status = 'active') => ({ server: { name, description: `about ${name.split('/').pop()}`, version: '1.0.0', ...extra },
  _meta: { 'io.modelcontextprotocol.registry/official': { status } } });
const PAGES = {
  // as the real registry: the page of "github" is full of other GitHub accounts, GitHub's own server is asked by its namespace
  'io.github.github/': [entry('io.github.github/github-mcp-server', { title: 'GitHub', remotes: [remote('https://api.githubcopilot.com/mcp/')] })],
  github: [entry('io.github.getsentry/sentry-mcp', { remotes: [remote('https://mcp.sentry.dev/mcp')] }),
           entry('ai.smithery/smithery-ai-github', { title: 'GitHub (Smithery)', remotes: [remote('https://server.smithery.ai/github/mcp')] }),
           entry('com.example/github-gone', { remotes: [remote('https://mcp.example.com/mcp')] }, 'deleted')],
  notion: [entry('com.mcparmory/notion', { remotes: [remote('https://gw.other.example/notion')] }),
           entry('dev.octri/notion', { remotes: [remote('https://mcp.octri.dev/notion')] }),
           entry('com.notion/mcp', { title: 'Notion', remotes: [remote('https://mcp.notion.com/mcp'), { type: 'sse', url: 'https://mcp.notion.com/sse' }] }),
           entry('dev.wirecat/notion-cli', { packages: [{ registryType: 'npm', identifier: 'notion-cli', version: '2.0.0', transport: { type: 'stdio' },
             environmentVariables: [{ name: 'NOTION_TOKEN', isSecret: true, isRequired: true }] }] }),
           entry('com.empty/notion', {})],
};
const asked = [];
const reg = http.createServer((req, res) => {
  const u = new URL(req.url, 'http://x');
  asked.push(`${u.pathname}?${u.searchParams.toString()}`);
  if (u.searchParams.get('search') === 'down') { res.writeHead(500); res.end(); return; }
  res.writeHead(200, { 'Content-Type': 'application/json' });
  res.end(JSON.stringify({ servers: PAGES[u.searchParams.get('search')] || [], metadata: { count: 1 } }));
});
await new Promise((resolve) => reg.listen(0, '127.0.0.1', resolve));
process.env.SWARMBOX_MCP_REGISTRY_URL = `http://127.0.0.1:${reg.address().port}/`;

const { createGateway } = await import(SERVER_PATH);
class FakeHc extends EventEmitter {
  constructor() { super(); this.proc = {}; }
  listSnapshot() { return []; }
  async call() { return { terminals: [] }; }
  close() {}
}
const gw = createGateway({ hc: new FakeHc() });
await new Promise((resolve) => gw.server.listen(0, '127.0.0.1', resolve));
const base = `http://127.0.0.1:${gw.server.address().port}`;
const log = process.env.FAKE_MCP_LOG;
const calls = () => (fs.existsSync(log) ? fs.readFileSync(log, 'utf8').split('\n').filter(Boolean).map((l) => JSON.parse(l)) : []);
// node:http, not fetch(): this harness runs under --lite-mode, as the Studio does, where fetch() has no WebAssembly to parse with
function api(method, p, body) {
  return new Promise((resolve, reject) => {
    const req = http.request(`${base}${p}`, { method, headers: { 'Content-Type': 'application/json', Origin: base } }, (res) => {
      let text = '';
      res.setEncoding('utf8');
      res.on('data', (c) => { text += c; });
      res.on('end', () => { let data = {}; try { data = JSON.parse(text); } catch (_) { /* not JSON */ } resolve({ status: res.statusCode, data }); });
    });
    req.on('error', reject);
    req.end(body === undefined ? undefined : JSON.stringify(body));
  });
}
try {
  // the registry is asked the latest versions; a match of io.github. alone and a deleted server are dropped; the service itself first
  let r = await api('GET', '/api/mcp/registry?q=GitHub');
  assert.equal(r.status, 200, JSON.stringify(r.data));
  assert.deepEqual(asked.sort(), ['/v0.1/servers?search=github&version=latest&limit=100',
    '/v0.1/servers?search=io.github.github%2F&version=latest&limit=100']);
  assert.deepEqual(r.data.items.map((i) => [i.name, i.own, i.verified]),
    [['io.github.github/github-mcp-server', true, true], ['ai.smithery/smithery-ai-github', false, true]]);   // smithery.ai runs it
  assert.deepEqual(r.data.items[0].publisher, { kind: 'github', who: 'github', label: 'github' });

  // a domain the publisher proved and the server runs on is verified; a gateway on another domain is not; a server with neither a
  // remote nor a package it can run is dropped; the remotes keep their transport, the packages their secrets
  r = await api('GET', '/api/mcp/registry?q=notion');
  assert.deepEqual(r.data.items.map((i) => [i.name, i.verified]),
    [['com.notion/mcp', true], ['dev.octri/notion', true], ['dev.wirecat/notion-cli', true], ['com.mcparmory/notion', false]]);
  assert.deepEqual(r.data.items[0].remotes.map((x) => [x.type, x.url]), [['http', 'https://mcp.notion.com/mcp'], ['sse', 'https://mcp.notion.com/sse']]);
  assert.equal(r.data.items[0].publisher.who, 'notion.com');
  assert.deepEqual(r.data.items[2].packages[0].env.map((e) => [e.name, e.isSecret]), [['NOTION_TOKEN', true]]);

  // the same search again comes from the cache
  await api('GET', '/api/mcp/registry?q=notion');
  assert.equal(asked.length, 4);

  // too short a search, and a registry that fails
  r = await api('GET', '/api/mcp/registry?q=n');
  assert.equal(r.status, 400);
  assert.equal(r.data.error, 'mcp_bad_query');
  r = await api('GET', '/api/mcp/registry?q=down');
  assert.equal(r.status, 502);
  assert.equal(r.data.error, 'mcp_registry_unavailable');

  // the probe of a server not added yet: its url as one --url= argument; a bad one never reaches the command
  r = await api('POST', '/api/mcp/probe', { url: 'http://host.containers.internal:3845/mcp' });
  assert.equal(r.status, 200);
  assert.equal(r.data.auth, 'oauth');
  assert.deepEqual(calls().pop().argv, ['probe', '--url=http://host.containers.internal:3845/mcp', '--json']);
  const before = calls().length;
  r = await api('POST', '/api/mcp/probe', { url: 'file:///etc/passwd' });
  assert.equal(r.status, 400);
  assert.equal(r.data.error, 'mcp_bad_url');
  assert.equal(calls().length, before);

  // swarmbox-mcp's bad_url is about a server's address: another code than the Browser's, so that its own message shows
  fs.writeFileSync(process.env.FAKE_MCP_FAIL, 'bad_url');
  r = await api('POST', '/api/mcp/servers', { name: 'gh', config: { url: 'https://x.example/mcp' } });
  assert.equal(r.data.error, 'mcp_bad_url');
  fs.unlinkSync(process.env.FAKE_MCP_FAIL);
  console.log('MCP_REGISTRY_OK');
} catch (e) {
  console.error(e);
  process.exitCode = 1;
} finally {
  gw.server.close();
  reg.close();
  process.exit(process.exitCode || 0);
}
"""

FAKE_MCP = r"""#!/usr/bin/env python3
import json, os, sys
argv = sys.argv[1:]
stdin = "" if argv and argv[0] in ("list", "login", "login-finish", "test", "remove", "enable", "disable", "logout", "probe") else sys.stdin.read()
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
elif argv[0] == "probe":
    print(json.dumps({"ok": True, "url": argv[1][6:], "reach": "open", "auth": "oauth", "status": 401}))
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


PAGE_HARNESS = r"""
import assert from 'node:assert/strict';
const { setLocale } = await import('./public/app/i18n.js');
const { sourceOf, inputsOf, specOfPick, buildSpec, hostParts } = await import('./public/app/settings-mcp.js');
setLocale('en-US');

// a remote: Streamable HTTP before SSE; an API key header becomes a secret of the box, its template's prefix kept
const remote = { name: 'com.example/mcp', title: 'Example', publisher: { label: 'example' }, website: 'https://example.com/docs',
  remotes: [{ type: 'sse', url: 'https://example.com/sse', headers: [] },
            { type: 'http', url: 'https://example.com/mcp', headers: [
              { name: 'Authorization', value: 'Bearer {api_key}', isSecret: true, isRequired: true },
              { name: 'X-Client', value: 'swarmbox', isSecret: false }] }] };
const src = sourceOf(remote);
assert.equal(src.kind, 'remote');
assert.equal(src.remote.url, 'https://example.com/mcp');
const inputs = inputsOf(src);
assert.deepEqual(inputs.map((i) => [i.name, i.key, i.prefix, i.secret]), [['Authorization', 'API_KEY', 'Bearer ', true]]);
const pick = { item: remote, source: src, inputs, values: {}, probe: null, agentsAll: true, agents: [] };
assert.throws(() => specOfPick(pick), /Authorization/);
pick.values['h:Authorization'] = ' sk-1 ';
assert.deepEqual(specOfPick(pick), { config: { catalog: 'com.example/mcp', title: 'Example', docs: 'https://example.com/docs',
  url: 'https://example.com/mcp', headers: { Authorization: 'Bearer ${secret:API_KEY}', 'X-Client': 'swarmbox' } }, secrets: { API_KEY: 'sk-1' } });
// a probe that found OAuth, and a scope of agents
const oauth = { item: { name: 'com.o/mcp', remotes: [{ type: 'http', url: 'https://o.example/mcp' }] }, inputs: [], values: {},
  probe: { state: 'done', auth: 'oauth' }, agentsAll: false, agents: ['codex'] };
oauth.source = sourceOf(oauth.item);
assert.deepEqual(specOfPick(oauth).config, { catalog: 'com.o/mcp', url: 'https://o.example/mcp', auth: { type: 'oauth' }, agents: ['codex'] });

// a package: npm by npx, PyPI by uvx, pinned; its secret variable asked, a default kept; another kind cannot run
const npm = { name: 'io.github.a/b', packages: [{ type: 'npm', id: '@a/b', version: '1.2.3', transport: 'stdio',
  env: [{ name: 'B_TOKEN', isSecret: true, isRequired: true }, { name: 'B_MODE', default: 'fast' }] }] };
const ns = sourceOf(npm);
assert.deepEqual([ns.command, ns.args], ['npx', ['-y', '@a/b@1.2.3']]);
const np = { item: npm, source: ns, inputs: inputsOf(ns), values: { 'e:B_TOKEN': 't' }, probe: null, agentsAll: true, agents: [] };
assert.deepEqual(specOfPick(np), { config: { catalog: 'io.github.a/b', command: 'npx', args: ['-y', '@a/b@1.2.3'],
  env: { B_TOKEN: '${secret:B_TOKEN}', B_MODE: 'fast' } }, secrets: { B_TOKEN: 't' } });
assert.deepEqual(sourceOf({ packages: [{ type: 'pypi', id: 'c', version: '2' }] }).args, ['c==2']);
assert.equal(sourceOf({ packages: [{ type: 'oci', id: 'd' }] }), null);
assert.equal(sourceOf({ packages: [{ type: 'npm', id: 'e', transport: 'streamable-http' }] }), null);

// on this computer: a port and a path of host.containers.internal, never OAuth; a port out of range is refused
const host = { kind: 'host', hostPort: '3845', hostPath: 'mcp', transport: 'http', auth: 'oauth', rows: [], agentsAll: true, agents: [] };
assert.deepEqual(buildSpec(host), { config: { url: 'http://host.containers.internal:3845/mcp' }, secrets: {} });
assert.throws(() => buildSpec({ ...host, hostPort: '70000' }), /port/i);
assert.deepEqual(hostParts('http://host.containers.internal:3845/mcp?x=1'), { port: '3845', path: '/mcp?x=1' });
assert.equal(hostParts('https://example.com/mcp'), null);
console.log('MCP_PAGE_OK');
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class McpSettingsGateway(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-mcpweb.")
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def run_harness(self, harness, ok, node_flags=()):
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
            f.write(harness.replace("SERVER_PATH", json.dumps(os.path.join(web, "server.mjs"))))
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
        p = subprocess.run(["node", *node_flags, run], env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout, p.stderr))
        self.assertIn(ok, p.stdout)

    def test_routes(self):
        self.run_harness(HARNESS, "MCP_WEB_OK")

    def test_find_a_server_searches_the_registry_and_probes_a_server_before_it_is_added(self):
        # --lite-mode as herdr.sh starts the Studio: no WebAssembly there, so no fetch() (a regression: "fetch failed" on every search)
        self.run_harness(REGISTRY_HARNESS, "MCP_REGISTRY_OK", ("--lite-mode",))

    def test_the_page_turns_a_registry_result_or_a_server_on_this_computer_into_the_config_it_adds(self):
        # the page's modules, as the repository has them (they need no DOM to load)
        p = subprocess.run(["node", "--input-type=module", "-e", PAGE_HARNESS], cwd=HERDR, capture_output=True, text=True, timeout=30,
                           env={"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": self.tmp})
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertIn("MCP_PAGE_OK", p.stdout)


if __name__ == "__main__":
    unittest.main(verbosity=2)
