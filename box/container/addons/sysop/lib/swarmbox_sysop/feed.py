"""What happens in the sessions of the box, for the parts of the Sysop that act on it: the triggers and follow-ups, the names, the summaries, the digests.

The core of the box tells it (docs/core.md, "Events"): this keeps one page of events asked for, held by the core until there is one, and gives each part
what concerns a tab, one at a time and in order. A part takes what it needs and returns soon: a call to a model goes to a worker of its own.

  {"event": E, "tab": T, "agent": id or "shell", "cwd": path, "state": S, "title", "title_source"}

  start    a turn began, or a command in a shell           working
  status   it ended                                        done | error
  blocked  the agent waits for an answer                   blocked
  resumed  it was answered                                 working
  stalled  a working agent gives no sign of life           stalled
  cwd      the tab is in another folder                    what it is
  gone     the tab is no more (closed, or parked)          ""

Where it was is kept in <run>/feed.json, so a restart of the Sysop misses nothing that happened meanwhile. When the core cannot go on from there
(another journal, or too long ago) the sessions of now are compared with those it knew: what changed is told, once, as if it came now.
"""
import os
import threading
import urllib.parse

from . import ipc, tabsclient
from .agents import core as box

WAIT_S = 50                                  # how long the core holds a page with nothing new
RETRY = (0.5, 5.0)
LABEL_TRIES, LABEL_WAIT = 4, 0.3             # a terminal nobody opened by the core says its session a moment after it is seen
STATES = {"idle": "idle", "starting": "idle", "failed": "error", "login_needed": "error", "working": "working", "waiting": "blocked"}


def _seen(session, home, tab=""):
    return {"tab": tab, "agent": session["agent"] or "shell", "cwd": box.place_path(session["folder"], home), "state": session["state"],
            "title": session["title"], "stuck": session["stuck_since"], "title_source": ""}


class Feed:
    def __init__(self, paths, core=None, tabs=None, log=None, wait_s=WAIT_S, retry=RETRY):
        env = getattr(paths, "env", None) or os.environ
        self.paths = paths
        self.home = env.get("HOME") or os.path.expanduser("~")
        self.core = core or box.Core(env, client="sysop")
        self.tabs = tabs or tabsclient.Tabs(read_timeout=5.0)
        self.log = log or (lambda _m: None)
        self.wait_s, self.retry = wait_s, retry
        self.here = False                    # the core answers: nobody needs to look at the tabs
        self.cursor = None
        self.known = {}                      # session -> _seen(), of those that are open and not parked
        self.parts = []
        self.thread = None
        self._stop = threading.Event()

    # ---- who listens

    def follow(self, part, shells=False):
        """`part` gets each event from now on, those of the plain shells only when asked for. Returns what ends it."""
        entry = (part, shells)
        self.parts.append(entry)
        return lambda: self.parts.remove(entry) if entry in self.parts else None

    def tell(self, event, seen, state=None):
        body = {"event": event, "tab": seen["tab"], "agent": seen["agent"], "cwd": seen["cwd"], "title": seen["title"], "title_source": seen["title_source"],
                "state": STATES.get(seen["state"], "") if state is None else state}
        for part, shells in list(self.parts):
            if seen["agent"] == "shell" and not shells:
                continue
            try:
                part(dict(body))
            except Exception as e:           # one part must not cost the others their events
                self.log("feed: %s of %s: %r" % (event, seen["tab"], e))

    # ---- the thread

    def start(self):
        if self.thread is None:
            self.thread = threading.Thread(target=self._run, name="sysop-feed", daemon=True)
            self.thread.start()

    def stop(self):
        """The page asked for last may still be held: its thread ends with the process, and tells nobody."""
        self._stop.set()

    def _run(self):
        self.load()
        wait, away = self.retry[0], False
        while not self._stop.is_set():
            try:
                self.step()
                wait, away = self.retry[0], False
            except Exception as e:
                self.here = False
                if not away:
                    self.log("feed: %s" % e)
                away = True
                self._stop.wait(wait)
                wait = min(self.retry[1], wait * 2)

    def step(self):
        """One page: what came since the last one, or the sessions of now when there is no last one."""
        if self.cursor is None:
            self.compare(first=True)
        page = self.core.call("GET", "/events?after=%s&wait_s=%d" % (urllib.parse.quote(self.cursor, safe=""), self.wait_s), timeout=self.wait_s + 15)
        self.here = True
        if self._stop.is_set():
            return
        if page["reset"]:
            self.compare()
        elif page["events"]:
            self.take(page["events"])
            self.cursor = page["cursor"]
            self.save()

    # ---- where it was

    def file(self):
        return os.path.join(self.paths.run, "feed.json")

    def load(self):
        was = ipc.read_json(self.file())
        if isinstance(was, dict) and isinstance(was.get("cursor"), str) and isinstance(was.get("known"), dict):
            self.cursor, self.known = was["cursor"], was["known"]

    def save(self):
        try:
            ipc.write_json(self.file(), {"cursor": self.cursor, "known": self.known})
        except OSError as e:
            self.log("feed: cannot keep where it is: %s" % e)

    # ---- what happened

    def rows(self, wanted=()):
        """session -> the row of its tab."""
        for n in range(LABEL_TRIES):
            try:
                rows = {r["session"]: r for r in self.tabs.list_tabs() if r.get("session")}
            except tabsclient.TabsError as e:
                self.log("feed: cannot list the tabs: %s" % e)
                rows = {}
            if all(s in rows for s in wanted) or n == LABEL_TRIES - 1 or self._stop.wait(LABEL_WAIT):
                return rows

    def take(self, events):
        events = [e for e in events if e["session_id"] and e["type"].startswith("session.")]
        last = {e["session_id"]: e["data"]["session"]["state"] for e in events}
        alive = [s for s, state in last.items() if state not in ("closed", "parked")]
        rows = self.rows([s for s in alive if not self.known.get(s, {}).get("tab")]) if alive else {}
        for e in events:
            self.event(e, rows.get(e["session_id"]))

    def event(self, e, row):
        sid, kind, session = e["session_id"], e["type"].split(".", 1)[1], e["data"]["session"]
        was = self.known.get(sid)
        if session["state"] in ("closed", "parked"):
            self.known.pop(sid, None)
            if was and was["tab"]:
                self.tell("gone", was, "")
            return
        now = self.known[sid] = _seen(session, self.home, row["tab"] if row else (was or {}).get("tab", ""))
        now["title_source"] = str((row or was or {}).get("title_source") or "")
        if not now["tab"]:
            return
        if was and was["cwd"] != now["cwd"]:
            self.tell("cwd", now)
        if kind == "turn_started":
            self.tell("start", now, "working")
        elif kind == "turn_ended":
            self.tell("status", now, "error" if e["data"]["outcome"] == "failed" else "done")
        elif kind == "waiting":
            self.tell("blocked", now, "blocked")
        elif kind == "answered":
            self.tell("resumed", now, "working")
        elif kind == "stuck":
            self.tell("stalled", now, "stalled")

    def compare(self, first=False):
        """The sessions of now beside those it knew; at the first time there is nothing to compare with."""
        sessions, cursor = self.core.snapshot()
        live = {s["id"]: s for s in sessions if s["state"] not in ("closed", "parked")}
        rows = self.rows(live) if live else {}
        was, self.known = self.known, {}
        for sid, s in live.items():
            row, old = rows.get(sid), was.get(sid)
            now = self.known[sid] = _seen(s, self.home, row["tab"] if row else (old or {}).get("tab", ""))
            now["title_source"] = str((row or old or {}).get("title_source") or "")
            if first or not old or not now["tab"]:
                continue
            if old["cwd"] != now["cwd"]:
                self.tell("cwd", now)
            if now["stuck"] and not old["stuck"]:
                self.tell("stalled", now, "stalled")
            before, after = STATES.get(old["state"], ""), STATES.get(now["state"], "")
            if before != after:
                if after == "working":
                    self.tell("resumed" if before == "blocked" else "start", now)
                elif after == "blocked":
                    self.tell("blocked", now)
                elif before in ("working", "blocked"):
                    self.tell("status", now, "error" if after == "error" else "done")
        for sid, old in was.items():
            if sid not in live and old["tab"]:
                self.tell("gone", old, "")
        self.cursor = cursor
        self.save()
