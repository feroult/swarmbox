"""swarmbox-browser (container/scripts/swarmbox-browser.py): the shared headless Chromium, started at its first use and stopped when idle.
REAL processes: the supervisor and, as Chromium, a small python HTTP server that answers /json/version and /json/list on the port of
--remote-debugging-port. Everything runs in mktemp folders (XDG_CONFIG_HOME, the run folder) on a random port of 127.0.0.1.
Run with: python3 tests/fast/test_browser.py
"""
import json
import os
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import threading
import time
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

CLI = os.path.join(ROOT, "container", "scripts", "swarmbox-browser.py")

# a stand-in for Chromium: serves the DevTools discovery endpoints, records each start, ends on SIGTERM
FAKE = r"""
import http.server, json, os, sys
port = int([a for a in sys.argv if a.startswith("--remote-debugging-port=")][0].split("=")[1])
with open(os.environ["STARTS"], "a") as f:
    f.write(" ".join(sys.argv[1:]) + "\n")
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        body = {"/json/version": {"Browser": "Fake/1"}, "/json/list": [{"type": "page", "title": "t", "url": "about:blank"}]}.get(self.path)
        self.send_response(200 if body is not None else 404)
        self.end_headers()
        self.wfile.write(json.dumps(body).encode())
    def log_message(self, *a):
        pass
http.server.ThreadingHTTPServer(("127.0.0.1", port), H).serve_forever()
"""


def free_port():
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    p = s.getsockname()[1]
    s.close()
    return p


def wait_for(fn, seconds=10.0):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        v = fn()
        if v:
            return v
        time.sleep(0.02)
    return fn()


class Browser(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp(prefix="swarmbox-test-browser-")
        self.addCleanup(shutil.rmtree, self.dir, True)
        self.port = free_port()
        self.starts = os.path.join(self.dir, "starts")
        self.fake = os.path.join(self.dir, "chromium")
        with open(self.fake, "w") as f:
            f.write("#!%s\n%s" % (sys.executable, FAKE))
        os.chmod(self.fake, 0o755)
        self.run_dir = os.path.join(self.dir, "run", "browser")
        self.configure(mode="shared", idleMinutes=10, port=self.port)
        self.addCleanup(self.cleanup)

    def configure(self, **cfg):
        os.makedirs(os.path.join(self.dir, "cfg", "swarmbox"), exist_ok=True)
        with open(os.path.join(self.dir, "cfg", "swarmbox", "browser.json"), "w") as f:
            json.dump(cfg, f)

    def env(self, **extra):
        e = {"PATH": os.environ["PATH"], "HOME": self.dir, "XDG_CONFIG_HOME": os.path.join(self.dir, "cfg"),
             "SWARMBOX_TEST_RUN_DIR": os.path.join(self.dir, "run"), "SWARMBOX_TEST_CHROMIUM": self.fake,
             "SWARMBOX_TEST_BROWSER_POLL": "0.1", "STARTS": self.starts, "LANG": "C.UTF-8"}
        e.update(extra)
        return e

    def cli(self, *args, **extra):
        return subprocess.run([sys.executable, "-S", CLI, *args], env=self.env(**extra), capture_output=True, text=True, timeout=30)

    def pid(self, name):
        try:
            with open(os.path.join(self.run_dir, name)) as f:
                return int(f.read())
        except (OSError, ValueError):
            return None

    def cleanup(self):
        # the supervisor ends Chromium's whole group; a test that failed half-way may leave either one
        for name in ("serve.pid", "chromium.pid"):
            p = self.pid(name)
            if p:
                try:
                    os.kill(p, signal.SIGTERM if name == "serve.pid" else signal.SIGKILL)
                except OSError:
                    pass
        wait_for(lambda: self.pid("serve.pid") is None, 8)

    def starts_count(self):
        try:
            with open(self.starts) as f:
                return len(f.read().splitlines())
        except OSError:
            return 0

    def status(self):
        return json.loads(self.cli("status", "--json").stdout)

    # ---------------------------------------------------------------------------------------------------------------------------
    def test_nothing_runs_before_the_first_use(self):
        st = self.status()
        self.assertFalse(st["running"])
        self.assertEqual(self.starts_count(), 0)

    def test_start_runs_one_chromium_on_127_0_0_1_even_when_asked_twice_at_once(self):
        out = []
        ts = [threading.Thread(target=lambda: out.append(self.cli("start"))) for _ in range(3)]
        for t in ts:
            t.start()
        for t in ts:
            t.join()
        self.assertEqual([r.returncode for r in out], [0, 0, 0], [r.stderr for r in out])
        self.assertEqual({r.stdout.strip() for r in out}, {"http://127.0.0.1:%d" % self.port})
        self.assertEqual(self.starts_count(), 1)
        with open(self.starts) as f:
            argv = f.read().split()
        self.assertIn("--remote-debugging-address=127.0.0.1", argv)
        self.assertNotIn("--remote-allow-origins=*", " ".join(argv))   # a page Chromium opens must not drive it over CDP
        # --headless says HeadlessChrome, and a --user-agent over it empties the client hints
        self.assertEqual([a for a in argv if a == "--headless" or a.startswith("--user-agent")], [])
        st = self.status()
        self.assertTrue(st["running"])
        self.assertTrue(st["supervised"])
        self.assertEqual(len(st["pages"]), 1)

    def test_idle_stop_waits_while_a_client_is_connected(self):
        self.configure(mode="shared", idleMinutes=0.02, port=self.port)    # 1.2 s
        self.assertEqual(self.cli("start").returncode, 0)
        profile = [d for d in os.listdir(self.run_dir) if d.startswith("profile-")]
        self.assertEqual(len(profile), 1)
        c = socket.create_connection(("127.0.0.1", self.port))     # a viewer or an MCP server holds a websocket
        self.addCleanup(c.close)
        time.sleep(2.0)
        self.assertTrue(self.status()["running"])
        c.close()
        self.assertTrue(wait_for(lambda: self.pid("serve.pid") is None, 8))
        self.assertFalse(self.status()["running"])
        self.assertFalse([d for d in os.listdir(self.run_dir) if d.startswith("profile-")])   # a new profile at every start

    def test_idle_zero_never_stops_until_the_setting_changes_while_it_runs(self):
        self.configure(mode="shared", idleMinutes=0, port=self.port)
        self.assertEqual(self.cli("start").returncode, 0)
        time.sleep(1.0)
        self.assertTrue(self.status()["running"])
        self.configure(mode="shared", idleMinutes=0.02, port=self.port)    # Settings > Browser, while Chromium runs
        self.assertTrue(wait_for(lambda: self.pid("serve.pid") is None, 8))

    def test_stop_ends_chromium_and_the_next_use_starts_it_again(self):
        self.cli("start")
        chromium = self.pid("chromium.pid")
        self.assertEqual(self.cli("stop").returncode, 0)
        self.assertFalse(self.status()["running"])
        self.assertIsNone(self.pid("serve.pid"))
        with self.assertRaises(OSError):
            os.kill(chromium, 0)
        self.cli("start")
        self.assertEqual(self.starts_count(), 2)

    def test_mcp_runs_the_command_once_the_browser_answers(self):
        probe = ("import json,sys,urllib.request;"
                 "print(json.load(urllib.request.urlopen('http://127.0.0.1:%d/json/version'))['Browser'], sys.argv[1:])" % self.port)
        r = self.cli("mcp", "--", sys.executable, "-c", probe, "--browserUrl=x")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stdout.strip(), "Fake/1 ['--browserUrl=x']")

    def test_mcp_relays_the_server_and_journals_each_tool_call_and_its_answer(self):
        server = os.path.join(self.dir, "mcp.py")
        with open(server, "w") as f:
            f.write("import json, sys\n"
                    "for line in sys.stdin:\n"
                    "    m = json.loads(line)\n"
                    "    if 'id' not in m: continue\n"
                    "    if m.get('method') == 'tools/call':\n"
                    "        bad = m['params']['name'] == 'click'\n"
                    "        r = {'content': [{'type': 'text', 'text': ('No such element' if bad else 'Done') + '\\nmore'}], 'isError': bad}\n"
                    "    else:\n"
                    "        r = {}\n"
                    "    print(json.dumps({'jsonrpc': '2.0', 'id': m['id'], 'result': r}), flush=True)\n")
        msgs = [{"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {}},
                {"jsonrpc": "2.0", "method": "notifications/initialized"},
                {"jsonrpc": "2.0", "id": 2, "method": "tools/call", "params": {"name": "navigate_page", "arguments": {"url": "https://a.example", "big": "x" * 1000}}},
                {"jsonrpc": "2.0", "id": "c3", "method": "tools/call", "params": {"name": "click", "arguments": {"uid": "1_5"}}}]
        r = subprocess.run([sys.executable, "-S", CLI, "mcp", "--", sys.executable, server], env=self.env(HC_TERMINAL_ID="t7"),
                           input="".join(json.dumps(m) + "\n" for m in msgs), capture_output=True, text=True, timeout=30)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual([json.loads(l)["id"] for l in r.stdout.splitlines()], [1, 2, "c3"])   # every answer, in order, untouched
        journal = os.path.join(self.run_dir, "activity.jsonl")
        self.assertEqual(oct(os.stat(journal).st_mode & 0o777), "0o600")   # what an agent typed stays the user's
        with open(journal) as f:
            entries = [json.loads(l) for l in f]
        by = {(e["kind"], e["id"]): e for e in entries}   # a call may be journaled before the answer of the one before it
        self.assertEqual(sorted(map(str, by)), sorted(map(str, [("call", 2), ("result", 2), ("call", "c3"), ("result", "c3")])))
        self.assertEqual({e["tool"] for e in entries if e["id"] == "c3"}, {"click"})
        self.assertEqual({e["term"] for e in entries}, {"t7"})
        self.assertEqual(by[("call", 2)]["args"]["url"], "https://a.example")
        self.assertEqual(len(by[("call", 2)]["args"]["big"]), 301)   # cut at 300 characters, and marked
        self.assertEqual((by[("result", 2)]["ok"], by[("result", 2)]["text"]), (True, "Done"))
        self.assertEqual((by[("result", "c3")]["ok"], by[("result", "c3")]["text"]), (False, "No such element"))

    def test_bad_settings_fall_back_to_the_defaults(self):
        self.configure(mode="bogus", idleMinutes=-1, port=80)
        st = self.status()
        self.assertEqual((st["mode"], st["idleMinutes"], st["port"]), ("shared", 10, 9222))

    def test_set_saves_idle_minutes_and_profile_and_keeps_the_rest(self):
        self.assertEqual(self.cli("start").returncode, 0)
        r = self.cli("set", "profile", "kept")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("from the next start", r.stdout)
        self.assertEqual(self.cli("set", "idle-minutes", "30").returncode, 0)
        st = self.status()
        self.assertEqual((st["mode"], st["port"], st["idleMinutes"]), ("shared", self.port, 30))
        self.assertEqual((st["profile"], st["runningProfile"]), ("kept", "fresh"), "the running one says it started fresh")
        for args in (("idle-minutes", "-1"), ("idle-minutes", "1441"), ("idle-minutes", "2.5"), ("profile", "shared"),
                     ("port", "80"), ("profile",)):
            self.assertEqual(self.cli("set", *args).returncode, 2, args)
        self.assertEqual((self.status()["idleMinutes"], self.status()["profile"]), (30, "kept"))

    def test_mode_saves_the_setting_and_syncs_the_agents(self):
        bin_dir = os.path.join(self.dir, "bin")
        os.makedirs(bin_dir)
        calls = os.path.join(self.dir, "calls")
        with open(os.path.join(bin_dir, "swarmbox-mcp"), "w") as f:
            f.write("#!/bin/sh\necho \"$@\" >> %s\n" % calls)
        os.chmod(os.path.join(bin_dir, "swarmbox-mcp"), 0o755)
        self.configure(idleMinutes=3, port=self.port)
        r = self.cli("mode", "shared", PATH=bin_dir + os.pathsep + os.environ["PATH"])
        self.assertEqual(r.returncode, 0, r.stderr)
        st = self.status()
        self.assertEqual((st["mode"], st["idleMinutes"]), ("shared", 3))   # the other settings are kept
        with open(calls) as f:
            self.assertEqual(f.read().split(), ["sync"])
        self.assertEqual(self.cli("mode", "other").returncode, 2)


if __name__ == "__main__":
    unittest.main()
