"""The outbound HTTP of the blocks (container/api/http.mjs) under `node --lite-mode`, as the box runs its services.

Lite mode has no WebAssembly, and fetch (undici) needs it: every fetch of a service failed in the box while the tests, run without
the flag, passed. Here the client runs with the flag against a small python server on a random port of 127.0.0.1, and a guard keeps
fetch out of their modules.

Run: python3 -W error tests/fast/test_http_client.py
"""
import http.server
import json
import os
import re
import shutil
import subprocess
import sys
import threading
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

BLOCKS = ("api", "bots", "chat", "cockpit", "core", "gateway", "speech", "t3")


class Handler(http.server.BaseHTTPRequestHandler):
    def reply(self, code, body=b"", headers=()):
        self.send_response(code)
        for k, v in headers:
            self.send_header(k, v)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == "/json":
            return self.reply(200, json.dumps({"ok": True, "ua": self.headers.get("User-Agent")}).encode())
        if self.path == "/moved":
            return self.reply(302, headers=[("Location", "/json")])
        if self.path == "/big":
            return self.reply(200, b"x" * 4096)
        if self.path == "/slow":
            threading.Event().wait(3)
            return self.reply(200, b"late")
        self.reply(404, b"nope")

    def do_PUT(self):
        n = int(self.headers.get("Content-Length") or 0)
        self.reply(201, json.dumps({"method": "PUT", "path": self.path, "body": self.rfile.read(n).decode()}).encode())

    def log_message(self, *a):
        pass


SCRIPT = r"""
import { httpRequest } from CLIENT;
const base = process.env.BASE;
const out = {};
const r = await httpRequest(`${base}/json`, { headers: { 'User-Agent': 'swarmbox-test' } });
out.get = { status: r.status, ok: r.ok, body: r.json() };
const p = await httpRequest(`${base}/json/new?https%3A%2F%2Fexample.com%2F`, { method: 'PUT', body: 'hi' });
out.put = { status: p.status, ok: p.ok, body: p.json() };
out.redirect = (await httpRequest(`${base}/moved`)).json().ok;
out.missing = (await httpRequest(`${base}/nope`)).ok;
const fails = async (url, opts) => { try { await httpRequest(url, opts); return 'answered'; } catch (e) { return `${e.name}: ${e.message}`; } };
out.big = await fails(`${base}/big`, { maxBytes: 1024 });
out.slow = await fails(`${base}/slow`, { timeoutMs: 100 });
out.file = await fails('file:///etc/passwd');
out.wasm = typeof WebAssembly;
console.log(JSON.stringify(out));
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class LiteMode(unittest.TestCase):
    def test_requests_work_without_webassembly(self):
        srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        srv.daemon_threads = True
        threading.Thread(target=srv.serve_forever, daemon=True).start()
        self.addCleanup(srv.server_close)
        self.addCleanup(srv.shutdown)
        script = SCRIPT.replace("CLIENT", json.dumps(os.path.join(ROOT, "container", "api", "http.mjs")))
        p = subprocess.run(["node", "--lite-mode", "--input-type=module", "-e", script], capture_output=True, text=True, timeout=30,
                           env={"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "BASE": "http://127.0.0.1:%d" % srv.server_port})
        self.assertEqual(p.returncode, 0, p.stderr)
        got = json.loads(p.stdout)
        self.assertEqual(got["wasm"], "undefined", "the flag the box runs the server with takes WebAssembly away")
        self.assertEqual(got["get"], {"status": 200, "ok": True, "body": {"ok": True, "ua": "swarmbox-test"}})
        self.assertEqual(got["put"], {"status": 201, "ok": True,
                                      "body": {"method": "PUT", "path": "/json/new?https%3A%2F%2Fexample.com%2F", "body": "hi"}})
        self.assertTrue(got["redirect"], "a GET follows a redirect, as fetch did")
        self.assertFalse(got["missing"])
        self.assertEqual(got["big"], "Error: the answer is too large")
        self.assertRegex(got["slow"], r"^TimeoutError: no answer from 127\.0\.0\.1:\d+ in 100 ms$")
        self.assertEqual(got["file"], "Error: cannot request file: addresses")


class NoFetchInTheServices(unittest.TestCase):
    def test_the_modules_of_the_services_do_not_call_fetch(self):
        call = re.compile(r"(?<![\w.$])fetch\s*\(")
        found = []
        for block in BLOCKS:
            for folder, _, names in os.walk(os.path.join(ROOT, "container", block)):
                for name in sorted(n for n in names if n.endswith(".mjs") and "node_modules" not in folder):
                    with open(os.path.join(folder, name), encoding="utf-8") as f:
                        found += ["%s:%d" % (name, n) for n, line in enumerate(f, 1) if call.search(line.split("//", 1)[0])]
        self.assertEqual(found, [], "the box runs its services under node --lite-mode, where fetch fails: use api/http.mjs")


if __name__ == "__main__":
    unittest.main(verbosity=2)
