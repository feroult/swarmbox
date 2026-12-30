"""Connect the sysop's brain to the user's account (docs/sysop-design.md, "The hermetic brain").

The model runs closed, in a home of its own (docs/chat-mode.md, "A closed agent"): a login made in a tab is not seen by it. An agent whose sign-in can be
used from two homes says where it is (BRAIN_SIGN_IN), and a copy is given. The others' is never shared, as an OAuth refresh rotates the refresh token and
a copy would log the other side out: their brain logs in with a token of its own. The
agent's BRAIN_CONNECT command (Claude Code's setup-token) shows a link, the user authorizes it in a browser and pastes the code
back, and the command prints a long-lived token. This module runs that command for the Web Studio, keeps the token, and gives it to the
brain.

  <state>/sysop/login.json   {"agent", "env", "token", "saved"}, mode 0600: the token the brain gets as `env` when the service's
                             environment has none of the agent's SECRET_ENV (a token of the host always wins). Outside every brain
                             home: the model may read it (it gets the token anyway), never write it (Landlock).
  <run>/sysop/connect.json   the connect session, written by its runner only: {"id", "state", "url", "error", "started", "updated",
                             "pid"}. state is starting | waiting (url is the link to open) | checking (the code was sent) | done |
                             failed (error: no_program, not_supported, code_rejected, expired, cancelled, failed). Never the code
                             nor the token.
  <run>/sysop/connect.code   the code the user pasted, written by `swarmbox bot login code` (from its standard input, never an
                             argument), taken (read and deleted) by the runner.
  <run>/sysop/connect-home/  the command's own HOME while it runs (the user's ~/.claude is never touched), removed at the end.

The runner is a process of its own (`swarmbox bot login run`, started detached by `connect start`), so the session outlives the
request that started it and the Web Studio's restarts; SIGTERM (`connect cancel`) ends it as cancelled. It runs the command in a
pseudo-terminal, as the user would in a tab, and reads its screen: the link from its OSC 8 hyperlink (or the first https URL), the token
by the agent's BRAIN_CONNECT_TOKEN. Measured with Claude Code 2.1.337: a code and its Enter written at once are taken as one paste and
the Enter is lost, so the Enter goes a moment later, alone.
"""
import json
import os
import re
import secrets
import shlex
import shutil
import signal
import subprocess
import sys
import time

from . import ipc
from . import paths as pathsmod

ACTIVE = ("starting", "waiting", "checking")
ERRORS = ("no_program", "not_supported", "code_rejected", "expired", "cancelled", "failed")
SESSION_TIMEOUT = 600.0      # seconds a session waits for the user (the link and its code are short-lived on the provider's side too)
CHECK_TIMEOUT = 60.0         # seconds after the code was sent for the token to appear
LOOK = 0.1                   # seconds between two looks at the code and at a cancel, while the command says nothing (the tests make it shorter)
ENTER_AFTER = 0.4            # seconds between the code and its Enter (one write is one paste: the Enter would be part of it)
EXIT_GRACE = 3.0
SCREEN_MAX = 256 * 1024      # bytes of the command's screen kept (in memory only: it holds the token)
CODE_MAX = 512
ENV_NAME = re.compile(r"[A-Z_][A-Z0-9_]{0,63}")

# the escapes of a terminal: an OSC (its hyperlink target kept apart), a cursor move to the right or to a column (a space: Claude Code
# writes the gaps between words that way), and every other CSI or two-byte escape (nothing)
OSC = re.compile(r"\x1b\]([^\x07\x1b]*)(?:\x07|\x1b\\)")
GAP = re.compile(r"\x1b\[[0-9]*[CG]")
CSI = re.compile(r"\x1b\[[0-9;?<>=!]*[ -/]*[@-~]|\x1b[()][0-9A-Za-z]|\x1b[=>78NOMDEHc]")
URL = re.compile(r"https://[^\s\x00-\x1f\x7f\"'<>]+")


def login_path(env=None):
    return os.path.join(pathsmod.Paths(env).state, "login.json")


def _agent_auth_dir(env=None):
    return os.path.join(os.path.dirname(pathsmod.Paths(env).state), "agent-auth")


def _valid_saved(d):
    if not isinstance(d, dict):
        return None
    if not (isinstance(d.get("token"), str) and d["token"] and isinstance(d.get("env"), str) and ENV_NAME.fullmatch(d["env"])):
        return None
    if any(c in d["token"] for c in "\r\n\0") or len(d["token"]) > 4096:
        return None
    return d


def saved(env=None, agent=None):
    """The saved login: {"agent", "env", "token", "saved"}, or None. Checks unified agent-auth/<agent>.json first, then sysop/login.json."""
    if agent and re.fullmatch(r"[a-z0-9][a-z0-9_-]*", agent):
        d = _valid_saved(ipc.read_json(os.path.join(_agent_auth_dir(env), "%s.json" % agent)))
        if d:
            return d
    return _valid_saved(ipc.read_json(login_path(env)))


def login_env(opts, base):
    """The variables the brain logs in with, from the saved login: {} when the service's environment has one of the agent's own
    (SECRET_ENV: the host's token wins), when nothing is saved, or when what is saved is another agent's login."""
    names = list(opts.get("secrets") or ())
    if any(base.get(k) for k in names):
        return {}
    s = saved(base, agent=opts.get("agent"))
    if not s or (opts.get("agent") and s.get("agent") and s["agent"] != opts["agent"]):
        return {}
    if names and s["env"] not in names:
        return {}
    return {s["env"]: s["token"]}


def login_state(opts, base):
    """How the brain logs in, for status.json and the Studio: {"via": "env" (the host's variable) | "saved" (a connect) | "agent" (the
    person's sign-in to the agent, in a tab) | "none",
    "connect": whether its agent can be connected from the Studio, "oauth": whether it has a browser BRAIN_CONNECT command,
    "saved": when it was connected}."""
    has_oauth = bool((opts.get("connect") or {}).get("cmd"))
    has_secrets = bool(opts.get("secrets"))
    out = {"via": "none", "connect": has_oauth or has_secrets}
    if has_secrets and not has_oauth:
        out["oauth"] = False
    if any(base.get(k) for k in opts.get("secrets") or ()):
        out["via"] = "env"
    elif login_env(opts, base):
        out["via"] = "saved"
        out["saved"] = (saved(base, agent=opts.get("agent")) or {}).get("saved")
    elif opts.get("sign_in") and os.path.exists(os.path.join(base.get("HOME") or "/", opts["sign_in"])):
        out["via"] = "agent"
    return out


def save(env, agent, var, token, clock=time.time):
    now = clock()
    pth = pathsmod.Paths(env).make()
    rec = {"agent": agent or "", "env": var, "token": token, "saved": now}
    ipc.write_json(os.path.join(pth.state, "login.json"), rec)
    if agent and re.fullmatch(r"[a-z0-9][a-z0-9_-]*", agent):
        adir = pathsmod.private_dir(_agent_auth_dir(env))
        ipc.write_json(os.path.join(adir, "%s.json" % agent), dict(rec, via="oauth"))
        env_p = os.path.join(adir, "%s.env" % agent)
        tmp = env_p + ".tmp"
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_NOFOLLOW, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write("%s\n%s\n" % (var, token))
        os.replace(tmp, env_p)


def forget(env=None, agent=None):
    """Remove the saved login; True when there was one."""
    p = login_path(env)
    cur = ipc.read_json(p)
    aid = agent or (cur.get("agent") if isinstance(cur, dict) else "")
    had = os.path.exists(p)
    ipc.remove(p)
    if aid and re.fullmatch(r"[a-z0-9][a-z0-9_-]*", aid):
        adir = _agent_auth_dir(env)
        for ext in (".json", ".env"):
            ap = os.path.join(adir, aid + ext)
            if os.path.exists(ap):
                had = True
                ipc.remove(ap)
    return had


# ---- the session

def session_path(pth):
    return os.path.join(pth.run, "connect.json")


def code_path(pth):
    return os.path.join(pth.run, "connect.code")


def _alive(pid):
    if not isinstance(pid, int) or pid <= 0:
        return False
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    try:       # a zombie (a runner whose parent has not reaped it yet) is not running
        with open("/proc/%d/stat" % pid, encoding="ascii", errors="replace") as f:
            return f.read().rsplit(")", 1)[-1].split()[0] != "Z"
    except (OSError, IndexError):
        return True


def session(pth):
    """The session as it stands: one whose runner is gone while it was active reads failed (lost)."""
    s = ipc.read_json(session_path(pth))
    if not isinstance(s, dict):
        return None
    if s.get("state") in ACTIVE and not _alive(s.get("pid")) and s.get("pid") is not None:
        s = dict(s, state="failed", error="failed")
    return s


def public(s):
    """What the Studio may show of a session: no pid."""
    if not s:
        return None
    return {k: s[k] for k in ("id", "state", "url", "error", "started", "updated") if k in s and s[k] not in (None, "")}


def write_session(pth, s, clock=time.time):
    s = dict(s, updated=clock())
    ipc.write_json(session_path(pth), s)
    return s


def start(pth, env=None, spawn=None, clock=time.time):
    """Start a session, or give the one already running. The runner is detached (a session of its own, no descriptor of the caller)."""
    pth.make()
    cur = session(pth)
    if cur and cur.get("state") in ACTIVE:
        return cur
    ipc.remove(code_path(pth))
    s = write_session(pth, {"id": secrets.token_hex(6), "state": "starting", "started": clock(), "pid": None}, clock)
    env = dict(os.environ if env is None else env)
    lib = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    env["PYTHONPATH"] = lib + (os.pathsep + env["PYTHONPATH"] if env.get("PYTHONPATH") else "")
    argv = [sys.executable, "-B", "-m", "swarmbox_sysop", "connect", "run", "--id", s["id"]]
    spawn = spawn or (lambda a, e: subprocess.Popen(a, env=e, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                                    stderr=subprocess.DEVNULL, start_new_session=True, close_fds=True).pid)
    try:
        pid = spawn(argv, env)
    except OSError:
        return write_session(pth, dict(s, state="failed", error="failed"), clock)
    # the runner writes its own pid as it starts; until then this one is the session's
    now = ipc.read_json(session_path(pth))
    if isinstance(now, dict) and now.get("id") == s["id"] and now.get("pid") is None:
        s = write_session(pth, dict(now, pid=pid), clock)
    return s


def give_code(pth, code):
    """Hand the user's code to the running session: True when one waits for it."""
    code = (code or "").strip()
    if not code or len(code) > CODE_MAX or any(ord(c) < 32 or ord(c) == 127 for c in code):
        raise ValueError("not a code")
    s = session(pth)
    if not s or s.get("state") != "waiting":
        return False
    fd = os.open(code_path(pth) + ".tmp", os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_NOFOLLOW, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(code)
    os.replace(code_path(pth) + ".tmp", code_path(pth))
    return True


def cancel(pth, clock=time.time):
    """End the running session as cancelled: True when one was running."""
    s = session(pth)
    if not s or s.get("state") not in ACTIVE:
        return False
    pid = s.get("pid")
    if _alive(pid):
        try:
            os.kill(pid, signal.SIGTERM)
        except OSError:
            pass
        end = time.monotonic() + 2.0
        while _alive(pid) and time.monotonic() < end:
            time.sleep(0.05)
    s2 = ipc.read_json(session_path(pth))
    if isinstance(s2, dict) and s2.get("id") == s.get("id") and s2.get("state") in ACTIVE:
        write_session(pth, dict(s2, state="failed", error="cancelled"), clock)
    ipc.remove(code_path(pth))
    return True


def screen_text(raw):
    """(text, links): the words of a terminal's output, its escapes taken out, and the targets of its OSC 8 hyperlinks."""
    links = []

    def osc(m):
        parts = m.group(1).split(";", 2)
        if parts[0] == "8" and len(parts) == 3 and parts[2]:
            links.append(parts[2])
        return ""
    s = OSC.sub(osc, raw)
    s = GAP.sub(" ", s)
    s = CSI.sub("", s)
    return s, links


def find_link(raw):
    text, links = screen_text(raw)
    for u in links:
        if u.startswith("https://") and URL.fullmatch(u):
            return u
    m = URL.search(text)
    return m.group(0) if m else ""


def find_token(raw, pattern):
    text, _ = screen_text(raw)
    found = pattern.findall(text)
    return found[-1] if found else ""


def run(pth, sid, opts, env, clock=time.time, log=None):
    """The runner of session `sid`: run the agent's connect command in a pseudo-terminal until it prints its token, the user gives up, or
    the time is up. Returns the session's last state."""
    import pty
    import select
    log = log or (lambda m: None)
    s = ipc.read_json(session_path(pth))
    if not isinstance(s, dict) or s.get("id") != sid:
        return None
    s = write_session(pth, dict(s, pid=os.getpid()), clock)
    stop = {"why": ""}

    def on_term(signum, frame):
        stop["why"] = "cancelled"
    signal.signal(signal.SIGTERM, on_term)
    signal.signal(signal.SIGINT, on_term)

    def end(state, error=""):
        cur = ipc.read_json(session_path(pth))
        base = cur if isinstance(cur, dict) and cur.get("id") == sid else s
        out = dict(base, state=state)
        if error:
            out["error"] = error
        return write_session(pth, out, clock)

    c = opts.get("connect") or {}
    try:
        argv = shlex.split(c.get("cmd") or "")
        pattern = re.compile(c.get("token") or "")
    except (ValueError, re.error):
        argv, pattern = [], None
    var = c.get("env") or ""
    if not argv or pattern is None or not c.get("token") or not ENV_NAME.fullmatch(var):
        return end("failed", "not_supported")
    from . import oneshot
    prog = shutil.which(argv[0], path=env.get("PATH"))
    if prog is None:
        return end("failed", "no_program")
    prog = oneshot.real_program(prog, opts, log=log)
    home_root = os.path.join(pth.run, "connect-home")
    shutil.rmtree(home_root, ignore_errors=True)
    home = {"root": pathsmod.private_dir(home_root)}
    for k in ("tmp",):
        home[k] = pathsmod.private_dir(os.path.join(home_root, k))
    # the command's environment: what a program needs, a home of its own, and no login at all (the user's or the host's)
    cenv = oneshot.environment(dict(opts, secrets=[], agent=""), home, base=env)
    cenv["PATH"] = os.path.dirname(prog) + os.pathsep + cenv.get("PATH", "")
    cenv["TERM"] = "xterm-256color"
    cenv["BROWSER"] = "true"          # nothing to open in the box: the command prints the link, which the Studio shows
    pid, fd = None, None
    try:
        pid, fd = pty.fork()
    except OSError as e:
        log("connect: cannot start %s: %s" % (argv[0], e))
        shutil.rmtree(home_root, ignore_errors=True)
        return end("failed", "failed")
    if pid == 0:
        try:
            os.chdir(home["root"])
            os.execve(prog, [prog] + argv[1:], cenv)
        finally:
            os._exit(127)
    try:
        import fcntl
        import struct
        import termios
        fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 50, 220, 0, 0))     # wide: no line of the token is wrapped
    except (OSError, ImportError):
        pass
    raw = ""
    started = time.monotonic()
    sent_at = None
    enter_at = None
    token = ""
    exited = False
    result = ("failed", "failed")
    try:
        while True:
            now = time.monotonic()
            if stop["why"]:
                result = ("failed", stop["why"])
                break
            if token:
                break
            if sent_at is None and now - started > SESSION_TIMEOUT:
                result = ("failed", "expired")
                break
            if sent_at is not None and now - sent_at > CHECK_TIMEOUT:
                result = ("failed", "code_rejected")
                break
            if enter_at is not None and now >= enter_at:
                os.write(fd, b"\r")
                enter_at = None
            try:
                r, _, _ = select.select([fd], [], [], LOOK)
            except InterruptedError:
                continue
            if r:
                try:
                    b = os.read(fd, 65536)
                except OSError:
                    b = b""
                if not b:
                    exited = True
                    token = find_token(raw, pattern)
                    if not token:
                        result = ("failed", "code_rejected" if sent_at is not None else "failed")
                    break
                raw = (raw + b.decode("utf-8", "replace"))[-SCREEN_MAX:]
                token = find_token(raw, pattern)
                if token:
                    break
                if s.get("state") == "starting":
                    url = find_link(raw)
                    if url:
                        s = write_session(pth, dict(s, state="waiting", url=url), clock)
            if s.get("state") == "waiting" and os.path.exists(code_path(pth)):
                try:
                    with open(code_path(pth), encoding="utf-8") as f:
                        code = f.read(CODE_MAX + 1).strip()
                finally:
                    ipc.remove(code_path(pth))
                if code and len(code) <= CODE_MAX:
                    os.write(fd, code.encode("utf-8"))
                    sent_at = time.monotonic()
                    enter_at = sent_at + ENTER_AFTER
                    s = write_session(pth, dict(s, state="checking"), clock)
        if token:
            save(env, opts.get("agent") or "", var, token, clock)
            log("connect: the brain's login was saved")
            result = ("done", "")
    finally:
        if pid:
            if not exited:
                end_at = time.monotonic() + (EXIT_GRACE if token else 0)
                while time.monotonic() < end_at:
                    try:
                        if os.waitpid(pid, os.WNOHANG)[0]:
                            exited = True
                            break
                    except ChildProcessError:
                        exited = True
                        break
                    try:
                        os.read(fd, 65536) if select.select([fd], [], [], 0.1)[0] else None
                    except OSError:
                        pass
                if not exited:
                    for sig in (signal.SIGTERM, signal.SIGKILL):
                        try:
                            os.kill(pid, sig)
                        except OSError:
                            break
                        t_end = time.monotonic() + 1.0
                        while time.monotonic() < t_end:
                            try:
                                if os.waitpid(pid, os.WNOHANG)[0]:
                                    exited = True
                                    break
                            except ChildProcessError:
                                exited = True
                                break
                            time.sleep(0.05)
                        if exited:
                            break
            try:
                os.waitpid(pid, 0)
            except ChildProcessError:
                pass
        if fd is not None:
            try:
                os.close(fd)
            except OSError:
                pass
        raw = ""
        ipc.remove(code_path(pth))
        shutil.rmtree(home_root, ignore_errors=True)
    return end(*result)


def as_json(pth, opts, env):
    return json.dumps({"login": login_state(opts, env), "session": public(session(pth))})
