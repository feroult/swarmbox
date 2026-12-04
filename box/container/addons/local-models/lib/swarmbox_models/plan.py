"""Where a model goes and how it runs: from its layout (gguf.read_layout, or the catalogue's numbers before it is downloaded), the GPU's
total memory, the headroom to leave free and the model's parameters (params.py), a plan for llama-server. The way it trades is the one
measured with llama.cpp on an RTX 5070 Ti (16 GB) for coding agents:

- the KV cache in q8_0 on the GPU (half of f16, no speed lost); f16 on the CPU (q8_0 made a long prefill 4x slower there);
- a MoE model keeps the experts of its first N layers in RAM (--n-cpu-moe N): each layer back on the GPU is ~1.5 tokens/s per GB, so the
  plan takes the smallest N that fits; a dense model that does not fit loses a lot per layer on the CPU (-ngl), so that is the last resort;
- the context: models.context or the model's parameter when set, else the largest that fits up to AUTO_MAX (at least AUTO_TARGET when a
  MoE layer can make room for it); never more than the model was trained with;
- -ub 2048 -b 4096 doubles the prefill of a long prompt (an agent's); -ub 1024 gives back ~0.5 GB, so it is tried before more MoE layers
  go to the CPU; -np 1 (one user), --fit off (the plan sets everything), -t 12 when weights are on the CPU (more threads were slower);
- MTP (--spec-type draft-mtp, ~25 % faster) when the file has its head and nothing is offloaded by layer (there it was slower).

The GPU estimate is the weights on the GPU (the token embedding stays in RAM, and so does a per-layer token embedding table, with
-ot per_layer_token_embd=CPU as Unsloth runs Qwen4: its n-gram table is some 11 GB of which a token reads a few rows), the KV cache
(only the layers that have one; a sliding-window layer holds its window), the recurrent state, and the compute buffers (overhead_mb).
It is an estimate: tune.py measures.
"""
MB = 1 << 20
KV_BYTES = {"f16": 2.0, "q8_0": 34 / 32, "q4_0": 18 / 32}
AUTO_TARGET = 65536     # the context an agent is given when a MoE layer can make room for it
AUTO_MAX = 131072       # the most the automatic context grows to
AUTO_MIN = 8192         # below this the model does not fit (try the CPU, or a smaller model)
CPU_CONTEXT = 32768     # the automatic context on the CPU (a long prefill there takes minutes)
DEFAULT_HEADROOM_MB = 2048
PLE_ARGS = ["-ot", "per_layer_token_embd\\.weight=CPU"]
MTP_ARGS = ["--spec-type", "draft-mtp", "--spec-draft-n-max", "3", "--spec-draft-p-min", "0.7"]
GPU_THREADS = 12


def overhead_mb(ubatch):
    """The CUDA context and the compute buffers, which grow with the physical batch (-ub 1024 -> 2048 took ~0.5 GB more)."""
    return 350 + ubatch * 0.5


def simple_layout(m):
    """The layout of a catalogue entry from its own numbers (before its file is there): its size spread over its layers, every layer
    with a KV cache unless the entry says which, its MoE share in experts."""
    n = m["layers"]
    size_mb = m["size"] / MB
    share = m.get("expert_share", 0.0)
    kv = m.get("kv_layers") or list(range(n))
    return {"source": "catalogue", "arch": m.get("arch", ""), "layers": n, "trained_context": m.get("trained_context", m["context"]),
            "n_embd": m.get("n_embd", 0), "kv_heads": m["kv_heads"], "head_k": m["head_dim"], "head_v": m.get("head_v", m["head_dim"]),
            "kv_layers": kv, "swa_layers": [], "swa_window": 0, "mtp_layers": m.get("mtp_layers", []),
            "layer_mb": [size_mb * (1 - share) / n] * n, "expert_mb": [size_mb * share / n] * n,
            "embd_mb": 0.0, "ple_mb": 0.0, "rest_mb": 0.0, "state_mb": m.get("state_mb", 0.0), "size": m["size"]}


def is_moe(layout):
    return any(x > 0 for x in layout["expert_mb"])


def kv_mb(layout, context, kv, ubatch, mtp, gpu_layers=None):
    """MB of KV cache (and recurrent state) on the GPU: the layers that have one, of those on the GPU (`gpu_layers`, a set; None: all)."""
    per = layout["kv_heads"] * (layout["head_k"] + layout["head_v"]) * KV_BYTES[kv]
    swa = set(layout["swa_layers"])
    mtp_layers = set(layout["mtp_layers"])
    total = 0.0
    for i in layout["kv_layers"]:
        if (i in mtp_layers and not mtp) or (gpu_layers is not None and i not in gpu_layers):
            continue
        tokens = min(context, layout["swa_window"] + ubatch) if i in swa and layout["swa_window"] else context
        total += per * tokens
    return total / MB + layout["state_mb"]


def gpu_mb(layout, context, kv, ubatch, n_cpu_moe, ngl, mtp):
    """MB the plan takes on the GPU. ngl None: every layer and the output; else the last `ngl` layers (llama.cpp's -ngl)."""
    n = layout["layers"]
    on_gpu = set(range(n)) if ngl is None else set(range(max(n - ngl, 0), n))
    weights = sum(layout["layer_mb"][i] + (layout["expert_mb"][i] if i >= n_cpu_moe else 0.0) for i in on_gpu)
    if ngl is None:
        weights += layout["rest_mb"]
    return weights + kv_mb(layout, context, kv, ubatch, mtp, None if ngl is None else on_gpu) + overhead_mb(ubatch)


def file_mb(layout):
    return layout["size"] / MB


def _round(ctx):
    return ctx // 1024 * 1024 if ctx >= 2048 else ctx


def plan(layout, device, total_mb=None, params=None, host_context="auto", headroom_mb=DEFAULT_HEADROOM_MB, cpu_threads=8,
         ram_mb=None):
    """The plan: {device, context, n_cpu_moe, ngl (None: all), ubatch, batch, kv, mtp, threads, gpu_mb, ram_mb, fits, note}."""
    p = dict(params or {})
    trained = layout["trained_context"]
    fixed = p.get("context") or (host_context if isinstance(host_context, int) else None)
    can_mtp = bool(layout["mtp_layers"])
    mtp = can_mtp and p.get("mtp") != "off"
    ple = layout.get("ple_mb", 0) > 0
    if device != "gpu":
        ctx = fixed or min(trained, CPU_CONTEXT)
        kv = p.get("kv") or "f16"
        ub = p.get("ubatch") or 512
        need_ram = file_mb(layout) + kv_mb(layout, ctx, kv, ub, False) + 512
        fits = ram_mb is None or need_ram + 2048 <= ram_mb
        return {"device": "cpu", "context": ctx, "n_cpu_moe": 0, "ngl": 0, "ubatch": ub, "batch": max(2048, ub), "kv": kv,
                "mtp": p.get("mtp") == "on" and can_mtp, "threads": cpu_threads, "gpu_mb": 0, "ram_mb": round(need_ram), "ple": ple,
                "fits": fits, "note": "" if fits else "needs about %d MB of RAM" % (need_ram + 2048)}
    budget = (total_mb or 0) - headroom_mb
    kv = p.get("kv") or "q8_0"
    ubs = [p["ubatch"]] if p.get("ubatch") else [2048, 1024, 512]
    moe_n = layout["layers"] if is_moe(layout) else 0
    ns = [p["n_cpu_moe"]] if p.get("n_cpu_moe") is not None else list(range(0, moe_n + 1))
    targets = [fixed] if fixed else sorted({min(trained, AUTO_TARGET), min(trained, 32768), min(trained, 16384), min(trained, AUTO_MIN)},
                                           reverse=True)
    chosen = None
    for target in targets:
        for n in ns:
            for ub in ubs:
                if gpu_mb(layout, target, kv, ub, n, None, mtp) <= budget:
                    chosen = (target, n, ub, None)
                    break
            if chosen:
                break
        if chosen:
            break
    note = ""
    if chosen is None and p.get("n_cpu_moe") is not None:   # the experts' layers were chosen (by hand or by tune): kept, not undone
        chosen = (targets[0], ns[0], ubs[0], None)
        note = "about %d MB on the GPU, over the %d MB the headroom leaves: it may not load" % (
            gpu_mb(layout, targets[0], kv, ubs[0], ns[0], None, mtp), budget)
    if chosen is None:   # dense (or every expert already in RAM): layers to the CPU, slow
        target = targets[-1]
        n = ns[-1]
        ub = ubs[-1]
        for ngl in range(layout["layers"] - 1, 0, -1):
            if gpu_mb(layout, target, kv, ub, n, ngl, False) <= budget:
                chosen = (target, n, ub, ngl)
                note = "%d of %d layers on the CPU: slow" % (layout["layers"] - ngl, layout["layers"])
                break
    if chosen is None:
        need = gpu_mb(layout, targets[-1], kv, ubs[-1], ns[-1], None, False)
        return {"device": "gpu", "context": targets[-1], "n_cpu_moe": ns[-1], "ngl": None, "ubatch": ubs[-1], "batch": 2048, "kv": kv,
                "mtp": False, "threads": None, "gpu_mb": round(need), "ram_mb": 0, "fits": False, "ple": ple,
                "note": "does not fit in %d MB of GPU memory with %d MB left free: use the CPU or a smaller model" % (total_mb or 0, headroom_mb)}
    ctx, n, ub, ngl = chosen
    if ngl is not None:
        mtp = False
    if not fixed and not note.startswith("about"):   # grow the context into what is left, up to AUTO_MAX
        lo, hi = ctx, min(trained, AUTO_MAX)
        while hi - lo > 1024:
            mid = (lo + hi) // 2
            if gpu_mb(layout, mid, kv, ub, n, ngl, mtp) <= budget:
                lo = mid
            else:
                hi = mid
        if gpu_mb(layout, hi, kv, ub, n, ngl, mtp) <= budget:
            lo = hi
        ctx = lo if lo == trained else _round(lo)
    on_gpu = gpu_mb(layout, ctx, kv, ub, n, ngl, mtp)
    cpu_weights = file_mb(layout) - (on_gpu - kv_mb(layout, ctx, kv, ub, mtp) - overhead_mb(ub))
    return {"device": "gpu", "context": ctx, "n_cpu_moe": n, "ngl": ngl, "ubatch": ub, "batch": max(2048, 2 * ub), "kv": kv,
            "mtp": mtp, "threads": min(cpu_threads, GPU_THREADS) if (n or ngl is not None) else None, "gpu_mb": round(on_gpu),
            "ram_mb": round(max(cpu_weights, 0)), "fits": True, "ple": ple, "note": note}


def argv(pl, exe, path, port, alias):
    """The llama-server command of a plan."""
    gpu = pl["device"] == "gpu"
    out = [exe, "-m", path, "--host", "127.0.0.1", "--port", str(port), "-c", str(pl["context"]), "--jinja", "--alias", alias,
           "-ngl", ("99" if pl["ngl"] is None else str(pl["ngl"])) if gpu else "0", "-fa", "on" if gpu else "auto", "--no-webui",
           "-np", "1", "--fit", "off", "-ub", str(pl["ubatch"]), "-b", str(pl["batch"])]
    if pl["kv"] != "f16":
        out += ["-ctk", pl["kv"], "-ctv", pl["kv"]]
    if pl["n_cpu_moe"]:
        out += ["--n-cpu-moe", str(pl["n_cpu_moe"])]
    if pl["threads"]:
        out += ["-t", str(pl["threads"]), "-tb", str(pl["threads"])]
    if gpu and pl.get("ple"):
        out += PLE_ARGS
    if pl["mtp"]:
        out += MTP_ARGS
    return out
