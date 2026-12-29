"""swarmbox storage (docs/storage.md): how full the box is, and freeing space."""
from .common import action, actions, job, read, show, size, table, work

ABOUT = "how full the box is, and freeing space"


def add(parser):
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.set_defaults(run=shown)
    sub = actions(parser)
    action(sub, "show", "what takes the space, and what can be freed (the default)", shown)
    work(sub, "clean", "free one kind", clean).add_argument("what", choices=("containers", "nix", "worktrees", "caches", "agents", "safe"), help="safe: what nobody misses")


def shown(args):
    o = read(args, "storage")
    d = o["disk"]
    rows = [["disk", size(d["used"]), "of %s, %s free (%s)" % (size(d["total"]), size(d["free"]), d["level"])]]
    rows += [[k, size(b.get("size") or 0), "%s can be freed" % size(b["reclaimable"]) if b.get("reclaimable") else ""] for k, b in o["buckets"].items()]
    show(args, o, table(rows))


def clean(args):
    return job(args, "storage", "clean", args.what)
