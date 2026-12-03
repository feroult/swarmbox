"""`swarmbox-models tune NAME`: measure configurations of a model on this GPU and keep the fastest one that fits (params.py).

The plan (plan.py) is an estimate. Tuning starts from it and tries its neighbours, at the plan's context (the context is a choice of the
user, not a speed): the MoE layers whose experts stay in RAM (--n-cpu-moe: a few less, a few more), the physical batch (-ub 2048 or
1024) and MTP when the file has its head. Each one is started as its own llama-server (the service is unloaded first and refuses to load
while the tuning holds its lock), loaded, and asked twice the same long prompt with no prompt cache: the second answer gives the speed of
generation and of prefill (llama-server's timings). The GPU memory it took is the free memory before it minus the least free memory seen
while it ran (NVML), so a configuration that leaves less than the headroom free is not kept, whatever its speed.

The fastest by generation (then prefill) is kept as the model's parameters, with a record of the measure ("tuned"); a change by hand
drops the record. GPU only: on the CPU there is little to choose (the threads, plan.py).
"""
import fcntl
import http.client
import json
import os
import subprocess
import threading
import time

from . import catalogue, engine, params, placement, plan, server

MAX_CONFIGS, QUICK_CONFIGS = 12, 4
LOAD_TIMEOUT = 300
ASK_TIMEOUT = 600
MAX_TOKENS = 160
# a prompt of about 4000 tokens, the kind an agent sends (code to read), the same for every configuration
PROMPT = "Read this code and say in one sentence what it does.\n\n" + "\n".join(
    "def step_%d(state, value):\n    total = state.get('total', 0) + value * %d\n    state['total'] = total\n    return total %% %d\n"
    % (i, i % 7 + 1, i + 3) for i in range(160))


class TuneError(RuntimeError):
    pass


def describe(pl):
    """One line of a plan: where, the context, the experts in RAM, the batch, KV, MTP, the memory."""
    if not pl["fits"]:
        return "does not fit (%s)" % pl["note"]
    if pl["device"] == "cpu":
        return "CPU, %d tokens, %d threads, about %d MB of RAM" % (pl["context"], pl["threads"], pl["ram_mb"])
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


def measure(pl, exe, path, name, free0):
    """{gen_tps, prefill_tps, gpu_mb} of one configuration, or raises TuneError (it did not load, or did not answer)."""
    port = server.free_port()
    argv = plan.argv(pl, exe, path, port, name)
    proc = subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                            env=dict(os.environ, **engine.env("gpu")), start_new_session=True)
    low = [free0]
    done = threading.Event()

    def watch():
        while not done.wait(0.25):
            f = engine.swarmbox_gpu.free_mb()
            if f is not None:
                low[0] = min(low[0], f)

    t = threading.Thread(target=watch, daemon=True)
    t.start()
    try:
        began = time.monotonic()
        while not server.Backend._healthy(port):
            if proc.poll() is not None:
                raise TuneError("it did not load (llama-server exited with %d)" % proc.returncode)
            if time.monotonic() - began > LOAD_TIMEOUT:
                raise TuneError("it did not load within %d s" % LOAD_TIMEOUT)
            time.sleep(0.2)
        body = {"model": name, "messages": [{"role": "user", "content": PROMPT}], "max_tokens": MAX_TOKENS, "temperature": 0,
                "cache_prompt": False, "stream": False}
        timings = {}
        for _ in range(2):   # the first warms the GPU up; the second is the measure
            try:
                timings = _post(port, body, ASK_TIMEOUT).get("timings") or {}
            except (OSError, ValueError) as e:
                raise TuneError("it did not answer (%s)" % e) from None
        gen, pre = timings.get("predicted_per_second"), timings.get("prompt_per_second")
        if not isinstance(gen, (int, float)) or not isinstance(pre, (int, float)):
            raise TuneError("llama-server gave no timings")
        f = engine.swarmbox_gpu.free_mb()
        if f is not None:
            low[0] = min(low[0], f)
        return {"gen_tps": round(float(gen), 1), "prefill_tps": round(float(pre)), "gpu_mb": max(free0 - low[0], 0)}
    finally:
        done.set()
        t.join(1)
        server.Backend._kill(proc)


def run(name, cfg, log, quick=False, unload=None):
    """Tune `name` (see the module's docstring) and keep the best; returns it ({plan, gen_tps, prefill_tps, gpu_mb}). Raises TuneError."""
    try:
        device, exe = engine.place(cfg.device)
    except engine.GpuError as e:
        raise TuneError(str(e)) from None
    if device != "gpu":
        raise TuneError("tuning measures on the GPU, and %s runs on the CPU here" % name)
    folder = engine.models_dir()
    path = catalogue.path(name, folder)
    if not os.path.isfile(path):
        raise TuneError("%s is not downloaded: run `swarmbox-models fetch %s`" % (name, name))
    os.makedirs(os.path.dirname(placement.tune_lock_path()), mode=0o700, exist_ok=True)
    lock = open(placement.tune_lock_path(), "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        lock.close()
        raise TuneError("a tuning runs already") from None
    try:
        if unload:
            unload()
        total = engine.swarmbox_gpu.total_mb()
        headroom = placement.headroom(folder)
        own = params.of(folder, name)
        keep = {k: own[k] for k in ("context", "kv") if k in own}
        base = placement.plan_for(name, cfg, device="gpu", folder=folder, override=keep)
        if not base["fits"] or total is None:
            raise TuneError("%s %s" % (name, base["note"] or "does not fit"))
        layout = placement.layout_of(name, folder)
        configs = candidates(base, layout, total, headroom, quick)
        time.sleep(1)   # what the service gave back is free now
        free0 = engine.swarmbox_gpu.free_mb()
        if free0 is None:
            raise TuneError("the GPU's free memory cannot be read (NVML)")
        log("tuning %s: %d configurations at %d tokens, %d MB free of %d, %d MB to be left free"
            % (name, len(configs), base["context"], free0, total, headroom))
        best = None
        for i, pl in enumerate(configs, 1):
            log("config %d/%d: %s" % (i, len(configs), describe(pl)))
            try:
                got = measure(pl, exe, path, name, free0)
            except TuneError as e:
                log("config %d/%d: %s" % (i, len(configs), e))
                continue
            ok = got["gpu_mb"] <= total - headroom
            log("config %d/%d: %.1f tokens/s, prefill %d tokens/s, %d MB of GPU memory%s"
                % (i, len(configs), got["gen_tps"], got["prefill_tps"], got["gpu_mb"], "" if ok else ": leaves less than the headroom"))
            if ok and (best is None or (got["gen_tps"], got["prefill_tps"]) > (best["gen_tps"], best["prefill_tps"])):
                best = dict(got, plan=dict(pl, gpu_mb=got["gpu_mb"], measured=True))
        if best is None:
            raise TuneError("no configuration of %s loaded and fit with %d MB left free" % (name, headroom))
        pl = best["plan"]
        changes = {"context": pl["context"], "ubatch": pl["ubatch"], "kv": keep.get("kv"),
                   "n_cpu_moe": pl["n_cpu_moe"] if plan.is_moe(layout) else None,
                   "mtp": ("on" if pl["mtp"] else "off") if layout["mtp_layers"] else None}
        params.update(folder, name, changes, tuned={"at": time.strftime("%Y-%m-%d"), "gpu_total_mb": total, "gen_tps": best["gen_tps"],
                                                   "prefill_tps": best["prefill_tps"], "gpu_mb": best["gpu_mb"], "context": pl["context"],
                                                   "configs": len(configs), "headroom_mb": headroom})
        return best
    finally:
        lock.close()
