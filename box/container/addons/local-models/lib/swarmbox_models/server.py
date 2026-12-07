"""The service: `swarmbox-models serve`, an OpenAI-compatible endpoint on 127.0.0.1:17690 that loads a model only when a request needs it.

  GET  /health       {"ok": true, "loaded": bool, "model", "device", "context"}: never loads anything
  GET  /v1/models    the one model of the settings, without loading it
  POST /admin/unload stops llama-server now (`swarmbox-models stop`)
  *    /v1/...       loads the model if needed (llama-server on another loopback port), then forwards the request and streams the answer
                     back as it comes (server-sent events included)
  anything else      404

Loading: the place (engine.place) decides the device and the plan (placement.plan_for: context, experts in RAM, batch, KV type, MTP)
the command line; on the GPU, the free memory must hold what the plan takes (measured when the model was tuned) plus LOAD_MARGIN_MB,
read through NVML right now, or the request is answered 503 with a sentence (a game, another model or a nested container holds the
memory). While `swarmbox-models tune` measures, nothing is loaded (503 tuning). After `idle` seconds with no request and none running, llama-server is stopped, which gives the memory back.
One model is loaded at a time.

Only loopback: the service listens on 127.0.0.1 and refuses a request whose Host is not 127.0.0.1, localhost or [::1] with its port (a page
of a browser in the box cannot reach it through a rebinding name). There is no key: anything in the box may call it, as it may run a command.
"""
import http.client
import json
import os
import socket
import subprocess
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from . import backends, catalogue, config, engine, placement, plan, probe

MAX_BODY = 32 << 20
LOAD_TIMEOUT = 300   # seconds a model may take to load (a cold disk, a 9 GB file on the CPU)
LOAD_MARGIN_MB = 256   # free GPU memory beyond the plan's at load time (on WSL2 an overflow pages to RAM: 5 tokens/s)


class LoadError(RuntimeError):
    def __init__(self, status, code, message):
        super().__init__(message)
        self.status, self.code = status, code


def free_port():
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    port = s.getsockname()[1]
    s.close()
    return port


threads = placement.threads


class Backend:
    """The one llama-server, started on demand and stopped when idle."""

    def __init__(self, cfg, log, logfile=None):
        self.cfg, self.log, self.logfile = cfg, log, logfile
        self.lock = threading.Lock()
        self.proc = None
        self.port = None
        self.device = None
        self.on_plan = None   # serve(): writes the endpoint file again when a load fits another context
        self.name = None
        self.plan = None
        self.cleanup = None
        self.pidfile = None   # where the pid of llama-server is kept, so a service killed hard does not leave it holding the GPU
        self.active = 0
        self.last = time.monotonic()

    def now(self):
        """The settings in force: the host's with those chosen in the box on top (config.effective), read at each use so that a choice
        in Settings > Local models applies at the next load."""
        return config.effective(self.cfg, engine.models_dir())

    def model(self):
        """The model of the settings on the place it would run now (auto resolved)."""
        cfg = self.now()
        if cfg.model != "auto":
            return cfg.model
        try:
            device = self.device or engine.place(cfg.device)[0]
        except engine.GpuError:
            device = "cpu"
        return catalogue.auto(engine.swarmbox_gpu.total_mb()) if device == "gpu" else catalogue.CPU_MODEL

    def context(self, name):
        """The context `name` has (loaded) or would have where it runs now."""
        if self.loaded() and self.name == name and self.plan:
            return self.plan["context"]
        cfg = self.now()
        base = placement.plan_for(name, cfg)
        return (placement.cached_fit(name, cfg, base=base) or base)["context"]

    def loaded(self):
        return self.proc is not None and self.proc.poll() is None

    def acquire(self):
        """Make sure llama-server runs and count a request in; returns its port. Raises LoadError."""
        with self.lock:
            self.active += 1
            self.last = time.monotonic()
            try:
                if not self.loaded():
                    self._start()
                return self.port
            except BaseException:
                self.active -= 1
                raise

    def release(self):
        with self.lock:
            self.active -= 1
            self.last = time.monotonic()

    def _start(self):
        if placement.tuning():
            raise LoadError(503, "tuning", "swarmbox-models tune is measuring the GPU: try again when it ends")
        cfg = self.now()
        name = cfg.model if cfg.model != "auto" else (
            catalogue.auto(engine.swarmbox_gpu.total_mb()) if engine.gpu_usable() and engine.server_bin("gpu") else catalogue.CPU_MODEL)
        try:
            be = backends.for_model(catalogue.MODELS.get(name))
        except backends.UnknownBackend as e:
            raise LoadError(503, "no_engine", "%s: %s" % (name, e)) from None
        if be.name != "llamacpp":
            if not be.supported():
                raise LoadError(503, "no_engine", "%s requires an NVIDIA Blackwell GPU (compute capability 12.0+)" % be.name)
            exe = be.server_bin("gpu")
            if not exe:
                raise LoadError(503, "no_engine", "%s engine is not installed: run `swarmbox-models engine update --backend %s`" % (be.name, be.name))
            device = "gpu"
        else:
            try:
                device, exe = engine.place(cfg.device)
            except engine.GpuError as e:
                raise LoadError(503, "no_engine", str(e)) from None
        path = catalogue.path(name, engine.models_dir())
        if not catalogue.downloaded(name, engine.models_dir()):
            raise LoadError(503, "no_model", "the model %s is not downloaded: run `swarmbox-models fetch %s`" % (name, name))
        pl = (placement.fitted_plan(name, cfg, exe, say=lambda m: self.log("%s: %s" % (name, m))) if (device == "gpu" and be.name == "llamacpp")
              else placement.plan_for(name, cfg, device=device))
        if not pl["fits"]:
            raise LoadError(503, "does_not_fit", "%s %s" % (name, pl["note"]))
        if self.on_plan and pl.get("projected"):
            try:
                self.on_plan()
            except OSError:
                pass
        ctx = pl["context"]
        if device == "gpu" and be.name == "llamacpp":
            need = pl["gpu_mb"] + LOAD_MARGIN_MB
            free = engine.swarmbox_gpu.free_mb()
            if free is None or free < need:
                raise LoadError(503, "gpu_busy", "the GPU has %s MB free and %s needs %d MB: free some, set models.device to cpu, "
                                "or give it less (Settings > Local models)" % ("no" if free is None else free, name, need))
        port = free_port()
        spec = be.spawn_spec(pl, exe, path, port, name)
        out = open(self.logfile, "ab") if self.logfile else subprocess.DEVNULL
        try:
            proc = subprocess.Popen(spec["argv"], stdin=subprocess.DEVNULL, stdout=out, stderr=subprocess.STDOUT,
                                    env=dict(os.environ, **spec["env"]), start_new_session=True)
        except BaseException:
            if spec.get("cleanup"):
                spec["cleanup"]()
            raise
        finally:
            if self.logfile:
                out.close()
        self.log("loading %s on the %s (context %d)" % (name, device.upper(), ctx))
        began = time.monotonic()
        wait = 0.02   # a quick look first (a small model is up at once), then every 0.2 s
        while time.monotonic() - began < LOAD_TIMEOUT:
            if proc.poll() is not None:
                if spec.get("cleanup"):
                    spec["cleanup"]()
                detail = ""
                if self.logfile:
                    try:
                        with open(self.logfile, "rb") as lf:
                            lf.seek(0, os.SEEK_END)
                            lf.seek(max(0, lf.tell() - 16384))
                            diag = be.diagnose_stderr(lf.read().decode("utf-8", "replace"))
                            detail = diag.get("detail") or ""
                    except OSError:
                        pass
                msg = "%s exited with %d while loading %s" % (be.label, proc.returncode, name)
                if detail:
                    msg += ": %s" % detail
                elif self.logfile:
                    msg += " (see %s)" % self.logfile
                raise LoadError(502, "load_failed", msg)
            if self._healthy(port):
                self.proc, self.port, self.device, self.name, self.plan, self.cleanup = proc, port, device, name, pl, spec.get("cleanup")
                if self.pidfile:
                    with open(self.pidfile, "w") as f:
                        f.write("%d\n" % proc.pid)
                self.log("loaded %s in %.1f s" % (name, time.monotonic() - began))
                return
            time.sleep(wait)
            wait = min(wait * 2, 0.2)
        self._kill(proc)
        if spec.get("cleanup"):
            spec["cleanup"]()
        raise LoadError(504, "load_timeout", "%s did not load within %d s" % (name, LOAD_TIMEOUT))

    @staticmethod
    def _healthy(port):
        try:
            c = http.client.HTTPConnection("127.0.0.1", port, timeout=2)
            c.request("GET", "/health")
            r = c.getresponse()
            ok = r.status == 200
            if ok:
                # Basalt answers 200 at once and loads behind it: {"loaded": false} until the model is in place
                try:
                    body = json.loads(r.read(65536) or b"{}")
                except ValueError:
                    body = {}
                ok = not (isinstance(body, dict) and body.get("loaded") is False)
            c.close()
            return ok
        except OSError:
            return False

    @staticmethod
    def _kill(proc):
        if proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(10)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait()

    def stop(self, why):
        with self.lock:
            if self.proc is not None:
                self._kill(self.proc)
                self.log("unloaded %s (%s)" % (self.name, why))
            if self.cleanup:
                try:
                    self.cleanup()
                except OSError:
                    pass
            self.proc = self.port = self.device = self.name = self.plan = self.cleanup = None
            if self.pidfile and os.path.exists(self.pidfile):
                os.unlink(self.pidfile)

    def kill_leftover(self):
        """A llama-server of a service that was killed hard (its pid file is still there): stop it, it holds the GPU memory."""
        if not self.pidfile:
            return
        try:
            with open(self.pidfile) as f:
                pid = int(f.read().strip())
            exe = os.path.basename(os.readlink("/proc/%d/exe" % pid))
            if exe.lstrip(".").startswith("llama-server"):   # the Nix program is a wrapper: .llama-server-wrapped runs
                os.kill(pid, 15)
                self.log("stopped the llama-server %d a previous service left" % pid)
        except (OSError, ValueError):
            pass
        try:
            os.unlink(self.pidfile)
        except OSError:
            pass

    def reap(self, now=None):
        """Stop llama-server when it has been idle for cfg.idle seconds (0: never). Returns True when it stopped it."""
        now = time.monotonic() if now is None else now
        limit = self.now().idle
        with self.lock:
            idle = self.proc is not None and self.active == 0 and limit > 0 and now - self.last >= limit
        if idle:
            self.stop("idle for %d s" % limit)
        return idle

    def status(self):
        loaded = self.loaded()
        name = self.name if loaded else self.model()
        return {"ok": True, "loaded": loaded, "model": name, "device": self.device if loaded else None, "context": self.context(name)}


def endpoint(cfg, port, backend):
    """What the endpoint file says (docs/local-models.md): any agent that speaks the OpenAI API can read it."""
    name = backend.model()
    out = {"url": "http://127.0.0.1:%d/v1" % port, "model": name, "context": backend.context(name), "output": catalogue.OUTPUT}
    try:   # the engine that serves the model, by name ("Basalt", "llama.cpp"): OpenCode shows it next to the model
        out["engine"] = backends.for_model(catalogue.MODELS.get(name)).label
    except backends.UnknownBackend:
        pass
    if placement.vision(name, backend.now()):   # OpenCode then sends the images it is given
        out["images"] = True
    return out


def write_endpoint(path, data):
    tmp = path + ".tmp.%d" % os.getpid()
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(tmp, "w") as f:
        json.dump(data, f)
        f.write("\n")
    os.replace(tmp, path)


HOP = {"connection", "keep-alive", "transfer-encoding", "te", "trailer", "upgrade", "proxy-authorization", "proxy-connection", "host",
       "content-length"}


def make_handler(backend, port):
    hosts = {"127.0.0.1:%d" % port, "localhost:%d" % port, "[::1]:%d" % port}

    class Handler(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"
        server_version = "swarmbox-models"

        def log_message(self, fmt, *args):
            pass

        def send_json(self, status, body):
            data = json.dumps(body).encode()
            self.send_response(status)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Connection", "close")
            self.end_headers()
            self.wfile.write(data)
            self.close_connection = True

        def error(self, status, code, message):
            self.send_json(status, {"error": {"code": code, "message": message, "type": "swarmbox_models"}})

        def handle_any(self):
            if self.headers.get("Host", "") not in hosts:
                return self.error(403, "bad_host", "only 127.0.0.1:%d is served" % port)
            path = self.path.split("?", 1)[0]
            if self.command == "GET" and path == "/health":
                return self.send_json(200, backend.status())
            if self.command == "GET" and path == "/v1/models":
                name = backend.model()
                return self.send_json(200, {"object": "list", "data": [{"id": name, "object": "model", "owned_by": "local-models"}]})
            if self.command == "POST" and path == "/admin/unload":
                backend.stop("asked")
                return self.send_json(200, {"ok": True})
            if not path.startswith("/v1/"):
                return self.error(404, "not_found", "no such route")
            length = self.headers.get("Content-Length")
            if self.headers.get("Transfer-Encoding"):
                return self.error(411, "length_required", "send a Content-Length")
            if length is not None and (not length.isdigit() or int(length) > MAX_BODY):
                return self.error(413, "too_large", "the body is limited to %d bytes" % MAX_BODY)
            body = self.rfile.read(int(length)) if length else b""
            try:
                bport = backend.acquire()
            except LoadError as e:
                return self.error(e.status, e.code, str(e))
            try:
                self.forward(bport, body)
            finally:
                backend.release()

        def forward(self, bport, body):
            headers = {k: v for k, v in self.headers.items() if k.lower() not in HOP}
            headers["Content-Length"] = str(len(body))
            c = http.client.HTTPConnection("127.0.0.1", bport, timeout=LOAD_TIMEOUT)
            try:
                c.request(self.command, self.path, body=body, headers=headers)
                r = c.getresponse()
            except OSError as e:
                c.close()
                return self.error(502, "engine_failed", "llama-server did not answer: %s" % e)
            try:
                self.send_response(r.status)
                for k, v in r.getheaders():
                    if k.lower() not in HOP:
                        self.send_header(k, v)
                self.send_header("Connection", "close")
                self.end_headers()
                self.close_connection = True
                while True:   # the answer has no length of ours: the end of the connection is its end; a stream goes out as it comes
                    chunk = r.read1(65536)
                    if not chunk:
                        break
                    self.wfile.write(chunk)
                    self.wfile.flush()
            except OSError:
                self.close_connection = True   # the client went away: the next request starts fresh
            finally:
                c.close()

        do_GET = do_POST = do_PUT = do_DELETE = handle_any

        def do_OPTIONS(self):
            self.error(405, "method_not_allowed", "no cross-origin requests")

    return Handler


class Server(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True


def serve(cfg, host, port, log, logfile=None, endpoint_file=None, pidfile=None):
    backend = Backend(cfg, log, logfile)
    backend.pidfile = pidfile
    backend.kill_leftover()
    httpd = Server((host, port), make_handler(backend, port or 0))
    real_port = httpd.server_address[1]
    if not port:   # a test asked for any port: the Host check follows the real one
        httpd.RequestHandlerClass = make_handler(backend, real_port)
    if endpoint_file:
        write_endpoint(endpoint_file, endpoint(cfg, real_port, backend))
        backend.on_plan = lambda: write_endpoint(endpoint_file, endpoint(cfg, real_port, backend))
    stop = threading.Event()

    def reaper():
        while not stop.wait(1 if backend.now().idle < 30 else 5):
            backend.reap()

    threading.Thread(target=reaper, daemon=True).start()
    log("listening on %s:%d" % (host, real_port))
    try:
        httpd.serve_forever()
    finally:
        stop.set()
        backend.stop("the service stops")
        httpd.server_close()
    return backend
