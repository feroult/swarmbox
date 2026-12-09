#!/usr/bin/python3 -S
"""swarmbox-power: may the box sleep now (docs/power.md; the contract is contracts/power-v1 at the repository root).

A host that runs the box in a virtual machine asks before it suspends or hibernates the VM, and says when the VM runs again. The box
answers with the minimum the host needs: a yes or no (with the grace period already applied), when to ask again, and the next time it
must be running. Everything else stays in the box: which agent works, who typed when, why someone asked it to stay awake.

  swarmbox-power [state]          the answer and its reasons, for a person in the box (the reasons never leave it)
  swarmbox-power state --json     what the host gets (power-v1 state)
  swarmbox-power prepare --json   the host is about to freeze the VM: check again; on go, write the disks out and mark it (power-v1 prepare)
  swarmbox-power abort --json     the host did not freeze it after all (power-v1 ack)
  swarmbox-power resumed --json   the VM runs again: the grace period starts over (power-v1 ack)
  swarmbox-power state --json --mode aggressive   the same with the host's mode: conservative, balanced (the default) or aggressive
  swarmbox-power hold DURATION [REASON...]   keep the box awake for 90s, 30m, 2h or 1d (at most 7d); prints the hold's id
  swarmbox-power holds            the holds in force
  swarmbox-power wake (--in DURATION | --at TIME) [--tab TAB] TEXT...   at that time the box types TEXT into this tab (TIME: HH:MM, ISO 8601)
  swarmbox-power wakes            the wakes to come
  swarmbox-power release ID|--all end a hold or a wake (--all: every one)
  swarmbox-power log              the last answers the host got, as they were sent

WHAT KEEPS IT AWAKE (a blocker; its kind is all the host may learn, and only with SWARMBOX_POWER_EXPLAIN=1):
  agent  a tab whose agent says `working` (OSC 7501 as the box reads it: swarmbox_agents.effective_status) and is not possibly stuck
         (docs/stuck-detector.md: silent past the threshold). A stuck agent that still computes is a job; one that waits on the network
         loses nothing it would not lose anyway. When the tabs cannot be read, the box counts as busy.
  human  input on a terminal of the box (the read time of /dev/pts/N, as `w` reads idle time; not the read of its start) less than HUMAN_IDLE_S ago; a Web Studio
         or app client in the foreground whose presence changed less than FOREGROUND_IDLE_S ago (<run>/power/presence.json, written by
         the gateway); a preview visited less than TRAFFIC_IDLE_S ago (<run>/power/traffic.json, the gateway too).
  job    the box's processes used more than CPU_BUSY cores on average since the previous answer (the processes of its PID namespace,
         with the children they collected): a build, a test run, a model, a server under load.
  hold   a hold made with `swarmbox-power hold` that has not ended (<run>/power/holds/).
With no blocker the box is quiet; after GRACE_S of quiet it is suspendable. A blocker ends the quiet; `resumed` starts it over, which
also keeps a woken box up for at least GRACE_S. The box also notices a sleep by itself, at the next call: the kernel's boot-time clock
counts the time suspended and its monotonic clock does not, so when the first got ahead of the second by more than SLEPT_MIN_S since
the last call, the box does what `resumed` does (a host that missed `resumed` would otherwise suspend a box that just woke).

THE MODE (--mode, from the host) sets the grace and the three idle times: conservative 600/1800/3600/1800 s, balanced 120/600/1800/600 s,
aggressive 60/300/600/300 s (grace, terminal input, foreground client, preview visit). A setting of the box (below) wins over it.

THE WAKES are an agent's way to carry on later: its own timers (sleep, setTimeout) count only the time the VM is awake, so they stop
while it sleeps, and waking the VM at the time does not fire them. `wake` keeps TEXT and the tab in <run>/power/wakes/ and nothing else: the host learns only the time, as next_wake_at. At the
time the Web Studio's gateway types TEXT into the tab (power-wakes.mjs), retrying while the agent is busy, for an hour at most; a tab
that is gone drops it. A wake due within WAKE_SOON_S, or due and not delivered yet, keeps the box awake (a hold).

THE NEXT WAKE is the earliest `next` of an active scheduled sysop automation (<state>/sysop/automations.json) or wake, rounded down to the
minute; the sysop runs what came due while the box slept by its own rules (automations.py: an `every` is not caught up, an `at`
overdue by less than an hour runs).

Settings (environment): SWARMBOX_POWER_GRACE_S (120), _HUMAN_IDLE_S (600), _FOREGROUND_IDLE_S (1800), _TRAFFIC_IDLE_S (600),
_CPU_BUSY (0.25 cores), _EXPLAIN (0). Files: <SB_RUN_DIR>/power/ (holds, the gateway's presence and traffic, the grace and CPU marks,
suspending.json) and <SB_STATE_DIR>/power/answers.jsonl (the last LOG_KEEP answers sent, for `log`).

Exit: 0 with an answer (a veto too), 2 usage, 1 internal; with --json a failure is {"err", "msg"} on standard output.
The standard library only, without site (-S).
"""
import fcntl
import glob
import json
import math
import os
import re
import secrets
import subprocess
import sys
import time

for _d in (os.path.dirname(os.path.realpath(__file__)), "/usr/local/lib/swarmbox"):
    if os.path.isfile(os.path.join(_d, "swarmbox_agents.py")):
        sys.path.insert(0, _d)
        break
import swarmbox_agents  # noqa: E402  - the agent registry: what `working` means for each agent

POWER_VERSION = "1.0"
RECHECK_S = 60
WAKE_TOLERANCE_S = 60
LOG_KEEP = 200
MAX_HOLD_S = 7 * 86400
TABS_TIMEOUT = 10.0
CPU_SAMPLE_MIN_S = 5.0          # a previous CPU mark younger than this says too little: measure again
CPU_SAMPLE_MAX_S = 900.0        # one older than this averages too much: measure again
SLEPT_MIN_S = 5.0               # the boot-time clock ahead of the monotonic one by more than this since the last look: the box slept
PTS_START_S = 5.0               # a terminal's reads this soon after it was made are its start, not a person
BLOCKER_ORDER = ("agent", "human", "job", "hold")
MODES = {
    "conservative": {"grace_s": 600.0, "human_idle_s": 1800.0, "foreground_idle_s": 3600.0, "traffic_idle_s": 1800.0},
    "balanced": {"grace_s": 120.0, "human_idle_s": 600.0, "foreground_idle_s": 1800.0, "traffic_idle_s": 600.0},
    "aggressive": {"grace_s": 60.0, "human_idle_s": 300.0, "foreground_idle_s": 600.0, "traffic_idle_s": 300.0},
}
WAKE_SOON_S = 120               # a wake this close (or due and not delivered) keeps the box awake
WAKE_MISS_S = 3600              # a wake not delivered this long after its time is dropped (power-wakes.mjs, and here)
MAX_WAKE_S = 30 * 86400
MAX_WAKE_TEXT = 2000
EXIT = {"usage": 2, "internal": 1}


class PowerError(Exception):
    def __init__(self, code, msg):
        super().__init__(msg)
        self.code = code
        self.msg = msg


def usage_error(msg):
    return PowerError("usage", msg)


# ---------------------------------------------------------------- settings and places

def _num(env, name, default, lo=0.0):
    raw = (env.get("SWARMBOX_POWER_" + name) or "").strip()
    try:
        v = float(raw) if raw else default
    except ValueError:
        return default
    return v if v >= lo and math.isfinite(v) else default


def settings(env, mode="balanced"):
    m = MODES[mode]
    return {
        "mode": mode,
        "grace_s": _num(env, "GRACE_S", m["grace_s"]),
        "human_idle_s": _num(env, "HUMAN_IDLE_S", m["human_idle_s"]),
        "foreground_idle_s": _num(env, "FOREGROUND_IDLE_S", m["foreground_idle_s"]),
        "traffic_idle_s": _num(env, "TRAFFIC_IDLE_S", m["traffic_idle_s"]),
        "cpu_busy": _num(env, "CPU_BUSY", 0.25),
        "explain": (env.get("SWARMBOX_POWER_EXPLAIN") or "").strip() == "1",
    }


def run_dir(env):
    return os.path.join(env.get("SB_RUN_DIR") or "/tmp/swarmbox", "power")


def state_root(env):
    if env.get("SB_STATE_DIR"):
        return env["SB_STATE_DIR"]
    xdg = env.get("XDG_STATE_HOME", "")
    base = xdg if xdg.startswith("/") else os.path.join(env.get("HOME") or os.path.expanduser("~"), ".local", "state")
    return os.path.join(base.rstrip("/") or "/", "swarmbox")


def private_dir(path):
    os.makedirs(path, mode=0o700, exist_ok=True)
    try:
        os.chmod(path, 0o700)
    except OSError:
        pass
    return path


def read_json(path):
    try:
        with open(path, encoding="utf-8") as f:
            v = json.load(f)
        return v if isinstance(v, dict) else None
    except (OSError, ValueError):
        return None


def write_json(path, obj):
    private_dir(os.path.dirname(path))
    tmp = "%s.%d.tmp" % (path, os.getpid())
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_CLOEXEC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(json.dumps(obj) + "\n")
    os.replace(tmp, path)


def remove(path):
    try:
        os.unlink(path)
    except FileNotFoundError:
        pass


def _float(v):
    return float(v) if isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v) else None


def stamp(t):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(int(t)))


class Lock:
    """One answer at a time: the grace and CPU marks are read and written together."""

    def __init__(self, env):
        self.path = os.path.join(private_dir(run_dir(env)), "power.lock")

    def __enter__(self):
        self.fd = os.open(self.path, os.O_RDWR | os.O_CREAT | os.O_CLOEXEC, 0o600)
        fcntl.flock(self.fd, fcntl.LOCK_EX)
        return self

    def __exit__(self, *exc):
        os.close(self.fd)


# ---------------------------------------------------------------- the signals

def working_agents(env):
    """The tabs whose agent works now, as [{"tab", "agent"}] for the local explanation; None when the tabs cannot be read."""
    cmd = (env.get("SWARMBOX_POWER_TABS_CMD") or "swarmbox-tabs").split()
    try:
        p = subprocess.run(cmd + ["list"], input=b"", env=env, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=TABS_TIMEOUT)
        rows = json.loads(p.stdout.decode("utf-8", "replace"))
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return None
    if p.returncode != 0 or not isinstance(rows, list):
        return None
    out = []
    for r in rows:
        if not isinstance(r, dict):
            continue
        st = swarmbox_agents.effective_status(r.get("status") if isinstance(r.get("status"), dict) else None, env)
        if isinstance(st, dict) and st.get("state") == "working" and not r.get("stuck"):
            out.append({"tab": str(r.get("tab") or "?"), "agent": str(r.get("agent") or r.get("cmd") or "?")})
    return out


def last_terminal_input(env):
    """The newest read time of the box's terminals (/dev/pts/N): when someone last typed into one. None when there is none.

    A terminal is read once as it starts (the shell's first look at it), so a read within PTS_START_S of the terminal's change time
    (when it was made) is not input: without this rule every new box, and every new tab, would count as a person for HUMAN_IDLE_S."""
    best = None
    for p in glob.glob(os.path.join(env.get("SWARMBOX_POWER_PTS_DIR") or "/dev/pts", "[0-9]*")):
        try:
            st = os.stat(p)
        except OSError:
            continue
        if st.st_atime <= st.st_ctime + PTS_START_S:
            continue
        best = st.st_atime if best is None else max(best, st.st_atime)
    return best


def foreground_activity(env, now):
    """When a foreground client of the gateway last changed its presence, while one is in the foreground; else None."""
    d = read_json(os.path.join(run_dir(env), "presence.json")) or {}
    until, at = _float(d.get("until")), _float(d.get("active_at"))
    if until is None or at is None or until < now:
        return None
    return at


def last_traffic(env):
    return _float((read_json(os.path.join(run_dir(env), "traffic.json")) or {}).get("at"))


def cpu_usec(env):
    """The CPU time the box's processes have used, in microseconds; None when unreadable.

    The sum, over the processes of the box's own PID namespace (/proc), of their time and of their children's that they collected
    (utime, stime, cutime, cstime): a process that ended counts in the one that waited for it, the box's init at the latest. Not the
    cgroup's cpu.stat: a box whose cgroup is not its own (cgroupfs without delegation, a box inside a box) would read its host's."""
    proc = env.get("SWARMBOX_POWER_PROC_DIR") or "/proc"
    total = 0
    seen = False
    for p in glob.glob(os.path.join(proc, "[0-9]*", "stat")):
        try:
            with open(p, encoding="ascii", errors="replace") as f:
                fields = f.read().rpartition(")")[2].split()
            total += sum(int(x) for x in fields[11:15])          # utime stime cutime cstime: fields 14-17 of proc(5)
            seen = True
        except (OSError, ValueError):
            continue                                              # a process that ended while it was read
    if not seen:
        return None
    hz = os.sysconf("SC_CLK_TCK") if hasattr(os, "sysconf") else 100
    return total * 1_000_000 // hz


def cpu_cores(env, now, sleep):
    """The cores used on average since the previous answer (or over one second when that one is too young or too old); None unknown."""
    mark_path = os.path.join(run_dir(env), "cpu.json")
    cur = cpu_usec(env)
    if cur is None:
        return None
    mark = read_json(mark_path) or {}
    at, used = _float(mark.get("at")), _float(mark.get("usec"))
    if at is None or used is None or not CPU_SAMPLE_MIN_S <= now - at <= CPU_SAMPLE_MAX_S or cur < used:
        sleep(1.0)
        at, used, now = now, cur, now + 1.0
        cur = cpu_usec(env)
        if cur is None:
            return None
    write_json(mark_path, {"at": now, "usec": cur})
    return max(0.0, (cur - used) / 1e6 / max(now - at, 1e-3))


def holds(env, now, prune=True):
    """The holds in force, oldest first; ended ones are removed."""
    out = []
    for p in glob.glob(os.path.join(run_dir(env), "holds", "*.json")):
        h = read_json(p)
        until = _float((h or {}).get("until"))
        if until is None or until <= now:
            if prune:
                remove(p)
            continue
        out.append(h)
    return sorted(out, key=lambda h: (_float(h.get("made")) or 0, str(h.get("id"))))


def wakes(env, now):
    """The wakes not delivered yet, soonest first; one past its time by more than WAKE_MISS_S is removed."""
    out = []
    for p in glob.glob(os.path.join(run_dir(env), "wakes", "*.json")):
        w = read_json(p)
        at = _float((w or {}).get("at"))
        if at is None or now - at > WAKE_MISS_S:
            remove(p)
            continue
        out.append(w)
    return sorted(out, key=lambda w: (w["at"], str(w.get("id"))))


def next_wake(env, now):
    """(epoch rounded down to the minute, what it is for a person) of the earliest active scheduled automation or wake after now;
    (None, None) when there is none."""
    d = read_json(os.path.join(state_root(env), "sysop", "automations.json")) or {}
    best = (None, None)
    for x in d.get("items") or []:
        if not isinstance(x, dict) or x.get("kind") != "schedule" or x.get("state") != "active":
            continue
        n = _float(x.get("next"))
        if n is None or n <= now:
            continue
        if best[0] is None or n < best[0]:
            best = (n, "automation %s" % x.get("id"))
    for w in wakes(env, now):
        if w["at"] > now and (best[0] is None or w["at"] < best[0]):
            best = (w["at"], "wake %s for tab %s" % (w.get("id"), w.get("tab")))
    if best[0] is None:
        return best
    return (best[0] // 60 * 60, best[1])


def slept_total(env):
    """How long this machine has been suspended since it booted, in seconds: its boot-time clock counts the suspension and its monotonic
    clock does not. None where the clocks are not there."""
    fake = env.get("SWARMBOX_POWER_TEST_SLEPT_S")
    if fake is not None:
        return float(fake)
    try:
        return time.clock_gettime(time.CLOCK_BOOTTIME) - time.clock_gettime(time.CLOCK_MONOTONIC)
    except (AttributeError, OSError):
        return None


def notice_sleep(env, now):
    """Whether the box slept since the last call; when it did, what `resumed` does is done here, so a host that missed `resumed` does
    not suspend a box that just woke (for a schedule, most often) on the strength of the quiet it had before. The caller holds the lock."""
    cur = slept_total(env)
    if cur is None:
        return None
    path = os.path.join(run_dir(env), "clock.json")
    before = _float((read_json(path) or {}).get("slept"))
    write_json(path, {"slept": cur})
    if before is None or cur - before < SLEPT_MIN_S:
        return None
    forget_marks(env)
    write_json(os.path.join(run_dir(env), "woke.json"), {"at": now, "slept_s": cur - before})
    return cur - before


def forget_marks(env):
    for name in ("suspending.json", "quiet.json", "cpu.json"):
        remove(os.path.join(run_dir(env), name))


# ---------------------------------------------------------------- the answer

def evaluate(env, now=None, sleep=time.sleep, mode="balanced"):
    """Everything the box knows, for itself: {"blockers": {kind: [reasons]}, "suspendable", "recheck_after_s", "wake", ...}."""
    s = settings(env, mode)
    now = time.time() if now is None else now
    notice_sleep(env, now)
    blockers = {}

    def block(kind, why):
        blockers.setdefault(kind, []).append(why)

    cores = cpu_cores(env, now, sleep)                       # first: the tabs' own reading must not be measured
    if cores is not None and cores > s["cpu_busy"]:
        block("job", "the box used %.2f cores (more than %.2f)" % (cores, s["cpu_busy"]))
    agents = working_agents(env)
    if agents is None:
        block("agent", "the tabs could not be read")
    for a in agents or []:
        block("agent", "%s works in tab %s" % (a["agent"], a["tab"]))
    typed = last_terminal_input(env)
    if typed is not None and now - typed < s["human_idle_s"]:
        block("human", "a terminal got input %ds ago" % max(0, now - typed))
    fg = foreground_activity(env, now)
    if fg is not None and now - fg < s["foreground_idle_s"]:
        block("human", "a Web Studio or app client is in the foreground (active %ds ago)" % max(0, now - fg))
    seen = last_traffic(env)
    if seen is not None and now - seen < s["traffic_idle_s"]:
        block("human", "a preview was visited %ds ago" % max(0, now - seen))
    hs = holds(env, now)
    for h in hs:
        block("hold", "%s until %s (%s)" % (h.get("id"), stamp(h["until"]), h.get("reason") or "no reason given"))
    for w in wakes(env, now):
        if w["at"] - now <= WAKE_SOON_S:
            block("hold", "wake %s for tab %s is due %s" % (w.get("id"), w.get("tab"),
                                                          "now" if w["at"] <= now else "in %ds" % (w["at"] - now)))

    quiet_path = os.path.join(run_dir(env), "quiet.json")
    quiet_since = None
    if blockers:
        remove(quiet_path)
        recheck = RECHECK_S
    else:
        quiet_since = _float((read_json(quiet_path) or {}).get("since"))
        if quiet_since is None or quiet_since > now:
            quiet_since = now
            write_json(quiet_path, {"since": now})
        left = s["grace_s"] - (now - quiet_since)
        recheck = RECHECK_S if left <= 0 else min(RECHECK_S, max(1, math.ceil(left)))
    wake, wake_id = next_wake(env, now)
    return {
        "now": now,
        "blockers": blockers,
        "quiet_since": quiet_since,
        "suspendable": not blockers and quiet_since is not None and now - quiet_since >= s["grace_s"],
        "recheck_after_s": int(recheck),
        "wake": wake,
        "wake_id": wake_id,
        "holds": hs,
        "explain": s["explain"],
        "mode": mode,
        "suspending": os.path.exists(os.path.join(run_dir(env), "suspending.json")),
        "woke": read_json(os.path.join(run_dir(env), "woke.json")),
    }


def _kinds(ev):
    return [k for k in BLOCKER_ORDER if k in ev["blockers"]]


def host_state(ev):
    """power-v1 state: only what the contract writes down."""
    out = {
        "power_version": POWER_VERSION,
        "now": stamp(ev["now"]),
        "suspendable": ev["suspendable"],
        "recheck_after_s": ev["recheck_after_s"],
        "next_wake_at": stamp(ev["wake"]) if ev["wake"] is not None else None,
        "wake_tolerance_s": WAKE_TOLERANCE_S,
    }
    if ev["explain"]:
        out["blockers"] = _kinds(ev)
    return out


def host_prepare(ev, verdict):
    out = {
        "power_version": POWER_VERSION,
        "verdict": verdict,
        "retry_after_s": None if verdict == "go" else ev["recheck_after_s"],
        "next_wake_at": stamp(ev["wake"]) if ev["wake"] is not None else None,
        "wake_tolerance_s": WAKE_TOLERANCE_S,
    }
    if ev["explain"]:
        out["blockers"] = _kinds(ev)
    return out


def ack():
    return {"power_version": POWER_VERSION, "ok": True}


def log_answer(env, call, answer, now):
    """Keep what the host got, as it was sent (`swarmbox-power log`): the last LOG_KEEP answers."""
    path = os.path.join(private_dir(os.path.join(state_root(env), "power")), "answers.jsonl")
    try:
        with open(path, encoding="utf-8") as f:
            lines = f.read().splitlines()[-(LOG_KEEP - 1):]
    except OSError:
        lines = []
    lines.append(json.dumps({"at": stamp(now), "call": call, "answer": answer}))
    tmp = "%s.%d.tmp" % (path, os.getpid())
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_CLOEXEC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    os.replace(tmp, path)


# ---------------------------------------------------------------- the calls

def call_state(env, now=None, sleep=time.sleep, mode="balanced"):
    with Lock(env):
        ev = evaluate(env, now, sleep, mode)
    return ev, host_state(ev)


def call_prepare(env, now=None, sleep=time.sleep, sync=os.sync, mode="balanced"):
    with Lock(env):
        ev = evaluate(env, now, sleep, mode)
        if not ev["suspendable"]:
            return ev, host_prepare(ev, "veto")
        write_json(os.path.join(run_dir(env), "suspending.json"), {"since": ev["now"]})
        sync()
        return ev, host_prepare(ev, "go")


def call_abort(env):
    with Lock(env):
        notice_sleep(env, time.time())
        remove(os.path.join(run_dir(env), "suspending.json"))
    return ack()


def call_resumed(env):
    """The VM runs again: no longer about to sleep, and the quiet (so the grace) and the CPU mark start over. The box notices a sleep by
    its clocks too (notice_sleep); this call is for a host whose freeze the guest's clocks do not see."""
    with Lock(env):
        notice_sleep(env, time.time())
        forget_marks(env)
    return ack()


DURATION = re.compile(r"^(\d+)([smhd]?)$")


def parse_duration(text, most=MAX_HOLD_S, why="a hold lasts from 1 second to 7 days"):
    m = DURATION.match(str(text or "").strip().lower())
    if not m:
        raise usage_error("a duration is a number with s, m, h or d (90s, 30m, 2h, 1d): not %r" % text)
    n = int(m.group(1)) * {"": 1, "s": 1, "m": 60, "h": 3600, "d": 86400}[m.group(2)]
    if not 0 < n <= most:
        raise usage_error(why)
    return n


def make_hold(env, duration, reason, now=None):
    now = time.time() if now is None else now
    hid = "h" + secrets.token_hex(4)
    clean = re.sub(r"\s+", " ", "".join(c if c.isprintable() else " " for c in reason)).strip()[:120]
    h = {"id": hid, "made": now, "until": now + parse_duration(duration), "reason": clean}
    write_json(os.path.join(run_dir(env), "holds", hid + ".json"), h)
    return h


def parse_at(text, now):
    """An epoch from HH:MM (the next such local time) or an ISO 8601 time (local when it gives no offset)."""
    import datetime
    t = str(text or "").strip()
    m = re.match(r"^([01]?\d|2[0-3]):([0-5]\d)$", t)
    if m:
        base = datetime.datetime.fromtimestamp(now).replace(hour=int(m.group(1)), minute=int(m.group(2)), second=0, microsecond=0)
        at = base.timestamp()
        return at if at > now else (base + datetime.timedelta(days=1)).timestamp()
    try:
        d = datetime.datetime.fromisoformat(t.replace("Z", "+00:00"))
    except ValueError:
        raise usage_error("a time is HH:MM or ISO 8601 (2026-12-10T09:00, 2026-12-10T12:00:00Z): not %r" % text)
    return d.timestamp()


def make_wake(env, text, at=None, within=None, tab=None, now=None):
    """A wake: at `at` (or `within` from now), type `text` into `tab` (by default the caller's own, HC_TERMINAL_ID)."""
    now = time.time() if now is None else now
    if (at is None) == (within is None):
        raise usage_error("wake takes --in DURATION or --at TIME")
    when = parse_at(at, now) if at is not None else now + parse_duration(within, MAX_WAKE_S, "a wake comes from 1 second to 30 days ahead")
    if not now < when <= now + MAX_WAKE_S:
        raise usage_error("a wake comes from 1 second to 30 days ahead")
    tab = tab or env.get("HC_TERMINAL_ID") or ""
    if not re.match(r"^t[0-9a-z]+$", tab):
        raise usage_error("run wake in the tab to type into, or give --tab TAB (swarmbox-tabs list)")
    clean = re.sub(r"\s+", " ", "".join(c if c.isprintable() else " " for c in str(text or ""))).strip()
    if not clean:
        raise usage_error("wake needs the TEXT to type")
    if len(clean) > MAX_WAKE_TEXT:
        raise usage_error("the TEXT of a wake is at most %d characters" % MAX_WAKE_TEXT)
    wid = "w" + secrets.token_hex(4)
    w = {"id": wid, "made": now, "at": when, "tab": tab, "text": clean}
    write_json(os.path.join(run_dir(env), "wakes", wid + ".json"), w)
    return w


def release(env, which):
    gone = []
    for sub in ("holds", "wakes"):
        for p in glob.glob(os.path.join(run_dir(env), sub, "*.json")):
            hid = os.path.basename(p)[: -len(".json")]
            if which == "--all" or hid == which:
                remove(p)
                gone.append(hid)
    if not gone and which != "--all":
        raise usage_error("no hold or wake %r (swarmbox-power holds, swarmbox-power wakes)" % which)
    return gone


# ---------------------------------------------------------------- for a person

def ago(secs):
    s = int(max(0, secs))
    return "%ds" % s if s < 120 else "%dm" % (s // 60) if s < 7200 else "%dh" % (s // 3600)


def explain(ev, env):
    s = settings(env, ev.get("mode") or "balanced")
    lines = []
    if ev["suspendable"]:
        lines.append("may sleep: quiet for %s (the grace is %s)" % (ago(ev["now"] - ev["quiet_since"]), ago(s["grace_s"])))
    elif ev["blockers"]:
        lines.append("stays awake:")
        for k in BLOCKER_ORDER:
            for why in ev["blockers"].get(k, []):
                lines.append("  %-5s  %s" % (k, why))
    else:
        lines.append("quiet for %s: may sleep in %ds" % (ago(ev["now"] - ev["quiet_since"]), ev["recheck_after_s"]))
    if ev["wake"] is not None:
        lines.append("must run again at %s (%s)" % (stamp(ev["wake"]), ev["wake_id"]))
    if ev["suspending"]:
        lines.append("the host said it is about to suspend the box (prepare answered go)")
    if ev.get("woke") and _float(ev["woke"].get("at")) is not None:
        lines.append("last woke %s ago, after sleeping %s" % (ago(ev["now"] - ev["woke"]["at"]), ago(_float(ev["woke"].get("slept_s")) or 0)))
    lines.append("the host learns: suspendable %s, ask again in %ds, next wake %s%s" % (
        "yes" if ev["suspendable"] else "no", ev["recheck_after_s"], stamp(ev["wake"]) if ev["wake"] is not None else "none",
        ", and the kinds of blocker" if ev["explain"] else " (nothing more: SWARMBOX_POWER_EXPLAIN=1 adds the kinds of blocker)"))
    return "\n".join(lines)


HELP = "\n".join(line for line in __doc__.splitlines() if line.startswith("  swarmbox-power"))


def main(argv=None, env=None):
    argv = sys.argv[1:] if argv is None else argv
    env = dict(os.environ) if env is None else env
    as_json = "--json" in argv
    args = [a for a in argv if a != "--json"]
    cmd = args[0] if args else "state"
    out = sys.stdout
    try:
        mode = "balanced"
        if "--mode" in args:
            i = args.index("--mode")
            if i + 1 >= len(args) or args[i + 1] not in MODES:
                raise usage_error("--mode is conservative, balanced or aggressive")
            mode = args[i + 1]
            del args[i:i + 2]
            if cmd not in ("state", "prepare"):
                raise usage_error("--mode is for state and prepare")
        if cmd in ("-h", "--help", "help") or "--help" in args or "-h" in args:
            sub = [line for line in HELP.splitlines() if line.startswith("  swarmbox-power %s " % cmd)]
            out.write("usage:\n" + "\n".join(sub or HELP.splitlines()) + "\n")
            return 0
        if cmd in ("state", "prepare", "abort", "resumed"):
            if len(args) > 1:
                raise usage_error("%s takes no argument" % cmd)
            if cmd == "state":
                ev, answer = call_state(env, mode=mode)
            elif cmd == "prepare":
                ev, answer = call_prepare(env, mode=mode)
            else:
                ev, answer = None, call_abort(env) if cmd == "abort" else call_resumed(env)
            if as_json:
                log_answer(env, cmd, answer, time.time())
                out.write(json.dumps(answer) + "\n")
            elif ev is not None:
                out.write(("prepare: %s\n" % answer["verdict"] if cmd == "prepare" else "") + explain(ev, env) + "\n")
            else:
                out.write("ok\n")
            return 0
        if cmd == "hold":
            if len(args) < 2:
                raise usage_error("hold DURATION [REASON...]")
            h = make_hold(env, args[1], " ".join(args[2:]))
            if as_json:
                out.write(json.dumps(h) + "\n")
            else:
                out.write("%s: awake until %s\n" % (h["id"], stamp(h["until"])))
                if os.path.exists(os.path.join(run_dir(env), "suspending.json")):
                    out.write("note: the host is suspending the box now and may not see this hold before it does\n")
            return 0
        if cmd == "wake":
            rest, opts = args[1:], {}
            while rest and rest[0] in ("--in", "--at", "--tab"):
                if len(rest) < 2:
                    raise usage_error("%s needs a value" % rest[0])
                opts[rest[0]] = rest[1]
                rest = rest[2:]
            w = make_wake(env, " ".join(rest), at=opts.get("--at"), within=opts.get("--in"), tab=opts.get("--tab"))
            if as_json:
                out.write(json.dumps(w) + "\n")
            else:
                out.write("%s: at %s the box types into tab %s: %s\n" % (w["id"], stamp(w["at"]), w["tab"], w["text"]))
            return 0
        if cmd == "wakes":
            ws = wakes(env, time.time())
            if as_json:
                out.write(json.dumps(ws) + "\n")
            else:
                for w in ws:
                    out.write("%s  at %s  tab %s  %s\n" % (w["id"], stamp(w["at"]), w.get("tab"), w.get("text") or ""))
                if not ws:
                    out.write("no wake\n")
            return 0
        if cmd == "holds":
            hs = holds(env, time.time())
            if as_json:
                out.write(json.dumps(hs) + "\n")
            else:
                for h in hs:
                    out.write("%s  until %s  %s\n" % (h["id"], stamp(h["until"]), h.get("reason") or ""))
                if not hs:
                    out.write("no hold\n")
            return 0
        if cmd == "release":
            if len(args) != 2:
                raise usage_error("release ID|--all")
            gone = release(env, args[1])
            out.write(json.dumps(gone) + "\n" if as_json else "released: %s\n" % (" ".join(gone) or "none"))
            return 0
        if cmd == "log":
            path = os.path.join(state_root(env), "power", "answers.jsonl")
            try:
                with open(path, encoding="utf-8") as f:
                    out.write(f.read())
            except OSError:
                out.write("" if as_json else "the host asked nothing yet\n")
            return 0
        raise usage_error("unknown command %r (swarmbox-power --help)" % cmd)
    except PowerError as e:
        return fail(e.code, e.msg, as_json)
    except Exception as e:  # noqa: BLE001  - the host must get an answer it can read: it then keeps the box awake
        # the details (a path, a name) stay in the box: standard error is not part of the answer
        sys.stderr.write("swarmbox-power: %s: %s\n" % (type(e).__name__, e))
        return fail("internal", "the box could not answer (swarmbox-power state, in the box, says why)", as_json)


def fail(code, msg, as_json):
    if as_json:
        sys.stdout.write(json.dumps({"err": code, "msg": msg}) + "\n")
    else:
        sys.stderr.write("swarmbox-power: %s\n" % msg)
    return EXIT.get(code, 1)


if __name__ == "__main__":
    sys.exit(main())
