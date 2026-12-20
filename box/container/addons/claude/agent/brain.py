"""The sysop brain adapter of Claude Code (docs/sysop-design.md, "Adapters").

Loaded by the agent registry (swarmbox_agents.hook("claude", "brain")).
Self-contained, standard library only, no dependency on swarmbox_sysop.

Interface:
  FORMAT        the BRAIN_FORMAT identifier ("claude-stream-json")
  MODELS        recommended model presets for the Web Studio
  adapter(opts) returns a BrainAdapter instance for Claude Code
"""
import json
import re

FORMAT = "claude-stream-json"
MCP_PREFIX = "mcp__sysop__"
MODELS = ("haiku", "sonnet", "opus")
MAX_TEXT = 20000

_MCP_TOOL_RE = re.compile(r"^mcp__sysop__([A-Za-z_][A-Za-z0-9_]*)$")
_NO_SUCH_TOOL = re.compile(r"No such tool available", re.I)
_QUOTA_UNTIL = re.compile(r"\|(\d{9,11})\b")


def _cut(s):
    s = s if isinstance(s, str) else ""
    return s if len(s) <= MAX_TEXT else s[:MAX_TEXT]


def _small(args):
    if not isinstance(args, dict):
        return {}
    return {
        str(k)[:40]: (
            _cut(v)[:2000] if isinstance(v, str)
            else v if isinstance(v, (int, float, bool)) or v is None
            else str(v)[:300]
        )
        for k, v in list(args.items())[:8]
    }


def _fn(name):
    """The sysop's own name of a tool the CLI prefixes (mcp__sysop__run -> run); None for any other tool."""
    m = _MCP_TOOL_RE.match(str(name or ""))
    return m.group(1) if m else None


def partial_json_string(text, field):
    """The value of the string `field` in a JSON object that may end anywhere: what is decoded so far."""
    m = re.search(r'"%s"\s*:\s*"' % re.escape(field), text or "")
    if not m:
        return ""
    s, i, out = text, m.end(), []
    esc = {"n": "\n", "t": "\t", "r": "\r", "b": "\b", "f": "\f"}
    while i < len(s):
        c = s[i]
        if c == '"':
            break
        if c != "\\":
            out.append(c)
            i += 1
            continue
        if i + 1 >= len(s):
            break
        e = s[i + 1]
        if e == "u":
            h = s[i + 2:i + 6]
            if not re.match(r"^[0-9a-fA-F]{4}$", h):
                break
            code = int(h, 16)
            if 0xD800 <= code <= 0xDBFF:
                lo = re.match(r"^\\u([0-9a-fA-F]{4})", s[i + 6:i + 12])
                if not lo:
                    break
                out.append((chr(code) + chr(int(lo.group(1), 16))).encode("utf-16", "surrogatepass").decode("utf-16"))
                i += 12
                continue
            out.append(chr(code))
            i += 6
            continue
        out.append(esc.get(e, e))
        i += 2
    return "".join(out)


class ClaudeStreamAdapter:
    """Claude Code's `--output-format stream-json --include-partial-messages --verbose`.

    Partial messages give the deltas; complete `assistant` messages fill in what a stream without
    them (or a fake) did not show; the `result` event gives usage and denials.
    """

    LIVE = {"say": ("say.delta", "text"), "done": ("reply.delta", "summary")}

    def __init__(self):
        self.session_id = ""
        self.result = {}
        self.assistant_text = ""
        self.tail = []
        self.msg = 0
        self.blocks = {}         # index -> {kind, id, fn, buf, sent}
        self.seen = set()        # tool-use ids and text blocks already shown through partial messages
        self.last_text = ""
        self.others = {}         # tool-use id -> name, of calls to a tool that is not the sysop's (a bare `schedule`)
        self.refused = []        # names of those the CLI refused as unknown ("No such tool available"), in order

    def _keep(self, line):
        self.tail.append(line[:500])
        del self.tail[:-20]

    def _block_id(self, idx):
        return "m%d.%d" % (self.msg, idx)

    def feed(self, line):
        if not line.startswith("{"):
            self._keep(line)
            return []
        try:
            ev = json.loads(line)
        except ValueError:
            self._keep(line)
            return []
        if not isinstance(ev, dict):
            return []
        out = []
        sid = ev.get("session_id")
        if isinstance(sid, str) and sid.strip() and sid.strip() != self.session_id:
            self.session_id = sid.strip()
            out.append(("session", {"id": self.session_id}))
        t = ev.get("type")
        if t == "stream_event" and isinstance(ev.get("event"), dict):
            out += self._stream(ev["event"])
        elif t == "assistant":
            out += self._assistant(ev.get("message"))
        elif t == "user":
            self._results(ev.get("message"))
        elif t == "result":
            self.result = ev
            out.append(("usage", {"turns": ev.get("num_turns"), "cost": ev.get("total_cost_usd")}))
            for d in ev.get("permission_denials") or []:
                if isinstance(d, dict):
                    out.append(("denied", {"fn": str(d.get("tool_name") or "")[:80]}))
            if not self.assistant_text and isinstance(ev.get("result"), str):
                self.assistant_text = ev["result"].strip()[-MAX_TEXT:]
        return out

    def _stream(self, inner):
        it = inner.get("type")
        idx = inner.get("index") if isinstance(inner.get("index"), int) else 0
        if it == "message_start":
            self.msg += 1
            self.blocks = {}
            return []
        if it == "content_block_start":
            cb = inner.get("content_block") if isinstance(inner.get("content_block"), dict) else {}
            ct = cb.get("type")
            if ct == "text":
                b = {"kind": "text", "id": self._block_id(idx), "buf": cb.get("text") or ""}
                self.blocks[idx] = b
                self.seen.add(b["id"])
                return [("text.delta", {"block": b["id"], "text": b["buf"]})] if b["buf"] else []
            if ct in ("thinking", "redacted_thinking"):
                b = {"kind": "thinking", "id": self._block_id(idx)}
                self.blocks[idx] = b
                return [("thinking", {"block": b["id"], "state": "started"})]
            if ct == "tool_use":
                fn = _fn(cb.get("name"))
                tid = str(cb.get("id") or self._block_id(idx))
                self.seen.add(tid)
                if fn is None:
                    self.blocks[idx] = {"kind": "other", "id": tid}
                    self.others[tid] = str(cb.get("name") or "")[:80]
                    return []
                kind = fn if fn in self.LIVE else "action"
                self.blocks[idx] = {"kind": kind, "id": tid, "fn": fn, "buf": "", "sent": ""}
                return [("action.start", {"block": tid, "fn": fn})]
            return []
        b = self.blocks.get(idx)
        if b is None:
            return []
        if it == "content_block_delta" and isinstance(inner.get("delta"), dict):
            d = inner["delta"]
            if b["kind"] == "text" and d.get("type") == "text_delta" and isinstance(d.get("text"), str):
                b["buf"] += d["text"]
                return [("text.delta", {"block": b["id"], "text": d["text"]})]
            if b["kind"] not in ("text", "thinking", "other") and d.get("type") == "input_json_delta" and isinstance(d.get("partial_json"), str):
                b["buf"] += d["partial_json"]
                if b["kind"] in self.LIVE:
                    typ, field = self.LIVE[b["kind"]]
                    now = partial_json_string(b["buf"], field)
                    if now.startswith(b["sent"]) and len(now) > len(b["sent"]):
                        new, b["sent"] = now[len(b["sent"]):], now
                        return [(typ, {"block": b["id"], "text": new})]
            return []
        if it == "content_block_stop":
            if b["kind"] == "text":
                self.last_text = b["buf"]
                self.assistant_text = b["buf"].strip()[-MAX_TEXT:] or self.assistant_text
                return [("text", {"block": b["id"], "text": _cut(b["buf"])})]
            if b["kind"] == "thinking":
                return [("thinking", {"block": b["id"], "state": "ended"})]
            if b["kind"] not in ("other",):
                try:
                    args = json.loads(b["buf"]) if b["buf"].strip() else {}
                except ValueError:
                    args = {}
                return [("action.args", {"block": b["id"], "fn": b["fn"], "args": _small(args)})]
        return []

    def _results(self, msg):
        content = msg.get("content") if isinstance(msg, dict) else None
        for c in content if isinstance(content, list) else []:
            if not (isinstance(c, dict) and c.get("type") == "tool_result" and c.get("is_error")):
                continue
            body = c.get("content")
            text = (
                body if isinstance(body, str)
                else " ".join(str(b.get("text") or "") for b in body if isinstance(b, dict))
                if isinstance(body, list) else ""
            )
            name = self.others.pop(str(c.get("tool_use_id") or ""), None)
            if name is not None and _NO_SUCH_TOOL.search(text):
                self.refused.append(name)

    def _assistant(self, msg):
        content = msg.get("content") if isinstance(msg, dict) else None
        if not isinstance(content, list):
            return []
        out = []
        texts = []
        for c in content:
            if not isinstance(c, dict):
                continue
            if c.get("type") == "text" and isinstance(c.get("text"), str) and c["text"]:
                texts.append(c["text"])
            if c.get("type") == "tool_use":
                tid = str(c.get("id") or "")
                fn = _fn(c.get("name"))
                if fn is None and tid:
                    self.others[tid] = str(c.get("name") or "")[:80]
                if fn is None or (tid and tid in self.seen):
                    continue
                self.seen.add(tid)
                out.append(("action.start", {"block": tid, "fn": fn}))
                out.append(("action.args", {"block": tid, "fn": fn, "args": _small(c.get("input"))}))
        if texts:
            joined = "\n".join(texts)
            self.assistant_text = joined.strip()[-MAX_TEXT:]
            if joined != self.last_text and not any(b.get("kind") == "text" for b in self.blocks.values()):
                bid = "m%d.full" % self.msg
                out.append(("text", {"block": bid, "text": _cut(joined)}))
            self.last_text = joined
        return out


class ClaudeBrainAdapter:
    """BrainAdapter for Claude Code (`--input-format stream-json --output-format stream-json`)."""

    name = FORMAT
    supports_resident = True
    supports_live_steer = True
    supports_tool_use_id = True
    requires_done = True
    mcp_prefix = MCP_PREFIX
    models = MODELS

    def tool_instructions(self, tools):
        tool_names = ", ".join("`" + self.mcp_prefix + t + "`" for t in tools)
        return (
            "Your tools, by the exact names you call them: %s. This prompt names them without the `%s` prefix; "
            "always call the full name (`%sschedule`, never `schedule`): a bare name is refused and does nothing."
            % (tool_names, self.mcp_prefix, self.mcp_prefix)
        )

    def retry_note(self, names):
        return (
            "[note from the host: your calls to %s failed with \"No such tool available\" and did nothing, because you called them by their "
            "bare names. Call tools by their full names: %s<name> (here %s). Your other calls of this goal stand. Finish the goal now, and "
            "end with %sdone.]"
            % (", ".join(names), self.mcp_prefix, ", ".join(self.mcp_prefix + n for n in names), self.mcp_prefix)
        )

    def is_resident(self, words):
        for i, w in enumerate(words):
            if w == "--input-format=stream-json" or (w == "--input-format" and words[i + 1:i + 2] == ["stream-json"]):
                return True
        return False

    def format_goal(self, prompt, context=None):
        text = "%s\n\n%s" % (context, prompt) if context else str(prompt)
        return {"type": "user", "message": {"role": "user", "content": [{"type": "text", "text": text}]}}

    def encode_input(self, obj):
        if isinstance(obj, str):
            return (obj.rstrip("\n") + "\n").encode("utf-8")
        return (json.dumps(obj, ensure_ascii=False) + "\n").encode("utf-8")

    def format_interrupt(self):
        return {"type": "control_request", "request_id": "sysop-stop", "request": {"subtype": "interrupt"}}

    def is_turn_end(self, ev):
        return isinstance(ev, dict) and ev.get("type") == "result"

    def extract_session_id(self, ev):
        if not isinstance(ev, dict) or ev.get("type") != "system" or ev.get("subtype") != "init":
            return None
        sid = ev.get("session_id")
        return sid.strip() if isinstance(sid, str) and sid.strip() else None

    def extract_result(self, ev, stream_adapter=None):
        ev = ev if isinstance(ev, dict) else {}
        text = str(ev.get("result") or "")
        is_error = bool(ev.get("is_error"))
        subtype = str(ev.get("subtype") or "")
        error_kind = "max_turns" if subtype == "error_max_turns" else ("error" if is_error else "")
        m = _QUOTA_UNTIL.search(text)
        return {
            "turns": ev.get("num_turns"),
            "cost": ev.get("total_cost_usd") if isinstance(ev.get("total_cost_usd"), (int, float)) else None,
            "text": text,
            "is_error": is_error,
            "error_kind": error_kind,
            "error_text": text or subtype,
            "quota_until": int(m.group(1)) if m else None,
        }

    def extract_tool_use_id(self, meta):
        if not isinstance(meta, dict):
            return None
        val = meta.get("claudecode/toolUseId")
        return val if isinstance(val, str) and val else None

    def stream_adapter(self):
        return ClaudeStreamAdapter()


def adapter(opts=None):
    """Return a ClaudeBrainAdapter instance (agent/brain.py hook entry point)."""
    return ClaudeBrainAdapter()
