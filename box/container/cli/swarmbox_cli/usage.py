"""swarmbox usage (docs/usage.md): the tokens the agents of the box spent, and what they would cost at the prices of the API."""
from .common import read, show, table

ABOUT = "the tokens the agents spent, and an estimate of their cost"


def add(parser):
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.add_argument("--since", metavar="WHEN", help="24h, 7d, 30d or a moment with its offset (2026-12-01T00:00:00Z); all of it when nothing is said")
    parser.add_argument("--by", choices=("worktree", "agent", "model", "session"), default="worktree", help="what a line is")
    parser.add_argument("--days", type=int, metavar="N", help="compared with N days before")
    parser.add_argument("--in", dest="folder", metavar="FOLDER", help="only this one")
    parser.set_defaults(run=shown)


def human(n):
    for unit in ("", "k", "M"):
        if n < 1000:
            return "%d%s" % (n, unit) if not unit else "%.1f%s" % (n, unit)
        n /= 1000.0
    return "%.1fG" % n


def line(name, r):
    t = r["tokens"]
    return [name, str(r["sessions"]), human(t["input"]), human(t["output"]), human(t["cache_read"]), human(t["cache_write"]), "$%.2f" % r["cost"] if r.get("cost") is not None else "-"]


def shown(args):
    o = read(args, "usage", since=args.since, by=args.by, days=args.days, folder=args.folder, timeout=300)
    if args.json:
        return show(args, o, "")
    head = [args.by.upper(), "SESSIONS", "INPUT", "OUTPUT", "CACHE READ", "CACHE WRITTEN", "COST"]
    show(args, o, table([head] + [line(" ".join(str(r[k]) for k in dict.fromkeys((args.by, "agent")) if r.get(k)), r) for r in o["rows"]] + [line("TOTAL", o["total"])])
         + "\nThe cost is an estimate at the vendors' list prices, not a bill.")
