"""swarmbox status: the box in one look: the folders with work in them and who works in each; with --system, how the box is."""
from .common import facts, read, show

ABOUT = "the box in one look: the folders, and who works in each"


def add(parser):
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.add_argument("--system", action="store_true", help="not who works: how the box is")
    parser.set_defaults(run=shown)


def shown(args):
    if args.system:
        o = read(args, "overview/system")
        return show(args, o, facts({k: v for k, v in o.items() if k != "schema"}))
    o = read(args, "overview")
    lines = []
    for f in o["folders"]:
        if not f["agents"] and not f.get("pending_worktrees"):
            continue
        lines.append("%s  %s" % (f["name"], f.get("branch") or ""))
        lines += ["  %s  %s  %s" % (a.get("tab") or "", a.get("status") or a.get("state") or "", a.get("name") or a.get("title") or a.get("agent") or "") for a in f["agents"]]
        lines += ["  -   nobody is in it  %s" % w["branch"] for w in f.get("pending_worktrees") or []]
    show(args, o, "\n".join(lines) or "nobody is at work")
