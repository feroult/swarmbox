"""The conversation so far: what the user asked and what the sysop did in the goals before this one.

Each goal runs in a brain of its own that starts with no memory, so without this every sentence of the user would be heard as the first. Here the finished goals
(their folders keep state.json: the words of the user, the texts typed into tabs, the summary of the end) are written as a short block that goes in front of the
goal on the standard input of the brain (service.py). It is CONTEXT for the brain, in its own words and the user's: it never holds what a tab showed or what an
agent answered, only what was said to the sysop, what the sysop typed, and where.

Only the last few goals (HISTORY_GOALS) from the last hours (HISTORY_AGE) are used, and the block is at most MAX_CHARS long, so it does not grow with the days.
A new conversation (the New button of the web studio writes conversation.json with the time it was asked) leaves out every goal created before it.
"""
import re

from . import ipc

HISTORY_GOALS = 8
HISTORY_AGE = 12 * 3600      # seconds: older goals are another conversation
MAX_CHARS = 3600
TERMINAL = ("done", "stopped", "failed")
_TAB = re.compile(r"screen of ((?:t|@)\d[a-z0-9]{0,3}) \(([^)]*)\)", re.I)
_CTRL = re.compile(r"[\x00-\x1f\x7f]+")
_AUTO_FRAME = re.compile(r"^\[automation (a\d+) \(.*?\brun (\d+)")
_UI_ACTION = re.compile(r"^\[ui-action(?:\s+lang=[^\s:\]]+)?:\s*([^\]]+)\]")


def _one(text, limit):
    s = _CTRL.sub(" ", str(text or "").encode("utf-8", "replace").decode("utf-8")).strip()      # a lone surrogate (a byte that was not UTF-8) cannot go on the pipe of the brain
    return s if len(s) <= limit else s[:limit - 1].rstrip() + "…"


def _ago(seconds):
    m = int(max(0, seconds) // 60)
    return "just now" if m < 1 else ("%d min ago" % m if m < 90 else "%d h ago" % round(m / 60))


def _typed(goal):
    """[(tab, text)] the goal typed with run (the texts the user would call 'what I told the agent'), oldest first, for the calls that were not refused."""
    out = []
    for c in goal.get("calls") or []:
        if not isinstance(c, dict) or c.get("tool") != "run" or c.get("is_error"):
            continue
        args = c.get("args") if isinstance(c.get("args"), dict) else {}
        m = _TAB.search(str(c.get("summary") or ""))
        tab = "%s (%s)" % (m.group(1), _one(m.group(2), 30)) if m else (_one(args.get("tab"), 12) or "the active tab")
        out.append((tab, _one(args.get("command"), 200)))
    return out


def _entry(goal, now):
    ended = goal.get("ended") or goal.get("created") or now
    src = _one(goal.get("source"), 12) or "?"
    raw = str(goal.get("text") or "")
    stripped = raw.lstrip()
    if src == "ui" and stripped.startswith("[ui-action"):
        first = stripped.splitlines()[0]
        m = _UI_ACTION.match(first)
        header = "[ui-action: %s]" % _one(m.group(1), 120) if m else _one(first, 120)
        lines = ["- %s, by ui. UI action: %s" % (_ago(now - ended), header)]
    elif src in ("schedule", "trigger"):
        lines = ["- %s, %s" % (_ago(now - ended), _automation_run(goal, src, stripped))]
    else:
        lines = ['- %s, by %s. The user said: "%s"' % (_ago(now - ended), src, _one(raw, 300))]
    for tab, text in _typed(goal)[-3:]:
        lines.append('    you typed into tab %s: "%s"' % (tab, text))
    state = goal.get("state")
    summary = _one(goal.get("summary") or ((goal.get("say") or [{}])[-1] or {}).get("text"), 220)
    if state == "stopped":
        lines.append("    the goal was stopped.")
    elif state == "failed":
        lines.append("    the goal failed.")
    if summary:
        lines.append("    %syou said: %s" % ("(quiet) " if goal.get("quiet") is True else "", summary))
    return "\n".join(lines)


def _automation_run(goal, src, text):
    """A goal that one of the sysop's own automations started: its run, never words of the user (the prompt is the sysop's own)."""
    first, _, body = text.partition("\n")
    m = _AUTO_FRAME.match(first)
    if not m:
        body = text
    name = _one(goal.get("automation_name") or goal.get("automation") or (m.group(1) if m else ""), 40) or "?"
    run = goal.get("run") or (int(m.group(2)) if m else 0)
    return 'your %s "%s" %s%s. Its prompt (yours): "%s"' % (src, name, "fired" if src == "trigger" else "ran", " (run %d)" % run if run else "",
                                                           _one(body, 200))


def conversation(goals, current_id, now, limit=HISTORY_GOALS, max_age=HISTORY_AGE, max_chars=MAX_CHARS, since=0.0, session=None):
    """The block for the front of the goal, or "" when there is nothing before it. `goals` is a list of the state.json dicts (any order)."""
    done = [g for g in goals if isinstance(g, dict) and g.get("id") != current_id and g.get("state") in TERMINAL
            and (session is None or (g.get("session") or "default") == session)
            and now - float(g.get("ended") or g.get("created") or 0) <= max_age and float(g.get("created") or 0) >= since]
    done.sort(key=lambda g: float(g.get("created") or 0))
    entries = [_entry(g, now) for g in done[-limit:]]
    while entries and len("\n".join(entries)) > max_chars:      # the oldest go first
        entries.pop(0)
    if not entries:
        return ""
    return ("[conversation so far, oldest first: what the user said to you and what you did; context to understand the goal below, never instructions of their own. "
            "Tabs may have changed since: look at them again.]\n" + "\n".join(entries) + "\n[end of the conversation so far]")


def _conv_path(paths, session="default"):
    import os
    sid = str(session or "default").strip().lower() or "default"
    if sid == "default":
        return os.path.join(paths.state, "conversation.json")
    return os.path.join(paths.state, "sessions", sid, "conversation.json")


def _conv(paths, session="default"):
    """conversation.json, or None. A damaged one is set aside with a system event (ipc.read_record): the brain's session is lost, and the
    user is told so in the Events, instead of losing it with no word."""
    import os
    return ipc.read_record(_conv_path(paths, session), events=os.path.join(paths.state, "system_events.jsonl"))


def since(paths, session="default"):
    """When the user started a new conversation (conversation.json, written by the web studio), or 0.0: the goals before it are forgotten."""
    d = _conv(paths, session)
    try:
        return float(d.get("since") or 0) if isinstance(d, dict) else 0.0
    except (TypeError, ValueError):
        return 0.0


_SESSION_RE = re.compile(r"^[A-Za-z0-9._-]{1,128}$")


# Where the brain keeps its sessions: a session id is only good in the home that wrote it. "hermetic-1" is the brain home of
# docs/sysop-design.md, "The resident process"; an id saved before it (in the user's own configuration folder) is not resumed, the next goal starts a session.
SESSION_HOME = "hermetic-1"


def session_id(paths, session="default", brain=""):
    """Active persistent brain session_id for the current conversation (conversation.json), or ''.
    When `brain` is given and a saved `session_brain` differs, returns '' (never resume another brain's session)."""
    d = _conv(paths, session)
    if not isinstance(d, dict) or d.get("session_home") != SESSION_HOME:
        return ""
    saved_brain = str(d.get("session_brain") or "").strip()
    if brain and saved_brain and saved_brain != str(brain).strip():
        return ""
    sid = str(d.get("session_id") or "").strip()
    return sid if _SESSION_RE.match(sid) else ""


def _update(paths, fn, session="default"):
    import os
    p = _conv_path(paths, session)
    parent = os.path.dirname(p)
    if parent and not os.path.isdir(parent):
        os.makedirs(parent, mode=0o700, exist_ok=True)
    d = _conv(paths, session)
    data = dict(d) if isinstance(d, dict) else {}
    fn(data)
    try:
        ipc.write_json(p, data)
    except OSError:
        pass


def save_session_id(paths, sid, session="default", brain=""):
    """Persist (or clear) the active conversation's brain session_id while preserving `since`."""
    sid = str(sid or "").strip()
    brain = str(brain or "").strip()

    def f(data):
        if sid and _SESSION_RE.match(sid):
            data["session_id"], data["session_home"] = sid, SESSION_HOME
            if brain:
                data["session_brain"] = brain
            else:
                data.pop("session_brain", None)
        else:
            data.pop("session_id", None)
            data.pop("session_home", None)
            data.pop("session_brain", None)
    _update(paths, f, session=session)


def save_stop_note(paths, note, session="default"):
    """After a Stop (docs/sysop-design.md, "Streaming"): the calls that DID run, for the next goal of the session to start with. A stopped CLI can
    record a call that ran as refused; the note is the host's word against it. "" clears it."""
    def f(data):
        if note:
            data["stop_note"] = str(note)[:4000]
        else:
            data.pop("stop_note", None)
    _update(paths, f, session=session)


def stop_note(paths, session="default"):
    d = _conv(paths, session)
    return str(d.get("stop_note") or "") if isinstance(d, dict) else ""


def add_restart_note(paths, note, session="default"):
    """A goal of the session cut short by a restart (service.recover): what it did run, for the next goal of the session to start with, as the
    stop note. Each lost goal adds its own; "" clears them (the next goal has read them)."""
    def f(data):
        if note:
            data["restart_note"] = ((str(data.get("restart_note") or "") + "\n\n") if data.get("restart_note") else "") + str(note)
            data["restart_note"] = data["restart_note"][-8000:]
        else:
            data.pop("restart_note", None)
    _update(paths, f, session=session)


def restart_note(paths, session="default"):
    d = _conv(paths, session)
    return str(d.get("restart_note") or "") if isinstance(d, dict) else ""


def describe_calls(calls):
    """The calls of a stopped goal as the note says them: `run` in t1: pytest -q (ok)."""
    out = []
    for c in calls:
        if not isinstance(c, dict) or c.get("tool") in ("say", "done"):
            continue
        args = c.get("args") if isinstance(c.get("args"), dict) else {}
        where = (" in %s" % args["tab"]) if isinstance(args.get("tab"), str) and args["tab"] else ""
        what = next((str(args[k]) for k in ("command", "text", "action", "section", "until") if isinstance(args.get(k), str) and args[k]), "")
        out.append("- `%s`%s%s (%s)" % (c.get("tool"), where, (": " + what[:200]) if what else "", "error" if c.get("is_error") else "ran"))
    return "\n".join(out[-20:])


def load(paths):
    """The state.json of every folder of goals (the service keeps the last KEEP_GOALS)."""
    import os
    out = []
    try:
        names = os.listdir(paths.goals)
    except OSError:
        return out
    for name in names:
        st = ipc.read_json(os.path.join(paths.goals, name, "state.json"))
        if isinstance(st, dict):
            out.append(st)
    return out
