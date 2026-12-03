"""The plan of a model in this box (plan.py) from what the box has: the model's layout (read from its file once, then kept in
.layout-NAME.json next to it; the catalogue's numbers while it is not downloaded), the GPU's total memory, the RAM available, the cores,
the model's parameters and the headroom (params.py), and models.context.
"""
import fcntl
import json
import os

from . import catalogue, engine, gguf, params, plan


def threads():
    """The physical cores of the box (half of the logical ones the scheduler gives), at least 1."""
    try:
        n = len(os.sched_getaffinity(0))
    except (AttributeError, OSError):
        n = os.cpu_count() or 2
    return max(1, n // 2)


def ram_available_mb():
    try:
        with open("/proc/meminfo") as f:
            for line in f:
                if line.startswith("MemAvailable:"):
                    return int(line.split()[1]) // 1024
    except (OSError, ValueError, IndexError):
        pass
    return None


def layout_of(name, folder=None):
    """The layout of `name`: from its file when it is downloaded (kept beside it while the file is the same), else the catalogue's."""
    folder = folder or engine.models_dir()
    m = catalogue.MODELS[name]
    path = catalogue.path(name, folder)
    try:
        st = os.stat(path)
    except OSError:
        return plan.simple_layout(m)
    cache = os.path.join(folder, ".layout-%s.json" % name)
    key = {"size": st.st_size, "mtime": int(st.st_mtime)}
    try:
        with open(cache) as f:
            kept = json.load(f)
        if kept.get("key") == key and isinstance(kept.get("layout"), dict):
            return kept["layout"]
    except (OSError, ValueError, AttributeError):
        pass
    try:
        with open(path, "rb") as f:
            lay = gguf.read_layout(f, st.st_size)
    except (OSError, gguf.GgufError):
        lay = None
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


def plan_for(name, cfg, device=None, folder=None, override=None):
    """The plan of `name` on `device` (default: where it runs now). `override` replaces the model's parameters (tune.py). A model tuned
    on this GPU, with the parameters the tuning kept, takes the GPU memory that was measured, not the estimate."""
    folder = folder or engine.models_dir()
    device = device or device_for(cfg)
    p = params.of(folder, name) if override is None else override
    total = engine.swarmbox_gpu.total_mb()
    pl = plan.plan(layout_of(name, folder), device, total_mb=total, params=p, host_context=cfg.context, headroom_mb=headroom(folder),
                   cpu_threads=threads(), ram_mb=ram_available_mb())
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
