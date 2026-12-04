"""OpenCode's usage adapter (docs/agents-design.md 3.2, docs/usage.md): one record per assistant message of its sessions, in the SQLite
~/.local/share/opencode/opencode.db (XDG_DATA_HOME), the one source.

OpenCode 2.3 keeps each message in `session_message` (`data`, JSON: `tokens` {input, output, reasoning, cache: {read, write}}, `model`
{id}, `time` {created} in milliseconds) and the session's folder in `session_v2.directory`. Input does not include the cache reads;
reasoning is billed as output, so it counts there; a cache write is taken as a 5-minute one. The record's id is the message's. Best
effort: a missing file, a changed format or a locked database gives no records. Loaded by the agent registry (swarmbox_agents.hook);
standard library only.
"""
import json
import os
import sqlite3


def db_path(home, env):
    data = env.get("XDG_DATA_HOME") or os.path.join(home, ".local", "share")
    return os.path.join(data, "opencode", "opencode.db")


def sources(home, env):
    path = db_path(home, env)
    return [path] if os.path.isfile(path) else []


def records(source, home, env):
    """{id, session, cwd, model, ts, input, output, cache_read, cache_write_5m} of each assistant message"""
    try:
        con = sqlite3.connect("file:%s?mode=ro" % source, uri=True, timeout=2.0)
    except sqlite3.Error:
        return
    try:
        rows = con.execute(
            "SELECT m.id, m.session_id, m.time_created, m.data, s.directory FROM session_message m "
            "JOIN session_v2 s ON s.id = m.session_id WHERE m.type = 'assistant'").fetchall()
    except sqlite3.Error:
        return
    finally:
        con.close()
    for mid, session, created, data, directory in rows:
        try:
            d = json.loads(data)
        except ValueError:
            continue
        tk = d.get("tokens") if isinstance(d, dict) else None
        if not isinstance(tk, dict):
            continue
        cache = tk.get("cache") if isinstance(tk.get("cache"), dict) else {}
        model = d.get("model") if isinstance(d.get("model"), dict) else {}
        when = d.get("time") if isinstance(d.get("time"), dict) else {}
        ms = when.get("created") or created
        yield {"id": mid, "session": session, "cwd": directory or "", "model": model.get("id") or d.get("modelID") or "",
               "ts": ms / 1000.0 if isinstance(ms, (int, float)) else None,
               "input": int(tk.get("input") or 0), "output": int(tk.get("output") or 0) + int(tk.get("reasoning") or 0),
               "cache_read": int(cache.get("read") or 0), "cache_write_5m": int(cache.get("write") or 0)}
