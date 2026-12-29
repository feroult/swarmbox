"""The resident subscriber of the sysop: it reads goals from the bus, keeps a queue and runs ONE goal at a time.

  reader thread   subscribes to the topic of `sysop.topic` (default `goal`) as a member of the group `sysop.group` (default `sysop`: sysops of one group share
                  the goals, one gets each), with reconnect and backoff (1, 2, 4, 5, 5 ... s; the bus is restarted by its supervisor within
                  a few seconds), puts each goal in the queue, writes its state `queued`
  main thread     takes the oldest goal, writes the files of the goal (context.json, the MCP config), runs the brain (brain.py), keeps state.json
                  up to date while it runs, and writes the end: done, stopped or failed (with the reason). It also takes the stop requests.
                  A resident brain (docs/sysop-design.md, "The resident process") is one process kept across goals (brain.Runtime): the goal is one
                  message to it, Stop an interrupt of its turn; it is started at the first goal, again when it died, and ends with the service

Limits: at most max_goals goals wait; the next is dropped, with its own state `failed` ("queue is full") and an audit line (the bus has no ack in
v1, so the sender cannot be told). A goal is at most MAX_GOAL_TEXT characters.
Survival: a brain that crashes, hangs or is not logged in ends ITS goal as failed with the reason, and the service takes the next goal; a bus that
goes away makes the reader reconnect, and a run in progress goes on (its tools act on the tabs, not through the bus);
when the service itself dies, the next start (the single-instance lock is a flock, so a dead one never blocks it) marks every goal that was
queued, running or waiting as `failed` with the note that goals in flight are LOST (they are not kept, and no one is told). The brain of a dead
service gets SIGTERM from the kernel (brain.pdeathsig).
Files: ipc.py has the contract; status.json (run folder) is the state of the whole service, state.json (goal folder) the state of one goal.
"""
import collections
import errno
import fcntl
import json
import os
import re
import shutil
import subprocess
import sys
import threading
import time
import traceback

from . import __version__, box_events, brain, busclient, connect, history, ipc, landlock, language, mcpserver, notes, sessions, tabsclient
from . import automations as automod
from . import events as eventsmod
from . import paths as pathsmod
from . import audit as auditmod
from . import config
from . import humantime
from . import sentinel as sentinelmod

MAX_GOAL_TEXT = ipc.MAX_GOAL_TEXT
KEEP_GOALS = 50            # the newest timer runs (schedule, trigger) kept whole, and the newest goals of the user kept at any age
KEEP_USER_FOR = 12 * 3600  # a goal of the user is kept this long beyond them (the chat's 12 h: container/bots/goals), at most KEEP_USER_MAX
KEEP_USER_MAX = 300
KEEP_RANGE_MAX = 300       # older timer runs the chat still draws (a range's ends, a run with news) in those 12 h
RECENT_CALLS = ipc.RECENT_CALLS
INTERIM_KEEP, INTERIM_MAX = 12, 1200   # the free text a goal wrote before its reply, kept in its state for the panel's fold
HOUSEKEEPING = 60.0
SESSION_IDLE_TTL = 900.0   # seconds an idle resident brain (of any session) stays alive before hibernating (resumes via --resume)
RETRY_WRITES = 2.0       # seconds between two tries to write the end of a goal that the disk refused
BACKOFF = (1.0, 5.0)       # the bus is on a unix socket of the same box (a try costs nothing), and its supervisor can give up and be restarted by hand: the wait is short
FREE_TOOLS = mcpserver.FREE
# the sources a person types or speaks in: a goal of one of them that arrives while another such goal, or a schedule or trigger run, runs is
# given to that goal (steering). Not cli: a script that sends goals expects a queue
INTERACTIVE = mcpserver.INTERACTIVE
# the goals whose text is the user's own words (not a UI button's instruction, an agent's message or a run's frame): an automation such a
# goal creates keeps them as `asked`, which the Studio shows instead of the brain's prompt
ASKED_FROM = ("web", "panel", "cockpit", "voice", "cli")
AUTO_SOURCES = ("schedule", "trigger")   # the goals an automation started: the only ones that may end quiet


def loud_because(done, calls):
    """Why a run that ended done(quiet: true) is not quiet after all: the effects in its calls.jsonl and a summary that is not one short line
    (the same check as mcpserver's t_done, again here for a brain or a server that got past it). [] when the quiet is earned."""
    why = [mcpserver.effect(c.get("tool"), c.get("args")) for c in calls if isinstance(c, dict) and c.get("is_error") is False]
    why = list(dict.fromkeys(w for w in why if w))
    long_ = mcpserver.loud_summary(str(done.get("summary") or ""))
    return why + ([long_] if long_ else [])


def quiet_of(goal, done, calls):
    return isinstance(done, dict) and done.get("quiet") is True and goal.source in AUTO_SOURCES and not loud_because(done, calls)
START_GRACE = 60.0        # seconds after a start before a schedule fires: the agent tabs come back first (SWARMBOX_SYSOP_START_GRACE)
ALIVE_EVERY = 30.0        # seconds between two writes of <state>/sysop/alive.json, the sysop's last sign of life (how long it was down)
TRIGGER_EVERY = 3.0       # seconds between two turns of the automations' thread: the schedules that are due, a look at the tabs for the triggers
LOST = "lost: the sysop restarted while this goal was in flight (goals in flight are not kept)"
AUTO_FIELDS = tuple(automod.run_fields({}, "", 0)) + ("follow", "interim")   # a timer run's data (automations.run_fields), kept when a run that never started is queued again
INTERNAL = "internal error of the sysop (the details are in serve.log)"
# the stable codes of a failed goal (state.json and the `state` event: error_code), which the Studio translates; goal.error keeps the
# English sentence for the CLI. A failure with no code here (the brain's own, a goal with no text) has error_code "".
ERROR_CODES = ("lost", "queue_full", "service_stopped", "disk_full", "internal", "brain_paused_login", "brain_paused_quota",
               # the brain's own failures (brain.error_fields), with error_until when its quota comes back
               "brain_login", "brain_quota", "brain_overloaded", "brain_timeout", "brain_exit", "brain_error",
               # a turn that ended without an accepted `done` (brain.INCOMPLETE): it did not finish, whatever it wrote
               "incomplete")
# the brain breaker: after this many goals in a row fail with one brain error class (brain.error_class: not logged in, out of quota), the
# automations pause, as every run would fail the same way; the next goal that succeeds resumes them
BRAIN_TRIP = 3
BRAIN_WHY = {"login": "brain: not logged in", "quota": "brain: out of quota"}


LOW_DISK = 2 << 20      # bytes free below which a failed goal says that the disk is almost full


def _reply_key(text):
    """A run's reply without times, counts, case and end punctuation (container/bots/goals/runs.mjs): two runs with the same key said the same."""
    s = re.sub(r"[`*_]", "", str(text or "").lower())
    s = re.sub(r"\b\d{1,2}:\d{2}(?::\d{2})?(?:\s*[ap]\.?m\.?)?", "#t", s)
    s = re.sub(r"\d+(?:[.,]\d+)?", "#", s)
    s = re.sub(r"\s+", " ", s)
    return re.sub(r"[\s.!?…:;,]+$", "", s).strip()


def _plain_class(g):
    """'quiet' for a timer run that ended done(quiet) with only its words, 'said' for one that ended done with words, else '': a run that
    failed, notified, asked or has an approval stands alone in the chat (sysop-chat.js plainRun)."""
    if g.get("state") != "done" or (g.get("error") and not g.get("summary")):
        return ""
    for c in g.get("calls") or []:
        if isinstance(c, dict) and (c.get("tool") in ("notify", "ask") or (c.get("outcome") != "timeout"
                                    and (c.get("ok") is False or c.get("is_error") is True or c.get("outcome") == "failed"))):
            return ""
    return "quiet" if g.get("quiet") is True else "said"


def prune_plan(entries, now):
    """The goal folders to delete, from (name, mtime, state or None), oldest first by mtime (G35). A long loop must not take the user's words
    with it, so the two kinds are kept apart:
    - the user's goals (any goal not of a schedule or trigger): the newest KEEP_GOALS, and every one that started in the last
      KEEP_USER_FOR (at most KEEP_USER_MAX);
    - timer runs: the newest KEEP_GOALS, and in the last KEEP_USER_FOR the ones the chat still draws: between two goals of the user, a
      schedule's runs that said nothing new (quiet) or the same reply again keep only the first and the last of each range (the chat counts
      the range by run numbers: container/bots/goals/runs.mjs), and every other run (news, a failure, a question) is kept (at most
      KEEP_RANGE_MAX)."""
    timer = lambda g: bool(g and g.get("source") in ("schedule", "trigger") and g.get("automation"))  # noqa: E731
    users = [e for e in entries if not timer(e[2])]
    runs = [e for e in entries if timer(e[2])]
    keep = {e[0] for e in users[-KEEP_GOALS:]}
    # a goal that never started (rejected: a flood of them must not fill the disk) is not kept for its age
    keep.update([e[0] for e in users if now - e[1] <= KEEP_USER_FOR and (e[2] or {}).get("started")][-KEEP_USER_MAX:])
    keep.update(e[0] for e in runs[-KEEP_GOALS:])
    # the chains, in the order the goals were sent (as the store draws them)
    recent = sorted((e for e in entries if now - e[1] <= KEEP_USER_FOR),
                    key=lambda e: (float((e[2] or {}).get("created") or (e[2] or {}).get("started") or e[1]), e[0]))
    wanted, chains, middles = [], {}, set()
    last_key = {}
    for name, _, g in recent:
        if not timer(g):
            chains = {}
            continue
        auto = str(g["automation"])
        cls = _plain_class(g)
        repeat = False
        if g.get("state") != "done":
            last_key.pop(auto, None)
        elif g.get("quiet") is not True:
            key = _reply_key(g.get("summary"))
            repeat = bool(key and last_key.get(auto) == key)
            last_key[auto] = key
        if cls == "said":
            cls = "repeat" if repeat else ""
        c = chains.get(auto)
        if cls and c and c[0] == cls:
            if c[2] is not None:
                middles.add(c[2])
            chains[auto] = (cls, c[1], name)
        else:
            chains[auto] = (cls, name, None) if cls else None
        wanted.append(name)
    keep.update([n for n in wanted if n not in middles][-KEEP_RANGE_MAX:])
    return [e[0] for e in entries if e[0] not in keep]


def disk_low(path):
    try:
        return shutil.disk_usage(path).free < LOW_DISK
    except OSError:
        return False


def _disk_full(e):
    return isinstance(e, OSError) and getattr(e, "errno", None) in (errno.ENOSPC, errno.EDQUOT)


def explain(e):
    """The reason a goal failed for an exception of the service itself: a full disk is said as one, the rest as an internal error. A sentence
    for the CLI, with no exception name and no traceback (those go to serve.log)."""
    if _disk_full(e):
        return "the disk of the box is full (%s): free some space and send the goal again" % (e.strerror or "no space left")
    return INTERNAL


def explain_code(e):
    """The error_code of explain(e)."""
    return "disk_full" if _disk_full(e) else "internal"


sanitize = ipc.sanitize


def interim_texts(events):
    """The free text blocks of a goal's events before its `done`, as [{t, text}]: what the brain wrote between tool calls. The panel
    folds them with the steps under the reply, the same after a reload; text after `done` (a restatement) is not kept."""
    out = []
    for ev in events:
        if not isinstance(ev, dict):
            continue
        typ = ev.get("type")
        if typ == "done" or (typ == "call" and ev.get("fn") == "done"):
            break
        if typ == "text":
            text = str(ev.get("text") or "").strip()
            if text:
                out.append({"t": ev.get("t"), "text": text[:INTERIM_MAX]})
    return out[-INTERIM_KEEP:]


class Goal:
    def __init__(self, gid, source, text, clock=time.time, client_id=None, session="default"):
        self.id, self.source, self.text, self.client_id = gid, source, text, client_id
        self.session = session or "default"
        self.state, self.created, self.started, self.ended = "queued", clock(), None, None
        self.say, self.calls, self.pending = [], [], None
        self.texts = []              # free text written between tool calls, before done (interim_texts): folded under the reply
        self.summary, self.error, self.note, self.steps = "", "", "", 0
        self.quiet = False           # a timer run that ended with done(quiet: true): nothing new, no reply in the chat
        self.error_code = ""         # one of ERROR_CODES when the failure has one
        self.error_until = None      # brain_quota: when the quota comes back (epoch seconds, from the CLI's "limit reached|<epoch>")
        self.error_status = None     # brain_exit: the brain's exit status
        self.brain = {}
        self.steer_into = None       # the running goal this one was given to (steering), while it waits for the brain to take it
        self.automation = None       # the automation that started it
        self.auto = {}               # its run as data (automations.run_fields): name, run number, cadence, expiry
        self.run_over = False        # its run is in its automation's history: the automation no longer waits on it (auto_busy)
        self._written = None

    def as_dict(self):
        return {"id": self.id, "source": self.source, "client_id": self.client_id, "session": self.session, "text": self.text, "state": self.state, "created": self.created,
                "started": self.started, "ended": self.ended, "say": self.say, "texts": self.texts, "calls": self.calls, "pending": self.pending, "summary": self.summary,
                "error": self.error, "error_code": self.error_code,
                **({"error_until": self.error_until} if self.error_until else {}),
                **({"error_status": self.error_status} if self.error_status is not None else {}), "note": self.note, "steps": self.steps, "brain": self.brain, "automation": self.automation, "quiet": self.quiet, **self.auto}


class SessionSlot:
    """Per-session execution state: isolated queue, current goal, steering buffer, stop flag and resident brain runtime."""

    def __init__(self, sid, runtime, cond=None, clock=time.time):
        self.sid = sid
        self.cond = cond or threading.Condition()
        self.queue = collections.deque()
        self.current = None
        self.steering = []
        self.stop_current = False
        self.runtime = runtime
        self.last_active = clock()
        self.worker = None


running = ipc.service_running


def recent_goals(paths, n=5):
    out = []
    try:
        names = sorted(os.listdir(paths.goals), key=lambda x: os.path.getmtime(os.path.join(paths.goals, x)), reverse=True)
    except OSError:
        return out
    for name in names:
        st = ipc.read_json(os.path.join(paths.goals, name, "state.json"))
        if isinstance(st, dict):
            out.append(st)
        if len(out) >= n:
            break
    return out


class Service:
    def __init__(self, cfg, paths, bus=None, clock=time.time, log=None, backoff=BACKOFF, popen=None, event_driven=False):
        self.cfg, self.paths, self.clock = cfg, paths, clock
        self.env_autonomy, self._config_error = cfg.autonomy, None    # the default level; config.json's wins (refresh_autonomy)
        self.env_cfg, self._settings_error = cfg, None                 # the variables' settings; config.json's valid ones win (refresh_autonomy)
        self._settings_seen = False                                    # (mtime_ns, size) of config.json when last read, None: none (watch_settings)
        self.on_ready = None       # called once this service holds the lock and serves
        self.on_settings = None    # a callable given the new config when config.json changed between goals (cli.py: autoname, autocontext, summaries)
        self.bus = bus or busclient.Bus(paths.socket)
        self.log = log or self.stderr_log
        if backoff is BACKOFF and os.environ.get("SWARMBOX_TEST_BUS_BACKOFF"):
            parts = [float(x) for x in os.environ["SWARMBOX_TEST_BUS_BACKOFF"].split(",") if x.strip()]
            if parts:
                backoff = (max(0.005, parts[0]), max(0.005, parts[-1]))
        self.backoff = backoff
        self.audit = auditmod.Audit(paths.audit, clock=clock)
        self.cond = threading.Condition()
        self._admit = threading.Lock()    # one goal enters the queue at a time (the bus reader, the automations): its files first, then the queue
        self.status_lock = threading.Lock()       # status.json: the reader thread (a goal arrived) and the main thread (a goal starts) both write it
        self.stopping = False
        self.sub = None
        self.bus_state = "down"
        self.rejected = 0
        self.started = clock()
        self.lock_fd = None
        self.reader = None
        self.popen = popen
        try:
            self.session_idle_ttl = max(0.0, float(os.environ.get("SWARMBOX_SYSOP_SESSION_TTL", SESSION_IDLE_TTL)))
        except ValueError:
            self.session_idle_ttl = SESSION_IDLE_TTL
        self._slots_lock = threading.Lock()
        self._slots = {
            sessions.DEFAULT_SESSION: SessionSlot(
                sessions.DEFAULT_SESSION,
                brain.Runtime(log=self.log, popen=popen or subprocess.Popen, clock=clock),
                cond=self.cond,
                clock=clock,
            )
        }
        self._brain_lock = threading.Lock()
        self.brain_fails = ("", 0)     # (the error class of the last failed goals, how many in a row): the brain breaker
        self.auto_goal = {}            # automation id -> the id of its last goal (one goal of an automation at a time)
        self.watch = automod.TriggerWatch()
        self.follows = automod.FollowWatch()
        self._watch_lock = threading.Lock()
        self.watcher = None
        self.event_watcher = None
        self.event_sub = None
        self.event_driven = bool(event_driven)
        self._saw_box_event = False
        self.sandbox_state = self.sandbox()
        self.housekeeping = None       # a callable the main loop runs every HOUSEKEEPING seconds (the daemon's log rotation: cli.py)
        self._retried = 0.0
        self.bad_notes = set()         # the notes memory_block skipped, named once in serve.log
        self.started_at = None          # this start of the service, and its last sign of life before it (alive.json): late runs say so
        self.down_from = None
        self._alive = 0.0
        self.stopped_note = ""          # the agents a restart stopped (agentwatch.py): told to the next goal that starts, once
        self.unwritten = {}            # goals whose end could not be written to their state.json (a full disk): tried again by retry_writes
        self._last_status = None
        self._ready = threading.Event()
        self.libdir = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

    @property
    def _default_slot(self):
        return self._slots[sessions.DEFAULT_SESSION]

    @property
    def queue(self):
        return self._default_slot.queue

    @queue.setter
    def queue(self, value):
        self._default_slot.queue = value

    @property
    def current(self):
        return self._default_slot.current

    @current.setter
    def current(self, value):
        self._default_slot.current = value

    @property
    def steering(self):
        return self._default_slot.steering

    @steering.setter
    def steering(self, value):
        self._default_slot.steering = value

    @property
    def stop_current(self):
        return self._default_slot.stop_current

    @stop_current.setter
    def stop_current(self, value):
        self._default_slot.stop_current = value

    @property
    def runtime(self):
        return self._default_slot.runtime

    @runtime.setter
    def runtime(self, value):
        self._default_slot.runtime = value

    def any_busy(self):
        with self._slots_lock:
            slots = list(self._slots.values())
        return any(s.current is not None for s in slots)

    def _get_or_create_slot(self, sid):
        sid = sessions.normalize_id(sid)
        with self._slots_lock:
            slot = self._slots.get(sid)
            if slot is None:
                rt = brain.Runtime(log=self.log, popen=self.popen or subprocess.Popen, clock=self.clock)
                slot = SessionSlot(sid, rt, clock=self.clock)
                self._slots[sid] = slot
            if sid != sessions.DEFAULT_SESSION and (slot.worker is None or not slot.worker.is_alive()) and not self.stopping:
                t = threading.Thread(target=self._session_worker, args=(slot,), name="sysop-sess-%s" % sid, daemon=True)
                slot.worker = t
                t.start()
            return slot

    def _session_worker(self, slot):
        """Dedicated worker loop for a non-default session, executing its goals in parallel with other sessions."""
        fails = 0
        while not self.stopping:
            try:
                self.poll_stop()
                with slot.cond:
                    if not slot.queue and not self.stopping:
                        slot.cond.wait(0.2)
                    goal = slot.queue.popleft() if slot.queue and not self.stopping else None
                if goal is not None:
                    self.execute(goal, slot=slot)
                    self.prune()
                    self.status()
                else:
                    self.hibernate_idle(slot)
                fails = 0
            except Exception as e:
                fails += 1
                if fails <= 3 or fails % 100 == 0:
                    self.log("session %s: internal error (%d in a row): %s: %s" % (slot.sid, fails, type(e).__name__, e))
                with slot.cond:
                    slot.cond.wait(min(5.0, 0.5 * fails))

    def hibernate_idle(self, slot):
        """End the resident brain of a session that has had no goal for session_idle_ttl seconds: an idle Claude Code holds ~150 MB for
        nothing. Its next goal starts it again with --resume (the conversation is kept), a few seconds later than a live one would answer."""
        if (self.session_idle_ttl > 0 and slot.current is None and not slot.queue
                and slot.runtime.alive() and self.clock() - slot.last_active >= self.session_idle_ttl):
            try:
                slot.runtime.close()
                self.log("session %s: hibernated idle resident brain" % slot.sid)
            except Exception as e:
                self.log("session %s: cannot hibernate brain: %r" % (slot.sid, e))
            self.status()

    @staticmethod
    def stderr_log(m):
        """the log of the daemon (standard error is serve.log). A log that cannot be written (the disk is full) must not take the service down with it:
        the line is lost, which is all a full disk can mean for a log."""
        try:
            print("%s sysop[%d]: %s" % (time.strftime("%Y-%m-%dT%H:%M:%S"), os.getpid(), m), file=sys.stderr, flush=True)
        except (OSError, ValueError):
            pass

    # ---- life
    LOCK_WAIT = 1.0

    def acquire(self, wait=None):
        """Take the single-instance lock. `running()` (the panel every 0.2 s, `swarmbox-sysop status`, prepare.sh) probes the same lock with a
        non-blocking flock that holds it for an instant when it is free: a start that lands on such an instant used to find the lock taken, say
        "already running" and exit 0, leaving NO service until the next start of the box (seen once by the end-to-end test of version 1). So a taken lock is tried
        again for LOCK_WAIT seconds: a probe is gone by then, a live service is not."""
        self.paths.make()
        fd = os.open(self.paths.lock, os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW | os.O_CLOEXEC, 0o600)
        end = time.monotonic() + (self.LOCK_WAIT if wait is None else wait)
        while True:
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except OSError:
                if time.monotonic() >= end:
                    os.close(fd)
                    return False
                time.sleep(0.02)
        self.lock_fd = fd
        os.ftruncate(fd, 0)
        os.write(fd, ("%d\n" % os.getpid()).encode())
        with open(self.paths.pidfile, "w") as f:
            f.write("%d\n" % os.getpid())
        os.chmod(self.paths.pidfile, 0o600)
        return True

    def run(self, handle_signals=False):
        """Returns 0 at a clean end, 9 when another service holds the lock."""
        if not self.acquire():
            return 9
        try:
            ipc.remove(self.paths.stop_request)
            self.started_at = self.clock()
            last = ipc.read_json(self.alive_path())
            self.down_from = last.get("at") if isinstance(last, dict) and isinstance(last.get("at"), (int, float)) else None
            self.recover()
            self.prune()
            self.reader = threading.Thread(target=self.read_goals, name="sysop-reader", daemon=True)
            self.reader.start()
            if self._has_sentinel():
                self.event_watcher = threading.Thread(target=self.watch_box_events, name="sysop-box-events", daemon=True)
                self.event_watcher.start()
            self.watcher = threading.Thread(target=self.watch_automations, name="sysop-automations", daemon=True)
            self.watcher.start()
            self.refresh_autonomy()
            self.watch_settings()
            self.status()
            if self.on_ready is not None:
                self.on_ready()
            self._ready.set()
            self.log("serving: autonomy %s, brain %s, topic %s, group %s, bus %s" % (self.cfg.autonomy, self.cfg.brain.split()[0], self.cfg.topic, self.cfg.group, self.paths.socket))
            fails, tidied = 0, self.clock()
            while not self.stopping:
                try:
                    if self.housekeeping is not None and self.clock() - tidied >= HOUSEKEEPING:
                        tidied = self.clock()
                        self.housekeeping()
                    self.retry_writes()
                    self.watch_settings()
                    self.poll_stop()
                    goal = self.next_goal(0.2)
                    if goal is not None:
                        self.execute(goal)
                        self.prune()
                        self.status()
                    else:
                        self.hibernate_idle(self._default_slot)
                    fails = 0
                except Exception as e:      # a disk that is full, a folder that went away: one turn of the loop fails, the service does not end (and does not spin)
                    fails += 1
                    if fails <= 3 or fails % 100 == 0:
                        self.log("internal error in the main loop (%d in a row): %s: %s" % (fails, type(e).__name__, e))
                    with self.cond:
                        self.cond.wait(min(5.0, 0.5 * fails))
        finally:
            self.shutdown()
            self.alive(force=True)
            with self._slots_lock:
                all_slots = list(self._slots.values())
            for slot in all_slots:
                try:
                    slot.runtime.close()
                except Exception as e:
                    self.log("cannot end the brain (%s): %r" % (slot.sid, e))
            self.status(final=True)
            for p in (self.paths.pidfile,):
                ipc.remove(p)
            if self.lock_fd is not None:
                os.close(self.lock_fd)
                self.lock_fd = None
        return 0

    def retry_writes(self):
        """The end of a goal that could not be written (the disk was full) is written when there is room again: without this its state.json says `running`
        for ever (the panel shows a goal that is long over) until the next start of the service marks it lost."""
        if not self.unwritten or time.monotonic() - self._retried < RETRY_WRITES:
            return
        self._retried = time.monotonic()
        for gid, goal in list(self.unwritten.items()):
            try:
                self.write_goal(goal)
            except OSError:
                return
            del self.unwritten[gid]
            self.log("goal %s: its end is written now (the disk has room again)" % gid)

    def wait_ready(self, timeout=10):
        return self._ready.wait(timeout)

    def shutdown(self):
        """Thread-safe: end the loop, the run in progress and the reader."""
        self.stopping = True
        with self._slots_lock:
            slots = list(self._slots.values())
        for slot in slots:
            with slot.cond:
                slot.cond.notify_all()
        sub = self.sub
        if sub is not None:
            sub.close()
        esub = self.event_sub
        if esub is not None:
            esub.close()

    def recover(self):
        """Goals of an earlier service that never ended. One that never started (queued, and not given to a goal that was running) runs again,
        in its order, with a `requeued` record. One in flight is lost: its state says so, the next goal of its session hears from the host what it
        did run, and a timer run's automation gets a `lost` line in its history (docs/sysop.md, a restart)."""
        try:
            names = os.listdir(self.paths.goals)
        except OSError:
            return
        found = []
        for name in names:
            p = os.path.join(self.paths.goals, name, "state.json")
            st = ipc.read_json(p)
            if isinstance(st, dict) and st.get("state") in ("queued", "running", "waiting_approval"):
                found.append((name, p, st))
        flight = [x for x in found if x[2].get("state") != "queued" or x[2].get("started")]
        taken = set()            # goals a lost goal was given (steering) and its brain took: they were in flight too
        for name, _p, _st in flight:
            gdir = os.path.join(self.paths.goals, name)
            got = ipc.read_json(os.path.join(gdir, "steer.delivered.json"))
            taken.update(got.get("ids") or [] if isinstance(got, dict) else [])
            taken.update(x.get("id") for x in ipc.read_jsonl(os.path.join(gdir, "answers.jsonl")) if isinstance(x, dict))
        waiting = [x for x in found if x not in flight and (x[2].get("id") or x[0]) not in taken]
        flight += [x for x in found if x not in flight and x not in waiting]
        for name, p, st in flight:
            self.lose(name, p, st)
        for name, p, st in sorted(waiting, key=lambda x: (x[2].get("created") or 0, x[0])):
            if self.schedule_of(st):
                self.lose(name, p, st, due_again=True)    # its late run replaces it (G77): requeued too, the schedule would run twice
            elif not self.requeue(st):
                self.lose(name, p, st)
        ipc.remove(self.paths.status)

    def schedule_of(self, st):
        """True when a goal is a run of a schedule that is still active."""
        if st.get("source") != "schedule" or not st.get("automation"):
            return False
        try:
            items = automod.load(self.paths)["items"]
        except (OSError, ValueError):
            return False
        x = next((y for y in items if y.get("id") == st["automation"]), None)
        return bool(x) and x.get("kind") == "schedule" and x.get("state") == "active"

    def lose(self, name, p, st, due_again=False):
        """A goal the restart cut short. `due_again`: a schedule's run that never started; the run is lost to its history, and the schedule
        is due again from when the run was queued, so it fires once after the start grace, said late, instead of this one requeued."""
        was = st.get("state")
        st.update(state="failed", error=LOST, error_code="lost", ended=self.clock(), pending=None)
        try:
            ipc.write_json(p, st)
        except OSError as e:           # a full disk: the service still starts; the goal is marked at the next start
            self.log("goal %s was %s when the sysop stopped, but its state cannot be written: %s" % (name, was, e.strerror or e))
            return
        self.audit.bind(st.get("id"), st.get("source")).append("lost", was=was, error=LOST)
        self.log("goal %s was %s when the sysop stopped: marked failed (lost)" % (name, was))
        if due_again:
            self.lose_run(name, st, due=st.get("created"))
        if not st.get("started"):
            return                     # it never ran: no action to tell, no run that began
        try:
            history.add_restart_note(self.paths, self.restart_note(name, st), session=st.get("session") or sessions.DEFAULT_SESSION)
        except Exception as e:         # the note is a courtesy to the brain: never the reason the service does not start
            self.log("goal %s: cannot keep the restart note: %r" % (name, e))
        if st.get("automation") and not due_again:
            self.lose_run(name, st)

    def lose_run(self, name, st, due=None):
        """The `lost` line of a timer run in its automation's history; with `due`, the schedule is due again by then (at the latest)."""
        entry = {"run": st.get("run"), "goal": st.get("id") or name, "t": st["ended"], "state": "lost", "quiet": False,
                 "summary": "cut short by a restart", "error_code": "lost_run", **({"interim": True} if st.get("interim") else {})}

        def fn(d):
            automod.record_run(d, st["automation"], entry)
            x = next((y for y in d["items"] if y.get("id") == st["automation"]), None)
            if due and x and x.get("state") == "active" and x.get("next"):
                x["next"] = min(x["next"], due)
        try:
            automod.update(self.paths, fn)
        except Exception as e:
            self.log("goal %s: cannot record the lost run of %s: %r" % (name, st["automation"], e))

    def restart_note(self, name, st):
        """What the next goal of the session hears about a goal the restart cut short: the calls that did run (calls.jsonl)."""
        if st.get("source") in AUTO_SOURCES:
            what = "run %s of %s" % (st.get("run") or "?", st.get("automation_name") or st.get("automation") or "an automation")
        else:
            what = 'the goal "%s"' % " ".join(str(st.get("text") or "").split())[:160]
        did = history.describe_calls(ipc.read_jsonl(os.path.join(self.paths.goals, name, "calls.jsonl")))
        head = "the sysop restarted at %s while %s ran, and it was cut short. " % (time.strftime("%H:%M", time.localtime(self.clock())), what)
        if not did:
            return head + "None of its actions had run."
        return head + "These actions DID run (or failed) whatever your own record says; do not run them again unless the user asks:\n" + did

    def requeue(self, st):
        """A goal that never started, back in its session's queue as it was. False when its session is gone or archived."""
        sid = st.get("session") or sessions.DEFAULT_SESSION
        try:
            sid = sessions.normalize_id(sid)
        except sessions.SessionError:
            return False
        if sid != sessions.DEFAULT_SESSION:
            meta = sessions.get(self.paths, sid)
            if meta is None or meta.get("archived"):
                return False
        gid = st.get("id")
        if not gid or not isinstance(st.get("text"), str) or not st["text"].strip():
            return False
        goal = Goal(gid, str(st.get("source") or "unknown"), st["text"], self.clock, client_id=st.get("client_id"), session=sid)
        goal.created = st.get("created") or goal.created
        goal.automation = st.get("automation")
        goal.auto = {k: st[k] for k in AUTO_FIELDS if k in st} if goal.automation else {}
        slot = self._get_or_create_slot(sid)
        with slot.cond:
            slot.queue.append(goal)
            if goal.automation:
                self.auto_goal[goal.automation] = gid
            slot.cond.notify_all()
        self.audit.bind(gid, goal.source).append("requeued", session=sid, why="it never started before the sysop restarted")
        self.log("goal %s never started before the sysop stopped: queued again" % gid)
        return True

    def prune(self):
        """Keep the goal folders prune_plan keeps; never one that is queued or running (the service calls this at start, after every goal and
        after every rejected goal, so a flood of goals cannot fill the disk while it runs)."""
        live = set()
        with self._slots_lock:
            slots = list(self._slots.values())
        for slot in slots:
            with slot.cond:
                live.update(g.id for g in slot.queue)
                live.update(g.id for g in slot.steering)
                if slot.current is not None:
                    live.add(slot.current.id)
        entries = []
        try:
            for name in os.listdir(self.paths.goals):
                if name in live:
                    continue
                d = os.path.join(self.paths.goals, name)
                try:
                    with open(os.path.join(d, "state.json"), encoding="utf-8") as f:
                        g = json.load(f)
                except (OSError, ValueError):
                    g = None
                entries.append((name, os.path.getmtime(d), g if isinstance(g, dict) else None))
        except OSError:
            return
        entries.sort(key=lambda e: (e[1], e[0]))
        for name in prune_plan(entries, time.time()):
            shutil.rmtree(os.path.join(self.paths.goals, name), ignore_errors=True)

    # ---- the reader
    def read_goals(self):
        wait, hi = self.backoff[0], self.backoff[1]
        while not self.stopping:
            began = None
            try:
                sub = self.bus.subscribe(self.cfg.topic, self.cfg.group)
            except busclient.BusError as e:
                self.set_bus("down")
                self.log("the bus is not reachable (%s): retrying in %g s" % (e, wait))
            else:
                self.sub = sub
                if self.stopping:
                    # shutdown() ran between the broker's ack and this line, when self.sub was not yet there to close: the stream would stay
                    # open (and the broker would go on delivering goals to a service that is gone)
                    sub.close()
                    self.sub = None
                    return
                began = self.clock()
                self.set_bus("connected")
                try:
                    for env in sub:
                        try:
                            self.accept(env)
                        except Exception as e:      # one bad goal must not end the reader: the service would go on deaf
                            self.log("a goal could not be accepted: %r" % (e,))
                except busclient.BusError as e:
                    self.log("the goal stream broke: %s" % e)
                finally:
                    sub.close()
                    self.sub = None
                self.set_bus("down")
                if not self.stopping:
                    self.log("the goal stream ended: reconnecting")
            if self.stopping:
                return
            if began is not None and self.clock() - began > 10:
                wait = self.backoff[0]
            with self.cond:
                self.cond.wait(wait)
            wait = min(hi, wait * 2)

    def set_bus(self, st):
        if st != self.bus_state:
            self.bus_state = st
            self.status()

    def accept(self, env):
        """Take a goal. Gives the Goal, queued or failed (refused), or None for what is no goal at all."""
        with self._admit:
            return self._accept(env)

    def _accept(self, env):
        if not isinstance(env, dict) or env.get("_bad"):
            self.audit.append("rejected", reason="not a bus envelope")
            return
        if not isinstance(env.get("v", 1), int) or env.get("v", 1) > 1:
            self.audit.append("rejected", reason="envelope of a newer protocol version")
            return
        source = sanitize(str(env.get("source") or "unknown").lower(), "unknown")[:32]
        body = env.get("body")
        text = body.get("text") if isinstance(body, dict) else body
        raw_cid = body.get("client_id") if isinstance(body, dict) else None
        client_id = raw_cid.strip() if isinstance(raw_cid, str) and re.fullmatch(r"[A-Za-z0-9._:-]{1,128}", raw_cid.strip()) else None
        raw_sess = (body.get("session") or body.get("session_id")) if isinstance(body, dict) else None
        sid, sess_err = sessions.DEFAULT_SESSION, None
        if raw_sess is not None and str(raw_sess).strip():
            try:
                sid = sessions.normalize_id(raw_sess)
            except sessions.SessionError as e:
                sess_err = str(e)
        gid = self.new_id(env.get("id"))
        goal = Goal(gid, source, text if isinstance(text, str) else "", self.clock, client_id=client_id, session=sid)
        aud = self.audit.bind(gid, source)
        gdir = self.paths.goal_dir(gid)
        pathsmod.private_dir(gdir)
        reason, code = None, ""
        steer_into = None
        slot = None
        if sess_err:
            reason = sess_err
        elif sid != sessions.DEFAULT_SESSION:
            meta = sessions.get(self.paths, sid)
            if meta is None:
                reason = "unknown session %r" % (sid,)
            elif meta.get("archived"):
                reason = "session %r is archived" % (sid,)
        if reason is None:
            if not isinstance(text, str) or not text.strip():
                reason = 'the goal has no text (the body is {"text": "..."} or plain text)'
            elif len(text) > MAX_GOAL_TEXT:
                reason = "the goal has %d characters, at most %d" % (len(text), MAX_GOAL_TEXT)
            else:
                goal.text = text.strip()
                slot = self._get_or_create_slot(sid)
                with slot.cond:
                    cur = slot.current
                    # queued timer runs do not hold a typed message back (it goes ahead of them below); a queued message of the user does
                    if (cur is not None and cur.state in ("running", "waiting_approval") and source in INTERACTIVE
                            and (cur.source in INTERACTIVE or cur.source in AUTO_SOURCES)
                            and all(g.source in AUTO_SOURCES for g in slot.queue)):
                        steer_into = cur.id
                    elif len(slot.queue) >= self.cfg.max_goals:
                        reason = "the queue is full (%d goals wait): this goal was dropped" % self.cfg.max_goals
                        code = "queue_full"
        if reason:
            self.rejected += 1
            goal.text = goal.text[:200]           # a rejected goal does not keep its text (a goal of 1 MiB, a hundred times, would fill the disk)
            aud.append("goal", text=goal.text, session=sid, peer=env.get("peer"), bus_id=env.get("id"))
            goal.state, goal.error, goal.error_code, goal.ended = "failed", reason, code, self.clock()
            self.write_goal(goal)
            aud.append("rejected", reason=reason, session=sid)
            self.log("goal %s rejected: %s" % (gid, reason))
            self.prune()
            self.status()
            return goal
        # the goal line, state.json and the queued line first, then the queue or the running goal: once there, the main loop may start it,
        # a stop drop it, the running goal take it, and this thread must not write `queued` over what they wrote (a stop waits for this:
        # poll_stop takes self._admit, which the caller holds)
        aud.append("goal", text=goal.text, session=sid, peer=env.get("peer"), bus_id=env.get("id"))
        self.write_goal(goal)
        aud.append("state", state="queued", session=sid, queue=len(slot.queue) + (0 if steer_into else 1))
        with slot.cond:
            cur = slot.current
            if steer_into and (cur is None or cur.id != steer_into or cur.state not in ("running", "waiting_approval")):
                steer_into = None             # the goal it was meant for ended meanwhile: it waits for its turn
            if steer_into:
                try:
                    ipc.append_jsonl(os.path.join(self.paths.goal_dir(steer_into), "steer.jsonl"),
                                     {"id": goal.id, "t": self.clock(), "source": source, "text": goal.text})
                    goal.steer_into = steer_into
                    slot.steering.append(goal)
                except OSError as e:
                    self.log("goal %s: cannot pass it to the running goal (%s): it waits for its turn" % (gid, e))
                    steer_into = None
            if not steer_into:                # the queue was not full (the check above; only this thread and enqueue_auto, under _admit, add)
                # someone waits for this goal and nobody for a timer run: it goes ahead of queued runs, behind the other goals, in order
                slot.queue.insert(1 + max((i for i, g in enumerate(slot.queue) if g.source not in AUTO_SOURCES), default=-1), goal)
            slot.cond.notify_all()
        self.status()
        return goal

    def goal_of(self, client_id):
        """The id of the goal somebody already sent under this name (control.py), or None."""
        for name in os.listdir(self.paths.goals):
            g = ipc.read_json(os.path.join(self.paths.goals, name, "state.json"))
            if isinstance(g, dict) and g.get("client_id") == client_id:
                return name
        return None

    def new_id(self, bus_id):
        base = sanitize(bus_id, "g%d" % int(self.clock() * 1000))
        gid, n = base, 1
        while os.path.exists(self.paths.goal_dir(gid)):
            n += 1
            gid = "%s-%d" % (base, n)
        return gid

    def next_goal(self, timeout):
        with self.cond:
            if not self.queue and not self.stopping:
                self.cond.wait(timeout)
            return self.queue.popleft() if self.queue and not self.stopping else None

    # ---- files
    def write_goal(self, goal):
        ipc.write_json(os.path.join(self.paths.goal_dir(goal.id), "state.json"), goal.as_dict())

    def refresh_autonomy(self):
        """The effective autonomy: <state>/sysop/config.json's when it has a valid one, else SWARMBOX_SYSOP_AUTONOMY. A damaged file is said once
        (again only when it changes) and ignored. status.json then shows this level: the service is its only writer."""
        level, err = config.file_autonomy(os.path.join(self.paths.state, "config.json"))
        if err and err != self._config_error:
            self.log("ignored, autonomy stays %s: %s" % (self.env_autonomy, err))
        self._config_error = err
        want = level or self.env_autonomy
        settings, serr = config.file_settings(os.path.join(self.paths.state, "config.json"))
        if serr and serr != err and serr != self._settings_error:
            self.log("ignored: %s" % serr)
        self._settings_error = serr
        # the app's other settings: each valid one of the file, else the variable's
        keep = {k: getattr(self.env_cfg, k) for k in config.FILE_KEYS if k != "autonomy"}
        new = self.cfg._replace(**dict(keep, **{k: v for k, v in settings.items() if k != "autonomy"}), autonomy=want)
        if new != self.cfg:
            self.cfg = new

    def watch_settings(self):
        """Between two goals: when config.json changed since it was last read, its settings are taken now (status.json says them) and
        on_settings gets the new config. True when it changed."""
        try:
            st = os.stat(os.path.join(self.paths.state, "config.json"))
            seen = (st.st_mtime_ns, st.st_size)
        except OSError:
            seen = None
        if seen == self._settings_seen:
            return False
        first = self._settings_seen is False
        self._settings_seen = seen
        before = self.cfg
        self.refresh_autonomy()
        if first or self.cfg == before:
            return False
        self.status()
        if self.on_settings is not None:
            try:
                self.on_settings(self.cfg)
            except Exception as e:
                self.log("cannot apply the new settings: %r" % e)
        return True

    def login_state(self):
        try:
            return connect.login_state(brain.options(self.cfg.brain), os.environ)
        except Exception:        # a broken agent.conf: no login to say
            return {"via": "none", "connect": False}

    def status(self, final=False):
        """Write status.json. The state is read AND written under one lock: two threads call this (the reader when a goal arrives, the main thread when
        it starts it), and a state read first but written last would leave an old file (found by the end-to-end test of version 1: the panel showed `1 queued, idle`
        for the whole goal, so the countdown and the approval were never shown and the veto key had nothing to act on)."""
        with self.status_lock:
            with self._slots_lock:
                slots = dict(self._slots)
            sess_map = {}
            for sid, slot in slots.items():
                with slot.cond:
                    sq = [dict({"id": g.id, "source": g.source, "text": g.text[:200], "queued": g.created},
                               **{k: g.auto[k] for k in ("automation_name", "run") if k in g.auto}) for g in slot.queue]
                    scur = slot.current.id if slot.current else None
                sess_map[sid] = {
                    "current": scur,
                    "queue": sq,
                    "busy": scur is not None,
                    "sleeping": bool(sid != sessions.DEFAULT_SESSION and scur is None and not sq and not slot.runtime.alive() and bool(history.session_id(self.paths, session=sid))),
                }
            def_s = sess_map.get(sessions.DEFAULT_SESSION, {"current": None, "queue": []})
            st = {"pid": os.getpid(), "version": __version__, "started": self.started, "updated": self.clock(),
                  "bus": "stopped" if final else self.bus_state, "current": def_s["current"], "queue": def_s["queue"],
                  "sessions": sess_map,
                  "rejected": self.rejected,
                  "settings": {"topic": self.cfg.topic, "group": self.cfg.group, "autonomy": self.cfg.autonomy, "countdown": self.cfg.countdown, "brain": self.cfg.brain.split()[0], "model": self.cfg.model,
                               "max_steps": self.cfg.max_steps, "max_seconds": self.cfg.max_seconds, "max_goals": self.cfg.max_goals,
                               "autoname": bool(getattr(self.cfg, "autoname", True)), "autocontext": bool(getattr(self.cfg, "autocontext", True)),
                               "summaries": getattr(self.cfg, "summaries", "auto"), "sandbox": self.sandbox_state},
                  # how the brain logs in (connect.login_state): the Studio offers Connect when it has no login and its agent can
                  "login": self.login_state()}
            key = json.dumps({k: v for k, v in st.items() if k != "updated"}, sort_keys=True)
            if key == self._last_status and not final:
                return
            self._last_status = key
            try:
                ipc.write_json(self.paths.status, st)
            except OSError as e:
                self.log("cannot write status.json: %s" % e)

    # ---- stop
    def poll_stop(self, slot=None):
        """Take a stop request. Returns True when it ends the goal that runs now in `slot` (default: default slot)."""
        check_slot = slot or self._default_slot
        if not os.path.exists(self.paths.stop_request):
            return check_slot.stop_current
        # taken and applied between two admissions (_admit, then the lock of the queue): `swarmbox-sysop stop` says "taken" once the file is
        # gone, so a goal sent after that is not dropped by it, and a goal whose admission had begun is dropped, not started after the stop
        dropped = []
        with self._admit:
            req = ipc.take_stop(self.paths)
            if req is None:
                return check_slot.stop_current
            target = req.get("goal")
            # no goal named: the goal that runs now, and only it (the queue keeps its place); "all" also drops the queue and what steers
            drop_all = target is None and bool(req.get("all"))
            target_sess = req.get("session")
            with self._slots_lock:
                if target_sess:
                    s = self._slots.get(str(target_sess).strip().lower())
                    targets = [s] if s is not None else []
                else:
                    targets = list(self._slots.values())
            for sl in targets:
                with sl.cond:
                    if drop_all:
                        dropped.extend(sl.queue)
                        sl.queue = collections.deque()
                    elif target is not None:
                        dropped.extend(g for g in sl.queue if g.id == target)
                        sl.queue = collections.deque(g for g in sl.queue if g.id != target)
                    if sl.current is not None and (target is None or target == sl.current.id):
                        # what was typed to the goal that runs (steering) ends with it
                        dropped.extend(sl.steering)
                        sl.steering = []
                        sl.stop_current = True
                        self.audit.bind(sl.current.id, sl.current.source).append("decision", decision="stop", why="stop request", session=sl.sid)
                    sl.cond.notify_all()
        for g in dropped:
            g.state, g.error, g.ended = "stopped", "stopped before it started", self.clock()
            try:
                self.write_goal(g)
            except OSError as e:
                self.log("goal %s: cannot write its state: %s" % (g.id, e.strerror or e))
            self.audit.bind(g.id, g.source).append("state", state="stopped", why="stop request, queued", session=g.session)
        self.status()
        return check_slot.stop_current

    # ---- one goal
    def refresh(self, goal, slot=None):
        """Rebuild the live parts of the state of a running goal from the files of the MCP server; write it when it changed."""
        sl = slot or self._default_slot
        gdir = self.paths.goal_dir(goal.id)
        if sl.steering:
            self.settle_steering(goal, final=False, slot=sl)
        goal.say = [{"t": x.get("t"), "text": x.get("text")} for x in ipc.read_jsonl(os.path.join(gdir, "say.jsonl"))][-20:]
        calls = ipc.read_jsonl(os.path.join(gdir, "calls.jsonl"))
        goal.steps = sum(1 for c in calls if c.get("tool") not in FREE_TOOLS)
        goal.calls = calls[-RECENT_CALLS:]
        pend = ipc.read_json(os.path.join(gdir, "pending_action.json"))
        goal.pending = pend if isinstance(pend, dict) else None
        if goal.state in ("running", "waiting_approval"):
            goal.state = "waiting_approval" if goal.pending else "running"
        done = ipc.read_json(os.path.join(gdir, "done.json"))
        if isinstance(done, dict):
            goal.summary = str(done.get("summary", ""))
            goal.quiet = quiet_of(goal, done, calls)
        before = goal._written
        now = json.dumps(goal.as_dict(), sort_keys=True)
        if now != before:
            goal._written = now
            self.write_goal(goal)
            if before is not None and json.loads(before)["state"] != goal.state:
                self.audit.bind(goal.id, goal.source).append("state", state=goal.state)

    def sandbox(self):
        """landlock | off (SWARMBOX_SYSOP_SANDBOX=0) | unavailable (no Landlock in this kernel or container)"""
        if os.environ.get("SWARMBOX_SYSOP_SANDBOX", "1") == "0":
            return "off"
        return "landlock" if landlock.abi() else "unavailable"

    def execute(self, goal, slot=None):
        sl = slot or self._default_slot
        sid = sl.sid
        aud = self.audit.bind(goal.id, goal.source)
        sl.current, sl.stop_current = goal, False
        goal.state, goal.started = "running", self.clock()
        gdir = self.paths.goal_dir(goal.id)
        events = eventsmod.EventLog(os.path.join(gdir, "events.jsonl"), self.clock, self.log)
        events.emit("state", state="running", source=goal.source, session=sid, text=goal.text[:4000],
                    **({"automation": goal.automation, **goal.auto} if goal.automation else {}))
        host = None
        code = ""                 # the error_code of a failure of the service itself (explain_code)
        try:
            self.refresh_autonomy()   # the level of this goal: the phone's choice may have changed since the last one
            meta = sessions.get(self.paths, sid) or sessions.default_entry()
            eff_autonomy = meta.get("autonomy") or self.cfg.autonomy
            eff_scope = meta.get("scope") or "all"
            eff_cfg = self.cfg._replace(autonomy=eff_autonomy) if eff_autonomy != self.cfg.autonomy else self.cfg
            self.status()             # first: whoever sees the goal running (state.json) finds it current in status.json too
            self.write_goal(goal)
            aud.append("state", state="running", session=sid)
            deadline = (goal.started + eff_cfg.max_seconds) if (eff_cfg.max_seconds and eff_cfg.max_seconds > 0) else None
            opts = brain.options(eff_cfg.brain)
            b_adapter = brain.brain_adapter.adapter_for(opts)
            brain_key = opts.get("agent") or eff_cfg.brain
            ctx = os.path.join(gdir, "context.json")
            ipc.write_json(ctx, {"goal": goal.id, "source": goal.source, "session": sid, "scope": eff_scope, "goal_dir": gdir, "audit": self.paths.audit,
                                 "autonomy": eff_cfg.autonomy, "countdown": eff_cfg.countdown, "approval_timeout": eff_cfg.approval_timeout,
                                 "max_steps": eff_cfg.max_steps, "deadline": deadline, "automation": goal.automation or "",
                                 "asked": goal.text[:1000] if goal.source in ASKED_FROM else "", "lang": self.box_lang(),
                                 "brain_format": opts.get("format") or ""})
            resident = brain.is_resident(eff_cfg.brain)
            # the MCP server runs here, outside the brain's sandbox; the brain starts only the proxy that reaches its socket. One server
            # per goal, also for a resident brain: its proxy reconnects to the stable socket of the brain at each goal
            sock = self.paths.mcp_socket(sessions.mcp_socket_key(sid) if resident else goal.id)
            host = brain.McpHost(sock, brain.server_env(ctx, self.paths, self.libdir), events, self.log)
            host.start()
            prev_sid = history.session_id(self.paths, session=sid, brain=brain_key)
            resuming = bool(prev_sid and opts["resume"])
            home = brain.prepare_home(sessions.brain_home(self.paths, sid))
            if resident:
                start_error = self.ensure_runtime(prev_sid, opts, home, sock, slot=sl, cfg=eff_cfg)
            else:
                start_error = None
                mcp = os.path.join(gdir, "mcp.json")
                prep_mcp = getattr(b_adapter, "prepare_mcp_config", None)
                if callable(prep_mcp):
                    mcp = prep_mcp(mcp, ctx, self.paths, self.libdir, socket_path=sock, home=home)
                else:
                    brain.write_mcp_config(mcp, ctx, self.paths, self.libdir, socket_path=sock)
                prompt_text = brain.system_prompt(goal.source, eff_cfg.max_steps, eff_cfg.max_seconds, eff_cfg.autonomy, adapter=b_adapter)
                pfile = os.path.join(gdir, "system-prompt.txt")
                with open(pfile, "w", encoding="utf-8") as f:
                    f.write(prompt_text)
                os.chmod(pfile, 0o600)
                prep_home = getattr(b_adapter, "prepare_home", None)
                extra_values = prep_home(home, prompt_text, {"socket": sock, "reconnect": False}, cfg=eff_cfg) if callable(prep_home) else {}
                argv, env = brain.build(eff_cfg, gdir, mcp, goal.source, pfile, session_id=prev_sid, adapter=b_adapter, extra_values=extra_values)
            kw = {"popen": self.popen} if self.popen else {}

            def stop_check():
                if self.stopping:
                    sl.stop_current = True
                polled = self.poll_stop() if sl is self._default_slot else self.poll_stop(slot=sl)
                if polled or sl.stop_current:
                    if not os.path.exists(os.path.join(gdir, "stopped")):
                        open(os.path.join(gdir, "stopped"), "w").close()
                    return True
                return False

            def on_start(pid):
                goal.brain["pid"] = pid
                self.refresh(goal, slot=sl)
            # Pre-seed a fresh, nonce-framed workspace snapshot + conversation history so the brain has immediate awareness
            # without spending Turn 1 calling box_state. When resuming a persistent Claude Code session, skip the lossy
            # text history block since the session already holds the full conversation and prompt cache.
            parts = []
            if eff_scope != "all":
                parts.append("[sysop session %s — scope: %s; focus on tabs in this scope]" % (sid, eff_scope))
            if os.environ.get("SWARMBOX_SYSOP_PRESEED", "1") != "0":
                try:
                    ws = tabsclient.Tabs(read_timeout=5.0).box_state("workspace")
                    if isinstance(ws, dict) and ("folders" in ws or "shells" in ws):
                        parts.append(mcpserver.format_box_state(ws, "workspace"))
                except Exception:
                    pass
            if not resuming:
                try:
                    before = history.conversation(history.load(self.paths), goal.id, self.clock(), since=history.since(self.paths, session=sid), session=sid)
                except Exception as e:      # a damaged folder of an old goal must not stop this one
                    self.log("goal %s: no conversation so far (%r)" % (goal.id, e))
                    before = ""
                if before:
                    parts.append(before)
            extra = self.memory_block()
            if extra:
                parts.append(extra)
            note = history.stop_note(self.paths, session=sid) if resuming else ""
            if note:
                # the session of a stopped goal may hold a call that ran as refused (docs/sysop-design.md, "Streaming"): the host's record wins
                parts.append("[note from the host: the previous goal was stopped by the user. These actions DID run (or failed) whatever your "
                             "own record of that goal says; do not run them again unless the user asks:\n" + note + "\n]")
            history.save_stop_note(self.paths, "", session=sid)
            lost = history.restart_note(self.paths, session=sid)
            if lost:
                # a goal cut short by a restart ran tools the brain may not know of (a new process, or a session with half a turn)
                parts.append("[note from the host: " + lost + "\n]")
                history.add_restart_note(self.paths, "", session=sid)
            if resident:
                # the system prompt of a resident brain is fixed for the life of its process: the source of each goal comes with it,
                # first, so a message never starts with a slash command either
                heard = "[" + brain.source_note(goal.source) + "]\n\n" + "\n\n".join(parts + ["The goal now (" + goal.source + "):\n" + goal.text])
            elif parts:
                heard = "\n\n".join(parts) + "\n\nThe goal now (" + goal.source + "):\n" + goal.text
            else:
                heard = goal.text

            def think(text):
                if resident:
                    on_start(sl.runtime.proc.pid)
                    return sl.runtime.run_goal(eff_cfg, text, gdir, stop_check, lambda: self.refresh(goal, slot=sl), deadline, events, opts,
                                               clock=self.clock, log=self.log)
                return brain.run(eff_cfg, text, goal.source, gdir, argv, env, stop_check, lambda: self.refresh(goal, slot=sl), deadline,
                                 clock=self.clock, on_start=on_start, opts=opts, home=home, events=events, sandbox=self.sandbox() != "off",
                                 log=self.log, **kw)
            if resident and start_error:
                res = brain.Result("failed", start_error)
            else:
                res = think(heard)
                if (resident and res.refused and res.outcome == "failed" and brain.error_fields(res.error)["code"] == "incomplete"
                        and not sl.stop_current and sl.runtime.alive()):
                    # the CLI refused a call the brain made by a bare name, before any server saw it: that call did nothing, so
                    # the brain gets the goal once more, in its session and on the same server, with the full names (a one-shot brain does
                    # not: the server of the goal takes one connection)
                    first = os.path.join(gdir, "stream.jsonl")
                    if os.path.exists(first):
                        os.replace(first, os.path.join(gdir, "stream.1.jsonl"))      # the refused attempt stays on disk, beside the retry's
                    goal.brain["retried"] = res.refused
                    aud.append("retry", session=sid, refused=res.refused)
                    self.log("goal %s: the brain called %s by bare names: retried once with the full names" % (goal.id, ", ".join(res.refused)))
                    before = res
                    note = brain.retry_note(before.refused, b_adapter=b_adapter)
                    if note:
                        res = think(note)
                    res.refused = list(dict.fromkeys(before.refused + res.refused))
                    if isinstance(before.cost, (int, float)):
                        res.cost = round(before.cost + (res.cost or 0), 6)      # the goal's cost: both turns
            if res.session_id:
                history.save_session_id(self.paths, res.session_id, session=sid, brain=brain_key)
            elif resuming and res.outcome == "failed" and re.search(r"session|resume|conversation", res.error or "", re.I):
                # Stale/missing persistent session: clear it so the next turn starts cleanly.
                history.save_session_id(self.paths, "", session=sid, brain=brain_key)
        except brain.McpHostError as e:
            self.log("goal %s: %s" % (goal.id, e))
            res = brain.Result("failed", "the MCP server of the goal could not start: %s" % e)
        except Exception as e:             # a bug here must not kill the service: this goal fails, the next one runs
            self.log("goal %s: internal error: %r\n%s" % (goal.id, e, traceback.format_exc().rstrip()))
            res = brain.Result("failed", explain(e))
            code = explain_code(e)
        finally:
            if host is not None:
                host.stop()
        goal.state, goal.ended, goal.error, goal.note = res.outcome, self.clock(), res.error, res.note
        self.settle_steering(goal, final=True, slot=sl)
        goal.error_code = code if res.outcome == "failed" else ""
        if res.outcome == "failed" and not code:
            # the brain's own failure as a code and its fields: the Studio words it; goal.error keeps the raw sentence (log, CLI, steps)
            f = brain.error_fields(res.error)
            goal.error_code, goal.error_until, goal.error_status = f["code"], f.get("until"), f.get("status")
        if self.stopping and res.outcome == "stopped":
            goal.error, goal.error_code = "the sysop service was stopped", "service_stopped"
        if res.summary:
            goal.summary = res.summary
        done = ipc.read_json(os.path.join(gdir, "done.json"))
        calls = ipc.read_jsonl(os.path.join(gdir, "calls.jsonl"))
        goal.quiet = res.outcome == "done" and quiet_of(goal, done, calls)
        if isinstance(done, dict) and done.get("quiet") is True and not goal.quiet and res.outcome == "done":
            goal.brain["quiet_cleared"] = loud_because(done, calls) or [goal.source]     # diagnosis: the brain asked quiet, the host said no
        goal.brain.update({"exit": res.exit_code, "turns": res.turns, "cost": res.cost})
        if getattr(res, "refused", None):
            goal.brain["refused_tools"] = res.refused       # the sysop tools the CLI refused for their bare names (the steps say them)
        if getattr(res, "after_done", 0):
            goal.brain["after_done"] = res.after_done      # characters written after `done` and dropped (diagnosis)
        if res.session_id:
            goal.brain["session_id"] = res.session_id
        goal.pending = None
        leftover = ipc.read_json(os.path.join(gdir, "pending_action.json"))
        if isinstance(leftover, dict) and leftover.get("id"):
            try:
                ipc.append_jsonl(os.path.join(gdir, "approvals.jsonl"), {
                    "approval_id": str(leftover["id"]),
                    "outcome": "cancelled",
                    "decided_by": None,
                    "mode": leftover.get("mode") or "approve",
                    "decided_at": self.clock(),
                })
            except OSError:
                pass
        for name in ("pending_action.json", "decision.json"):
            ipc.remove(os.path.join(gdir, name))
        try:
            self.brain_breaker(goal)
        except Exception as e:       # a record that cannot be written: the goal ends all the same
            self.log("goal %s: brain breaker: %r" % (goal.id, e))
        if res.outcome == "failed" and disk_low(gdir):
            goal.error = (goal.error + " " if goal.error else "") + "(the disk of the box is almost full: free some space)"
            if not goal.error_code or goal.error_code.startswith("brain_") and not goal.error_code.startswith("brain_paused_"):
                goal.error_code, goal.error_until, goal.error_status = "disk_full", None, None     # the full disk is the likely cause
        # the last event of the stream before the state.json that ends the goal: whoever sees the goal over (the panel, a test) reads its
        # stream whole, the final state included (written the other way round, a reader under load saw "stopped" and a stream without it)
        events.emit("state", state=goal.state, session=sid, error=goal.error or "", error_code=goal.error_code, summary=(goal.summary or "")[:8000],
                    **({"error_until": goal.error_until} if goal.error_until else {}),
                    **({"quiet": True} if goal.quiet else {}))
        events.close()
        # the run's outcome before the state.json that ends the goal: whoever sees the goal over (a test, the next run that falls due
        # in that moment) finds its automation free, not still busy with it and skipped for a whole period
        if goal.automation:
            self.record_run(goal)
        goal.run_over = True
        try:
            self.refresh_final(goal)
        except Exception as e:       # not only OSError: the end of one goal must never end the service
            self.log("cannot write the end of goal %s: %r" % (goal.id, e))
            self.unwritten[goal.id] = goal
        if goal.state == "stopped":
            try:
                history.save_stop_note(self.paths, history.describe_calls(ipc.read_jsonl(os.path.join(gdir, "calls.jsonl"))), session=sid)
            except Exception as e:
                self.log("goal %s: cannot keep the stop note: %r" % (goal.id, e))
        aud.append("brain", **res.as_dict(), session=sid, note=res.note)
        aud.append("state", state=goal.state, session=sid, summary=goal.summary, error=goal.error, **({"quiet": True} if goal.quiet else {}))
        self.log("goal %s: %s%s" % (goal.id, goal.state, (" (%s)" % goal.error) if goal.error else ""))
        sl.last_active = self.clock()
        sl.current, sl.stop_current = None, False

    # ---- the brain breaker (docs/sysop-design.md, "Automations")
    def brain_breaker(self, goal):
        """Count the goals that fail with one brain error class in a row. At BRAIN_TRIP, pause every active automation with the reason and
        tell the user once: one notify, one system event, and this goal's reply (error_code brain_paused_<class>). A goal that succeeds ends
        the count and resumes what the breaker paused, with one system event. Automations made later and failing the same way are paused
        too; with nothing left to pause, nothing is said again."""
        cls = brain.error_class(goal.error) if goal.state == "failed" else ""
        with self._brain_lock:
            if goal.state == "done":
                self.brain_fails = ("", 0)
            elif cls:
                last, n = self.brain_fails
                self.brain_fails = (cls, n + 1 if last == cls else 1)
            else:
                return                   # stopped, or failed for another reason: the count stays
            trip = bool(cls) and self.brain_fails[1] >= BRAIN_TRIP
        now = self.clock()
        if trip:
            why = BRAIN_WHY[cls]
            look = automod.load(self.paths)
            if not any(x.get("state") == "active" for x in look["items"]):
                return
            until = goal.error_until if cls == "quota" else None
            paused = []
            automod.update(self.paths, lambda d: paused.extend(dict(x) for x in automod.pause_for_brain(d, why, now, until)))
            if not paused:
                return
            goal.error_code = "brain_paused_" + cls
            from .autoname import append_system_event
            names = ", ".join(automod.name_of(x) for x in paused[:5]) + (" and %d more" % (len(paused) - 5) if len(paused) > 5 else "")
            # the English text is for the audit, the CLI and the brain; the pages word the notify from its code, until and names (auto)
            text = ("The sysop's brain is not logged in" if cls == "login" else "The sysop's brain is out of quota") + \
                ": %d automation%s paused (%s). They resume after the next goal that succeeds." % (len(paused), "" if len(paused) == 1 else "s", names)
            nid = append_system_event(os.path.join(self.paths.state, "system_events.jsonl"), "notify", clock=self.clock, text=text, level="warn",
                                      goal=goal.id, source="sysop", code="brain_paused_" + cls, auto=self.names_of(paused),
                                      **({"until": until} if until else {}))
            # the pause event links to its notify: Events shows the two as one line
            self.auto_event_all("paused", paused, why=why, notify=nid, until=until)
            self.log("brain breaker: %d goals in a row failed (%s): %d automations paused" % (self.brain_fails[1], why, len(paused)))
        elif goal.state == "done":
            look = automod.load(self.paths)
            if not any(x.get("paused_by") == "brain" and x.get("state") == "paused" for x in look["items"]):
                return
            resumed = []
            automod.update(self.paths, lambda d: resumed.extend(dict(x) for x in automod.resume_after_brain(d, now)))
            if resumed:
                self.auto_event_all("resumed", resumed, why="the brain works again")
                self.log("brain breaker: goal %s succeeded: %d automations resumed" % (goal.id, len(resumed)))

    @staticmethod
    def names_of(items):
        """The names of many automations, as one short field: "Pulse, Watch +3"."""
        return ", ".join(automod.name_of(x) for x in items[:5]) + (" +%d" % (len(items) - 5) if len(items) > 5 else "")

    def auto_event_all(self, phase, items, why, notify="", until=None):
        """One system event for many automations (the brain breaker's pause and resume): auto names them, text lists them; a pause links
        to the breaker's notify (its id) and says when the quota comes back (until, epoch seconds)."""
        from .autoname import append_system_event
        ids = [x["id"] for x in items]
        append_system_event(os.path.join(self.paths.state, "system_events.jsonl"), "automation", clock=self.clock, phase=phase,
                            auto=self.names_of(items), text="; ".join(automod.describe(x) for x in items[:5]), why=why,
                            why_code=automod.why_code(why), ids=ids, **({"notify": notify} if notify else {}),
                            **({"until": until} if until else {}))
        self.audit.append("automation", action=phase, ids=ids, why=why)

    # ---- steering (docs/sysop-design.md, "Steering")
    def settle_steering(self, goal, final, slot=None):
        """The goals given to `goal` while it ran: one the brain took (steer.delivered.json) ends done; at the end of `goal`, one it never
        took runs as a goal of its own, first in the queue. Into a schedule or trigger run a goal is taken only when the brain answered it
        (answer, answers.jsonl): the answer is that goal's own reply, and one taken but not answered also runs as its own goal after the run."""
        sl = slot or self._default_slot
        gdir = self.paths.goal_dir(goal.id)
        answers = {}
        if goal.source in AUTO_SOURCES:
            answers = {x["id"]: x for x in ipc.read_jsonl(os.path.join(gdir, "answers.jsonl")) if isinstance(x, dict) and x.get("id")}
            taken = set(answers)
        else:
            got = ipc.read_json(os.path.join(gdir, "steer.delivered.json"))
            taken = set(got.get("ids") or []) if isinstance(got, dict) else set()
        with sl.cond:
            mine = [g for g in sl.steering if g.steer_into == goal.id]
            done = [g for g in mine if g.id in taken]
            back = [g for g in mine if g.id not in taken] if final else []
            sl.steering = [g for g in sl.steering if g not in done and g not in back]
            for g in reversed(back):
                g.steer_into = None
                sl.queue.appendleft(g)
            if back:
                sl.cond.notify_all()
        for g in done:
            g.state, g.ended, g.started = "done", self.clock(), g.created
            ans = answers.get(g.id)
            if ans:
                g.summary = str(ans.get("text") or "")
                g.note = "answered during the run %s" % goal.id
            else:
                g.summary = "Passed to the goal that was running."
                g.note = "steered into %s" % goal.id
            self.write_goal(g)
            self.audit.bind(g.id, g.source).append("state", state="done", session=sl.sid, why="given to the running goal %s" % goal.id)
        for g in back:
            self.audit.bind(g.id, g.source).append("state", state="queued", session=sl.sid, why="the running goal ended before it took it")
        if done or back:
            self.status()

    def agents_interrupted(self, found, box_restarted, at):
        """The agents that were working and that a restart stopped (agentwatch.py): one system event (the chat's line and the Events
        list), one audit record, and a note for the next goal."""
        from .autoname import append_system_event
        names = [str(a.get("name") or a.get("tab")) for a in found]
        listed = names[0] if len(names) == 1 else ", ".join(names[:-1]) + " and " + names[-1]
        hhmm = time.strftime("%H:%M", time.localtime(at))
        what = "box" if box_restarted else "sysop"
        text = "The %s restarted at %s. %s %s working and stopped." % (what, hhmm, listed, "was" if len(names) == 1 else "were")
        agents = [{"tab": a.get("tab") or "", "name": n, "agent": a.get("agent") or "", "gone": bool(a.get("gone"))} for a, n in zip(found, names)]
        append_system_event(os.path.join(self.paths.state, "system_events.jsonl"), "interrupted", clock=self.clock, text=text,
                            agents=agents, box=bool(box_restarted), at=at)
        self.audit.append("interrupted", agents=names, box=bool(box_restarted))
        self.stopped_note = ("[the %s restarted at %s, and these agents were working and stopped (the user has been told, with an action to "
                             "ask you to resume them; do not resume them unless the user asks):\n" % (what, hhmm)
                             + "\n".join("- %s (%s)" % (a["name"], "its tab is gone" if a["gone"] else "tab %s, now idle" % a["tab"])
                                         for a in agents) + "\n]")
        self.log("agents stopped by the restart: %s" % ", ".join(names))

    def box_lang(self):
        """The box language now (language.resolve: "pt-BR", "en-US"), "" when it has none or it cannot be read."""
        try:
            return language.resolve(self.paths.env) or ""
        except Exception:
            return ""

    def memory_block(self):
        """What the brain keeps outside its session, at the start of each goal: the box's language, its notes (names and first lines) and the
        automations. It never raises: a part that cannot be read is left out (a bad note is named once in serve.log), the goal runs."""
        out = []
        try:
            lang = language.block(self.paths.env)
        except Exception:
            lang = ""
        if lang:
            out.append(lang)
        bad = []
        try:
            idx = notes.index(self.paths, bad=bad)
        except Exception as e:          # never the reason a goal fails: the goal runs without the notes
            self.log("the notes cannot be listed: %r" % e)
            idx = ""
        for name in bad:
            if name not in self.bad_notes:          # once each, not at every goal
                self.bad_notes.add(name)
                self.log("note %s is skipped: not a regular file, or it cannot be read" % name)
        if idx:
            out.append("[your notes (the `note` tool reads one in full):\n" + idx + "\n]")
        try:
            box, now = self.box_lang(), self.clock()        # the times as a reply says them (G76), beside the raw stamps
            live = [automod.describe(x) + humantime.line(x, box, now) for x in automod.load(self.paths)["items"]
                    if x.get("state") in ("active", "paused")]
        except Exception:
            live = []
        if live:
            out.append("[your automations (schedule / trigger list, cancel, pause, resume):\n" + "\n".join("- " + x for x in live[:20]) + "\n]")
        note = getattr(self, "stopped_note", "")
        if note:
            self.stopped_note = ""
            out.append(note)
        return "\n\n".join(out)

    # ---- automations (docs/sysop-design.md, "Automations")
    def auto_busy(self, aid):
        """True when the last goal of an automation still waits or runs. A goal that ended and whose run is recorded (run_over) is not
        busy any more, though it is still its slot's current goal for the last lines of its end."""
        gid = self.auto_goal.get(aid)
        if not gid:
            return False
        with self._slots_lock:
            slots = list(self._slots.values())
        for sl in slots:
            with sl.cond:
                if any(g.id == gid for g in sl.queue) or (sl.current is not None and sl.current.id == gid and not sl.current.run_over):
                    return True
        return False

    def record_run(self, goal):
        """The run's outcome in its automation's history (automations.json): the panel, the CLI and the brain read it there, not in the chat."""
        entry = {"run": goal.auto.get("run"), "goal": goal.id, "t": goal.ended or self.clock(), "state": goal.state, "quiet": goal.quiet,
                 "summary": automod.one_line(goal.summary or goal.error)}
        if goal.auto.get("interim"):
            entry["interim"] = True
        if goal.state == "failed" and goal.error_code:
            entry["error_code"] = goal.error_code     # the Studio words a failed run's reason from it (sysop.fail_<cause>)
            if goal.error_until:
                entry["error_until"] = goal.error_until
        try:
            automod.update(self.paths, lambda d: automod.record_run(d, goal.automation, entry))
        except Exception as e:       # the history is a record: losing one line must not end the goal or the service
            self.log("goal %s: cannot record the run of %s: %r" % (goal.id, goal.automation, e))

    def auto_event(self, x, phase, **fields):
        from .autoname import append_system_event
        append_system_event(os.path.join(self.paths.state, "system_events.jsonl"), "automation", clock=self.clock, phase=phase, auto=x["id"],
                            text=automod.describe(x), **dict(automod.event_fields(x), why_code=automod.why_code(fields.get("why", x.get("why"))), **fields))
        self.audit.append("automation", action=phase, id=x["id"], **fields)

    def auto_ran(self, x, **fields):
        """A run that fired: the audit records it, the Events list does not (one row a minute would fill it); the run's outcome is in
        the automation's history (automations.json), which the Studio's Now view reads."""
        self.audit.append("automation", action="fired", id=x["id"], **fields)

    def enqueue_auto(self, x, reason):
        """A goal of the automation x, in the queue. False when the queue is full (the run is skipped)."""
        source = "schedule" if x.get("kind") == "schedule" else "trigger"
        sid = sessions.DEFAULT_SESSION
        raw_sid = x.get("session")
        if raw_sid:
            try:
                cand = sessions.normalize_id(raw_sid)
                meta = sessions.get(self.paths, cand)
                if meta and not meta.get("archived"):
                    sid = cand
            except sessions.SessionError:
                pass
        slot = self._get_or_create_slot(sid)
        gid = self.new_id("%s-%s-%d" % (x["id"], source[0], int(self.clock())))
        goal = Goal(gid, source, automod.frame(x, reason, self.clock(), self.box_lang()), self.clock, session=sid)
        goal.automation = x["id"]
        goal.auto = automod.run_fields(x, reason, self.clock())
        pathsmod.private_dir(self.paths.goal_dir(gid))
        with self._admit:
            with slot.cond:
                if len(slot.queue) >= self.cfg.max_goals:
                    return False
            # its files first, then the queue (as accept): the main loop may take it at once, and its `running` must not be overwritten
            aud = self.audit.bind(gid, source)
            aud.append("goal", text=goal.text, session=sid, automation=x["id"], automation_name=goal.auto["automation_name"], run=goal.auto["run"])
            self.write_goal(goal)
            aud.append("state", state="queued", session=sid, queue=len(slot.queue) + 1)
            with slot.cond:
                slot.queue.append(goal)
                self.auto_goal[x["id"]] = gid
                slot.cond.notify_all()
        self.status()
        return True

    def alive_path(self):
        return os.path.join(self.paths.state, "alive.json")

    def alive(self, force=False):
        """The sysop's sign of life, every ALIVE_EVERY seconds and at its end: the next start reads it to tell how long it was down."""
        now = self.clock()
        if not force and now - self._alive < ALIVE_EVERY:
            return
        self._alive = now
        try:
            ipc.write_json(self.alive_path(), {"at": now})
        except OSError as e:
            self.log("alive: %s" % e)

    def in_grace(self, now):
        """The first seconds after a start: no schedule fires while the agent tabs come back (docs/sysop-design.md, "Automations")."""
        try:
            grace = float(os.environ.get("SWARMBOX_SYSOP_START_GRACE", START_GRACE))
        except ValueError:
            grace = START_GRACE
        return self.started_at is not None and now - self.started_at < grace

    def run_schedules(self):
        """Fire the schedules that are due and end what is over. The record is read without the lock; it is taken (and the file written)
        only when something is due or over, so a quiet box writes nothing. Nothing fires in the start grace; after it, a schedule that was
        due while the sysop was down fires once, its reason "late: ...", and an `at` past its time by more than an hour is missed."""
        now = self.clock()
        try:
            look = automod.load(self.paths)
        except (OSError, ValueError):
            return
        grace = self.in_grace(now)
        if (grace or not automod.due(look, now)) and not automod.over(look, now):
            return
        fired, ended, skipped = [], [], []

        def fn(d):
            ended.extend(automod.expire(d, now))
            for x in ([] if grace else automod.due(d, now)):
                if automod.missed(x, now, self.started_at, self.down_from):
                    ended.append(x)
                    continue
                if self.auto_busy(x["id"]):
                    automod.skip_schedule(x, now)
                    skipped.append(dict(x))
                    continue
                ok = self.enqueue_auto(x, automod.late_reason(x, self.started_at, self.down_from) or "")
                if ok:
                    automod.ran(x, now)
                    fired.append(dict(x))
                else:
                    automod.skip_schedule(x, now)
                    skipped.append(dict(x, why_skipped="the queue is full"))
                if x.get("state") == "ended":
                    ended.append(x)
            automod.prune(d, now)
        try:
            automod.update(self.paths, fn)
        except (OSError, ValueError) as e:
            self.log("automations: %s" % e)
            return
        for x in fired:
            self.auto_ran(x)
        for x in skipped:
            self.auto_event(x, "skipped", why=x.get("why_skipped") or "its last goal still runs")
        for x in ended:
            self.auto_event(x, "ended", why=x.get("why", ""))
            self.watch.forget(x["id"])
            self.follows.forget(x["id"])

    def watch_box_events(self):
        """Subscribe to `box.events` on the bus so state/gone/stalled triggers fire immediately with zero polling."""
        wait, hi = self.backoff[0], self.backoff[1]
        while not self.stopping:
            began = None
            try:
                sub = self.bus.subscribe(box_events.TOPIC, "sysop-triggers")
            except busclient.BusError:
                pass
            else:
                self.event_sub = sub
                if self.stopping:
                    sub.close()
                    self.event_sub = None
                    return
                began = self.clock()
                try:
                    for env in sub:
                        if self.stopping:
                            break
                        try:
                            self.handle_box_event(env)
                        except Exception as e:
                            self.log("box.events trigger error: %r" % (e,))
                except busclient.BusError:
                    pass
                finally:
                    sub.close()
                    self.event_sub = None
            if self.stopping:
                return
            if began is not None and self.clock() - began > 10:
                wait = self.backoff[0]
            with self.cond:
                self.cond.wait(wait)
            wait = min(hi, wait * 2)

    @staticmethod
    def _box_event_transition(body):
        """Map a `box.events` or `tab.events` body to `(tab, state, gone)` or None if not a state transition."""
        if not isinstance(body, dict):
            return None
        tab = body.get("tab")
        ev = str(body.get("event") or "")
        if not isinstance(tab, str) or not tab or not ev:
            return None
        if ev == box_events.TAB_GONE:
            return tab, None, True
        if ev == box_events.STALLED:
            return tab, "stalled", False
        if ev in (box_events.DIALOG_OPENED, "blocked"):
            return tab, "blocked", False
        if ev in (box_events.TURN_STARTED, box_events.DIALOG_RESOLVED, "start"):
            return tab, "working", False
        if ev == box_events.TURN_ENDED:
            outcome = str(body.get("outcome") or "done").strip().lower()
            return tab, ("error" if outcome == "error" else "done"), False
        if ev in ("status", "turn"):
            st = str(body.get("state") or "idle").strip().lower().split(":", 1)[0]
            return tab, st, False
        return None

    def handle_box_event(self, env):
        """Process one envelope from `box.events` (or `tab.events`) and fire matching state/gone/stalled triggers."""
        body = env.get("body") if isinstance(env, dict) else None
        trans = self._box_event_transition(body)
        if trans is None:
            return
        self._saw_box_event = True
        tab, ev_state, gone = trans
        try:
            d = automod.load(self.paths)
        except (OSError, ValueError):
            return
        live = [
            x for x in d["items"]
            if x.get("kind") == "trigger"
            and x.get("state") == "active"
            and x.get("tab") == tab
            and x.get("when") != "text"
        ]
        now = self.clock()
        with self._watch_lock:
            for x in live:
                if x.get("follow"):
                    self.follows.note(x, ev_state, gone, now)      # it runs at the next turn of the timers, once the tab stayed at rest
        live = [x for x in live if not x.get("follow")]
        if not live:
            return
        hits = []
        with self._watch_lock:
            for x in live:
                reason = self.watch.on_event(x, ev_state, gone, now)
                if reason:
                    hits.append((x["id"], reason))
                elif gone and x.get("when") != "gone":
                    hits.append((x["id"], None))
        if hits:
            self._apply_trigger_hits(hits, now)

    def _has_sentinel(self):
        return self.event_driven or self._saw_box_event or os.path.exists(sentinelmod.sentinel_path(self.paths))

    def watch_automations(self):
        """The thread of the automations, apart from the goals (a schedule is due, and a tab changes, while a goal runs too): every
        TRIGGER_EVERY seconds the schedules that are due, and, while a text trigger is active (or when Sentinel is not running),
        a look at the tabs. What fires becomes a goal of the queue."""
        tabs = tabsclient.Tabs(read_timeout=5.0)
        while not self.stopping:
            self.alive()
            try:
                self.run_schedules()
            except Exception as e:
                self.log("schedules: %r" % e)
            try:
                self.look_follows(tabs)
            except Exception as e:
                self.log("follow-ups: %r" % e)
            try:
                self.look_triggers(tabs)
            except Exception as e:      # a look that fails (herdr-core away) is tried again at the next turn
                self.log("triggers: %r" % e)
            with self.cond:
                if not self.stopping:
                    self.cond.wait(TRIGGER_EVERY)

    def look_follows(self, tabs):
        """The follow-ups (automations.FollowWatch) whose tab came to rest run now. The tabs are listed only when one is due a look."""
        try:
            live = [x for x in automod.load(self.paths)["items"] if x.get("follow") and x.get("state") == "active" and not x.get("fired")]
        except (OSError, ValueError):
            return
        now = self.clock()
        with self._watch_lock:
            due = [x for x in live if self.follows.wants_look(x, now)]
        if due:
            try:
                rows = {t["tab"]: t for t in tabs.list_tabs() if isinstance(t, dict) and t.get("tab")}
            except tabsclient.TabsError:
                rows = None          # herdr-core is away: nothing is known, least of all that a tab is gone

            def screen_of(tab):
                try:
                    return (tabs.screen(tab) or {}).get("text")
                except tabsclient.TabsError:
                    return None
            for x in due if rows is not None else ():
                with self._watch_lock:
                    self.follows.look(x, rows.get(x["tab"]), lambda tab=x["tab"]: screen_of(tab), now)
        with self._watch_lock:
            hits = [(x["id"], reason) for x in live for reason in [self.follows.ready(x, now)] if reason]
        if hits:
            self._apply_trigger_hits(hits, now)

    def look_triggers(self, tabs):
        try:
            d = automod.load(self.paths)
        except (OSError, ValueError):
            return
        live = [x for x in d["items"] if x.get("kind") == "trigger" and x.get("state") == "active" and not x.get("follow")]
        if not live:
            return
        now = self.clock()
        hits = []
        if self._has_sentinel():
            # State/gone/stalled triggers are driven by `box.events` (zero polling).
            # Poll screen ONLY when a `when="text"` trigger exists.
            text_live = [x for x in live if x.get("when") == "text"]
            if not text_live:
                return
            for x in text_live:
                tab = x.get("tab")
                row = {"tab": tab}
                screen = None
                try:
                    screen = (tabs.screen(tab) or {}).get("text", "")
                except tabsclient.TabsError as e:
                    if e.code == "no_such_tab":
                        row = None
                    else:
                        screen = None
                with self._watch_lock:
                    reason = self.watch.look(x, row, screen, now)
                if reason:
                    hits.append((x["id"], reason))
                elif row is None:
                    hits.append((x["id"], None))
        else:
            rows = {t["tab"]: t for t in tabs.list_tabs() if isinstance(t, dict) and t.get("tab")}
            for x in live:
                row = rows.get(x.get("tab"))
                screen = None
                if x.get("when") == "text" and row is not None:
                    try:
                        screen = (tabs.screen(x["tab"]) or {}).get("text", "")
                    except tabsclient.TabsError:
                        screen = None
                with self._watch_lock:
                    reason = self.watch.look(x, row, screen, now)
                if reason:
                    hits.append((x["id"], reason))
                elif row is None and x.get("when") != "gone":
                    hits.append((x["id"], None))       # its tab is gone: the trigger ends
        if hits:
            self._apply_trigger_hits(hits, now)

    def _apply_trigger_hits(self, hits, now):
        fired, ended, skipped = [], [], []

        def fn(d2):
            for aid, reason in hits:
                try:
                    x = automod.find(d2, aid)
                except automod.AutomationError:
                    continue
                if x.get("state") != "active":
                    continue
                if reason is None:
                    automod.end(x, now, "its tab is gone")
                    ended.append(dict(x))
                    continue
                if x.get("follow"):
                    with self._watch_lock:
                        if self.follows.ready(x, now) != reason:
                            continue         # another message joined it since the look: its answer is still to come
                if self.auto_busy(aid) or not self.enqueue_auto(x, reason):
                    if x.get("follow"):
                        continue             # its tab is still at rest at the next turn: it runs then
                    x["last"] = now          # the cooldown starts again: a busy automation does not pile up goals
                    skipped.append(dict(x))
                    continue
                automod.ran(x, now)
                if x.get("follow"):
                    with self._watch_lock:
                        self.follows.ran(x, reason)
                    if reason != automod.BLOCKED_REASON:
                        x["fired"] = True
                fired.append(dict(x, reason=reason))
                if x.get("state") == "ended":
                    ended.append(dict(x))
        automod.update(self.paths, fn)
        for x in fired:
            self.auto_ran(x, reason=x["reason"])
        for x in skipped:
            self.auto_event(x, "skipped", why="its last goal still runs")
        for x in ended:
            self.auto_event(x, "ended", why=x.get("why", ""))
            with self._watch_lock:
                self.watch.forget(x["id"])

    def ensure_runtime(self, sid, opts, home, sock, slot=None, cfg=None):
        """The resident brain on the conversation's session (brain.Runtime.ensure). None, or why it cannot start."""
        sl = slot or self._default_slot
        return sl.runtime.ensure(cfg or self.cfg, opts, home, sock, self.paths, self.libdir, sid, sandbox=self.sandbox() != "off")

    def refresh_final(self, goal):
        gdir = self.paths.goal_dir(goal.id)
        goal.say = [{"t": x.get("t"), "text": x.get("text")} for x in ipc.read_jsonl(os.path.join(gdir, "say.jsonl"))][-20:]
        goal.texts = interim_texts(ipc.read_jsonl(os.path.join(gdir, "events.jsonl")))
        calls = ipc.read_jsonl(os.path.join(gdir, "calls.jsonl"))
        goal.steps = sum(1 for c in calls if c.get("tool") not in FREE_TOOLS)
        goal.calls = calls[-RECENT_CALLS:]
        self.write_goal(goal)
