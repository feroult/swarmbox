"""swarmbox addon (docs/addons.md): what the box can have besides, and writing one."""
from .common import act, action, actions, job, path, read, show, table, work

ABOUT = "what the box can have besides: the agents, voice, models"


def add(parser):
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.set_defaults(run=listed)
    sub = actions(parser)
    action(sub, "list", "all of them, installed or not (the default)", listed)
    for name, about in (("install", "install one"), ("update", "bring one to its newer version"), ("remove", "remove one from the box")):
        work(sub, name, about, does).add_argument("addon", metavar="ADDON")
    p = action(sub, "use", "go to another version that is installed", use)
    p.add_argument("addon", metavar="ADDON")
    p.add_argument("version", metavar="VERSION")
    p = action(sub, "check", "whether what is installed is whole; with a folder, whether the addons written there are right", check)
    p.add_argument("folder", nargs="?", metavar="FOLDER")
    work(sub, "repair", "install again what is not whole", repair)
    p = action(sub, "new", "the files of a new addon, to be written", new)
    p.add_argument("addon", metavar="NAME")
    p.add_argument("--in", dest="folder", metavar="FOLDER", help="not in the person's own addons: in this folder")


def listed(args):
    all_ = read(args, "addons")["addons"]
    show(args, all_, table([[a["name"], a["version"] or "-", "newer: %s" % a["image_version"] if a["update_available"] else (a["coming"] or {}).get("state", "") if isinstance(a["coming"], dict) else a["coming"] or "", a["description"]] for a in all_]))


def does(args):
    return job(args, "addons", args.action, args.addon)


def repair(args):
    return job(args, "addons", "repair")


def use(args):
    o = act(args, "addons", "use", args.addon, version=args.version, timeout=90)
    show(args, o, o["message"])


def check(args):
    o = read(args, "addons/check", folder=path(args, args.folder) if args.folder else None)
    show(args, o, o["text"])
    return 0 if o["ok"] else 1


def new(args):
    o = act(args, "addons", "create", args.addon, folder=path(args, args.folder) if args.folder else None)
    show(args, o, o["text"])
