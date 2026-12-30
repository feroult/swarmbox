"""Programs of the box in python, as programs, without the start of python for each call: a test that asks one of them a hundred times pays the start once.

    python3 -S warm.py DIR NAME=SCRIPT ...

puts a program NAME in DIR for each script, says `ready`, and serves them until its standard input ends. A call of DIR/NAME is a fork of this process, which has
the script compiled and its modules imported: with the arguments, the folder, the environment and the very files of whoever called, and the exit code of the script. It is
a process of its own as before, so nothing of one call is seen by the next; stopped by a signal, or left
by its parent, its script gets a SIGTERM. Linux only (pidfd).
`Warm` is this for a test in python."""
import atexit
import gc
import os
import selectors
import signal
import socket
import subprocess
import sys
import traceback

# without `site`, `os` or `socket`: what is left is the start of the interpreter
CLIENT = """#!%s -IS
import sys, posix, _socket
s = _socket.socket(_socket.AF_UNIX)
s.connect(%r)
b = b"\\0".join([%r, posix.getcwdb(), b"%%d" %% (len(sys.argv) - 1), *(a.encode("utf-8", "surrogateescape") for a in sys.argv[1:]), *(k + b"=" + v for k, v in posix.environ.items())])
s.sendmsg([b"%%8d" %% len(b)], [(_socket.SOL_SOCKET, _socket.SCM_RIGHTS, b"".join(n.to_bytes(4, sys.byteorder) for n in (0, 1, 2)))])
s.sendall(b)
s.settimeout(0.1)
top = posix.getppid()
while posix.getppid() == top:
    try:
        posix._exit(int(s.recv(9) or 70))
    except TimeoutError:
        pass
"""


def _become(code, path, fds, words):
    """The forked process is the script, called with `words`."""
    status = 1
    try:
        for to, fd in enumerate(fds):
            os.dup2(fd, to)
            os.close(fd)
        os.chdir(words[1])
        n = 3 + int(words[2])
        os.environb.clear()
        os.environb.update(w.split(b"=", 1) for w in words[n:])
        sys.argv = [path] + [os.fsdecode(w) for w in words[3:n]]
        main = type(sys)("__main__")
        main.__file__ = path
        sys.modules["__main__"] = main
        try:
            exec(code, main.__dict__)
            status = 0
        except SystemExit as e:
            status = e.code if isinstance(e.code, int) else 0 if e.code is None else 1
            if isinstance(e.code, str):
                print(e.code, file=sys.stderr)
        atexit._run_exitfuncs()
        sys.stdout.flush()
    except BaseException:       # what python does with it
        status = 1
        traceback.print_exc()
    finally:
        try:
            sys.stderr.flush()
        finally:
            os._exit(status & 255)


def serve(folder, scripts):
    sock = os.path.join(folder, "warm.sock")
    codes = {}
    for name, path in scripts.items():
        with open(path, encoding="utf-8") as f:
            text = f.read()
        codes[os.fsencode(name)] = compile(text, path, "exec"), path
        if '__name__ == "__main__"' in text:        # as a module it only brings its imports
            sys.path.insert(0, os.path.dirname(os.path.abspath(path)))
            exec(codes[os.fsencode(name)][0], {"__name__": "warm", "__file__": path})
    top = socket.socket(socket.AF_UNIX)
    top.bind(sock)
    top.listen(128)
    for name in scripts:
        with open(os.path.join(folder, name), "w") as f:
            f.write(CLIENT % (sys.executable, sock, os.fsencode(name)))
        os.chmod(f.name, 0o755)
    gc.freeze()
    sel = selectors.DefaultSelector()
    sel.register(top, selectors.EVENT_READ, "call")
    sel.register(0, selectors.EVENT_READ, "end")
    print("ready", flush=True)
    running = {}
    while True:
        for key, _ in sel.select():
            if key.data == "end":
                for pid in running:
                    os.kill(pid, signal.SIGTERM)
                return
            if key.data == "call":
                c, _ = top.accept()
                head, fds, _, _ = socket.recv_fds(c, 8, 3)
                if not head:
                    c.close()
                    continue
                words = b""
                while len(words) < int(head):
                    more = c.recv(int(head) - len(words))
                    if not more:
                        break
                    words += more
                words = words.split(b"\0")
                pid = os.fork()
                if not pid:
                    top.close()
                    c.close()
                    sel.close()
                    for _, pidfd in running.values():
                        os.close(pidfd)
                    for other, _ in running.values():
                        other.close()
                    _become(*codes[words[0]], fds, words)
                for fd in fds:
                    os.close(fd)
                running[pid] = c, os.pidfd_open(pid)
                sel.register(c, selectors.EVENT_READ, ("gone", pid))
                sel.register(running[pid][1], selectors.EVENT_READ, ("done", pid))
            elif key.data[1] in running:
                what, pid = key.data
                c, pidfd = running[pid]
                if what == "gone":      # whoever called was stopped
                    os.kill(pid, signal.SIGTERM)
                    sel.unregister(c)
                    continue
                code = os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1])
                try:
                    c.sendall(b"%d" % (code if code >= 0 else 128 - code))
                except OSError:
                    pass
                if c in sel.get_map():
                    sel.unregister(c)
                sel.unregister(pidfd)
                c.close()
                os.close(pidfd)
                del running[pid]


class Warm:
    """The programs of `scripts` ({name: path}) in `folder`, until `close()`."""

    def __init__(self, folder, scripts):
        self.p = subprocess.Popen([sys.executable, "-S", os.path.abspath(__file__), folder] + ["%s=%s" % x for x in scripts.items()], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        assert self.p.stdout.readline() == b"ready\n", "warm.py did not start"

    def close(self):
        self.p.stdin.close()
        self.p.wait(10)
        self.p.stdout.close()


if __name__ == "__main__":
    serve(sys.argv[1], dict(a.split("=", 1) for a in sys.argv[2:]))
