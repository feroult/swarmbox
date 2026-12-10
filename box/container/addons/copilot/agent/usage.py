"""GitHub Copilot CLI's usage adapter (docs/agents-design.md 3.2, docs/usage.md): the event log of each session,
$COPILOT_HOME/session-state/<session>/events.jsonl (default ~/.copilot). Each event log is a source.

copilot writes one `session.usage_record` event per model call (measured with 1.0.124): its `usage` has the model, `inputTokens`
(counting the cache reads and writes, `cacheReadTokens` and `cacheWriteTokens`) and `outputTokens` (counting the reasoning,
`reasoningTokens` is their part of them). A record is one such event, and its id is the event's. The session's folder and branch are in
workspace.yaml beside the log (`cwd:`, `branch:`), else the folder in its `session.start` event.
A model is named as its vendor's prices name it: copilot writes Claude's versions with a dot (claude-sonnet-5.5 for claude-sonnet-5-5), and
a `-fast` tail is fast mode. What copilot itself bills (AI credits, premium requests) is not a price list: the cost shown is the vendor's
list price of the same tokens, as for the other agents; a model with no public list price (copilot's own `auto` routes to MAI models)
shows none. Best effort: an unreadable file or line is skipped. Loaded by the agent registry (swarmbox_agents.hook); standard library only.
"""
import json
import os
import re

CLAUDE_DOT_RE = re.compile(r"^(claude-[a-z]+-\d+)\.(\d+)$")


def _root(home, env):
    return os.path.join(env.get("COPILOT_HOME") or os.path.join(home, ".copilot"), "session-state")


def sources(home, env):
    """The events.jsonl of every session"""
    root = _root(home, env)
    try:
        sessions = os.listdir(root)
    except OSError:
        return []
    return sorted(p for p in (os.path.join(root, s, "events.jsonl") for s in sessions) if os.path.isfile(p))


def _workspace(sdir):
    """cwd and branch of workspace.yaml (one `key: value` per line: only those two are read)"""
    out = {}
    try:
        with open(os.path.join(sdir, "workspace.yaml"), encoding="utf-8") as f:
            for line in f:
                key, sep, value = line.partition(":")
                if sep and key in ("cwd", "branch"):
                    out[key] = value.strip().strip("'\"")
    except (OSError, ValueError):
        pass
    return out


def _model(name):
    """(the vendor's id, fast mode) of copilot's name for a model"""
    fast = name.endswith("-fast")
    if fast:
        name = name[:-len("-fast")]
    m = CLAUDE_DOT_RE.match(name)
    return ("%s-%s" % m.groups() if m else name), fast


def _n(row, key):
    v = row.get(key)
    return v if isinstance(v, int) and not isinstance(v, bool) and v > 0 else 0


def records(source, home, env):
    """{id, session, cwd, branch, model, ts, input, output, cache_read, cache_write_5m, speed} of every model call of one session"""
    sdir = os.path.dirname(source)
    ws = _workspace(sdir)
    session, cwd = os.path.basename(sdir), ws.get("cwd", "")
    try:
        f = open(source, encoding="utf-8")
    except OSError:
        return
    with f:
        for line in f:
            try:
                ev = json.loads(line)
            except ValueError:
                continue
            if not isinstance(ev, dict) or not isinstance(ev.get("data"), dict):
                continue
            if ev.get("type") == "session.start" and not cwd:
                ctx = ev["data"].get("context")
                cwd = ctx.get("cwd", "") if isinstance(ctx, dict) and isinstance(ctx.get("cwd"), str) else ""
                continue
            if ev.get("type") != "session.usage_record" or not isinstance(ev.get("id"), str):
                continue
            u = ev["data"].get("usage")
            if not isinstance(u, dict) or not isinstance(u.get("model"), str) or not u["model"]:
                continue
            inp, out = _n(u, "inputTokens"), _n(u, "outputTokens")
            read, write = min(_n(u, "cacheReadTokens"), inp), _n(u, "cacheWriteTokens")
            if not (inp or out):
                continue
            model, fast = _model(u["model"])
            rec = {"id": ev["id"], "session": session, "cwd": cwd, "model": model, "ts": ev.get("timestamp"),
                   "input": max(inp - read - write, 0), "output": out, "cache_read": read, "cache_write_5m": min(write, inp - read)}
            if ws.get("branch"):
                rec["branch"] = ws["branch"]
            if fast:
                rec["speed"] = "fast"
            yield rec
