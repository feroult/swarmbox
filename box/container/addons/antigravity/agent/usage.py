"""Antigravity CLI's (agy) usage adapter (docs/agents-design.md 3.2, docs/usage.md): one record per model response of its
conversations, ~/.gemini/antigravity-cli/conversations/<conversation id>.db (SQLite, one per conversation). Each database is a source.

The format is agy's own and undocumented (protobuf blobs, read here without a schema): measured with agy 1.5 against the `usage` of
`agy -p ... --output-format json`. A row of `steps` with step_type 15 is a model response; its `metadata` holds the time it started
(field 1: seconds, nanos) and its usage (field 9: 2 input, 3 output, 5 cache read, 9 thinking, 7 response id). Input does not include
the cache reads; thinking is billed as output, so it counts there. The model's name is in `gen_metadata` (field 1.19, else 3.28 with
the effort level after it, which is dropped from either). The folder and branch are the first workspace of `trajectory_metadata_blob` (field 1: 1
the folder as a file:// URI, 3 its repository, 4 the branch; the first one in a repository, so not the digest's folder the launcher adds), else the `workspace` of the conversation in agy's prompt history. A record's id is the
conversation and the step. Anything that does not read as expected is skipped: a newer agy that changed the format gives no records,
which `swarmbox-usage --check` (and swarmbox-doctor) reports. Loaded by the agent registry (swarmbox_agents.hook); standard library only.
"""
import json
import os
import re
import sqlite3
from urllib.parse import unquote, urlparse

MODEL_RESPONSE = 15
EFFORT_RE = re.compile(r"-(?:minimal|low|medium|high|xhigh|max)$")


def _dir(home):
    return os.path.join(home, ".gemini", "antigravity-cli")


def sources(home, env):
    """The conversations, every *.db of agy's conversations folder."""
    d = os.path.join(_dir(home), "conversations")
    try:
        return sorted(os.path.join(d, n) for n in os.listdir(d) if n.endswith(".db"))
    except OSError:
        return []


def _varint(b, i):
    r = s = 0
    while True:
        if i >= len(b):
            raise ValueError("truncated")
        x = b[i]
        i += 1
        r |= (x & 0x7F) << s
        s += 7
        if x < 0x80:
            return r, i


def fields(b):
    """{field number: [values]} of one protobuf message: an int for a varint, bytes for a length-delimited field; ValueError when b is
    not a whole message."""
    out = {}
    i = 0
    b = b or b""
    while i < len(b):
        key, i = _varint(b, i)
        num, wire = key >> 3, key & 7
        if num == 0:
            raise ValueError("field 0")
        if wire == 0:
            v, i = _varint(b, i)
        elif wire == 2:
            n, i = _varint(b, i)
            if i + n > len(b):
                raise ValueError("truncated")
            v, i = b[i:i + n], i + n
        elif wire == 1:
            v, i = b[i:i + 8], i + 8
        elif wire == 5:
            v, i = b[i:i + 4], i + 4
        else:
            raise ValueError("wire type %d" % wire)
        out.setdefault(num, []).append(v)
    return out


def _first(msg, num, kind):
    for v in msg.get(num, []):
        if isinstance(v, kind):
            return v
    return None


def _text(v):
    try:
        return v.decode("utf-8") if isinstance(v, bytes) else ""
    except UnicodeDecodeError:
        return ""


def _model_names(con):
    """{model enum: name} from the conversation's generator metadata, and the name of the last one (for a response whose enum has none)."""
    names, last = {}, ""
    for (data,) in con.execute("SELECT data FROM gen_metadata ORDER BY idx"):
        try:
            top = fields(data)
            gen = fields(_first(top, 1, bytes) or b"")
            enum = _first(fields(_first(gen, 4, bytes) or b""), 1, int)
            name = EFFORT_RE.sub("", _text(_first(gen, 19, bytes)) or _text(_first(fields(_first(top, 3, bytes) or b""), 28, bytes)))
        except ValueError:
            continue
        if name:
            last = name
            if enum is not None:
                names[enum] = name
    return names, last


def _workspace(con):
    """The conversation's folder and branch: its first workspace in a git repository (field 3, the repository, is not empty), else its
    first one. The folders the launcher adds (the repository digest, CONTEXT_ARGS) are in no repository."""
    found = []
    for (data,) in con.execute("SELECT data FROM trajectory_metadata_blob"):
        try:
            spaces = [fields(v) for v in fields(data).get(1, []) if isinstance(v, bytes)]
        except ValueError:
            continue
        for ws in spaces:
            uri = _text(_first(ws, 1, bytes))
            if uri.startswith("file://"):
                found.append((bool(_first(ws, 3, bytes)), unquote(urlparse(uri).path), _text(_first(ws, 4, bytes))))
    for in_git, path, branch in sorted(found, key=lambda w: not w[0]):
        return path, branch
    return "", ""


def _history_workspace(home, conversation):
    try:
        with open(os.path.join(_dir(home), "history.jsonl"), encoding="utf-8", errors="replace") as f:
            for line in f:
                if conversation in line:
                    try:
                        row = json.loads(line)
                    except ValueError:
                        continue
                    if row.get("conversationId") == conversation and row.get("workspace"):
                        return row["workspace"]
    except OSError:
        pass
    return ""


def records(source, home, env):
    """{id, session, cwd, branch, model, ts, input, output, cache_read} of each model response of one conversation"""
    conversation = os.path.splitext(os.path.basename(source))[0]
    try:
        con = sqlite3.connect("file:%s?mode=ro" % source, uri=True, timeout=2.0)
    except sqlite3.Error:
        return
    try:
        names, last = _model_names(con)
        cwd, branch = _workspace(con)
        if not cwd:
            cwd = _history_workspace(home, conversation)
        rows = con.execute("SELECT idx, metadata FROM steps WHERE step_type = ? ORDER BY idx", (MODEL_RESPONSE,)).fetchall()
    except sqlite3.Error:
        return
    finally:
        con.close()
    for idx, meta in rows:
        try:
            top = fields(meta)
            when = fields(_first(top, 1, bytes) or b"")
            u = fields(_first(top, 9, bytes) or b"")
        except ValueError:
            continue
        seconds = _first(when, 1, int)
        if not u or seconds is None:
            continue
        num = lambda k: _first(u, k, int) or 0  # noqa: E731
        enum = _first(u, 1, int)
        yield {"id": "%s:%d" % (conversation, idx), "session": conversation, "cwd": cwd, "branch": branch,
               "model": names.get(enum) or last or ("agy-model-%s" % enum if enum is not None else ""),
               "ts": seconds + (_first(when, 2, int) or 0) / 1e9,
               "input": num(2), "output": num(3) + num(9), "cache_read": num(5)}
