"""Grok's usage adapter (docs/agents-design.md 3.2, docs/usage.md): the usage file of each session,
$GROK_HOME/sessions/<folder>/<session>/usage.json (default ~/.grok/sessions). Each usage file is a source.

grok writes no record per model request to disk: usage.json keeps the session's totals and one row per turn (`turns`), each that turn's
growth, split by model (`modelUsage`). A record is one model's part of one turn, and its id is the session, the turn number and the model
(a turn keeps its number when the file is written again). Its `inputTokens` include the cache reads (`cachedReadTokens`), which become
`cache_read` here; its `outputTokens` include the reasoning (`reasoningTokens` is their part of them). The folder is the session folder's
parent, the working folder URL-encoded (`%2Fhome%2Fagent%2Fx`), or for a long one a short name with the folder in its `.cwd` file.
Best effort: an unreadable file or row is skipped. Loaded by the agent registry (swarmbox_agents.hook); standard library only.
"""
import json
import os
import urllib.parse


def _root(home, env):
    return os.path.join(env.get("GROK_HOME") or os.path.join(home, ".grok"), "sessions")


def sources(home, env):
    """The usage.json of every session (a subagent's session, deeper down, is counted in its parent's turns)."""
    out, root = [], _root(home, env)
    try:
        folders = os.listdir(root)
    except OSError:
        return out
    for d in folders:
        try:
            sessions = os.listdir(os.path.join(root, d))
        except OSError:
            continue
        for s in sessions:
            p = os.path.join(root, d, s, "usage.json")
            if os.path.isfile(p):
                out.append(p)
    return sorted(out)


def _cwd(folder):
    """The working folder a sessions folder stands for: its URL-decoded name, else its .cwd file"""
    name = urllib.parse.unquote(os.path.basename(folder))
    if name.startswith("/"):
        return name
    try:
        with open(os.path.join(folder, ".cwd"), encoding="utf-8") as f:
            return f.read().strip()
    except (OSError, ValueError):
        return ""


def _n(row, key):
    v = row.get(key)
    return v if isinstance(v, int) and not isinstance(v, bool) and v > 0 else 0


def records(source, home, env):
    """{id, session, cwd, model, ts, input, output, cache_read} of every model's part of every turn of one session"""
    try:
        with open(source, encoding="utf-8") as f:
            doc = json.load(f)
    except (OSError, ValueError):
        return
    if not isinstance(doc, dict) or not isinstance(doc.get("turns"), list):
        return
    sdir = os.path.dirname(source)
    session = doc.get("sessionId") if isinstance(doc.get("sessionId"), str) and doc.get("sessionId") else os.path.basename(sdir)
    cwd = _cwd(os.path.dirname(sdir))
    summary = doc.get("session") if isinstance(doc.get("session"), dict) else {}
    for turn in doc["turns"]:
        if not isinstance(turn, dict) or not isinstance(turn.get("turnNumber"), int):
            continue
        parts = turn.get("modelUsage")
        if not isinstance(parts, dict) or not parts:
            # a turn without its split by model: all of it on the turn's (or the session's) main model
            model = turn.get("primaryModelId") or summary.get("primaryModelId") or ""
            parts = {model: turn} if isinstance(model, str) else {}
        for model, row in parts.items():
            if not isinstance(row, dict):
                continue
            inp, out, cached = _n(row, "inputTokens"), _n(row, "outputTokens"), _n(row, "cachedReadTokens")
            if not (inp or out):
                continue
            yield {"id": "%s:%d:%s" % (session, turn["turnNumber"], model), "session": session, "cwd": cwd, "model": model,
                   "ts": turn.get("endedAt") or doc.get("updatedAt"), "input": max(inp - cached, 0), "output": out,
                   "cache_read": min(cached, inp)}
