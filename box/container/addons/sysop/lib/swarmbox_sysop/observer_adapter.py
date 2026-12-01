"""ObserverAdapter (L0-L3): structured observation of coding agents in SwarmBox tabs.

Implements graceful degradation from structured signals to screen fallback, driven by the
agent registry (`swarmbox_agents`):
  L1: Session-bound transcript resolution (<SB_RUN_DIR>/tabs/<tab>.session.json,
      /proc/<pid>/fd open JSONL discovery, SQLite `time_created` filtering) and
      `read_activity(tab, turns=3)` returning structured recent turns + `files_changed`.
  L2: `parse_dialog(agent_kind, screen_text, status)` returning a structured `DialogDescriptor`
      with safe `fallback: "raw_lens"` when options cannot be extracted with confidence.
  L3: Screen fallback when L1 transcripts are unavailable or ambiguous.

Security invariant: every transcript path is resolved via `os.path.realpath()` and validated
against the agent's allowlisted transcript root directory, rejecting symlinks outside the root
and any file matching `SECRET_FILES` / `SECRET_SUFFIXES` / `.env*`.

Standard library only.
"""
import hashlib
import json
import os
import re
import sqlite3
import time

from . import paths as pathsmod
from . import tabsclient
from .agents import registry

TAB_RE = re.compile(r"^[A-Za-z0-9_.:@-]{1,64}$")
AMBIGUOUS_WINDOW = 600.0
TAIL_BYTES = 512 * 1024
MAX_TURNS = 10
MAX_TURN_CHARS = 800
MAX_TOOLS_PER_TURN = 10
MAX_FILES = 30
SCREEN_FALLBACK_LINES = 60
SCREEN_FALLBACK_CHARS = 3000

SECRET_FILES = frozenset({
    ".claude.json", ".credentials.json", ".netrc", ".git-credentials", ".npmrc", ".pypirc",
    "credentials", "credentials.json", "auth.json", "oauth_creds.json", "google_accounts.json",
    "antigravity-oauth-token", "id_rsa", "id_ed25519", "id_ecdsa", "id_dsa",
})
SECRET_SUFFIXES = (".pem", ".key", ".p12", ".pfx", ".kdbx")

# ---- L2 Dialog parsing patterns ----------------------------------------------------------------------

_DIALOG_KINDS = frozenset({"permission", "question", "auth", "other"})
_AUTH_RE = re.compile(r"\b(sign in|log ?in|authenticate|oauth|api key|token expired|authorize)\b", re.I)
_DIALOG_SCREEN_RE = re.compile(
    r"Do you want to|Enter to confirm|Esc to cancel|Esc to exit|"
    r"Would you like to (?:run|apply|edit|write|execute)|Approve\?|Press enter to confirm|"
    r"Yes, proceed|Yes, and don't ask again|approval required|"
    r"Permission required|Allow once|Allow always|Allow for session|Approve tool",
    re.I,
)

_NUMBERED_OPT_RE = re.compile(r"^\s*(?:[❯›>*•-]\s*)?(\d+)\s*[.)]\s+(.+?)\s*$")
_BRACKET_OPT_RE = re.compile(r"\[([a-zA-Z0-9])\]\s*([A-Za-z][^|\[\]]{1,40})")
_HIGH_RISK_RE = re.compile(
    r"\b(rm\s+-rf|sudo\b|mkfs|dd\s+if=|chmod\s+777|git\s+push\s+(?:--force|-f)\b|"
    r"git\s+reset\s+--hard|drop\s+table|drop\s+database|truncate\s+table|curl\b.*\|\s*(?:ba)?sh)\b",
    re.I,
)
_MEDIUM_RISK_RE = re.compile(
    r"\b(bash|shell|command|run|execute|git\s+push|git\s+commit|write|edit|delete|remove|"
    r"install|npm|pip|apt|docker|podman|chmod|chown|mv|cp)\b",
    re.I,
)
_FILE_EDIT_TOOLS = frozenset({
    "edit", "write", "multiedit", "notebookedit", "write_file", "edit_file",
    "apply_patch", "patch", "create_file", "replace_file_content", "multi_replace_file_content",
})
_SHELL_NAMES = frozenset({"shell", "bash", "zsh", "sh", "dash", "fish"})


def _norm_agent(agent_kind):
    base = os.path.basename(str(agent_kind or "").strip().split(" ")[0]).lower()
    if not base or base in _SHELL_NAMES:
        return "shell"
    return registry.resolve(base) or base


def _is_secret_filename(path):
    base = os.path.basename(path).lower()
    return (
        base in SECRET_FILES
        or base.endswith(SECRET_SUFFIXES)
        or base == ".env"
        or base.startswith(".env.")
    )


def _agent_sqlite_db_path(kind, home, env):
    """Return the SQLite session DB path for an agent whose history hook exposes `db_path(home)`."""
    mod = registry.hook(kind, "history")
    if mod is None or not hasattr(mod, "db_path"):
        return None
    old_xdg = os.environ.get("XDG_DATA_HOME")
    xdg_override = env.get("XDG_DATA_HOME") if env is not None else None
    try:
        if xdg_override is not None:
            os.environ["XDG_DATA_HOME"] = xdg_override
        elif env is not None and "XDG_DATA_HOME" not in env and old_xdg is not None:
            os.environ.pop("XDG_DATA_HOME", None)
        return mod.db_path(home)
    except Exception:
        return None
    finally:
        if old_xdg is None:
            os.environ.pop("XDG_DATA_HOME", None)
        else:
            os.environ["XDG_DATA_HOME"] = old_xdg


def _allowed_transcript_roots(agent_kind, home=None, env=None):
    """Derive allowlisted transcript root directories from the agent's registry metadata.

    Never returns the top-level config directory where auth/credentials files live — only the
    dedicated transcript subdirectories (`projects`, `brain`, `sessions`) or the SQLite DB dir.
    """
    e = os.environ if env is None else env
    h = home or e.get("HOME") or os.path.expanduser("~")
    kind = _norm_agent(agent_kind)
    a = registry.get(kind)
    if not a:
        return []
    roots = []

    def add(p):
        if p and p not in roots:
            roots.append(p)

    # 1. SQLite history hook (e.g. OpenCode)
    db = _agent_sqlite_db_path(kind, h, e)
    if db:
        add(os.path.dirname(db))

    # 2. JSONL history config dir (e.g. Claude Code: <CLAUDE_CONFIG_DIR or ~/.claude>/projects)
    hist = a.get("history") or {}
    if hist.get("file"):
        base_dir = os.path.dirname(os.path.join(h, hist["file"]))
        if hist.get("file_env") and e.get(hist["file_env"]):
            base_dir = e[hist["file_env"]]
        add(os.path.join(base_dir, "projects"))

    # 3. Settings file dir (e.g. Antigravity CLI: ~/.gemini/antigravity-cli/brain)
    sfile = a.get("settings_file") or ""
    if sfile:
        sdir = os.path.dirname(os.path.join(h, sfile))
        add(os.path.join(sdir, "brain"))
        add(os.path.join(sdir, "projects"))

    # 4. Secret files parent dir for session-based JSONL agents (e.g. Codex: ~/.codex/sessions)
    for sf in ((a.get("secrets") or {}).get("files") or []):
        parent = os.path.dirname(os.path.join(h, sf))
        if parent and parent != h:
            add(os.path.join(parent, "sessions"))

    return roots


def validate_transcript_path(path, agent_kind, home=None, env=None):
    """Resolve `path` via realpath and verify it is inside the agent's allowlisted transcript root
    and is not a secret file. Returns the realpath string, or None if rejected."""
    if not path or not isinstance(path, str):
        return None
    kind = _norm_agent(agent_kind)
    e = os.environ if env is None else env
    h = home or e.get("HOME") or os.path.expanduser("~")
    roots = _allowed_transcript_roots(kind, home=h, env=e)
    if not roots:
        return None
    try:
        real = os.path.realpath(os.path.expanduser(path))
    except OSError:
        return None
    if not os.path.isfile(real):
        return None
    if _is_secret_filename(real) or _is_secret_filename(path):
        return None
    in_root = False
    for r in roots:
        try:
            r_real = os.path.realpath(r)
        except OSError:
            continue
        if real.startswith(r_real + os.sep):
            in_root = True
            break
    if not in_root:
        return None
    db = _agent_sqlite_db_path(kind, h, e)
    if db is not None:
        if os.path.basename(real) != os.path.basename(db):
            return None
        return real
    if not real.endswith(".jsonl"):
        return None
    return real


# ---- L1 Session binding & transcript resolution ------------------------------------------------------

def session_file_path(tab, run_dir=None, env=None):
    """Path to <SB_RUN_DIR>/tabs/<tab>.session.json, or None for invalid tab id."""
    t = str(tab or "")
    if not TAB_RE.match(t):
        return None
    root = run_dir or pathsmod.run_root(env)
    return os.path.join(root, "tabs", "%s.session.json" % t)


def read_session_binding(tab, run_dir=None, env=None):
    """Read <SB_RUN_DIR>/tabs/<tab>.session.json if present and valid; else None."""
    p = session_file_path(tab, run_dir=run_dir, env=env)
    if not p:
        return None
    try:
        with open(p, encoding="utf-8") as f:
            d = json.load(f)
    except (OSError, ValueError):
        return None
    if not isinstance(d, dict) or not isinstance(d.get("session_id"), str) or not d["session_id"].strip():
        return None
    return d


def _encode_project_cwd(cwd):
    """Encode project folder paths by replacing non-alphanumeric characters with '-'."""
    return re.sub(r"[^A-Za-z0-9_-]", "-", str(cwd or ""))


def _find_open_jsonl_for_agent(pid, agent_kind, home=None, env=None, proc_root="/proc"):
    """Inspect /proc/<pid>/fd to locate an open .jsonl transcript inside `agent_kind`'s allowlisted roots."""
    try:
        pid_int = int(pid)
    except (TypeError, ValueError):
        return None
    if pid_int <= 0:
        return None
    fd_dir = os.path.join(proc_root, str(pid_int), "fd")
    try:
        entries = os.listdir(fd_dir)
    except OSError:
        return None
    for name in entries:
        link_path = os.path.join(fd_dir, name)
        try:
            target = os.readlink(link_path)
        except OSError:
            continue
        if target.endswith(".jsonl"):
            valid = validate_transcript_path(target, agent_kind, home=home, env=env)
            if valid:
                return valid
    return None


def find_codex_transcript(pid, home=None, env=None, proc_root="/proc"):
    """Inspect /proc/<pid>/fd to locate an open JSONL rollout transcript for a STATUS=none agent."""
    for a in registry.agents():
        if (a.get("status") or "").lower() == "none":
            found = _find_open_jsonl_for_agent(pid, a["id"], home=home, env=env, proc_root=proc_root)
            if found:
                return found
    return None


def _find_sqlite_session(kind, cwd, created_ms=None, home=None, now=None, env=None):
    """Find an unambiguous SQLite session_id for `cwd` (and optional `created_ms`)."""
    if not cwd:
        return None, None
    e = os.environ if env is None else env
    h = home or e.get("HOME") or os.path.expanduser("~")
    raw_db = _agent_sqlite_db_path(kind, h, e)
    if not raw_db:
        return None, None
    db = validate_transcript_path(raw_db, kind, home=h, env=e)
    if not db:
        return None, None
    cwd_norm = str(cwd).rstrip("/") or "/"
    now_s = time.time() if now is None else float(now)
    try:
        con = sqlite3.connect("file:%s?mode=ro" % db, uri=True, timeout=1.0)
    except sqlite3.Error:
        return None, None
    try:
        if created_ms is not None:
            rows = con.execute(
                "SELECT id, time_updated, time_created FROM session_v2 "
                "WHERE directory = ? AND parent_id IS NULL AND time_archived IS NULL AND time_created >= ? "
                "ORDER BY time_updated DESC LIMIT 2",
                (cwd_norm, int(created_ms)),
            ).fetchall()
            if len(rows) == 1:
                return str(rows[0][0]), db
            if len(rows) > 1:
                return None, None
        rows = con.execute(
            "SELECT id, time_updated FROM session_v2 "
            "WHERE directory = ? AND parent_id IS NULL AND time_archived IS NULL "
            "ORDER BY time_updated DESC LIMIT 2",
            (cwd_norm,),
        ).fetchall()
        if not rows:
            return None, None
        if len(rows) > 1 and now_s - float(rows[1][1] or 0) / 1000.0 < AMBIGUOUS_WINDOW:
            return None, None
        return str(rows[0][0]), db
    except (sqlite3.Error, TypeError, ValueError):
        return None, None
    finally:
        con.close()


def find_opencode_session(cwd, created_ms=None, home=None, now=None, env=None):
    """Find an unambiguous session_id in a SQLite-backed agent store (e.g. OpenCode) for `cwd`."""
    for a in registry.agents():
        mod = registry.hook(a["id"], "history")
        if mod is not None and hasattr(mod, "db_path"):
            sid, db = _find_sqlite_session(a["id"], cwd, created_ms=created_ms, home=home, now=now, env=env)
            if sid and db:
                return sid, db
    return None, None


def _newest_unambiguous_jsonl(directory, created_ms=None, now=None, recursive=False):
    """Return the newest .jsonl file in `directory` if unambiguous, else None."""
    if not os.path.isdir(directory):
        return None
    now_s = time.time() if now is None else float(now)
    cands = []
    try:
        if recursive:
            for dirpath, _dirs, files in os.walk(directory):
                for fn in files:
                    if fn.endswith(".jsonl"):
                        full = os.path.join(dirpath, fn)
                        try:
                            st = os.stat(full)
                        except OSError:
                            continue
                        if created_ms is not None and st.st_mtime * 1000.0 < float(created_ms) - 5000.0:
                            continue
                        cands.append((st.st_mtime, full))
        else:
            for entry in os.scandir(directory):
                if entry.name.endswith(".jsonl") and entry.is_file():
                    try:
                        st = entry.stat()
                    except OSError:
                        continue
                    if created_ms is not None and st.st_mtime * 1000.0 < float(created_ms) - 5000.0:
                        continue
                    cands.append((st.st_mtime, entry.path))
    except OSError:
        return None
    if not cands:
        return None
    cands.sort(reverse=True)
    if len(cands) > 1 and now_s - cands[1][0] < AMBIGUOUS_WINDOW:
        return None
    return cands[0][1]


def resolve_transcript(agent_kind, tab=None, cwd=None, pid=None, created_ms=None,
                       home=None, run_dir=None, now=None, env=None, proc_root="/proc"):
    """Resolve the validated L1 transcript source for a tab.

    Returns {"agent": str, "session_id": str, "path": str | None, "kind": "jsonl" | "sqlite" | "none"}.
    """
    e = os.environ if env is None else env
    h = home or e.get("HOME") or os.path.expanduser("~")
    kind = _norm_agent(agent_kind)
    none_res = {"agent": kind, "session_id": "", "path": None, "kind": "none"}
    if kind == "shell" or not registry.get(kind):
        return none_res

    # 1. SQLite session store (agents with history.db_path)
    if _agent_sqlite_db_path(kind, h, e) is not None:
        sid, db = _find_sqlite_session(kind, cwd, created_ms=created_ms, home=h, now=now, env=e)
        if sid and db:
            return {"agent": kind, "session_id": sid, "path": db, "kind": "sqlite"}
        return none_res

    roots = _allowed_transcript_roots(kind, home=h, env=e)

    # 2. Statusline session binding (<SB_RUN_DIR>/tabs/<tab>.session.json)
    binding = read_session_binding(tab, run_dir=run_dir, env=e) if tab else None
    if binding:
        sid = str(binding.get("session_id") or binding.get("conversation_id") or "").strip()
        tp = str(binding.get("transcript_path") or "").strip()
        if tp:
            valid = validate_transcript_path(tp, kind, home=h, env=e)
            if valid:
                return {"agent": kind, "session_id": sid, "path": valid, "kind": "jsonl"}
        bcwd = str(binding.get("cwd") or cwd or "").strip()
        if sid and re.match(r"^[A-Za-z0-9_-]{3,120}$", sid):
            for root in roots:
                candidates = [
                    os.path.join(root, _encode_project_cwd(bcwd), "%s.jsonl" % sid) if bcwd else "",
                    os.path.join(root, sid, ".system_generated", "logs", "transcript.jsonl"),
                ]
                for cand in candidates:
                    if cand:
                        valid = validate_transcript_path(cand, kind, home=h, env=e)
                        if valid:
                            return {"agent": kind, "session_id": sid, "path": valid, "kind": "jsonl"}

    # 3. Open file descriptor probe (/proc/<pid>/fd)
    if pid is not None:
        valid = _find_open_jsonl_for_agent(pid, kind, home=h, env=e, proc_root=proc_root)
        if valid:
            sid = os.path.splitext(os.path.basename(valid))[0]
            return {"agent": kind, "session_id": sid, "path": valid, "kind": "jsonl"}

    # 4. Fallback: newest unambiguous .jsonl in allowlisted project/sessions dir
    for root in roots:
        if cwd and os.path.basename(root) == "projects":
            cand = _newest_unambiguous_jsonl(os.path.join(root, _encode_project_cwd(cwd)), created_ms=created_ms, now=now)
        elif os.path.basename(root) == "sessions":
            cand = _newest_unambiguous_jsonl(root, created_ms=created_ms, now=now, recursive=True)
        else:
            cand = None
        valid = validate_transcript_path(cand, kind, home=h, env=e) if cand else None
        if valid:
            sid = os.path.splitext(os.path.basename(valid))[0]
            return {"agent": kind, "session_id": sid, "path": valid, "kind": "jsonl"}

    return none_res


# ---- L1 Structured transcript readers ----------------------------------------------------------------

def _tail_lines(path, max_bytes=TAIL_BYTES):
    with open(path, "rb") as f:
        f.seek(0, os.SEEK_END)
        size = f.tell()
        start = max(0, size - max_bytes)
        f.seek(start)
        data = f.read()
    lines = data.decode("utf-8", "replace").splitlines()
    if start > 0 and lines:
        lines = lines[1:]
    return lines


def _clip(text, limit=MAX_TURN_CHARS):
    s = re.sub(r"[\x00-\x08\x0b-\x1f\x7f]+", " ", str(text or ""))
    s = re.sub(r"\s+", " ", s).strip()
    if len(s) > limit:
        return s[:limit - 1].rstrip() + "…"
    return s


def _extract_file_from_tool_input(tool_name, inp):
    if not isinstance(inp, dict):
        return []
    low = str(tool_name or "").strip().lower()
    if low not in _FILE_EDIT_TOOLS:
        return []
    found = []
    for k in ("file_path", "path", "TargetFile", "target_file", "notebook_path", "filename"):
        v = inp.get(k)
        if isinstance(v, str) and v.strip():
            found.append(v.strip()[:200])
    return found


def _summarize_tool_call(name, inp):
    n = str(name or "").strip()[:40]
    if not n:
        return ""
    if isinstance(inp, dict):
        for k in ("command", "file_path", "path", "TargetFile", "pattern", "query"):
            v = inp.get(k)
            if isinstance(v, str) and v.strip():
                return "%s(%s)" % (n, _clip(v, 80))
    return n


def _parse_jsonl_turns(path, limit=3):
    """Extract structured recent turns and `files_changed` from a JSONL transcript."""
    try:
        lines = _tail_lines(path)
    except OSError:
        return [], []
    turns = []
    files_changed = []
    seen_files = set()

    def add_file(fp):
        if fp and fp not in seen_files and len(files_changed) < MAX_FILES:
            seen_files.add(fp)
            files_changed.append(fp)

    for ln in lines:
        if not ln.startswith("{"):
            continue
        try:
            rec = json.loads(ln)
        except ValueError:
            continue
        if not isinstance(rec, dict):
            continue

        rtype = str(rec.get("type") or rec.get("role") or "").lower()
        msg = rec.get("message") if isinstance(rec.get("message"), dict) else None
        payload = rec.get("payload") if isinstance(rec.get("payload"), dict) else None
        ts = rec.get("timestamp") or rec.get("ts")
        try:
            ts_val = float(ts) / 1000.0 if isinstance(ts, (int, float)) and ts > 1e12 else (float(ts) if isinstance(ts, (int, float)) else None)
        except (TypeError, ValueError):
            ts_val = None

        # Rollout response_item format
        if rtype == "response_item" and payload:
            ptype = str(payload.get("type") or "").lower()
            prole = str(payload.get("role") or "").lower()
            if ptype == "message" and prole in ("user", "assistant"):
                parts = [c["text"] for c in (payload.get("content") or []) if isinstance(c, dict) and isinstance(c.get("text"), str)]
                txt = _clip("\n".join(parts))
                if txt:
                    turns.append({"role": prole, "text": txt, "tools": [], "ts": ts_val})
            elif ptype in ("function_call", "custom_tool_call"):
                tname = str(payload.get("name") or "")
                raw_args = payload.get("arguments") or payload.get("input")
                try:
                    inp = json.loads(raw_args) if isinstance(raw_args, str) else (raw_args if isinstance(raw_args, dict) else {})
                except ValueError:
                    inp = {}
                for fp in _extract_file_from_tool_input(tname, inp):
                    add_file(fp)
                if tname == "apply_patch" and isinstance(raw_args, str):
                    for m in re.finditer(r"^\*\*\* (?:Update|Add|Delete) File:\s*(.+)$", raw_args, re.M):
                        add_file(m.group(1).strip()[:200])
                summary = _summarize_tool_call(tname, inp)
                if summary:
                    if turns and turns[-1]["role"] == "assistant":
                        if len(turns[-1]["tools"]) < MAX_TOOLS_PER_TURN:
                            turns[-1]["tools"].append(summary)
                    else:
                        turns.append({"role": "assistant", "text": "", "tools": [summary], "ts": ts_val})
            continue

        # Standard message JSONL format
        if msg and str(msg.get("role") or "").lower() in ("user", "assistant"):
            role = str(msg["role"]).lower()
            content = msg.get("content")
        elif rtype in ("user", "assistant"):
            role = rtype
            content = rec.get("content") if rec.get("content") is not None else rec.get("text")
        else:
            continue

        texts = []
        tools = []
        if isinstance(content, str):
            texts.append(content)
        elif isinstance(content, list):
            for b in content:
                if isinstance(b, str):
                    texts.append(b)
                elif isinstance(b, dict):
                    bt = str(b.get("type") or "").lower()
                    if bt in ("text", "input_text", "output_text") and isinstance(b.get("text"), str):
                        texts.append(b["text"])
                    elif bt in ("tool_use", "function_call"):
                        tname = str(b.get("name") or "")
                        inp = b.get("input") if isinstance(b.get("input"), dict) else {}
                        for fp in _extract_file_from_tool_input(tname, inp):
                            add_file(fp)
                        s = _summarize_tool_call(tname, inp)
                        if s and len(tools) < MAX_TOOLS_PER_TURN:
                            tools.append(s)

        txt = _clip("\n".join(texts))
        if not txt and not tools:
            continue
        turns.append({"role": role, "text": txt, "tools": tools, "ts": ts_val})

    return turns[-limit:], files_changed


def _parse_sqlite_turns(db_path, session_id, limit=3):
    """Extract structured recent turns and `files_changed` from a SQLite session store."""
    try:
        con = sqlite3.connect("file:%s?mode=ro" % db_path, uri=True, timeout=1.0)
    except sqlite3.Error:
        return [], []
    try:
        rows = con.execute(
            "SELECT type, data FROM session_message WHERE session_id = ? AND type IN ('user', 'assistant') "
            "ORDER BY seq DESC LIMIT ?",
            (session_id, limit * 4),
        ).fetchall()
    except sqlite3.Error:
        return [], []
    finally:
        con.close()

    turns = []
    files_changed = []
    seen_files = set()
    for role, raw in reversed(rows):
        try:
            obj = json.loads(raw) if isinstance(raw, str) else {}
        except ValueError:
            obj = {}
        if not isinstance(obj, dict):
            continue
        txt = _clip(obj.get("text") or obj.get("content") or "")
        tools = []
        for tc in (obj.get("tool_calls") or []):
            if isinstance(tc, dict):
                tname = str(tc.get("name") or "")
                inp = tc.get("input") if isinstance(tc.get("input"), dict) else {}
                for fp in _extract_file_from_tool_input(tname, inp):
                    if fp not in seen_files and len(files_changed) < MAX_FILES:
                        seen_files.add(fp)
                        files_changed.append(fp)
                s = _summarize_tool_call(tname, inp)
                if s and len(tools) < MAX_TOOLS_PER_TURN:
                    tools.append(s)
        if txt or tools:
            turns.append({"role": str(role), "text": txt, "tools": tools, "ts": None})
    return turns[-limit:], files_changed


def read_activity(tab, turns=3, tabs=None, agent_kind=None, cwd=None, pid=None,
                  created_ms=None, home=None, run_dir=None, now=None, env=None, proc_root="/proc"):
    """Read structured recent turns + `files_changed` for `tab` (L1 transcript with L3 screen fallback).

    Returns:
        {
            "tab": str,
            "agent": str,
            "source": "transcript" | "screen" | "none",
            "session_id": str,
            "turns": [{"role", "text", "tools", "ts"}],
            "files_changed": [str],
            "screen_fallback": str,
        }
    """
    n = max(1, min(MAX_TURNS, int(turns or 3)))
    tab_id = str(tab or "")
    e = os.environ if env is None else env

    if tabs is not None and (agent_kind is None or cwd is None or pid is None):
        try:
            listed = tabs.list_tabs()
            item = next((t for t in listed if t.get("tab") == tab_id), None)
            if item:
                if agent_kind is None:
                    agent_kind = item.get("agent") or item.get("cmd") or "shell"
                if cwd is None and item.get("dir"):
                    d = str(item["dir"])
                    h = home or e.get("HOME") or os.path.expanduser("~")
                    cwd = os.path.join(h, d[2:]) if d.startswith("~/") else d
                if pid is None:
                    fg = item.get("foreground") if isinstance(item.get("foreground"), dict) else {}
                    pid = fg.get("pid") or item.get("pid")
                if created_ms is None:
                    created_ms = item.get("created_ms")
        except tabsclient.TabsError:
            pass

    kind = _norm_agent(agent_kind)
    res = resolve_transcript(
        kind, tab=tab_id, cwd=cwd, pid=pid, created_ms=created_ms,
        home=home, run_dir=run_dir, now=now, env=e, proc_root=proc_root,
    )

    if res["kind"] == "jsonl" and res["path"]:
        parsed_turns, files = _parse_jsonl_turns(res["path"], limit=n)
        if parsed_turns or files:
            return {
                "tab": tab_id,
                "agent": kind,
                "source": "transcript",
                "session_id": res["session_id"],
                "turns": parsed_turns,
                "files_changed": files,
                "screen_fallback": "",
            }
    elif res["kind"] == "sqlite" and res["path"] and res["session_id"]:
        parsed_turns, files = _parse_sqlite_turns(res["path"], res["session_id"], limit=n)
        if parsed_turns or files:
            return {
                "tab": tab_id,
                "agent": kind,
                "source": "transcript",
                "session_id": res["session_id"],
                "turns": parsed_turns,
                "files_changed": files,
                "screen_fallback": "",
            }

    # L3 fallback: screen text via tabs
    if tabs is not None and tab_id:
        try:
            scr = tabs.screen(tab_id, lines=SCREEN_FALLBACK_LINES)
            text = str(scr.get("text") or "").rstrip()[-SCREEN_FALLBACK_CHARS:]
            if text:
                return {
                    "tab": tab_id,
                    "agent": kind,
                    "source": "screen",
                    "session_id": res["session_id"],
                    "turns": [],
                    "files_changed": [],
                    "screen_fallback": text,
                }
        except tabsclient.TabsError:
            pass

    return {
        "tab": tab_id,
        "agent": kind,
        "source": "none",
        "session_id": res["session_id"],
        "turns": [],
        "files_changed": [],
        "screen_fallback": "",
    }


def format_activity(act):
    """Format a `read_activity` dict as concise structured text (ready for redaction & nonce framing)."""
    lines = [
        "tab: %s  agent: %s  source: %s%s" % (
            act.get("tab") or "?",
            act.get("agent") or "shell",
            act.get("source") or "none",
            ("  session: %s" % act["session_id"]) if act.get("session_id") else "",
        )
    ]
    files = act.get("files_changed") or []
    if files:
        lines.append("files_changed: " + ", ".join(files))
    turns = act.get("turns") or []
    if turns:
        lines.append("recent_turns:")
        for i, t in enumerate(turns, 1):
            role = t.get("role") or "unknown"
            txt = t.get("text") or ""
            tools = t.get("tools") or []
            parts = []
            if txt:
                parts.append(txt)
            if tools:
                parts.append("[tools: %s]" % "; ".join(tools))
            lines.append("  %d. [%s] %s" % (i, role, " ".join(parts)))
    elif act.get("screen_fallback"):
        lines.append("screen_fallback:")
        lines.append(act["screen_fallback"])
    else:
        lines.append("(no recent activity available)")
    return "\n".join(lines)


# ---- L2 DialogDescriptor extraction ------------------------------------------------------------------

def _option_id_and_style(label, idx):
    low = label.lower()
    if any(w in low for w in ("deny", "cancel", "reject", "abort", "no,", "no ", "decline")) or low in ("no", "n"):
        return "deny", "danger"
    if any(w in low for w in ("always", "all ", "session", "don't ask", "dont ask", "remember", "trust")):
        return "allow_session", "secondary"
    if any(w in low for w in ("yes", "allow", "approve", "proceed", "confirm", "accept", "continue", "ok")):
        return "allow_once", "primary"
    slug = re.sub(r"[^a-z0-9]+", "_", low).strip("_")[:24] or ("opt_%d" % idx)
    return slug, ("primary" if idx == 1 else "secondary")


def _classify_risk(kind, title, detail):
    blob = "%s\n%s" % (title or "", detail or "")
    if _HIGH_RISK_RE.search(blob):
        return "high"
    if kind == "permission" or _MEDIUM_RISK_RE.search(blob):
        return "medium"
    return "low"


def _extract_options(lines):
    """Extract structured options from the bottom region of a dialog screen."""
    options = []
    seen_ids = set()
    tail = [ln for ln in lines if ln.strip()][-14:]
    for ln in tail:
        m = _NUMBERED_OPT_RE.match(ln)
        if not m:
            continue
        key, label = m.group(1), m.group(2).strip()
        if not label or len(label) > 100:
            continue
        oid, style = _option_id_and_style(label, len(options) + 1)
        if oid in seen_ids:
            oid = "%s_%s" % (oid, key)
        seen_ids.add(oid)
        options.append({"id": oid, "option_id": oid, "label": label, "key": key, "style": style})

    if options:
        return options

    for ln in tail[-5:]:
        found = _BRACKET_OPT_RE.findall(ln)
        if len(found) >= 2:
            for key, label in found:
                lbl = label.strip().rstrip("/,")
                oid, style = _option_id_and_style(lbl, len(options) + 1)
                if oid in seen_ids:
                    oid = "%s_%s" % (oid, key.lower())
                seen_ids.add(oid)
                options.append({"id": oid, "option_id": oid, "label": lbl, "key": key.lower(), "style": style})
            return options
    return []


def _extract_title_and_detail(lines, status_msg=""):
    """Extract concise title and optional detail from dialog lines."""
    tail = [ln.strip() for ln in lines if ln.strip()][-18:]
    body = []
    for ln in tail:
        if set(ln) <= {"─", "╌", "━", "-", "=", "═"}:
            continue
        if _NUMBERED_OPT_RE.match(ln):
            continue
        if re.search(r"Enter to confirm|Esc to cancel|Esc to exit|Press enter to confirm", ln, re.I):
            continue
        body.append(ln)

    title = str(status_msg or "").strip()[:120]
    detail_lines = []
    for ln in body:
        if not title and (
            re.search(r"Do you want to|Would you like to|Permission|Approve|Allow|Bash|Edit|Write|\?$", ln, re.I)
            or len(ln) <= 80
        ):
            title = ln[:120]
        elif ln != title:
            detail_lines.append(ln)

    if not title:
        title = (body[0][:120] if body else "Agent needs input")
    detail = "\n".join(detail_lines[-4:]).strip()[:400] or None
    return title, detail


def _screen_has_dialog(agent_kind, screen_text):
    if not screen_text:
        return False
    lines = screen_text.splitlines()
    mod = registry.hook(agent_kind, "screen")
    if mod is not None and hasattr(mod, "state"):
        try:
            if mod.state(lines) == "dialog":
                return True
        except Exception:
            pass
    bottom = "\n".join([ln for ln in lines if ln.strip()][-14:])
    return bool(_DIALOG_SCREEN_RE.search(bottom))


def parse_dialog(agent_kind, screen_text, status=None, tab="", clock=time.time):
    """Parse an agent screen + optional OSC 7501 status into a structured `DialogDescriptor` or None.

    Safe fallback invariant: when a dialog is detected (`status.state == "blocked"` or screen regex
    matches) but `options[]` cannot be extracted with confidence, returns `options: []` and
    `fallback: "raw_lens"`.
    """
    kind_agent = _norm_agent(agent_kind)
    st = status if isinstance(status, dict) else {}
    st_state = str(st.get("state") or "").split(":", 1)[0].strip().lower()
    st_kind = str(st.get("kind") or "").strip().lower()
    st_msg = str(st.get("msg") or "").strip()

    is_blocked = st_state == "blocked"
    screen = str(screen_text or "")
    has_dialog = is_blocked or _screen_has_dialog(kind_agent, screen)
    if not has_dialog:
        return None

    lines = screen.splitlines()
    title, detail = _extract_title_and_detail(lines, status_msg=st_msg)
    options = _extract_options(lines)

    if st_kind in _DIALOG_KINDS:
        dkind = st_kind
    elif _AUTH_RE.search("%s %s" % (title, detail or "")):
        dkind = "auth"
    elif title.endswith("?") and not _MEDIUM_RISK_RE.search("%s %s" % (title, detail or "")):
        dkind = "question"
    else:
        dkind = "permission"

    risk = _classify_risk(dkind, title, detail)
    fallback = None if options else "raw_lens"

    safe_tab = re.sub(r"[^A-Za-z0-9_-]", "", str(tab or "t0"))[:24] or "t0"
    digest = hashlib.sha1(("%s|%s|%s" % (safe_tab, title, detail or "")).encode("utf-8", "replace")).hexdigest()[:4]
    dialog_id = "dlg_%s_%d_%s" % (safe_tab, int(clock()), digest)

    return {
        "dialog_id": dialog_id,
        "kind": dkind,
        "title": title,
        "detail": detail,
        "risk": risk,
        "options": options,
        "fallback": fallback,
    }


class ObserverAdapter:
    """OO wrapper around L1-L3 observation functions for one agent kind."""

    def __init__(self, agent_kind):
        self.agent_kind = _norm_agent(agent_kind)

    def resolve_transcript(self, tab=None, cwd=None, pid=None, created_ms=None,
                           home=None, run_dir=None, now=None, env=None, proc_root="/proc"):
        return resolve_transcript(
            self.agent_kind, tab=tab, cwd=cwd, pid=pid, created_ms=created_ms,
            home=home, run_dir=run_dir, now=now, env=env, proc_root=proc_root,
        )

    def parse_dialog(self, screen_text, status=None, tab="", clock=time.time):
        return parse_dialog(self.agent_kind, screen_text, status=status, tab=tab, clock=clock)

    def read_activity(self, tab, turns=3, tabs=None, cwd=None, pid=None, created_ms=None,
                      home=None, run_dir=None, now=None, env=None, proc_root="/proc"):
        return read_activity(
            tab, turns=turns, tabs=tabs, agent_kind=self.agent_kind, cwd=cwd, pid=pid,
            created_ms=created_ms, home=home, run_dir=run_dir, now=now, env=env, proc_root=proc_root,
        )


def get_observer(agent_kind):
    """Return an ObserverAdapter instance for `agent_kind`."""
    return ObserverAdapter(agent_kind)
