"""swarmbox event: what happens in the box, as every client is told (docs/core.md, "Events")."""
import json

from .common import action, actions, core, here, query

ABOUT = "what happens in the box, one line each"


def add(parser):
    sub = actions(parser)
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.set_defaults(run=listed, after=None, limit=50, type=None)
    for name, about, run in (("list", "the last ones (the default)", listed), ("follow", "each one as it happens, until it is stopped", follow)):
        p = action(sub, name, about, run)
        p.add_argument("--after", metavar="CURSOR", help="those after this one: to miss none between two looks, give the cursor of the last")
        p.add_argument("--type", metavar="TYPE", help="only these: session.turn_ended, or session for all of the sessions")
        if run is listed:
            p.add_argument("--limit", type=int, default=50, metavar="N")


def say(args, events):
    for e in events:
        if args.type and e["type"] != args.type and not e["type"].startswith(args.type + "."):
            continue
        s = e["data"].get("session") or {}
        about = s.get("title") or " ".join(str(e["data"].get(k)) for k in ("kind", "target", "group", "branch", "outcome", "reason") if e["data"].get(k))
        args.out.write((json.dumps(e) if args.json else "%s  %-22s %s" % (here(e["at"]), e["type"], about)) + "\n")
    args.out.flush()


def head(args):
    return core(args, "GET", "/sessions")["cursor"]


def listed(args):
    after = args.after
    if not after:
        journal, n = head(args).split(":")
        after = "%s:%d" % (journal, max(0, int(n) - args.limit))
    o = core(args, "GET", query("/events", after=after, limit=args.limit))
    if o["reset"] and not args.after:
        o = core(args, "GET", query("/events", after=core(args, "GET", "")["journal"]["oldest"], limit=args.limit))
    say(args, o["events"])


def follow(args):
    after = args.after or head(args)
    try:
        while True:
            o = core(args, "GET", query("/events", after=after, limit=1000, wait_s=50), timeout=90)
            after = o["cursor"]
            say(args, o["events"])
    except KeyboardInterrupt:
        return 0
