"""The reads of /m/v1 1.9 through the real gateway (mobile-reads.mjs): files (stat, list, read, raw) with the Studio's roots and
refusals, previews from the real previews gallery, usage from the real swarmbox-usage, meta's ui_language and theme, and every answer valid
against the contract (contracts/m-v1).

The real createGateway() on 127.0.0.1:0 with a fake HerdrClient, a hermetic HOME holding a small repository, a link out of the
home, a key and a sparse 21 MiB file; the gallery reads a fake registry, fake port owners and a fake probe; swarmbox-usage reads
Claude Code transcripts written here. The harness prints each answer; this test checks it against the schemas.

Run: python3 tests/fast/test_mobile_reads.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import contract  # noqa: E402
from helpers import ROOT, stage_herdr_web  # noqa: E402

USAGE = os.path.join(ROOT, "container", "scripts", "swarmbox-usage.py")
PNG = bytes.fromhex("89504e470d0a1a0a0000000d4948445200000001000000010806000000")

HARNESS = r"""
import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import http from 'node:http';
import { createGateway } from SERVER_PATH;
import { createMobileSide } from MOBILE_PATH;
import { createPreviewsGallery } from GALLERY_PATH;

const { subtle } = globalThis.crypto;
const home = process.env.HOME;
class FakeHc extends EventEmitter {
  constructor() { super(); this.proc = {}; }
  listSnapshot() { return []; }
  async call() { return { terminals: [] }; }
  close() {}
}
// A shared port that answers, a shared port nothing listens on, a detected dev server of the repository, an agent's own server.
const previewsGallery = createPreviewsGallery({
  readRegistry: () => ({ domains: new Set(['devbox.example.dev', 'localhost']),
    ports: new Map([[5173, { name: 'shop-web', added: 1764490500 }], [8080, { name: 'api-docs', added: 1764349320 }]]) }),
  owners: () => new Map([
    [5173, { pid: 10, cwd: `${home}/shop-api`, command: 'vite --port 5173', internal: false }],
    [8000, { pid: 11, cwd: `${home}/shop-api`, command: 'python3 -m http.server', internal: false }],
    [9999, { pid: 12, cwd: `${home}/shop-api`, command: 'claude', internal: true }],
  ]),
  probe: async (port) => (port === 5173 ? { status: 'up', http_status: 200, latency_ms: 4, title: 'Shop · checkout' }
    : port === 8000 ? { status: 'listening', http_status: null, latency_ms: 1500, title: '' }
    : { status: 'down', http_status: null, latency_ms: 2, title: '' }),
});
const gw = createGateway({ hc: new FakeHc(), previewsGallery, mobile: createMobileSide({ version: '0.9.0' }) });
await new Promise((resolve) => gw.server.listen(0, '127.0.0.1', resolve));
const out = (schema, data) => console.log(`RESP ${schema} ${JSON.stringify(data)}`);
/** A request as the app sends it (no browser headers), the path as written; the body as text, and as JSON when it is. */
function raw(method, p, { token, headers = {}, body } = {}) {
  if (token) headers = { ...headers, Authorization: `Bearer ${token}` };
  return new Promise((resolve, reject) => {
    const r = http.request({ host: '127.0.0.1', port: gw.server.address().port, method, path: p, headers }, (res) => {
      const chunks = [];
      res.on('data', (c) => chunks.push(c));
      res.on('end', () => {
        const bytes = Buffer.concat(chunks);
        let data = null;
        if (/json/.test(res.headers['content-type'] || '')) {
          try { data = JSON.parse(bytes.toString('utf8')); } catch (_) {}
        }
        if (data && data.error) out('error', data);
        resolve({ status: res.statusCode, data, bytes, headers: res.headers });
      });
    });
    r.on('error', reject);
    r.end(body);
  });
}
const call = (method, p, opts) => raw(method, `/m/v1${p}`, { ...opts, headers: { 'Content-Type': 'application/json', ...(opts?.headers || {}) } });
// The query as the app's Uri builds it: every reserved character escaped, a slash too.
const qs = (o) => Object.entries(o).map(([k, v]) => `${k}=${encodeURIComponent(v)}`).join('&');
const code = (r) => r.data && r.data.error && r.data.error.code;

try {
  // meta: 1.9, the reads' capabilities, the Studio's language choice.
  let r = await call('GET', '/meta');
  out('meta', r.data);
  assert.equal(r.data.api_version, '1.17');
  for (const c of ['files', 'previews', 'usage']) assert.ok(r.data.capabilities.includes(c), c);
  assert.equal(r.data.ui_language, 'pt-BR');
  assert.equal(r.data.theme, 'tokyo-night'); // the Studio's and the cockpit's family (1.12)

  // A paired device and its token.
  const pair = await subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
  const spki = Buffer.from(await subtle.exportKey('spki', pair.publicKey)).toString('base64url');
  const device = (await call('POST', '/pair', { body: JSON.stringify({ device_public_key: spki, device_name: 'Phone', platform: 'ios' }) })).data.device_id;
  const ch = (await call('POST', '/auth/challenge', { body: JSON.stringify({ device_id: device }) })).data;
  const sig = Buffer.from(await subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, pair.privateKey,
    new TextEncoder().encode(`${ch.nonce}.${device}.${r.data.box_id}`))).toString('base64url');
  const token = (await call('POST', '/auth/token', { body: JSON.stringify({ device_id: device, nonce: ch.nonce, signature: sig }) })).data.access_token;
  assert.ok(token);
  for (const p of ['/files/stat?path=~', '/previews', '/usage']) assert.equal(code(await call('GET', p)), 'bad_token', p);

  // stat: a path with its line, relative to an agent's folder; a folder; the home as ~ on the way back.
  r = await call('GET', `/files/stat?${qs({ path: 'README.md:12', cwd: '~/shop-api' })}`, { token });
  assert.equal(r.status, 200, JSON.stringify(r.data));
  out('file-stat', r.data);
  assert.deepEqual([r.data.path, r.data.dir, r.data.category, r.data.line, r.data.end_line, r.data.col],
    ['~/shop-api/README.md', '~/shop-api', 'markdown', 12, null, null]);
  r = await call('GET', `/files/stat?${qs({ path: `${home}/shop-api/src#L3-L9` })}`, { token });
  out('file-stat', r.data);
  assert.deepEqual([r.data.kind, r.data.category, r.data.size, r.data.mime, r.data.line, r.data.end_line], ['dir', 'dir', 0, 'inode/directory', 3, 9]);

  // list: folders first; the key is never listed.
  r = await call('GET', `/files/list?${qs({ path: '~/shop-api' })}`, { token });
  assert.equal(r.status, 200, JSON.stringify(r.data));
  out('file-list', r.data);
  assert.deepEqual(r.data.entries.map((e) => e.name), ['.git', 'src', 'blob.bin', 'logo.png', 'page.html', 'README.md']);
  assert.equal(code(await call('GET', `/files/list?${qs({ path: '~/shop-api/README.md' })}`, { token })), 'not_a_directory');
  r = await call('GET', `/files/list?${qs({ path: '~' })}`, { token });
  out('file-list', r.data);
  assert.ok(!r.data.entries.some((e) => e.name === '.ssh'), 'keys are left out');

  // read: the whole file; a cut on a character, never inside one; a binary file; a folder.
  r = await call('GET', `/files/read?${qs({ path: '~/shop-api/README.md' })}`, { token });
  out('file-text', r.data);
  assert.deepEqual([r.data.text.slice(0, 10), r.data.truncated, r.data.encoding], ['# shop-api', false, 'utf-8']);
  r = await call('GET', `/files/read?${qs({ path: '~/shop-api/src/app.py', max: '5' })}`, { token });
  out('file-text', r.data);
  assert.deepEqual([r.data.text, r.data.truncated], ['# caf', true], 'é is two bytes: cut before it');
  assert.equal(code(await call('GET', `/files/read?${qs({ path: '~/shop-api/blob.bin' })}`, { token })), 'not_text');
  assert.equal(code(await call('GET', `/files/read?${qs({ path: '~/shop-api/src' })}`, { token })), 'not_a_file');
  assert.equal(code(await call('GET', `/files/read?${qs({ path: '~/shop-api/README.md', max: '-1' })}`, { token })), 'bad_request');

  // raw: the bytes with the box's type, never sniffed or run; a Range; HEAD; a file over 20 MiB.
  r = await call('GET', `/files/raw?${qs({ path: '~/shop-api/logo.png' })}`, { token });
  assert.equal(r.status, 200);
  assert.equal(r.bytes.toString('hex'), process.env.PNG_HEX);
  assert.deepEqual([r.headers['content-type'], r.headers['x-content-type-options'], r.headers['cache-control'], r.headers['content-length']],
    ['image/png', 'nosniff', 'no-store', String(process.env.PNG_HEX.length / 2)]);
  assert.match(r.headers['content-security-policy'], /^sandbox; default-src 'none'$/);
  r = await call('GET', `/files/raw?${qs({ path: '~/shop-api/page.html' })}`, { token });
  assert.equal(r.headers['content-type'], 'text/html; charset=utf-8');
  assert.match(r.headers['content-security-policy'], /sandbox/);
  r = await call('GET', `/files/raw?${qs({ path: '~/shop-api/logo.png' })}`, { token, headers: { Range: 'bytes=0-7' } });
  assert.deepEqual([r.status, r.bytes.length, r.headers['content-range']], [206, 8, `bytes 0-7/${process.env.PNG_HEX.length / 2}`]);
  r = await call('HEAD', `/files/raw?${qs({ path: '~/shop-api/logo.png' })}`, { token });
  assert.deepEqual([r.status, r.bytes.length], [200, 0]);
  assert.equal(code(await call('GET', `/files/raw?${qs({ path: '~/big.bin' })}`, { token })), 'too_large');
  assert.equal(code(await call('GET', `/files/raw?${qs({ path: '~/shop-api' })}`, { token })), 'not_a_file');

  // Nothing out of the home and /tmp, whatever the spelling; no key; an escaped path never reaches a route.
  for (const [p, want] of [['/etc/passwd', 'outside_root'], ['~/../../../../../../../../../../etc/passwd', 'outside_root'], ['~/etc-link/passwd', 'outside_root'],
    ['~/.ssh/id_ed25519', 'restricted_path'], ['~/nowhere.txt', 'not_found'], ['', 'missing_path']]) {
    for (const route of ['stat', 'read', 'raw']) assert.equal(code(await call('GET', `/files/${route}?${qs({ path: p })}`, { token })), want, `${route} ${p}`);
  }
  r = await raw('GET', `/m/v1/files/%2e%2e/raw?${qs({ path: '~/shop-api/logo.png' })}`, { token });
  assert.deepEqual([r.status, r.data], [404, null]);

  // previews: the shared ports, then the detected dev server; never the agent's own.
  r = await call('GET', '/previews', { token });
  assert.equal(r.status, 200, JSON.stringify(r.data));
  out('preview-list', r.data);
  assert.deepEqual(r.data.previews.map((p) => [p.port, p.shared, p.state, p.command]),
    [[5173, true, 'up', 'vite'], [8000, false, 'listening', 'python3'], [8080, true, 'down', null]]);
  const web = r.data.previews[0];
  assert.deepEqual([web.urls.public, web.urls.local, web.repo.path, web.added_at],
    [['https://shop-web.devbox.example.dev/', 'https://5173.devbox.example.dev/'], ['http://127.0.0.1:5173/'], '~/shop-api', '2025-11-30T08:15:00Z']);
  assert.equal(r.data.previews[2].latency_ms, null);

  // usage: every period, from the transcripts; anything else is refused.
  for (const period of ['24h', '7d', '30d', 'all']) {
    r = await call('GET', `/usage?period=${period}`, { token });
    assert.equal(r.status, 200, JSON.stringify(r.data));
    out('usage-report', r.data);
    assert.equal(r.data.period, period);
  }
  assert.equal(code(await call('GET', '/usage?period=1y', { token })), 'bad_request');
  console.log('MOBILE_READS_OK');
} catch (err) {
  console.error(err);
  process.exitCode = 1;
} finally {
  gw.server.close();
}

// mobile.enabled=0: the reads are not there either.
const off = createGateway({ hc: new FakeHc(), mobile: createMobileSide({ env: { SWARMBOX_MOBILE_ENABLED: '0' } }) });
await new Promise((resolve) => off.server.listen(0, '127.0.0.1', resolve));
const offR = await new Promise((resolve) => http.get(`http://127.0.0.1:${off.server.address().port}/m/v1/files/stat?path=~`, resolve));
console.log(`OFF ${offR.statusCode}`);
offR.resume();
off.server.close();
process.exit(process.exitCode || 0);
"""


def claude_line(msg_id, ts, cwd, model="claude-opus-5-5", session="s1"):
    usage = {"input_tokens": 1000, "output_tokens": 500, "cache_read_input_tokens": 4000, "cache_creation_input_tokens": 200}
    return json.dumps({"type": "assistant", "cwd": cwd, "gitBranch": "main", "sessionId": session, "timestamp": ts,
                       "message": {"id": msg_id, "model": model, "role": "assistant", "usage": usage}})


def iso(seconds_ago):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - seconds_ago))


@unittest.skipUnless(shutil.which("node") and shutil.which("git"), "needs node and git")
class MobileReadsTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-mobile-reads-")
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def home(self):
        home = os.path.join(self.tmp, "home")
        repo = os.path.join(home, "shop-api")
        os.makedirs(os.path.join(repo, "src"))
        subprocess.run(["git", "init", "-q", repo], check=True)
        with open(os.path.join(repo, "README.md"), "w") as f:
            f.write("# shop-api\n\nRetries with jitter.\n")
        with open(os.path.join(repo, "src", "app.py"), "w", encoding="utf-8") as f:
            f.write("# café\n")
        with open(os.path.join(repo, "page.html"), "w") as f:
            f.write("<script>fetch('/api/state')</script>")
        with open(os.path.join(repo, "logo.png"), "wb") as f:
            f.write(PNG)
        with open(os.path.join(repo, "blob.bin"), "wb") as f:
            f.write(b"ELF\0\0\1")
        os.makedirs(os.path.join(home, ".ssh"))
        with open(os.path.join(home, ".ssh", "id_ed25519"), "w") as f:
            f.write("not a real key\n")
        with open(os.path.join(home, "big.bin"), "wb") as f:
            f.truncate(21 * 1024 * 1024)  # sparse: no disk
        os.symlink("/etc", os.path.join(home, "etc-link"))
        os.makedirs(os.path.join(home, ".config", "swarmbox"))
        with open(os.path.join(home, ".config", "swarmbox", "language.json"), "w") as f:
            json.dump({"ui": "pt-BR", "agent": "auto"}, f)
        with open(os.path.join(home, ".config", "swarmbox", "herdr-web-theme"), "w") as f:
            f.write("tokyo-night\n")
        # Transcripts: today, three days ago, twelve days ago (the 7 days before), forty days ago (all time).
        projects = os.path.join(home, ".claude", "projects", "p")
        os.makedirs(projects)
        with open(os.path.join(projects, "s1.jsonl"), "w") as f:
            for i, ago in enumerate((3600, 3 * 86400, 12 * 86400, 40 * 86400)):
                f.write(claude_line("m%d" % i, iso(ago), repo, session="s%d" % (i % 2)) + "\n")
            f.write(claude_line("m9", iso(7200), os.path.join(home, "notes"), model="local-model") + "\n")
        return home

    def test_files_previews_usage_and_meta_through_the_gateway(self):
        web = os.path.join(self.tmp, "web")
        ws = os.path.join(web, "node_modules", "ws")
        os.makedirs(ws)
        stage_herdr_web(web)
        with open(os.path.join(ws, "package.json"), "w") as f:
            json.dump({"name": "ws", "type": "module", "main": "index.js"}, f)
        with open(os.path.join(ws, "index.js"), "w") as f:
            f.write("import { EventEmitter } from 'node:events';\n"
                    "export class WebSocketServer extends EventEmitter { constructor() { super(); this.clients = new Set(); } close() {} }\n")
        run = os.path.join(web, "run.mjs")
        with open(run, "w") as f:
            f.write(HARNESS.replace("SERVER_PATH", json.dumps(os.path.join(web, "server.mjs")))
                    .replace("MOBILE_PATH", json.dumps(os.path.join(web, "routes-mobile.mjs")))
                    .replace("GALLERY_PATH", json.dumps(os.path.join(web, "previews-gallery.mjs"))))
        home = self.home()
        env = {
            "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
            "HOME": home,
            "XDG_CONFIG_HOME": os.path.join(home, ".config"),
            "XDG_DATA_HOME": os.path.join(home, ".local", "share"),
            "XDG_STATE_HOME": os.path.join(home, ".local", "state"),
            "SB_RUN_DIR": os.path.join(self.tmp, "run"),
            "SWARMBOX_TEST_VOICE_PORT": "1",  # no voice service: never the live box's
            "SWARMBOX_TEST_USAGE_BIN": USAGE,
            "SWARMBOX_IMAGE_ADDONS_DIR": os.path.join(ROOT, "container", "addons"),  # the agents' registry
            "PNG_HEX": PNG.hex(),
        }
        p = subprocess.run(["node", run], env=env, capture_output=True, text=True, timeout=90)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout, p.stderr))
        self.assertIn("MOBILE_READS_OK", p.stdout)
        self.assertIn("OFF 404", p.stdout)
        answers = [line.split(" ", 2) for line in p.stdout.splitlines() if line.startswith("RESP ")]
        self.assertEqual({name for _, name, _ in answers}, {"meta", "error", "file-stat", "file-list", "file-text", "preview-list", "usage-report"})
        for _, name, body in answers:
            self.assertEqual(contract.errors(name, json.loads(body)), [], f"{name}: {body}")
        usage = {r["period"]: r for r in (json.loads(b) for _, n, b in answers if n == "usage-report")}
        self.assertEqual({k: r["total"]["messages"] for k, r in usage.items()}, {"24h": 2, "7d": 3, "30d": 4, "all": 5})
        self.assertEqual(usage["7d"]["previous"]["total_tokens"], 5700, "the message twelve days ago")
        self.assertEqual([r["bucket"] for r in usage.values()], ["hour", "day", "day", "day"])
        self.assertEqual(usage["7d"]["agents"][0]["label"], "Claude Code")
        self.assertEqual(usage["24h"]["total"]["unpriced_tokens"], 5700, "the local model has no price")


if __name__ == "__main__":
    unittest.main(verbosity=2)
