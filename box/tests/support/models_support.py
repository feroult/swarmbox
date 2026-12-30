"""Shared bits of the local-models tests: the library import path and a fake llama-server.

No test sees the GPU or the RAM of the machine or the real Nix: SWARMBOX_TEST_GPU_FREE_MB is `none` and SWARMBOX_TEST_RAM_MB is 64 GB unless a
test sets them, and the engine is FAKE_SERVER (SWARMBOX_TEST_LLAMA_SERVER).
"""
import contextlib
import io
import os
import signal
import subprocess
import sys
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from helpers import ROOT  # noqa: E402

ADDON = os.path.join(ROOT, "container", "addons", "local-models")
LIB = os.path.join(ADDON, "lib")
SCRIPTS = os.path.join(ROOT, "container", "scripts")
sys.path.insert(0, LIB)
os.environ["SWARMBOX_TEST_GPU_FREE_MB"] = "none"
os.environ.setdefault("SWARMBOX_TEST_RAM_MB", "65536")   # never the machine's RAM: a small box would make every model "not fit"

# read when swarmbox_models is imported: a command run in the process of a test (run) asks the service on this port, never that of the box in use
# (17690). Nobody listens on port 1
os.environ["SWARMBOX_TEST_MODELS_PORT"] = "1"


def run(args, env):
    """`swarmbox-models ARGS` (its main) in this process, in the environment `env`."""
    from swarmbox_models import __main__ as cli, catalogue
    out, err, term = io.StringIO(), io.StringIO(), signal.getsignal(signal.SIGTERM)
    with mock.patch.dict(os.environ, env, clear=True), mock.patch.dict(catalogue.MODELS), contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        try:
            rc = cli.main(list(args))
        except SystemExit as e:
            rc = e.code if isinstance(e.code, int) else (0 if e.code is None else 1)
        finally:
            signal.signal(signal.SIGTERM, term)
    return subprocess.CompletedProcess(["swarmbox-models", *args], rc, out.getvalue(), err.getvalue())


# What the two fake engines need of an HTTP server: http.server takes 11 ms to import, at each start of a fake.
HTTP = r'''
import socketserver
class Handler(socketserver.StreamRequestHandler):
    def handle(self):
        while True:
            line = self.rfile.readline().decode("latin-1").split()
            if not line:
                return
            self.path, self.headers = line[1], {}
            for ln in iter(self.rfile.readline, b"\r\n"):
                k, _, v = ln.decode("latin-1").partition(":")
                self.headers[k.title()] = v.strip()
            getattr(self, "do_" + line[0])()
    def start(self, ctype, *more):
        self.wfile.write(("HTTP/1.1 200 OK\r\nContent-Type: %s\r\n%s\r\n\r\n" % (ctype, "\r\n".join(more))).encode())
    def reply(self, body, ctype="application/json"):
        self.start(ctype, "Content-Length: %d" % len(body))
        self.wfile.write(body)
    def stream(self):
        self.start("text/event-stream", "Transfer-Encoding: chunked")
class Server(socketserver.ThreadingTCPServer):
    allow_reuse_address = daemon_threads = True
    request_queue_size = 16
    def handle_error(self, *a):
        pass
'''


# A llama-server: answers /health, and /v1/... with what it was started with (argv, LD_LIBRARY_PATH) and the request it got; a request
# with "stream": true gets two server-sent events ("until": a file it waits for after the first, or before it answers), and a chat stream FAKE_STREAM_TOKENS tokens: at once, at its speed with
# FAKE_STREAM_PACED, at 20 tokens/s for the experts-in-RAM count FAKE_SLOW_MOE. Each start is a line in
# $FAKE_LLAMA_LOG. FAKE_LLAMA_EXIT makes it exit at once.
FAKE_SERVER = r'''import json, os, sys, time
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
    import signal
    def give_back(*_):   # stopped, it gives its GPU memory back; at once, as the end of an interpreter with threads can take seconds
        open(os.environ["SWARMBOX_TEST_GPU_USED_FILE"], "w").close()
        os._exit(0)
    signal.signal(signal.SIGTERM, give_back)   # before it takes any: it may be stopped as soon as the memory is seen
    with open(os.environ["SWARMBOX_TEST_GPU_USED_FILE"], "w") as f:
        f.write(str(int(os.environ["FAKE_GPU_USED_MB"]) - 400 * n_cpu_moe + ub // 4))
def until(path):   # what it does next waits for this file
    end = time.monotonic() + 20
    while path and not os.path.exists(path) and time.monotonic() < end:
        time.sleep(0.005)
TIMINGS = {"predicted_per_second": 100.0 - 3 * n_cpu_moe + (25 if mtp else 0), "prompt_per_second": float(ub)}
class H(Handler):
    def do_GET(self):
        self.reply(b'{"status":"ok"}')
    def do_POST(self):
        req = json.loads(self.rfile.read(int(self.headers["Content-Length"])) or b"{}")
        if req.get("stream") and req.get("messages"):   # a chat stream as llama-server sends it, at the speed of TIMINGS
            self.stream()
            slow = os.environ.get("FAKE_SLOW_MOE") == str(n_cpu_moe)
            # paced only where a test needs the speed (a crawling configuration, a stream to cancel): the measure is TIMINGS
            pace = 1.0 / 20.0 if slow else (1.0 / TIMINGS["predicted_per_second"] if os.environ.get("FAKE_STREAM_PACED") else 0)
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
            self.stream()
            for event in [b"data: " + json.dumps({"delta": w}).encode() + b"\n\n" for w in ("hel", "lo")] + [b"data: [DONE]\n\n"]:
                self.wfile.write(b"%x\r\n%s\r\n" % (len(event), event))
                self.wfile.flush()
                until(req.get("until"))
            self.wfile.write(b"0\r\n\r\n")
            return
        until(req.get("until"))
        self.reply(json.dumps({"argv": argv, "ld": os.environ.get("LD_LIBRARY_PATH", ""), "path": self.path, "got": req,
                               "timings": TIMINGS}).encode())
Server(("127.0.0.1", port), H).serve_forever()
'''


# llama-fit-params: prints the GPU row of its projection for its flags, as the real one does with -fitt 0 -v: weights FAKE_FIT_MODEL_MB
# less FAKE_FIT_EXPERT_MB per layer of experts in RAM, a KV cache of a thirty-second of the context, and a compute buffer of the batch
# times the context over FAKE_FIT_COMPUTE_DIV (a looped model's). Each run is a line in $FAKE_FIT_LOG.
FAKE_FIT = r'''import os, sys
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


def _write(folder, name, text):
    path = os.path.join(folder, name)
    with open(path, "w") as f:
        f.write("#!%s -IS\n%s" % (sys.executable, text))         # with no site and nothing of the environment: it starts in half the time
    os.chmod(path, 0o755)
    return path


def write_fit(folder):
    """A fake llama-fit-params beside the fake llama-server of `folder`."""
    return _write(folder, "llama-fit-params", FAKE_FIT)


def fit_in_process(case, folder):
    """The same llama-fit-params, played in this process for the test `case`: a search asks it for dozens of projections. Its path."""
    from swarmbox_models import probe
    path, code = write_fit(folder), compile(FAKE_FIT, "llama-fit-params", "exec")

    def play(argv, env, **_):
        case.assertEqual(argv[0], path)
        err, rc = io.StringIO(), 0
        with mock.patch.dict(os.environ, env, clear=True), mock.patch.object(sys, "argv", argv), contextlib.redirect_stderr(err):
            try:
                exec(code, {})
            except SystemExit as e:
                rc = e.code
        return subprocess.CompletedProcess(argv, rc, "", err.getvalue())
    patcher = mock.patch.object(probe, "subprocess", mock.Mock(run=play, DEVNULL=subprocess.DEVNULL, TimeoutExpired=subprocess.TimeoutExpired))
    patcher.start()
    case.addCleanup(patcher.stop)
    return path


def write_fake(folder):
    return _write(folder, "llama-server", HTTP + FAKE_SERVER)


# bin/basalt: `serve --config FILE` as Basalt 0.6 does it: /health answers 200 at once with "loaded": false while the model loads
# (FAKE_BASALT_LOAD_S), the GPU memory it takes is FAKE_GPU_USED_MB, and a prompt it read before (the warm-up's, kept in its slot) gets
# no prompt_per_second in its timings. Each start is its config as a line in $FAKE_LLAMA_LOG. FAKE_BASALT_ERROR: it refuses the model
# as Basalt does, on its standard output, and exits 1.
FAKE_BASALT = r'''import json, os, sys, time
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
    import signal
    def give_back(*_):
        open(os.environ["SWARMBOX_TEST_GPU_USED_FILE"], "w").close()
        os._exit(0)
    signal.signal(signal.SIGTERM, give_back)   # before it takes any, as above
    with open(os.environ["SWARMBOX_TEST_GPU_USED_FILE"], "w") as f:
        f.write(os.environ["FAKE_GPU_USED_MB"])
began, seen = time.monotonic(), set()
class H(Handler):
    def do_GET(self):
        self.reply(json.dumps({"status": "ok", "service": "basalt", "loaded": time.monotonic() - began >= float(os.environ.get("FAKE_BASALT_LOAD_S") or 0)}).encode())
    def do_POST(self):
        req = json.loads(self.rfile.read(int(self.headers["Content-Length"])) or b"{}")
        prompt = json.dumps(req.get("messages"))
        cached, _ = prompt in seen, seen.add(prompt)
        if req.get("stream"):
            self.stream()
            for i in range(3):
                event = b"data: " + json.dumps({"choices": [{"delta": {"content": "t%d " % i}}]}).encode() + b"\n\n"
                self.wfile.write(b"%x\r\n%s\r\n" % (len(event), event))
                self.wfile.flush()
            done = b"data: [DONE]\n\n"
            self.wfile.write(b"%x\r\n%s\r\n0\r\n\r\n" % (len(done), done))
            return
        self.reply(json.dumps({"timings": {"predicted_per_second": 140.0, "prompt_per_second": None if cached else 3000.0}}).encode())
Server(("127.0.0.1", cfg["server"]["port"]), H).serve_forever()
'''


def write_fake_basalt(folder):
    return _write(folder, "basalt", HTTP + FAKE_BASALT)
