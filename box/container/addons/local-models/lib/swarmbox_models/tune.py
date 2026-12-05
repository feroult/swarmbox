"""`swarmbox-models tune NAME`: measure configurations of a model on this GPU and keep the fastest one that fits (params.py).

The plan (plan.py) is an estimate. Tuning starts from it and tries its neighbours, at the plan's context (the context is a choice of the
user, not a speed): the MoE layers whose experts stay in RAM (--n-cpu-moe: a few less, a few more), the physical batch (-ub 2048 or
1024) and MTP when the file has its head. Each one is started as its own llama-server (the service is unloaded first and refuses to load
while the tuning holds its lock), loaded, and asked twice the same long prompt with no prompt cache: the second answer gives the speed of
generation and of prefill (llama-server's timings). The GPU memory it took is the free memory before it minus the least free memory seen
while it ran (NVML), so a configuration that leaves less than the headroom free is not kept, whatever its speed.

The fastest by generation (then prefill) is kept as the model's parameters, with a record of the measure ("tuned"); a change by hand
drops the record.

It says what it does as it goes (Report): each step of each configuration (loading, reading the prompt, generating with its speed
live, measuring) and the GPU memory free; with --progress-json, also its whole state as `@tune {json}` lines for Settings. A
configuration is given up on as soon as it shows it cannot be the one: the GPU memory fills up (SPILL_FREE_MB: on WSL2 the driver then
pages it to RAM), the prompt takes minutes, or it generates far slower than the best so far. SIGTERM (Cancel in Settings) or Ctrl-C
stops it: its llama-server is stopped and nothing is kept. GPU only: on the CPU there is little to choose (the threads, plan.py).
"""
import fcntl
import http.client
import json
import os
import socket
import subprocess
import tempfile
import threading
import time

from . import backends, catalogue, engine, params, placement, plan, probe, server

MAX_CONFIGS, QUICK_CONFIGS, MAX_BACKOFF = 12, 4, 3
# Test-only: SWARMBOX_TEST_TUNE_TIME scales every wait and poll of a tuning below (1 in production): the tests run the real loop against
# a fake llama-server in a fraction of the time.
TIME = float(os.environ.get("SWARMBOX_TEST_TUNE_TIME") or 1)
SETTLE_S, SETTLE_MB = 20, 256   # between configurations: how long to wait for the GPU's memory to come back, and what counts as back
LOAD_TIMEOUT = 300
ASK_TIMEOUT = 600
MAX_TOKENS = 160
FIRST_TOKEN_S = 180      # a 4000-token prompt read slower than this: the configuration is given up on
SLOW_TPS = 5.0           # generating slower than this (or SLOW_SHARE of the best so far) after SLOW_AFTER_TOKENS: given up on
SLOW_SHARE = 0.25
SLOW_AFTER_TOKENS = 24   # ... or after SLOW_AFTER_S of generating
SLOW_AFTER_S = 4 * TIME
POLL_S = 0.5 * TIME        # how often a step checks the GPU memory, the speed and the process
SPILL_FREE_MB = 200      # the GPU this full: on WSL2 the driver pages the rest to RAM (5 tokens/s), elsewhere it fails to load
HEARTBEAT_S = 5          # a line for a person at least this often while a step lasts
JSON_S = 1.0             # the state for the page at most this often
# a prompt of about 4000 tokens, the kind an agent sends (code to read), the same for every configuration
PROMPT = "Read this code and say in one sentence what it does.\n\n" + "\n".join(
    "def step_%d(state, value):\n    total = state.get('total', 0) + value * %d\n    state['total'] = total\n    return total %% %d\n"
    % (i, i % 7 + 1, i + 3) for i in range(160))


class TuneError(RuntimeError):
    pass


class FatalModelError(TuneError):
    """The engine cannot load this model at all (unsupported architecture/tokenizer, broken GGUF): retrying other configs is pointless."""


class OomError(TuneError):
    """llama-server exited due to GPU or host RAM out-of-memory."""

    def __init__(self, message, kind="oom_gpu"):
        super().__init__(message)
        self.kind = kind


class FlagError(TuneError):
    """llama-server rejected a specific flag (mtp, fa, kv) for this model or engine."""

    def __init__(self, message, flag="unknown"):
        super().__init__(message)
        self.flag = flag


def describe(pl):
    """One line of a plan: where, the context, the experts in RAM, the batch, KV, MTP, the memory."""
    if not pl["fits"]:
        return "does not fit (%s)" % pl["note"]
    if pl["device"] == "cpu":
        return "CPU, %d tokens, %d threads, about %d MB of RAM" % (pl["context"], pl["threads"], pl["ram_mb"])
    if pl.get("engine") == "basalt":   # it places the experts itself, in what the GPU has free less the headroom
        return "GPU (Basalt), %d tokens, KV %s, %s %d MB" % (pl["context"], pl["kv"] if pl.get("kv_set") else "the model's",
                                                             "measured" if pl.get("measured") else "up to", pl["gpu_mb"])
    bits = ["GPU", "%d tokens" % pl["context"]]
    if pl["n_cpu_moe"]:
        bits.append("experts of %d layers in RAM" % pl["n_cpu_moe"])
    if pl["ngl"] is not None:
        bits.append("%d layers on the GPU" % pl["ngl"])
    bits += ["ub %d" % pl["ubatch"], "KV %s" % pl["kv"]]
    if pl["mtp"]:
        bits.append("MTP")
    bits.append("%s %d MB" % ("measured" if pl.get("measured") else "about", pl["gpu_mb"]))
    return ", ".join(bits)


def candidates(base, layout, total_mb, headroom_mb, quick=False):
    """The configurations to measure: the plan first, then its neighbours that the estimate does not rule out (it may be 1 GB off)."""
    moe = plan.is_moe(layout)
    n0 = base["n_cpu_moe"]
    ns = sorted({n for n in (n0, n0 - 1, n0 - 2, n0 + 2, n0 + 4) if 0 <= n <= layout["layers"]}, key=lambda n: (abs(n - n0), n)) if moe else [n0]
    mtps = [base["mtp"], not base["mtp"]] if layout["mtp_layers"] and base["ngl"] is None else [base["mtp"]]
    ubs = [base["ubatch"]] + [u for u in (2048, 1024) if u != base["ubatch"]]
    out, seen = [], set()
    for n in ns:
        for ub in ubs:
            for mtp in mtps:
                key = (n, ub, mtp)
                if key in seen:
                    continue
                seen.add(key)
                est = plan.gpu_mb(layout, base["context"], base["kv"], ub, n, base["ngl"], mtp)
                if est > total_mb - headroom_mb + 1024:
                    continue
                pl = dict(base, n_cpu_moe=n, ubatch=ub, batch=max(2048, 2 * ub), mtp=mtp, gpu_mb=round(est), note="",
                          threads=base["threads"] or (min(placement.threads(), plan.GPU_THREADS) if n else None))
                if not n and base["ngl"] is None:
                    pl["threads"] = None
                out.append(pl)
    return out[:QUICK_CONFIGS if quick else MAX_CONFIGS]


class Slow(TuneError):
    """A configuration given up on while it ran: it is too slow to be the one. `why`: ram (the GPU memory filled up), slow (it
    generates far too slowly) or prompt (reading the prompt takes minutes)."""

    def __init__(self, message, why="slow"):
        super().__init__(message)
        self.why = why


class Report:
    """What a tuning says as it goes: a line for a person on stderr at each step (and every HEARTBEAT_S while a step lasts), and, with
    `json_out`, the whole state as one line `@tune {json}` at most every JSON_S (what Settings > Local models draws)."""

    def __init__(self, log, json_out=False):
        self.log, self.json_out = log, json_out
        self.state = {"model": "", "context": 0, "total_mb": 0, "free_mb": None, "headroom_mb": 0, "configs": [], "current": None,
                      "phase": "starting", "phase_s": 0, "tokens": 0, "rate": None, "elapsed_s": 0, "eta_s": None, "best": None,
                      "done": False}
        self.began = time.monotonic()
        self.phase_began = self.began
        self.last_json = 0.0
        self.last_line = 0.0
        self.lock = threading.Lock()

    def say(self, msg):
        self.last_line = time.monotonic()
        self.log(msg)

    def phase(self, phase, line=None):
        with self.lock:
            self.state.update(phase=phase, tokens=0, rate=None)
            self.phase_began = time.monotonic()
        if line:
            self.say(line)
        self.emit(force=True)

    def config(self, i, **kv):
        with self.lock:
            self.state["configs"][i].update(kv)

    def emit(self, force=False):
        now = time.monotonic()
        with self.lock:
            s = self.state
            s["elapsed_s"] = round(now - self.began)
            s["phase_s"] = round(now - self.phase_began)
            done = [c for c in s["configs"] if c.get("secs")]
            left = sum(1 for c in s["configs"] if c["state"] in ("waiting", "running"))
            s["eta_s"] = round(sum(c["secs"] for c in done) / len(done) * left) if done and left else None
            if not self.json_out or (not force and now - self.last_json < JSON_S):
                return
            self.last_json = now
            line = "@tune " + json.dumps(s, separators=(",", ":"))
        self.log(line)

    def beat(self):
        """While a step lasts: the state for the page, and a line for a person now and then."""
        self.emit()
        now = time.monotonic()
        if now - self.last_line >= HEARTBEAT_S:
            s = self.state
            what = {"checking": "checking what fits", "loading": "loading the model", "prompt": "reading the prompt", "generating": "generating",
                    "measuring": "measuring"}.get(s["phase"], s["phase"])
            rate = ", %.0f tokens/s" % s["rate"] if s["rate"] else ""
            free = ", %d MB of GPU memory free" % s["free_mb"] if s["free_mb"] is not None else ""
            self.say("config %d/%d: %s, %d s%s%s" % (s["current"] + 1, len(s["configs"]), what, s["phase_s"], rate, free))


def probe_candidates(base, layout, options, quick=False):
    """The configurations to measure from what llama.cpp projects to fit (probe.search): for each batch that fits, its fewest layers
    of experts in RAM and one or two more (a little slower, more room), with and without MTP when the file has it; the likely fastest
    first."""
    out, seen = [], set()
    moe = plan.is_moe(layout)
    for o in sorted(options, key=lambda o: (o["n_cpu_moe"], -(10**9 if o.get("ngl") is None else o["ngl"]), -o["ubatch"])):
        ngl = o.get("ngl")
        kv = o.get("kv", base["kv"])
        mtps = [True, False] if (layout["mtp_layers"] and ngl is None) else [False]
        steps = (0, 1, 2) if moe else (0,)
        for k, d in enumerate(steps):
            n = min(o["n_cpu_moe"] + d, layout["layers"])
            for mtp in mtps:
                key = (n, o["ubatch"], mtp, ngl, kv)
                if key in seen:
                    continue
                seen.add(key)
                mb = o["projection"]["total"] if d == 0 and not mtp and o["projection"] else None
                pl = dict(base, n_cpu_moe=n, ubatch=o["ubatch"], batch=max(2048, 2 * o["ubatch"]), mtp=mtp, ngl=ngl, kv=kv, note="",
                          gpu_mb=mb, threads=min(placement.threads(), plan.GPU_THREADS) if (n or ngl is not None) else None)
                out.append((k, pl))
    out.sort(key=lambda x: x[0])   # every batch's best first, then the ones with more room
    return [pl for _, pl in out][:QUICK_CONFIGS if quick else MAX_CONFIGS]


_KV_RANK = {"q4_0": 0, "q8_0": 1, "f16": 2}


def _config_key(pl):
    return (pl["context"], pl["n_cpu_moe"], pl["ubatch"], pl["mtp"], pl["ngl"], pl["kv"])


def _dominated_by_oom(pl, oom_bounds):
    """True when `pl` uses at least as much GPU memory as a config that already hit GPU OOM / VRAM spill."""
    pl_ngl = 10**9 if pl["ngl"] is None else pl["ngl"]
    pl_kv = _KV_RANK.get(pl["kv"], 1)
    for bad in oom_bounds:
        bad_ngl = 10**9 if bad["ngl"] is None else bad["ngl"]
        bad_kv = _KV_RANK.get(bad["kv"], 1)
        if (pl["context"] >= bad["context"] and pl["n_cpu_moe"] <= bad["n_cpu_moe"] and pl["ubatch"] >= bad["ubatch"]
                and pl_ngl >= bad_ngl and pl_kv >= bad_kv and int(bool(pl["mtp"])) >= int(bool(bad["mtp"]))):
            return True
    return False


def _backoff_configs(configs, layout, keep, seen, limit=MAX_BACKOFF):
    """Lighter fallback configurations when every planned one hit GPU OOM / VRAM spill."""
    if not configs:
        return []
    moe = plan.is_moe(layout)
    layers = layout["layers"]
    # Start from the lightest config tried so far
    lightest = min(configs, key=lambda c: (-c["n_cpu_moe"], 10**9 if c["ngl"] is None else c["ngl"],
                                           _KV_RANK.get(c["kv"], 1), c["ubatch"], int(bool(c["mtp"]))))
    out = []

    def add(pl):
        k = _config_key(pl)
        if k in seen or len(out) >= limit:
            return
        seen.add(k)
        out.append(pl)

    # 1. Disable MTP if it was on
    if lightest["mtp"]:
        add(dict(lightest, mtp=False))
    # 2. Push more MoE experts to RAM (if MoE and room left)
    if moe and lightest["n_cpu_moe"] < layers:
        step = max(2, layers // 8)
        n_mid = min(layers, lightest["n_cpu_moe"] + step)
        add(dict(lightest, n_cpu_moe=n_mid, mtp=False, threads=min(placement.threads(), plan.GPU_THREADS)))
        if n_mid < layers:
            add(dict(lightest, n_cpu_moe=layers, mtp=False, threads=min(placement.threads(), plan.GPU_THREADS)))
    # 3. Shrink physical batch (-ub)
    for ub in (512, 256, 128):
        if ub < lightest["ubatch"]:
            add(dict(lightest, ubatch=ub, batch=max(2048, 2 * ub), mtp=False))
    # 4. Drop KV cache to q4_0 if not pinned by the user
    if not keep.get("kv") and lightest["kv"] != "q4_0":
        add(dict(lightest, kv="q4_0", ubatch=min(lightest["ubatch"], 512), batch=max(2048, 2 * min(lightest["ubatch"], 512)), mtp=False))
    # 5. Dense model: offload fewer layers to GPU (-ngl)
    if not moe and layers > 1:
        cur_ngl = layers if lightest["ngl"] is None else lightest["ngl"]
        for frac in (0.75, 0.5):
            ngl = max(1, int(cur_ngl * frac))
            if ngl < cur_ngl:
                add(dict(lightest, ngl=ngl, mtp=False, threads=min(placement.threads(), plan.GPU_THREADS)))
    return out


def _post(port, body, timeout):
    c = http.client.HTTPConnection("127.0.0.1", port, timeout=timeout)
    try:
        c.request("POST", "/v1/chat/completions", body=json.dumps(body), headers={"Content-Type": "application/json"})
        r = c.getresponse()
        data = r.read()
        if r.status != 200:
            raise TuneError("llama-server answered %d" % r.status)
        return json.loads(data)
    finally:
        c.close()


def _stream(port, body, rep, floor_tps, check):
    """The warm-up, streamed: the time to the first token (the prompt being read) and the tokens as they come, so that the page sees
    the speed live and a configuration far too slow is given up on (Slow) instead of being waited for. The answer is read by a thread;
    this one checks the GPU memory and the speed every half second."""
    c = http.client.HTTPConnection("127.0.0.1", port, timeout=ASK_TIMEOUT)
    got = {"n": 0, "first": None, "end": False, "error": None}

    def read():
        try:
            c.request("POST", "/v1/chat/completions", body=json.dumps(dict(body, stream=True)),
                      headers={"Content-Type": "application/json"})
            r = c.getresponse()
            if r.status != 200:
                raise TuneError("llama-server answered %d" % r.status)
            for line in r:
                line = line.strip()
                if not line.startswith(b"data:"):
                    continue
                data = line[5:].strip()
                if data == b"[DONE]":
                    break
                try:
                    ev = json.loads(data)
                except ValueError:
                    continue
                delta = ((ev.get("choices") or [{}])[0] or {}).get("delta") or {}
                if delta.get("content") or delta.get("reasoning_content"):
                    if got["first"] is None:
                        got["first"] = time.monotonic()
                    got["n"] += 1
        except Exception as e:   # noqa: BLE001 (handed to the thread that waits)
            got["error"] = e
        finally:
            got["end"] = True

    reader = threading.Thread(target=read, daemon=True)
    reader.start()
    rep.phase("prompt")
    began = time.monotonic()
    try:
        while not got["end"]:
            reader.join(POLL_S)
            check()
            now = time.monotonic()
            n, first = got["n"], got["first"]
            if first is None:
                if now - began > FIRST_TOKEN_S:
                    raise Slow("reading the prompt took more than %d s" % FIRST_TOKEN_S, "prompt")
            else:
                if rep.state["phase"] != "generating":
                    rep.phase("generating")
                rate = (n - 1) / (now - first) if n > 1 and now > first else None
                with rep.lock:
                    rep.state.update(tokens=n, rate=round(rate, 1) if rate else None)
                if rate is not None and (n >= SLOW_AFTER_TOKENS or now - first >= SLOW_AFTER_S) and rate < floor_tps:
                    raise Slow("only %.1f tokens/s: its memory went to RAM, or the CPU does the work" % rate)
            rep.beat()
        if got["error"] is not None:
            e = got["error"]
            raise e if isinstance(e, TuneError) else TuneError("it did not answer (%s)" % e)
    finally:
        sock = c.sock
        if sock is not None:   # a reader still waiting gets its end now
            try:
                sock.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass
        c.close()


def _read_tail(f, limit=32768):
    try:
        f.flush()
        f.seek(0, os.SEEK_END)
        size = f.tell()
        f.seek(max(0, size - limit))
        return f.read().decode("utf-8", "replace")
    except OSError:
        return ""


def measure(pl, exe, path, name, free0, rep, floor_tps, backend=None):
    """{gen_tps, prefill_tps, gpu_mb, load_s} of one configuration, or raises TuneError / FatalModelError / OomError / FlagError / Slow."""
    be = backend or backends.for_model(catalogue.MODELS.get(name) or path)
    port = server.free_port()
    spec = be.spawn_spec(pl, exe, path, port, name)
    errf = tempfile.TemporaryFile()
    # both streams: Basalt says why it stopped on its standard output ("[server] error: ...")
    proc = subprocess.Popen(spec["argv"], stdin=subprocess.DEVNULL, stdout=errf, stderr=subprocess.STDOUT,
                            env=dict(os.environ, **spec["env"]), start_new_session=True)
    low = [free0]
    spilled = []
    done = threading.Event()

    def watch():
        while not done.wait(POLL_S / 2):
            f = engine.swarmbox_gpu.free_mb()
            if f is None:
                continue
            low[0] = min(low[0], f)
            with rep.lock:
                rep.state["free_mb"] = f
            if f < SPILL_FREE_MB and not spilled:
                spilled.append(f)

    def check():
        if spilled:
            raise Slow("the GPU memory filled up (%d MB free): the driver moves the rest to RAM, which is very slow" % spilled[0], "ram")
        if proc.poll() is not None:
            diag = be.diagnose_stderr(_read_tail(errf))
            if diag["fatal"]:
                raise FatalModelError("%s cannot load %s: %s (the engine may need a newer %s)" % (be.label, name, diag["detail"], be.label))
            if diag["kind"] == "oom_gpu":
                raise OomError("GPU out of memory: %s" % diag["detail"] if diag["detail"] else "GPU out of memory", kind="oom_gpu")
            if diag["kind"] == "oom_ram":
                raise OomError("RAM out of memory: %s" % diag["detail"] if diag["detail"] else "RAM out of memory", kind="oom_ram")
            if diag["kind"] == "flag":
                raise FlagError(diag["detail"] or "flag rejected by %s" % be.label, flag=diag["flag"])
            if diag["detail"]:
                raise TuneError("%s exited with %d: %s" % (be.label, proc.returncode, diag["detail"]))
            raise TuneError("%s exited with %d" % (be.label, proc.returncode))

    t = threading.Thread(target=watch, daemon=True)
    t.start()
    try:
        rep.phase("loading")
        began = time.monotonic()
        while not server.Backend._healthy(port):
            check()
            if time.monotonic() - began > LOAD_TIMEOUT:
                raise TuneError("it did not load within %d s" % LOAD_TIMEOUT)
            rep.beat()
            time.sleep(0.2 * TIME)
        load_s = time.monotonic() - began
        check()
        rep.say("config %d/%d: loaded in %.0f s, %d MB of GPU memory taken" % (rep.state["current"] + 1, len(rep.state["configs"]),
                                                                              load_s, max(free0 - low[0], 0)))
        body = {"model": name, "messages": [{"role": "user", "content": PROMPT}], "max_tokens": MAX_TOKENS, "temperature": 0,
                "cache_prompt": False}
        try:
            _stream(port, body, rep, floor_tps, check)   # warms the GPU up, and gives up early on a slow one
        except (OSError, ValueError) as e:
            check()
            raise TuneError("it did not answer (%s)" % e) from None
        check()
        rep.phase("measuring")
        box = {}

        # another first line: an engine that keeps the warm-up's prompt in its slot (Basalt) reads this one again too
        again = dict(body, stream=False, messages=[{"role": "user", "content": "Again. " + PROMPT}])

        def ask():
            try:
                box["timings"] = _post(port, again, ASK_TIMEOUT).get("timings") or {}
            except (OSError, ValueError, TuneError) as e:
                box["error"] = e

        asker = threading.Thread(target=ask, daemon=True)
        asker.start()
        while asker.is_alive():
            asker.join(POLL_S)
            check()
            rep.beat()
        if "error" in box:
            raise TuneError("it did not answer (%s)" % box["error"])
        timings = box.get("timings") or {}
        gen, pre = timings.get("predicted_per_second"), timings.get("prompt_per_second")
        if not isinstance(gen, (int, float)) or not isinstance(pre, (int, float)):
            raise TuneError("%s gave no timings" % be.label)
        f = engine.swarmbox_gpu.free_mb()
        if f is not None:
            low[0] = min(low[0], f)
        return {"gen_tps": round(float(gen), 1), "prefill_tps": round(float(pre)), "gpu_mb": max(free0 - low[0], 0),
                "load_s": round(load_s)}
    finally:
        done.set()
        t.join(1)
        server.Backend._kill(proc)
        errf.close()
        if spec.get("cleanup"):
            try:
                spec["cleanup"]()
            except OSError:
                pass


def settle(free0, rep, wait_s=SETTLE_S):
    """Wait until the GPU has the memory of the configuration before back (free0 less a little): a driver that gives it back late would
    make the next one look as if it filled the GPU."""
    end = time.monotonic() + wait_s
    while True:
        f = engine.swarmbox_gpu.free_mb()
        if f is None or f >= free0 - SETTLE_MB:
            return
        if time.monotonic() >= end:
            rep.say("note: the GPU has %d MB free, %d less than at the start: something else took it, or the driver keeps it" % (f, free0 - f))
            return
        time.sleep(POLL_S / 2)


def run(name, cfg, log, quick=False, unload=None, json_out=False):
    """Tune `name` (see the module's docstring) and keep the best; returns it ({plan, gen_tps, prefill_tps, gpu_mb}). Raises TuneError.
    Stopped by SIGTERM or Ctrl-C (KeyboardInterrupt): the llama-server it runs is stopped and nothing is kept."""
    try:
        be = backends.for_model(catalogue.MODELS.get(name))
    except backends.UnknownBackend as e:
        raise TuneError("%s: %s" % (name, e)) from None
    if be.name == "llamacpp":
        try:
            device, exe = engine.place(cfg.device)
        except engine.GpuError as e:
            raise TuneError(str(e)) from None
    else:   # an engine that places the model itself (Basalt): one run at the settings measures it
        if not be.supported():
            raise TuneError("%s runs on %s, which needs an NVIDIA RTX 50-series GPU (compute capability 12.0 or newer)" % (name, be.label))
        device, exe = "gpu", be.server_bin("gpu")
        if not exe:
            raise TuneError("%s runs on %s, which is not installed: run `swarmbox-models engine update --backend %s`"
                            % (name, be.label, be.name))
    if device != "gpu":
        raise TuneError("tuning measures on the GPU, and %s runs on the CPU here" % name)
    folder = engine.models_dir()
    path = catalogue.path(name, folder)
    if not catalogue.downloaded(name, folder):
        raise TuneError("%s is not downloaded: run `swarmbox-models fetch %s`" % (name, name))
    os.makedirs(os.path.dirname(placement.tune_lock_path()), mode=0o700, exist_ok=True)
    lock = open(placement.tune_lock_path(), "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        lock.close()
        raise TuneError("a tuning runs already") from None
    rep = Report(log, json_out)
    try:
        if unload:
            rep.phase("unloading", "unloading the model of the service")
            unload()
        total = engine.swarmbox_gpu.total_mb()
        headroom = placement.headroom(folder)
        own = params.of(folder, name)
        keep = {k: own[k] for k in ("context", "kv") if k in own}
        base = placement.plan_for(name, cfg, device="gpu", folder=folder, override=keep)
        if not base["fits"] or total is None:
            raise TuneError("%s %s" % (name, base["note"] or "does not fit"))
        layout = placement.layout_of(name, folder)
        configs, fit_rows, context_note = None, [], ""
        fitter = probe.fitter(exe) if be.name == "llamacpp" else None
        if fitter:
            rep.phase("checking", "checking with llama.cpp what fits on the GPU (its own projection, nothing is loaded)")
            fixed_ctx = keep.get("context") or (cfg.context if isinstance(cfg.context, int) else None)
            budget = total - headroom

            def said(ctx, row):
                def what(n, more):
                    if n is not None:
                        return "all on the GPU" if n == 0 else "experts of %d layers in RAM" % n
                    return "experts of more than %d layers in RAM (much slower)" % more if more is not None else "does not fit"
                fits = any(n is not None or more is not None for _, n, more, _ in row)
                compute = max((p["compute"] for _, _, _, p in row if p), default=0)
                rep.say("at %d tokens: %s%s" % (ctx, ", ".join("-ub %d: %s" % (ub, what(n, more)) for ub, n, more, _ in row),
                                                "" if fits else " (compute buffer up to %d MB)" % compute))
                with rep.lock:
                    fit_rows.append({"context": ctx, "options": [{"ubatch": ub, "n_cpu_moe": n, "more_than": more,
                                                                  "mb": p["total"] if p and n is not None else None}
                                                                 for ub, n, more, p in row]})
                rep.emit(force=True)

            cache = {}
            try:
                found = probe.search(fitter, path, base, layout, budget, fixed_ctx, probe.UBATCHES, cache, said, fixed_kv=keep.get("kv"))
            except probe.ProbeError as e:
                raise TuneError("llama.cpp cannot load %s: %s (the engine may need a newer llama.cpp)" % (name, e)) from None
            if found is not None:
                if not found["options"]:
                    raise TuneError("%s does not fit in %d MB of GPU memory with %d MB left free, even with every expert in RAM at "
                                    "%d tokens (llama.cpp's projection): lower the headroom, or the context" % (name, total, headroom,
                                                                                                                found["context"]))
                if found["context"] != base["context"]:
                    context_note = ("at %d tokens it does not fit well (its compute buffer grows with the context): tuning at %d tokens; "
                                    "set Context to choose another" % (base["context"], found["context"]))
                    rep.say("note: " + context_note)
                base = dict(base, context=found["context"], kv=found.get("kv", base["kv"]))
                configs = probe_candidates(base, layout, found["options"], quick)
                for pl in configs:
                    if pl["gpu_mb"] is None:
                        p = probe.project(fitter, path, pl, cache)
                        pl["gpu_mb"] = p["total"] if p else round(plan.gpu_mb(layout, pl["context"], pl["kv"], pl["ubatch"],
                                                                            pl["n_cpu_moe"], pl["ngl"], pl["mtp"]))
                # MTP adds its own layer and a draft context: drop what it pushes past the budget
                configs = [pl for pl in configs if pl["gpu_mb"] <= budget] or configs[:1]
        if configs is None and be.name != "llamacpp":
            configs = [dict(base, n_cpu_moe=0, ngl=None, mtp=False)]
        if configs is None:
            configs = candidates(base, layout, total, headroom, quick)
        with rep.lock:
            rep.state.update(fit=fit_rows, context_note=context_note)
        time.sleep(2 * POLL_S)   # what the service gave back is free now
        free0 = engine.swarmbox_gpu.free_mb()
        if free0 is None:
            raise TuneError("the GPU's free memory cannot be read (NVML)")

        def _cfg_entry(pl):
            return {"desc": describe(pl), "n_cpu_moe": pl["n_cpu_moe"], "ubatch": pl["ubatch"], "mtp": pl["mtp"],
                    "ngl": pl["ngl"], "kv": pl["kv"], "est_mb": pl["gpu_mb"], "state": "waiting"}

        rep.state.update(model=name, context=base["context"], total_mb=total, free_mb=free0, headroom_mb=headroom,
                         configs=[_cfg_entry(pl) for pl in configs])
        rep.say("tuning %s: %d configurations at %d tokens, %d MB free of %d, %d MB to be left free; each loads the model and reads a "
                "prompt of about 4000 tokens twice" % (name, len(configs), base["context"], free0, total, headroom))
        if free0 < total - headroom - 1024:
            rep.say("note: %d MB of the GPU is taken by something else (a game, the desktop): the measures leave it out" % (total - free0))
        best = None
        seen = {_config_key(pl) for pl in configs}
        oom_bounds = []
        disabled_flags = set()
        backed_off = be.name != "llamacpp"   # the lighter fallbacks are llama.cpp's flags
        i = 0
        while True:
            if i >= len(configs):
                if best is None and oom_bounds and not quick and not backed_off:
                    backed_off = True
                    extra_list = _backoff_configs(configs, layout, keep, seen)
                    if extra_list:
                        rep.say("all planned configurations ran out of GPU memory: trying %d lighter fallback%s"
                                % (len(extra_list), "" if len(extra_list) == 1 else "s"))
                        for extra in extra_list:
                            configs.append(extra)
                            with rep.lock:
                                rep.state["configs"].append(_cfg_entry(extra))
                        rep.emit(force=True)
                        continue
                break
            pl = configs[i]
            tag = "config %d/%d" % (i + 1, len(configs))
            if "mtp" in disabled_flags and pl["mtp"]:
                rep.config(i, state="skipped", note="skipped: MTP is not supported by this model")
                rep.say("%s: skipped (MTP is not supported by this model)" % tag)
                rep.emit(force=True)
                i += 1
                continue
            if oom_bounds and _dominated_by_oom(pl, oom_bounds):
                rep.config(i, state="skipped", note="skipped: heavier than an out-of-memory configuration")
                rep.say("%s: skipped (heavier than an out-of-memory configuration)" % tag)
                rep.emit(force=True)
                i += 1
                continue
            with rep.lock:
                rep.state["current"] = i
            rep.config(i, state="running")
            rep.say("%s: %s" % (tag, describe(pl)))
            began = time.monotonic()
            floor = max(SLOW_TPS, best["gen_tps"] * SLOW_SHARE) if best else SLOW_TPS
            if i and any(c["state"] in ("ok", "over", "slow", "failed") for c in rep.state["configs"][:i]):
                settle(free0, rep)
            try:
                got = measure(pl, exe, path, name, free0, rep, floor, backend=be)
            except FatalModelError as e:
                rep.config(i, state="failed", note=str(e), secs=round(time.monotonic() - began))
                for j in range(i + 1, len(configs)):
                    rep.config(j, state="skipped", note="skipped: model cannot be loaded by this engine")
                with rep.lock:
                    rep.state["current"] = None
                rep.say("%s: %s" % (tag, e))
                rep.emit(force=True)
                raise TuneError(str(e)) from None
            except FlagError as e:
                rep.config(i, state="failed", note=str(e), secs=round(time.monotonic() - began))
                rep.say("%s: %s" % (tag, e))
                extra = None
                if e.flag == "mtp" and pl["mtp"]:
                    disabled_flags.add("mtp")
                    cand = dict(pl, mtp=False)
                    if _config_key(cand) not in seen:
                        extra = cand
                elif e.flag == "kv" and pl["kv"] != "f16" and not keep.get("kv"):
                    cand = dict(pl, kv="f16")
                    if _config_key(cand) not in seen:
                        extra = cand
                if extra is not None:
                    seen.add(_config_key(extra))
                    configs.append(extra)
                    with rep.lock:
                        rep.state["configs"].append(_cfg_entry(extra))
                rep.emit(force=True)
                i += 1
                continue
            except OomError as e:
                rep.config(i, state="failed", note=str(e), secs=round(time.monotonic() - began))
                rep.say("%s: %s" % (tag, e))
                if e.kind == "oom_gpu":
                    oom_bounds.append(pl)
                rep.emit(force=True)
                i += 1
            except Slow as e:
                rep.config(i, state="slow", why=e.why, note=str(e), secs=round(time.monotonic() - began))
                rep.say("%s: given up: %s" % (tag, e))
                if e.why == "ram":
                    oom_bounds.append(pl)
                rep.emit(force=True)
                i += 1
            except TuneError as e:
                rep.config(i, state="failed", note=str(e), secs=round(time.monotonic() - began))
                rep.say("%s: %s" % (tag, e))
                rep.emit(force=True)
                i += 1
            else:
                # Basalt keeps the headroom free itself (its VRAM reserve): what it takes up to it is its expert cache
                ok = got["gpu_mb"] <= total - headroom or be.name != "llamacpp"
                rep.config(i, state="ok" if ok else "over", gen_tps=got["gen_tps"], prefill_tps=got["prefill_tps"], gpu_mb=got["gpu_mb"],
                           secs=round(time.monotonic() - began), note="" if ok else "leaves less than the headroom")
                rep.say("%s: %.1f tokens/s, prefill %d tokens/s, %d MB of GPU memory%s"
                        % (tag, got["gen_tps"], got["prefill_tps"], got["gpu_mb"], "" if ok else ": leaves less than the headroom"))
                if ok and (best is None or (got["gen_tps"], got["prefill_tps"]) > (best["gen_tps"], best["prefill_tps"])):
                    best = dict(got, plan=dict(pl, gpu_mb=got["gpu_mb"], measured=True))
                    with rep.lock:
                        rep.state["best"] = i
                    rep.say("%s: the fastest so far" % tag)
                rep.emit(force=True)
                i += 1
        with rep.lock:
            rep.state["current"] = None
        if best is None:
            raise TuneError("no configuration of %s loaded and fit with %d MB left free" % (name, headroom))
        pl = best["plan"]
        changes = {"context": pl["context"], "ubatch": pl["ubatch"] if be.name == "llamacpp" else None,
                   "kv": keep.get("kv") or (pl["kv"] if pl["kv"] != "q8_0" and be.name == "llamacpp" else None),
                   "n_cpu_moe": pl["n_cpu_moe"] if plan.is_moe(layout) else None,
                   "mtp": ("on" if pl["mtp"] else "off") if layout["mtp_layers"] else None}
        params.update(folder, name, changes, tuned={"at": time.strftime("%Y-%m-%d"), "gpu_total_mb": total, "gen_tps": best["gen_tps"],
                                                   "prefill_tps": best["prefill_tps"], "gpu_mb": best["gpu_mb"], "context": pl["context"],
                                                   "configs": len(configs), "headroom_mb": headroom})
        with rep.lock:
            rep.state["done"] = True
        rep.phase("done")
        return best
    except (KeyboardInterrupt, SystemExit):
        with rep.lock:
            rep.state.update(current=None, cancelled=True)
            for c in rep.state["configs"]:
                if c["state"] == "running":
                    c["state"] = "cancelled"
        rep.phase("cancelled", "cancelled: nothing was changed")
        raise
    finally:
        lock.close()
