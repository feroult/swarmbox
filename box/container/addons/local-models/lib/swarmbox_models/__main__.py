"""swarmbox-models: the local-models addon (docs/local-models.md).

  swarmbox-models serve [--listen HOST:PORT] [--log]   the service (prepare.sh starts it at every box start); one per box
  swarmbox-models status [-q]                          the engine, the models, the settings, the GPU and whether the service runs
  swarmbox-models install                              the engine of the box (GPU or CPU) and the model of the settings (install.sh)
  swarmbox-models list                                 the catalogue, with what is downloaded
  swarmbox-models fetch NAME | remove NAME             download or delete a model of the catalogue
  swarmbox-models endpoint                             what the endpoint file says (url, model, context, output)
  swarmbox-models stop                                 unload the model now (the service keeps running)
  swarmbox-models --self-test                          check the install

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

from . import catalogue, config, engine, server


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
    print("swarmbox-models: " + msg, file=sys.stderr)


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
        server.serve(cfg, host or "127.0.0.1", port, log, logfile=logfile, endpoint_file=endpoint_file() if default else None,
                     pidfile=os.path.join(run, "llama-server.pid"))
    except OSError as e:
        log("cannot serve on %s: %s" % (args.listen, e))
        return 1
    return 0


def describe_gpu():
    free, total = engine.swarmbox_gpu.free_mb(), engine.swarmbox_gpu.total_mb()
    return "none" if free is None else "NVIDIA, %d MB free of %d" % (free, total)


def cmd_status(args, cfg):
    health = ask("/health")
    if args.quiet:
        return 0 if health and health[0] == 200 else 1
    print("settings: model %s, device %s, context %s, idle %s s" % (cfg.model, cfg.device, cfg.context, cfg.idle))
    print("gpu: %s" % describe_gpu())
    for device in ("gpu", "cpu"):
        print("engine %s: %s" % (device, "installed" if engine.server_bin(device) else "not installed"))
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
        print("%-10s %5.1f GB  GPU %5d MB at %d tokens  %s%s" % (name, m["size"] / 1e9, catalogue.need_mb(name), m["context"],
                                                               "downloaded" if name in have else "-",
                                                               "  (auto)" if name == chosen else ""))
    return 0


def cmd_fetch(args, cfg):
    try:
        catalogue.fetch(args.name, engine.models_dir(), err)
    except catalogue.ModelError as e:
        err(str(e))
        return 1
    err("%s is downloaded" % args.name)
    return 0


def cmd_remove(args, cfg):
    if args.name not in catalogue.MODELS:
        err("unknown model '%s'" % args.name)
        return 2
    err("%s %s" % (args.name, "is deleted" if catalogue.remove(args.name, engine.models_dir()) else "was not downloaded"))
    return 0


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


def main(argv=None):
    p = argparse.ArgumentParser(prog="swarmbox-models", description="Language models in the box (docs/local-models.md).")
    p.add_argument("--self-test", action="store_true")
    sub = p.add_subparsers(dest="cmd")
    s = sub.add_parser("serve")
    s.add_argument("--listen", default="127.0.0.1:%d" % config.PORT)
    s.add_argument("--log", action="store_true", help="write serve.log and llama-server.log in the state folder")
    s = sub.add_parser("status")
    s.add_argument("-q", "--quiet", action="store_true")
    sub.add_parser("install")
    sub.add_parser("list")
    for name in ("fetch", "remove"):
        s = sub.add_parser(name)
        s.add_argument("name")
    sub.add_parser("endpoint")
    sub.add_parser("stop")
    args = p.parse_args(argv)
    if args.self_test:
        return self_test()
    if not args.cmd:
        p.print_help()
        return 2
    try:
        cfg = config.load()
    except config.ConfigError as e:
        err(str(e))
        return 2
    return {"serve": cmd_serve, "status": cmd_status, "install": cmd_install, "list": cmd_list, "fetch": cmd_fetch,
            "remove": cmd_remove, "endpoint": cmd_endpoint, "stop": cmd_stop}[args.cmd](args, cfg)


if __name__ == "__main__":
    sys.exit(main())
