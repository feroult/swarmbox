"""swarmbox-models: the local-models addon (docs/local-models.md).

  swarmbox-models serve [--listen HOST:PORT] [--log]   the service (prepare.sh starts it at every box start); one per box
  swarmbox-models status [-q | --json]                 the engine, the models, the settings, the GPU and whether the service runs
  swarmbox-models install                              the engine of the box (GPU or CPU) and the model of the settings (install.sh)
  swarmbox-models list                                 the catalogue, with what is downloaded
  swarmbox-models fetch NAME | remove NAME             download or delete a model of the catalogue (remove: a user's model leaves it)
  swarmbox-models add REF [--name NAME]                add a .gguf of Hugging Face (its address; any part of a split model) to the
                                                       catalogue and download it
  swarmbox-models search QUERY [--limit N] [--json]    GGUF repositories of Hugging Face, ranked by relevance, popularity and trust
  swarmbox-models files REPO [--json]                  the models of one repository: address, quantization, size, how it fits here
  swarmbox-models params [NAME] [--set KEY=VALUE ...] [--reset] [--headroom MB]
                                                       a model's parameters (context, n_cpu_moe, ubatch, kv, mtp; auto when unset)
                                                       and the GPU headroom, with the plan they give (JSON)
  swarmbox-models use [--model M] [--device D] [--context C] [--idle S] [--vision on|off]
                                                       choose them in the box: applied now, over the host keys (`host` undoes one)
  swarmbox-models tune NAME [--quick]                  measure configurations of NAME on the GPU and keep the fastest that fits
  swarmbox-models engine [status | update | reset] [--backend llamacpp|basalt] [--version TAG] [--device gpu|cpu]
                                                       the inference engine: what is installed, update it from its GitHub releases,
                                                       or go back to the pinned one (basalt: remove it)
  swarmbox-models endpoint                             what the endpoint file says (url, model, context, output, engine, images)
  swarmbox-models stop                                 unload the model now (the service keeps running)
  swarmbox-models --self-test                          check the install
  swarmbox-models --help | -h | help                   this help

fetch and add resume an interrupted download (its .part) and check the free space first; SIGTERM stops them with the .part kept.
An unknown model is exit 2 in every command, as a usage error is.

Files: <SB_RUN_DIR>/local-llm.json (the endpoint file: OpenCode's prepare.sh reads it when LOCAL_LLM_URL is unset),
<SB_RUN_DIR>/local-models/ (serve.lock, serve.pid, llama-server.pid), <state>/local-models/ (serve.log, llama-server.log).
"""
import argparse
import fcntl
import http.client
import json
import os
import signal
import sys
import time

from . import backends, catalogue, config, engine, gguf, hf, params, placement, plan, search, server, tune


def run_root():
    return os.environ.get("SB_RUN_DIR") or "/tmp/swarmbox"


def state_dir():
    if os.environ.get("SB_STATE_DIR"):
        base = os.environ["SB_STATE_DIR"]
    else:
        xdg = os.environ.get("XDG_STATE_HOME", "")
        base = os.path.join(xdg if xdg.startswith("/") else os.path.join(os.path.expanduser("~"), ".local", "state"), "swarmbox")
    return os.path.join(base, "local-models")


def endpoint_file():
    return os.path.join(run_root(), "local-llm.json")


def err(msg):
    print("swarmbox-models: " + msg, file=sys.stderr, flush=True)


def ask(path, port=config.PORT, method="GET", timeout=3):
    """(status, json) of the running service, or None when it does not answer."""
    try:
        c = http.client.HTTPConnection("127.0.0.1", port, timeout=timeout)
        c.request(method, path, headers={"Host": "127.0.0.1:%d" % port})
        r = c.getresponse()
        body = r.read()
        c.close()
        return r.status, json.loads(body or b"{}")
    except (OSError, ValueError):
        return None


def cmd_serve(args, cfg):
    host, _, port = args.listen.rpartition(":")
    port = int(port)
    run = os.path.join(run_root(), "local-models")
    os.makedirs(run, mode=0o700, exist_ok=True)
    lock = open(os.path.join(run, "serve.lock"), "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        err("a service runs already")
        return 0
    with open(os.path.join(run, "serve.pid"), "w") as f:
        f.write("%d\n" % os.getpid())
    logfile = None
    if args.log:
        os.makedirs(state_dir(), mode=0o700, exist_ok=True)
        logfile = os.path.join(state_dir(), "llama-server.log")
        out = open(os.path.join(state_dir(), "serve.log"), "a", buffering=1)
    else:
        out = sys.stderr

    def log(m):
        print("%s %s" % (time.strftime("%Y-%m-%d %H:%M:%S"), m), file=out, flush=True)

    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))   # so the finally of serve stops llama-server
    default = port == config.PORT
    try:
        server.serve(args.host_cfg, host or "127.0.0.1", port, log, logfile=logfile, endpoint_file=endpoint_file() if default else None,
                     pidfile=os.path.join(run, "llama-server.pid"))
    except OSError as e:
        log("cannot serve on %s: %s" % (args.listen, e))
        return 1
    return 0


def describe_gpu():
    free, total = engine.swarmbox_gpu.free_mb(), engine.swarmbox_gpu.total_mb()
    return "none" if free is None else "NVIDIA, %d MB free of %d" % (free, total)


def status_json(cfg, health, host=None):
    """What Settings > Local models shows (the Web Studio reads it): the settings, the GPU, the engines, each model of the catalogue (its
    size, its plan on this box: context, GPU memory, MoE layers on the CPU..., its parameters and tuning, downloaded or not, the one
    `auto` chooses), the headroom and the service."""
    free, total = engine.swarmbox_gpu.free_mb(), engine.swarmbox_gpu.total_mb()
    folder = engine.models_dir()
    have = set(catalogue.installed(folder))
    stored = params.load(folder)["models"]
    backend = server.Backend(cfg, lambda m: None)
    try:
        device = engine.place(cfg.device)[0]
        problem = ""
    except engine.GpuError as e:
        device, problem = None, str(e)
    running = bool(health and health[0] == 200)
    h = health[1] if running else {}
    return {
        "settings": {k: getattr(cfg, k) for k in params.SETTINGS},
        "host_settings": {k: getattr(host or cfg, k) for k in params.SETTINGS},
        "box_settings": params.load(folder)["settings"],
        "gpu": None if total is None else {"free_mb": free, "total_mb": total},
        "engines": {d: bool(engine.server_bin(d)) for d in ("gpu", "cpu")},
        "engine_info": {d: engine.info(d) for d in ("gpu", "cpu")},
        "basalt": backends.get("basalt").info("gpu"),
        "device": device,
        "problem": problem,
        "model": backend.model(),
        "auto": catalogue.auto(total) if device == "gpu" else catalogue.CPU_MODEL,
        "plan_device": placement.device_for(cfg),
        "headroom_mb": placement.headroom(folder),
        "models": [model_json(n, cfg, folder, n in have, stored.get(n, {}))
                   for n in sorted(catalogue.MODELS, key=lambda n: (bool(catalogue.MODELS[n].get("custom")), n))],
        "service": {"running": running, "url": "http://127.0.0.1:%d/v1" % config.PORT, "loaded": bool(h.get("loaded")),
                    "loaded_model": h.get("model") if h.get("loaded") else None, "loaded_device": h.get("device")},
    }


def model_json(name, cfg, folder, downloaded, stored):
    m = catalogue.MODELS[name]
    lay = placement.layout_of(name, folder)
    pl = placement.plan_for(name, cfg, folder=folder)
    pl = placement.cached_fit(name, cfg, folder, pl) or pl
    return {"name": name, "size": m["size"], "context": pl["context"], "need_mb": pl["gpu_mb"], "downloaded": downloaded,
            "custom": bool(m.get("custom")), "source": m.get("source", ""), "moe": plan.is_moe(lay), "mtp_capable": bool(lay["mtp_layers"]),
            "layers": lay["layers"], "trained_context": lay["trained_context"], "exact": lay["source"] == "gguf", "plan": pl,
            "params": {k: stored[k] for k in params.KEYS if k in stored}, "tuned": stored.get("tuned"),
            "reads_images": placement.reads_images(name, folder)}


def reload(cfg, names=None):
    """After a change of parameters: unload the model of the service when it is one of `names` (None: any), so that the next request
    loads it with them, and write the endpoint file again (its context may have changed)."""
    health = ask("/health")
    if health and health[0] == 200 and health[1].get("loaded") and (names is None or health[1].get("model") in names):
        ask("/admin/unload", method="POST")
    if os.path.exists(endpoint_file()):
        server.write_endpoint(endpoint_file(), server.endpoint(cfg, config.PORT, server.Backend(cfg, lambda m: None)))


def cmd_params(args, cfg):
    folder = engine.models_dir()
    if args.name and args.name not in catalogue.MODELS:
        return unknown_model(args.name)
    try:
        if args.headroom is not None:
            params.set_headroom(folder, args.headroom)
        if args.name and (args.set or args.reset):
            changes = {k: None for k in params.KEYS} if args.reset else {}
            for item in args.set or []:
                key, eq, value = item.partition("=")
                if not eq:
                    raise params.ParamError("give KEY=VALUE (not %r)" % item)
                changes[key.strip()] = value.strip()
            params.update(folder, args.name, changes, tuned={} if args.reset else None)
    except params.ParamError as e:
        err(str(e))
        return 2
    if args.headroom is not None:
        reload(cfg)
    elif args.name and (args.set or args.reset):
        reload(cfg, {args.name})
    out = {"headroom_mb": placement.headroom(folder)}
    if args.name:
        out.update(params=params.of(folder, args.name),
                   plan=placement.cached_fit(args.name, cfg, folder) or placement.plan_for(args.name, cfg, folder=folder))
    print(json.dumps(out))
    return 0


def cmd_use(args, cfg):
    """models.* chosen in the box (params.py "settings"): checked as the host keys are, kept, then the model in memory is unloaded and
    the endpoint file written again, so the next request loads what was chosen. OpenCode reads the endpoint file when it is prepared."""
    folder = engine.models_dir()
    changes = {k: (None if getattr(args, k) in ("host", "") else getattr(args, k)) for k in params.SETTINGS if getattr(args, k) is not None}
    if not changes:
        err("give --model, --device, --context, --idle or --vision (a value, or host)")
        return 2
    try:
        config.check(changes, args.host_cfg)
        if changes.get("model") and catalogue.MODELS.get(changes["model"]) and not catalogue.downloaded(changes["model"], folder):
            raise config.ConfigError("%s is not downloaded: run `swarmbox-models fetch %s`" % (changes["model"], changes["model"]))
        params.set_settings(folder, changes)
    except (config.ConfigError, params.ParamError) as e:
        err(str(e))
        return 2
    now = config.effective(args.host_cfg, folder)
    reload(now)
    print(json.dumps({"settings": now._asdict(), "box_settings": params.load(folder)["settings"]}))
    err("now: model %s, device %s, context %s, idle %s s, vision %s (a running OpenCode gets it at its next start)" % now)
    return 0


def _interrupt(*_):
    raise KeyboardInterrupt()


def unknown_model(name):
    """The usage error of a name that is not in the catalogue (exit 2, the same in fetch, remove, tune and params)."""
    err("unknown model '%s'; known: %s" % (name, ", ".join(sorted(catalogue.MODELS))))
    return 2


def cmd_tune(args, cfg):
    if args.name not in catalogue.MODELS:
        return unknown_model(args.name)
    signal.signal(signal.SIGTERM, _interrupt)   # Cancel: the finally blocks stop llama-server and free the lock
    try:
        best = tune.run(args.name, cfg, err, quick=args.quick, unload=lambda: ask("/admin/unload", method="POST"),
                        json_out=args.progress_json)
    except tune.TuneError as e:
        err(str(e))
        return 1
    except KeyboardInterrupt:
        return 130
    reload(cfg, {args.name})
    err("%s: kept %s (%.1f tokens/s, prefill %d tokens/s, %d MB of GPU memory)" % (args.name, tune.describe(best["plan"]),
                                                                                  best["gen_tps"], best["prefill_tps"], best["gpu_mb"]))
    return 0


def cmd_status(args, cfg):
    health = ask("/health")
    if args.quiet:
        return 0 if health and health[0] == 200 else 1
    if args.json:
        print(json.dumps(status_json(cfg, health, args.host_cfg)))
        return 0
    print("settings: model %s, device %s, context %s, idle %s s, vision %s" % cfg)
    print("gpu: %s" % describe_gpu())
    for device in ("gpu", "cpu"):
        ei = engine.info(device)
        desc = ("%s (%s)" % (ei["version"], ei["source"])) if ei["installed"] else "not installed"
        print("engine %s: %s" % (device, desc))
    have = catalogue.installed(engine.models_dir())
    print("models: %s" % (", ".join(have) or "none downloaded"))
    if health and health[0] == 200:
        h = health[1]
        print("service: http://127.0.0.1:%d/v1, %s" % (config.PORT, "%s loaded on the %s" % (h["model"], (h["device"] or "").upper())
                                                         if h.get("loaded") else "%s not loaded (loads on the first request)" % h["model"]))
    else:
        print("service: not running (it starts with the box; or run: swarmbox-models serve --log &)")
    return 0


def cmd_install(args, cfg):
    def log(m):
        err(m)
    device = engine.wanted(cfg.device)
    try:
        engine.install(device, log)
    except engine.GpuError as e:
        if device != "gpu" or cfg.device == "gpu":
            err(str(e))
            return 1
        err("%s; the CPU engine is used instead" % e)
        device = "cpu"
        try:
            engine.install(device, log)
        except engine.GpuError as e2:
            err(str(e2))
            return 1
    name = cfg.model if cfg.model != "auto" else (
        catalogue.auto(engine.swarmbox_gpu.total_mb()) if device == "gpu" else catalogue.CPU_MODEL)
    if name not in catalogue.installed(engine.models_dir()):
        log("downloading the model %s (%.1f GB, once)" % (name, catalogue.MODELS[name]["size"] / 1e9))
        try:
            catalogue.fetch(name, engine.models_dir(), log)
        except catalogue.ModelError as e:
            err(str(e))
            return 1
    log("installed: %s on the %s" % (name, device.upper()))
    return 0


def cmd_list(args, cfg):
    have = set(catalogue.installed(engine.models_dir()))
    total = engine.swarmbox_gpu.total_mb()
    chosen = catalogue.auto(total)
    for name in sorted(catalogue.MODELS):
        m = catalogue.MODELS[name]
        pl = placement.plan_for(name, cfg)
        print("%-16s %5.1f GB  %s  %s%s%s" % (name, m["size"] / 1e9, tune.describe(pl),
                                                               "downloaded" if name in have else "-",
                                                               "  (auto)" if name == chosen else "",
                                                               "  (added: %s)" % m["source"] if m.get("custom") else ""))
    return 0


STOPPED = "stopped; run it again to resume the download"


def cmd_fetch(args, cfg):
    if args.name not in catalogue.MODELS:
        return unknown_model(args.name)
    signal.signal(signal.SIGTERM, _interrupt)   # the Studio's cancel and its time limit: the .part stays for the next run
    try:
        catalogue.fetch(args.name, engine.models_dir(), err)
    except catalogue.ModelError as e:
        err(str(e))
        return 1
    except KeyboardInterrupt:
        err("%s: %s" % (args.name, STOPPED))
        return 130
    err("%s is downloaded" % args.name)
    return 0


def cmd_add(args, cfg):
    """Add one .gguf of Hugging Face: pin it (commit, size, SHA-256 from the Hub), read its header before the download (a GGUF the engine
    reads, the memory it needs), download it with the checks of `fetch`, then record it (catalogue.add_custom)."""
    folder = engine.models_dir()
    name = None
    signal.signal(signal.SIGTERM, _interrupt)   # as in fetch: the .part stays, the same `add` resumes it
    try:
        repo, rev, path = hf.parse_ref(args.ref)
        name = args.name or hf.default_name(path)
        if not catalogue.NAME_RE.match(name):
            raise hf.HfError("'%s' cannot be a name: lower case letters, digits and . _ -, at most 41 (--name NAME)" % name)
        if name in catalogue.BUILTIN:
            raise hf.HfError("%s is a model of the catalogue: give another name (--name NAME)" % name)
        err("asking Hugging Face for %s of %s" % (path, repo))
        entry = hf.resolve(repo, rev, path)
        old = catalogue.MODELS.get(name)
        if old is not None:
            if (old["repo"], old["revision"], old["file"]) == (entry["repo"], entry["revision"], entry["file"]) \
                    and name in catalogue.installed(folder):
                err("%s is added already" % name)
                return 0
            raise hf.HfError("the name %s is taken by another model: give another one (--name NAME)" % name)
        entry["source"] = "https://huggingface.co/%s/blob/%s/%s" % (repo, entry["revision"], path)
        be = backends.for_model(path)
        is_basalt = be.name == "basalt"
        if is_basalt:
            entry["backend"] = "basalt"
            entry.update(layers=1, kv_heads=1, head_dim=1, context=262144, trained_context=262144)
            shape = {"arch": "basalt", "layers": 1}
        else:
            shape = gguf.shape(hf.head_meta(entry))
            entry.update(layers=1, kv_heads=1, head_dim=1, context=plan.AUTO_MIN)   # until the header is read
            if shape:
                entry.update(layers=shape["layers"], kv_heads=shape["kv_heads"], head_dim=shape["head_dim"],
                             context=shape["trained_context"], trained_context=shape["trained_context"])
        catalogue.MODELS[name] = dict(entry, custom=True)
        if shape and not is_basalt:
            err("%s: %s, %.1f GB, %d layers" % (name, shape["arch"], entry["size"] / 1e9, shape["layers"]))
        elif is_basalt:
            err("%s: basalt pack, %.1f GB" % (name, entry["size"] / 1e9))
        err("downloading %s (%.1f GB%s, once)" % (name, entry["size"] / 1e9,
                                                  " in %d parts" % len(entry["parts"]) if entry.get("parts") else ""))
        catalogue.fetch(name, folder, err)
        if not shape and not is_basalt:   # the header was longer than the first megabytes
            with open(catalogue.path(name, folder), "rb") as f:
                shape = gguf.shape(gguf.read_meta(f))
            if not shape:
                catalogue.remove(name, folder)
                raise hf.HfError("%s has no layer count, attention heads or context length in its header: the engine cannot place it" % path)
            entry.update(layers=shape["layers"], kv_heads=shape["kv_heads"], head_dim=shape["head_dim"],
                         context=shape["trained_context"], trained_context=shape["trained_context"])
        catalogue.add_custom(folder, name, entry)
        err("%s is added: %s on this box; choose it with models.model %s, tune it with swarmbox-models tune %s"
            % (name, tune.describe(placement.plan_for(name, cfg, folder=folder)), name, name))
        return 0
    except (hf.HfError, gguf.GgufError, catalogue.ModelError, OSError, KeyboardInterrupt) as e:
        if name and name not in catalogue.BUILTIN and name not in catalogue._read_user(folder):
            catalogue.MODELS.pop(name, None)
        if isinstance(e, KeyboardInterrupt):
            err(STOPPED)
            return 130
        err(str(e))
        return 1


def cmd_search(args, cfg):
    try:
        rows = search.search(args.query, args.limit)
    except search.SearchError as e:
        err(str(e))
        return 1
    if args.json:
        print(json.dumps({"query": args.query, "weights": search.SCORE_WEIGHTS, "results": rows}))
        return 0
    if not rows:
        err("no GGUF repository on Hugging Face for '%s'" % args.query)
        return 0
    for r in rows:
        print("%3d  %-56s %9s dl  %5d likes  %-10s%s" % (r["score"], r["repo"], _count(r["downloads"]), r["likes"], r["trust_why"],
                                                        "  gated: cannot be added" if r["gated"] else ""))
    err("score = %d%% relevance + %d%% popularity + %d%% trust; the files of one: swarmbox-models files REPO"
        % tuple(round(100 * search.SCORE_WEIGHTS[k]) for k in ("relevance", "popularity", "trust")))
    return 0


def _count(n):
    return "%.1fM" % (n / 1e6) if n >= 1e6 else "%.1fk" % (n / 1e3) if n >= 1e3 else str(n)


def cmd_files(args, cfg):
    folder = engine.models_dir()
    total = engine.swarmbox_gpu.total_mb() if placement.device_for(cfg) == "gpu" else None
    try:
        out = search.files(args.repo, total, placement.headroom(folder), placement.ram_available_mb())
    except search.SearchError as e:
        err(str(e))
        return 1
    if args.json:
        print(json.dumps(dict(out, gpu_total_mb=total, headroom_mb=placement.headroom(folder))))
        return 0
    for m in out["models"]:
        print("%-12s %6.1f GB  %-8s %s%s%s" % (m["quant"] or "-", m["size"] / 1e9, m["fit"] or "-", m["ref"],
                                               "  (%d parts)" % m["parts"] if m["parts"] > 1 else "",
                                               "  <- recommended" if m["ref"] == out["recommended"] else ""))
    if not out["models"]:
        err("%s has no .gguf model" % args.repo)
    else:
        err("fit is a guess from the size (gpu: all on the GPU; offload: some in RAM, slower); add one with swarmbox-models add ADDRESS")
    return 0


def cmd_remove(args, cfg):
    if args.name not in catalogue.MODELS:
        return unknown_model(args.name)
    custom = catalogue.MODELS[args.name].get("custom")
    gone = catalogue.remove(args.name, engine.models_dir())
    try:
        os.unlink(os.path.join(engine.models_dir(), ".layout-%s.json" % args.name))
    except OSError:
        pass
    if custom:
        params.forget(engine.models_dir(), args.name)
    err("%s %s" % (args.name, "is deleted" if gone else "was not downloaded"))
    return 0


def _clear_fit_caches(folder):
    try:
        for fn in os.listdir(folder):
            if fn.startswith(".fit-") and fn.endswith(".json"):
                try:
                    os.unlink(os.path.join(folder, fn))
                except OSError:
                    pass
    except OSError:
        pass


def cmd_engine(args, cfg):
    """Inspect, update (from official GitHub releases), or reset/remove an inference engine backend (llamacpp or basalt)."""
    action = args.action or "status"
    be_name = getattr(args, "backend", None) or "llamacpp"
    be = backends.get(be_name)
    device = args.device or ("gpu" if be_name == "basalt" else engine.wanted(cfg.device))
    if action == "status":
        print(json.dumps({"backend": be_name, "device": device, "gpu": engine.info("gpu"), "cpu": engine.info("cpu"),
                          "basalt": backends.get("basalt").info("gpu")}))
        return 0
    if action == "update":
        try:
            got = be.update(device, log=err, tag=args.version, progress_json=args.progress_json)
        except engine.GpuError as e:
            err(str(e))
            return 1
        _clear_fit_caches(engine.models_dir())
        reload(cfg)
        print(json.dumps({"backend": be_name, "device": device, **got}))
        err("engine %s (%s) is now %s (%s)" % (be_name, device, got["version"], got["source"]))
        return 0
    if action == "reset":
        removed = be.reset(device)
        _clear_fit_caches(engine.models_dir())
        reload(cfg)
        got = be.info(device)
        print(json.dumps({"backend": be_name, "device": device, "removed": removed, **got}))
        if be_name == "basalt":
            err("basalt removed" if removed else "basalt is not installed")
        else:
            err("engine %s reset to pinned llama.cpp %s" % (device, got["version"] or engine.PINNED_VERSION)
                if removed else "engine %s already uses the pinned llama.cpp %s" % (device, got["version"] or engine.PINNED_VERSION))
        return 0
    err("unknown engine action '%s' (use status, update or reset)" % action)
    return 2


def cmd_endpoint(args, cfg):
    print(json.dumps(server.endpoint(cfg, config.PORT, server.Backend(cfg, lambda m: None))))
    return 0


def cmd_stop(args, cfg):
    got = ask("/admin/unload", method="POST")
    if got is None:
        err("the service is not running")
        return 1
    err("the model is unloaded" if got[0] == 200 else got[1].get("error", {}).get("message", "failed"))
    return 0 if got[0] == 200 else 1


def self_test():
    cfg = config.load()
    assert catalogue.auto(None) == catalogue.CPU_MODEL
    assert set(engine.STORE) == {"gpu", "cpu"}
    print("swarmbox-models: ok (model %s, device %s)" % (cfg.model, cfg.device))
    return 0


class Parser(argparse.ArgumentParser):
    """A usage error is one line and a pointer to --help on stderr, exit 2 (the convention of the box's commands)."""

    def error(self, message):
        self.exit(2, "%s: %s\ntry: %s --help\n" % (self.prog, message, self.prog.split()[0]))


def main(argv=None):
    argv = sys.argv[1:] if argv is None else list(argv)
    if argv[:1] in (["help"], ["-h"], ["--help"]):
        print(__doc__.strip())
        return 0
    p = Parser(prog="swarmbox-models", description="Language models in the box (docs/local-models.md).")
    p.add_argument("--self-test", action="store_true")
    sub = p.add_subparsers(dest="cmd", prog="swarmbox-models")
    s = sub.add_parser("serve")
    s.add_argument("--listen", default="127.0.0.1:%d" % config.PORT)
    s.add_argument("--log", action="store_true", help="write serve.log and llama-server.log in the state folder")
    s = sub.add_parser("status")
    s.add_argument("-q", "--quiet", action="store_true")
    s.add_argument("--json", action="store_true", help="the status as one JSON object (Settings > Local models)")
    sub.add_parser("install")
    sub.add_parser("list")
    for name in ("fetch", "remove"):
        s = sub.add_parser(name)
        s.add_argument("name")
    s = sub.add_parser("add", help="add a .gguf file of Hugging Face (its address) and download it")
    s.add_argument("ref", help="https://huggingface.co/OWNER/REPO/blob/main/FILE.gguf, or OWNER/REPO/FILE.gguf")
    s.add_argument("--name", help="the name for models.model (default: from the file name)")
    s = sub.add_parser("search", help="GGUF repositories of Hugging Face, ranked by relevance, popularity and trust")
    s.add_argument("query")
    s.add_argument("--limit", type=int, default=15)
    s.add_argument("--json", action="store_true")
    s = sub.add_parser("files", help="the models of one repository of Hugging Face, with how each fits on this box")
    s.add_argument("repo", help="OWNER/NAME")
    s.add_argument("--json", action="store_true")
    s = sub.add_parser("params", help="a model's parameters and the GPU headroom, with the plan they give")
    s.add_argument("name", nargs="?")
    s.add_argument("--set", action="append", metavar="KEY=VALUE", help="context, n_cpu_moe, ubatch, kv or mtp; VALUE auto unsets it")
    s.add_argument("--reset", action="store_true", help="every parameter of NAME back to auto (and its tuning forgotten)")
    s.add_argument("--headroom", metavar="MB", help="the GPU memory a plan leaves free (auto: %d)" % plan.DEFAULT_HEADROOM_MB)
    s = sub.add_parser("use", help="choose the model, device, context or idle time in the box: applies now, over the host keys")
    for key in params.SETTINGS:
        s.add_argument("--" + key, metavar="VALUE", help="as models.%s; `host` goes back to the host key" % key)
    s = sub.add_parser("tune", help="measure configurations of a model on the GPU and keep the fastest that fits")
    s.add_argument("name")
    s.add_argument("--quick", action="store_true", help="a few configurations only")
    s.add_argument("--progress-json", action="store_true", help="also its state as `@tune {json}` lines on stderr (Settings reads them)")
    s = sub.add_parser("engine", help="inspect, update (GitHub release) or reset/remove an inference engine (llamacpp or basalt)")
    s.add_argument("action", nargs="?", choices=("status", "update", "reset"), default="status")
    s.add_argument("--backend", choices=("llamacpp", "basalt"), default="llamacpp", help="which engine backend (default: llamacpp)")
    s.add_argument("--version", metavar="TAG", help="specific release tag (e.g. b12986 or v0.6.2); default: latest with binaries")
    s.add_argument("--device", choices=("gpu", "cpu"), help="which device engine to act on (default: the active device)")
    s.add_argument("--progress-json", action="store_true", help="emit `@engine {json}` progress lines on stderr")
    sub.add_parser("endpoint")
    sub.add_parser("stop")
    args = p.parse_args(argv)
    catalogue.load_custom(engine.models_dir())   # the user's models are names of the catalogue for the settings too
    if args.self_test:
        return self_test()
    if not args.cmd:
        print(__doc__.strip(), file=sys.stderr)   # as the box's other commands do with no command: the help, as a usage error
        return 2
    try:
        host = config.load()
    except config.ConfigError as e:
        err(str(e))
        return 2
    args.host_cfg = host
    cfg = config.effective(host, engine.models_dir())
    return {"serve": cmd_serve, "status": cmd_status, "install": cmd_install, "list": cmd_list, "fetch": cmd_fetch,
            "remove": cmd_remove, "add": cmd_add, "search": cmd_search, "files": cmd_files, "params": cmd_params,
            "tune": cmd_tune, "use": cmd_use, "engine": cmd_engine, "endpoint": cmd_endpoint, "stop": cmd_stop}[args.cmd](args, cfg)


if __name__ == "__main__":
    sys.exit(main())
