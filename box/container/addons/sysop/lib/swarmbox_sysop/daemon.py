"""The light part of `serve`: the log of the daemon (--log) and the watcher (--watch). It imports nothing heavy, so the watcher, a process that
lives as long as the box, does not hold the whole package in memory (__main__ runs `serve --watch` with this module alone; cli.py re-exports it).
"""
import os
import sys

from . import watch

LOG_MAX = 1 << 20      # serve.log is moved to serve.log.1 past this (one old file), at the start of the service and then every minute while it runs


def _open_log(pth):
    """serve.log, appended, mode 0600: its descriptor (the caller closes it)"""
    return os.open(pth.log, os.O_WRONLY | os.O_APPEND | os.O_CREAT | os.O_NOFOLLOW, 0o600)


def rotate_log(pth):
    """Past LOG_MAX move serve.log to serve.log.1 (the older one is replaced) and point standard output and error at a new serve.log. True when it rotated.
    For the daemon (--log): without this the log of a service that runs for months only grows."""
    try:
        if os.path.getsize(pth.log) <= LOG_MAX:
            return False
        os.replace(pth.log, pth.log + ".1")
        fd = _open_log(pth)
    except OSError:
        return False
    try:
        sys.stdout.flush()
        sys.stderr.flush()
    except (OSError, ValueError):
        pass
    os.dup2(fd, 1)
    os.dup2(fd, 2)
    os.close(fd)
    return True


def _daemonize(pth):
    """What `serve --log` does first: no inherited descriptors (the caller may hold a pipe or a lock), output to serve.log."""
    try:
        os.closerange(3, 256)
    except OSError:
        pass
    pth.make()
    try:
        if os.path.getsize(pth.log) > LOG_MAX:
            os.replace(pth.log, pth.log + ".1")
    except OSError:
        pass
    fd = _open_log(pth)
    null = os.open(os.devnull, os.O_RDONLY)
    os.dup2(null, 0)
    os.dup2(fd, 1)
    os.dup2(fd, 2)
    for x in (fd, null):
        if x > 2:
            os.close(x)


def cmd_watch(args, pth):
    """serve --watch: the watcher (watch.py) runs `serve` (the same options, without --watch) as a child and starts it again when it dies."""
    argv = [sys.executable, "-B", "-m", "swarmbox_sysop", "serve"] + (["--log"] if args.log else []) + (["--dock"] if args.dock else [])
    return watch.Watcher(pth, argv).run()
