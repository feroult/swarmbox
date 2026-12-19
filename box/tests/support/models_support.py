"""Shared bits of the local-models tests: the library import path and a fake llama-server.

No test sees the GPU or the RAM of the machine or the real Nix: SWARMBOX_TEST_GPU_FREE_MB is `none` and SWARMBOX_TEST_RAM_MB is 64 GB unless a
test sets them, and the engine is FAKE_SERVER (SWARMBOX_TEST_LLAMA_SERVER).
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
os.environ.setdefault("SWARMBOX_TEST_RAM_MB", "65536")   # never the machine's RAM: a small box would make every model "not fit"

# A llama-server: answers /health, and /v1/... with what it was started with (argv, LD_LIBRARY_PATH) and the request it got; a request
# with "stream": true gets two server-sent events, and a chat stream FAKE_STREAM_TOKENS tokens: at once, at its speed with
# FAKE_STREAM_PACED, at 4 tokens/s (under the floor of 5) for the experts-in-RAM count FAKE_SLOW_MOE. Each start is a line in
# $FAKE_LLAMA_LOG. FAKE_LLAMA_EXIT makes it exit at once.
FAKE_SERVER = r'''#!/usr/bin/env python3
import json, os, sys, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
if os.environ.get("FAKE_LLAMA_EXIT"):
    if os.environ.get("FAKE_LLAMA_STDERR"):
        sys.stderr.write(os.environ["FAKE_LLAMA_STDERR"] + "\n")
    sys.exit(int(os.environ["FAKE_LLAMA_EXIT"]) if os.environ["FAKE_LLAMA_EXIT"].isdigit() else 3)
argv = sys.argv[1:]
def opt(flag, default):
    return argv[argv.index(flag) + 1] if flag in argv else default
n_cpu_moe, ub, mtp = int(opt("--n-cpu-moe", 0)), int(opt("-ub", 512)), "draft-mtp" in argv
if os.environ.get("FAKE_OOM_BELOW_MOE") and n_cpu_moe < int(os.environ["FAKE_OOM_BELOW_MOE"]):
    sys.stderr.write("ggml_backend_cuda_buffer_type_alloc_buffer: failed to allocate CUDA0 buffer: CUDA error: out of memory\n")
    sys.exit(1)
with open(os.environ["FAKE_LLAMA_LOG"], "a") as f:
    f.write(json.dumps({"argv": argv, "ld": os.environ.get("LD_LIBRARY_PATH", "")}) + "\n")
port = int(argv[argv.index("--port") + 1])
if os.environ.get("SWARMBOX_TEST_GPU_USED_FILE") and os.environ.get("FAKE_GPU_USED_MB"):
    with open(os.environ["SWARMBOX_TEST_GPU_USED_FILE"], "w") as f:
        f.write(str(int(os.environ["FAKE_GPU_USED_MB"]) - 400 * n_cpu_moe + ub // 4))
    import signal
    def give_back(*_):   # stopped, it gives its GPU memory back; at once, as the end of an interpreter with threads can take seconds
        open(os.environ["SWARMBOX_TEST_GPU_USED_FILE"], "w").close()
        os._exit(0)
    signal.signal(signal.SIGTERM, give_back)
TIMINGS = {"predicted_per_second": 100.0 - 3 * n_cpu_moe + (25 if mtp else 0), "prompt_per_second": float(ub)}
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
        if req.get("stream") and req.get("messages"):   # a chat stream as llama-server sends it, at the speed of TIMINGS
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.send_header("Transfer-Encoding", "chunked")
            self.end_headers()
            slow = os.environ.get("FAKE_SLOW_MOE") == str(n_cpu_moe)
            # paced only where a test needs the speed (a crawling configuration, a stream to cancel): the measure is TIMINGS
            pace = 1.0 / 4.0 if slow else (1.0 / TIMINGS["predicted_per_second"] if os.environ.get("FAKE_STREAM_PACED") else 0)
            for i in range(int(os.environ.get("FAKE_STREAM_TOKENS") or 30)):
                event = b"data: " + json.dumps({"choices": [{"delta": {"content": "t%d " % i}}]}).encode() + b"\n\n"
                try:
                    self.wfile.write(b"%x\r\n%s\r\n" % (len(event), event))
                    self.wfile.flush()
                except OSError:
                    return
                time.sleep(pace)
            done = b"data: [DONE]\n\n"
            self.wfile.write(b"%x\r\n%s\r\n0\r\n\r\n" % (len(done), done))
            return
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
        self.reply(json.dumps({"argv": argv, "ld": os.environ.get("LD_LIBRARY_PATH", ""), "path": self.path, "got": req,
                               "timings": TIMINGS}).encode())
ThreadingHTTPServer(("127.0.0.1", port), H).serve_forever()
'''


# llama-fit-params: prints the GPU row of its projection for its flags, as the real one does with -fitt 0 -v: weights FAKE_FIT_MODEL_MB
# less FAKE_FIT_EXPERT_MB per layer of experts in RAM, a KV cache of a thirty-second of the context, and a compute buffer of the batch
# times the context over FAKE_FIT_COMPUTE_DIV (a looped model's). Each run is a line in $FAKE_FIT_LOG.
FAKE_FIT = r'''#!/usr/bin/env python3
import os, sys
a = sys.argv[1:]
def opt(flag, default):
    return int(a[a.index(flag) + 1]) if flag in a else default
if os.environ.get("FAKE_FIT_LOG"):
    with open(os.environ["FAKE_FIT_LOG"], "a") as f:
        f.write(" ".join(a) + "\n")
if os.environ.get("FAKE_FIT_STDERR"):
    sys.stderr.write(os.environ["FAKE_FIT_STDERR"] + "\n")
    sys.exit(1)
ctx, ub, n = opt("-c", 4096), opt("-ub", 512), opt("--n-cpu-moe", 0)
ngl = opt("-ngl", 99)
kv = a[a.index("-ctk") + 1] if "-ctk" in a else "f16"
kv_div = 64 if kv == "q4_0" else (32 if kv == "q8_0" else 16)
base_model = int(os.environ.get("FAKE_FIT_MODEL_MB", "10000"))
if ngl < 99:
    model = base_model * ngl // int(os.environ.get("FAKE_FIT_LAYERS", "40"))
else:
    model = base_model - int(os.environ.get("FAKE_FIT_EXPERT_MB", "200")) * n
context, compute = ctx // kv_div, ub * ctx // int(os.environ.get("FAKE_FIT_COMPUTE_DIV", "2048"))
self_mb = model + context + compute
sys.stderr.write("llama_params_fit_impl: projected memory use:\n")
sys.stderr.write("|   - CUDA0 (NVIDIA Fake)  | 12288 = %d + (%d = %d + %d + %d) + 0 |\n" % (12288 - self_mb, self_mb, model, context, compute))
'''


def write_fit(folder):
    """A fake llama-fit-params beside the fake llama-server of `folder`."""
    path = os.path.join(folder, "llama-fit-params")
    with open(path, "w") as f:
        f.write(FAKE_FIT)
    os.chmod(path, 0o755)
    return path


def write_fake(folder):
    path = os.path.join(folder, "llama-server")
    with open(path, "w") as f:
        f.write(FAKE_SERVER)
    os.chmod(path, 0o755)
    return path


# bin/basalt: `serve --config FILE` as Basalt 0.6 does it: /health answers 200 at once with "loaded": false while the model loads
# (FAKE_BASALT_LOAD_S), the GPU memory it takes is FAKE_GPU_USED_MB, and a prompt it read before (the warm-up's, kept in its slot) gets
# no prompt_per_second in its timings. Each start is its config as a line in $FAKE_LLAMA_LOG. FAKE_BASALT_ERROR: it refuses the model
# as Basalt does, on its standard output, and exits 1.
FAKE_BASALT = r'''#!/usr/bin/env python3
import json, os, sys, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
argv = sys.argv[1:]
with open(argv[argv.index("--config") + 1]) as f:
    cfg = json.load(f)
with open(os.environ["FAKE_LLAMA_LOG"], "a") as f:
    f.write(json.dumps(cfg) + "\n")
if os.environ.get("FAKE_BASALT_ERROR"):
    print("[server] ready    http://127.0.0.1:%d/v1" % cfg["server"]["port"])
    print("[server] error: " + os.environ["FAKE_BASALT_ERROR"])
    print("[server] stopped")
    sys.exit(1)
if os.environ.get("SWARMBOX_TEST_GPU_USED_FILE") and os.environ.get("FAKE_GPU_USED_MB"):
    with open(os.environ["SWARMBOX_TEST_GPU_USED_FILE"], "w") as f:
        f.write(os.environ["FAKE_GPU_USED_MB"])
    import signal
    def give_back(*_):
        open(os.environ["SWARMBOX_TEST_GPU_USED_FILE"], "w").close()
        os._exit(0)
    signal.signal(signal.SIGTERM, give_back)
began, seen = time.monotonic(), set()
class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a):
        pass
    def reply(self, obj):
        body = json.dumps(obj).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
    def do_GET(self):
        self.reply({"status": "ok", "service": "basalt", "loaded": time.monotonic() - began >= float(os.environ.get("FAKE_BASALT_LOAD_S") or 0)})
    def do_POST(self):
        req = json.loads(self.rfile.read(int(self.headers["Content-Length"])) or b"{}")
        prompt = json.dumps(req.get("messages"))
        cached, _ = prompt in seen, seen.add(prompt)
        if req.get("stream"):
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.send_header("Transfer-Encoding", "chunked")
            self.end_headers()
            for i in range(3):
                event = b"data: " + json.dumps({"choices": [{"delta": {"content": "t%d " % i}}]}).encode() + b"\n\n"
                self.wfile.write(b"%x\r\n%s\r\n" % (len(event), event))
                self.wfile.flush()
            done = b"data: [DONE]\n\n"
            self.wfile.write(b"%x\r\n%s\r\n0\r\n\r\n" % (len(done), done))
            return
        self.reply({"timings": {"predicted_per_second": 140.0, "prompt_per_second": None if cached else 3000.0}})
ThreadingHTTPServer(("127.0.0.1", cfg["server"]["port"]), H).serve_forever()
'''


def write_fake_basalt(folder):
    path = os.path.join(folder, "basalt")
    with open(path, "w") as f:
        f.write(FAKE_BASALT)
    os.chmod(path, 0o755)
    return path
