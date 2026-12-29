"""What every group of the command shares: the options, how a failure is said, the exit codes, times and the APIs of the box.

Exit codes: 0 done, 1 refused, 2 the command line is wrong, 3 the box does not run (said by the host), 4 the part of the box that would answer does not run,
5 it is not known whether it was done.
"""
import argparse
import datetime
import json
import re
import time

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


def act(args, group, name, target=None, /, *, timeout=None, **given):
    """An action of a group of the core: what it gives. What was not given is not sent."""
    given = {k: v for k, v in given.items() if v is not None}
    return core(args, "POST", "/%s/actions" % group, {"action": name, "target": target, "args": given}, timeout)["result"]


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
