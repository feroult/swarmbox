"""Settings > MCP, the page's own rules (public/app/settings-mcp.js): a result of the registry becomes the config it adds, with what must be asked, and
a server on this computer its host.containers.internal URL. What the box does with them is the core's group `mcp` (test_core_groups.mjs).

Run: python3 -W error tests/fast/test_settings_mcp.py
"""
import os
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

HERDR = os.path.join(ROOT, "container", "web", "herdr")

PAGE = r"""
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
class McpSettingsPage(unittest.TestCase):
    def test_a_registry_result_or_a_server_on_this_computer_becomes_the_config_it_adds(self):
        p = subprocess.run(["node", "--input-type=module", "-e", PAGE], cwd=HERDR, capture_output=True, text=True, timeout=30,
                           env={"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": "/nonexistent"})
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertIn("MCP_PAGE_OK", p.stdout)


if __name__ == "__main__":
    unittest.main(verbosity=2)
