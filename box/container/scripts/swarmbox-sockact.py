#!/usr/bin/python3 -S
"""swarmbox-sockact SOCKET COMMAND [ARG...]: socket activation for a service that is rarely used, so that it holds no memory while nobody
talks to it (the nested Podman API service: ~55 MB, used only by `podman -c <box>` from the host).

It listens on the unix socket SOCKET itself and, when a client connects, starts COMMAND with the listening socket as file descriptor 3
(LISTEN_FDS=1, LISTEN_PID: the protocol of systemd's socket units, which `podman system service` speaks). COMMAND accepts the connection
and the ones after it, and ends by itself when idle (`--time=N`); the socket stays here, so the next client starts it again. No connection
is lost in between: they wait in the listen queue.

  * A COMMAND that fails within FAST seconds is a broken start (it would be started again at once by the same waiting client): the waiting
    connections are accepted and closed, so their clients fail now instead of hanging, and the next start waits 1, 2, 4 ... 30 s.
  * SIGTERM, SIGINT, SIGHUP: COMMAND gets SIGTERM (SIGKILL after 10 s), the socket is removed, exit 0.
  * Exit 1 when the socket cannot be made (its reason on standard error).

The standard library only, without site (-S): it lives as long as the box, at ~3 MB.
"""
import os
import select
import signal
import socket
import sys
import time

FAST = float(os.environ.get("SWARMBOX_TEST_SOCKACT_FAST", "1.0"))        # seconds: a COMMAND that ends sooner with a failure did not start
BACKOFF = (1.0, 2.0, 4.0, 8.0, 16.0, 30.0)
KILL_AFTER = 10.0


class Stop(Exception):
    pass


def say(msg):
    try:
        sys.stderr.write("swarmbox-sockact: %s\n" % msg)
        sys.stderr.flush()
    except (OSError, ValueError):
        pass


def listen(path):
    try:
        if os.path.lexists(path):
            os.unlink(path)
    except OSError as e:
        raise SystemExit("swarmbox-sockact: cannot remove the old %s: %s" % (path, e.strerror))
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    old = os.umask(0o077)
    try:
        s.bind(path)
    except OSError as e:
        raise SystemExit("swarmbox-sockact: cannot listen on %s: %s" % (path, e.strerror))
    finally:
        os.umask(old)
    s.listen(128)
    return s


def spawn(sock, argv):
    pid = os.fork()
    if pid == 0:
        try:
            signal.signal(signal.SIGTERM, signal.SIG_DFL)
            signal.signal(signal.SIGINT, signal.SIG_DFL)
            signal.signal(signal.SIGHUP, signal.SIG_DFL)
            fd = sock.fileno()
            if fd != 3:
                os.dup2(fd, 3)          # dup2 makes the copy inheritable
            else:
                os.set_inheritable(3, True)
            os.environ["LISTEN_FDS"] = "1"
            os.environ["LISTEN_PID"] = str(os.getpid())
            os.environ.pop("LISTEN_FDNAMES", None)
            os.execvp(argv[0], argv)
        except OSError as e:
            say("cannot run %s: %s" % (argv[0], e.strerror))
        os._exit(127)
    return pid


def drain(sock):
    """accept and close every connection that waits, so that its client sees an error now"""
    sock.setblocking(False)
    try:
        while True:
            try:
                c, _ = sock.accept()
            except (BlockingIOError, InterruptedError):
                return
            except OSError:
                return
            c.close()
    finally:
        sock.setblocking(True)


def end_child(pid):
    try:
        os.kill(pid, signal.SIGTERM)
    except ProcessLookupError:
        return
    end = time.monotonic() + KILL_AFTER
    while time.monotonic() < end:
        try:
            if os.waitpid(pid, os.WNOHANG)[0] == pid:
                return
        except ChildProcessError:
            return
        time.sleep(0.05)
    try:
        os.kill(pid, signal.SIGKILL)
        os.waitpid(pid, 0)
    except (ProcessLookupError, ChildProcessError):
        pass


def main(argv):
    if argv[:1] in (["--help"], ["-h"], ["help"]):
        sys.stdout.write(__doc__)
        return 0
    if argv[:1] and argv[0].startswith("-"):
        sys.stderr.write("swarmbox-sockact: unknown option %s (see swarmbox-sockact --help)\n" % argv[0])
        return 2
    if len(argv) < 2:
        sys.stderr.write("usage: swarmbox-sockact SOCKET COMMAND [ARG...] (see swarmbox-sockact --help)\n")
        return 2
    path, cmd = argv[0], argv[1:]

    def stop(*_):
        raise Stop()
    for sg in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        signal.signal(sg, stop)

    sock = listen(path)
    child, fails = None, 0
    try:
        while True:
            select.select([sock], [], [])            # a client waits in the queue
            t0 = time.monotonic()
            child = spawn(sock, cmd)
            _, status = os.waitpid(child, 0)
            child = None
            code = os.waitstatus_to_exitcode(status)
            if code != 0 and time.monotonic() - t0 < FAST:
                delay = BACKOFF[min(fails, len(BACKOFF) - 1)]
                fails += 1
                say("%s ended at once (status %d): the waiting clients are refused, next start in %g s" % (cmd[0], code, delay))
                drain(sock)
                time.sleep(delay)
                drain(sock)
            else:
                fails = 0
    except Stop:
        pass
    finally:
        if child:
            end_child(child)
        try:
            os.unlink(path)
        except OSError:
            pass
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
