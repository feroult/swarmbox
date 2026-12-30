"""Run one command and, when it ends, kill the processes it left behind (used by tests/run.sh).

Usage: python3 tests/support/reap_run.py COMMAND [ARGS...]

This process becomes a child subreaper (Linux prctl), so every process of the command that is orphaned is adopted by it and not by
PID 1. When the command exits, the adopted processes (and only those: the ones whose parent is this process) are killed by PID
and reaped; "reap_run: seconds S" and, when N is not zero, "reap_run: reaped N" go to stderr. Exit status: the command's. Without prctl (not Linux) it
just runs the command.
"""
import ctypes
import os
import signal
import subprocess
import sys
import time

PR_SET_CHILD_SUBREAPER = 36


def set_subreaper():
    """Mark this process as a Linux child subreaper so orphaned descendants are reparented to it."""
    try:
        return ctypes.CDLL(None, use_errno=True).prctl(PR_SET_CHILD_SUBREAPER, 1, 0, 0, 0) == 0
    except (OSError, AttributeError):
        return False


def restore_signals():
    """Reset SIGHUP/SIGTERM/SIGQUIT/SIGINT from ignored dispositions inherited from nohup/CI wrappers."""
    for sig in (signal.SIGHUP, signal.SIGTERM, signal.SIGQUIT):
        signal.signal(sig, signal.SIG_DFL)
    signal.signal(signal.SIGINT, signal.default_int_handler)


def children_of(pid):
    found = []
    for name in os.listdir("/proc"):
        if not name.isdigit():
            continue
        try:
            with open("/proc/%s/stat" % name) as f:
                stat = f.read()
        except OSError:
            continue
        # the command name may contain spaces and parentheses: the fields after the last ")" are fixed
        rest = stat[stat.rindex(")") + 2:].split()
        if int(rest[1]) == pid:
            found.append((int(name), rest[0]))   # (pid, state)
    return found


def cmdline(pid):
    try:
        with open("/proc/%d/cmdline" % pid, "rb") as f:
            return f.read().replace(b"\0", b" ").decode("utf-8", "replace").strip()[:70] or "?"
    except OSError:
        return "?"


def _drain_zombies():
    """Collect any already-dead children; returns True if no children remain at all (ECHILD)."""
    while True:
        try:
            pid, _ = os.waitpid(-1, os.WNOHANG)
        except ChildProcessError:
            return True
        if pid == 0:
            return False


def reap_orphans(me=None):
    """Kill and reap any child processes still attached to this subreaper. Returns (reaped_count, cmdlines)."""
    if _drain_zombies():
        return 0, []
    if me is None:
        me = os.getpid()
    # each process counts once: on a loaded machine a SIGKILLed process may still be listed, not yet a zombie, on the next scan
    # (it was counted again on every scan: "reaped 4" for one leaked process); it is sent the signal again, which costs nothing
    killed = {}
    for _ in range(5):
        kids = children_of(me)
        if not kids:
            break
        for pid, state in kids:
            if state == "Z":   # already dead, only waiting to be collected
                continue
            name = killed.get(pid) or cmdline(pid)
            try:
                os.kill(pid, signal.SIGKILL)
            except OSError:
                continue
            killed[pid] = name
        time.sleep(0.02)
        if _drain_zombies():
            break
    return len(killed), list(killed.values())


def supervise(pid):
    """Wait for child `pid` and collect every orphan that ends meanwhile, as PID 1 does in a box; returns its wait status. A dead orphan nobody
    collects is still a member of its group: a program that waits for the group to be gone would wait for its whole limit."""
    while True:
        try:
            got, status = os.waitpid(-1, 0)
        except InterruptedError:
            continue
        if got == pid:
            return status


def exit_code(status):
    if os.WIFEXITED(status):
        return os.WEXITSTATUS(status)
    if os.WIFSIGNALED(status):
        return 128 + os.WTERMSIG(status)
    return 1


def main(argv):
    if not argv:
        print(__doc__, file=sys.stderr)
        return 2
    subreaper = set_subreaper()
    # A runner started with nohup, setsid wrappers or a CI agent can hand down SIGHUP/SIGINT/SIGTERM as ignored; an ignored signal
    # stays ignored through exec and a shell cannot trap it, so the tests that signal a helper would wait for their timeout.
    # Give the command the default dispositions (the test files do the same for themselves, see restore_signals in them).
    restore_signals()
    started = time.time()
    p = subprocess.Popen(argv)
    try:
        status = supervise(p.pid)
    except KeyboardInterrupt:
        os.kill(p.pid, signal.SIGINT)
        status = supervise(p.pid)
    rc = p.returncode = exit_code(status)
    reaped, left = reap_orphans() if subreaper else (0, [])
    print("reap_run: seconds %.1f" % (time.time() - started), file=sys.stderr)
    if reaped:
        print("reap_run: reaped %d" % reaped, file=sys.stderr)
        print("reap_run: left behind: %s" % " | ".join(left), file=sys.stderr)   # which test leaks: the first words of each command
    return rc


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
