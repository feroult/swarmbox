"""The sysop's automations (docs/sysop-design.md, "Automations"): goals at a time (schedule) and goals when a tab changes (trigger).

THE RECORD is <state>/sysop/automations.json, changed under an flock (automations.lock) by the MCP server (the brain creates one), the CLI
and the Web Studio (pause, resume, cancel) and the service (it fires them). One writer at a time, whole file replaced (ipc.write_json).

THE TIMES. A schedule has `cron` (five fields in the local time zone: minute hour day month weekday; `*`, lists, ranges, steps; weekday 0 or 7 is
Sunday; when both day and weekday are restricted either one matches, as in cron), `every` (seconds, at least MIN_EVERY) or `at` (once).
`next` is the next time it is due. A trigger has a tab and `when`: blocked | idle | working | done (the state the tab reports, OSC 7501),
text (a regular expression on its screen) or gone (the tab closes); it fires on a change, at most once per `cooldown` seconds.

A trigger with `follow` is the sysop's way back to something it started (run's `then`, or a one-shot `done` trigger on a tab that works): it waits for
the tab to be at rest, a state and not a change (FollowWatch), so no turn that ended too soon is missed.

Every automation ends by itself: at `expires`, after `max_runs` runs, after its one run (`at`), or (a trigger) when its tab is gone.
"""
import datetime
import fcntl
import os
import re
import time

from . import ipc

MIN_EVERY = 60
LATE_SLACK = 10           # seconds past its time a run may fire and keep its grid (G77): the service looks every 3 s (TRIGGER_EVERY)
MIN_COOLDOWN = 30
DEFAULT_COOLDOWN = 300
MAX_ACTIVE = 20
FOLLOW_QUIET = 4          # seconds a followed tab must stay at rest: an agent that takes its queued message right after a turn is not done yet
FOLLOW_FIRST = 5          # seconds from the typing to the first look at the tab (its events come at once, with no look)
FOLLOW_CHECK = 15         # seconds between two looks after that
FOLLOW_CHAIN = 10         # follow-ups in a row, each started by the run of the one before, with no word of the user between them
FOLLOW_TRIES = 3          # runs the host or the brain may fail before a follow-up is given up
FOLLOW_RETRY = 60         # seconds before such a run is made again
MAX_THEN = 600
MAX_PROMPT = 2000
DAY = 86400
DEFAULT_EXPIRES = {"schedule": 7 * DAY, "trigger": DAY}
MAX_EXPIRES = 30 * DAY
WHEN = ("blocked", "idle", "working", "done", "stalled", "text", "gone")
STATE_WHEN = ("blocked", "idle", "working", "done", "stalled", "gone")
STATES = ("active", "paused", "ended")
HISTORY = 50              # runs kept in an automation's history (automations.json)
HISTORY_SUMMARY = 200     # characters of a run's summary in the history
RESTORE_FOR = 600         # seconds after a cancel in which `restore` brings an automation back as it was (the Studio's Undo)


class AutomationError(ValueError):
    """A request that cannot become an automation: the English text goes back to the brain; `code` (every_too_short, ...) and `fields`
    ({"min": 60}, ...) are what the Studio and the app word in the box language (a failed step, a refused event)."""

    def __init__(self, message, code, **fields):
        super().__init__(message)
        self.code, self.fields = code, fields


# ---- the record
def path(paths):
    return os.path.join(paths.state, "automations.json")


def _valid(d):
    return isinstance(d, dict) and isinstance(d.get("items"), list)


def _floor(paths):
    """The highest automation number ever used, when the record is gone or was set aside damaged: what the damaged copies still name,
    and the goals its runs left (goals/a<N>-...). A new automation never takes the id of an old one, whose runs are in the history."""
    best = ipc.damaged_seq(path(paths), r'"(?:id":"a|seq":)(\d+)')
    try:
        for n in os.listdir(getattr(paths, "goals", os.path.join(paths.state, "goals"))):
            m = re.match(r"a(\d+)-", n)
            if m:
                best = max(best, int(m.group(1)))
    except OSError:
        pass
    return best


def load(paths):
    """The record. A damaged one is set aside (ipc.read_record: automations.json.damaged-<time>, one system event) and never written over:
    update() starts a new record with its seq past every id the old one used."""
    d = ipc.read_record(path(paths), _valid, events=os.path.join(paths.state, "system_events.jsonl"))
    if d is None:
        return {"seq": 0, "items": []}
    d.setdefault("seq", 0)
    d["items"] = [x for x in d["items"] if isinstance(x, dict) and x.get("id")]
    return d


def update(paths, fn):
    """Run fn(record) under the lock and write the record when fn returns without raising; fn's value is returned."""
    os.makedirs(paths.state, mode=0o700, exist_ok=True)
    fd = os.open(os.path.join(paths.state, "automations.lock"), os.O_RDWR | os.O_CREAT | os.O_CLOEXEC, 0o600)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX)
        d = load(paths)
        if not os.path.exists(path(paths)):
            d["seq"] = max(int(d.get("seq") or 0), _floor(paths))
        out = fn(d)
        for x in d["items"]:
            x["desc"] = describe(x)          # the panel shows this line as it is: one wording, written here
        ipc.write_json(path(paths), d)
        return out
    finally:
        os.close(fd)


def active(d):
    return [x for x in d["items"] if x.get("state") == "active"]


def find(d, aid):
    for x in d["items"]:
        if x.get("id") == aid:
            return x
    raise AutomationError("no automation %r (the automations are: %s)" % (aid, ", ".join(x["id"] for x in d["items"] if x.get("state") != "ended") or "none"),
                          "no_such_automation")


def prune(d, now, keep=40):
    """Ended automations are kept for the panel for a while: the newest `keep`, none older than a week."""
    ended = [x for x in d["items"] if x.get("state") == "ended"]
    drop = {x["id"] for x in ended if now - (x.get("ended") or 0) > 7 * DAY}
    drop |= {x["id"] for x in sorted(ended, key=lambda x: x.get("ended") or 0)[:-keep]} if len(ended) > keep else set()
    d["items"] = [x for x in d["items"] if x["id"] not in drop]


# ---- durations and times
_DUR = re.compile(r"^\s*(\d+(?:\.\d+)?)\s*(s|sec|secs|seconds?|m|min|mins|minutes?|h|hours?|d|days?)?\s*$", re.I)


def duration(v, name="duration"):
    """Seconds of 90, "90s", "10m", "2h", "1d"."""
    if isinstance(v, bool):
        raise AutomationError("%s must be a duration like 90s, 10m, 2h or 1d" % name, "bad_duration", field=name)
    if isinstance(v, (int, float)):
        return float(v)
    m = _DUR.match(str(v or ""))
    if not m:
        raise AutomationError("%s must be a duration like 90s, 10m, 2h or 1d, not %r" % (name, v), "bad_duration", field=name)
    n, unit = float(m.group(1)), (m.group(2) or "s").lower()
    return n * {"s": 1, "m": 60, "h": 3600, "d": DAY}[unit[0]]


def when_at(v, now):
    """The epoch of "in 20m", "14:10" (today, else tomorrow), "2026-11-27 14:10" or an ISO time, in the local time zone."""
    s = str(v or "").strip()
    if not s:
        raise AutomationError("at must be a time like 14:10, 2026-11-27 14:10 or in 20m", "bad_time")
    if s.lower().startswith("in "):
        return now + duration(s[3:], "at")
    m = re.match(r"^(\d{1,2}):(\d{2})$", s)
    base = datetime.datetime.fromtimestamp(now)
    if m:
        t = base.replace(hour=int(m.group(1)), minute=int(m.group(2)), second=0, microsecond=0)
        if t.timestamp() <= now:
            t += datetime.timedelta(days=1)
        return t.timestamp()
    for fmt in ("%Y-%m-%d %H:%M", "%Y-%m-%dT%H:%M", "%Y-%m-%d %H:%M:%S", "%Y-%m-%dT%H:%M:%S"):
        try:
            return datetime.datetime.strptime(s[:19], fmt).timestamp()
        except ValueError:
            pass
    raise AutomationError("at must be a time like 14:10, 2026-11-27 14:10 or in 20m, not %r" % s, "bad_time")


def stamp(t):
    return time.strftime("%Y-%m-%d %H:%M", time.localtime(t)) if t else "-"


# ---- cron
_FIELDS = (("minute", 0, 59), ("hour", 0, 23), ("day", 1, 31), ("month", 1, 12), ("weekday", 0, 7))


def _field(text, name, lo, hi):
    out = set()
    for part in text.split(","):
        step = 1
        if "/" in part:
            part, s = part.split("/", 1)
            if not s.isdigit() or int(s) < 1:
                raise AutomationError("cron: the step of the %s field must be a whole number above 0" % name, "bad_cron")
            step = int(s)
        if part == "*":
            a, b = lo, hi
        elif re.fullmatch(r"\d+-\d+", part):
            a, b = (int(x) for x in part.split("-"))
        elif part.isdigit():
            a = b = int(part)
            if step > 1:
                b = hi
        else:
            raise AutomationError("cron: %r is not a value of the %s field" % (part, name), "bad_cron")
        if not (lo <= a <= hi and lo <= b <= hi and a <= b):
            raise AutomationError("cron: the %s field takes %d to %d" % (name, lo, hi), "bad_cron")
        out.update(range(a, b + 1, step))
    return out


def parse_cron(text):
    words = str(text or "").split()
    if len(words) != 5:
        raise AutomationError("cron takes five fields: minute hour day month weekday (for example */10 * * * *)", "bad_cron")
    sets = [_field(w, n, lo, hi) for w, (n, lo, hi) in zip(words, _FIELDS)]
    if 7 in sets[4]:
        sets[4] = (sets[4] - {7}) | {0}
    return {"min": sets[0], "hour": sets[1], "day": sets[2], "month": sets[3], "wday": sets[4],
            "day_any": words[2] == "*", "wday_any": words[4] == "*"}


def cron_next(text, after):
    """The first time after `after` (an epoch) that the cron line matches, in the local time zone; None within 400 days."""
    c = parse_cron(text)
    start = datetime.datetime.fromtimestamp(after).replace(second=0, microsecond=0) + datetime.timedelta(minutes=1)
    day = start.replace(hour=0, minute=0)
    for _ in range(400):
        if day.month in c["month"]:
            dom = day.day in c["day"]
            dow = ((day.weekday() + 1) % 7) in c["wday"]          # cron: 0 is Sunday; Python: 0 is Monday
            if c["day_any"] and c["wday_any"]:
                ok = True
            elif c["day_any"]:
                ok = dow
            elif c["wday_any"]:
                ok = dom
            else:
                ok = dom or dow
            if ok:
                for h in sorted(c["hour"]):
                    for mi in sorted(c["min"]):
                        t = day.replace(hour=h, minute=mi)
                        if t >= start:
                            return t.timestamp()
        day += datetime.timedelta(days=1)
    return None


def cron_period(text):
    """The shortest gap between two times of a cron line over the next two days (to keep the MIN_EVERY floor)."""
    t = time.time()
    times = []
    for _ in range(4):
        n = cron_next(text, t)
        if n is None:
            break
        times.append(n)
        t = n
    return min((b - a for a, b in zip(times, times[1:])), default=DAY)


# ---- create, change
MAX_NAME = 40


def default_name(x):
    """The name of an automation created without one: its kind and cadence ("Schedule every 1 min", "Trigger when 2:api becomes idle"),
    never the prompt's words, which read as an instruction and not as a title. The brain is asked to give a name: this is the fallback."""
    return clean_name("%s %s" % ("Trigger" if x.get("kind") == "trigger" else "Schedule", how(x)))


def clean_name(name):
    """A short name on one line: no brackets or quotes (the lines of describe() and the history quote it), at most MAX_NAME characters."""
    s = " ".join(re.sub(r"[\x00-\x1f\x7f\[\]\"«»]+", " ", str(name or "")).split())
    return s if len(s) <= MAX_NAME else s[:MAX_NAME - 1].rstrip() + "…"


MAX_ABOUT = 160
MAX_ASKED = 300
# words of the brain's own tools and controls: an `about` is read by the user, so a snake_case name ("box_state"), a key=value
# ("quiet=true") or code in backticks is refused with a reason the brain can fix
INTERNAL = re.compile(r"`|\b[a-z]+_[a-z_]+\b|\b\w+=")


def clean_about(about):
    """The line an automation shows the user: one line, at most MAX_ABOUT characters; refused with a reason when it reads as the brain's own
    words (a tool name, a key=value). Empty when not given (the caller decides whether it is required)."""
    s = " ".join(re.sub(r"[\x00-\x1f\x7f]+", " ", str(about or "")).split())
    if s and INTERNAL.search(s):
        raise AutomationError("about is read by the user: write what it does in plain words of the box language, with no tool names, "
                              "key=value or code", "about_internal")
    return s if len(s) <= MAX_ABOUT else s[:MAX_ABOUT - 1].rstrip() + "…"


def name_of(x):
    """The name of an automation; one made before names had none: its kind and cadence."""
    return clean_name(x.get("name")) or default_name(x)


def how(x):
    """When it runs, in a few words: every 10 min, cron */5 * * * *, once at 14:10, when t3 becomes idle."""
    if x.get("kind") == "schedule":
        if x.get("cron"):
            how = "cron %s" % x["cron"]
        elif x.get("every"):
            how = "every %s" % human(x["every"])
        else:
            how = "once at %s" % stamp(x.get("at"))
    else:
        how = "when %s %s" % (x.get("label") or x.get("tab"), "shows /%s/" % x.get("text") if x.get("when") == "text" else
                              "goes away" if x.get("when") == "gone" else "becomes %s" % x.get("when"))
    return how


def describe(x):
    """One line for a person and for the brain."""
    n, c = x.get("runs", 0), counted(x)
    runs = "%d run%s" % (n, "" if n == 1 else "s") + (
        (" of %d" % x["max_runs"] if n == c else ", %d of %d counted" % (c, x["max_runs"])) + " (%d left)" % max(0, x["max_runs"] - c)
        if x.get("max_runs") else "") + (", %d failed" % x["failed_runs"] if x.get("failed_runs") else "")     # the count the brain repeats
    nxt = (", next %s" % stamp(x["next"])) if x.get("kind") == "schedule" and x.get("next") and x.get("state") == "active" else ""
    end = x.get("why") if x.get("state") == "ended" else "until %s" % stamp(x.get("expires"))
    if x.get("state") == "paused" and x.get("why"):
        end = "paused (%s), %s" % (x["why"], end)
    return '%s [%s] "%s", %s, %s%s, %s: %s' % (x["id"], x.get("state"), name_of(x), how(x), runs, nxt, end, x.get("prompt", "")[:200])


def outcome(h):
    """One run of the history in a few words: run 3 quiet: nothing changed."""
    word = "quiet" if h.get("quiet") else h.get("state") or "?"
    return "run %s %s%s" % (h.get("run") or "?", word, (": " + h["summary"]) if h.get("summary") else "")


def listing(x):
    """describe(), and the outcome of the last run (the tool's and the CLI's list): what a run found is read here, not in the chat."""
    hist = x.get("history") or []
    return describe(x) + ("\n  last: %s" % outcome(hist[-1]) if hist else "")


def one_line(text, n=HISTORY_SUMMARY):
    s = " ".join(str(text or "").split())
    return s if len(s) <= n else s[:n - 1].rstrip() + "…"


# the codes of a run that failed for a reason of the host or the brain, not of its own work (docs/sysop-design.md, "Automations"): such a
# run does not count toward max_runs, so "stop after 6 runs" still gives the user 6 (it is run again at the next time)
HOST_FAILS = ("lost", "lost_run", "service_stopped", "internal", "disk_full", "queue_full", "incomplete")


def excused(entry):
    """A run's outcome that failed for a host or brain reason (lost, brain_*, incomplete): it does not count toward the limit."""
    code = str(entry.get("error_code") or "")
    return entry.get("state") in ("failed", "lost") and (code in HOST_FAILS or code.startswith("brain_"))


def counted(x):
    """The runs that count toward max_runs: the ended runs, less those the host or the brain failed. A record kept before the count
    (no `counted`) counts every run it fired, as it did then."""
    return int(x["counted"]) if "counted" in x else int(x.get("runs") or 0)


def record_run(d, aid, entry):
    """Add a run's outcome ({run, goal, t, state, quiet, summary}, and error_code when it failed with one) to the automation's history,
    the last HISTORY runs, and count it: ok_runs (it did not fail), failed_runs (it failed or was lost, whatever the reason), counted
    (toward max_runs: all but excused()). The limit is reached here, when the run's outcome is known; expire() ends the automation at the
    next turn of the timers. An automation that is gone (pruned) is left alone."""
    for x in d["items"]:
        if x.get("id") == aid:
            x["history"] = (list(x.get("history") or []) + [entry])[-HISTORY:]
            failed = entry.get("state") in ("failed", "lost")
            if "counted" not in x:                 # a record kept before the count: its runs so far, this one not yet among them
                x["counted"] = max(0, int(x.get("runs") or 0) - 1)
                x.setdefault("ok_runs", x["counted"])
            x["ok_runs" if not failed else "failed_runs"] = int(x.get("ok_runs" if not failed else "failed_runs") or 0) + 1
            if entry.get("interim"):
                return x                           # a follow-up told of a dialog on the way: what it waits for is still to come
            if not excused(entry) or (x.get("follow") and x["failed_runs"] >= FOLLOW_TRIES):
                x["counted"] += 1
            else:
                x.pop("fired", None)               # a follow-up whose run was lost is made again (FollowWatch.ready, after FOLLOW_RETRY)
            return x
    return None


def reached(x):
    """It has a run limit and made its runs (counted())."""
    return bool(x.get("max_runs")) and counted(x) >= x["max_runs"]


def human(seconds):
    s = int(seconds)
    for unit, n in (("d", DAY), ("h", 3600), ("min", 60)):
        if s >= n and s % n == 0:
            return "%d %s" % (s // n, unit)
    return "%d s" % s


def new_schedule(d, now, prompt, cron=None, every=None, at=None, expires=None, max_runs=0, goal="", source="", name=None, about=None, asked=""):
    prompt = _prompt(prompt)
    given = [k for k, v in (("cron", cron), ("every", every), ("at", at)) if v not in (None, "")]
    if len(given) != 1:
        raise AutomationError("a schedule takes exactly one of cron, every or at", "one_timing")
    x = {"kind": "schedule", "prompt": prompt, **_words(about, asked)}
    if cron:
        if cron_next(cron, now) is None:
            raise AutomationError("cron %r never matches" % cron, "cron_never")
        if cron_period(cron) < MIN_EVERY:
            raise AutomationError("cron %r runs more often than once a minute" % cron, "every_too_short", min=MIN_EVERY)
        x["cron"], x["next"] = " ".join(str(cron).split()), cron_next(cron, now)
    elif every not in (None, ""):
        sec = duration(every, "every")
        if sec < MIN_EVERY:
            raise AutomationError("every must be at least %d seconds" % MIN_EVERY, "every_too_short", min=MIN_EVERY)
        x["every"], x["next"] = sec, now + sec
    else:
        t = when_at(at, now)
        if t <= now:
            raise AutomationError("at %s is in the past" % stamp(t), "at_past")
        x["at"], x["next"], max_runs = t, t, 1
    x["name"] = clean_name(name) or default_name(x)
    return _add(d, now, x, expires, max_runs, goal, source)


def new_trigger(d, now, prompt, tab, label, when, text=None, cooldown=None, expires=None, max_runs=0, goal="", source="", name=None,
                about=None, asked=""):
    prompt = _prompt(prompt)
    if when not in WHEN:
        raise AutomationError("when must be one of %s" % ", ".join(WHEN), "bad_when")
    x = {"kind": "trigger", "prompt": prompt, "tab": tab, "label": label or tab, "when": when, **_words(about, asked)}
    if when == "text":
        if not text:
            raise AutomationError("when=text needs text: a regular expression to look for on the screen", "text_needed")
        try:
            re.compile(text)
        except re.error as e:
            raise AutomationError("text is not a regular expression: %s" % e, "bad_regex")
        x["text"] = str(text)[:200]
    x["name"] = clean_name(name) or default_name(x)
    cd = DEFAULT_COOLDOWN if cooldown in (None, "") else duration(cooldown, "cooldown")
    if cd < MIN_COOLDOWN:
        raise AutomationError("cooldown must be at least %d seconds" % MIN_COOLDOWN, "cooldown_too_short", min=MIN_COOLDOWN)
    x["cooldown"] = cd
    return _add(d, now, x, expires, max_runs, goal, source)


def new_follow(d, now, then, tab, label, name, typed, goal="", source="", asked="", session="", chain=0, tabs=()):
    """The follow-up of what the sysop typed in `tab`: one run of it, with `then` as what to do, when the tab is at rest. A second one of the
    same conversation on the same tab, before the first ran, joins it: one run answers for both."""
    then = one_line(then, MAX_THEN)
    if not then:
        raise AutomationError("then is empty: say what to do when it ends", "prompt_needed")
    said = '- you typed: "%s"\n  then: %s' % (one_line(typed, 200), then)
    for x in active(d):
        if x.get("follow") and x.get("then") and not x.get("runs") and x.get("tab") == tab and x.get("session", "") == session:
            prompt = x["prompt"] + "\n" + said
            if len(prompt) <= MAX_PROMPT:
                x.update({"prompt": prompt, "sent": now, "chain": min(chain, x.get("chain") or 0), "expires": now + DEFAULT_EXPIRES["trigger"], "about": one_line(x["about"] + " · " + then, MAX_ABOUT)})
                return x
    x = {"kind": "trigger", "follow": True, "then": True, "sent": now, "chain": chain, "tab": tab, "label": label or tab, "when": "done",
         "prompt": _prompt("What you typed in the tab `%s` (%s) came to rest. What you typed there, and what to do now:\n%s" % (clean_name(name) or tab, tab, said)),
         "name": clean_name(name) or tab, "about": one_line(then, MAX_ABOUT), "cooldown": MIN_COOLDOWN}
    if asked:
        x["asked"] = one_line(asked, MAX_ASKED)
    if session:
        x["session"] = session
    if tabs:
        x["tabs"] = list(tabs)[-4:]
    return _add(d, now, x, None, 1, goal, source)


def _words(about, asked):
    """What the user reads of an automation instead of its prompt: `about`, one line in the box language saying what it does, and `asked`,
    the user's own words from the goal that created it. Either is left out when empty."""
    out = {"about": clean_about(about), "asked": one_line(asked, MAX_ASKED)}
    return {k: v for k, v in out.items() if v}


def _prompt(p):
    p = str(p or "").strip()
    if not p:
        raise AutomationError("prompt is required: what the sysop does when it runs", "prompt_needed")
    if len(p) > MAX_PROMPT:
        raise AutomationError("prompt has %d characters, at most %d" % (len(p), MAX_PROMPT), "prompt_too_long", max=MAX_PROMPT)
    return p


def _add(d, now, x, expires, max_runs, goal, source):
    if len(active(d)) >= MAX_ACTIVE:
        raise AutomationError("there are already %d active automations: cancel one first" % MAX_ACTIVE, "too_many", max=MAX_ACTIVE)
    life = DEFAULT_EXPIRES[x["kind"]] if expires in (None, "") else duration(expires, "expires")
    if life <= 0 or life > MAX_EXPIRES:
        raise AutomationError("expires must be above 0 and at most 30d", "bad_expires", max_days=MAX_EXPIRES // DAY)
    if max_runs is None or isinstance(max_runs, bool) or not isinstance(max_runs, (int, float)) or max_runs < 0 or int(max_runs) != max_runs:
        raise AutomationError("max_runs must be a whole number, 0 for no limit", "bad_max_runs")
    if x.get("next") and x["next"] > now + life:
        raise AutomationError("it would first run at %s, after it expires (%s): give a longer expires" % (stamp(x["next"]), stamp(now + life)), "expires_first")
    d["seq"] = int(d.get("seq") or 0) + 1
    x.update({"id": "a%d" % d["seq"], "state": "active", "created": now, "goal": goal, "source": source, "expires": now + life,
              "max_runs": int(max_runs), "runs": 0, "counted": 0, "ok_runs": 0, "failed_runs": 0, "last": None})
    d["items"].append(x)
    return x


def reword(d, aid, about, lang, name=None):
    """The brain writes an automation's `about` (and its name, when given) again in the box language `lang` (G62: after a switch of the
    box language, the next run of the automation re-words what the user reads; the page never translates it). Returns the automation."""
    x = find(d, aid)
    if x.get("state") == "ended":
        raise AutomationError("%s has ended (%s)" % (aid, x.get("why", "")), "ended", name=x.get("name") or "")
    s = clean_about(about)
    if not s:
        raise AutomationError("about is required: one line for the user, in the box language, saying what it does", "about_needed")
    x["about"] = s
    if clean_name(name):
        x["name"] = clean_name(name)
    if lang:
        x["about_lang"] = lang
    return x


def by_code(who):
    """Who changed an automation, as a code the Studio and the app word: user, sysop or phone."""
    w = str(who or "").lower()
    return "phone" if "phone" in w else "sysop" if w.startswith("the sysop") else "user"


def set_state(d, aid, action, now, who="the user"):
    x = find(d, aid)
    if action == "restore":
        return restore(d, x, now)
    if x.get("state") == "ended":
        raise AutomationError("%s has ended (%s)" % (aid, x.get("why", "")), "ended", name=x.get("name") or "")
    if action == "cancel":
        # the record stays, with what restore() needs to bring it back as it was for RESTORE_FOR seconds (its runs and history stay too)
        x["undo"] = {k: x[k] for k in ("state", "next", "paused_by", "paused_until", "why") if k in x}
        x["cancelled_at"], x["cancelled_by"] = now, by_code(who)
        end(x, now, "cancelled by %s" % who)
    elif action == "pause":
        # who paused it, as a code the Studio words ("paused by you"): a person's or the sysop's pause is no longer the brain breaker's to lift
        x["state"], x["paused_by"] = "paused", by_code(who)
        x.pop("paused_until", None)
        x.pop("why", None)
    elif action == "resume":
        x["state"] = "active"
        for k in ("paused_by", "paused_until", "why"):
            x.pop(k, None)
        if x.get("kind") == "schedule" and x.get("next") and x["next"] < now:
            x["next"] = following(x, now)
            if x["next"] is None:
                end(x, now, "its time has passed")
    else:
        raise AutomationError("action must be create, list, cancel, pause, resume or restore", "bad_action")
    return x


def restore(d, x, now):
    """Undo a cancel within RESTORE_FOR seconds: the state it had (active or paused), its next time when still ahead (else the following
    one), its runs and history. Refused, with the reason, when it was not cancelled, too long ago, or its time is up."""
    if x.get("state") != "ended" or not x.get("cancelled_at"):
        raise AutomationError("%s was not cancelled: there is nothing to restore" % x["id"], "restore_not_cancelled", name=x.get("name") or "")
    if now - float(x["cancelled_at"]) > RESTORE_FOR:
        raise AutomationError("%s was cancelled more than %d minutes ago: it can no longer be restored (create it again)" % (x["id"], RESTORE_FOR // 60),
                              "restore_too_late", name=x.get("name") or "", minutes=RESTORE_FOR // 60)
    if now >= (x.get("expires") or 0):
        raise AutomationError("%s cannot be restored: its time is up" % x["id"], "restore_time_up", name=x.get("name") or "")
    undo = x.get("undo") if isinstance(x.get("undo"), dict) else {}
    back = undo.get("state") if undo.get("state") in ("active", "paused") else "active"
    if back == "active" and len(active(d)) >= MAX_ACTIVE:
        raise AutomationError("there are already %d active automations: cancel one first" % MAX_ACTIVE, "too_many", max=MAX_ACTIVE)
    nxt = undo.get("next")
    if x.get("kind") == "schedule" and nxt and nxt <= now:
        x["next"] = nxt
        nxt = following(x, now)
        if nxt is None or nxt > x.get("expires", 0):
            raise AutomationError("%s cannot be restored: its time has passed" % x["id"], "restore_time_up", name=x.get("name") or "")
    for k in ("ended", "why", "paused_by", "paused_until", "cancelled_at", "cancelled_by", "undo"):
        x.pop(k, None)
    x["state"], x["restored_at"] = back, now
    if nxt:
        x["next"] = nxt
    for k in ("paused_by", "paused_until", "why"):
        if back == "paused" and k in undo:
            x[k] = undo[k]
    return x


def change(paths, aid, action, now, who="the user"):
    """Pause, resume, cancel or restore an automation, from the Studio, the phone, the CLI or the brain (one path for all): a cancel and a
    restore write one system event (Events: "Cancelled Pulse · 5 runs · by you"). Returns the automation; AutomationError when refused."""
    x = update(paths, lambda d: dict(set_state(d, aid, action, now, who=who)))
    phase = {"cancel": "cancelled", "restore": "restored"}.get(action)
    if phase:
        from .autoname import append_system_event
        append_system_event(os.path.join(paths.state, "system_events.jsonl"), "automation", clock=lambda: now, phase=phase, auto=x["id"],
                            text=describe(x), **dict(event_fields(x), by=by_code(who)))
    return x


def pause_for_brain(d, why, now, until=None):
    """The brain breaker (service.BrainBreaker): pause every active automation, marked as paused by it with the reason, and when the
    brain's quota comes back if it said (epoch seconds). Returns them."""
    out = []
    for x in d["items"]:
        if x.get("state") == "active":
            x["state"], x["paused_by"], x["why"] = "paused", "brain", why
            if until:
                x["paused_until"] = float(until)
            out.append(x)
    return out


def resume_after_brain(d, now):
    """Resume what the brain breaker paused (not what a person or the sysop paused). Returns them."""
    out = []
    for x in d["items"]:
        if x.get("state") == "paused" and x.get("paused_by") == "brain":
            set_state(d, x["id"], "resume", now)
            if x.get("state") == "active":
                x["brain_back"] = now        # the Studio reads a run that failed before this as the breaker's, not as news
                out.append(x)
    return out


def end(x, now, why):
    x["state"], x["why"], x["ended"] = "ended", why, now


# ---- firing
def following(x, now):
    """The next time a schedule is due after `now`, or None (it has no next run)."""
    if x.get("cron"):
        return cron_next(x["cron"], now)
    if x.get("every"):
        n = (x.get("next") or now) + x["every"]
        while n <= now:                              # missed runs (the service was down) are not caught up: the next one is in the future
            n += x["every"]
        return n
    return None


def expire(d, now):
    """End what is over; returns the items that ended now."""
    out = []
    for x in d["items"]:
        if x.get("state") == "ended":
            continue
        if now >= (x.get("expires") or 0):
            end(x, now, "expired")
            out.append(x)
        elif reached(x):
            end(x, now, "done: %d run%s" % (counted(x), "" if counted(x) == 1 else "s"))
            out.append(x)
    return out


def over(d, now):
    """The automations that expire() would end now."""
    return [x for x in d["items"] if x.get("state") != "ended" and (now >= (x.get("expires") or 0) or reached(x))]


MISS_AFTER = 3600.0      # an `at` overdue by more than this (the sysop was down past its time) is missed: it ends and does not run


def due(d, now):
    return [x for x in d["items"] if x.get("kind") == "schedule" and x.get("state") == "active" and x.get("next") and x["next"] <= now]


def ran(x, now):
    """Count a fired run: its number, the schedule's next time, and the end of what is over. A run limit is not checked here: the run
    counts toward it when its outcome is known (record_run), so a run the host or the brain failed is made again."""
    x["runs"] = x.get("runs", 0) + 1
    x["last"] = now
    if x.get("kind") == "schedule":
        nxt = spaced(x, following(x, now), now)
        x["next"] = nxt
        if nxt is None:
            end(x, now, "done: it ran once" if x.get("at") else "no next time")
        elif nxt > x.get("expires", 0):
            end(x, now, "expired")


def clock_of(t, now):
    """A time as the user reads it beside now: 00:24 today, else 2026-12-06 22:10."""
    if time.strftime("%Y-%m-%d", time.localtime(t)) == time.strftime("%Y-%m-%d", time.localtime(now)):
        return time.strftime("%H:%M", time.localtime(t))
    return stamp(t)


def span(seconds):
    """A downtime in a few words: 2 min, 3 h, 2 d."""
    s = max(0.0, float(seconds))
    if s < 2 * 3600:
        return "%d min" % max(1, round(s / 60))
    if s < 2 * DAY:
        return "%d h" % round(s / 3600)
    return "%d d" % round(s / DAY)


def spaced(x, nxt, now):
    """The next time after a run that fired at `now` (G77). A run held back (the start grace, a restart, a busy queue) fires late, and the
    schedule's own grid would then put the next run seconds after it: two runs for one. An `every` schedule that fired more than LATE_SLACK
    after its time starts its grid again from this run; a cron line skips a time less than half its period away."""
    if nxt is None:
        return None
    if x.get("every"):
        due = x.get("next") or now
        return now + x["every"] if now - due > min(LATE_SLACK, x["every"] / 2) else nxt
    if x.get("cron") and nxt - now < cron_period(x["cron"]) / 2:
        return cron_next(x["cron"], nxt)
    return nxt


def late_reason(x, started, down_from):
    """Why a schedule runs late (docs/sysop-design.md, "Automations"): it was due before this start of the sysop. None when it was not.
    `down_from` is the sysop's last sign of life before the start (service.ALIVE), None when unknown."""
    due_at = x.get("next")
    if not started or not due_at or due_at >= started:
        return None
    down = (", the sysop was down %s" % span(started - down_from)) if down_from and down_from < started else ", the sysop was not running"
    return "late: due %s%s" % (clock_of(due_at, started), down)


def missed(x, now, started, down_from):
    """An `at` overdue by more than MISS_AFTER ends missed and does not run: its time has gone by. True when it did."""
    if not x.get("at") or not x.get("next") or now - x["next"] <= MISS_AFTER:
        return False
    why = late_reason(x, started or now, down_from) or "late: due %s" % clock_of(x["next"], now)
    end(x, now, "missed: " + why[len("late: "):])
    return True


def skip_schedule(x, now):
    """A schedule whose last goal still waits or runs: this time is skipped, the next one is set."""
    nxt = following(x, now)
    x["next"] = nxt
    if nxt is None or nxt > x.get("expires", 0):
        end(x, now, "expired")


class TriggerWatch:
    """What a trigger saw at its last look (in the service's memory; a restart starts again without firing: a change is only seen after a
    first look). look() returns the reason to fire, or None."""

    def __init__(self):
        self.seen = {}

    def look(self, x, row, screen, now):
        key = x["id"]
        was = self.seen.get(key)
        raw_state = ((row or {}).get("status") or {}).get("state") if row else None
        state = raw_state.split(":", 1)[0] if isinstance(raw_state, str) else raw_state
        if not state and row:
            from . import policy        # here only: the record's own code needs none of the policy
            shell = policy.shell_state(row)
            # a shell reports no state: working while a command runs, done once it ended (until the next one), as the sentinel says it
            if shell == "idle" and was and was["state"] in ("working", "done"):
                shell = "done"
            state = shell or state
        present = None
        if x.get("when") == "text" and screen is not None:
            try:
                present = bool(re.search(x["text"], screen))
            except re.error:
                present = False
        self.seen[key] = {"gone": row is None, "state": state, "present": present}
        if was is None:
            return None
        if x.get("last") and now - x["last"] < x.get("cooldown", DEFAULT_COOLDOWN):
            return None
        w = x.get("when")
        if w == "gone":
            return "the tab went away" if row is None and not was["gone"] else None
        if row is None:
            return None
        if w == "text":
            return ("the text /%s/ appeared on the screen" % x["text"]) if present and was["present"] is False else None
        return ("the tab became %s (it was %s)" % (w, was["state"] or "unknown")) if state == w and was["state"] != w and not was["gone"] else None

    def on_event(self, x, ev_state, gone, now):
        """Evaluate a state/gone/stalled trigger from a `box.events` / `tab.events` transition (zero polling).

        Unlike `look()`, an explicit bus event represents a real transition that just occurred, so it can fire
        even if this trigger had no prior snapshot in `self.seen`.
        """
        key = x["id"]
        was = self.seen.get(key)
        state = ev_state.split(":", 1)[0] if isinstance(ev_state, str) else ev_state
        self.seen[key] = {"gone": bool(gone), "state": state, "present": (was or {}).get("present")}
        if x.get("last") and now - x["last"] < x.get("cooldown", DEFAULT_COOLDOWN):
            return None
        w = x.get("when")
        if w == "gone":
            return "the tab went away" if gone and (was is None or not was["gone"]) else None
        if gone:
            return None
        if w == "text":
            return None
        prev_state = (was or {}).get("state")
        if state == w and (was is None or (prev_state != w and not was["gone"])):
            return "the tab became %s (it was %s)" % (w, prev_state or "unknown")
        return None

    def forget(self, aid):
        self.seen.pop(aid, None)


class FollowWatch:
    """What the follow-ups know of their tabs (in the service's memory). An event of the tab is taken at once; a look every FOLLOW_CHECK
    seconds covers an event that never came (the turn ended before the follow-up was kept, the service was down). Both only say what the tab is
    now, so nothing here depends on having seen a change."""

    def __init__(self):
        self.seen = {}

    def entry(self, x):
        e = self.seen.get(x["id"])
        if e is None or e["sent"] != x.get("sent"):
            e = self.seen[x["id"]] = {"sent": x.get("sent"), "rest": None, "blocked": None, "told": False, "gone": False, "screen": None,
                                      "looked": float(x.get("sent") or 0) + FOLLOW_FIRST - FOLLOW_CHECK}
        return e

    def note(self, x, state, gone, now):
        e = self.entry(x)
        state = str(state or "").split(":", 1)[0]
        if gone:
            e["gone"] = True
        elif state == "working":
            e.update(rest=None, blocked=None, told=False)
        elif state == "blocked":
            e.update(rest=None, blocked=e["blocked"] or now)
        elif state in ("done", "idle", "error"):
            e.update(rest=e["rest"] or now, blocked=None, told=False)

    def wants_look(self, x, now):
        return now - self.entry(x)["looked"] >= FOLLOW_CHECK

    def look(self, x, row, screen, now):
        """`row`: the tab's row, None when it is gone. `screen()` reads its text: asked only for an agent that reports no state, which is at rest
        when two looks in a row show the same screen."""
        from . import policy
        e = self.entry(x)
        e["looked"] = now
        if row is None:
            return self.note(x, None, True, now)
        state = ((row.get("status") or {}).get("state")) or policy.shell_state(row)
        if not state:
            text = screen()
            if text is not None:
                state = "idle" if text == e["screen"] else "working"
                e["screen"] = text
        return self.note(x, state, False, now)

    def ready(self, x, now):
        """Why the follow-up runs now, or None."""
        e = self.entry(x)
        if x.get("fired") or (x.get("failed_runs") and now - (x.get("last") or 0) < FOLLOW_RETRY):
            return None
        if e["gone"]:
            return "the tab went away"
        if e["blocked"] is not None and not e["told"] and now - e["blocked"] >= FOLLOW_QUIET:
            return BLOCKED_REASON
        if e["rest"] is not None and now - e["rest"] >= FOLLOW_QUIET:
            return "the tab came to rest"
        return None

    def ran(self, x, reason):
        if reason == BLOCKED_REASON:
            self.entry(x)["told"] = True

    def forget(self, aid):
        self.seen.pop(aid, None)


BLOCKED_REASON = "the tab waits on a dialog: say what it asks (the answer is the user's); you run again when it is done"


def ordinal(n):
    return "th" if 10 <= n % 100 <= 20 else {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")


def frame(x, reason, now, lang=None):
    """The text of the goal an automation starts. With the box language `lang` (language.resolve), an automation whose `about` was written
    in another one (or before the language was kept with it) asks the brain to word it again first (reword())."""
    hist = x.get("history") or []
    prev = (", previous: " + outcome(hist[-1]).replace("[", "(").replace("]", ")")) if hist else ""     # the reference point of "nothing new"
    n, c = x.get("runs", 0) + 1, counted(x) + 1
    head = "[automation %s (%s, run %d%s, until %s%s)%s]" % (
        x["id"], how(x), n, ("" if not x.get("max_runs") else " of %d" % x["max_runs"] if n == c else
                             ", the %d%s of %d that count (a run the host or the brain failed is made again)" % (c, ordinal(c), x["max_runs"])),
        stamp(x.get("expires")), prev, (": " + reason) if reason else "")
    out = head + "\n" + x["prompt"]
    if lang and x.get("about") and x.get("about_lang") != lang:
        from .language import LOCALES
        out += ("\n[the line the user reads for this %s was written %s: \"%s\" (name: \"%s\"). First call %s action=reword "
                "id=%s with about (and name) in %s, same meaning, even if they already read in %s, then do the goal; this is not news and "
                "does not make the run loud.]" % (x.get("kind", "schedule"), "before the box language was kept" if not x.get("about_lang") else
                                    "in " + LOCALES.get(x["about_lang"], x["about_lang"]), x["about"], name_of(x),
                                    x.get("kind", "schedule"), x["id"], LOCALES.get(lang, lang), LOCALES.get(lang, lang)))
    return out


# why_code(why) -> the reason an automation ended, paused or was skipped, as a code the Studio and the app word in their own language
# (the `why` text stays English, for the brain and the CLI): the reasons are the ones end(), set_state() and the service write
WHY_CODES = (
    (r"expired$", "expired"),
    (r"done: it ran once$", "ran_once"),
    (r"done: \d+ runs?$", "max_runs"),
    (r"no next time$", "no_next"),
    (r"its time has passed$", "time_passed"),
    (r"missed: ", "missed"),
    (r"cancelled by the user$", "cancelled_user"),
    (r"cancelled by the sysop\b", "cancelled_sysop"),
    (r"cancelled by the phone$", "cancelled_phone"),
    (r"cancelled by ", "cancelled"),
    (r"brain: not logged in$", "brain_login"),
    (r"brain: out of quota$", "brain_quota"),
    (r"the brain works again$", "brain_back"),
    (r"its last goal still runs$", "still_running"),
    (r"the queue is full$", "queue_full"),
)


def why_code(why):
    s = str(why or "").strip()
    for pat, code in WHY_CODES:
        if re.match(pat, s):
            return code
    return ""


def event_fields(x):
    """What an automation's system event carries beside its English text: its name and cadence as data, for the page to word."""
    return {"name": name_of(x), "of": x.get("kind") or "schedule", "every": float(x.get("every") or 0), "cron": x.get("cron") or "",
            "at": float(x.get("at") or 0), "runs": int(x.get("runs") or 0), "max_runs": int(x.get("max_runs") or 0),
            # the runs the user got and the ones that failed (record_run): an end says "6 runs · 2 failed" with them
            "ok_runs": int(x["ok_runs"]) if "ok_runs" in x else int(x.get("runs") or 0), "failed_runs": int(x.get("failed_runs") or 0), "counted": counted(x),
            "expires": float(x.get("expires") or 0), "when": x.get("when") or "", "label": x.get("label") or x.get("tab") or "", "match": x.get("text") or "",
            "why_code": why_code(x.get("why"))}


def run_fields(x, reason, now):
    """What the goal of a run carries as data beside its text (the frame): the Studio, the app and the history read these, never the frame."""
    return {"automation_name": name_of(x), "automation_kind": x.get("kind") or "schedule", "run": x.get("runs", 0) + 1,
            "run_of": int(x.get("max_runs") or 0), "every": float(x.get("every") or 0), "cron": x.get("cron") or "",
            "at": float(x.get("at") or 0), "until": float(x.get("expires") or 0), "reason": str(reason or "")[:300],
            "late": str(reason or "").startswith("late:"),
            **({"follow": True} if x.get("follow") else {}), **({"interim": True} if reason == BLOCKED_REASON else {})}

