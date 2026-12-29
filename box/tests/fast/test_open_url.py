"""Tests for the browser-open bridge: swarmbox-open.

Run: python3 -W error tests/fast/test_open_url.py
"""
import base64
import http.server
import json
import os
import shutil
import subprocess
import sys
import tempfile
import threading
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT, isolated_child_env  # noqa: E402

OPEN_SCRIPT = os.path.join(ROOT, "container", "scripts", "swarmbox-open.py")


class _FakeWebHandler(http.server.BaseHTTPRequestHandler):
    received = []
    delivered = 1

    def do_POST(self):
        length = int(self.headers.get("Content-Length", "0"))
        raw = self.rfile.read(length).decode("utf-8", errors="replace")
        try:
            body = json.loads(raw)
        except ValueError:
            body = None
        type(self).received.append((self.path, body))
        resp = json.dumps({"ok": True, "delivered": type(self).delivered}).encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(resp)))
        self.end_headers()
        self.wfile.write(resp)

    def log_message(self, format, *args):
        pass


class SwarmboxOpenTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls._srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), _FakeWebHandler)
        cls._web_port = cls._srv.server_address[1]
        cls._srv_thread = threading.Thread(target=cls._srv.serve_forever, kwargs={"poll_interval": 0.01}, daemon=True)
        cls._srv_thread.start()
        cls.addClassCleanup(lambda: (cls._srv.shutdown(), cls._srv.server_close()))

    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-open-")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.run_dir = os.path.join(self.tmp, "run")
        os.makedirs(self.run_dir, exist_ok=True)
        self.tty = os.path.join(self.tmp, "tty")

    def run_open(self, args, port=1, extra_env=None):
        env = isolated_child_env(os.path.join(self.tmp, "home"))
        env["SWARMBOX_TEST_WEB_HOST"] = "127.0.0.1"
        env["SWARMBOX_TEST_WEB_PORT"] = str(port)
        env["SWARMBOX_TEST_RUN_DIR"] = self.run_dir
        env["SWARMBOX_TEST_TTY"] = self.tty
        if extra_env:
            env.update(extra_env)
        return subprocess.run(
            [sys.executable, OPEN_SCRIPT] + list(args),
            env=env,
            capture_output=True,
            text=True,
            timeout=10,
        )

    def start_fake_web(self, delivered=1):
        _FakeWebHandler.received = []
        _FakeWebHandler.delivered = delivered
        return self._web_port

    def test_rejects_missing_or_disallowed_urls(self):
        for args in (
            [],
            ["javascript:alert(1)"],
            ["file:///no/such/file.md"],
            ["file://otherhost/etc/hosts"],
            ["data:text/html,hi"],
            ["https://example.com/a b"],
            ["https://example.com/\x1b]0;pwn\x07"],
            ["https://example.com/" + "a" * 4100],
        ):
            with self.subTest(args=args):
                r = self.run_open(args)
                self.assertEqual(r.returncode, 2, r.stderr)

    def test_delivers_to_web_studio_and_exits_zero(self):
        port = self.start_fake_web(delivered=1)
        url = "https://claude.ai/artifact/EXDjozHoQwYhTXcFEpELaK"
        r = self.run_open(["--", url], port=port)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(_FakeWebHandler.received, [("/api/open-url", {"url": url})])
        self.assertFalse(os.path.exists(self.tty))

    def test_a_file_goes_to_the_studio_viewer_by_its_absolute_path(self):
        port = self.start_fake_web(delivered=1)
        doc = os.path.join(self.tmp, "notes.md")
        with open(doc, "w", encoding="utf-8") as fh:
            fh.write("# hi\n")
        for arg in (doc, "file://" + doc):
            with self.subTest(arg=arg):
                _FakeWebHandler.received = []
                r = self.run_open([arg], port=port)
                self.assertEqual(r.returncode, 0, r.stderr)
                self.assertEqual(_FakeWebHandler.received, [("/api/open-url", {"path": doc})])

    def test_a_file_with_no_studio_connected_prints_its_path(self):
        port = self.start_fake_web(delivered=0)
        doc = os.path.join(self.tmp, "notes.md")
        open(doc, "w").close()
        r = self.run_open([doc], port=port)
        self.assertEqual((r.returncode, r.stdout), (1, doc + "\n"))

    def test_delivers_to_live_cockpit_when_no_web_client_connected(self):
        port = self.start_fake_web(delivered=0)
        marker = os.path.join(self.run_dir, f"cockpit.{os.getpid()}")
        with open(marker, "w", encoding="utf-8") as fh:
            fh.write(f"{os.getpid()}\n")
        url = "https://example.com/docs?q=1"
        r = self.run_open([url], port=port)
        self.assertEqual(r.returncode, 0, r.stderr)
        with open(os.path.join(self.run_dir, "open-url.json"), encoding="utf-8") as fh:
            ev = json.load(fh)
        self.assertEqual(ev["url"], url)
        self.assertTrue(ev["id"])

    def test_plain_terminal_fallback_writes_osc52_and_exits_nonzero(self):
        # Stale cockpit marker should be cleaned up and not count as live.
        dead = subprocess.Popen(["true"])
        dead.wait()
        stale = os.path.join(self.run_dir, f"cockpit.{dead.pid}")
        with open(stale, "w", encoding="utf-8") as fh:
            fh.write(f"{dead.pid}\n")

        port = self.start_fake_web(delivered=0)
        url = "https://example.com/login"
        r = self.run_open([url], port=port)
        self.assertEqual(r.returncode, 1)
        self.assertFalse(os.path.exists(stale))
        with open(self.tty, "rb") as fh:
            raw = fh.read()
        expected = f"\x1b]52;c;{base64.b64encode(url.encode('utf-8')).decode('ascii')}\x07".encode("ascii")
        self.assertEqual(raw, expected)


if __name__ == "__main__":
    unittest.main()
