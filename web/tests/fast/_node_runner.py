"""Runs a script as `node --input-type=module -e` would, in one Node process for all those of a Python process: _node_host.mjs says how each is kept to
itself, and test_node_host.py that nothing a process of its own would report is lost."""
import atexit
import json
import os
import select
import subprocess
import sys
from types import SimpleNamespace

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "box", "tests", "support"))
import clean_env  # noqa: F401, E402

HOST = os.path.join(os.path.dirname(os.path.abspath(__file__)), "_node_host.mjs")

# The last line of a script whose page leaves timers running (a toast, a clock): each does now what it would later, once, and nobody waits for them.
LEAVE = "\nsetImmediate(() => { process.hurry?.(); setImmediate(() => process.exit()); });\n"

_proc = None
_proc_pid = None
_seq = 0


def _close():
    global _proc, _proc_pid
    p = _proc
    _proc = None
    _proc_pid = None
    if p is None:
        return
    try:
        if p.stdin:
            p.stdin.close()
    except OSError:
        pass
    try:
        p.wait(timeout=2)
    except subprocess.TimeoutExpired:
        p.kill()
        try:
            p.wait(timeout=2)
        except subprocess.TimeoutExpired:
            pass
    for stream in (p.stdout, p.stderr):
        try:
            if stream:
                stream.close()
        except OSError:
            pass


atexit.register(_close)


def _ensure_host():
    global _proc, _proc_pid
    cur = os.getpid()
    if _proc is not None and _proc_pid == cur:
        if _proc.poll() is None:
            return _proc
        said = _proc.stderr.read()
        _close()
        raise AssertionError("the node of the scripts died after its last one: " + said)
    _close()
    _proc = subprocess.Popen(
        ["node", "--v8-pool-size=1", HOST],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        encoding="utf-8",
        bufsize=1,
    )
    _proc_pid = cur
    return _proc


def run_node_script(script, cwd, argv=(), env=None, timeout=60):
    """Run an ESM script in the persistent Node host; returns SimpleNamespace(returncode, stdout, stderr)."""
    global _seq
    p = _ensure_host()
    _seq += 1
    req = {
        "id": _seq,
        "cwd": os.path.abspath(cwd),
        "script": script,
        "argv": list(argv),
        "env": dict(env) if env is not None else None,
    }
    try:
        p.stdin.write(json.dumps(req) + "\n")
        p.stdin.flush()
    except BrokenPipeError:
        said = p.stderr.read()
        _close()
        raise AssertionError("the node of the scripts died after its last one: " + said)

    ready, _, _ = select.select([p.stdout], [], [], timeout)
    if not ready:
        _close()
        raise subprocess.TimeoutExpired(["node", HOST], timeout)

    line = p.stdout.readline()
    if not line:
        err = p.stderr.read() if p.stderr else ""
        _close()
        return SimpleNamespace(returncode=1, stdout="", stderr=err or "node host exited unexpectedly")

    res = json.loads(line)
    return SimpleNamespace(
        returncode=0 if res.get("ok") else (res.get("code") or 1),
        stdout=res.get("stdout", ""),
        stderr=res.get("stderr", ""),
    )


def run_node_json(test, script, cwd, argv=(), env=None, timeout=60):
    """Run script in the persistent Node host, assert rc==0, and parse the last stdout line as JSON."""
    r = run_node_script(script, cwd=cwd, argv=argv, env=env, timeout=timeout)
    test.assertEqual(r.returncode, 0, r.stderr)
    lines = [ln for ln in r.stdout.strip().splitlines() if ln.strip()]
    return json.loads(lines[-1])
