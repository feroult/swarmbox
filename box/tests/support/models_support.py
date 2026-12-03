"""Shared bits of the local-models tests: the library import path and a fake llama-server.

No test sees the GPU of the machine or the real Nix: SWARMBOX_TEST_GPU_FREE_MB is `none` unless a test sets it, and the engine is
FAKE_SERVER (SWARMBOX_TEST_LLAMA_SERVER).
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from helpers import ROOT  # noqa: E402

ADDON = os.path.join(ROOT, "container", "addons", "local-models")
LIB = os.path.join(ADDON, "lib")
SCRIPTS = os.path.join(ROOT, "container", "scripts")
sys.path.insert(0, LIB)
os.environ["SWARMBOX_TEST_GPU_FREE_MB"] = "none"

# A llama-server: answers /health, and /v1/... with what it was started with (argv, LD_LIBRARY_PATH) and the request it got; a request
# with "stream": true gets two server-sent events. Each start is a line in $FAKE_LLAMA_LOG. FAKE_LLAMA_EXIT makes it exit at once.
FAKE_SERVER = r'''#!/usr/bin/env python3
import json, os, sys, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
if os.environ.get("FAKE_LLAMA_EXIT"):
    sys.exit(3)
argv = sys.argv[1:]
with open(os.environ["FAKE_LLAMA_LOG"], "a") as f:
    f.write(json.dumps({"argv": argv, "ld": os.environ.get("LD_LIBRARY_PATH", "")}) + "\n")
port = int(argv[argv.index("--port") + 1])
class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a):
        pass
    def reply(self, body, ctype="application/json"):
        self.send_response(200)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
    def do_GET(self):
        self.reply(b'{"status":"ok"}')
    def do_POST(self):
        req = json.loads(self.rfile.read(int(self.headers["Content-Length"])) or b"{}")
        if req.get("stream"):
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.send_header("Transfer-Encoding", "chunked")   # as llama-server sends a stream
            self.end_headers()
            for event in [b"data: " + json.dumps({"delta": w}).encode() + b"\n\n" for w in ("hel", "lo")] + [b"data: [DONE]\n\n"]:
                self.wfile.write(b"%x\r\n%s\r\n" % (len(event), event))
                self.wfile.flush()
                time.sleep(0.05)
            self.wfile.write(b"0\r\n\r\n")
            return
        time.sleep(float(req.get("sleep", 0)))
        self.reply(json.dumps({"argv": argv, "ld": os.environ.get("LD_LIBRARY_PATH", ""), "path": self.path, "got": req}).encode())
ThreadingHTTPServer(("127.0.0.1", port), H).serve_forever()
'''


def write_fake(folder):
    path = os.path.join(folder, "llama-server")
    with open(path, "w") as f:
        f.write(FAKE_SERVER)
    os.chmod(path, 0o755)
    return path
