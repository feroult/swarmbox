"""Agents a restart interrupted (docs/sysop.md, "A restart").

Every SAVE_EVERY seconds the agents of the box that are working (or wait on a dialog) are saved, atomically, to
`<state>/sysop/agents-last.json`: tab, name, session, agent, state, last activity. The state folder survives a crash; the run folder (tmpfs)
does not, which is how a restart of the whole box is told from a restart of the sysop alone: `<run>/box.id` is made at the first start
of a run folder, and the saved list keeps it.

At the start of the sysop, once the tabs have had SETTLE seconds to come back (the core brings the agents back), the saved list is compared with
`swarmbox-tabs list` once. An agent that was working and is now gone, or idle in a new session (the box restarted and its agent came
back in another tab), was stopped by the restart: `on_found(stopped, box_restarted, at)` is called once with them, and the new list is saved at
once, so a second restart never says it again. An agent whose tab lived through a restart of the sysop alone ended on its own, and is
not named. Nothing is called when no agent was stopped.
"""
import os
import threading
import time

from . import ipc, tabsclient

SCHEMA = 1
SAVE_EVERY = 30.0
SETTLE = 60.0
RETRY = 5.0
WORKING = ("working", "blocked")


def last_path(paths):
    return os.path.join(paths.state, "agents-last.json")


def box_id(paths):
    """The id of this run of the box: made once per run folder (tmpfs, emptied at every start of the box)."""
    p = os.path.join(paths.run, "box.id")
    try:
        with open(p, encoding="utf-8") as f:
            got = f.read().strip()
        if got:
            return got
    except OSError:
        pass
    got = os.urandom(8).hex()
    try:
        fd = os.open(p, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW | os.O_CLOEXEC, 0o600)
    except FileExistsError:          # another start made it first: that one is the id
        try:
            with open(p, encoding="utf-8") as f:
                return f.read().strip() or got
        except OSError:
            return got
    except OSError:
        return got
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(got + "\n")
    return got


def _state(row):
    st = row.get("status") if isinstance(row.get("status"), dict) else {}
    return str(st.get("state") or "idle").strip().lower().split(":", 1)[0] or "idle"


def name_of(row):
    """The name the user sees on the tab: its title, else its name, else its id."""
    return str(row.get("title") or row.get("name") or row.get("tab") or "?")


def agents_of(rows, activity=None):
    """The agent tabs of a `swarmbox-tabs list`, as they are saved."""
    act = activity if isinstance(activity, dict) else {}
    out = []
    for r in rows or ():
        if not isinstance(r, dict) or not r.get("tab") or not r.get("agent"):
            continue
        out.append({"tab": str(r["tab"]), "name": name_of(r), "tab_name": str(r.get("name") or ""), "session": str(r.get("session") or ""),
                    "agent": str(r.get("agent")), "state": _state(r), "last_activity": act.get(r["tab"])})
    return out


def stopped(saved, rows, box_restarted):
    """The saved agents that were working and that the restart stopped (see the module's text)."""
    by_tab = {r["tab"]: r for r in rows or () if isinstance(r, dict) and r.get("tab")}
    by_session = {r["session"]: r for r in by_tab.values() if r.get("session")}
    out = []
    for a in saved or ():
        if not isinstance(a, dict) or a.get("state") not in WORKING:
            continue
        now = by_session.get(a.get("session")) if a.get("session") else None
        if now is None:
            same = by_tab.get(a.get("tab"))
            if same is not None and str(same.get("name") or "") == str(a.get("tab_name") or ""):
                now = same
        if now is not None and not box_restarted and now.get("tab") == a.get("tab"):
            continue                 # the tab lived through the sysop's restart: what it does now is its own doing
        if now is not None and _state(now) in WORKING:
            continue                 # back, and working again
        out.append({"tab": (now or a).get("tab"), "name": name_of(now) if now is not None else a.get("name") or a.get("tab"),
                    "agent": a.get("agent"), "gone": now is None})
    return out


class AgentWatch:
    def __init__(self, paths, on_found, tabs=None, clock=time.time, log=None, settle=None, every=SAVE_EVERY):
        self.paths = paths
        self.on_found = on_found
        self.tabs = tabs or tabsclient.Tabs(read_timeout=5.0)
        self.clock = clock
        self.log = log or (lambda _m: None)
        if settle is None:
            try:
                settle = float(os.environ.get("SWARMBOX_SYSOP_AGENTS_SETTLE", SETTLE))
            except ValueError:
                settle = SETTLE
        self.settle = max(0.0, settle)
        self.every = every
        self.cond = threading.Condition()
        self.stopping = False
        self.thread = None
        self.box = None
        self.started = None

    def start(self):
        self.started = self.clock()
        try:
            self.paths.make()
        except OSError as e:
            self.log("agentwatch: %s" % e)
        self.box = box_id(self.paths)
        self.thread = threading.Thread(target=self.run, name="sysop-agentwatch", daemon=True)
        self.thread.start()

    def stop(self):
        with self.cond:
            self.stopping = True
            self.cond.notify_all()
        if self.thread is not None:
            self.thread.join(timeout=2.0)
            self.thread = None

    def wait(self, secs):
        with self.cond:
            if not self.stopping:
                self.cond.wait(secs)
        return not self.stopping

    def list(self):
        try:
            return self.tabs.list_tabs()
        except Exception as e:           # herdr-core not up yet: tried again
            self.log("agentwatch: cannot list the tabs: %s" % e)
            return None

    def save(self, rows):
        act = ipc.read_json(os.path.join(self.paths.run, "activity.json"))
        act = act.get("activity") if isinstance(act, dict) else None
        try:
            ipc.write_json(last_path(self.paths), {"schema": SCHEMA, "updated": self.clock(), "box": self.box, "agents": agents_of(rows, act)})
        except OSError as e:
            self.log("agentwatch: cannot save the agents: %s" % e)

    def check(self, rows):
        """The one comparison after a start; True when something was said."""
        saved = ipc.read_json(last_path(self.paths))
        if not isinstance(saved, dict) or not isinstance(saved.get("agents"), list):
            return False
        restarted = bool(saved.get("box")) and saved.get("box") != self.box
        found = stopped(saved["agents"], rows, restarted)
        if not found:
            return False
        try:
            self.on_found(found, restarted, self.started)
        except Exception as e:           # a courtesy to the user: never the reason the watch stops saving
            self.log("agentwatch: cannot tell the stopped agents: %r" % e)
        return True

    def run(self):
        if not self.wait(self.settle):
            return
        rows = None
        while rows is None:
            rows = self.list()
            if rows is None and not self.wait(RETRY):
                return
        self.check(rows)
        self.save(rows)
        while self.wait(self.every):
            rows = self.list()
            if rows is not None:
                self.save(rows)
