"""Headless Sentinel daemon: observes herdr-core / swarmbox-tabs directly and publishes `box.events` + `tab.events`.

Runs as a background thread of `swarmbox-sysop serve` with ZERO dependency on Web Studio (`session-hub.mjs`):
  - Publishes `tab.events` (`start`, `turn`, `status`, `blocked`, `cwd`) so AutoNamer, Summarizer, and AutoContext
    operate headless.
  - Publishes the 6 canonical agent turn events on `box.events` (`agent.turn.started`, `agent.activity`,
    `agent.dialog.opened`, `agent.dialog.resolved`, `agent.stalled`, `agent.turn.ended`) + `tab.gone`.
  - Runs a lightweight 3-signal `agent.stalled` probe (transcript mtime/size + screen hash + /proc/<pid>/stat CPU)
    every PROBE_INTERVAL seconds ONLY for working or STATUS=none tabs, suppressing interactive TUIs and never
    using `terminal.attach`.
  - Persists current `{schema, updated, dialogs, stalled, pulses}` atomically to `<SB_RUN_DIR>/sysop/sentinel.json`
    (mode 0600) so `sysop-store.mjs` projects them to Web Studio and `/m/v1` v1.6.
"""
import ctypes
import hashlib
import json
import os
import shutil
import signal
import subprocess
import threading
import time

from . import box_events, ipc, policy, tabsclient
from .agents import registry

try:
    from . import observer_adapter as _observer_mod
except Exception:
    _observer_mod = None

SCHEMA = 1
POLL_INTERVAL = 2.0
PROBE_INTERVAL = 30.0
DEFAULT_STALL_SECONDS = 600.0
PULSE_INTERVAL = 1.0
# activity.json is written at most this often: it moves with every status message, and its readers count in minutes
ACTIVITY_WRITE_INTERVAL = 10.0

# Interactive programs that legitimately sit idle waiting for human keystrokes (never emit agent.stalled).
INTERACTIVE_TUIS = frozenset({
    "vim", "nvim", "vi", "nano", "less", "more", "man", "htop", "top", "ssh", "fzf", "screen",
})
REPL_PROGS = frozenset({"python", "python3", "ipython", "node", "irb"})


def _status_none_agents():
    """Registered agents that declare STATUS=none (no OSC 7501 status reporting)."""
    try:
        return frozenset(
            a["id"] for a in registry.agents()
            if str(a.get("status") or "").strip().lower() == "none"
        )
    except Exception:
        return frozenset()


def _pdeathsig():
    """Ask Linux to SIGTERM the `hc connect` child if the sysop process dies (even on SIGKILL)."""
    try:
        ctypes.CDLL("libc.so.6", use_errno=True).prctl(1, signal.SIGTERM, 0, 0, 0)
    except Exception:
        pass


def sentinel_path(paths):
    """Path to `<SB_RUN_DIR>/sysop/sentinel.json`."""
    return os.path.join(paths.run, "sentinel.json")


def activity_path(paths):
    """Path to `<SB_RUN_DIR>/sysop/activity.json`: when each tab last made progress (swarmbox-state's `last_activity_s`)."""
    return os.path.join(paths.run, "activity.json")


def stall_threshold_from_env(env=None):
    e = os.environ if env is None else env
    raw = str(e.get("SWARMBOX_SYSOP_STALL_SECONDS") or "").strip()
    if not raw:
        return DEFAULT_STALL_SECONDS
    try:
        v = float(raw)
        if v >= 1.0:
            return v
    except ValueError:
        pass
    return DEFAULT_STALL_SECONDS


def normalize_state(raw):
    if not isinstance(raw, str):
        return "idle"
    s = raw.strip().lower()
    if not s:
        return "idle"
    return s.split(":", 1)[0]


def _agent_kind(row):
    """Infer canonical agent id from a tab row (`agent`, `labels`, `status.app`, `cmd`)."""
    if not isinstance(row, dict):
        return "shell"
    labels = row.get("labels") if isinstance(row.get("labels"), dict) else {}
    status = row.get("status") if isinstance(row.get("status"), dict) else {}
    for cand in (
        row.get("agent"),
        labels.get("swarmbox.agent"),
        status.get("app"),
        (row.get("foreground") or {}).get("name") if isinstance(row.get("foreground"), dict) else None,
        row.get("cmd"),
    ):
        s = str(cand or "").strip()
        if not s:
            continue
        base = os.path.basename(s.split()[0]).lower()
        resolved = registry.resolve(base)
        if resolved:
            return resolved
    return "shell"


def _tab_cwd(row):
    if not isinstance(row, dict):
        return ""
    fg = row.get("foreground") if isinstance(row.get("foreground"), dict) else {}
    # swarmbox-tabs shortens the home to "~"; the other publisher of tab.events (session-hub.mjs) and the agents' own stores have the full path
    return os.path.expanduser(str(row.get("dir") or row.get("cwd") or fg.get("cwd") or ""))


def _tab_branch(row):
    if not isinstance(row, dict):
        return ""
    labels = row.get("labels") if isinstance(row.get("labels"), dict) else {}
    return str(row.get("branch") or labels.get("swarmbox.branch") or "")


def _foreground_info(row):
    """Return `(pid, name, argv)` for the foreground process of a tab row, if available."""
    fg = row.get("foreground") if isinstance(row.get("foreground"), dict) else {}
    pid = fg.get("pid") if isinstance(fg.get("pid"), int) else row.get("pid")
    if not isinstance(pid, int) or pid <= 0:
        pid = None
    raw_name = fg.get("name") or row.get("cmd") or ""
    name = os.path.basename(str(raw_name).strip().split()[0]).lower() if raw_name else ""
    argv = fg.get("argv") if isinstance(fg.get("argv"), list) else []
    return pid, name, [str(a) for a in argv]


def is_interactive_tui(row):
    """True when the tab's foreground process is an interactive editor, pager, SSH, or bare REPL."""
    _pid, name, argv = _foreground_info(row)
    if not name:
        return False
    if name in INTERACTIVE_TUIS:
        return True
    if name in REPL_PROGS:
        # Bare REPL (no script argument, or explicit interactive flag -i) is interactive;
        # a script like `python3 test.py` or `pytest` is NOT suppressed.
        if len(argv) <= 1 or "-i" in argv[1:]:
            return True
    return False


def read_proc_cpu(pid):
    """Read `(utime + stime)` clock ticks from `/proc/<pid>/stat`, or None if gone/unreadable."""
    if not isinstance(pid, int) or pid <= 0:
        return None
    try:
        with open("/proc/%d/stat" % pid, "r", encoding="utf-8", errors="replace") as f:
            data = f.read()
    except OSError:
        return None
    rparen = data.rfind(")")
    if rparen < 0:
        return None
    fields = data[rparen + 2:].split()
    # After `(comm)`, fields[0] is state (field 3), fields[11] is utime (field 14), fields[12] is stime (field 15).
    if len(fields) < 13:
        return None
    if fields[0] == "Z":
        return None
    try:
        return int(fields[11]) + int(fields[12])
    except ValueError:
        return None


def _default_transcript_stat(tab, row, observer=None, run_dir=None):
    """Return `(path, mtime_ns, size)` for the tab's L1 transcript, or None if not bound."""
    obs = observer if observer is not None else _observer_mod
    if obs is None or not hasattr(obs, "resolve_transcript"):
        return None
    agent = _agent_kind(row)
    pid, _name, _argv = _foreground_info(row)
    try:
        info = obs.resolve_transcript(
            agent,
            tab=tab,
            cwd=_tab_cwd(row),
            pid=pid,
            created_ms=row.get("created_ms"),
            run_dir=run_dir,
        )
    except Exception:
        return None
    path = info.get("path") if isinstance(info, dict) else None
    if not path:
        return None
    try:
        st = os.stat(path)
        return (path, st.st_mtime_ns, st.st_size)
    except OSError:
        return None


def _status_key(status):
    """What of a status counts as a move: its state, message and progress."""
    st = status if isinstance(status, dict) else {}
    return (st.get("state"), st.get("msg"), st.get("progress"))


def _infer_activity_kind(msg):
    low = str(msg or "").lower()
    if any(w in low for w in ("pytest", "test", "unittest", "jest", "vitest", "cargo test", "flutter test")):
        return "test"
    if any(w in low for w in ("edit", "write", "patch", "creat", "modif", "save")):
        return "edit"
    if any(w in low for w in ("search", "grep", "find", "read", "glob", "scan", "inspect")):
        return "search"
    if any(w in low for w in ("run", "exec", "build", "compile", "install", "git ", "bash", "shell")):
        return "shell"
    return "think"


def _fallback_dialog(tab, status, clock):
    """Safe L2 fallback DialogDescriptor when observer_adapter cannot extract options."""
    st = status if isinstance(status, dict) else {}
    kind = str(st.get("kind") or "permission").strip().lower()
    if kind not in box_events.DIALOG_KINDS:
        kind = "permission"
    msg = str(st.get("msg") or "").strip()
    now = int(clock())
    did = "dlg_%s_%d_%s" % (tab, now, hashlib.sha1(("%s:%s:%d" % (tab, msg, now)).encode("utf-8", "replace")).hexdigest()[:6])
    return box_events.normalize_dialog({
        "dialog_id": did,
        "kind": kind,
        "title": msg[:120] if msg else "Action required",
        "detail": msg,
        "risk": "medium",
        "options": [],
        "fallback": "raw_lens",
    })


class _TabTrack:
    __slots__ = (
        "state", "raw_status", "cwd", "agent", "title", "title_source", "labels",
        "turn_id", "turn_started_at", "dialog", "stalled_since", "last_activity",
        "last_pulse_at", "pulse", "probe_idle_since", "last_probe_at",
        "last_transcript_sig", "last_screen_hash", "last_cpu_ticks", "last_progress",
    )

    def __init__(self):
        self.state = ""
        self.raw_status = None
        self.cwd = ""
        self.agent = "shell"
        self.title = ""
        self.title_source = ""
        self.labels = {}
        self.turn_id = ""
        self.turn_started_at = None
        self.dialog = None
        self.stalled_since = None
        self.last_activity = ""
        self.last_pulse_at = 0.0
        self.pulse = None
        self.probe_idle_since = None
        self.last_probe_at = 0.0
        self.last_transcript_sig = None
        self.last_screen_hash = None
        self.last_cpu_ticks = None
        # when the tab was last seen to move (its status, transcript, screen or CPU), epoch s; None until a change is seen
        self.last_progress = None


class Sentinel:
    """Headless tab observer + 3-signal stall detector + `box.events`/`tab.events` publisher."""

    def __init__(
        self,
        bus,
        paths,
        tabs=None,
        clock=time.time,
        log=None,
        poll_interval=POLL_INTERVAL,
        probe_interval=PROBE_INTERVAL,
        stall_threshold=None,
        pulse_interval=PULSE_INTERVAL,
        observer=None,
        proc_cpu_reader=None,
        transcript_stat_reader=None,
        use_hc_events=None,
        hc_bin=None,
    ):
        self.paths = paths
        self.clock = clock
        self.log = log or (lambda _m: None)
        self.publisher = box_events.BusPublisher(bus=bus, source="sentinel", log=self.log)
        self.tabs = tabs or tabsclient.Tabs(read_timeout=5.0)
        self.poll_interval = float(poll_interval)
        self.probe_interval = float(probe_interval)
        self.stall_threshold = float(
            stall_threshold_from_env(getattr(paths, "env", None))
            if stall_threshold is None
            else stall_threshold
        )
        self.pulse_interval = float(pulse_interval)
        self.observer = observer if observer is not None else _observer_mod
        self.proc_cpu_reader = proc_cpu_reader or read_proc_cpu
        self.transcript_stat_reader = transcript_stat_reader
        env = getattr(paths, "env", None) or os.environ
        self.hc_bin = hc_bin or env.get("SB_TABS_HC_BIN") or env.get("SB_TABS_BIN") or "hc"
        # Enable hc push stream automatically only when using real Tabs (no custom SWARMBOX_SYSOP_TABS_CMD) and hc is installed.
        custom_tabs_cmd = bool(env.get(tabsclient.ENV_CMD))
        mux_off = str(env.get("SWARMBOX_MUX") or "").strip().lower() == "none"
        if use_hc_events is None:
            self.use_hc_events = (tabs is None) and (not custom_tabs_cmd) and (not mux_off) and bool(shutil.which(self.hc_bin))
        else:
            self.use_hc_events = bool(use_hc_events)

        self._lock = threading.Lock()
        self._cond = threading.Condition(self._lock)
        self._tracks = {}
        self._state_sig = ""
        self._activity_sig = "{}"      # nothing to write until a tab moves
        self._activity_written_at = None
        self._hc_proc = None
        self.stopping = False
        self.thread = None
        self.hc_thread = None

    # ---- lifecycle

    def start(self):
        if self.thread is not None:
            return
        self.stopping = False
        try:
            self.paths.make()
            self._persist_state(force=True)
        except OSError as e:
            self.log("sentinel: cannot initialize sentinel.json: %s" % e)
        self.thread = threading.Thread(target=self._loop, name="sysop-sentinel", daemon=True)
        self.thread.start()
        if self.use_hc_events:
            self.hc_thread = threading.Thread(target=self._hc_loop, name="sysop-sentinel-hc", daemon=True)
            self.hc_thread.start()

    def stop(self):
        with self._cond:
            self.stopping = True
            self._cond.notify_all()
        proc = self._hc_proc
        if proc is not None:
            try:
                proc.terminate()
            except OSError:
                pass
        if self.thread is not None:
            self.thread.join(timeout=2.0)
            self.thread = None
        if self.hc_thread is not None:
            self.hc_thread.join(timeout=2.0)
            self.hc_thread = None

    def _loop(self):
        while not self.stopping:
            try:
                self.poll_once()
            except Exception as e:
                self.log("sentinel poll error: %r" % (e,))
            with self._cond:
                if not self.stopping:
                    self._cond.wait(self.poll_interval)

    def _hc_loop(self):
        """Optional instant push listener via `hc connect` (`events.subscribe`), waking poll_once immediately."""
        while not self.stopping:
            proc = None
            try:
                proc = subprocess.Popen(
                    [self.hc_bin, "connect"],
                    stdin=subprocess.PIPE,
                    stdout=subprocess.PIPE,
                    stderr=subprocess.DEVNULL,
                    preexec_fn=_pdeathsig,
                )
                self._hc_proc = proc
                hello = json.dumps({"jsonrpc": "2.0", "id": 1, "method": "hello", "params": {"framed": False, "generation": 1}}) + "\n"
                sub = json.dumps({"jsonrpc": "2.0", "id": 2, "method": "events.subscribe", "params": {}}) + "\n"
                proc.stdin.write((hello + sub).encode("utf-8"))
                proc.stdin.flush()
                for raw in proc.stdout:
                    if self.stopping:
                        break
                    try:
                        msg = json.loads(raw.decode("utf-8", "replace"))
                    except ValueError:
                        continue
                    if msg.get("method") == "event":
                        ev = (msg.get("params") or {}).get("event") if isinstance(msg.get("params"), dict) else None
                        if isinstance(ev, dict) and ev.get("type") in ("status", "turn", "created", "removed", "finished", "labels"):
                            try:
                                self.poll_once(hc_event=ev)
                            except Exception as e:
                                self.log("sentinel hc-event error: %r" % (e,))
            except OSError:
                pass
            finally:
                self._hc_proc = None
                if proc is not None:
                    try:
                        proc.kill()
                    except OSError:
                        pass
                    try:
                        proc.wait(timeout=1.0)
                    except Exception:
                        pass
            with self._cond:
                if not self.stopping:
                    self._cond.wait(3.0)

    # ---- core observation

    def poll_once(self, hc_event=None):
        """Fetch current tabs once, emit state/turn/dialog transitions, run due stall probes, persist sentinel.json."""
        try:
            rows = self.tabs.list_tabs()
        except Exception as e:
            self.log("sentinel list_tabs failed: %s" % e)
            return
        self.process_tabs(rows, hc_event=hc_event)

    def process_tabs(self, rows, hc_event=None):
        """Process a list of tab rows (from `swarmbox-tabs list`) deterministically."""
        now = float(self.clock())
        by_tab = {r["tab"]: r for r in (rows or ()) if isinstance(r, dict) and r.get("tab")}
        dirty = False

        with self._lock:
            # 1. Handle closed tabs
            for tab in list(self._tracks.keys()):
                if tab not in by_tab:
                    tr = self._tracks.pop(tab)
                    if tr.dialog is not None:
                        self.publisher.emit_box(
                            box_events.dialog_resolved(tab, tr.dialog["dialog_id"], by="closed", ts=now)
                        )
                    self.publisher.emit_box(box_events.tab_gone(tab, ts=now))
                    dirty = True

            # 2. Process live tabs
            for tab, row in by_tab.items():
                if self._update_tab_locked(tab, row, now, hc_event=hc_event):
                    dirty = True

            if dirty:
                self._persist_state(now=now)
            self._persist_activity(now)

    def _update_tab_locked(self, tab, row, now, hc_event=None):
        dirty = False
        tr = self._tracks.get(tab)
        first_seen = tr is None
        if tr is None:
            tr = _TabTrack()
            self._tracks[tab] = tr

        status = row.get("status") if isinstance(row.get("status"), dict) else {}
        has_osc = bool(status and status.get("state"))
        state = normalize_state(status.get("state")) if has_osc else (tr.state or "idle")
        cwd = _tab_cwd(row)
        agent = _agent_kind(row)
        shell = policy.shell_state(row) if not has_osc and agent == "shell" else None
        if shell is not None:
            state = shell
        labels = row.get("labels") if isinstance(row.get("labels"), dict) else {}
        title = str(labels.get("swarmbox.title") or row.get("title") or row.get("name") or "")
        title_source = str(labels.get("swarmbox.title_source") or row.get("title_source") or "")

        prev_state = tr.state
        prev_cwd = tr.cwd
        prev_status = tr.raw_status
        tr.cwd = cwd
        tr.agent = agent
        tr.title = title
        tr.title_source = title_source
        tr.labels = dict(labels)
        tr.raw_status = dict(status)

        ev_type = hc_event.get("type") if isinstance(hc_event, dict) and hc_event.get("terminal") == tab else None
        if not first_seen and _status_key(status) != _status_key(prev_status):
            tr.last_progress = now

        # First sight: seed state (still open dialog if already blocked so gateway sees it immediately).
        if first_seen:
            tr.state = state
            if state == "working":
                tr.turn_id = "turn_%s_%d" % (tab, int(now * 1000))
                tr.turn_started_at = now
                if status.get("msg"):
                    tr.last_activity = str(status["msg"])[:200]
            elif state == "blocked":
                dlg = self._extract_dialog(tab, agent, status, now)
                if dlg is not None:
                    tr.dialog = dlg
                    self.publisher.emit_box(box_events.dialog_opened(tab, dlg, ts=now))
                    dirty = True
            return dirty

        # CWD change
        if prev_cwd and cwd and prev_cwd != cwd:
            self.publisher.emit_tab(
                box_events.tab_event("cwd", tab, cwd=cwd, agent=agent, state=state, title=title, title_source=title_source, labels=labels)
            )
        if shell is not None:
            return self._update_shell_locked(tab, tr, row, shell, prev_state, cwd, agent, now)

        # Transition: entering working
        if state == "working" and prev_state != "working":
            if tr.dialog is not None:
                self.publisher.emit_box(
                    box_events.dialog_resolved(tab, tr.dialog["dialog_id"], by="agent", ts=now)
                )
                tr.dialog = None
                dirty = True
            if tr.stalled_since is not None:
                tr.stalled_since = None
                dirty = True
            tr.probe_idle_since = None
            tr.turn_id = "turn_%s_%d" % (tab, int(now * 1000))
            tr.turn_started_at = now
            tr.state = "working"
            msg = str(status.get("msg") or "").strip()
            if msg:
                tr.last_activity = msg[:200]
            self.publisher.emit_tab(
                box_events.tab_event("start", tab, cwd=cwd, agent=agent, state="working", title=title, title_source=title_source, labels=labels)
            )
            self.publisher.emit_box(
                box_events.turn_started(
                    tab, tr.turn_id, prompt_preview=msg, cwd=cwd, branch=_tab_branch(row), agent=agent, ts=now
                )
            )
            if msg and self._emit_pulse(tr, tab, _infer_activity_kind(msg), msg, status.get("progress"), now):
                dirty = True
            return dirty

        # Transition: entering blocked
        if state == "blocked" and prev_state != "blocked":
            tr.state = "blocked"
            tr.probe_idle_since = None
            if tr.stalled_since is not None:
                tr.stalled_since = None
                dirty = True
            if tr.pulse is not None:
                tr.pulse = None
                dirty = True
            dlg = self._extract_dialog(tab, agent, status, now)
            if dlg is not None:
                tr.dialog = dlg
                self.publisher.emit_box(box_events.dialog_opened(tab, dlg, ts=now))
                dirty = True
            self.publisher.emit_tab(
                box_events.tab_event("blocked", tab, cwd=cwd, agent=agent, state="blocked", title=title, title_source=title_source, labels=labels)
            )
            return dirty

        # Transition: leaving blocked (dialog resolved)
        if prev_state == "blocked" and state != "blocked" and tr.dialog is not None:
            self.publisher.emit_box(
                box_events.dialog_resolved(tab, tr.dialog["dialog_id"], by="agent", ts=now)
            )
            tr.dialog = None
            dirty = True

        # Transition: finished work (working -> done|idle|error) or explicit hc turn event
        is_finished = (prev_state == "working" and state in ("done", "idle", "error")) or (ev_type == "turn")
        if is_finished:
            tr.state = state
            dur = (now - tr.turn_started_at) if tr.turn_started_at is not None else 0.0
            turn_id = tr.turn_id or ("turn_%s_%d" % (tab, int(now * 1000)))
            tr.turn_id = ""
            tr.turn_started_at = None
            tr.probe_idle_since = None
            if tr.stalled_since is not None:
                tr.stalled_since = None
                dirty = True
            if tr.pulse is not None:
                tr.pulse = None
                dirty = True
            outcome = "error" if state == "error" else "done"
            files_changed = self._read_files_changed(tab, agent, cwd, row)
            self.publisher.emit_tab(
                box_events.tab_event(
                    "turn" if ev_type == "turn" else "status",
                    tab, cwd=cwd, agent=agent, state=state, title=title, title_source=title_source, labels=labels,
                )
            )
            self.publisher.emit_box(
                box_events.turn_ended(
                    tab, turn_id, outcome=outcome, duration_s=dur, files_changed=files_changed,
                    exit_preview=str(status.get("msg") or ""), agent=agent, cwd=cwd, ts=now,
                )
            )
            return dirty

        tr.state = state

        # While working: emit throttled agent.activity pulse on status msg/progress changes
        if state == "working":
            msg = str(status.get("msg") or "").strip()
            prog = status.get("progress")
            if msg and (msg != tr.last_activity or (tr.pulse and tr.pulse.get("progress") != prog)):
                tr.last_activity = msg[:200]
                if self._emit_pulse(tr, tab, _infer_activity_kind(msg), msg, prog, now):
                    dirty = True

        # 3-signal stall probe (and STATUS=none agent dialog detection)
        needs_probe = (state == "working") or (not has_osc and agent in _status_none_agents())
        if needs_probe and (now - tr.last_probe_at >= self.probe_interval):
            if self._probe_tab_locked(tab, tr, row, has_osc, now):
                dirty = True

        return dirty

    def _update_shell_locked(self, tab, tr, row, state, prev_state, cwd, agent, now):
        """A shell reports no state: it works while a command runs in it (policy.shell_state). Its start and its end go on `box.events`
        only, for the sysop's triggers (a trigger `done` on a shell fires when the command it waits for ends); never on `tab.events`, so the
        namer, the summaries and the digests do not spend on a shell, and never a stall probe or a pulse: a quiet command is not stuck."""
        dirty = False
        if tr.dialog is not None:      # what ran in the tab before (an agent that exited to its shell) left it
            self.publisher.emit_box(box_events.dialog_resolved(tab, tr.dialog["dialog_id"], by="agent", ts=now))
            tr.dialog = None
            dirty = True
        if tr.stalled_since is not None or tr.pulse is not None:
            tr.stalled_since, tr.pulse = None, None
            dirty = True
        tr.probe_idle_since = None
        if state == "working" and prev_state != "working":
            tr.turn_id = "turn_%s_%d" % (tab, int(now * 1000))
            tr.turn_started_at = now
            self.publisher.emit_box(box_events.turn_started(
                tab, tr.turn_id, prompt_preview=str(row.get("cmd") or ""), cwd=cwd, branch=_tab_branch(row), agent=agent, ts=now))
        elif state == "idle" and prev_state == "working":
            dur = (now - tr.turn_started_at) if tr.turn_started_at is not None else 0.0
            self.publisher.emit_box(box_events.turn_ended(
                tab, tr.turn_id or ("turn_%s_%d" % (tab, int(now * 1000))), outcome="done", duration_s=dur, agent=agent, cwd=cwd, ts=now))
            tr.turn_id, tr.turn_started_at = "", None
        tr.state = state
        return dirty

    def _emit_pulse(self, tr, tab, kind, label, progress, now):
        if now - tr.last_pulse_at < self.pulse_interval:
            return False
        tr.last_pulse_at = now
        ev = box_events.activity(tab, kind, label, progress=progress, ts=now)
        self.publisher.emit_box(ev)
        pulse = {
            "kind": ev["kind"],
            "label": ev["label"],
            "at": now,
        }
        if "progress" in ev:
            pulse["progress"] = ev["progress"]
        tr.pulse = pulse
        return True

    def _extract_dialog(self, tab, agent, status, now, screen_text=None):
        if screen_text is None:
            try:
                scr = self.tabs.screen(tab)
                screen_text = (scr or {}).get("text", "")
            except Exception:
                screen_text = ""
        obs = self.observer
        if obs is not None and hasattr(obs, "parse_dialog"):
            try:
                raw = obs.parse_dialog(agent, screen_text, status=status, tab=tab, clock=self.clock)
                norm = box_events.normalize_dialog(raw)
                if norm is not None:
                    return norm
            except Exception as e:
                self.log("sentinel parse_dialog(%s) error: %r" % (tab, e))
        # When state is explicitly blocked, guarantee a safe raw_lens fallback descriptor.
        if normalize_state((status or {}).get("state")) == "blocked":
            return _fallback_dialog(tab, status, self.clock)
        return None

    def _read_files_changed(self, tab, agent, cwd, row):
        obs = self.observer
        if obs is None or not hasattr(obs, "read_activity"):
            return []
        pid, _name, _argv = _foreground_info(row)
        try:
            res = obs.read_activity(
                tab, turns=1, tabs=self.tabs, agent_kind=agent, cwd=cwd, pid=pid,
                created_ms=row.get("created_ms"),
                run_dir=os.path.dirname(self.paths.run),
                now=self.clock(),
            )
            if isinstance(res, dict) and isinstance(res.get("files_changed"), list):
                return [str(x) for x in res["files_changed"]][:50]
        except Exception:
            pass
        return []

    def _probe_tab_locked(self, tab, tr, row, has_osc, now):
        """Run the 3-signal stall probe (NO terminal.attach):
          1. L1 transcript mtime/size delta
          2. Screen hash delta (`tabs.screen` / `hc read --json`)
          3. `/proc/<pid>/stat` CPU ticks delta
        Suppresses interactive TUIs (vim, less, ssh, bare REPLs).
        """
        tr.last_probe_at = now
        dirty = False

        if is_interactive_tui(row):
            tr.probe_idle_since = None
            if tr.stalled_since is not None:
                tr.stalled_since = None
                dirty = True
            return dirty

        # Signal 1: transcript mtime/size
        if self.transcript_stat_reader is not None:
            try:
                t_sig = self.transcript_stat_reader(tab, row)
            except Exception:
                t_sig = None
        else:
            t_sig = _default_transcript_stat(tab, row, observer=self.observer, run_dir=os.path.dirname(self.paths.run))
        transcript_progressed = (t_sig is not None and tr.last_transcript_sig is not None and t_sig != tr.last_transcript_sig)
        if t_sig is not None:
            tr.last_transcript_sig = t_sig

        # Signal 2: screen hash (`hc read --json`, never terminal.attach)
        screen_text = None
        try:
            scr = self.tabs.screen(tab)
            screen_text = (scr or {}).get("text", "")
        except Exception:
            screen_text = None
        s_hash = hashlib.sha256(screen_text.encode("utf-8", "replace")).hexdigest() if screen_text is not None else None
        screen_progressed = (s_hash is not None and tr.last_screen_hash is not None and s_hash != tr.last_screen_hash)
        if s_hash is not None:
            tr.last_screen_hash = s_hash

        # Bonus L2 dialog detection for STATUS=none agents (e.g. Codex) while we already have screen_text
        if not has_osc and screen_text is not None:
            dlg = self._extract_dialog(tab, tr.agent, None, now, screen_text=screen_text)
            if dlg is not None:
                if tr.dialog is None or tr.dialog.get("detail") != dlg.get("detail") or tr.dialog.get("title") != dlg.get("title"):
                    tr.dialog = dlg
                    self.publisher.emit_box(box_events.dialog_opened(tab, dlg, ts=now))
                    self.publisher.emit_tab(
                        box_events.tab_event(
                            "blocked", tab, cwd=tr.cwd, agent=tr.agent, state="blocked",
                            title=tr.title, title_source=tr.title_source, labels=tr.labels,
                        )
                    )
                    dirty = True
                tr.probe_idle_since = None
                if tr.stalled_since is not None:
                    tr.stalled_since = None
                    dirty = True
                return dirty
            elif tr.dialog is not None:
                self.publisher.emit_box(box_events.dialog_resolved(tab, tr.dialog["dialog_id"], by="agent", ts=now))
                tr.dialog = None
                dirty = True

        # Signal 3: /proc/<pid>/stat CPU ticks
        pid, _name, _argv = _foreground_info(row)
        cpu = self.proc_cpu_reader(pid) if pid is not None else None
        if pid is not None and cpu is None:
            # Foreground pid exited; don't falsely report stalled.
            tr.probe_idle_since = None
            return dirty
        cpu_sig = (pid, cpu) if cpu is not None else None
        cpu_progressed = (
            cpu_sig is not None
            and tr.last_cpu_ticks is not None
            and cpu_sig[0] == tr.last_cpu_ticks[0]
            and cpu_sig[1] > tr.last_cpu_ticks[1]
        )
        if cpu_sig is not None:
            tr.last_cpu_ticks = cpu_sig

        # First probe establishes baseline; never fire on the very first observation.
        if tr.probe_idle_since is None and not (transcript_progressed or screen_progressed or cpu_progressed):
            tr.probe_idle_since = now
            return dirty

        if transcript_progressed or screen_progressed or cpu_progressed:
            tr.last_progress = now
            tr.probe_idle_since = None
            if tr.stalled_since is not None:
                tr.stalled_since = None
                self._emit_pulse(tr, tab, "think", tr.last_activity or "Resumed", None, now)
                dirty = True
            return dirty

        # All 3 signals show zero progress
        silent_for = now - tr.probe_idle_since
        if silent_for >= self.stall_threshold:
            signals = {
                "transcript_idle": True,
                "screen_idle": True,
                "cpu_idle": True,
            }
            if tr.stalled_since is None:
                tr.stalled_since = tr.probe_idle_since
                self.publisher.emit_box(
                    box_events.stalled(
                        tab,
                        silent_for_s=silent_for,
                        last_activity=tr.last_activity,
                        probe_signals=signals,
                        ts=now,
                    )
                )
            dirty = True
        return dirty

    # ---- state snapshot persistence

    def snapshot(self, now=None):
        """Return the current sentinel projection dict (`dialogs`, `stalled`, `pulses`)."""
        ts = float(self.clock() if now is None else now)
        dialogs = {}
        stalled = {}
        pulses = {}
        for tab, tr in self._tracks.items():
            if tr.dialog is not None:
                dialogs[tab] = tr.dialog
            if tr.stalled_since is not None:
                stalled[tab] = {
                    "since": tr.stalled_since,
                    "silent_for_s": int(max(1, round(ts - tr.stalled_since))),
                    "last_activity": tr.last_activity or None,
                    "probe_signals": {
                        "transcript_idle": True,
                        "screen_idle": True,
                        "cpu_idle": True,
                    },
                }
            if tr.pulse is not None:
                pulses[tab] = dict(tr.pulse)
        return {
            "schema": SCHEMA,
            "updated": ts,
            "dialogs": dialogs,
            "stalled": stalled,
            "pulses": pulses,
        }

    def _persist_activity(self, now):
        """Write activity.json ({tab: epoch s of its last seen progress}) when it changed, at most every ACTIVITY_WRITE_INTERVAL."""
        act = {tab: int(tr.last_progress) for tab, tr in self._tracks.items() if tr.last_progress is not None}
        sig = json.dumps(act, sort_keys=True)
        if sig == self._activity_sig:
            return
        if self._activity_written_at is not None and now - self._activity_written_at < ACTIVITY_WRITE_INTERVAL:
            return
        self._activity_sig = sig
        self._activity_written_at = now
        try:
            ipc.write_json(activity_path(self.paths), {"schema": SCHEMA, "updated": now, "activity": act})
        except OSError as e:
            self.log("sentinel: cannot write activity.json: %s" % e)

    def _persist_state(self, now=None, force=False):
        snap = self.snapshot(now=now)
        sig = json.dumps({k: v for k, v in snap.items() if k != "updated"}, sort_keys=True)
        if not force and sig == self._state_sig:
            return
        self._state_sig = sig
        try:
            ipc.write_json(sentinel_path(self.paths), snap)
        except OSError as e:
            self.log("sentinel: cannot write sentinel.json: %s" % e)
