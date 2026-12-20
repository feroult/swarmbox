"""The Web Studio's static files over a slow link: a reload revalidates (ETag / Last-Modified, 304 with no body) instead of downloading
again, text is compressed (br, else gzip) when the browser accepts it, and a changed file is served at once.

Real program: the herdr HTTP handler (container/web/herdr/*.mjs, copied to a scratch folder with a scratch public/ and vendor file),
served by node on 127.0.0.1 at a random port. Run with: python3 -W error tests/fast/test_web_static_cache.py
"""
import base64
import gzip
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import stage_herdr_web  # noqa: E402

# Starts the real handler and runs the steps given as JSON on the command line, in order: {"get": path, "headers": {...}} sends a
# GET with the raw http client (no transparent decoding) and records {status, headers, body (base64)}, "revalidate": true adding
# the previous answer's ETag as If-None-Match; {"write": path, "text": ...} rewrites a file. Prints the list of answers as JSON.
HARNESS = r"""
import fs from 'node:fs';
import http from 'node:http';
import { createHttpHandler } from './http-routes.mjs';
import { STATIC_CACHE_MAX, staticCache } from './http-utils.mjs';
const server = http.createServer(createHttpHandler({}));
await new Promise((ok) => server.listen(0, '127.0.0.1', ok));
const { port } = server.address();
const out = [];
for (const step of JSON.parse(process.argv[2])) {
  if (step.write) { fs.writeFileSync(step.write, step.text); continue; }
  if (step.writeB64) { fs.writeFileSync(step.writeB64, Buffer.from(step.data, 'base64')); continue; }
  if (step.utime) { fs.utimesSync(step.utime, step.mtime, step.mtime); continue; }
  if (step.symlink) { fs.symlinkSync(step.target, step.symlink); continue; }
  if (step.cache) {
    const entries = {};
    for (const [k, v] of staticCache.entries()) {
      entries[k] = { keys: Object.keys(v).sort(), hasBuffer: Object.values(v).some((x) => Buffer.isBuffer(x)) };
    }
    out.push({ status: 0, headers: {}, body: Buffer.from(JSON.stringify({ size: staticCache.size, max: STATIC_CACHE_MAX, entries })).toString('base64') });
    continue;
  }
  const headers = { ...(step.headers || {}) };
  if (step.revalidate) headers['If-None-Match'] = out[out.length - 1].headers.etag;
  out.push(await new Promise((ok, fail) => {
    const req = http.request({ host: '127.0.0.1', port, path: step.get, method: step.method || 'GET', headers }, (r) => {
      const chunks = [];
      r.on('data', (c) => chunks.push(c));
      r.on('end', () => ok({ status: r.statusCode, headers: r.headers, body: Buffer.concat(chunks).toString('base64') }));
    });
    req.on('error', fail);
    req.end();
  }));
}
server.close();
console.log(JSON.stringify(out));
"""

BIG_JS = "export const words = [%s];\n" % ", ".join('"word%d"' % i for i in range(400))


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class StaticCache(unittest.TestCase):
    def setUp(self):
        self.web = tempfile.mkdtemp(prefix="swarmbox-test-webcache.")
        self.addCleanup(shutil.rmtree, self.web, True)
        stage_herdr_web(self.web)
        with open(os.path.join(self.web, "run.mjs"), "w") as f:
            f.write(HARNESS)
        self.put("public/index.html", "<!DOCTYPE html><title>x</title>")
        self.put("public/app.js", BIG_JS)
        self.put("public/tiny.js", "export const x = 1;\n")
        self.put("node_modules/@xterm/xterm/lib/xterm.js", BIG_JS)

    def put(self, rel, text):
        path = os.path.join(self.web, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as f:
            f.write(text)

    def run_steps(self, *steps):
        p = subprocess.run(["node", "run.mjs", json.dumps(list(steps))], cwd=self.web, capture_output=True, text=True, timeout=30)
        self.assertEqual(p.returncode, 0, p.stderr)
        answers = json.loads(p.stdout)
        for a in answers:
            a["body"] = base64.b64decode(a["body"])
        return answers

    def test_a_reload_with_the_etag_or_the_date_gets_304_and_no_body(self):
        (first,) = self.run_steps({"get": "/app.js"})
        self.assertEqual(first["status"], 200)
        etag, modified = first["headers"]["etag"], first["headers"]["last-modified"]
        self.assertTrue(etag.startswith('"'), etag)
        by_tag, by_date, other = self.run_steps(
            {"get": "/app.js", "headers": {"If-None-Match": etag}},
            {"get": "/app.js", "headers": {"If-Modified-Since": modified}},
            {"get": "/app.js", "headers": {"If-None-Match": '"something-else"', "If-Modified-Since": modified}},
        )
        self.assertEqual((by_tag["status"], by_tag["body"]), (304, b""))
        self.assertEqual(by_tag["headers"]["etag"], etag)
        self.assertEqual((by_date["status"], by_date["body"]), (304, b""))
        self.assertEqual(other["status"], 200, "If-None-Match wins over If-Modified-Since")

    def test_pages_are_no_store_app_files_no_cache_and_vendor_files_max_age(self):
        page, app, vendor = self.run_steps({"get": "/"}, {"get": "/app.js"}, {"get": "/vendor/xterm.js"})
        self.assertEqual(page["headers"]["cache-control"], "no-store")
        self.assertNotIn("etag", page["headers"])
        self.assertEqual(app["headers"]["cache-control"], "no-cache")
        self.assertEqual(vendor["headers"]["cache-control"], "public, max-age=3600")
        self.assertIn("etag", vendor["headers"])

    def test_a_page_names_its_scripts_by_their_digest_so_a_new_script_is_a_new_address(self):
        # A tunnel, or a phone restoring a tab, may hand back a no-cache script unchecked: the new page ran the old script.
        page = '<!DOCTYPE html><link rel="stylesheet" href="/app.css"><script src="/vendor/xterm.js"></script>' \
               '<script type="module" src="/app.js"></script><script src="/missing.js"></script>' + " " * 2048
        self.put("public/index.html", page)
        self.put("public/app.css", "body{}\n")
        app = os.path.join(self.web, "public", "app.js")
        first, compressed, again = self.run_steps(
            {"get": "/"},
            {"get": "/", "headers": {"Accept-Encoding": "br, gzip"}},
            {"write": app, "text": BIG_JS + "// changed\n"},
            {"get": "/index.html"},
        )
        html = first["body"].decode()
        self.assertRegex(html, r'src="/app\.js\?v=[\w-]{12}"')
        self.assertRegex(html, r'href="/app\.css\?v=[\w-]{12}"')
        self.assertIn('src="/vendor/xterm.js"', html)
        self.assertIn('src="/missing.js"', html)
        self.assertEqual(first["headers"]["cache-control"], "no-store")
        self.assertIn("content-security-policy", first["headers"])
        self.assertEqual(compressed["headers"]["content-encoding"], "br")
        v1 = html.split('/app.js?v=')[1][:12]
        v2 = again["body"].decode().split('/app.js?v=')[1][:12]
        self.assertNotEqual(v1, v2)
        self.assertEqual(html.split('/app.css?v=')[1][:12], again["body"].decode().split('/app.css?v=')[1][:12])

    def test_text_is_br_when_accepted_else_gzip_and_tiny_files_are_sent_as_they_are(self):
        br, gz, plain, refused, tiny = self.run_steps(
            {"get": "/app.js", "headers": {"Accept-Encoding": "gzip, deflate, br"}},
            {"get": "/app.js", "headers": {"Accept-Encoding": "gzip"}},
            {"get": "/app.js"},
            {"get": "/app.js", "headers": {"Accept-Encoding": "br;q=0, gzip"}},
            {"get": "/tiny.js", "headers": {"Accept-Encoding": "br, gzip"}},
        )
        self.assertEqual(br["headers"]["content-encoding"], "br")
        self.assertLess(len(br["body"]), len(BIG_JS) // 3)
        self.assertEqual(gz["headers"]["content-encoding"], "gzip")
        self.assertEqual(gzip.decompress(gz["body"]).decode(), BIG_JS)
        self.assertNotIn("content-encoding", plain["headers"])
        self.assertEqual(plain["body"].decode(), BIG_JS)
        self.assertEqual(refused["headers"]["content-encoding"], "gzip")
        self.assertNotIn("content-encoding", tiny["headers"])
        for a in (br, gz, plain, tiny):
            self.assertEqual(a["headers"]["vary"], "Accept-Encoding")
        self.assertEqual(len({br["headers"]["etag"], gz["headers"]["etag"], plain["headers"]["etag"]}), 3)
        # A compressed copy's ETag still revalidates: the browser sends back the one it was given.
        (again,) = self.run_steps({"get": "/app.js", "headers": {"Accept-Encoding": "br", "If-None-Match": br["headers"]["etag"]}})
        self.assertEqual(again["status"], 304)

    def test_the_manifest_and_its_png_icons_are_served_with_their_types(self):
        # the real manifest and every icon it names (Chromium refuses a manifest or an icon of the wrong type)
        real = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "container", "web", "herdr", "public")
        with open(os.path.join(real, "manifest.webmanifest")) as f:
            manifest = json.load(f)
        pngs = [i["src"] for i in manifest["icons"] if i["type"] == "image/png"]
        for rel in ["/manifest.webmanifest"] + pngs:
            os.makedirs(os.path.dirname(os.path.join(self.web, "public", rel[1:])), exist_ok=True)
            shutil.copy(os.path.join(real, rel[1:]), os.path.join(self.web, "public", rel[1:]))
        answers = self.run_steps(*({"get": rel} for rel in ["/manifest.webmanifest"] + pngs))
        self.assertEqual([a["headers"]["content-type"] for a in answers], ["application/manifest+json"] + ["image/png"] * len(pngs))
        self.assertTrue(all(a["body"].startswith(b"\x89PNG") for a in answers[1:]))

    def test_every_page_installs_as_one_full_screen_app_whose_manifest_comes_with_the_access_cookie(self):
        # Behind Cloudflare Access a manifest fetched without credentials gets the login redirect, and the app installs as a bookmark
        import re
        real = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "container", "web", "herdr", "public")
        with open(os.path.join(real, "manifest.webmanifest")) as f:
            manifest = json.load(f)
        self.assertEqual((manifest["id"], manifest["start_url"], manifest["scope"], manifest["display"]), ("/", "/", "/", "standalone"))
        self.assertEqual({i["sizes"] for i in manifest["icons"] if i["type"] == "image/png"}, {"192x192", "512x512"})
        pages = sorted(n for n in os.listdir(real) if n.endswith(".html"))
        linking = []
        for name in pages:
            with open(os.path.join(real, name)) as f:
                head = f.read().split("</head>")[0]
            links = re.findall(r"<link rel=\"manifest\"[^>]*>", head)
            if not links:
                continue
            linking.append(name)
            self.assertEqual(links, ['<link rel="manifest" href="/manifest.webmanifest" crossorigin="use-credentials">'], name)
            for meta in ("mobile-web-app-capable", "apple-mobile-web-app-capable"):
                self.assertIn(f'<meta name="{meta}" content="yes">', head, name)
            self.assertIn('<meta name="apple-mobile-web-app-title" content="SwarmBox">', head, name)
            self.assertIn('<link rel="apple-touch-icon" href="/icons/apple-touch-icon.png">', head, name)
        self.assertIn("index.html", linking)

    def test_a_changed_file_answers_200_with_the_new_content_to_the_old_etag(self):
        more = BIG_JS + "export const more = true;\n"
        first, after = self.run_steps(
            {"get": "/app.js", "headers": {"Accept-Encoding": "gzip"}},
            {"write": os.path.join(self.web, "public", "app.js"), "text": more},
            {"get": "/app.js", "headers": {"Accept-Encoding": "gzip"}, "revalidate": True},
        )
        self.assertEqual(after["status"], 200)
        self.assertNotEqual(after["headers"]["etag"], first["headers"]["etag"])
        self.assertEqual(gzip.decompress(after["body"]).decode(), more)

    def test_fresh_precompressed_sidecars_are_streamed_with_content_length_and_blocked_directly(self):
        app_path = os.path.join(self.web, "public", "app.js")
        gz_bytes = gzip.compress(BIG_JS.encode("utf-8"), compresslevel=9)
        # Distinct sentinel bytes for .br so we prove the sidecar was streamed directly without re-compressing.
        br_sentinel = b"PRECOMPRESSED-BR-SIDECAR-BYTES"
        now = int(os.stat(app_path).st_mtime) + 10
        gz_resp, br_resp, direct_gz, direct_br = self.run_steps(
            {"writeB64": app_path + ".gz", "data": base64.b64encode(gz_bytes).decode()},
            {"writeB64": app_path + ".br", "data": base64.b64encode(br_sentinel).decode()},
            {"utime": app_path + ".gz", "mtime": now},
            {"utime": app_path + ".br", "mtime": now},
            {"get": "/app.js", "headers": {"Accept-Encoding": "gzip"}},
            {"get": "/app.js", "headers": {"Accept-Encoding": "br"}},
            {"get": "/app.js.gz"},
            {"get": "/app.js.br"},
        )
        self.assertEqual(gz_resp["status"], 200)
        self.assertEqual(gz_resp["headers"]["content-encoding"], "gzip")
        self.assertEqual(int(gz_resp["headers"]["content-length"]), len(gz_bytes))
        self.assertEqual(gz_resp["body"], gz_bytes)
        self.assertEqual(br_resp["status"], 200)
        self.assertEqual(br_resp["headers"]["content-encoding"], "br")
        self.assertEqual(int(br_resp["headers"]["content-length"]), len(br_sentinel))
        self.assertEqual(br_resp["body"], br_sentinel)
        self.assertEqual(direct_gz["status"], 404)
        self.assertEqual(direct_br["status"], 404)

    def test_stale_or_symlink_sidecar_falls_back_to_streaming_compression(self):
        app_path = os.path.join(self.web, "public", "app.js")
        stale_gz = gzip.compress(b"STALE CONTENT")
        old_mtime = int(os.stat(app_path).st_mtime) - 60
        target = os.path.join(self.web, "secret.txt")
        self.put("secret.txt", "SECRET")
        stale_resp, sym_resp = self.run_steps(
            {"writeB64": app_path + ".gz", "data": base64.b64encode(stale_gz).decode()},
            {"utime": app_path + ".gz", "mtime": old_mtime},
            {"symlink": app_path + ".br", "target": target},
            {"get": "/app.js", "headers": {"Accept-Encoding": "gzip"}},
            {"get": "/app.js", "headers": {"Accept-Encoding": "br"}},
        )
        self.assertEqual(stale_resp["status"], 200)
        self.assertEqual(stale_resp["headers"]["content-encoding"], "gzip")
        self.assertNotIn("content-length", stale_resp["headers"])
        self.assertEqual(gzip.decompress(stale_resp["body"]).decode(), BIG_JS)
        self.assertEqual(sym_resp["status"], 200)
        self.assertEqual(sym_resp["headers"]["content-encoding"], "br")
        self.assertNotIn("content-length", sym_resp["headers"])
        self.assertNotEqual(sym_resp["body"], b"SECRET")

    def test_head_requests_return_headers_and_empty_body(self):
        app_path = os.path.join(self.web, "public", "app.js")
        gz_bytes = gzip.compress(BIG_JS.encode("utf-8"), compresslevel=9)
        now = int(os.stat(app_path).st_mtime) + 10
        head_plain, head_sidecar, head_stream, head_304 = self.run_steps(
            {"writeB64": app_path + ".gz", "data": base64.b64encode(gz_bytes).decode()},
            {"utime": app_path + ".gz", "mtime": now},
            {"get": "/app.js", "method": "HEAD"},
            {"get": "/app.js", "method": "HEAD", "headers": {"Accept-Encoding": "gzip"}},
            {"get": "/app.js", "method": "HEAD", "headers": {"Accept-Encoding": "br"}},
            {"get": "/app.js", "method": "HEAD", "revalidate": True},
        )
        self.assertEqual((head_plain["status"], head_plain["body"]), (200, b""))
        self.assertEqual(int(head_plain["headers"]["content-length"]), len(BIG_JS))
        self.assertEqual((head_sidecar["status"], head_sidecar["body"]), (200, b""))
        self.assertEqual(head_sidecar["headers"]["content-encoding"], "gzip")
        self.assertEqual(int(head_sidecar["headers"]["content-length"]), len(gz_bytes))
        self.assertEqual((head_stream["status"], head_stream["body"]), (200, b""))
        self.assertEqual(head_stream["headers"]["content-encoding"], "br")
        self.assertNotIn("content-length", head_stream["headers"])
        self.assertEqual((head_304["status"], head_304["body"]), (304, b""))

    def test_static_cache_stores_metadata_only_and_caps_entries(self):
        # Create 260 tiny files (> STATIC_CACHE_MAX=256) to verify LRU eviction and metadata-only entries.
        steps = [{"get": "/app.js", "headers": {"Accept-Encoding": "gzip"}}]
        for i in range(260):
            rel = "public/f%d.js" % i
            self.put(rel, "export const n = %d;\n" % i)
            steps.append({"get": "/f%d.js" % i})
        steps.append({"cache": True})
        answers = self.run_steps(*steps)
        snap = json.loads(answers[-1]["body"].decode())
        self.assertEqual(snap["max"], 256)
        self.assertEqual(snap["size"], 256)
        self.assertTrue(snap["entries"])
        for info in snap["entries"].values():
            self.assertEqual(info["keys"], ["etag", "lastModified", "mtimeMs", "size"])
            self.assertFalse(info["hasBuffer"])


if __name__ == "__main__":
    unittest.main()
