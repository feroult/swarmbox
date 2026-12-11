#!/usr/bin/env python3
"""The previews gallery of the Web Studio (previews-gallery.mjs): /api/previews and the /previews page.

Run: python3 tests/fast/test_previews_gallery.py

A Node harness runs two fake apps on 127.0.0.1 at random ports, from a folder that looks like a repository (a .git with a HEAD),
and lists them with the gallery on a temporary registry; the owner of a port is found in the real /proc of the harness.
Nothing here reaches a live box or the network.
"""
import http.client
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT, stage_herdr_web  # noqa: E402

WEB_DIR = os.path.join(ROOT, "container", "web", "herdr")
NODE_MODULES = [p for p in ("/usr/local/share/swarmbox/herdr-web/node_modules", os.path.join(WEB_DIR, "node_modules"))
                if os.path.isdir(os.path.join(p, "ws"))]

HARNESS = r"""
import http from 'node:http';
import fs from 'node:fs';
const [web, registry, mode] = process.argv.slice(2);
const page = (title) => http.createServer((req, res) => {
  res.writeHead(200, { 'Content-Type': 'text/html' });
  res.end(`<!doctype html><html><head><title>${title}</title></head><body>hi</body></html>`);
});
const shared = page('My &amp; App'), other = page('Other');
await new Promise((r) => shared.listen(0, '127.0.0.1', r));
await new Promise((r) => other.listen(0, '127.0.0.1', r));
const ports = { shared: shared.address().port, other: other.address().port };
fs.mkdirSync(registry.replace(/\/[^/]*$/, ''), { recursive: true });
fs.writeFileSync(registry, JSON.stringify({ domains: ['example.com'],
  ports: { [ports.shared]: { name: 'hello', added: 1 }, 1: { added: 2 } } }));
if (mode === 'list') {
  const { createPreviewsGallery } = await import(`${web}/previews-gallery.mjs`);
  const out = await createPreviewsGallery({ registryFile: registry }).list({ webPort: 7681 });
  // process.exit right after a write to a pipe drops what the pipe has not taken yet (a list longer than 8 KB, on a busy box).
  await new Promise((r) => process.stdout.write(JSON.stringify({ ports, out }) + '\n', r));
  process.exit(0);
}
const { EventEmitter } = await import('node:events');
class FakeHc extends EventEmitter { async start() {} close() {} listSnapshot() { return []; } async call() { return {}; } }
const { createGateway } = await import(`${web}/server.mjs`);
const front = createGateway({ hc: new FakeHc(), previewRegistry: registry }).server;
await new Promise((r) => front.listen(0, '127.0.0.1', r));
console.log(JSON.stringify({ ports, front: front.address().port }));
"""

PROC_TCP = """  sl  local_address rem_address   st tx_queue rx_queue tr tm->when retrnsmt   uid  timeout inode
   0: 0100007F:0BD6 00000000:0000 0A 00000000:00000000 00:00000000 00000000  1000        0 111 1 0
   1: 00000000:1F90 00000000:0000 0A 00000000:00000000 00:00000000 00000000  1000        0 222 1 0
   2: 0A00000F:0050 00000000:0000 0A 00000000:00000000 00:00000000 00000000  1000        0 333 1 0
   3: 0100007F:0BD6 0100007F:9C40 01 00000000:00000000 00:00000000 00000000  1000        0 444 1 0
"""


class Harness(unittest.TestCase):
    def setUp(self):
        if not os.path.isdir("/proc/self/fd"):
            self.skipTest("needs /proc (Linux)")
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-gallery-")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.web = os.path.join(self.tmp, "web")
        stage_herdr_web(self.web)
        self.registry = os.path.join(self.tmp, "state", "swarmbox", "previews.json")
        # The apps run in a repository on a branch: .git/HEAD is all resolveGitRepoInfo reads.
        self.repo = os.path.join(self.tmp, "myrepo")
        os.makedirs(os.path.join(self.repo, ".git"))
        with open(os.path.join(self.repo, ".git", "HEAD"), "w") as f:
            f.write("ref: refs/heads/feature-x\n")
        with open(os.path.join(self.web, "harness.mjs"), "w") as f:
            f.write(HARNESS)

    def start(self, mode):
        env = dict(os.environ, HOME=self.tmp, XDG_STATE_HOME=os.path.join(self.tmp, "state"),
                   SWARMBOX_TEST_PREVIEW_BIN=os.path.join(ROOT, "container", "scripts", "swarmbox-preview.py"))
        env.pop("SWARMBOX_TEST_SUITE", None)   # the fake apps stand for a user's dev servers, not for the suite's stubs
        proc = subprocess.Popen(["node", os.path.join(self.web, "harness.mjs"), self.web, self.registry, mode],
                                stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, env=env, cwd=self.repo)

        def stop():
            proc.kill()
            proc.wait(timeout=10)
            proc.stdout.close()
        self.addCleanup(stop)
        return json.loads(proc.stdout.readline())


class TestGalleryList(Harness):
    def test_shared_and_detected_ports_with_health_title_and_repository(self):
        data = self.start("list")
        ports, out = data["ports"], data["out"]
        by_port = {p["port"]: p for p in out["previews"]}
        s = by_port[ports["shared"]]
        self.assertEqual((s["shared"], s["name"], s["status"], s["http_status"], s["title"]), (True, "hello", "up", 200, "My & App"))
        self.assertEqual((s["repo"]["name"], s["repo"]["branch"]), ("myrepo", "feature-x"))
        self.assertEqual(s["urls"]["public"], ["https://hello.example.com/", "https://%d.example.com/" % ports["shared"]])
        self.assertEqual(s["urls"]["local"][0], "http://hello.localhost:7681/")
        o = by_port[ports["other"]]
        self.assertEqual((o["shared"], o["status"], o["title"], o["urls"]["local"]), (False, "up", "Other", []))
        # A shared port nothing listens on is down, and has no owner.
        self.assertEqual((by_port[1]["status"], by_port[1]["repo"]), ("down", None))

    def test_flat_previews_are_listed_as_the_public_addresses_and_the_local_one_stays(self):
        os.makedirs(os.path.dirname(self.registry))
        with open(os.path.join(os.path.dirname(self.registry), "previews-host.json"), "w") as f:
            json.dump({"flat": ["mybox.swarmbox.app"]}, f)
        data = self.start("list")
        s = {p["port"]: p for p in data["out"]["previews"]}[data["ports"]["shared"]]
        self.assertEqual(s["urls"]["public"], ["https://hello-mybox.swarmbox.app/", "https://%d-mybox.swarmbox.app/" % data["ports"]["shared"],
                                               "https://hello.example.com/", "https://%d.example.com/" % data["ports"]["shared"]])
        self.assertEqual(s["urls"]["local"], ["http://hello.localhost:7681/", "http://%d.localhost:7681/" % data["ports"]["shared"]])


class TestProcParsing(unittest.TestCase):
    def test_only_listening_sockets_on_the_loopback_or_every_address(self):
        tmp = tempfile.mkdtemp(prefix="swarmbox-test-gallery-proc-")
        self.addCleanup(shutil.rmtree, tmp, True)
        os.makedirs(os.path.join(tmp, "net"))
        with open(os.path.join(tmp, "net", "tcp"), "w") as f:
            f.write(PROC_TCP)
        web = os.path.join(tmp, "web")
        stage_herdr_web(web)
        script = ("const m = await import(process.argv[1] + '/previews-gallery.mjs');"
                  "console.log(JSON.stringify([...m.listeningSockets(process.argv[2])]));")
        r = subprocess.run(["node", "--input-type=module", "-e", script, web, tmp], capture_output=True, text=True, timeout=20)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(json.loads(r.stdout), [["111", 3030], ["222", 8080]])


class TestAgentAndBoxServersAreNotDetected(unittest.TestCase):
    """A fake /proc where agents and box services listen in a repository: only the user's dev servers, and every shared port,
    are listed."""

    # pid: (argv, exe, ppid, port)
    PROCS = {
        100: (["/home/agent/.local/bin/agy", "--dangerously-skip-permissions"], "/home/agent/.local/bin/agy", 1, 4001),
        200: (["node", "/repo/node_modules/.bin/vite"], "/usr/bin/node", 100, 4002),          # a dev server the agent started
        300: (["/opt/agy/language_server_linux_x64", "--port"], "/opt/agy/language_server_linux_x64", 100, 4003),
        400: (["/usr/bin/python3", "-B", "-m", "swarmbox_sysop", "serve"], "/usr/bin/python3", 1, 4004),
        500: (["/home/agent/.local/bin/claude", "-p"], "/home/agent/.local/bin/claude", 1, 4005),  # shared by hand
        600: (["/usr/bin/python3", "tests/support/runner.py", "fast"], "/usr/bin/python3", 1, 4006),  # a stub of the test suite
    }
    ENVIRON = {600: ["PATH=/usr/bin", "SWARMBOX_TEST_SUITE=1"], 200: ["PATH=/usr/bin", "SWARMBOX_TEST_SUITE=0"]}

    def test_agent_and_box_servers_are_hidden_unless_shared_and_an_agents_dev_server_stays(self):
        tmp = tempfile.mkdtemp(prefix="swarmbox-test-gallery-agents-")
        self.addCleanup(shutil.rmtree, tmp, True)
        proc, repo = os.path.join(tmp, "proc"), os.path.join(tmp, "repo")
        os.makedirs(os.path.join(repo, ".git"))
        with open(os.path.join(repo, ".git", "HEAD"), "w") as f:
            f.write("ref: refs/heads/main\n")
        os.makedirs(os.path.join(proc, "net"))
        lines = [PROC_TCP.splitlines()[0]]
        for pid, (argv, exe, ppid, port) in self.PROCS.items():
            lines.append("   0: 0100007F:%04X 00000000:0000 0A 00000000:00000000 00:00000000 00000000  1000        0 %d 1 0"
                         % (port, pid * 10))
            d = os.path.join(proc, str(pid))
            os.makedirs(os.path.join(d, "fd"))
            os.symlink("socket:[%d]" % (pid * 10), os.path.join(d, "fd", "3"))
            os.symlink(repo, os.path.join(d, "cwd"))
            os.symlink(exe, os.path.join(d, "exe"))
            with open(os.path.join(d, "cmdline"), "w") as f:
                f.write("\0".join(argv) + "\0")
            with open(os.path.join(d, "stat"), "w") as f:
                f.write("%d (a) b) S %d 0 0\n" % (pid, ppid))
            if pid in self.ENVIRON:
                with open(os.path.join(d, "environ"), "w") as f:
                    f.write("\0".join(self.ENVIRON[pid]) + "\0")
        with open(os.path.join(proc, "net", "tcp"), "w") as f:
            f.write("\n".join(lines) + "\n")
        registry = os.path.join(tmp, "previews.json")
        with open(registry, "w") as f:
            json.dump({"domains": [], "ports": {"4005": {"name": "mine", "added": 1}}}, f)
        web = os.path.join(tmp, "web")
        stage_herdr_web(web)
        script = ("const m = await import(process.argv[1] + '/previews-gallery.mjs');"
                  "const g = m.createPreviewsGallery({procRoot: process.argv[2], registryFile: process.argv[3],"
                  " probe: async () => ({status: 'up', http_status: 404, title: ''})});"
                  "const out = await g.list({webPort: 7681});"
                  "console.log(JSON.stringify(out.previews.map((p) => [p.port, p.shared])));")
        env = dict(os.environ, HOME=tmp, SWARMBOX_TEST_IMAGE_ADDONS=os.path.join(ROOT, "container", "addons"),
                   SWARMBOX_TEST_USER_ADDONS=os.path.join(tmp, "no-user-addons"))
        r = subprocess.run(["node", "--input-type=module", "-e", script, web, proc, registry],
                           capture_output=True, text=True, timeout=20, env=env)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(json.loads(r.stdout), [[4002, False], [4005, True]],
                         "agy, its language server, the Sysop and the test suite's stub are hidden; vite and the shared port stay")


class TestGatewayRoutes(Harness):
    def setUp(self):
        super().setUp()
        if not NODE_MODULES:
            self.skipTest("the web server's node_modules (ws) are not installed")
        os.symlink(NODE_MODULES[0], os.path.join(self.web, "node_modules"))
        shutil.copytree(os.path.join(WEB_DIR, "public"), os.path.join(self.web, "public"), dirs_exist_ok=True)

    def get(self, port, path):
        c = http.client.HTTPConnection("127.0.0.1", port, timeout=10)
        self.addCleanup(c.close)
        c.request("GET", path)
        r = c.getresponse()
        return r.status, r.getheader("Content-Type", ""), r.read().decode()

    def test_the_studio_serves_the_page_and_the_list(self):
        data = self.start("gateway")
        status, ctype, body = self.get(data["front"], "/api/previews")
        self.assertEqual((status, "json" in ctype), (200, True), body)
        listed = json.loads(body)
        self.assertEqual(listed["web_port"], data["front"], "the local address keeps the port the page was reached at")
        self.assertIn(data["ports"]["shared"], [p["port"] for p in listed["previews"] if p["shared"]])
        status, ctype, body = self.get(data["front"], "/previews")
        self.assertEqual((status, "html" in ctype), (200, True))
        self.assertIn("/previews.js", body)

    def test_the_list_says_whether_the_studio_at_this_address_may_show_a_preview_in_its_panel(self):
        data = self.start("gateway")

        def in_panel(host):
            c = http.client.HTTPConnection("127.0.0.1", data["front"], timeout=10)
            self.addCleanup(c.close)
            c.request("GET", "/api/previews", headers={"Host": host})
            return json.loads(c.getresponse().read())["in_panel"]
        home, untold = in_panel("127.0.0.1:%d" % data["front"]), in_panel("web.example.com")
        with open(os.path.join(os.path.dirname(self.registry), "previews-host.json"), "w") as f:
            json.dump({"domains": ["example.com"], "studio": ["web.example.com"]}, f)
        self.assertEqual((home, untold, in_panel("web.example.com"), in_panel("other.example.com")), (True, False, True, False))
        with open(os.path.join(os.path.dirname(self.registry), "previews-host.json"), "w") as f:
            json.dump({"flat": ["mybox.swarmbox.app"]}, f)
        self.assertEqual((in_panel("mybox.swarmbox.app"), in_panel("mybox.swarmbox.app.evil.com")), (True, False))

    def test_the_studio_stops_sharing_one_port_or_every_port_that_is_down_and_never_for_another_site(self):
        data = self.start("gateway")
        dead = socket.socket()
        dead.bind(("127.0.0.1", 0))
        down = dead.getsockname()[1]
        dead.close()
        with open(self.registry) as f:
            reg = json.load(f)
        reg["ports"][str(down)] = {"added": 3}
        with open(self.registry, "w") as f:
            json.dump(reg, f)

        def call(method, path, origin=None):
            c = http.client.HTTPConnection("127.0.0.1", data["front"], timeout=20)
            self.addCleanup(c.close)
            host = "127.0.0.1:%d" % data["front"]
            c.request(method, path, headers={"Host": host, "Origin": origin or "http://" + host})
            r = c.getresponse()
            return r.status, json.loads(r.read() or b"{}")

        def shared():
            with open(self.registry) as f:
                return sorted(int(k) for k in json.load(f)["ports"])
        self.assertEqual(call("POST", "/api/previews/prune", origin="https://evil.example")[0], 403)
        self.assertEqual(call("DELETE", "/api/previews/%d" % data["ports"]["shared"], origin="https://evil.example")[0], 403)
        self.assertEqual(call("POST", "/api/previews/prune"), (200, {"ok": True, "removed": sorted([1, down])}))
        self.assertEqual(shared(), [data["ports"]["shared"]], "the one that answers stays")
        self.assertEqual(call("DELETE", "/api/previews/%d" % data["ports"]["shared"]),
                         (200, {"ok": True, "removed": [data["ports"]["shared"]]}))
        self.assertEqual(shared(), [])
        self.assertEqual(call("DELETE", "/api/previews/70000")[0], 400)

    def test_the_studio_shares_a_detected_server_and_refuses_the_web_port_and_another_site(self):
        data = self.start("gateway")
        host = "127.0.0.1:%d" % data["front"]

        def post(path, origin):
            c = http.client.HTTPConnection("127.0.0.1", data["front"], timeout=20)
            self.addCleanup(c.close)
            c.request("POST", path, headers={"Host": host, "Origin": origin})
            r = c.getresponse()
            return r.status, json.loads(r.read() or b"{}")
        other = data["ports"]["other"]
        self.assertEqual(post("/api/previews/%d" % other, "https://evil.example")[0], 403)
        status, got = post("/api/previews/%d" % other, "http://" + host)
        self.assertEqual((status, got["ok"], got["shared"]), (200, True, other))
        self.assertIn("http://%d.localhost:7681/" % other, got["urls"])
        status, got = post("/api/previews/7681", "http://" + host)
        self.assertEqual((status, "web port" in got["message"]), (400, True))
        c = http.client.HTTPConnection("127.0.0.1", data["front"], timeout=20)
        self.addCleanup(c.close)
        c.request("GET", "/api/previews", headers={"Host": host})
        listed = {p["port"]: p["shared"] for p in json.loads(c.getresponse().read())["previews"]}
        self.assertTrue(listed[other], "it is in Shared now")


if __name__ == "__main__":
    unittest.main()
