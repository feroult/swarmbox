"""Run one of our Python programs inside the test process: what a `python3 program args` gives, without the 30-40 ms of an interpreter's start.

    r = run_program(CLI, "status", "--json", env={...}, cwd=folder)     # r.returncode, r.stdout, r.stderr, as subprocess.run(text=True)

The file is compiled once and executed anew at each call as `__main__`, so the constants it reads from the environment at its start are
those of this call. For the time of the call the process has the environment, folder, arguments and descriptors 0, 1 and 2 of the
program: what its own children print is in the answer too. A module of the box it imported is forgotten afterwards. It is for a
program that ends by itself; keep one test that starts the real process, for what is not here (the shebang, the mode, the interpreter's start).
"""
import io
import os
import subprocess
import sys
import tempfile
import traceback
import types

_code = {}


def _exit_code(e, err):
    if e.code is None:
        return 0
    if isinstance(e.code, int):
        return e.code & 0xFF
    print(e.code, file=err)
    return 1


def run_program(path, *args, env=None, cwd=None, input=""):
    if path not in _code:
        with open(path, "rb") as f:
            _code[path] = compile(f.read(), path, "exec")
    main = types.ModuleType("__main__")
    main.__file__ = path
    kept = {k: getattr(sys, k) for k in ("argv", "stdin", "stdout", "stderr")}
    kept_path, kept_main, kept_env, kept_cwd = list(sys.path), sys.modules["__main__"], dict(os.environ), os.getcwd()
    before = set(sys.modules)
    for f in (sys.stdout, sys.stderr):
        f.flush()
    with tempfile.TemporaryFile() as fin, tempfile.TemporaryFile() as fout, tempfile.TemporaryFile() as ferr:
        fin.write(input.encode())
        fin.seek(0)
        fds = [os.dup(n) for n in (0, 1, 2)]
        try:
            for n, f in enumerate((fin, fout, ferr)):
                os.dup2(f.fileno(), n)
            sys.stdin = io.TextIOWrapper(io.FileIO(0, "r", closefd=False), encoding="utf-8")
            sys.stdout = io.TextIOWrapper(io.FileIO(1, "w", closefd=False), encoding="utf-8", write_through=True)
            sys.stderr = io.TextIOWrapper(io.FileIO(2, "w", closefd=False), encoding="utf-8", errors="backslashreplace", write_through=True)
            sys.argv = [path, *args]
            sys.path.insert(0, os.path.dirname(path))
            sys.modules["__main__"] = main
            if env is not None:
                os.environ.clear()
                os.environ.update(env)
            if cwd is not None:
                os.chdir(cwd)
            code = 0
            try:
                exec(_code[path], main.__dict__)
            except SystemExit as e:
                code = _exit_code(e, sys.stderr)
            except Exception:
                traceback.print_exc()
                code = 1
            sys.stdout.flush()
        finally:
            for k, v in kept.items():
                setattr(sys, k, v)
            sys.path[:] = kept_path
            sys.modules["__main__"] = kept_main
            os.environ.clear()
            os.environ.update(kept_env)
            os.chdir(kept_cwd)
            for n, fd in enumerate(fds):
                os.dup2(fd, n)
                os.close(fd)
            here = os.path.dirname(path) + os.sep
            for name in set(sys.modules) - before:
                if (getattr(sys.modules[name], "__file__", None) or "").startswith(here):
                    del sys.modules[name]
        out = []
        for f in (fout, ferr):
            f.seek(0)
            out.append(f.read().decode(errors="replace").replace("\r\n", "\n"))
    return subprocess.CompletedProcess([path, *args], code, *out)
