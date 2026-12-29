"""`swarmbox-web`, the command the web supervisor of `serve` runs: `run` execs the herdr Web Studio on its socket through the backend with a UTF-8
locale, `restart` signals the supervisor whose PID is in the run folder and refuses anything else. The port is the gateway's (test_gateway_door.mjs).
And the Studio's HTTP surface: the not-found answer (a page for a browser, JSON or text for a program) and the headers of every answer.

Real programs: container/scripts/swarmbox-web.sh and the real herdr backend over a fake hc and a fake web server (the world of
test_voice_web.Base); the real HTTP handler (container/web/herdr/*.mjs, copied to a scratch folder with the real public/) served by
node on 127.0.0.1 at a random port. Run with: python3 -W error tests/fast/test_web_server.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import test_voice_web as vw  # noqa: E402  (only its helpers: its test classes are not imported by name)
from helpers import ROOT, stage_herdr_web  # noqa: E402

# Starts the real handler, makes each request of the JSON list on stdin ({path, headers}), prints [{status, headers, body}] as JSON.
HARNESS = r"""
import http from 'node:http';
import { createHttpHandler } from './http-routes.mjs';
const server = http.createServer(createHttpHandler({}));
await new Promise((ok) => server.listen(0, '127.0.0.1', ok));
const { port } = server.address();
const asks = JSON.parse(await new Response(process.stdin).text());
const out = [];
for (const a of asks) {
  const r = await fetch(`http://127.0.0.1:${port}${a.path}`, { headers: a.headers || {} });
  out.push({ status: r.status, headers: Object.fromEntries(r.headers), body: await r.text() });
}
server.close();
console.log(JSON.stringify(out));
"""


def put(path, text):
    with open(path, "w") as f:
        f.write(text)


class Run(vw.Base):
    def test_the_server_always_gets_a_utf8_locale_so_an_accent_typed_alone_is_not_dropped(self):
        vw.write_exec(self.server, '#!/bin/sh\nprintf "%s\\n" "$LANG" > "$FAKE_DIR/server.lang"\n')
        r = self.web("run", LANG="C", LC_ALL="")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(vw.read(os.path.join(self.tmp, "server.lang")).strip(), "C.UTF-8")

    def test_the_server_listens_on_its_socket_and_on_no_port(self):
        self.assertEqual(self.web("run").returncode, 0)
        self.assertEqual(self.server_argv(), ["--socket", os.path.join(self.run_dir, "studio", "studio.sock")])

    def test_a_herdr_core_that_does_not_answer_is_a_failure_and_no_server_starts(self):
        vw.write_exec(os.path.join(self.fake, "hc"), "#!/bin/sh\nexit 1\n")
        r = self.web("run", SWARMBOX_TEST_HC_WAIT_SLEEP="0.01")
        self.assertEqual(r.returncode, 1, r.stderr)
        self.assertIn("herdr-core server is not answering", r.stderr)
        self.assertFalse(os.path.exists(os.path.join(self.tmp, "server.argv")))

    def test_usage(self):
        for args in ([], ["render"], ["run", "x"]):
            r = subprocess.run(["bash", vw.WEB] + args, env=self.env(), capture_output=True, text=True, timeout=30)
            self.assertEqual(r.returncode, 2, args)


class Restart(vw.Base):
    def start_listener(self):
        """A process of this test that records USR1; the only PID this test ever signals."""
        marker = os.path.join(self.tmp, "usr1")
        p = subprocess.Popen(["bash", "-c", 'trap "echo got >> %s" USR1; echo ready; while :; do sleep 0.05; done' % marker],
                             stdout=subprocess.PIPE, text=True)
        self.addCleanup(lambda: (p.kill(), p.wait(), p.stdout.close()))
        p.stdout.readline()
        return p, marker

    def test_restart_sends_usr1_to_the_pid_in_the_file(self):
        p, marker = self.start_listener()
        put(os.path.join(self.run_dir, "web-supervisor.pid"), "%d\n" % p.pid)
        r = self.web("restart")
        self.assertEqual(r.returncode, 0, r.stderr)
        end = time.time() + 5
        while time.time() < end and not os.path.exists(marker):
            time.sleep(0.05)
        self.assertEqual(vw.read(marker).split(), ["got"])
        self.assertIsNone(p.poll())

    def test_a_stale_garbage_or_unsafe_pid_is_refused_and_nothing_is_signalled(self):
        dead = subprocess.Popen(["true"])
        dead.wait()
        r = self.web("restart")   # no pid file at all: the supervisor is not running
        self.assertEqual(r.returncode, 1, r.stderr)
        self.assertIn("no web terminal supervisor is running", r.stderr)
        for content in ("%d\n" % dead.pid, "abc\n", "", "0\n", "1\n", "-1\n", "12 34\n"):
            with self.subTest(content=content):
                put(os.path.join(self.run_dir, "web-supervisor.pid"), content)
                r = self.web("restart")
                self.assertEqual(r.returncode, 1, r.stderr)
                self.assertTrue(r.stderr)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class HttpSurface(unittest.TestCase):
    def setUp(self):
        self.web = tempfile.mkdtemp(prefix="swarmbox-test-httpsurface.")
        self.addCleanup(shutil.rmtree, self.web, True)
        stage_herdr_web(self.web, shared=False)
        os.symlink(os.path.join(ROOT, "container", "web", "herdr", "public"), os.path.join(self.web, "public"))
        put(os.path.join(self.web, "run.mjs"), HARNESS)

    def ask(self, *asks):
        env = dict(os.environ, HOME=self.web, XDG_CONFIG_HOME=os.path.join(self.web, "config"))
        p = subprocess.run(["node", "run.mjs"], cwd=self.web, input=json.dumps(list(asks)), capture_output=True, text=True,
                           env=env, timeout=30)
        self.assertEqual(p.returncode, 0, p.stderr)
        return json.loads(p.stdout)

    def test_a_browser_gets_a_page_with_the_path_escaped_and_a_way_back(self):
        en, pt = self.ask({"path": "/<script>alert(1)</script>", "headers": {"Accept": "text/html,*/*;q=0.8"}},
                          {"path": "/usage/zzz", "headers": {"Accept": "text/html", "Accept-Language": "pt-BR,pt;q=0.9"}})
        self.assertEqual(en["status"], 404)
        self.assertEqual(en["headers"]["content-type"], "text/html; charset=utf-8")
        self.assertIn("default-src 'none'", en["headers"]["content-security-policy"])
        self.assertNotIn("<script>", en["body"])
        self.assertIn("<code>/&lt;script&gt;alert(1)&lt;/script&gt;</code>", en["body"])
        self.assertIn('<a href="/">Back to the Web Studio</a>', en["body"])
        self.assertIn('<a href="/">Voltar ao Web Studio</a>', pt["body"])

    def test_a_program_gets_json_under_api_and_text_elsewhere(self):
        api, plain = self.ask({"path": "/api/no-such-route", "headers": {"Accept": "text/html"}}, {"path": "/nope"})
        self.assertEqual((api["status"], json.loads(api["body"])["error"]), (404, "not_found"))
        self.assertEqual(api["headers"]["content-type"], "application/json; charset=utf-8")
        self.assertEqual((plain["status"], plain["headers"]["content-type"], plain["body"]), (404, "text/plain; charset=utf-8", "Not found"))

    def test_pages_assets_and_the_api_carry_the_hardening_headers(self):
        for r in self.ask({"path": "/"}, {"path": "/app.css"}, {"path": "/api/no-such-route"}, {"path": "/nope"}):
            h = r["headers"]
            self.assertEqual(h["referrer-policy"], "same-origin")
            self.assertEqual(h["cross-origin-opener-policy"], "same-origin")
            self.assertEqual(h["x-content-type-options"], "nosniff")
            features = dict(f.strip().split("=", 1) for f in h["permissions-policy"].split(","))
            self.assertEqual(features.pop("microphone"), "(self)")
            self.assertEqual(set(features.values()), {"()"})
            self.assertIn("camera", features)
            self.assertNotIn("clipboard-write", features, "the Previews iframe's allow= delegates the clipboard")


if __name__ == "__main__":
    unittest.main()
