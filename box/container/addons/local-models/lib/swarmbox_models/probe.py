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


def project(exe, path, pl, cache=None):
    """{model, context, compute, total} MB on the GPU for the plan `pl` (total adds CUDA_CONTEXT_MB), or None when llama.cpp cannot
    tell (no llama-fit-params, an error). `cache` (a dict) keeps the answers of one run."""
    if not exe or pl.get("device") != "gpu":
        return None
    args = _args(pl, path)
    key = tuple(args)
    if cache is not None and key in cache:
        return cache[key]
    try:
        p = subprocess.run([exe, *args, "-fitt", "0", "-v"], stdin=subprocess.DEVNULL, capture_output=True, text=True,
                           timeout=TIMEOUT, env=dict(os.environ, **engine.env("gpu")))
        m = _ROW.search(p.stderr + p.stdout)
    except (OSError, subprocess.TimeoutExpired):
        m = None
    out = None
    if m:
        self_mb, model, context, compute = (int(x) for x in m.groups())
        out = {"model": model, "context": context, "compute": compute, "total": self_mb + CUDA_CONTEXT_MB}
    if cache is not None:
        cache[key] = out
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


def tolerance(layers):
    """How many layers of experts in RAM above the floor still count as near it: each one costs a few percent of speed (Inkling 2 Mini
    on an RTX 5070 Ti: 52 tokens/s with 6, 47 with 7, 38 with 9, 20 with 19)."""
    return max(2, layers // 10)


def search(exe, path, base, layout, budget, fixed_context=None, ubatches=UBATCHES, cache=None, say=None):
    """The context and, for each physical batch, the fewest layers of experts in RAM that fit `budget`, by projection:
    {context, floor, options: [{ubatch, n_cpu_moe, projection}], tried: [(context, row)]}, or None when llama.cpp cannot tell. A row
    has (ubatch, n, more_than, projection) for each batch checked: n the fewest layers in RAM; more_than, when it fits only far above
    the floor, the most it was checked at (n is then left unknown: finding it costs time for an option that is much slower); both
    None when it does not fit at all.

    The floor is the fewest layers in RAM at all (the smallest context and batch): what the weights need. The context is
    `fixed_context`, else the largest of the plan's and CONTEXTS (at most the trained one) where a batch fits within tolerance() of the
    floor; else the largest where anything fits. The batches of one context are checked side by side (llama-fit-params takes one
    core, about 0.45 s)."""
    cache = {} if cache is None else cache
    moe = plan.is_moe(layout)
    layers = layout["layers"]
    trained = layout["trained_context"]
    if fixed_context:
        contexts = [fixed_context]
    else:
        contexts = sorted({min(base["context"], trained)} | {c for c in CONTEXTS if c <= min(base["context"], trained)}, reverse=True)
    if project(exe, path, base, cache) is None:
        return None   # llama.cpp cannot tell: the caller keeps the estimate

    def at(ctx, ub, n=None):
        pl = dict(base, context=ctx, ubatch=ub, batch=max(2048, 2 * ub), ngl=None, mtp=False)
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
        return {"ubatch": ub, "n_cpu_moe": n, "projection": p}

    def result(ctx, row):
        near_ones = [r for r in row if r[1] is not None]
        chosen = near_ones or [r for r in row if r[2] is not None]
        return {"context": ctx, "floor": floor, "options": [option(ctx, *r) for r in chosen], "tried": tried}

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
            if any(n is not None for _, n, _, _ in row) or (fits and fixed_context):
                return result(ctx, row)
    if first_any:
        return result(*first_any)
    return {"context": contexts[-1], "floor": floor, "options": [], "tried": tried}


def best_option(options):
    """The option an untuned plan takes: the largest batch (prefill: 708 tokens/s at -ub 256, 489 at 128) among those within one layer
    of the fewest experts in RAM (generation), then the fewest."""
    if not options:
        return None
    least = min(o["n_cpu_moe"] for o in options)
    return min((o for o in options if o["n_cpu_moe"] <= least + 1), key=lambda o: (-o["ubatch"], o["n_cpu_moe"]))
