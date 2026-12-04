"""What a plan really takes on the GPU, asked to llama.cpp itself: `llama-fit-params` (next to llama-server in the engine) builds the
model, its KV cache and its compute graph for the plan's flags without allocating anything, and prints the GPU memory each would take
(about 0.4 s). plan.py's estimate cannot know every architecture: a looped model (Inkling 2) runs some layers several times and its
attention needs a compute buffer that grows with the batch times the context (16 GB at 80k tokens with -ub 1024), which no
offload of experts gives back. The projection is exact for llama.cpp's buffers; the CUDA context comes on top (CUDA_CONTEXT_MB).

search() finds, with projections, the smallest number of layers whose experts go to RAM for each physical batch, and the context
where that is reasonable; placement.fitted_plan uses it when the estimate is wrong, tune.py to choose what it measures.
"""
import os
import re
import subprocess
from concurrent.futures import ThreadPoolExecutor

from . import engine, plan

CUDA_CONTEXT_MB = 400   # the CUDA context and what the driver keeps, measured beside the projection (350 MB on an RTX 5070 Ti)
TIMEOUT = 60
UBATCHES = (2048, 1024, 512, 256, 128)   # under 128 the prompt is read too slowly (256 tokens/s at 64)
CONTEXTS = (131072, 98304, 65536, 49152, 32768, 24576, 16384, 8192)
_ROW = re.compile(r"\|\s*- CUDA0 \([^)]*\)\s*\|\s*\d+\s*=\s*-?\d+\s*\+\s*\(\s*(\d+)\s*=\s*(\d+)\s*\+\s*(\d+)\s*\+\s*(\d+)\s*\)")
_SERVER_ONLY = {"--host": 1, "--port": 1, "--alias": 1, "--jinja": 0, "--no-webui": 0, "--fit": 1}
_STAMP = re.compile(r"^\d+\.\d+\.\d+\.\d+\s+[IWE]\s+")


class ProbeError(RuntimeError):
    """A fatal model or engine error reported by llama.cpp (unsupported architecture/tokenizer, broken GGUF, etc.)."""

    def __init__(self, message, kind="unsupported"):
        super().__init__(message)
        self.kind = kind


def _clean_line(line):
    return _STAMP.sub("", line.strip())


def _extract_error(text):
    """The most informative error line from llama.cpp's stderr/stdout, cleaned of log timestamps."""
    lines = [_clean_line(l) for l in (text or "").splitlines() if l.strip()]
    if not lines:
        return ""
    # prefer specific model/CUDA/arg error lines over generic wrapper lines like "failed to load model"
    generic = ("failed to load model", "failed to fit cli arguments", "exiting...", "encountered an error while trying to fit")
    best = None
    for line in lines:
        low = line.lower()
        if any(k in low for k in ("error", "unknown ", "invalid ", "out of memory", "failed to allocate", "cudamalloc", "bad_alloc",
                                  "cannot allocate", "unsupported", "not supported", "unrecognized")):
            if not any(g in low for g in generic):
                best = line
            elif best is None:
                best = line
    line = best or lines[-1]
    return line[:220]


def diagnose_stderr(text):
    """Classify a llama.cpp failure from its stderr/stdout: {kind, detail, fatal, flag}.

    kind: 'oom_gpu' | 'oom_ram' | 'flag' | 'unsupported' | 'unknown'.
    fatal is True when the model cannot be loaded by this engine regardless of tuning parameters (unsupported arch/tokenizer,
    broken GGUF), so retrying other configurations is pointless.
    """
    raw = text or ""
    low = raw.lower()
    detail = _extract_error(raw)
    # 1. Incompatible CLI flag / feature for this model or engine
    if any(k in low for k in ("invalid argument", "unrecognized option", "unknown argument", "error while handling argument")):
        flag = "mtp" if any(k in low for k in ("spec-type", "draft-mtp", "spec-draft")) else (
            "fa" if "-fa" in low or "flash" in low else ("kv" if any(k in low for k in ("-ctk", "-ctv", "cache-type")) else "unknown"))
        return {"kind": "flag", "detail": detail, "fatal": False, "flag": flag}
    if any(k in low for k in ("draft-mtp", "spec-type", "nextn")) and any(k in low for k in ("error", "not supported", "unsupported", "failed")):
        return {"kind": "flag", "detail": detail, "fatal": False, "flag": "mtp"}
    if any(k in low for k in ("flash_attn", "flash attention")) and any(k in low for k in ("not supported", "unsupported", "cannot", "invalid")):
        return {"kind": "flag", "detail": detail, "fatal": False, "flag": "fa"}
    if any(k in low for k in ("cache_type", "kv cache type", "v cache quantization", "k cache quantization")) and any(
            k in low for k in ("not supported", "unsupported", "requires flash", "invalid")):
        return {"kind": "flag", "detail": detail, "fatal": False, "flag": "kv"}
    # 2. GPU out of memory
    if any(k in low for k in ("cuda error: out of memory", "cudamalloc failed", "failed to allocate cuda",
                              "ggml_backend_cuda_buffer_type_alloc_buffer", "cuda_error_out_of_memory", "out of device memory")) or (
            "out of memory" in low and any(k in low for k in ("cuda", "vram", "gpu", "buffer"))):
        return {"kind": "oom_gpu", "detail": detail, "fatal": False, "flag": None}
    # 3. Host RAM out of memory
    if any(k in low for k in ("std::bad_alloc", "cannot allocate memory", "failed to mmap", "out of memory")):
        return {"kind": "oom_ram", "detail": detail, "fatal": False, "flag": None}
    # 4. Fatal model/engine incompatibility (retrying other tuning knobs cannot fix it)
    if any(k in low for k in ("unknown model architecture", "unknown pre-tokenizer", "error loading model vocabulary", "unknown tensor",
                              "not a gguf", "invalid magic", "gguf_init_from_file", "unsupported gguf", "failed to load model")):
        return {"kind": "unsupported", "detail": detail, "fatal": True, "flag": None}
    return {"kind": "unknown", "detail": detail, "fatal": False, "flag": None}


def fitter(server_exe):
    """llama-fit-params of the engine of `server_exe`, or None (an engine without it, a fake one in tests)."""
    if not server_exe:
        return None
    exe = os.path.join(os.path.dirname(server_exe), "llama-fit-params")
    return exe if os.access(exe, os.X_OK) else None


def _args(pl, path):
    argv = plan.argv(pl, "x", path, 0, "x")[1:]
    out, i = [], 0
    while i < len(argv):
        skip = _SERVER_ONLY.get(argv[i])
        if skip is not None:
            i += 1 + skip
            continue
        out.append(argv[i])
        i += 1
    return out


def project(exe, path, pl, cache=None, strict=False):
    """{model, context, compute, total} MB on the GPU for the plan `pl` (total adds CUDA_CONTEXT_MB), or None when llama.cpp cannot
    tell (no llama-fit-params, an error). `cache` (a dict) keeps the answers of one run. With `strict`, raises ProbeError when
    llama.cpp reports a fatal model/engine error (unsupported architecture/tokenizer, broken GGUF)."""
    if not exe or pl.get("device") != "gpu":
        return None
    args = _args(pl, path)
    key = tuple(args)
    if cache is not None and key in cache:
        got = cache[key]
        if isinstance(got, ProbeError):
            if strict:
                raise got
            return None
        return got
    err = None
    try:
        p = subprocess.run([exe, *args, "-fitt", "0", "-v"], stdin=subprocess.DEVNULL, capture_output=True, text=True,
                           timeout=TIMEOUT, env=dict(os.environ, **engine.env("gpu")))
        combined = p.stderr + "\n" + p.stdout
        m = _ROW.search(combined)
        if not m and p.returncode != 0:
            diag = diagnose_stderr(combined)
            if diag["fatal"]:
                err = ProbeError(diag["detail"] or "llama.cpp cannot load this model", kind=diag["kind"])
    except (OSError, subprocess.TimeoutExpired):
        m = None
    out = None
    if m:
        self_mb, model, context, compute = (int(x) for x in m.groups())
        out = {"model": model, "context": context, "compute": compute, "total": self_mb + CUDA_CONTEXT_MB}
    if cache is not None:
        cache[key] = err if err is not None else out
    if err is not None and strict:
        raise err
    return out


def least_experts(exe, path, base, layers, budget, cache, moe=True, known=None):
    """The smallest n (layers whose experts go to RAM) for which `base` projects within `budget`, with its projection, or (None,
    projection at the most n) when none does. A projection only shrinks as n grows, so it is a binary search (about 5 runs). `known`:
    an n known to fit already (a larger context or batch took it), where the search starts."""
    def at(n):
        return project(exe, path, dict(base, n_cpu_moe=n), cache)
    if not moe:
        p = at(0)
        return (0, p) if p and p["total"] <= budget else (None, p)
    top = layers if known is None else min(known, layers)
    hi_p = at(top)
    if hi_p is None or hi_p["total"] > budget:
        if top == layers:
            return None, hi_p
        top, hi_p = layers, at(layers)
        if hi_p is None or hi_p["total"] > budget:
            return None, hi_p
    lo, hi = 0, top
    lo_p = at(0)
    if lo_p and lo_p["total"] <= budget:
        return 0, lo_p
    while hi - lo > 1:
        mid = (lo + hi) // 2
        p = at(mid)
        if p is None:
            return None, None
        if p["total"] <= budget:
            hi, hi_p = mid, p
        else:
            lo = mid
    return hi, hi_p


def most_layers(exe, path, base, layers, budget, cache):
    """For a dense model that does not fit whole on the GPU: the largest ngl (1..layers-1) that projects within `budget`, with its
    projection, or (None, projection at 1) when not even one layer fits."""
    def at(ngl):
        return project(exe, path, dict(base, ngl=ngl, n_cpu_moe=0, mtp=False), cache)
    lo_p = at(1)
    if lo_p is None or lo_p["total"] > budget:
        return None, lo_p
    lo, hi = 1, layers - 1
    if hi <= 1:
        return 1, lo_p
    hi_p = at(hi)
    if hi_p and hi_p["total"] <= budget:
        return hi, hi_p
    while hi - lo > 1:
        mid = (lo + hi) // 2
        p = at(mid)
        if p is None:
            return lo, lo_p
        if p["total"] <= budget:
            lo, lo_p = mid, p
        else:
            hi = mid
    return lo, lo_p


def tolerance(layers):
    """How many layers of experts in RAM above the floor still count as near it: each one costs a few percent of speed (Inkling 2 Mini
    on an RTX 5070 Ti: 52 tokens/s with 6, 47 with 7, 38 with 9, 20 with 19)."""
    return max(2, layers // 10)


def _search_one(exe, path, base, layout, budget, contexts, ubatches, cache, say):
    moe = plan.is_moe(layout)
    layers = layout["layers"]
    kv = base["kv"]

    def at(ctx, ub, n=None, ngl=None):
        pl = dict(base, context=ctx, ubatch=ub, batch=max(2048, 2 * ub), ngl=ngl, mtp=False)
        return pl if n is None else dict(pl, n_cpu_moe=n)

    floor = least_experts(exe, path, at(min(contexts), min(ubatches)), layers, budget, cache, moe)[0] if moe else 0
    near = None if floor is None or not moe else min(floor + tolerance(layers), layers)

    def check(ctx, ub):
        if near is not None:
            p = project(exe, path, at(ctx, ub, near), cache)
            if p is not None and p["total"] > budget:   # not near the floor: does it fit at all?
                p = project(exe, path, at(ctx, ub, layers), cache)
                return (ub, None, near, p) if p is not None and p["total"] <= budget else (ub, None, None, p)
            known = near
        else:
            known = None
        n, p = least_experts(exe, path, at(ctx, ub), layers, budget, cache, moe, known)
        return ub, n, None, p

    def option(ctx, ub, n, more, p):
        if n is None and more is not None:   # chosen although far: now its n is worth finding
            n, p = least_experts(exe, path, at(ctx, ub), layers, budget, cache, moe, None)
        return {"ubatch": ub, "n_cpu_moe": n, "ngl": None, "kv": kv, "projection": p}

    def result(ctx, row):
        near_ones = [r for r in row if r[1] is not None]
        chosen = near_ones or [r for r in row if r[2] is not None]
        return {"context": ctx, "floor": floor, "kv": kv, "options": [option(ctx, *r) for r in chosen], "tried": tried}

    tried, first_any = [], None
    with ThreadPoolExecutor(max_workers=len(ubatches)) as pool:
        for ctx in contexts:
            row = list(pool.map(lambda ub: check(ctx, ub), ubatches))
            tried.append((ctx, row))
            if say:
                say(ctx, row)
            fits = any(n is not None or more is not None for _, n, more, _ in row)
            if fits and first_any is None:
                first_any = (ctx, row)
            if any(n is not None for _, n, _, _ in row) or (fits and len(contexts) == 1):
                return result(ctx, row)
    if first_any:
        return result(*first_any)
    return {"context": contexts[-1], "floor": floor, "kv": kv, "options": [], "tried": tried}


def search(exe, path, base, layout, budget, fixed_context=None, ubatches=UBATCHES, cache=None, say=None, fixed_kv=None):
    """The context and, for each physical batch, the fewest layers of experts in RAM that fit `budget`, by projection:
    {context, floor, kv, options: [{ubatch, n_cpu_moe, ngl, kv, projection}], tried: [(context, row)]}, or None when llama.cpp cannot
    tell. Raises ProbeError when llama.cpp reports a fatal model/engine error (unsupported arch/tokenizer, broken GGUF).

    When nothing fits with the default KV cache type and `fixed_kv` is unset, tries q4_0 KV cache. For a dense model that does not
    fit whole on the GPU, binary-searches partial layer offload (-ngl) at the smallest context that allows it.
    """
    cache = {} if cache is None else cache
    moe = plan.is_moe(layout)
    layers = layout["layers"]
    trained = layout["trained_context"]
    if fixed_context:
        contexts = [fixed_context]
    else:
        contexts = sorted({min(base["context"], trained)} | {c for c in CONTEXTS if c <= min(base["context"], trained)}, reverse=True)
    if project(exe, path, base, cache, strict=True) is None:
        return None   # llama.cpp cannot tell: the caller keeps the estimate
    found = _search_one(exe, path, base, layout, budget, contexts, ubatches, cache, say)
    if found["options"]:
        return found
    # Retry with q4_0 KV cache when KV was not pinned by the user
    if not fixed_kv and base["kv"] != "q4_0":
        q4 = _search_one(exe, path, dict(base, kv="q4_0"), layout, budget, contexts, ubatches, cache, say)
        if q4["options"]:
            return q4
    # Dense model that does not fit whole on the GPU: find the most layers (-ngl) that fit
    if not moe and layers > 1:
        kv_try = base["kv"] if fixed_kv else ("q4_0" if base["kv"] != "q4_0" else base["kv"])
        for ctx in contexts:
            opts = []
            for ub in ubatches:
                pl = dict(base, context=ctx, ubatch=ub, batch=max(2048, 2 * ub), kv=kv_try, n_cpu_moe=0, mtp=False)
                ngl, p = most_layers(exe, path, pl, layers, budget, cache)
                if ngl is not None:
                    opts.append({"ubatch": ub, "n_cpu_moe": 0, "ngl": ngl, "kv": kv_try, "projection": p})
            if opts:
                return {"context": ctx, "floor": 0, "kv": kv_try, "options": opts, "tried": found["tried"]}
    return found


def best_option(options):
    """The option an untuned plan takes: the most GPU layers (ngl None > larger ngl), then the largest batch among those within one
    layer of the fewest experts in RAM (generation), then the fewest."""
    if not options:
        return None
    least = min(o["n_cpu_moe"] for o in options)
    best_ngl = max((10**9 if o.get("ngl") is None else o["ngl"]) for o in options)
    pool = [o for o in options if o["n_cpu_moe"] <= least + 1 and (10**9 if o.get("ngl") is None else o["ngl"]) == best_ngl]
    return min(pool or options, key=lambda o: (-o["ubatch"], o["n_cpu_moe"]))
