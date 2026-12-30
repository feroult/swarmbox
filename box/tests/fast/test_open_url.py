"""swarmbox-open, which is also xdg-open and $BROWSER: what it asks the core of the box to show, and what it does when nobody is there to see it.

Run: python3 -W error tests/fast/test_open_url.py
"""
import base64
import contextlib
import http.server
import importlib.util
import io
import json
import os
import shutil
import socketserver
import subprocess
import sys
import tempfile
import threading
import unittest
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import contract  # noqa: E402
from helpers import ROOT, isolated_child_env  # noqa: E402

OPEN_SCRIPT = os.path.join(ROOT, "container", "scripts", "swarmbox-open.py")
_spec = importlib.util.spec_from_file_location("swarmbox_open", OPEN_SCRIPT)
program = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(program)


class _Core(http.server.BaseHTTPRequestHandler):
    asked, seen_by = [], 1

    def address_string(self):
        return "box"

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        said = {"request_id": body["request"]["id"], "repeated": False, "job": None, "result": {"seen_by": type(self).seen_by}}
        type(self).asked.append((self.path, body["action"], body["target"], contract.errors("group-action", body, "box-v1") + contract.errors("group-done", said, "box-v1")))
        data = json.dumps(said).encode()
        self.send_response(200)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, *args):
        pass


class _Server(socketserver.ThreadingMixIn, socketserver.UnixStreamServer):
    daemon_threads = True


class Open(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="sbo-", dir="/tmp")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.home = os.path.join(self.tmp, "home")
        self.tty = os.path.join(self.tmp, "tty")
        self.socket = os.path.join(self.tmp, "core.sock")

    def core(self, seen_by):
        _Core.asked, _Core.seen_by = [], seen_by
        srv = _Server(self.socket, _Core)
        threading.Thread(target=srv.serve_forever, kwargs={"poll_interval": 0.01}, daemon=True).start()
        self.addCleanup(lambda: (srv.shutdown(), srv.server_close()))

    def env(self):
        return isolated_child_env(self.home, SWARMBOX_TEST_TTY=self.tty, SWARMBOX_TEST_CORE_SOCKET=self.socket)

    def run_open(self, *args):
        """In this process; test_an_address_is_shown_to_who_has_the_box_open runs the program."""
        out, err = io.StringIO(), io.StringIO()
        with mock.patch.dict(os.environ, self.env(), clear=True), contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            rc = program.main(list(args))
        return subprocess.CompletedProcess(args, rc, out.getvalue(), err.getvalue())

    def test_what_is_no_web_address_and_no_file_is_refused(self):
        self.core(1)
        for args in ([], ["javascript:alert(1)"], ["file:///no/such/file.md"], ["file://otherhost/etc/hosts"], ["data:text/html,hi"], ["https://example.com/a b"],
                     ["https://example.com/\x1b]0;pwn\x07"], ["https://example.com/" + "a" * 4100]):
            with self.subTest(args=args):
                self.assertEqual(self.run_open(*args).returncode, 2)
        self.assertEqual(_Core.asked, [])

    def test_an_address_is_shown_to_who_has_the_box_open(self):
        self.core(1)
        url = "https://example.com/artifact/EXDjozHoQwYhTXcFEpELaK?q=1#a"
        r = subprocess.run([sys.executable, OPEN_SCRIPT, "--", url], env=self.env(), capture_output=True, text=True, timeout=10)
        self.assertEqual((r.returncode, r.stdout, r.stderr), (0, "", ""))
        self.assertEqual(_Core.asked, [("/v1/show/actions", "url", url, [])])
        self.assertFalse(os.path.exists(self.tty))

    def test_a_file_is_shown_by_its_whole_path(self):
        self.core(1)
        doc = os.path.join(self.tmp, "a b.md")
        open(doc, "w").close()
        for arg in (doc, "file://" + doc.replace(" ", "%20")):
            with self.subTest(arg=arg):
                _Core.asked = []
                self.assertEqual(self.run_open(arg).returncode, 0)
                self.assertEqual(_Core.asked, [("/v1/show/actions", "file", doc, [])])

    def test_a_file_that_nobody_saw_is_printed(self):
        doc = os.path.join(self.tmp, "notes.md")
        open(doc, "w").close()
        r = self.run_open(doc)
        self.assertEqual((r.returncode, r.stdout), (1, doc + "\n"), "no core")
        self.core(0)
        r = self.run_open(doc)
        self.assertEqual((r.returncode, r.stdout), (1, doc + "\n"), "a core, and nobody there")

    def test_an_address_that_nobody_saw_goes_to_the_clipboard_and_the_caller_is_told(self):
        self.core(0)
        url = "https://example.com/login"
        self.assertEqual(self.run_open(url).returncode, 1)
        with open(self.tty, "rb") as f:
            self.assertEqual(f.read(), b"\x1b]52;c;" + base64.b64encode(url.encode()) + b"\x07")


if __name__ == "__main__":
    unittest.main()
