"""Codex's token usage for swarmbox-usage (docs/agents-design.md 3.2, docs/usage.md): the rollouts of its sessions,
$CODEX_HOME/sessions/**/rollout-*.jsonl (default ~/.codex/sessions).

A rollout carries the session's running total (`token_count` events, `info.total_token_usage`): a record is its growth since the event
before (the same total again adds nothing). Its `input_tokens` include the cached ones, which become `cache_read` here. The folder is the
`session_meta`'s cwd, the model the latest `turn_context`'s. Best effort: an unreadable file or line is skipped. Loaded by the agent
registry (swarmbox_agents.hook); standard library only.
"""
import json
import os

FIELDS = ("input_tokens", "cached_input_tokens", "output_tokens")


def _rollouts(root):
    for dirpath, _dirs, files in os.walk(root):
        for name in sorted(files):
            if name.startswith("rollout-") and name.endswith(".jsonl"):
                yield os.path.join(dirpath, name)


def records(home, env):
    """[{session, cwd, branch, model, ts, speed, input, output, cache_read, cache_write_5m, cache_write_1h}] of every growth"""
    root = os.path.join(env.get("CODEX_HOME") or os.path.join(home, ".codex"), "sessions")
    for path in sorted(_rollouts(root)):
        session = cwd = model = ""
        prev = dict.fromkeys(FIELDS, 0)
        try:
            f = open(path, encoding="utf-8", errors="replace")
        except OSError:
            continue
        with f:
            for line in f:
                if not ('"session_meta"' in line or '"turn_context"' in line or '"token_count"' in line):
                    continue
                try:
                    row = json.loads(line)
                except ValueError:
                    continue
                p = row.get("payload") if isinstance(row, dict) else None
                if not isinstance(p, dict):
                    continue
                if row.get("type") == "session_meta":
                    session = p.get("id") or p.get("session_id") or session
                    cwd = cwd or p.get("cwd") or ""
                elif row.get("type") == "turn_context":
                    model = p.get("model") or model
                    cwd = cwd or p.get("cwd") or ""
                elif p.get("type") == "token_count" and isinstance(p.get("info"), dict):
                    total = p["info"].get("total_token_usage")
                    if not isinstance(total, dict):
                        continue
                    now = {k: int(total.get(k) or 0) for k in FIELDS}
                    d = {k: now[k] - prev[k] for k in FIELDS}
                    if d["input_tokens"] < 0 or d["output_tokens"] < 0:   # a total that started again: count it from zero
                        d = now
                    prev = now
                    if not any(d.values()):
                        continue
                    cached = max(d["cached_input_tokens"], 0)
                    yield {"session": session or os.path.basename(path), "cwd": cwd, "branch": "", "model": model,
                           "ts": row.get("timestamp"), "speed": "", "input": max(d["input_tokens"] - cached, 0),
                           "output": d["output_tokens"], "cache_read": cached, "cache_write_5m": 0, "cache_write_1h": 0}
