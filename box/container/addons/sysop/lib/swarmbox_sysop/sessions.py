"""Named sysop sessions: parallel conversations, each with its own brain home, conversation.json, queue, optional scope and autonomy override.

The `default` session keeps the exact historical paths (`<state>/conversation.json`, `<state>/brain/`, MCP socket key `brain`) for 100%
backward compatibility with existing tools, tests, mobile clients and cockpit. Non-default sessions store their private state under
`<state>/sessions/<id>/` (mode 0700; files 0600).
"""
import contextlib
import fcntl
import os
import re
import time

from . import config, ipc
from . import paths as pathsmod

DEFAULT_SESSION = "default"
MAX_SESSIONS = 24
MAX_NAME = 40
MAX_SCOPE = 240
_ID_RE = re.compile(r"^[a-z0-9][a-z0-9_-]{0,31}$")
_RESERVED = frozenset(("all", "new", "list", "archive", "unarchive", "clear"))


class SessionError(ValueError):
    pass


def valid_id(sid):
    s = str(sid or "").strip().lower()
    return bool(_ID_RE.fullmatch(s))


def normalize_id(sid, allow_default=True):
    s = str(sid or "").strip().lower()
    if not s:
        return DEFAULT_SESSION if allow_default else ""
    if s == DEFAULT_SESSION:
        return DEFAULT_SESSION
    if not _ID_RE.fullmatch(s):
        raise SessionError("invalid session id %r (use lowercase letters, digits, - and _, up to 32 chars)" % (sid,))
    return s


def slugify(name):
    raw = re.sub(r"[^a-z0-9_-]+", "-", str(name or "").strip().lower()).strip("-_")
    raw = re.sub(r"-{2,}", "-", raw)[:28].strip("-_")
    if not raw or raw in _RESERVED or raw == DEFAULT_SESSION:
        raw = "session"
    if not raw[0].isalnum():
        raw = "s-" + raw
    return raw[:32]


def _clean_name(name):
    n = re.sub(r"[\x00-\x1f\x7f]+", " ", str(name or "")).strip()[:MAX_NAME]
    if not n:
        raise SessionError("session name is required")
    return n


def _clean_scope(scope):
    if scope is None:
        return "all"
    s = re.sub(r"[\x00-\x1f\x7f]+", "", str(scope)).strip()[:MAX_SCOPE]
    return s or "all"


def _clean_autonomy(autonomy):
    if autonomy is None or str(autonomy).strip() in ("", "inherit", "default"):
        return None
    a = str(autonomy).strip().lower()
    if a not in config.AUTONOMY:
        raise SessionError("autonomy must be one of: %s (or empty to inherit)" % ", ".join(config.AUTONOMY))
    return a


def registry_path(paths):
    return os.path.join(paths.state, "sessions.json")


def _lock_path(paths):
    return os.path.join(paths.state, "sessions.lock")


def session_dir(paths, sid):
    sid = normalize_id(sid)
    if sid == DEFAULT_SESSION:
        return paths.state
    return os.path.join(paths.state, "sessions", sid)


def conversation_path(paths, sid=DEFAULT_SESSION):
    sid = normalize_id(sid)
    if sid == DEFAULT_SESSION:
        return os.path.join(paths.state, "conversation.json")
    return os.path.join(paths.state, "sessions", sid, "conversation.json")


def model_path(paths, sid=DEFAULT_SESSION):
    """Where a conversation keeps the name of its session with the model (model.py)."""
    return os.path.join(os.path.dirname(conversation_path(paths, sid)), "model.json")


def mcp_socket_key(sid=DEFAULT_SESSION):
    """What names the socket its MCP servers listen on, one goal after the other."""
    return "session-" + normalize_id(sid)


def default_entry():
    return {
        "id": DEFAULT_SESSION,
        "name": DEFAULT_SESSION,
        "scope": "all",
        "autonomy": None,
        "created": 0.0,
        "archived": False,
    }


def _normalize_item(item):
    if not isinstance(item, dict):
        return None
    sid = str(item.get("id") or "").strip().lower()
    if sid == DEFAULT_SESSION or not _ID_RE.fullmatch(sid):
        return None
    name = str(item.get("name") or sid).strip()[:MAX_NAME] or sid
    scope = _clean_scope(item.get("scope"))
    raw_aut = item.get("autonomy")
    autonomy = raw_aut if raw_aut in config.AUTONOMY else None
    try:
        created = float(item.get("created") or 0.0)
    except (TypeError, ValueError):
        created = 0.0
    return {
        "id": sid,
        "name": name,
        "scope": scope,
        "autonomy": autonomy,
        "created": created,
        "archived": bool(item.get("archived", False)),
    }


def load(paths):
    """Return {"items": [default_entry, ...]}."""
    raw = ipc.read_record(registry_path(paths), lambda d: isinstance(d, dict) and isinstance(d.get("items"), list),
                          events=os.path.join(paths.state, "system_events.jsonl"))   # a damaged registry is set aside, never saved over
    items = [default_entry()]
    seen = {DEFAULT_SESSION}
    if isinstance(raw, dict) and isinstance(raw.get("items"), list):
        for entry in raw["items"]:
            norm = _normalize_item(entry)
            if norm and norm["id"] not in seen:
                seen.add(norm["id"])
                items.append(norm)
    return {"items": items}


def list_sessions(paths, include_archived=False):
    items = load(paths)["items"]
    if include_archived:
        return items
    return [x for x in items if not x.get("archived")]


def get(paths, sid):
    sid = normalize_id(sid)
    for item in load(paths)["items"]:
        if item["id"] == sid:
            return item
    return None


@contextlib.contextmanager
def _locked(paths):
    pathsmod.private_dir(paths.state)
    fd = os.open(_lock_path(paths), os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW | os.O_CLOEXEC, 0o600)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX)
        yield
    finally:
        try:
            fcntl.flock(fd, fcntl.LOCK_UN)
        finally:
            os.close(fd)


def _save(paths, items):
    # Persist only non-default sessions (default is always implicit)
    stored = [x for x in items if x["id"] != DEFAULT_SESSION]
    ipc.write_json(registry_path(paths), {"schema": 1, "items": stored})


def create(paths, name, scope="all", autonomy=None, session_id=None, clock=time.time):
    clean_name = _clean_name(name)
    clean_scope = _clean_scope(scope)
    clean_aut = _clean_autonomy(autonomy)
    with _locked(paths):
        items = load(paths)["items"]
        active = [x for x in items if x["id"] != DEFAULT_SESSION and not x.get("archived")]
        if len(active) >= MAX_SESSIONS:
            raise SessionError("at most %d active sessions are allowed; archive one first" % MAX_SESSIONS)
        existing_ids = {x["id"] for x in items}
        if session_id is not None:
            sid = normalize_id(session_id, allow_default=False)
            if sid == DEFAULT_SESSION or sid in _RESERVED:
                raise SessionError("session id %r is reserved" % (sid,))
            if sid in existing_ids:
                raise SessionError("session %r already exists" % (sid,))
        else:
            base = slugify(clean_name)
            sid, n = base, 2
            while sid in existing_ids or sid in _RESERVED:
                suffix = "-%d" % n
                sid = base[:32 - len(suffix)] + suffix
                n += 1
        entry = {
            "id": sid,
            "name": clean_name,
            "scope": clean_scope,
            "autonomy": clean_aut,
            "created": float(clock()),
            "archived": False,
        }
        pathsmod.private_dir(os.path.join(paths.state, "sessions"))
        pathsmod.private_dir(session_dir(paths, sid))
        items.append(entry)
        _save(paths, items)
        return entry


def update(paths, sid, name=None, scope=None, autonomy=...):
    sid = normalize_id(sid)
    if sid == DEFAULT_SESSION:
        raise SessionError("the default session cannot be renamed or rescoped")
    with _locked(paths):
        items = load(paths)["items"]
        target = next((x for x in items if x["id"] == sid), None)
        if target is None:
            raise SessionError("no session %r" % (sid,))
        if name is not None:
            target["name"] = _clean_name(name)
        if scope is not None:
            target["scope"] = _clean_scope(scope)
        if autonomy is not ...:
            target["autonomy"] = _clean_autonomy(autonomy)
        _save(paths, items)
        return dict(target)


def archive(paths, sid, archived=True, clock=time.time):
    sid = normalize_id(sid)
    if sid == DEFAULT_SESSION:
        raise SessionError("the default session cannot be archived")
    with _locked(paths):
        items = load(paths)["items"]
        target = next((x for x in items if x["id"] == sid), None)
        if target is None:
            raise SessionError("no session %r" % (sid,))
        target["archived"] = bool(archived)
        _save(paths, items)
        res = dict(target)
    if archived:
        # Pause any active automations bound to this session so archived sessions do not get woken by crons
        try:
            from . import automations
            def _pause_bound(d):
                for item in d.get("items") or []:
                    if item.get("session") == sid and item.get("state") == "active":
                        automations.set_state(d, item["id"], "pause", float(clock()), who="archive:" + sid)
            automations.update(paths, _pause_bound)
        except Exception:
            pass
    return res


def clear_conversation(paths, sid=DEFAULT_SESSION, clock=time.time):
    """Start a fresh conversation in `sid` (writes `{"since": now}`, dropping the notes; the session of the model is closed by the service, that sees another `since`)."""
    sid = normalize_id(sid)
    if sid != DEFAULT_SESSION:
        if get(paths, sid) is None:
            raise SessionError("no session %r" % (sid,))
        pathsmod.private_dir(os.path.join(paths.state, "sessions"))
        pathsmod.private_dir(session_dir(paths, sid))
    else:
        pathsmod.private_dir(paths.state)
    p = conversation_path(paths, sid)
    ipc.write_json(p, {"since": float(clock())})
    return p


def ensure_session_dir(paths, sid):
    sid = normalize_id(sid)
    if sid == DEFAULT_SESSION:
        return pathsmod.private_dir(paths.state)
    pathsmod.private_dir(os.path.join(paths.state, "sessions"))
    return pathsmod.private_dir(session_dir(paths, sid))
