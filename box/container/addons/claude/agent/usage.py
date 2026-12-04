"""Claude Code's token usage for swarmbox-usage (docs/agents-design.md 3.2, docs/usage.md): one record per assistant message of its
session transcripts, $CLAUDE_CONFIG_DIR/projects/**/*.jsonl (default ~/.claude/projects).

A message split into several lines (one per content block), or copied into the transcript of a resumed session, repeats its `usage`: it
counts once, by message id. A session belongs to the first folder (`cwd`) its transcript names. `<synthetic>` messages are written by
Claude Code itself, without a request: skipped. Best effort: an unreadable file or line is skipped. Loaded by the agent registry
(swarmbox_agents.hook); standard library only.
"""
import json
import os


def _jsonl_files(root):
    for dirpath, _dirs, files in os.walk(root):
        for name in sorted(files):
            if name.endswith(".jsonl"):
                yield os.path.join(dirpath, name)


def records(home, env):
    """[{session, cwd, branch, model, ts, speed, geo, web_search, input, output, cache_read, cache_write_5m, cache_write_1h}] of every
    message (geo: its `inference_geo`; web_search: its server-side web searches, billed apart)"""
    root = os.path.join(env.get("CLAUDE_CONFIG_DIR") or os.path.join(home, ".claude"), "projects")
    seen = set()
    for path in sorted(_jsonl_files(root)):
        session = os.path.splitext(os.path.basename(path))[0]
        cwd = branch = ""
        try:
            f = open(path, encoding="utf-8", errors="replace")
        except OSError:
            continue
        with f:
            for line in f:
                # parse only the lines that matter: the first with a cwd, and those with a usage (most of a transcript is neither)
                if not ('"usage"' in line or (not cwd and '"cwd"' in line)):
                    continue
                try:
                    row = json.loads(line)
                except ValueError:
                    continue
                if not isinstance(row, dict):
                    continue
                if not cwd and row.get("cwd"):
                    cwd, branch = row["cwd"], row.get("gitBranch") or ""
                    session = row.get("sessionId") or session
                msg = row.get("message")
                if not isinstance(msg, dict) or not isinstance(msg.get("usage"), dict):
                    continue
                model = msg.get("model") or ""
                if model.startswith("<"):
                    continue
                key = msg.get("id") or row.get("requestId") or row.get("uuid")
                if key in seen:
                    continue
                seen.add(key)
                u = msg["usage"]
                written = int(u.get("cache_creation_input_tokens") or 0)
                split = u.get("cache_creation") if isinstance(u.get("cache_creation"), dict) else {}
                one_hour = min(int(split.get("ephemeral_1h_input_tokens") or 0), written)
                yield {"session": session, "cwd": cwd, "branch": branch, "model": model, "ts": row.get("timestamp"),
                       "speed": u.get("speed") or "", "geo": u.get("inference_geo") or "",
                       "web_search": int((u.get("server_tool_use") if isinstance(u.get("server_tool_use"), dict) else {}).get("web_search_requests") or 0),
                       "input": int(u.get("input_tokens") or 0),
                       "output": int(u.get("output_tokens") or 0), "cache_read": int(u.get("cache_read_input_tokens") or 0),
                       "cache_write_5m": written - one_hour, "cache_write_1h": one_hour}
