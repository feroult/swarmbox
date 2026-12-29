"""The files the sysop service, the MCP server of a goal and the panel share. Every write is atomic (a temporary file in the same folder,
then rename), mode 0600, so a reader sees the old file or the new one, never half of it. A reader that finds nothing, or a damaged file,
treats it as "not there".

In the run folder (paths.Paths.run):
  status.json        written by the service: {"pid", "started", "updated", "current": goal id or null,
                     "queue": [{"id", "source", "text", "queued"}], "settings": {...}, "rejected": N, "version"}
  stop.request       written by `swarmbox bot stop` and by the panel's stop key: {"goal": id or null (the running one and the queue), "time"}.
                     The service takes it (reads and deletes it) within 0.2 s, kills the process group of the brain and ends the goal as `stopped`.
In the goal folder (state/goals/<id>/):
  state.json         written by the service only: {"id", "source", "client_id", "text", "state", "created", "started", "ended", "say": [{"t", "text"}],
                     "calls": the last 12 [{"t", "tool", "args", "verdict", "is_error", "summary"}], "pending": the pending action or null,
                     "summary", "error", "error_code", "note", "steps", "brain": {"agent", "session", "cost"}}.
                     state is queued | running | waiting_approval | done | stopped | failed. error is a short English sentence (for the CLI;
                     no exception name, no traceback: those are in serve.log); error_code is the stable code the Studio translates:
                     lost | queue_full | service_stopped | disk_full | internal | brain_paused_login | brain_paused_quota (the brain breaker
                     paused the automations), brain_login | brain_quota | brain_overloaded | brain_timeout | brain_exit | brain_error (the
                     brain's own failure, model.error_fields; brain_quota with "error_until", epoch seconds, brain_exit with
                     "error_status"), or "" for a failure without one. The last `state` event of events.jsonl carries the same error and error_code.
  context.json       what the MCP server needs (settings of the policy, the budgets, the deadline); written before the brain starts
  calls.jsonl, say.jsonl, done.json   appended by the MCP server (calls and says as they happen; done once)
  pending_action.json  written by the MCP server when a run or input must wait for the user:
                     {"id": "<goal>:p1", "goal", "tab": "@3", "label": "1:api", "kind": "run"|"input", "text", "risk": "low"|"medium"|"high",
                      "reasons": [...], "mode": "veto" (a countdown: it is sent at the deadline unless vetoed) |
                      "approve" (it is NOT sent unless approved before the deadline), "created", "deadline"}   (epochs, seconds)
  decision.json      written by the PANEL / CLI / gateway: {"id": the id of the pending action, "decision": "approve" | "deny" | "veto", "by": actor, "word": "run"}.
                     approve is the word `run` typed in the panel: for mode approve the file MUST carry "word": "run" (the MCP server checks it and
                     ignores an approval without it); in mode veto an approve sends the action now. veto is the key `c` in a countdown, deny
                     refuses an approval. A decision with another id, or another word in "decision", is ignored. The MCP server appends the resolved
                     record to approvals.jsonl and deletes both files when it is done.
  approvals.jsonl    appended by the MCP server (before removing pending_action.json):
                     {"approval_id": "<goal>:p1", "outcome": "allowed"|"cancelled"|"expired", "decided_by": actor|null, "mode": "approve"|"veto", "decided_at"}
  stopped            created by the service when the goal is stopped; the MCP server refuses every call once it exists
  events.jsonl       the live log of the goal (events.py): one event per line with a growing `seq`, written by the service only (what the
                     model writes, the MCP server's events, the states). The Web Studio tails it.
In the run folder: mcp-<hash>.sock, the socket of the MCP server of a conversation's goal (run by the service), for the one connection of the model's proxy;
removed once it connected.
In the state folder: model.json (one beside each conversation.json), the name of the conversation's session with the model and what it was opened with
(model.py); oneshot/, the home of the one-shot calls (oneshot.py).

A CRASH (the box or the host going down) must not cost a record. write_json syncs the file before the rename and the folder after it, so the
rename never lands on an empty file. An append file can still end in a run of NUL bytes (blocks the file system allotted but never wrote):
the first append of a process to a file repairs its tail (repair_tail: the NULs are cut, a missing final newline is added), and every
reader strips leading NULs from a line (clean_line), so the record glued to them is still read. A record file (automations, sessions,
conversation) that is there but damaged is set aside as <name>.damaged-<time> by read_record, with one system event, never replaced by an
empty one in place.
"""
import fcntl
import json
import os
import re
import socket
import tempfile
import time

# Shared with the light readers (state.py, actions.py), which must not import service.py and all it pulls in:
# the bridge is a resident process and the whole package costs it ~12 MB.
MAX_GOAL_TEXT = 4000
CONTROL = "control.sock"       # in the run folder: what the service is asked (control.py)
RECENT_CALLS = 12


def sanitize(s, default):
    s = re.sub(r"[^A-Za-z0-9._-]", "_", str(s or ""))[:64].strip(".")
    return s or default


def service_running(paths):
    """True when a service holds the lock (the pid is in the pid file)."""
    try:
        fd = os.open(paths.lock, os.O_RDWR | os.O_NOFOLLOW | os.O_CLOEXEC)
    except OSError:
        return False
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return True
    finally:
        os.close(fd)           # closing drops the lock we may just have taken
    return False


def sync_dir(d):
    try:
        fd = os.open(d or ".", os.O_RDONLY | os.O_DIRECTORY | os.O_CLOEXEC)
    except OSError:
        return
    try:
        os.fsync(fd)
    except OSError:
        pass                     # a file system that cannot sync a folder (some network mounts) still has the file synced
    finally:
        os.close(fd)


def write_json(path, obj):
    d = os.path.dirname(path)
    fd, tmp = tempfile.mkstemp(prefix=".tmp-", dir=d)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(obj, f, ensure_ascii=True, separators=(",", ":"))      # ASCII: a lone surrogate (a goal with a byte that is not UTF-8) cannot raise
            f.flush()
            os.fsync(f.fileno())
        os.chmod(tmp, 0o600)
        os.replace(tmp, path)
        sync_dir(d)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def read_json(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


def read_text(path, limit=2000):
    """The text of a small file, or "" when there is none"""
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read(limit)
    except OSError:
        return ""


def remove(path):
    try:
        os.unlink(path)
    except FileNotFoundError:
        pass


_repaired = set()
TAIL = 1 << 16          # bytes read back from the end of an append file to find its torn tail


def repair_tail(path):
    """Cut the NULs a crash left at the end of an append file and end it with a newline, so the next line starts on its own. True when the
    file was changed. Nothing is read or written when it already ends in a newline (the common case)."""
    try:
        fd = os.open(path, os.O_RDWR | os.O_APPEND | os.O_NOFOLLOW | os.O_CLOEXEC)
    except OSError:
        return False
    try:
        size = os.fstat(fd).st_size
        if not size:
            return False
        if os.pread(fd, 1, size - 1) == b"\n":
            return False
        keep = size
        while keep:                                  # back over the NULs, a block at a time (a crash can leave megabytes of them)
            start = max(0, keep - TAIL)
            tail = os.pread(fd, keep - start, start).rstrip(b"\0")
            keep = start + len(tail)
            if tail:
                break
        if keep < size:
            if os.fstat(fd).st_size != size:
                return False                         # a writer appended meanwhile: these NULs are not the end of the file any more
            os.ftruncate(fd, keep)
        if keep and os.pread(fd, 1, keep - 1) != b"\n":
            os.write(fd, b"\n")                      # appended, never written at a place: beside a line another process is writing it
        return True                                  # only makes an empty line, which every reader skips
    except OSError:
        return False
    finally:
        os.close(fd)


def repair_once(path):
    """repair_tail at the first append of this process to path."""
    if path not in _repaired:
        _repaired.add(path)
        repair_tail(path)


def clean_line(line):
    """A line of an append file without the NULs a crash may have left before it."""
    return line.lstrip("\0")


def append_jsonl(path, obj):
    repair_once(path)
    fd = os.open(path, os.O_WRONLY | os.O_APPEND | os.O_CREAT | os.O_NOFOLLOW | os.O_CLOEXEC, 0o600)
    try:
        os.write(fd, (json.dumps(obj, ensure_ascii=True, separators=(",", ":")) + "\n").encode("ascii"))
    finally:
        os.close(fd)


def read_jsonl(path, last=None):
    out = []
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                try:
                    out.append(json.loads(clean_line(line)))
                except ValueError:
                    pass
    except OSError:
        pass
    return out[-last:] if last else out


def read_record(path, valid=lambda d: isinstance(d, dict), events=None, clock=time.time):
    """The JSON of a record file, or None when there is none. A file that is there but is not a record (not JSON, or `valid` says no) is
    renamed <path>.damaged-<time> and one `damaged_file` system event goes to `events` (system_events.jsonl), so the caller starts afresh
    beside the old bytes instead of over them. A file that cannot be read (permissions, I/O) is left where it is."""
    try:
        with open(path, encoding="utf-8") as f:
            raw = f.read()
    except OSError:
        return None
    try:
        d = json.loads(raw)
        if valid(d):
            return d
    except ValueError:
        pass
    aside = "%s.damaged-%s" % (path, time.strftime("%Y%m%d-%H%M%S", time.localtime(clock())))
    try:
        os.rename(path, aside)
    except OSError:
        return None                                  # another process set it aside first: it said so
    if events:
        from .autoname import append_system_event
        append_system_event(events, "damaged_file", clock=clock, file=os.path.basename(path), kept=os.path.basename(aside),
                            text="%s was damaged: kept as %s, a new one is started" % (os.path.basename(path), os.path.basename(aside)))
    return None


def damaged_seq(path, pattern):
    """The highest number `pattern` (one group) finds in the files set aside for path: a counter never goes back after a damaged record."""
    d, base = os.path.split(path)
    best = 0
    try:
        names = [n for n in os.listdir(d or ".") if n.startswith(os.path.basename(base) + ".damaged-")]
    except OSError:
        return 0
    for n in names:
        try:
            with open(os.path.join(d, n), "rb") as f:
                text = f.read(4 << 20).decode("utf-8", "replace")
        except OSError:
            continue
        for m in re.finditer(pattern, text):
            best = max(best, int(m.group(1)))
    return best


def request_stop(paths, goal=None, session=None, all=False):
    """The stop key: ask the service to end the running goal, and only it (goal=None), or GOAL (running or queued); all=True also drops
    the queue. session!=None: only that session."""
    payload = {"goal": goal, "time": time.time()}
    if all and goal is None:
        payload["all"] = True
    if session:
        payload["session"] = str(session)
    write_json(paths.stop_request, payload)


def take_stop(paths):
    """The stop request, once (it is deleted), or None. A damaged file still means "stop everything": the stop key never fails silently."""
    exists = os.path.exists(paths.stop_request)
    req = read_json(paths.stop_request) if exists else None
    if exists:
        remove(paths.stop_request)
    if isinstance(req, dict):
        return req
    return {"goal": None, "all": True} if exists else None


class ServiceError(Exception):
    """A request the service refused or did not hear. code: control.py's, or `not_running`."""

    def __init__(self, code, message):
        Exception.__init__(self, message)
        self.code = code


def ask_service(paths, request, timeout=30.0):
    """One request to the running service by its control socket (control.py); its answer."""
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.settimeout(timeout)
    try:
        s.connect(os.path.join(paths.run, CONTROL))
        s.sendall(json.dumps(request).encode() + b"\n")
        with s.makefile("rb") as f:
            got = json.loads(f.readline())
    except (OSError, ValueError):
        raise ServiceError("not_running", "the sysop is not running")
    finally:
        s.close()
    if not got.get("ok"):
        raise ServiceError(str(got.get("code") or "refused"), str(got.get("message") or "it was refused"))
    return got
