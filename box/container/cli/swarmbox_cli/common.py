"""What every group of the command shares: the options, how a failure is said, the exit codes, times and the APIs of the box.

Exit codes: 0 done, 1 refused, 2 the command line is wrong, 3 the box does not run (said by the host), 4 the part of the box that would answer does not run,
5 it is not known whether it was done.
"""
import argparse
import datetime
import json
import os
import re
import sys
import time
import urllib.parse

import swarmbox_core

EXITS = {"unavailable": 4, "outcome_unknown": 5, "timeout": 5}
UNITS = {"": 1, "s": 1, "m": 60, "h": 3600, "d": 86400}


class Shown(Exception):
    """The help was printed."""


class Failure(Exception):
    def __init__(self, code, message, exit=None, where=None):
        super().__init__(message)
        self.code, self.message, self.where = code, message, where
        self.exit = EXITS.get(code, 1) if exit is None else exit


class Usage(Failure):
    def __init__(self, message, where=None):
        super().__init__("usage", message, 2, where)


class Parser(argparse.ArgumentParser):
    def __init__(self, **kw):
        super().__init__(allow_abbrev=False, **kw)

    def error(self, message):
        raise Usage(message, self.prog)

    def exit(self, status=0, message=None):
        raise Shown()


def actions(parser):
    return parser.add_subparsers(metavar="ACTION", dest="action")


def action(sub, name, about, run, **kw):
    p = sub.add_parser(name, help=about, description=about, **kw)
    p.add_argument("--json", action="store_true", help="print JSON")
    p.set_defaults(run=run)
    return p


def core(args, method, where, body=None, timeout=None):
    """Asks the core; its refusal is the command's, in its own words."""
    try:
        return swarmbox_core.Core(args.env).call(method, where, body, timeout)
    except swarmbox_core.CoreError as e:
        raise Failure(e.code, e.message)


def bots(args, method, where, body=None, timeout=None):
    """Asks the bots service, as `core` asks the core."""
    try:
        return swarmbox_core.Core(args.env, part="bots").call(method, where, body, timeout)
    except swarmbox_core.CoreError as e:
        raise Failure(e.code, e.message)


def query(where, **given):
    given = {k: v for k, v in given.items() if v is not None}
    return where + ("?" + urllib.parse.urlencode(given) if given else "")


def read(args, where, timeout=120, **given):
    """How a group is, or one of its views."""
    return core(args, "GET", query("/" + where, **given), timeout=timeout)["state"]


def act(args, group, name, target=None, /, *, timeout=None, **given):
    """An action of a group of the core: what it gives. What was not given is not sent."""
    given = {k: v for k, v in given.items() if v is not None}
    return core(args, "POST", "/%s/actions" % group, {"action": name, "target": target, "args": given}, timeout)["result"]


def job(args, group, name, target=None, /, **given):
    """An action that takes its time: what it says goes to standard error as it comes, and its end is the command's. It goes on when the command is cut."""
    given = {k: v for k, v in given.items() if v is not None}
    o = core(args, "POST", "/%s/actions" % group, {"action": name, "target": target, "args": given}, 120)
    if not o["job"]:
        show(args, o["result"], (o["result"] or {}).get("message") or "done")
        return None
    if args.no_wait:
        show(args, o["job"], o["job"]["id"])
        return None
    return finish(args, o["job"])


def finish(args, j):
    said, away = "", 0
    while j["state"] == "running":
        if j["progress"] and j["progress"] != said:
            said = j["progress"]
            sys.stderr.write(said + "\n")
            sys.stderr.flush()
        time.sleep(0.3)
        try:
            j = core(args, "GET", "/jobs/" + j["id"])
            away = 0
        except Failure as e:
            away += 1
            if e.code != "unavailable" or away > 400:        # the box or its core may start again under it
                raise
    if j["state"] == "failed":
        raise Failure(j["problem"]["code"], j["problem"]["message"])
    if j["state"] == "stopped":
        raise Failure("stopped", "it was stopped")
    show(args, j, j["message"] or "done")
    return None


def work(sub, name, about, run, **kw):
    """An action that may become a job."""
    p = action(sub, name, about, run, **kw)
    p.add_argument("--no-wait", action="store_true", help="only begin it, and print the name of its job (`swarmbox job`)")
    return p


def table(rows):
    """Lines with their columns one under the other; the last one as long as it is."""
    rows = [["" if c is None else str(c) for c in r] for r in rows]
    widths = [max(len(r[i]) for r in rows) for i in range(len(rows[0]) - 1)] if rows else []
    return "\n".join("  ".join([c.ljust(w) for c, w in zip(r, widths)] + r[-1:]).rstrip() for r in rows)


def path(args, given):
    """A path as it is typed, as the box says it."""
    return os.path.realpath(os.path.join(os.getcwd(), os.path.expanduser(given or ".")))


def typed(words):
    """The text of an argument; - reads it from standard input."""
    text = " ".join(words)
    return sys.stdin.read().rstrip("\n") if text == "-" else text


def secret(what):
    """A secret, never on the command line: typed unseen, or from standard input."""
    if sys.stdin.isatty():
        import getpass
        return getpass.getpass("%s: " % what).strip()
    return sys.stdin.readline().strip()


def sure(args, what):
    """Asks a person before what cannot be taken back; a program says --yes."""
    if args.yes:
        return
    if not sys.stdin.isatty():
        raise Usage("%s: say --yes" % what)
    sys.stderr.write("%s? [y/N] " % what)
    sys.stderr.flush()
    if sys.stdin.readline().strip().lower() not in ("y", "yes", "s", "sim"):
        raise Failure("not_confirmed", "nothing was done")


def session_of(args, ref):
    """A session by its id, its address on the screen (t3, c3), its number or its title. Nothing given: the one this command runs in."""
    ref = ref or args.env.get("HC_TERMINAL_ID")
    if not ref:
        raise Usage("say which session: swarmbox session list shows them")
    everyone = swarmbox_core.Core(args.env)
    try:
        sessions = everyone.sessions()
    except swarmbox_core.CoreError as e:
        raise Failure(e.code, e.message)
    hit = [s for s in sessions if s["id"] == ref]
    if not hit and re.fullmatch(r"[a-z]?\d+", ref):
        rows = read(args, "screens")["screens"]
        hit = [s for r in rows if ref in (r["tab"], str(r.get("index"))) for s in sessions if s["id"] == r.get("session")]
    hit = hit or [s for s in sessions if s["title"].lower() == ref.lower()] or [s for s in sessions if s["title"].lower().startswith(ref.lower())]
    if len(hit) == 1:
        return hit[0]
    if hit:
        raise Failure("ambiguous", "%d sessions have that name: %s" % (len(hit), ", ".join(s["id"] for s in hit)))
    raise Failure("not_found", "no session %s" % ref)


def show(args, value, text):
    """`value` as JSON, or `text`."""
    args.out.write((json.dumps(value) if args.json else text) + "\n")


# ---- times

def seconds(text):
    """90s, 30m, 2h or 1d."""
    m = re.fullmatch(r"(\d{1,9})([smhd]?)", text.strip().lower())
    if not m or not int(m.group(1)):
        raise argparse.ArgumentTypeError("a duration is a number with s, m, h or d (90s, 30m, 2h, 1d): not %r" % text)
    return int(m.group(1)) * UNITS[m.group(2)]


def moment(text):
    """HH:MM (the next such time here) or ISO 8601 (here when it gives no offset), as the contract writes a time."""
    m = re.fullmatch(r"([01]?\d|2[0-3]):([0-5]\d)", text.strip())
    try:
        if m:
            now = datetime.datetime.now()
            at = now.replace(hour=int(m.group(1)), minute=int(m.group(2)), second=0, microsecond=0)
            at = at if at > now else at + datetime.timedelta(days=1)
        else:
            at = datetime.datetime.fromisoformat(text.strip().replace("Z", "+00:00"))
        return at.astimezone(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.000Z")
    except (ValueError, OverflowError):
        raise argparse.ArgumentTypeError("a time is HH:MM or ISO 8601 (2026-12-10T09:00, 2026-12-10T12:00:00Z): not %r" % text)


def epoch(t):
    return datetime.datetime.fromisoformat(t.replace("Z", "+00:00")).timestamp()


def here(t):
    """A time of the contract, for a person."""
    at = datetime.datetime.fromtimestamp(epoch(t))
    return at.strftime("%H:%M:%S" if at.date() == datetime.date.today() else "%Y-%m-%d %H:%M")


def ago(t):
    s = int(max(0, time.time() - epoch(t)))
    return "%ds" % s if s < 120 else "%dm" % (s // 60) if s < 7200 else "%dh" % (s // 3600)


def facts(o, names=None):
    """What an answer says, one line for each thing it says plainly."""
    rows = []
    for k in names or o:
        v = o.get(k)
        if v is None or v == "" or v == [] or v == {}:
            continue
        if isinstance(v, bool):
            v = "yes" if v else "no"
        elif isinstance(v, list):
            v = ", ".join(str(x) for x in v if not isinstance(x, (dict, list))) or "%d" % len(v)
        elif isinstance(v, dict):
            v = ", ".join("%s: %s" % (a, b) for a, b in v.items() if not isinstance(b, (dict, list)) and b not in (None, ""))
        rows.append([k.replace("_", " "), v])
    return table(rows)


def size(n):
    for unit in ("B", "KB", "MB", "GB"):
        if n < 1024:
            return "%d %s" % (n, unit) if unit == "B" else "%.1f %s" % (n, unit)
        n /= 1024.0
    return "%.1f TB" % n


def before_the_person(url, env):
    """Opens an address in the Web Studio that is open; with none, nothing happens: who calls prints the address too."""
    own = env.get("SWARMBOX_BIN_DIR") or "/usr/local/lib/swarmbox/bin"
    try:
        subprocess.run([os.path.join(own, "swarmbox-open"), url], check=False, timeout=10, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                       env=dict(env, PATH=os.pathsep.join(p for p in (env.get("PATH") or os.defpath, own) if p)))
    except (OSError, subprocess.SubprocessError):
        pass


def program(name, argv, env):
    """One of the box's own programs in the place of this one: only for `open` and `doctor`, and for the group an addon brings for itself."""
    own = env.get("SWARMBOX_BIN_DIR") or "/usr/local/lib/swarmbox/bin"
    where = os.path.join(own, name)
    try:
        # it calls others of the box, which no terminal has on its PATH
        os.execve(where, [where] + argv, dict(env, PATH=os.pathsep.join(p for p in (env.get("PATH") or os.defpath, own) if p)))
    except OSError as e:
        raise Failure("unavailable", "%s cannot run: %s" % (name, e.strerror))
