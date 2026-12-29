#!/usr/bin/env python3
"""Previews: the Web Studio's proxy by name (preview-proxy.mjs, preview-routes.mjs, its wiring in server.mjs), and /api/open-url with a file
(what swarmbox-open <file> sends). What is shared, under which name and address, is the core's: tests/fast/test_core_previews.mjs.

Run: python3 tests/fast/test_previews.py

A Node harness serves a fake app (it echoes what it received, redirects, and answers a websocket upgrade) and the proxy, both on
127.0.0.1 at random ports; the routes, which the core would say, are a file of the test. Nothing here reaches a live box or the network.
"""
import http.client
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import unittest
import urllib.parse

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT, reserve_port, stage_herdr_web  # noqa: E402

WEB_DIR = os.path.join(ROOT, "container", "web", "herdr")
NODE_MODULES = [p for p in ("/usr/local/share/swarmbox/herdr-web/node_modules", os.path.join(WEB_DIR, "node_modules"))
                if os.path.isdir(os.path.join(p, "ws"))]

APP_AND_PROXY = r"""
import http from 'node:http';
import fs from 'node:fs';
const { createPreviewProxy } = await import(process.argv[2]);
const { createPreviewRoutes } = await import(process.argv[8]);
const read = async () => JSON.parse(fs.readFileSync(process.argv[3], 'utf8'));
const routes = createPreviewRoutes({ read });
const mode = process.argv[4];
const connectTimeoutMs = Number(process.argv[6]), headerTimeoutMs = Number(process.argv[7]);
const app = http.createServer((req, res) => {
  if (req.url === '/redir') { res.writeHead(302, { Location: `http://127.0.0.1:${app.address().port}/next?x=1` }); return res.end(); }
  if (req.url === '/late') { setTimeout(() => res.end('late'), 2 * connectTimeoutMs); return; }   // past the connect wait
  if (req.url === '/never') return;                                                                 // past the header wait
  if (req.url === '/sse') {                                                                         // quiet for 5 header waits
    res.writeHead(200, { 'Content-Type': 'text/event-stream' });
    res.write('data: one\n\n');
    setTimeout(() => res.end('data: two\n\n'), 5 * headerTimeoutMs);
    return;
  }
  if (req.url === '/csp') {
    res.writeHead(200, { 'Content-Security-Policy': "script-src 'self'" });
    return res.end('csp');
  }
  const body = JSON.stringify({ url: req.url, method: req.method, headers: req.headers });
  res.writeHead(200, { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(body) });
  res.end(body);
});
app.on('upgrade', (req, socket) => {
  socket.write('HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n\r\n');
  socket.write('host=' + req.headers.host + '\n');
  socket.on('data', (d) => socket.write('echo:' + d));
});
await new Promise((r) => app.listen(0, '127.0.0.1', r));
let front;
if (mode === 'gateway') {
  const { EventEmitter } = await import('node:events');
  class FakeHc extends EventEmitter { async start() {} close() {} listSnapshot() { return []; } async call() { return {}; } }
  const { createGateway } = await import(process.argv[5]);
  front = createGateway({ hc: new FakeHc(), core: { group: read, act: async () => ({}), sessions: async () => [], actOn: async () => ({}) } }).server;
} else {
  const proxy = createPreviewProxy({ routes, reservedPorts: [7681], connectTimeoutMs, headerTimeoutMs });
  front = http.createServer(async (req, res) => { await routes.read(); const m = await proxy.find(req); if (m) return proxy.handleRequest(req, res, m); res.end('STUDIO'); });
  front.on('upgrade', async (req, s, h) => { await routes.read(); const m = await proxy.find(req); if (m) return proxy.handleUpgrade(req, s, h, m); s.end('HTTP/1.1 418 Studio\r\n\r\n'); });
}
await new Promise((r) => front.listen(0, '127.0.0.1', r));
console.log(JSON.stringify({ app: app.address().port, front: front.address().port }));
"""


def dead_port(case):
    """A port nothing answers on for the whole test: held bound and never listened on (reserve_port), so no other test can take it."""
    port, hold = reserve_port()
    case.addCleanup(hold.close)
    return port


class Harness(unittest.TestCase):
    MODE = "proxy"
    # The proxy's waits in the harness (10 s and 60 s in the box): to connect, then for the headers. The app's /late answers after
    # 2 connect waits (200 ms), 10 times within this header wait.
    CONNECT_MS = 100
    HEADER_MS = 2000

    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-previews-")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.routes = {"ports": [], "domains": [], "hosts": [], "flat": []}
        self.tell()
        web = os.path.join(self.tmp, "web")
        stage_herdr_web(web)
        if self.MODE == "gateway":
            if not NODE_MODULES:
                self.skipTest("the web server's node_modules (ws) are not installed")
            os.symlink(NODE_MODULES[0], os.path.join(web, "node_modules"))
        script = os.path.join(web, "harness.mjs")
        with open(script, "w") as f:
            f.write(APP_AND_PROXY)
        env = dict(os.environ, XDG_STATE_HOME=os.path.join(self.tmp, "state"), HOME=self.tmp, SB_RUN_DIR=os.path.join(self.tmp, "run"),
                   SB_BUS_SOCKET=os.path.join(self.tmp, "run", "bus.sock"))
        self.proc = subprocess.Popen(["node", script, os.path.join(web, "preview-proxy.mjs"), os.path.join(self.tmp, "routes.json"), self.MODE,
                                      os.path.join(web, "server.mjs"), str(self.CONNECT_MS), str(self.HEADER_MS),
                                      os.path.join(web, "preview-routes.mjs")],
                                     stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, env=env, cwd=web)
        self.addCleanup(self._stop)
        ports = json.loads(self.proc.stdout.readline())
        self.app, self.front = ports["app"], ports["front"]

    def _stop(self):
        self.proc.kill()
        self.proc.wait(timeout=10)
        self.proc.stdout.close()

    def tell(self, **more):
        """What the core says from now on."""
        self.routes.update(more)
        self.routes["hosts"] = sorted(set(self.routes["hosts"] + self.routes["flat"]))
        path = os.path.join(self.tmp, "routes.json")
        with open(path + ".new", "w") as f:
            json.dump(self.routes, f)
        os.replace(path + ".new", path)

    def share(self, port, name=None):
        self.tell(ports=[p for p in self.routes["ports"] if p["port"] != port] + [{"port": port, "name": name}])

    def get(self, host, path="/", headers=None):
        c = http.client.HTTPConnection("127.0.0.1", self.front, timeout=10)
        self.addCleanup(c.close)
        c.request("GET", path, headers=dict({"Host": host}, **(headers or {})))
        r = c.getresponse()
        return r.status, {k.lower(): v for k, v in r.getheaders()}, r.read().decode()

    def frame_policies(self, host, path="/csp"):
        """The Content-Security-Policy and X-Frame-Options values of an answer, each header on its own."""
        c = http.client.HTTPConnection("127.0.0.1", self.front, timeout=10)
        self.addCleanup(c.close)
        c.request("GET", path, headers={"Host": host})
        r = c.getresponse()
        r.read()
        return [v for k, v in r.getheaders() if k.lower() in ("content-security-policy", "x-frame-options")]

    def upgrade(self, host, path="/ws"):
        s = socket.create_connection(("127.0.0.1", self.front), timeout=10)
        self.addCleanup(s.close)
        s.sendall(("GET %s HTTP/1.1\r\nHost: %s\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nOrigin: http://%s\r\n"
                   "Sec-WebSocket-Version: 13\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n\r\n" % (path, host, host)).encode())
        return s

    def read_until(self, s, marker):
        buf = b""
        while marker not in buf:
            chunk = s.recv(4096)
            if not chunk:
                break
            buf += chunk
        return buf.decode()


class TestProxy(Harness):
    def test_a_registered_port_is_proxied_with_the_app_seeing_its_own_loopback_name(self):
        self.share(self.app)
        host = "%d.localhost:%d" % (self.app, self.front)
        status, _, body = self.get(host, "/a?b=1", {"Origin": "http://" + host, "Cookie": "CF_Authorization=jwt; theme=dark",
                                                    "Cf-Access-Jwt-Assertion": "jwt"})
        self.assertEqual(status, 200, body)
        seen = json.loads(body)
        self.assertEqual(seen["url"], "/a?b=1")
        self.assertEqual(seen["headers"]["host"], "127.0.0.1:%d" % self.app)
        self.assertEqual(seen["headers"]["origin"], "http://127.0.0.1:%d" % self.app)
        self.assertEqual(seen["headers"]["x-forwarded-host"], host)
        self.assertEqual(seen["headers"]["cookie"], "theme=dark")     # the login of the box stays with the box
        self.assertNotIn("cf-access-jwt-assertion", seen["headers"])

    def test_a_preview_name_never_reaches_the_studio(self):
        status, _, body = self.get("%d.localhost" % self.app)
        self.assertEqual(status, 404)
        self.assertIn("swarmbox preview share %d" % self.app, body)
        self.assertNotIn("STUDIO", body)
        self.assertEqual(self.get("localhost:%d" % self.front)[2], "STUDIO")

    def test_an_ipv4_address_is_the_studio_not_a_port(self):
        self.share(127)
        self.assertEqual(self.get("127.0.0.1:%d" % self.front)[2], "STUDIO")

    def test_a_named_preview_answers_by_its_name_and_any_other_name_is_the_studio(self):
        self.share(self.app, "hello")
        status, _, body = self.get("hello.localhost:%d" % self.front, "/n")
        self.assertEqual((status, json.loads(body)["url"]), (200, "/n"))
        s = self.upgrade("hello.localhost")
        self.assertIn("host=127.0.0.1:%d" % self.app, self.read_until(s, b"host=127.0.0.1:%d\n" % self.app))
        self.assertEqual(self.get("web.localhost")[2], "STUDIO")
        self.assertEqual(self.get("hello.unknown.org")[2], "STUDIO", "a name of a domain that is not a preview one")

    def test_the_studio_s_own_host_is_never_a_preview(self):
        self.share(self.app, "hello")
        self.tell(domains=["example.org"])
        self.tell(domains=["example.org"], hosts=["hello.example.org"])
        self.assertEqual(self.get("hello.example.org")[2], "STUDIO")
        self.assertEqual(self.get("hello.localhost")[0], 200)

    def test_a_public_domain_is_served_only_once_it_is_added(self):
        self.share(self.app)
        status, _, body = self.get("%d.example.com" % self.app)
        self.assertEqual(status, 404)
        self.assertIn("swarmbox preview domain add example.com", body)
        self.tell(domains=["example.com"])
        self.assertEqual(self.get("%d.example.com" % self.app)[0], 200)

    def test_the_web_port_is_never_a_preview(self):
        status, _, _ = self.get("7681.localhost")
        self.assertEqual(status, 403)

    def test_only_the_studio_may_frame_a_preview_besides_itself_and_the_app_s_own_policy_stays(self):
        self.share(self.app, "hello")
        self.tell(domains=["example.org"])
        home = self.frame_policies("hello.localhost:7681")
        untold = self.frame_policies("hello.example.org")
        self.tell(domains=["example.org"], hosts=["web.example.org"])
        told = self.frame_policies("hello.example.org")
        self.assertEqual(home, ["script-src 'self'", "frame-ancestors 'self' http://localhost:7681 http://127.0.0.1:7681"])
        self.assertEqual(untold, ["script-src 'self'", "frame-ancestors 'self'"], "no Studio told: no other origin")
        self.assertEqual(told, ["script-src 'self'", "frame-ancestors 'self' https://web.example.org"])

    def test_a_refused_preview_page_may_be_framed_by_nothing_else(self):
        self.assertEqual(self.frame_policies("%d.localhost" % self.app, "/"), ["frame-ancestors 'self'", "SAMEORIGIN"])

    def test_the_box_answers_its_own_two_paths_of_a_preview_and_returns_only_to_its_studio(self):
        """A preview behind a login was a blank frame: the Studio asks /__swarmbox/frame, and signs in through /__swarmbox/return"""
        port = dead_port(self)   # the box answers, whatever the app does
        self.share(port, "hello")
        self.tell(domains=["example.org"], hosts=["web.example.org"])
        status, headers, body = self.get("hello.example.org", "/__swarmbox/frame")
        self.assertEqual(status, 200)
        self.assertIn("swarmbox:preview-frame", body)
        self.assertTrue(headers["content-security-policy"].endswith("frame-ancestors 'self' https://web.example.org"))
        self.assertNotIn("x-frame-options", headers)
        back = "/__swarmbox/return?studio="
        status, headers, _ = self.get("hello.example.org", back + "web.example.org")
        self.assertEqual((status, headers.get("location")), (302, "https://web.example.org/?preview=signed-in"))
        for other in ("evil.example", "web.example.org.evil.example", "web.example.org@evil.example", ""):
            status, headers, _ = self.get("hello.example.org", back + other)
            self.assertEqual((status, headers.get("location")), (404, None), other)
        self.assertEqual(self.get("9.example.org", "/__swarmbox/frame")[0], 404, "a port not shared has no path of the box")

    def test_a_redirect_to_the_loopback_stays_on_the_public_name(self):
        self.share(self.app)
        status, headers, _ = self.get("%d.localhost" % self.app, "/redir")
        self.assertEqual(status, 302)
        self.assertEqual(headers["location"], "/next?x=1")

    def test_a_shared_port_with_no_server_answers_502_at_once(self):
        port = dead_port(self)
        self.share(port)
        started = time.monotonic()
        status, _, body = self.get("%d.localhost" % port)
        self.assertEqual(status, 502)
        self.assertIn("127.0.0.1:%d" % port, body)
        self.assertLess(time.monotonic() - started, self.HEADER_MS / 1000, "a refused connection is told before the header wait ends")

    def test_the_page_of_a_shared_port_with_no_server_may_be_framed_by_the_studio_as_its_preview(self):
        """The proxy's own 502 page said frame-ancestors 'self' and SAMEORIGIN: in the Studio's panel and link sheet a preview whose
        server was down showed the browser's broken-frame page instead of the sentence that says to start it"""
        port = dead_port(self)
        self.share(port)
        self.assertEqual(self.frame_policies("%d.localhost:7681" % port, "/"),
                         ["frame-ancestors 'self' http://localhost:7681 http://127.0.0.1:7681"])

    def test_an_app_slower_than_the_connect_wait_still_answers(self):
        self.share(self.app)
        self.assertEqual(self.get("%d.localhost" % self.app, "/late")[::2], (200, "late"))

    def test_a_websocket_upgrade_is_piped_both_ways(self):
        self.share(self.app)
        s = self.upgrade("%d.localhost" % self.app)
        first = self.read_until(s, b"host=127.0.0.1:%d\n" % self.app)
        self.assertIn("101 Switching Protocols", first)
        s.sendall(b"ping")
        self.assertIn("echo:ping", self.read_until(s, b"echo:ping"))


class TestFlat(Harness):
    """Flat previews (<N>-<label>.<parent>, <name>-<label>.<parent>) for a Studio at <label>.<parent> that the core lists as flat,
    beside the nested ones (<N>.<domain>)."""

    def test_both_forms_answer_side_by_side_and_the_studio_host_stays_the_studio(self):
        self.share(self.app, "meu-site")
        self.tell(domains=["example.org"], hosts=["web.example.org"], flat=["mybox.example.org"])
        for host in ("%d-mybox.example.org" % self.app, "meu-site-mybox.example.org", "%d.example.org" % self.app,
                     "meu-site.example.org", "%d.localhost:7681" % self.app):
            status, _, body = self.get(host, "/p")
            self.assertEqual(status, 200, host)
            seen = json.loads(body)
            self.assertEqual((seen["url"], seen["headers"]["host"], seen["headers"]["x-forwarded-host"]),
                             ("/p", "127.0.0.1:%d" % self.app, host), host)
        self.assertEqual(self.get("mybox.example.org")[2], "STUDIO")
        self.assertEqual(self.get("web.example.org")[2], "STUDIO")

    def test_a_flat_preview_redirects_upgrades_and_may_be_framed_by_its_studio(self):
        self.share(self.app)
        self.tell(flat=["mybox.example.org"])
        host = "%d-mybox.example.org" % self.app
        status, headers, _ = self.get(host, "/redir")
        self.assertEqual((status, headers["location"]), (302, "/next?x=1"))
        s = self.upgrade(host)
        self.assertIn("101 Switching Protocols", self.read_until(s, b"host=127.0.0.1:%d\n" % self.app))
        self.assertEqual(self.frame_policies(host), ["script-src 'self'", "frame-ancestors 'self' https://mybox.example.org"])

    def test_with_flat_off_nothing_changes(self):
        self.share(self.app, "hello")
        self.tell(domains=["example.org"], hosts=["mybox.example.org"])
        self.assertEqual(self.get("%d-mybox.example.org" % self.app)[2], "STUDIO")
        self.assertEqual(self.get("hello-mybox.example.org")[2], "STUDIO")
        self.assertEqual(self.get("hello.example.org")[0], 200)

    def test_a_port_is_1_to_65535_with_no_leading_zero_and_unregistered_ones_are_refused(self):
        self.share(self.app)
        self.tell(flat=["mybox.example.org"])
        self.assertEqual(self.get("%d-mybox.example.org" % self.app)[0], 200)
        for part in ("0", "0%d" % self.app, "65536", "123456"):
            status, _, body = self.get("%s-mybox.example.org" % part)
            self.assertEqual(status, 404, part)
            self.assertNotIn("STUDIO", body, part)
        status, _, body = self.get("65535-mybox.example.org")
        self.assertEqual(status, 404)
        self.assertIn("swarmbox preview share 65535", body)
        self.assertEqual(self.get("7681-mybox.example.org")[0], 403, "the web port is never a preview")
        s = self.upgrade("65535-mybox.example.org")
        self.assertIn("404", self.read_until(s, b"\r\n\r\n"))

    def test_a_name_may_hold_hyphens_and_an_unknown_name_is_refused(self):
        self.share(self.app, "my-app-2")
        self.tell(flat=["mybox.example.org"])
        self.assertEqual(self.get("my-app-2-mybox.example.org")[0], 200)
        status, _, body = self.get("nope-mybox.example.org")
        self.assertEqual(status, 404)
        self.assertIn("--name nope", body)
        self.assertNotIn("STUDIO", body)

    def test_look_alike_hosts_are_not_previews(self):
        self.share(self.app, "hello")
        self.tell(flat=["mybox.example.org"])
        for host in ("%d-mybox.example.org.evil.com" % self.app, "%d-myboxx.example.org" % self.app,
                     "%d-xmybox.example.org" % self.app, "%d-mybox.evil.example.org" % self.app, "hello-mybox.example.com",
                     "%d.mybox.example.org" % self.app, "-mybox.example.org", "mybox.example.org"):
            status, _, body = self.get(host)
            self.assertFalse(status == 200 and body.startswith("{"), host)
        self.assertEqual(self.get("%d-mybox.example.org" % self.app, headers={"X-Forwarded-Host": "mybox.example.org"})[0], 200)
        self.assertEqual(self.get("mybox.example.org", headers={"X-Forwarded-Host": "%d-mybox.example.org" % self.app})[2],
                         "STUDIO", "X-Forwarded-Host is never read")

    def test_the_longest_flat_label_wins(self):
        self.share(self.app)
        self.tell(flat=["box.example.org", "my-box.example.org"])
        status, _, body = self.get("%d-my-box.example.org" % self.app)
        self.assertEqual(status, 200)
        self.assertIn("https://my-box.example.org", self.frame_policies("%d-my-box.example.org" % self.app)[1])


class TestQuietApps(Harness):
    """The header wait itself, short here so that waiting it out costs little: an app that never answers is cut at it, an event stream
    whose headers came is not, though it stays quiet for 5 of those waits."""
    HEADER_MS = 200

    def test_a_quiet_event_stream_is_not_cut(self):
        self.share(self.app)
        status, headers, body = self.get("%d.localhost" % self.app, "/sse")
        self.assertEqual((status, headers["content-type"]), (200, "text/event-stream"))
        self.assertEqual(body, "data: one\n\ndata: two\n\n")

    def test_an_app_that_never_answers_is_said_to_be_slow_not_absent(self):
        self.share(self.app)
        status, _, body = self.get("%d.localhost" % self.app, "/never")
        self.assertEqual(status, 504)
        self.assertIn("too slowly", body)
        self.assertNotIn("Nothing answers", body)


class TestGatewayWiring(Harness):
    MODE = "gateway"

    def test_server_mjs_sends_a_preview_name_to_the_app_and_the_rest_to_the_studio(self):
        self.share(self.app)
        status, _, body = self.get("%d.localhost" % self.app, "/x")
        self.assertEqual((status, json.loads(body)["url"]), (200, "/x"))
        status, _, body = self.get("127.0.0.1:%d" % self.front, "/api/health")
        self.assertEqual(status, 200, body)
        s = self.upgrade("%d.localhost" % self.app)
        self.assertIn("101 Switching Protocols", self.read_until(s, b"\r\n\r\n"))

    def test_a_flat_preview_never_reaches_the_studio_s_api(self):
        self.share(self.app)
        self.tell(flat=["mybox.example.org"])
        status, _, body = self.get("%d-mybox.example.org" % self.app, "/api/health")
        self.assertEqual((status, json.loads(body)["url"]), (200, "/api/health"), "the app's own /api, not the Studio's")
        status, _, body = self.get("nope-mybox.example.org", "/api/health")
        self.assertEqual(status, 404)
        self.assertEqual(self.get("mybox.example.org", "/api/health")[0], 200)

    def test_every_answer_of_the_studio_may_be_framed_by_the_studio_only(self):
        # Whatever route answers (a page, the API, an asset, nothing at all): the web server owns the policy.
        with open(os.path.join(self.tmp, "notes.txt"), "w") as f:
            f.write("notes")
        download = "/api/files/raw/" + "/".join(urllib.parse.quote(p) for p in self.tmp.strip("/").split("/")) + "/notes.txt?download=1"
        for path in ("/", "/previews", "/usage", "/api/health", "/app.css", "/no/such/path",
                     "/api/no-such-route", download):
            got = self.frame_policies("127.0.0.1:%d" % self.front, path)
            self.assertIn("SAMEORIGIN", got, path)
            ancestors = [v.split("frame-ancestors", 1)[1].split(";")[0].strip() for v in got if "frame-ancestors" in v]
            self.assertEqual(ancestors, ["'self'"], (path, got))

    def test_open_url_takes_the_path_of_an_existing_file_only(self):
        doc = os.path.join(self.tmp, "notes.md")
        open(doc, "w").close()
        for path, status in ((doc, 200), (doc + ".missing", 400), ("notes.md", 400)):
            c = http.client.HTTPConnection("127.0.0.1", self.front, timeout=10)
            self.addCleanup(c.close)
            c.request("POST", "/api/open-url", body=json.dumps({"path": path}), headers={"Content-Type": "application/json"})
            r = c.getresponse()
            r.read()
            self.assertEqual(r.status, status, path)


if __name__ == "__main__":
    unittest.main(verbosity=2)
