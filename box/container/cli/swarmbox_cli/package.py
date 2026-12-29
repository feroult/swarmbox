"""swarmbox package (docs/stacks.md): programs of nixpkgs for the whole box. They stay after a reset, which `sudo apt install` does not."""
from .common import action, actions, job, read, show, table, work

ABOUT = "programs for the whole box, which stay after a reset"


def add(parser):
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.set_defaults(run=listed)
    sub = actions(parser)
    action(sub, "list", "those of the box, and what has a newer version (the default)", listed)
    action(sub, "search", "find one by the program it runs, its name or its text", search).add_argument("words", nargs="+", metavar="WORD")
    for name, about, n in (("add", "install some", "+"), ("remove", "remove some", "+"), ("update", "bring all, or some, to the newest version", "*")):
        work(sub, name, about, change).add_argument("packages", nargs=n, metavar="PACKAGE")
    work(sub, "refresh", "fetch the newest list of what there is", change).set_defaults(packages=[])


def listed(args):
    o = read(args, "packages")
    show(args, o, table([[p["attr"], p["version"], "newer: %s" % p["newer"] if p.get("newer") else ""] for p in o.get("packages", [])]) or "none")


def search(args):
    o = read(args, "packages/search", timeout=200, q=" ".join(args.words))
    show(args, o, table([[p["attr"], p["version"], p["description"]] for p in o.get("results", [])]) or "nothing found")


def change(args):
    return job(args, "packages", args.action, packages=args.packages)
