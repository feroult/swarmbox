"""Unified per-agent authentication store and connect runner for SwarmBox.

One login per agent serves both interactive agent tabs (via _sb_auth_env in swarmbox_agents.py)
and the hermetic Sysop brain (via connect.py, which reads the same saved credential when the
agent is the active brain).

Files:
  <state>/agent-auth/<id>.json  {"agent", "env", "token", "via", "saved"}, mode 0600
  <state>/agent-auth/<id>.env   two lines: ENV_NAME\\nTOKEN\\n, mode 0600 (read by bash with zero forks)
  <run>/agent-auth/<id>.session.json  detached connect session state (never holds secrets)
  <run>/agent-auth/<id>.code          one-shot pasted OAuth code, read and deleted by runner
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

_HERE = os.path.dirname(os.path.abspath(__file__))
if _HERE not in sys.path:
    sys.path.insert(0, _HERE)

import swarmbox_agents  # noqa: E402

ACTIVE = ("starting", "waiting", "checking")
SESSION_TIMEOUT = 600.0
CHECK_TIMEOUT = 60.0
ENTER_AFTER = 0.4
EXIT_GRACE = 3.0
SCREEN_MAX = 256 * 1024
CODE_MAX = 512

ID_RE = re.compile(r"^[a-z0-9][a-z0-9_-]*$")
ENV_NAME = re.compile(r"^[A-Z_][A-Z0-9_]{0,63}$")

OSC = re.compile(r"\x1b\]([^\x07\x1b]*)(?:\x1b\\|\x07)")
GAP = re.compile(r"\x1b\[[0-9]*[CG]")
CSI = re.compile(r"\x1b\[[0-9;?<>=!]*[ -/]*[@-~]|\x1b[()][0-9A-Za-z]|\x1b[=>78NOMDEHc]")
URL_RE = re.compile(r"https://[^\s\x00-\x1f\x7f\"'<>]+")
DEVICE_CODE_RE = re.compile(r"\b([A-Z0-9]{4}-[A-Z0-9]{4,5})\b")


def _home(env):
    return (env or os.environ).get("HOME") or os.path.expanduser("~")


def state_root(env=None):
    e = env if env is not None else os.environ
    d = e.get("SB_STATE_DIR")
    if d and os.path.isabs(d):
        return d.rstrip("/") or "/"
    xdg = e.get("XDG_STATE_HOME")
    base = xdg if (xdg and os.path.isabs(xdg)) else os.path.join(_home(e), ".local", "state")
    return os.path.join(base.rstrip("/") or "/", "swarmbox")


def run_root(env=None):
    e = env if env is not None else os.environ
    d = e.get("SB_RUN_DIR")
    if d and os.path.isabs(d):
        return d.rstrip("/") or "/"
    return "/tmp/swarmbox"


def auth_dir(env=None):
    return os.path.join(state_root(env), "agent-auth")


def auth_run_dir(env=None):
    return os.path.join(run_root(env), "agent-auth")


def auth_json_path(agent_id, env=None):
    return os.path.join(auth_dir(env), "%s.json" % agent_id)


def auth_env_path(agent_id, env=None):
    return os.path.join(auth_dir(env), "%s.env" % agent_id)


def sysop_login_path(env=None):
    return os.path.join(state_root(env), "sysop", "login.json")


def session_path(agent_id, env=None):
    return os.path.join(auth_run_dir(env), "%s.session.json" % agent_id)


def code_path(agent_id, env=None):
    return os.path.join(auth_run_dir(env), "%s.code" % agent_id)


def _private_dir(path):
    os.makedirs(path, mode=0o700, exist_ok=True)
    try:
        os.chmod(path, 0o700)
    except OSError:
        pass
    return path


def _read_json(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


def _read_jsonc(path):
    """A JSON file that may start with // comment lines (an agent's own state file, `PATH:KEY` in SECRET_FILES), or None."""
    try:
        with open(path, encoding="utf-8") as f:
            text = f.read()
        return json.loads("\n".join("" if line.lstrip().startswith("//") else line for line in text.split("\n")))
    except (OSError, ValueError):
        return None


def _write_private(path, text):
    _private_dir(os.path.dirname(path))
    tmp = "%s.tmp.%d" % (path, os.getpid())
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_NOFOLLOW, 0o600)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text)
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def _write_json(path, obj):
    _write_private(path, json.dumps(obj, sort_keys=True) + "\n")


def _remove(path):
    try:
        os.unlink(path)
        return True
    except FileNotFoundError:
        return False
    except OSError:
        return False


def _valid_record(d):
    if not isinstance(d, dict):
        return False
    if d.get("via") == "custom":
        return isinstance(d.get("url"), str) and d["url"].startswith(("http://", "https://")) and isinstance(d.get("model"), str) and bool(d["model"])
    tok = d.get("token")
    var = d.get("env")
    if not (isinstance(tok, str) and tok and isinstance(var, str) and ENV_NAME.fullmatch(var)):
        return False
    if any(c in tok for c in "\r\n\0") or len(tok) > 4096:
        return False
    return True


def saved(agent_id, env=None):
    """Return the saved auth record for `agent_id`, checking agent-auth first then legacy sysop/login.json."""
    if not ID_RE.fullmatch(agent_id or ""):
        return None
    d = _read_json(auth_json_path(agent_id, env))
    if _valid_record(d):
        return d
    leg = _read_json(sysop_login_path(env))
    if _valid_record(leg) and leg.get("agent") == agent_id:
        return leg
    return None


def _agent_shares_brain(agent):
    if not agent:
        return False
    return bool(agent.get("brain") or (agent.get("hooks") or {}).get("brain"))


def save(agent_id, var, token, via="apikey", env=None, clock=time.time, sync_sysop=True):
    """Persist an agent credential (mode 0600) for both agent tabs (.env) and Sysop (when brain-capable)."""
    if not ID_RE.fullmatch(agent_id or ""):
        raise ValueError("invalid agent id")
    if not ENV_NAME.fullmatch(var or ""):
        raise ValueError("invalid env var")
    token = (token or "").strip()
    if not token or any(c in token for c in "\r\n\0") or len(token) > 4096:
        raise ValueError("invalid token")
    now = clock()
    rec = {"agent": agent_id, "env": var, "token": token, "via": via, "saved": now}
    _write_json(auth_json_path(agent_id, env), rec)
    _write_private(auth_env_path(agent_id, env), "%s\n%s\n" % (var, token))
    if sync_sysop:
        ag = swarmbox_agents.get(agent_id, env)
        if _agent_shares_brain(ag):
            _write_json(sysop_login_path(env), {"agent": agent_id, "env": var, "token": token, "saved": now})
    return rec


def save_custom_endpoint(agent_id, url, model, key="", env=None, clock=time.time):
    """Save an OpenAI-compatible custom server URL + model (+ optional API key) into the agent's custom config."""
    e = env if env is not None else os.environ
    if not ID_RE.fullmatch(agent_id or ""):
        raise ValueError("invalid agent id")
    ag = swarmbox_agents.get(agent_id, e)
    rel = (ag or {}).get("auth_custom_config") or ""
    if not rel:
        raise ValueError("custom endpoint not supported")
    url = (url or "").strip()
    model = (model or "").strip()
    key = (key or "").strip()
    if not url or not url.startswith(("http://", "https://")) or any(c in url for c in "\r\n\0 "):
        raise ValueError("invalid url")
    if not model or any(c in model for c in "\r\n\0") or len(model) > 256:
        raise ValueError("invalid model")
    if any(c in key for c in "\r\n\0") or len(key) > 4096:
        raise ValueError("invalid key")
    cfg_path = os.path.join(_home(e), rel)
    doc = _read_json(cfg_path)
    if not isinstance(doc, dict):
        doc = {}
    provs = doc.get("provider")
    if not isinstance(provs, dict):
        provs = {}
    provs["custom"] = {
        "npm": "@ai-sdk/openai-compatible",
        "name": "Custom",
        "options": {"baseURL": url, "apiKey": key or "sk-local"},
        "models": {model: {"name": model}},
    }
    doc["provider"] = provs
    doc["model"] = "custom/" + model
    _write_json(cfg_path, doc)
    now = clock()
    rec = {"agent": agent_id, "via": "custom", "url": url, "model": model, "saved": now}
    _write_json(auth_json_path(agent_id, e), rec)
    _remove(auth_env_path(agent_id, e))
    return rec


def disconnect(agent_id, env=None):
    """Remove saved credentials for `agent_id` (and legacy sysop/login.json if it belonged to this agent)."""
    if not ID_RE.fullmatch(agent_id or ""):
        return False
    had = False
    cur_rec = _read_json(auth_json_path(agent_id, env))
    if isinstance(cur_rec, dict) and cur_rec.get("via") == "custom":
        ag = swarmbox_agents.get(agent_id, env)
        rel = (ag or {}).get("auth_custom_config") or ""
        if rel:
            cfg_path = os.path.join(_home(env), rel)
            doc = _read_json(cfg_path)
            if isinstance(doc, dict) and isinstance(doc.get("provider"), dict) and "custom" in doc["provider"]:
                del doc["provider"]["custom"]
                if not doc["provider"]:
                    del doc["provider"]
                if isinstance(doc.get("model"), str) and doc["model"].startswith("custom/"):
                    del doc["model"]
                _write_json(cfg_path, doc)
    had = _remove(auth_json_path(agent_id, env)) or had
    had = _remove(auth_env_path(agent_id, env)) or had
    ag = swarmbox_agents.get(agent_id, env)
    if ag:
        home = _home(env)
        file_keys = (ag.get("secrets") or {}).get("file_keys") or {}
        for rel in (ag.get("secrets") or {}).get("files") or ():
            p = os.path.join(home, rel)
            if not os.path.isfile(p):
                continue
            if rel in file_keys:
                # the login is some keys of the agent's own state file: those go, the rest stays
                d = _read_jsonc(p)
                if isinstance(d, dict) and any(k in d for k in file_keys[rel]):
                    for k in file_keys[rel]:
                        d.pop(k, None)
                    _write_json(p, d)
                    had = True
                continue
            if p.endswith(".json"):
                d = _read_json(p)
                if isinstance(d, dict) and any(k in d for k in ("installMethod", "hasCompletedOnboarding", "projects")):
                    changed = False
                    for k in ("oauthAccount", "primaryApiKey", "claudeAiOauth"):
                        if k in d:
                            del d[k]
                            changed = True
                    if changed:
                        _write_json(p, d)
                        had = True
                    continue
            had = _remove(p) or had
    leg = _read_json(sysop_login_path(env))
    if isinstance(leg, dict) and leg.get("agent") == agent_id:
        had = _remove(sysop_login_path(env)) or had
    return had


def _alive(pid):
    if not isinstance(pid, int) or pid <= 0:
        return False
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    try:
        with open("/proc/%d/stat" % pid, encoding="ascii", errors="replace") as f:
            return f.read().rsplit(")", 1)[-1].split()[0] != "Z"
    except (OSError, IndexError):
        return True


def session(agent_id, env=None):
    s = _read_json(session_path(agent_id, env))
    if not isinstance(s, dict):
        return None
    if s.get("state") in ACTIVE and s.get("pid") is not None and not _alive(s.get("pid")):
        s = dict(s, state="failed", error="failed")
    return s


def public_session(s):
    if not s:
        return None
    return {k: s[k] for k in ("id", "state", "flow", "url", "user_code", "error", "started", "updated")
            if k in s and s[k] not in (None, "")}


def _write_session(agent_id, s, env=None, clock=time.time):
    s = dict(s, updated=clock())
    _write_json(session_path(agent_id, env), s)
    return s


def _api_envs(agent):
    envs = list((agent.get("secrets") or {}).get("env") or ())
    connect_env = (agent.get("brain_connect") or {}).get("env") or ""
    filtered = [k for k in envs if k != connect_env]
    return filtered or envs


def _primary_api_env(agent):
    envs = _api_envs(agent)
    return envs[0] if envs else ""


def _has_secret_file(agent, env):
    home = _home(env)
    file_keys = (agent.get("secrets") or {}).get("file_keys") or {}
    for rel in (agent.get("secrets") or {}).get("files") or ():
        p = os.path.join(home, rel)
        try:
            if not (os.path.isfile(p) and os.path.getsize(p) > 0):
                continue
            if rel in file_keys:
                # logged in when the first of its keys holds something (the file is there before any login)
                d = _read_jsonc(p)
                if isinstance(d, dict) and file_keys[rel] and d.get(file_keys[rel][0]):
                    return True
                continue
            # Some agents write a metadata/trust-only JSON file before login; require actual auth fields there
            if p.endswith(".json"):
                d = _read_json(p)
                if isinstance(d, dict) and any(k in d for k in ("installMethod", "hasCompletedOnboarding", "projects")) and not any(d.get(k) for k in ("oauthAccount", "primaryApiKey", "claudeAiOauth", "token", "access_token", "api_key")):
                    continue
            return True
        except OSError:
            pass
    return False


def status_of(agent, env=None):
    e = env if env is not None else os.environ
    aid = agent["id"]
    sec_env = list((agent.get("secrets") or {}).get("env") or ())
    connect_cfg = agent.get("brain_connect") or {}
    oauth_cmd = connect_cfg.get("cmd") or ""
    oauth_file_cmd = agent.get("auth_oauth_cmd") or ""
    device_cmd = agent.get("auth_device_cmd") or ""
    api_envs = _api_envs(agent)
    api_env = api_envs[0] if api_envs else ""

    via = "none"
    saved_at = None
    saved_via = ""
    saved_env = ""
    if any(e.get(k) for k in sec_env):
        via = "env"
    else:
        srec = saved(aid, e)
        if srec:
            via = "saved"
            saved_at = srec.get("saved")
            saved_via = srec.get("via") or "oauth"
            saved_env = srec.get("env") or ""
        elif _has_secret_file(agent, e):
            via = "file"

    return {
        "id": aid,
        "label": agent.get("label") or aid,
        "addon": agent.get("addon") or aid,
        "installed": bool(agent.get("installed")),
        "shares_brain": _agent_shares_brain(agent),
        "via": via,
        "connected": via != "none",
        "saved_at": saved_at,
        "saved_via": saved_via,
        "saved_env": saved_env,
        "api_env": api_env,
        "api_envs": api_envs,
        "flows": {
            "oauth_code": bool(oauth_cmd or oauth_file_cmd),
            "device_code": bool(device_cmd),
            "api_key": bool(api_env),
            "custom_endpoint": bool(agent.get("auth_custom_config")),
        },
        "session": public_session(session(aid, e)),
    }


def status_all(env=None):
    e = env if env is not None else os.environ
    ordered = sorted(swarmbox_agents.agents(e), key=lambda a: (a.get("auth_order", 999), a["id"]))
    items = [status_of(a, e) for a in ordered]
    return {
        "agents": items,
        "any_connected": any(a["connected"] and a["installed"] for a in items),
    }


def screen_text(raw):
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
        if u.startswith("https://") and URL_RE.fullmatch(u):
            return u
    m = URL_RE.search(text)
    return m.group(0) if m else ""


def find_device_code(raw):
    text, _ = screen_text(raw)
    m = DEVICE_CODE_RE.search(text)
    return m.group(1) if m else ""


def find_token(raw, pattern):
    text, _ = screen_text(raw)
    found = pattern.findall(text)
    return found[-1] if found else ""


def _cli_path():
    if os.path.isfile("/usr/local/lib/swarmbox/bin/swarmbox-agent-auth"):
        return "/usr/local/lib/swarmbox/bin/swarmbox-agent-auth"
    return os.path.join(_HERE, "swarmbox-agent-auth.py")


def _real_program(prog, ag, env):
    if os.path.basename(os.path.realpath(prog)) not in ("swarmbox-shim", "swarmbox-shim.sh"):
        return prog
    mgr = shutil.which("swarmbox-addon", path=env.get("PATH"))
    addon = (ag or {}).get("addon") or ""
    if not addon or not mgr:
        return prog
    try:
        r = subprocess.run([mgr, "where", addon, os.path.basename(prog)], env=env, capture_output=True, text=True, timeout=30)
        lines = (r.stdout or "").strip().splitlines() if r.returncode == 0 else []
        if lines and os.path.isabs(lines[-1]) and os.access(lines[-1], os.X_OK):
            return lines[-1]
    except (OSError, subprocess.SubprocessError):
        pass
    return prog


def start(agent_id, env=None, spawn=None, clock=time.time):
    e = dict(os.environ if env is None else env)
    if not ID_RE.fullmatch(agent_id or ""):
        raise ValueError("invalid agent id")
    ag = swarmbox_agents.get(agent_id, e)
    if not ag:
        raise ValueError("unknown agent")
    cur = session(agent_id, e)
    if cur and cur.get("state") in ACTIVE:
        return cur
    oauth_cmd = (ag.get("brain_connect") or {}).get("cmd") or ""
    oauth_file_cmd = ag.get("auth_oauth_cmd") or ""
    device_cmd = ag.get("auth_device_cmd") or ""
    flow = "oauth_code" if oauth_cmd else ("oauth_file" if oauth_file_cmd else ("device_code" if device_cmd else ""))
    if not flow:
        return _write_session(agent_id, {"id": secrets.token_hex(6), "state": "failed", "error": "not_supported", "started": clock()}, e, clock)
    _remove(code_path(agent_id, e))
    s = _write_session(agent_id, {"id": secrets.token_hex(6), "state": "starting", "flow": flow, "started": clock(), "pid": None}, e, clock)
    argv = [sys.executable, "-B", _cli_path(), "run", agent_id, "--id", s["id"]]
    spawn = spawn or (lambda a, en: subprocess.Popen(a, env=en, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                                     stderr=subprocess.DEVNULL, start_new_session=True, close_fds=True).pid)
    try:
        pid = spawn(argv, e)
    except OSError:
        return _write_session(agent_id, dict(s, state="failed", error="failed"), e, clock)
    now = _read_json(session_path(agent_id, e))
    if isinstance(now, dict) and now.get("id") == s["id"] and now.get("pid") is None:
        s = _write_session(agent_id, dict(now, pid=pid), e, clock)
    return s


def give_code(agent_id, code, env=None):
    code = (code or "").strip()
    if not code or len(code) > CODE_MAX or any(ord(c) < 32 or ord(c) == 127 for c in code):
        raise ValueError("not a code")
    s = session(agent_id, env)
    if not s or s.get("state") != "waiting" or s.get("flow") not in ("oauth_code", "oauth_file"):
        return False
    _write_private(code_path(agent_id, env), code)
    return True


def cancel(agent_id, env=None, clock=time.time):
    s = session(agent_id, env)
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
    s2 = _read_json(session_path(agent_id, env))
    if isinstance(s2, dict) and s2.get("id") == s.get("id") and s2.get("state") in ACTIVE:
        _write_session(agent_id, dict(s2, state="failed", error="cancelled"), env, clock)
    _remove(code_path(agent_id, env))
    return True


def _run_pty(agent_id, sid, env=None, clock=time.time):
    import pty
    import select
    e = dict(os.environ if env is None else env)
    s = _read_json(session_path(agent_id, e))
    if not isinstance(s, dict) or s.get("id") != sid:
        return None
    s = _write_session(agent_id, dict(s, pid=os.getpid()), e, clock)
    stop = {"why": ""}

    def on_term(signum, frame):
        stop["why"] = "cancelled"
    signal.signal(signal.SIGTERM, on_term)
    signal.signal(signal.SIGINT, on_term)

    def end(st, error=""):
        cur = _read_json(session_path(agent_id, e))
        base = cur if isinstance(cur, dict) and cur.get("id") == sid else s
        out = dict(base, state=st)
        if error:
            out["error"] = error
        return _write_session(agent_id, out, e, clock)

    ag = swarmbox_agents.get(agent_id, e)
    if not ag:
        return end("failed", "not_supported")
    flow = s.get("flow") or ""
    if flow == "oauth_code":
        c = ag.get("brain_connect") or {}
        try:
            argv = shlex.split(c.get("cmd") or "")
            pattern = re.compile(c.get("token") or "")
        except (ValueError, re.error):
            return end("failed", "not_supported")
        var = c.get("env") or ""
        if not argv or not c.get("token") or not ENV_NAME.fullmatch(var):
            return end("failed", "not_supported")
    elif flow == "oauth_file":
        cmd_str = ag.get("auth_oauth_cmd") or ""
        argv = shlex.split(cmd_str) if cmd_str else []
        pattern = None
        var = ""
        if not argv:
            return end("failed", "not_supported")
    elif flow == "device_code":
        cmd_str = ag.get("auth_device_cmd") or ""
        argv = shlex.split(cmd_str) if cmd_str else []
        pattern = None
        var = ""
        if not argv:
            return end("failed", "not_supported")
    else:
        return end("failed", "not_supported")

    prog = shutil.which(argv[0], path=e.get("PATH"))
    if prog is None:
        return end("failed", "no_program")
    prog = _real_program(prog, ag, e)

    cenv = dict(e)
    cenv["TERM"] = "xterm-256color"
    cenv["BROWSER"] = "true"
    tmp_home = None
    if flow == "oauth_code":
        tmp_home = os.path.join(auth_run_dir(e), "home-%s" % agent_id)
        shutil.rmtree(tmp_home, ignore_errors=True)
        _private_dir(tmp_home)
        cenv["HOME"] = tmp_home
        cenv["XDG_CONFIG_HOME"] = _private_dir(os.path.join(tmp_home, "config"))
        cenv["TMPDIR"] = _private_dir(os.path.join(tmp_home, "tmp"))
        for k in (ag.get("secrets") or {}).get("env") or ():
            cenv.pop(k, None)

    pid, fd = None, None
    try:
        pid, fd = pty.fork()
    except OSError:
        if tmp_home:
            shutil.rmtree(tmp_home, ignore_errors=True)
        return end("failed", "failed")
    if pid == 0:
        try:
            os.chdir(tmp_home or _home(e))
            os.execve(prog, [prog] + argv[1:], cenv)
        finally:
            os._exit(127)
    try:
        import fcntl
        import struct
        import termios
        fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 50, 220, 0, 0))
    except (OSError, ImportError):
        pass

    raw = ""
    started = time.monotonic()
    sent_at = None
    enter_at = None
    pre_enter_sent = False
    need_pre_enter = flow == "oauth_file" and bool(ag.get("auth_oauth_enter"))
    token = ""
    done_file = False
    exited = False
    exit_code = None
    result = ("failed", "failed")
    try:
        while True:
            now = time.monotonic()
            if stop["why"]:
                result = ("failed", stop["why"])
                break
            if token or done_file:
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
            if need_pre_enter and not pre_enter_sent and len(raw) > 80 and now - started > 1.0:
                os.write(fd, b"\r")
                pre_enter_sent = True
            if flow == "oauth_file" and sent_at is not None and _has_secret_file(ag, e):
                done_file = True
                result = ("done", "")
                break
            try:
                r, _, _ = select.select([fd], [], [], 0.1)
            except InterruptedError:
                continue
            if r:
                try:
                    b = os.read(fd, 65536)
                except OSError:
                    b = b""
                if not b:
                    exited = True
                    try:
                        _, st_w = os.waitpid(pid, 0)
                        exit_code = os.waitstatus_to_exitcode(st_w)
                    except ChildProcessError:
                        exit_code = 0
                    if flow == "oauth_code":
                        token = find_token(raw, pattern)
                        if not token:
                            result = ("failed", "code_rejected" if sent_at is not None else "failed")
                    elif flow in ("device_code", "oauth_file"):
                        if _has_secret_file(ag, e):
                            result = ("done", "")
                        else:
                            result = ("failed", "code_rejected" if sent_at is not None else "failed")
                    break
                raw = (raw + b.decode("utf-8", "replace"))[-SCREEN_MAX:]
                if flow == "oauth_code":
                    token = find_token(raw, pattern)
                    if token:
                        break
                    if s.get("state") == "starting":
                        url = find_link(raw)
                        if url:
                            s = _write_session(agent_id, dict(s, state="waiting", url=url), e, clock)
                elif flow == "oauth_file" and s.get("state") == "starting":
                    url = find_link(raw)
                    if url:
                        s = _write_session(agent_id, dict(s, state="waiting", url=url), e, clock)
                elif flow == "device_code" and s.get("state") == "starting":
                    url = find_link(raw)
                    ucode = find_device_code(raw)
                    if url and ucode:
                        s = _write_session(agent_id, dict(s, state="waiting", url=url, user_code=ucode), e, clock)
            if flow in ("oauth_code", "oauth_file") and s.get("state") == "waiting" and os.path.exists(code_path(agent_id, e)):
                try:
                    with open(code_path(agent_id, e), encoding="utf-8") as f:
                        code = f.read(CODE_MAX + 1).strip()
                finally:
                    _remove(code_path(agent_id, e))
                if code and len(code) <= CODE_MAX:
                    os.write(fd, code.encode("utf-8"))
                    sent_at = time.monotonic()
                    enter_at = sent_at + ENTER_AFTER
                    s = _write_session(agent_id, dict(s, state="checking"), e, clock)
        if flow == "oauth_code" and token:
            save(agent_id, var, token, via="oauth", env=e, clock=clock, sync_sysop=True)
            result = ("done", "")
    finally:
        if pid and not exited:
            end_at = time.monotonic() + (EXIT_GRACE if token else 0)
            while time.monotonic() < end_at:
                try:
                    if os.waitpid(pid, os.WNOHANG)[0]:
                        exited = True
                        break
                except ChildProcessError:
                    exited = True
                    break
                time.sleep(0.05)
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
        _remove(code_path(agent_id, e))
        if tmp_home:
            shutil.rmtree(tmp_home, ignore_errors=True)
    return end(*result)
