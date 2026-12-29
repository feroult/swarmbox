"""swarmbox container (docs/containers.md): the containers that run inside the box."""
from .common import act, action, actions, facts, job, read, show, size, table, work

ABOUT = "the containers inside the box: what they take, and freeing it"


def add(parser):
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.set_defaults(run=listed)
    sub = actions(parser)
    action(sub, "list", "the containers, the images and the volumes (the default)", listed)
    work(sub, "prune", "free space", prune).add_argument("what", choices=("stopped", "dangling", "unused", "volumes", "all"))
    p = work(sub, "remove", "remove some by name", remove)
    p.add_argument("kind", choices=("container", "image", "volume"))
    p.add_argument("names", nargs="+", metavar="NAME")
    action(sub, "service", "whether the service for `podman -c BOX` on the host always runs", service).add_argument("mode", nargs="?", choices=("on-demand", "always"))


def listed(args):
    o = read(args, "containers")
    rows = [[kind[:-1], x.get("name") or "-", size(x.get("size") or 0), str(x.get("state") or ("in use" if x.get("in_use") or x.get("containers") else ""))] for kind in ("containers", "images", "volumes") for x in o.get(kind) or [] if isinstance(x, dict)]
    show(args, o, table(rows) or ("none" if o.get("available") else "this box runs no containers"))


def prune(args):
    return job(args, "containers", "prune", args.what)


def remove(args):
    return job(args, "containers", "remove", args.kind, names=args.names)


def service(args):
    o = act(args, "containers", "service", args.mode)["api"] if args.mode else read(args, "containers").get("api") or {}
    show(args, o, facts(o))
