"""swarmbox-voice: the command of the voice addon. Voice is an input: it turns audio into a goal on the bus and does nothing else.

  swarmbox-voice serve [--listen 127.0.0.1:17682] [--allow-host NAME ...]   the HTTP service (loopback only)
  swarmbox-voice front [--listen 0.0.0.0:7681] -- SERVER ARGS...            health and audio on the web port, the web server behind
  swarmbox-voice model list | fetch NAME | remove parakeet-v3              the multilingual Whisper models and Parakeet
  swarmbox-voice gpu status | install [--if-present] | remove               the GPU part (CUDA whisper.cpp from Nix, gpu.py)
  swarmbox-voice say TEXT...                                                publish a goal on the bus, as if it was spoken (no microphone)
  swarmbox-voice --self-test                                                checks the install without a model

Settings come from SWARMBOX_VOICE_* (see config.py). Nothing here runs on its own: `swarmbox addon install voice` installs it.
"""
import argparse
import os
import signal
import sys
import threading

from . import config as vconfig
from . import front, gpu, models, parakeet, server, stt

DEFAULT_LISTEN = "127.0.0.1:17682"


def _cfg():
    try:
        return vconfig.load(os.environ)
    except vconfig.ConfigError as e:
        print("swarmbox-voice: %s" % e, file=sys.stderr)
        raise SystemExit(2)


def cmd_front(args, server_args):
    return front.run(args, server_args)


# how often serve_forever looks for a stop asked by term_handler (a signal does not cut its select short: Python resumes the wait)
STOP_POLL = 0.05


def term_handler(httpd):
    """The SIGTERM handler of `serve`. It never raises: it used to raise KeyboardInterrupt wherever the main thread was, and inside the
    Thread.start() of a request that became "release unlocked lock", which socketserver logged before serving on with SIGTERM already
    ignored (the front then waited its 3 s and killed the service). It asks serve_forever to end, from a thread of its own (shutdown() waits for
    the loop, so it cannot run in the main thread that runs it). The front sends one SIGTERM and, when it exits, the kernel sends a second
    (--die-with-parent): that one does nothing."""
    asked = threading.Event()

    def on_term(*_):
        if not asked.is_set():
            asked.set()
            try:
                threading.Thread(target=httpd.shutdown, name="swarmbox-voice-stop", daemon=True).start()
            except RuntimeError:   # the interpreter is already shutting down
                pass
    return on_term


def cmd_serve(args):
    if args.die_with_parent:
        front.pdeathsig()
    host, _, port = args.listen.rpartition(":")
    try:
        svc = server.Service(_cfg(), log=lambda text: front.log(text, "voice"))   # its lines go to web-terminal.log, beside the front's
        httpd = server.make_server(svc, host or "127.0.0.1", int(port), args.allow_host)
    except (ValueError, OSError) as e:
        front.log(str(e), "voice")
        return 2
    signal.signal(signal.SIGTERM, term_handler(httpd))
    gpu_in_background(svc.cfg, svc.log)
    parakeet_in_background(svc.cfg, svc.log)
    front.log("listening on http://%s:%d/voice/" % httpd.server_address[:2], "voice")
    try:
        httpd.serve_forever(poll_interval=STOP_POLL)
    except KeyboardInterrupt:   # Ctrl-C
        pass
    finally:
        signal.signal(signal.SIGTERM, signal.SIG_IGN)   # stopping already: a later SIGTERM (--die-with-parent) has nothing to do
        httpd.server_close()
    return 0


def gpu_model(cfg):
    """The Whisper model of the GPU for this setting: with Parakeet (which runs on the CPU only) the one `auto` would use."""
    return stt.model_for("auto" if cfg.stt_model == parakeet.NAME else cfg.stt_model, "gpu")


def gpu_wanted(cfg):
    """True when the setting asks for the GPU, the box has one and the GPU part (build or model) is missing."""
    if cfg.stt_device == "cpu" or cfg.stt_model == parakeet.NAME or not gpu.supported() or not gpu.present():
        return False   # Parakeet runs on the CPU: the GPU build of Whisper is not needed for it
    model = stt.model_for(cfg.stt_model, "gpu")
    return gpu.whisper_bin() is None or (model in models.MODELS and model not in models.installed(stt.models_dir()))


def gpu_in_background(cfg, log, now=None):
    """At the start of the service: fetch the GPU part when it is wanted and missing (a box that got its GPU after the install, a
    device setting changed from cpu, an install of an older version). Recordings use the CPU meanwhile. A failure is logged and not
    tried again by the service for gpu.RETRY_AFTER; `swarmbox-voice gpu install` tries at once. Returns the thread, or None."""
    import time
    if not gpu_wanted(cfg) or gpu.failed_recently(time.time() if now is None else now):
        return None

    def work():
        try:
            gpu.install(lambda m: log("gpu: " + m), stt.models_dir(), stt.model_for(cfg.stt_model, "gpu"))
            gpu.mark_failed(False)
        except (gpu.GpuError, OSError) as e:
            gpu.mark_failed(True)
            log("gpu: not installed, the CPU is used: %s" % e)
    t = threading.Thread(target=work, name="swarmbox-voice-gpu", daemon=True)
    t.start()
    return t


def parakeet_in_background(cfg, log, now=None):
    """At the start of the service: download Parakeet when the setting asks for it and it is not here (it is not fetched at install
    unless the setting was already parakeet-v3). Recordings use Whisper's CPU model meanwhile (stt.attempts). A failure is logged and
    not tried again by the service for gpu.RETRY_AFTER; `swarmbox-voice model fetch parakeet-v3` tries at once. Returns the thread, or None."""
    import time
    folder = stt.models_dir()
    if cfg.stt_model != parakeet.NAME or parakeet.installed(folder) or parakeet.failed_recently(folder, time.time() if now is None else now):
        return None

    def work():
        try:
            parakeet.fetch(folder, log=lambda m: log("parakeet: " + m))
            parakeet.mark_failed(folder, False)
            log("parakeet: installed, the next recording uses it")
        except (parakeet.ParakeetError, OSError) as e:
            parakeet.mark_failed(folder, True)
            log("parakeet: not installed, Whisper is used: %s" % e)
    t = threading.Thread(target=work, name="swarmbox-voice-parakeet", daemon=True)
    t.start()
    return t


def cmd_gpu(args):
    cfg = _cfg()
    if args.action == "status":
        free = gpu.free_mb()
        exe = gpu.whisper_bin()
        model = gpu_model(cfg)
        print("device setting  %s" % cfg.stt_device)
        print("GPU             %s" % ("none" if free is None else "NVIDIA, %d MB free" % free))
        print("GPU build       %s" % (exe or "not installed"))
        print("GPU model       %s (%s)" % (model, "downloaded" if os.path.isfile(stt.model_path(model)) else "not downloaded"))
        tries = stt.attempts(cfg.stt_model, cfg.stt_device) if exe or cfg.stt_device != "gpu" else []
        print("now a recording %s" % (" then ".join("%s (%s)" % (w, m) for w, _, m in tries) or "fails: the GPU build is missing"))
        return 0
    if args.action == "remove":
        print("swarmbox-voice: %s" % ("the GPU part is removed; `swarmbox-stack gc` frees its disk" if gpu.remove() else "the GPU part was not installed"),
              file=sys.stderr)
        return 0
    if args.if_present and (cfg.stt_device == "cpu" or cfg.stt_model == parakeet.NAME or not gpu.supported() or not gpu.present()):
        return 0
    try:
        gpu.install(lambda m: print("swarmbox-voice: " + m, file=sys.stderr), stt.models_dir(), gpu_model(cfg))
    except gpu.GpuError as e:
        print("swarmbox-voice: %s" % e, file=sys.stderr)
        return 1
    gpu.mark_failed(False)
    return 0


def cmd_model(args):
    folder = stt.models_dir()
    if args.action == "list":
        have = models.installed(folder)
        for name, (size, _) in models.MODELS.items():
            print("%-15s %5d MB  %s" % (name, size // 1000000, "installed" if name in have else "-"))
        print("%-15s %5d MB  %s" % (parakeet.NAME, parakeet.DOWNLOAD_MB, "installed" if parakeet.installed(folder) else "-"))
        return 0
    if not args.name:
        print("swarmbox-voice: model %s needs a name" % args.action, file=sys.stderr)
        return 2
    if args.action == "remove":
        if args.name != parakeet.NAME:
            print("swarmbox-voice: only %s can be removed (a Whisper model is one file in %s)" % (parakeet.NAME, folder), file=sys.stderr)
            return 2
        print("swarmbox-voice: %s" % ("%s is removed" % parakeet.NAME if parakeet.remove(folder) else "%s was not installed" % parakeet.NAME),
              file=sys.stderr)
        return 0
    if args.name == parakeet.NAME:
        def progress(label, done, total):
            print("\r%s %3d%%" % (label, 100 * done // total), end="", file=sys.stderr)
        try:
            path = parakeet.fetch(folder, progress=progress, log=lambda m: print("\nswarmbox-voice: " + m, file=sys.stderr))
        except parakeet.ParakeetError as e:
            print("\nswarmbox-voice: %s" % e, file=sys.stderr)
            return 1
        parakeet.mark_failed(folder, False)
        print("\n" + path, file=sys.stderr)
        return 0
    try:
        path = models.fetch(args.name, folder, progress=lambda d, t: print("\r%3d%%" % (100 * d // t), end="", file=sys.stderr))
    except models.ModelError as e:
        print("\nswarmbox-voice: %s" % e, file=sys.stderr)
        return 1
    print("\n" + path, file=sys.stderr)
    return 0


def cmd_say(args):
    """A typed goal, published like the one a spoken request becomes (to try the path without a microphone)."""
    text = " ".join(args.text)
    svc = server.Service(_cfg())
    name = svc.goal(text)
    if name == "sent":
        print("swarmbox-voice: goal sent", file=sys.stderr)
        return 0
    print("swarmbox-voice: %s" % server.STATES[name][1], file=sys.stderr)
    return {"nothing_heard": 2, "no_listener": 3, "busy": 7}.get(name, 4)


def self_test():
    cfg = _cfg()
    problems = []
    exe = stt.whisper_bin()
    if not os.access(exe, os.X_OK):
        problems.append("whisper-cli is missing: %s" % exe)
    model = stt.model_for(cfg.stt_model, "cpu")
    if model == parakeet.NAME:
        model = stt.CPU_MODEL   # what a recording uses until Parakeet is downloaded (the installer fetches it after this test)
    if not os.path.isfile(stt.model_path(model)):
        problems.append("the model %s is not downloaded (swarmbox-voice model fetch %s)" % (model, model))
    for p in problems:
        print("swarmbox-voice: " + p, file=sys.stderr)
    print("swarmbox-voice: self-test %s" % ("FAILED" if problems else "ok"), file=sys.stderr)
    return 1 if problems else 0


class _Parser(argparse.ArgumentParser):
    """An argument error is one line and a pointer to --help on stderr, exit 2 (the convention of the box's commands)."""

    def error(self, message):
        self.exit(2, "%s: %s\ntry: swarmbox-voice --help\n" % (self.prog, message))


def main(argv=None):
    ap = _Parser(prog="swarmbox-voice", description=__doc__.split("\n\n")[0],
                 formatter_class=argparse.RawDescriptionHelpFormatter, epilog=__doc__.split("\n\n")[1])
    ap.add_argument("--self-test", action="store_true")
    sub = ap.add_subparsers(dest="cmd")
    s = sub.add_parser("serve")
    s.add_argument("--listen", default=DEFAULT_LISTEN)
    s.add_argument("--allow-host", action="append", default=[])
    s.add_argument("--die-with-parent", action="store_true", help=argparse.SUPPRESS)
    s.set_defaults(fn=cmd_serve)
    m = sub.add_parser("model")
    m.add_argument("action", choices=("list", "fetch", "remove"))
    m.add_argument("name", nargs="?")
    m.set_defaults(fn=cmd_model)
    g = sub.add_parser("gpu", help="the GPU part: status, install, remove")
    g.add_argument("action", choices=("status", "install", "remove"))
    g.add_argument("--if-present", action="store_true",
                   help="install only when the box has an NVIDIA GPU, voice.stt.device is not cpu and voice.stt.model is not parakeet-v3")
    g.set_defaults(fn=cmd_gpu)
    f = sub.add_parser("front", help="serve the voice routes on the web port, with the web server command after --")
    front.add_arguments(f)
    sy = sub.add_parser("say", help="publish a goal on the bus, as if it was spoken",
                        description="Publish TEXT as a goal on the bus (the topic of voice.topic, source voice), as a spoken request would; no microphone needed.")
    sy.add_argument("text", nargs="+")
    sy.set_defaults(fn=cmd_say)
    argv = sys.argv[1:] if argv is None else list(argv)
    if argv[:1] == ["help"]:
        ap.print_help()
        return 0
    argv, server_args = front.split_command(argv) if "front" in argv[:1] else (argv, [])
    args = ap.parse_args(argv)
    if args.self_test:
        return self_test()
    if not args.cmd:
        ap.print_help(sys.stderr)
        return 2
    if args.cmd == "front":
        return cmd_front(args, server_args)
    return args.fn(args)


if __name__ == "__main__":
    sys.exit(main())
