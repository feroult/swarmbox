"""The live log of a goal (docs/sysop-design.md, "Streaming"): one JSON line per event in goals/<id>/events.jsonl, written by the service only,
with a `seq` that only grows and the time `t`. What the brain is doing reaches every reader from here, in one order: the gateway tails it and
relays it to the pages, a page that reconnects asks for the events after the last `seq` it has.

Two sources feed it:
  * an ADAPTER turns the brain's standard output into neutral events, so nothing past this file knows one CLI's format. `claude-stream-json`
    reads Claude Code's stream-json with partial messages; `text` takes every line of a CLI that prints only its reply.
  * the MCP server of the goal sends its own events (what it was asked, what it decided, what it answered) as JSON lines on its standard
    output; `mcp_event` keeps only the known types and fields.

Events (every one also has seq, t, type):
  session        id                         the brain's session, to resume it
  thinking       block, state               started | ended: the model is thinking (its text is not given)
  text.delta     block, text                free text being written (text is the new part)
  text           block, text                the whole block
  action.start   block, fn                  the model chose a tool (block is the tool-use id), before it runs
  action.args    block, fn, args            the arguments, once complete
  say.delta      block, text                the text of a `say` being written
  reply.delta    block, text                the summary of a `done` being written
  call           id, fn, args               the MCP server received the call (id = the tool-use id when the CLI passes it)
  approval       id, state, ...             waiting (mode, risk, text, tab, deadline) | approved | allowed | vetoed | denied | timed_out | stopped
  call.end       id, fn, ok, summary, code? the MCP server answered (code, fields: a coded refusal, e.g. every_too_short {min})
  typing         id, tab                    a run is allowed and is about to be typed into that tab (an agent or a shell): a phone goes to
                                            it. Never sent for a schedule's or a trigger's run
  say            text                       the authoritative text of a say
  done           summary                    the authoritative summary of done
  notify         text, level                a notification for the user (info | warn | urgent)
  question       id, state, ...             waiting (text, options, deadline) | answered (answer) | timeout | stopped: an `ask` of the brain
  steer          text                       a message the user wrote while the goal ran, given to the brain with a tool result
  usage          turns, cost                the brain's own account at its end
  denied         fn                         the CLI refused a tool the model asked for (a security event)
  state          state, error?              running | done | failed | stopped (written by the service)
"""
import json
import os
import re
import threading
import time

from . import ipc

MAX_TEXT = 20000       # an event's text field is cut there (a `done` is at most 8000 characters, a screen 20000)


class EventLog:
    """The single writer of a goal's events.jsonl. Thread-safe: the brain's reader thread, the MCP server's reader thread and the service's
    main thread all write here, and the lock gives the file one order. A full disk loses the line, never the goal."""

    MAX_BYTES = 32 << 20     # past this the deltas are dropped (the whole blocks, actions and states are still written)

    def __init__(self, path, clock=time.time, log=None):
        self.path, self.clock, self.log = path, clock, log or (lambda m: None)
        self.lock = threading.Lock()
        self.seq = 0
        self.bytes = 0
        self.f = None
        try:
            ipc.repair_tail(path)            # a goal's log reopened after a crash (a resumed goal) starts its next line on its own
            fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
            self.f = os.fdopen(fd, "a", encoding="utf-8")
        except OSError as e:
            self.log("cannot open %s: %s" % (path, e))
        self.listeners = []

    def emit(self, type_, **fields):
        with self.lock:
            if self.bytes >= self.MAX_BYTES and type_.endswith(".delta"):
                return None
            self.seq += 1
            ev = {"seq": self.seq, "t": round(self.clock(), 3), "type": type_}
            ev.update(fields)
            if self.f is not None:
                try:
                    line = json.dumps(ev, ensure_ascii=True, separators=(",", ":")) + "\n"
                    self.f.write(line)
                    self.f.flush()
                    self.bytes += len(line)
                except (OSError, ValueError) as e:
                    self.log("cannot write an event: %s" % e)
            for fn in self.listeners:
                try:
                    fn(ev)
                except Exception as e:       # a listener's bug must not stop the log
                    self.log("event listener: %r" % (e,))
            return ev

    def close(self):
        with self.lock:
            if self.f is not None:
                try:
                    self.f.close()
                except OSError:
                    pass
                self.f = None


def read(path, since=0):
    """The events of a file after `since` (a reader: the tests, the CLI)."""
    out = []
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                try:
                    ev = json.loads(ipc.clean_line(line))
                except ValueError:
                    continue
                if isinstance(ev, dict) and isinstance(ev.get("seq"), int) and ev["seq"] > since:
                    out.append(ev)
    except OSError:
        pass
    return out


def partial_json_string(text, field):
    """The value of the string `field` in a JSON object that may end anywhere (inside the value, inside an escape): what is decoded so far."""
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
            break                                   # a backslash cut from its escape: the rest has not arrived
        e = s[i + 1]
        if e == "u":
            h = s[i + 2:i + 6]
            if not re.match(r"^[0-9a-fA-F]{4}$", h):
                break
            code = int(h, 16)
            if 0xD800 <= code <= 0xDBFF:                # a surrogate pair: wait for its second half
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


def _cut(s):
    s = s if isinstance(s, str) else ""
    return s if len(s) <= MAX_TEXT else s[:MAX_TEXT]


class Adapter:
    """Base of the adapters: feed(line) -> [(type, fields)]; what the run needs at the end (session, result, the reply, the text to look for a
    login failure in)."""
    def __init__(self):
        self.session_id = ""
        self.result = {}
        self.assistant_text = ""
        self.tail = []          # the last lines that were not events (where a CLI writes "Not logged in")
        self.refused = []       # tools the CLI refused as unknown (ClaudeStreamAdapter)

    def feed(self, line):
        raise NotImplementedError

    def _keep(self, line):
        self.tail.append(line[:500])
        del self.tail[:-20]


class TextAdapter(Adapter):
    """A CLI that prints its reply as text: every line is free text."""
    def __init__(self):
        Adapter.__init__(self)
        self.lines = []

    def feed(self, line):
        self._keep(line)
        self.lines.append(line[:MAX_TEXT])
        if len(self.lines) > 400:
            del self.lines[:-400]
        self.assistant_text = "\n".join(self.lines).strip()[-MAX_TEXT:]
        return [("text.delta", {"block": "out", "text": line + "\n"})]


def adapter(fmt):
    """Return the stream adapter for `fmt` (delegated to the agent's `agent/brain.py` hook, or TextAdapter)."""
    if not fmt or fmt == "text":
        return TextAdapter()
    from . import brain_adapter
    return brain_adapter.adapter_for(fmt).stream_adapter()


def _small(args):
    if not isinstance(args, dict):
        return {}
    return {str(k)[:40]: (_cut(v)[:2000] if isinstance(v, str) else v if isinstance(v, (int, float, bool)) or v is None else str(v)[:300])
            for k, v in list(args.items())[:8]}


# the events the MCP server may send, with the fields kept for each (anything else it writes is dropped)
MCP_EVENTS = {
    "call": ("id", "fn", "args"),
    "approval": ("id", "approval_id", "state", "mode", "risk", "reasons", "text", "tab", "label", "kind", "deadline", "decided_by", "outcome"),
    "call.end": ("id", "fn", "ok", "summary", "code", "fields"),   # code, fields: a refusal the Studio words (ToolError.code)
    "typing": ("id", "tab"),
    "say": ("text",),
    "done": ("summary",),
    "notify": ("text", "level"),
    "question": ("id", "state", "text", "options", "deadline", "answer"),
    "steer": ("text",),
}


def mcp_event(line):
    """(type, fields) of one line the MCP server wrote, or None when it is not one of its events."""
    try:
        ev = json.loads(line)
    except ValueError:
        return None
    if not isinstance(ev, dict) or ev.get("type") not in MCP_EVENTS:
        return None
    keep = {}
    for k in MCP_EVENTS[ev["type"]]:
        if k in ev:
            v = ev[k]
            keep[k] = _small(v) if isinstance(v, dict) else (_cut(v) if isinstance(v, str) else v)
    return ev["type"], keep
