"""The plan of a model in this box (plan.py) from what the box has: the model's layout (read from its file once, then kept in
.layout-NAME.json next to it; the catalogue's numbers while it is not downloaded), the GPU's total memory, the RAM available, the cores,
the model's parameters and the headroom (params.py), and models.context.
"""
import fcntl
import json
import os

from . import backends, catalogue, engine, gguf, params, plan, probe


def threads():
    """The physical cores of the box (half of the logical ones the scheduler gives), at least 1."""
    try:
        n = len(os.sched_getaffinity(0))
    except (AttributeError, OSError):
        n = os.cpu_count() or 2
    return max(1, n // 2)


def ram_available_mb():
    test = os.environ.get("SWARMBOX_TEST_RAM_MB")   # test-only: a fake available RAM, so a test never depends on the machine's
    if test is not None:
        try:
            return int(test)
        except ValueError:
            return None
    try:
        with open("/proc/meminfo") as f:
            for line in f:
                if line.startswith("MemAvailable:"):
                    return int(line.split()[1]) // 1024
    except (OSError, ValueError, IndexError):
        pass
    return None


LAYOUT_VERSION = 3   # 2: the per-layer token embedding table with token_embd; 3: the tensors of every part of a split model


def layout_of(name, folder=None):
    """The layout of `name`: from its files when it is downloaded (kept beside them while they are the same), else the catalogue's."""
    folder = folder or engine.models_dir()
    m = catalogue.MODELS[name]
    be = backends.for_model(m)
    if be.name != "llamacpp":
        return be.inspect_layout(None, m["size"])
    file = catalogue.file_key(name, folder)
    if file is None:
        return plan.simple_layout(m)
    cache = os.path.join(folder, ".layout-%s.json" % name)
    key = {"size": file[0], "mtime": file[1], "v": LAYOUT_VERSION}
    try:
        with open(cache) as f:
            kept = json.load(f)
        if kept.get("key") == key and isinstance(kept.get("layout"), dict):
            return kept["layout"]
    except (OSError, ValueError, AttributeError):
        pass
    files = []
    try:
        for p in catalogue.paths(name, folder):
            files.append((open(p, "rb"), os.path.getsize(p)))
        lay = gguf.read_layout(files[0][0], files[0][1], files[1:])
    except (OSError, gguf.GgufError):
        lay = None
    finally:
        for f, _ in files:
            f.close()
    if lay is None:
        return plan.simple_layout(m)
    try:
        tmp = "%s.%d" % (cache, os.getpid())
        with open(tmp, "w") as f:
            json.dump({"key": key, "layout": lay}, f)
        os.replace(tmp, cache)
    except OSError:
        pass
    return lay


def device_for(cfg):
    """Where a model of these settings runs now: the place of the engine, else where it would run once installed."""
    try:
        return engine.place(cfg.device)[0]
    except engine.GpuError:
        return "gpu" if cfg.device != "cpu" and engine.gpu_usable() else "cpu"


def headroom(folder=None):
    return params.headroom(folder or engine.models_dir(), plan.DEFAULT_HEADROOM_MB)


def reads_images(name, folder=None):
    """True when the downloaded file of `name` can read images with its engine (a .basalt pack with its vision projector)."""
    folder = folder or engine.models_dir()
    try:
        be = backends.for_model(catalogue.MODELS.get(name))
    except backends.UnknownBackend:
        return False
    return catalogue.downloaded(name, folder) and be.reads_images(catalogue.path(name, folder))


def vision(name, cfg, folder=None):
    """Whether `name` loads with image input: models.vision is on and its file can read images."""
    return cfg.vision == "on" and reads_images(name, folder)


def plan_for(name, cfg, device=None, folder=None, override=None):
    """The plan of `name` on `device` (default: where it runs now). `override` replaces the model's parameters (tune.py). A model tuned
    on this GPU, with the parameters the tuning kept, takes the GPU memory that was measured, not the estimate."""
    folder = folder or engine.models_dir()
    device = device or device_for(cfg)
    p = params.of(folder, name) if override is None else override
    total = engine.swarmbox_gpu.total_mb()
    pl = plan.plan(layout_of(name, folder), device, total_mb=total, params=p, host_context=cfg.context, headroom_mb=headroom(folder),
                   cpu_threads=threads(), ram_mb=ram_available_mb())
    pl["kv_set"], pl["headroom_mb"] = bool(p.get("kv")), headroom(folder)   # what an engine that places itself (Basalt) is told
    be = backends.for_model(catalogue.MODELS.get(name))
    if be.name != "llamacpp":
        # Basalt fills the GPU with experts up to its reserve (the headroom) and keeps the rest in RAM: no llama.cpp estimate applies
        pl.update(engine=be.name, device="gpu", n_cpu_moe=0, ngl=None, mtp=False, fits=True, note="",
                  gpu_mb=max(0, (total or 0) - pl["headroom_mb"]))
    pl["vision"] = vision(name, cfg, folder)
    tuned = p.get("tuned") or {}
    if (device == "gpu" and override is None and tuned.get("gpu_total_mb") == total and isinstance(tuned.get("gpu_mb"), int)
            and tuned.get("context") == pl["context"]):
        pl["gpu_mb"], pl["fits"], pl["measured"] = tuned["gpu_mb"], True, True
        if pl["note"].startswith("about"):
            pl["note"] = ""
    return pl


def run_root():
    return os.environ.get("SB_RUN_DIR") or "/tmp/swarmbox"


def tune_lock_path():
    return os.path.join(run_root(), "local-models", "tune.lock")


def tuning():
    """A tuning holds the GPU now (swarmbox-models tune): its lock is taken."""
    try:
        f = open(tune_lock_path())
    except OSError:
        return False
    try:
        fcntl.flock(f, fcntl.LOCK_SH | fcntl.LOCK_NB)
        return False
    except OSError:
        return True
    finally:
        f.close()


def _fit_key(name, cfg, base, folder):
    file = catalogue.file_key(name, folder)
    p = {k: v for k, v in params.of(folder, name).items() if k != "tuned"}
    return {"file": file, "params": p, "host_context": cfg.context, "total": engine.swarmbox_gpu.total_mb(),
            "headroom": headroom(folder), "estimate": [base["context"], base["n_cpu_moe"], base["ubatch"], base["kv"], base["mtp"]]}


def _fit_cache(name, folder):
    return os.path.join(folder, ".fit-%s.json" % name)


def cached_fit(name, cfg, folder=None, base=None):
    """The fitted plan of `name` kept by the last fitted_plan, when nothing it depends on changed; else None (never runs llama.cpp)."""
    folder = folder or engine.models_dir()
    base = base or plan_for(name, cfg, folder=folder)
    if base["device"] != "gpu" or base.get("measured"):
        return None
    try:
        with open(_fit_cache(name, folder)) as f:
            kept = json.load(f)
    except (OSError, ValueError):
        return None
    if not isinstance(kept, dict) or kept.get("key") != json.loads(json.dumps(_fit_key(name, cfg, base, folder))):
        return None
    return kept.get("plan") if isinstance(kept.get("plan"), dict) else None


def fitted_plan(name, cfg, server_exe, folder=None, say=None):
    """The plan of `name` on the GPU checked with llama.cpp's own projection (probe.py): the estimate when it fits, else the context,
    batch and experts in RAM that do (found by projections; a parameter set by hand is kept). A tuned plan (measured) and a box
    without llama-fit-params keep the estimate. Kept in .fit-NAME.json until something it depends on changes."""
    folder = folder or engine.models_dir()
    base = plan_for(name, cfg, device="gpu", folder=folder)
    fitter = probe.fitter(server_exe)
    if base.get("measured") or not fitter:
        return base
    kept = cached_fit(name, cfg, folder, base)
    if kept is not None:
        return kept
    path = catalogue.path(name, folder)
    total = engine.swarmbox_gpu.total_mb() or 0
    room = headroom(folder)
    budget = total - room
    cache = {}
    try:
        pr = probe.project(fitter, path, base, cache, strict=True)
    except probe.ProbeError as e:
        return dict(base, fits=False, note="llama.cpp cannot load %s: %s (the engine may need a newer llama.cpp)" % (name, e))
    if pr is None:
        return base
    own = params.of(folder, name)
    layout = layout_of(name, folder)
    if pr["total"] <= budget:
        pl = dict(base, gpu_mb=pr["total"], projected=pr, fits=True)
        if base["n_cpu_moe"] and own.get("n_cpu_moe") is None and plan.is_moe(layout):
            # the estimate keeps a margin: the projection says how many layers of experts really need RAM
            n, p = probe.least_experts(fitter, path, base, base["n_cpu_moe"], budget, cache)
            if n is not None and n < base["n_cpu_moe"]:
                pl = dict(pl, n_cpu_moe=n, gpu_mb=p["total"], projected=p,
                          threads=base["threads"] if n else None)
    else:
        fixed_ctx = own.get("context") or (cfg.context if isinstance(cfg.context, int) else None)
        fixed_kv = own.get("kv")
        ubs = (own["ubatch"],) if own.get("ubatch") else probe.UBATCHES
        if own.get("n_cpu_moe") is not None:   # chosen by hand: kept, said
            pl = dict(base, gpu_mb=pr["total"], projected=pr, fits=False,
                      note="llama.cpp needs %d MB on the GPU for it (compute %d MB) and %d MB are left with the headroom: lower its "
                           "context or batch, or set Experts in RAM to auto" % (pr["total"], pr["compute"], budget))
        else:
            found = probe.search(fitter, path, base, layout, budget, fixed_ctx, ubs, cache, fixed_kv=fixed_kv)
            best = probe.best_option(found["options"]) if found else None
            if best is None:
                pl = dict(base, gpu_mb=pr["total"], projected=pr, fits=False,
                          note="does not fit in %d MB of GPU memory with %d MB left free, even with every expert in RAM at %d tokens "
                               "(llama.cpp's projection)" % (total, room, found["context"] if found else base["context"]))
            else:
                ctx, ub, n = found["context"], best["ubatch"], best["n_cpu_moe"]
                ngl, kv = best.get("ngl"), best.get("kv", base["kv"])
                pl = dict(base, context=ctx, ubatch=ub, batch=max(2048, 2 * ub), n_cpu_moe=n, ngl=ngl, kv=kv, mtp=False,
                          threads=min(threads(), plan.GPU_THREADS) if (n or ngl is not None) else None,
                          gpu_mb=best["projection"]["total"], projected=best["projection"], fits=True,
                          note="fitted by llama.cpp's projection (the estimate, %d tokens, needs %d MB): %d tokens, -ub %d%s%s%s"
                               % (base["context"], pr["total"], ctx, ub,
                                  ", experts of %d layers in RAM" % n if n else "",
                                  ", %d layers on the GPU" % ngl if ngl is not None else "",
                                  ", KV %s" % kv if kv != base["kv"] else ""))
                if say:
                    say(pl["note"])
    try:
        tmp = "%s.%d" % (_fit_cache(name, folder), os.getpid())
        with open(tmp, "w") as f:
            json.dump({"key": _fit_key(name, cfg, base, folder), "plan": pl}, f)
        os.replace(tmp, _fit_cache(name, folder))
    except OSError:
        pass
    return pl
