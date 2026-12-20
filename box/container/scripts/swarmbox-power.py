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
  swarmbox-power wait [--every DURATION] [--max DURATION] [--pid PID] REASON...   the caller waits on something it polls (a CI run, a deploy):
                                  the box stays awake for it, then wakes now and then for the poll, for --max (2h) or until PID ends
  swarmbox-power waits            the waits: declared, from the agents' hooks, and inferred from the tabs
  swarmbox-power hook AGENT       one event of an agent's hooks on standard input, read by its addon's agent/power.py; always exits 0
  swarmbox-power state --json --min-sleep 15m     the host's shortest sleep worth a suspend: how often a wait wakes the box
  swarmbox-power release ID|--all end a hold, a wake or a wait (--all: every one)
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
  wait   something an agent waits on that a frozen VM would freeze (the waits, below), while the box stays awake for it.
  hold   a hold made with `swarmbox-power hold` that has not ended (<run>/power/holds/).
With no blocker the box is quiet; after GRACE_S of quiet it is suspendable. A blocker ends the quiet; `resumed` starts it over, which
also keeps a woken box up for at least GRACE_S. The box also notices a sleep by itself, at the next call: the kernel's boot-time clock
counts the time suspended and its monotonic clock does not, so when the first got ahead of the second by more than SLEPT_MIN_S since
the last call, the box does what `resumed` does (a host that missed `resumed` would otherwise suspend a box that just woke).

THE MODE (--mode, from the host) sets the grace and the three idle times: conservative 600/1800/3600/1800 s, balanced 120/600/1800/600 s,
aggressive 60/300/600/300 s (grace, terminal input, foreground client, preview visit), and how long the box stays awake for a wait:
until it ends, 30 min, not at all. A setting of the box (below) wins over it.

THE WAITS (docs/power.md, "Waits: what an agent waits on") come from `swarmbox-power wait` (declared), from the agents' hooks (an agent's monitors; its scheduled
prompts, at their exact times) and from the tabs (inferred: an agent that says it awaits background tasks). A wait keeps the box
awake for as long as the mode says, then puts a wake every WAIT_WAKE_S (or --min-sleep) in next_wake_at, after which the box stays up
WAIT_WINDOW_S (or the wait's --every plus 30 s) for the poll to run, until the wait ends (an inferred one or a monitor: WAIT_MAX_S at
most). A scheduled prompt keeps the box awake from WAKE_SOON_S before its time to AT_WINDOW_S after it. With EXPLAIN the host also
learns the risk: `wait` while an inferred wait lasts (the box guessed it), else `none`.

THE WAKES are an agent's way to carry on later: its own timers (sleep, setTimeout) count only the time the VM is awake, so they stop
while it sleeps, and waking the VM at the time does not fire them. `wake` keeps TEXT and the tab in <run>/power/wakes/ and nothing else: the host learns only the time, as next_wake_at. At the
time the Web Studio's gateway types TEXT into the tab (power-wakes.mjs), retrying while the agent is busy, for an hour at most; a tab
that is gone drops it. A wake due within WAKE_SOON_S, or due and not delivered yet, keeps the box awake (a hold).

THE NEXT WAKE is the earliest `next` of an active scheduled sysop automation (<state>/sysop/automations.json), wake or wait, rounded down
to the minute; the sysop runs what came due while the box slept by its own rules (automations.py: an `every` is not caught up, an `at`
overdue by less than an hour runs).

Settings (environment): SWARMBOX_POWER_GRACE_S (120), _HUMAN_IDLE_S (600), _FOREGROUND_IDLE_S (1800), _TRAFFIC_IDLE_S (600),
_CPU_BUSY (0.25 cores), _WAIT_AWAKE_S (by the mode), _WAIT_WAKE_S (900), _WAIT_WINDOW_S (120), _WAIT_MAX_S (21600), _EXPLAIN (0).
Files: <SB_RUN_DIR>/power/ (holds, wakes, waits, agents (the hooks' states), inferred.json, the gateway's presence and traffic, the
grace and CPU marks, suspending.json) and <SB_STATE_DIR>/power/answers.jsonl (the last LOG_KEEP answers sent, for `log`).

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

POWER_VERSION = "1.2"
RECHECK_S = 60
WAKE_TOLERANCE_S = 60
LOG_KEEP = 200
MAX_HOLD_S = 7 * 86400
TABS_TIMEOUT = 10.0
CPU_SAMPLE_MIN_S = 5.0          # a previous CPU mark younger than this says too little: measure again
CPU_SAMPLE_MAX_S = 900.0        # one older than this averages too much: measure again
SLEPT_MIN_S = 5.0               # the boot-time clock ahead of the monotonic one by more than this since the last look: the box slept
PTS_START_S = 5.0               # a terminal's reads this soon after it was made are its start, not a person
BLOCKER_ORDER = ("agent", "human", "job", "wait", "hold")
INF = float("inf")
MODES = {
    "conservative": {"grace_s": 600.0, "human_idle_s": 1800.0, "foreground_idle_s": 3600.0, "traffic_idle_s": 1800.0, "wait_awake_s": INF},
    "balanced": {"grace_s": 120.0, "human_idle_s": 600.0, "foreground_idle_s": 1800.0, "traffic_idle_s": 600.0, "wait_awake_s": 1800.0},
    "aggressive": {"grace_s": 60.0, "human_idle_s": 300.0, "foreground_idle_s": 600.0, "traffic_idle_s": 300.0, "wait_awake_s": 0.0},
}
WAIT_WAKE_S = 900.0             # a wait the box no longer stays awake for wakes it this often (the shortest sleep worth a suspend on GCP)
WAIT_WINDOW_S = 120.0           # and a box woken for a wait stays up this long, for a poll of unknown cadence to run
WAIT_MAX_S = 6 * 3600.0         # a wait the box only inferred, or an agent's monitor, counts for this long at most
WAIT_DECLARED_S = 2 * 3600      # how long `swarmbox-power wait` lasts by default
AT_WINDOW_S = 180.0             # an agent's scheduled prompt: the box stays up this long after its time, for the agent to fire it
CRON_MAX_AGE_S = 30 * 86400     # Claude Code ends a recurring cron after 30 days (maxAgeMs, measured)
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


def settings(env, mode="balanced", min_sleep=None):
    """The settings of one answer: the host's mode and its shortest sleep worth a suspend (--min-sleep: how often a wait wakes the box),
    with the box's own SWARMBOX_POWER_* winning over both."""
    m = MODES[mode]
    return {
        "mode": mode,
        "grace_s": _num(env, "GRACE_S", m["grace_s"]),
        "human_idle_s": _num(env, "HUMAN_IDLE_S", m["human_idle_s"]),
        "foreground_idle_s": _num(env, "FOREGROUND_IDLE_S", m["foreground_idle_s"]),
        "traffic_idle_s": _num(env, "TRAFFIC_IDLE_S", m["traffic_idle_s"]),
        "cpu_busy": _num(env, "CPU_BUSY", 0.25),
        "wait_awake_s": _num(env, "WAIT_AWAKE_S", m["wait_awake_s"]),
        "wait_wake_s": _num(env, "WAIT_WAKE_S", min_sleep if min_sleep else WAIT_WAKE_S, lo=60.0),
        "wait_window_s": _num(env, "WAIT_WINDOW_S", WAIT_WINDOW_S),
        "wait_max_s": _num(env, "WAIT_MAX_S", WAIT_MAX_S),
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

    def __init__(self, env, name="power.lock"):
        self.path = os.path.join(private_dir(run_dir(env)), name)

    def __enter__(self):
        self.fd = os.open(self.path, os.O_RDWR | os.O_CREAT | os.O_CLOEXEC, 0o600)
        fcntl.flock(self.fd, fcntl.LOCK_EX)
        return self

    def __exit__(self, *exc):
        os.close(self.fd)


# ---------------------------------------------------------------- the signals

def read_tabs(env):
    """The rows of `swarmbox-tabs list` (the status as the box reads it: swarmbox_agents.effective_status); None when they cannot be read."""
    cmd = (env.get("SWARMBOX_POWER_TABS_CMD") or "swarmbox-tabs").split()
    try:
        p = subprocess.run(cmd + ["list"], input=b"", env=env, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=TABS_TIMEOUT)
        rows = json.loads(p.stdout.decode("utf-8", "replace"))
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return None
    if p.returncode != 0 or not isinstance(rows, list):
        return None
    return [r for r in rows if isinstance(r, dict)]


def _status(r, env):
    return swarmbox_agents.effective_status(r.get("status") if isinstance(r.get("status"), dict) else None, env)


def working_agents(env, rows):
    """The tabs whose agent works now, as [{"tab", "agent"}] for the local explanation; None when the tabs cannot be read."""
    if rows is None:
        return None
    out = []
    for r in rows:
        st = _status(r, env)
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


# ---------------------------------------------------------------- the waits (docs/power.md, "Waits: what an agent waits on")
# A wait is something an agent waits on that a frozen VM would freeze: it keeps the box awake for a while, then wakes it now and then,
# so the wait's own poll gets its turn. Three sources, the surest first:
#   declared  `swarmbox-power wait`: the agent says it waits, how often it polls (--every) and for how long (--max)
#   agent     what the agent's own hooks tell the box (`swarmbox-power hook AGENT`, read by its addon's power.py): its monitors, and its scheduled prompts
#             (CronCreate, ScheduleWakeup), whose times are exact: those only wake the box at the time
#   inferred  a tab whose status says it awaits background tasks (effective_status: `background`), which the agent chose by itself
#             (Claude Code tells a server from a wait by its command, so a server it does not recognize is inferred as a wait too)
# A wait with a span (began, end) is, by the mode: a blocker until began + WAIT_AWAKE_S (conservative: until its end, aggressive: not
# at all), then a wake every WAIT_WAKE_S (or its own --every, when longer) after which the box stays up for WAIT_WINDOW_S (or --every
# plus 30 s), until its end. A wait at a time is a blocker from WAKE_SOON_S before it to AT_WINDOW_S after it, and a wake at it.
# Nothing of a wait leaves the box but the times it puts in next_wake_at, the kind `wait` (with EXPLAIN) and the risk (with EXPLAIN:
# `wait` while an inferred wait lasts, the one kind the box guessed).

CRON_RANGES = ((0, 59), (0, 23), (1, 31), (1, 12), (0, 7))
SESSION_RE = re.compile(r"^[A-Za-z0-9_.-]{1,80}$")
TAB_RE = re.compile(r"^t[0-9a-z]+$")


def cron_fields(expr):
    """The five fields of a cron expression (minute hour day month weekday; *, N, A-B, */S, A-B/S and lists) as sets, and whether the day
    and the weekday are both restricted (then either matches, as cron does). None when it is not one."""
    parts = str(expr or "").split()
    if len(parts) != 5:
        return None
    out = []
    for part, (lo, hi) in zip(parts, CRON_RANGES):
        vals = set()
        for item in part.split(","):
            m = re.match(r"^(\*|(\d+)(?:-(\d+))?)(?:/(\d+))?$", item)
            if not m:
                return None
            a, b = (lo, hi) if m.group(1) == "*" else (int(m.group(2)), int(m.group(3) or m.group(2)))
            step = int(m.group(4) or 1)
            if step < 1 or not lo <= a <= b <= hi:
                return None
            if m.group(4) and not m.group(3) and m.group(1) != "*":
                b = hi
            vals.update(range(a, b + 1, step))
        out.append(vals)
    if 7 in out[4]:
        out[4] = (out[4] - {7}) | {0}
    return out, parts[2] != "*" and parts[4] != "*"


def cron_next(expr, after):
    """The first local time after `after` (an epoch) that the cron expression names, to the minute; None when it names none within a year."""
    import datetime
    f = cron_fields(expr)
    if f is None:
        return None
    (mins, hours, days, months, wdays), either = f
    start = datetime.datetime.fromtimestamp(math.floor(after / 60) * 60 + 60)
    day = start.replace(hour=0, minute=0, second=0, microsecond=0)
    for _ in range(367):
        wd = (day.weekday() + 1) % 7                      # cron's 0 is Sunday
        hit_day = (day.day in days or wd in wdays) if either else (day.day in days and wd in wdays)
        if day.month in months and hit_day:
            for h in sorted(hours):
                for mi in sorted(mins):
                    t = day.replace(hour=h, minute=mi)
                    if t >= start:
                        return t.timestamp()
        day += datetime.timedelta(days=1)
    return None


def proc_start(pid, env):
    """The start time of a process of the box (field 22 of /proc/PID/stat), so a reused pid is not taken for it; None when it is gone."""
    try:
        with open(os.path.join(env.get("SWARMBOX_POWER_PROC_DIR") or "/proc", str(int(pid)), "stat"), encoding="ascii", errors="replace") as f:
            return f.read().rpartition(")")[2].split()[19]
    except (OSError, ValueError, IndexError):
        return None


def alive(pid, start, env):
    return pid is None or (proc_start(pid, env) is not None and (start is None or proc_start(pid, env) == start))


def make_wait(env, reason, every=None, most=None, pid=None, tab=None, now=None):
    """A declared wait: the caller waits on something (a CI run, a deploy) that it polls every `every`, for `most` at most (2h by default),
    or until process `pid` ends."""
    now = time.time() if now is None else now
    ev = parse_duration(every, 86400, "--every is from 1 second to 1 day") if every is not None else None
    span = parse_duration(most, MAX_HOLD_S, "--max is from 1 second to 7 days") if most is not None else WAIT_DECLARED_S
    start = None
    if pid is not None:
        if not re.match(r"^[1-9][0-9]*$", str(pid)) or proc_start(pid, env) is None:
            raise usage_error("--pid %s is not a running process of the box" % pid)
        pid, start = int(pid), proc_start(pid, env)
    tab = tab or env.get("HC_TERMINAL_ID") or ""
    if tab and not TAB_RE.match(tab):
        raise usage_error("--tab is a tab id (swarmbox-tabs list): not %r" % tab)
    clean = re.sub(r"\s+", " ", "".join(c if c.isprintable() else " " for c in str(reason or ""))).strip()[:120]
    if not clean:
        raise usage_error("wait needs a REASON (what it waits on), for the person who reads `swarmbox power`")
    wid = "a" + secrets.token_hex(4)
    w = {"id": wid, "made": now, "until": now + span, "every": ev, "pid": pid, "pid_start": start, "tab": tab, "reason": clean}
    write_json(os.path.join(run_dir(env), "waits", wid + ".json"), w)
    return w


def declared_waits(env, now, tabs=None, prune=True):
    out = []
    for p in glob.glob(os.path.join(run_dir(env), "waits", "*.json")):
        w = read_json(p)
        until = _float((w or {}).get("until"))
        gone = until is None or until <= now or not alive(w.get("pid"), w.get("pid_start"), env) or (
            tabs is not None and w.get("tab") and w["tab"] not in tabs)
        if gone:
            if prune:
                remove(p)
            continue
        out.append(w)
    return sorted(out, key=lambda w: (_float(w.get("made")) or 0, str(w.get("id"))))


def agent_states(env, now, tabs=None, prune=True):
    """What the agents' hooks wrote (<run>/power/agents/<tab>.<session>.json); a file whose agent process or tab is gone is removed."""
    out = []
    for p in glob.glob(os.path.join(run_dir(env), "agents", "*.json")):
        a = read_json(p)
        gone = a is None or not alive(a.get("pid"), a.get("pid_start"), env) or (tabs is not None and a.get("tab") not in tabs)
        if gone:
            if prune:
                remove(p)
            continue
        out.append(a)
    return sorted(out, key=lambda a: (str(a.get("tab")), str(a.get("session"))))


def cron_fire(c, after):
    """The next time after `after` that an agent's scheduled prompt fires: its exact time when the agent gave it and it is still ahead, else
    its expression plus the offset the agent added to it (Claude Code delays a recurring cron by a fixed amount per task)."""
    nxt = _float(c.get("next"))
    if nxt is not None and nxt > after:
        return nxt
    if not c.get("recurring"):
        return None
    t = cron_next(c.get("schedule"), after - (_float(c.get("offset")) or 0))
    return None if t is None else t + (_float(c.get("offset")) or 0)


def collect_waits(env, now, rows, prune=True):
    """Every wait, for the answer and for a person: [{"source", "what", "tab", and "began", "end", "every" (a span) or "at" (a time)}]."""
    tabs = None if rows is None else {str(r.get("tab")) for r in rows}
    out = []
    for w in declared_waits(env, now, tabs, prune):
        out.append({"source": "declared", "what": "wait %s (%s)" % (w["id"], w.get("reason")), "tab": w.get("tab"),
                    "began": w["made"], "end": w["until"], "every": _float(w.get("every"))})
    for a in agent_states(env, now, tabs, prune):
        who = "%s in tab %s" % (a.get("agent") or "an agent", a.get("tab"))
        for tid, m in sorted((a.get("monitors") or {}).items()):
            began = _float((m or {}).get("since")) or now
            end = min(began + WAIT_MAX_S, _float((m or {}).get("end")) or INF)
            out.append({"source": "agent", "what": "monitor %s of %s" % (tid, who), "tab": a.get("tab"), "began": began, "end": end, "every": None})
        for cid, c in sorted((a.get("crons") or {}).items()):
            made = _float((c or {}).get("made")) or now
            if c.get("recurring") and now - made > CRON_MAX_AGE_S:
                continue
            at = cron_fire(c, now - AT_WINDOW_S)
            if at is not None:
                out.append({"source": "agent", "what": "%s %s of %s" % ("scheduled wakeup" if c.get("loop") else "cron", cid, who),
                            "tab": a.get("tab"), "at": at, "cron": c})
    seen_path = os.path.join(run_dir(env), "inferred.json")
    seen = read_json(seen_path) or {}
    now_seen = {}
    for r in rows or []:
        st = _status(r, env)
        n = st.get("background") if isinstance(st, dict) and st.get("state") == "idle" else None
        if not isinstance(n, int) or n <= 0:
            continue
        tab = str(r.get("tab"))
        began = _float((seen.get(tab) or {}).get("since")) or now
        now_seen[tab] = {"since": began}
        out.append({"source": "inferred", "what": "%s in tab %s awaits %d background task%s" % (
            r.get("agent") or r.get("cmd") or "an agent", tab, n, "" if n == 1 else "s"), "tab": tab, "began": began,
            "end": began + WAIT_MAX_S, "every": None})
    if prune and rows is not None and now_seen != seen:
        write_json(seen_path, now_seen)
    return out


def wait_phase(w, now, s):
    """(blocks now: a reason or None, the next time it needs the box: an epoch or None) of one wait, by the settings of the answer."""
    if "at" in w:
        at = w["at"]
        while at is not None and at + AT_WINDOW_S <= now:
            at = cron_fire(w["cron"], at + 1)
        if at is None:
            return None, None
        blocks = "due %s" % ("now" if at <= now else "in %ds" % (at - now)) if at - WAKE_SOON_S <= now < at + AT_WINDOW_S else None
        nxt = at if at > now else cron_fire(w["cron"], at + 1)
        return blocks, nxt
    began, end, every = w["began"], w["end"], w.get("every")
    max_s = s["wait_max_s"] if w["source"] != "declared" else INF
    end = min(end, began + max_s)
    if now >= end:
        return None, None
    awake_until = min(end, began + s["wait_awake_s"])
    if now < awake_until:
        return "the box stays awake for it until %s" % (stamp(awake_until) if awake_until < INF else "it ends"), None
    cadence = max(s["wait_wake_s"], every or 0)
    window = min(cadence, every + 30 if every else s["wait_window_s"])
    k = math.floor((now - awake_until) / cadence)
    if k >= 1 and now < awake_until + k * cadence + window:
        nxt = awake_until + (k + 1) * cadence
        return "woken for it: up for %ds more" % (awake_until + k * cadence + window - now), (nxt if nxt < end else None)
    nxt = awake_until + (k + 1) * cadence
    return None, (nxt if nxt < end else None)


def next_wake(env, now, extra=()):
    """(epoch rounded down to the minute, what it is for a person) of the earliest active scheduled automation, wake or wait's wake (`extra`:
    (epoch, what) pairs) after now; (None, None) when there is none."""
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
    for at, what in extra:
        if at is not None and at > now and (best[0] is None or at < best[0]):
            best = (at, what)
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

def evaluate(env, now=None, sleep=time.sleep, mode="balanced", min_sleep=None):
    """Everything the box knows, for itself: {"blockers": {kind: [reasons]}, "suspendable", "recheck_after_s", "wake", "risk", ...}."""
    s = settings(env, mode, min_sleep)
    now = time.time() if now is None else now
    notice_sleep(env, now)
    blockers = {}

    def block(kind, why):
        blockers.setdefault(kind, []).append(why)

    cores = cpu_cores(env, now, sleep)                       # first: the tabs' own reading must not be measured
    if cores is not None and cores > s["cpu_busy"]:
        block("job", "the box used %.2f cores (more than %.2f)" % (cores, s["cpu_busy"]))
    rows = read_tabs(env)
    agents = working_agents(env, rows)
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

    waits, extra, risk = [], [], "none"
    for w in collect_waits(env, now, rows):
        blk, nxt = wait_phase(w, now, s)
        if blk:
            block("wait", "%s: %s" % (w["what"], blk))
        if nxt is not None:
            extra.append((nxt, w["what"]))
        if w["source"] == "inferred" and now < min(w["end"], w["began"] + s["wait_max_s"]):
            risk = "wait"
        waits.append(dict(w, blocks=blk, next=nxt))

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
    wake, wake_id = next_wake(env, now, extra)
    return {
        "now": now,
        "blockers": blockers,
        "quiet_since": quiet_since,
        "suspendable": not blockers and quiet_since is not None and now - quiet_since >= s["grace_s"],
        "recheck_after_s": int(recheck),
        "wake": wake,
        "wake_id": wake_id,
        "holds": hs,
        "waits": waits,
        "risk": risk,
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
        out["risk"] = ev["risk"]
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
        out["risk"] = ev["risk"]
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

def call_state(env, now=None, sleep=time.sleep, mode="balanced", min_sleep=None):
    with Lock(env):
        ev = evaluate(env, now, sleep, mode, min_sleep)
    return ev, host_state(ev)


def call_prepare(env, now=None, sleep=time.sleep, sync=os.sync, mode="balanced", min_sleep=None):
    with Lock(env):
        ev = evaluate(env, now, sleep, mode, min_sleep)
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
    for sub in ("holds", "wakes", "waits"):
        for p in glob.glob(os.path.join(run_dir(env), sub, "*.json")):
            hid = os.path.basename(p)[: -len(".json")]
            if which == "--all" or hid == which:
                remove(p)
                gone.append(hid)
    if not gone and which != "--all":
        raise usage_error("no hold, wake or wait %r (swarmbox-power holds, wakes, waits)" % which)
    return gone


# ---------------------------------------------------------------- the agents' hooks

def agent_pid(env, comm):
    """(pid, start) of the nearest ancestor of this process named `comm` (the agent that runs the hook, through its shell); (None, None)."""
    proc = env.get("SWARMBOX_POWER_PROC_DIR") or "/proc"
    pid = os.getppid()
    for _ in range(8):
        try:
            with open(os.path.join(proc, str(pid), "stat"), encoding="ascii", errors="replace") as f:
                st = f.read()
        except OSError:
            break
        if st[st.find("(") + 1:st.rfind(")")] == comm:
            return pid, proc_start(pid, env)
        rest = st.rpartition(")")[2].split()
        if len(rest) < 2 or not rest[1].isdigit() or int(rest[1]) <= 1:
            break
        pid = int(rest[1])
    return None, None


def hook(env, aid, payload, now=None):
    """One event of an agent's hooks, read by its power adapter (agent/power.py of its addon: `event(payload)`, docs/addons.md
    3.2) and folded into <run>/power/agents/<tab>.<session>.json: the agent's monitors that run, and its scheduled prompts with their
    next time. Only ids, kinds, cron expressions and times are kept. Returns the state written (None when it was removed or skipped)."""
    now = time.time() if now is None else now
    tab = env.get("HC_TERMINAL_ID") or ""
    a = swarmbox_agents.get(aid, env)
    mod = swarmbox_agents.hook(aid, "power", env) if a else None
    ev = mod.event(payload) if mod and hasattr(mod, "event") else None
    session = str((ev or {}).get("session") or "")
    if not ev or not TAB_RE.match(tab) or not SESSION_RE.match(session):
        return None
    path = os.path.join(run_dir(env), "agents", "%s.%s.json" % (tab, session))
    with Lock(env, "agents.lock"):             # not the answer's lock: an answer takes a second, and the agent waits for its hook
        if ev.get("end"):
            remove(path)
            return None
        st = read_json(path) or {"agent": aid, "tab": tab, "session": session, "monitors": {}, "crons": {}}
        if st.get("pid") is None:
            st["pid"], st["pid_start"] = agent_pid(env, a.get("cmd") or aid)
        mons, crons = st.setdefault("monitors", {}), st.setdefault("crons", {})
        if ev.get("monitor"):
            mid, tmo = ev["monitor"]
            mons[mid] = {"since": now, "end": now + tmo if tmo else None}
        if ev.get("cron"):
            cid, c = ev["cron"]
            c = dict(c, made=now)
            base = cron_next(c["schedule"], now)
            if c["recurring"] and c.get("next") is not None and base is not None:
                c["offset"] = c["next"] - base
            crons[cid] = c
        if ev.get("uncron"):
            crons.pop(ev["uncron"], None)
        if ev.get("wakeup") and ev["wakeup"] > now:
            crons["wakeup-%d" % ev["wakeup"]] = {"schedule": "", "recurring": False, "loop": True, "made": now, "next": ev["wakeup"]}
        if ev.get("monitors") is not None:
            st["monitors"] = {k: mons.get(k) or {"since": now, "end": None} for k in ev["monitors"]}
        if ev.get("crons") is not None:
            keep = {}
            for c in ev["crons"]:
                if c["id"] in crons:
                    keep[c["id"]] = crons[c["id"]]
                    continue
                pend = [k for k in crons if k.startswith("wakeup-")] if c.get("loop") else []
                if pend:                                     # the wakeup this turn asked for: its exact time, now under its id
                    keep[c["id"]] = dict(crons.pop(pend[0]))
                    continue
                keep[c["id"]] = {"schedule": c["schedule"], "recurring": c["recurring"], "loop": c.get("loop", False), "made": now,
                                 "next": None if c["recurring"] else cron_next(c["schedule"], now - 60)}
            st["crons"] = keep
        st["at"] = now
        write_json(path, st)
        return st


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
    for w in ev.get("waits") or []:
        if w.get("blocks"):
            continue
        lines.append("waits (%s): %s%s" % (w["source"], w["what"], ", next wake %s" % stamp(w["next"]) if w.get("next") else ""))
    if ev["wake"] is not None:
        lines.append("must run again at %s (%s)" % (stamp(ev["wake"]), ev["wake_id"]))
    if ev["suspending"]:
        lines.append("the host said it is about to suspend the box (prepare answered go)")
    if ev.get("woke") and _float(ev["woke"].get("at")) is not None:
        lines.append("last woke %s ago, after sleeping %s" % (ago(ev["now"] - ev["woke"]["at"]), ago(_float(ev["woke"].get("slept_s")) or 0)))
    lines.append("the host learns: suspendable %s, ask again in %ds, next wake %s%s" % (
        "yes" if ev["suspendable"] else "no", ev["recheck_after_s"], stamp(ev["wake"]) if ev["wake"] is not None else "none",
        ", the kinds of blocker and the risk (%s)" % ev["risk"] if ev["explain"] else
        " (nothing more: SWARMBOX_POWER_EXPLAIN=1 adds the kinds of blocker and the risk)"))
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
        min_sleep = None
        if "--min-sleep" in args:
            i = args.index("--min-sleep")
            if i + 1 >= len(args) or cmd not in ("state", "prepare"):
                raise usage_error("--min-sleep DURATION is for state and prepare")
            min_sleep = parse_duration(args[i + 1], 86400, "--min-sleep is from 1 minute to 1 day")
            if min_sleep < 60:
                raise usage_error("--min-sleep is from 1 minute to 1 day")
            del args[i:i + 2]
        if cmd in ("-h", "--help", "help") or "--help" in args or "-h" in args:
            sub = [line for line in HELP.splitlines() if line.startswith("  swarmbox-power %s " % cmd)]
            out.write("usage:\n" + "\n".join(sub or HELP.splitlines()) + "\n")
            return 0
        if cmd in ("state", "prepare", "abort", "resumed"):
            if len(args) > 1:
                raise usage_error("%s takes no argument" % cmd)
            if cmd == "state":
                ev, answer = call_state(env, mode=mode, min_sleep=min_sleep)
            elif cmd == "prepare":
                ev, answer = call_prepare(env, mode=mode, min_sleep=min_sleep)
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
        if cmd == "wait":
            rest, opts = args[1:], {}
            while rest and rest[0] in ("--every", "--max", "--pid", "--tab"):
                if len(rest) < 2:
                    raise usage_error("%s needs a value" % rest[0])
                opts[rest[0]] = rest[1]
                rest = rest[2:]
            w = make_wait(env, " ".join(rest), every=opts.get("--every"), most=opts.get("--max"), pid=opts.get("--pid"), tab=opts.get("--tab"))
            if as_json:
                out.write(json.dumps(w) + "\n")
            else:
                out.write("%s: waits until %s%s%s: %s\n" % (w["id"], stamp(w["until"]), ", or until process %d ends" % w["pid"] if w["pid"] else "",
                                                         ", polled every %ds" % w["every"] if w["every"] else "", w["reason"]))
            return 0
        if cmd == "waits":
            now = time.time()
            s = settings(env)
            ws = []
            for w in collect_waits(env, now, read_tabs(env), prune=False):
                blk, nxt = wait_phase(w, now, s)
                ws.append({k: v for k, v in dict(w, blocks=blk, next=nxt).items() if k != "cron" and v != INF})
            if as_json:
                out.write(json.dumps(ws) + "\n")
            else:
                for w in ws:
                    out.write("%-8s  %s  %s\n" % (w["source"], w["what"], w["blocks"] or ("next wake %s" % stamp(w["next"]) if w["next"] else "no wake")))
                if not ws:
                    out.write("no wait\n")
            return 0
        if cmd == "hook":
            if len(args) != 2:
                raise usage_error("hook AGENT (the agent's hook passes its event on standard input)")
            try:
                payload = json.loads(sys.stdin.read() or "{}")
                hook(env, args[1], payload if isinstance(payload, dict) else {})
            except Exception as e:  # noqa: BLE001  - a hook never fails the agent: what it could not record, it says on standard error
                sys.stderr.write("swarmbox-power hook: %s: %s\n" % (type(e).__name__, e))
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
