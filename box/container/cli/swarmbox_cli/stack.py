"""swarmbox stack (docs/stacks.md): the programs a project brings with it, the same on every machine. The programs of the whole box are in `swarmbox package`."""
import os

from .common import Failure, action, actions, facts, job, path, read, show, table, work

ABOUT = "the programs a project brings with it"


def add(parser):
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.set_defaults(run=listed)
    sub = actions(parser)
    action(sub, "list", "the projects of the box that have some (the default)", listed)
    folder(action(sub, "info", "what one declares, and whether it is trusted and built", info))
    p = work(sub, "init", "give a project its own programs", init)
    p.add_argument("recipe", nargs="?", metavar="RECIPE", help="one of `swarmbox stack recipes` (empty)")
    p.add_argument("--in", dest="folder", metavar="FOLDER", help="the project (this folder)")
    action(sub, "recipes", "what a project can begin from", recipes)
    for name, about in (("add", "add programs of nixpkgs to it"), ("remove", "take programs out of it")):
        p = work(sub, name, about, packages)
        p.add_argument("packages", nargs="+", metavar="PACKAGE")
        p.add_argument("--no-build", action="store_true", help="only write it down")
        p.add_argument("--in", dest="folder", metavar="FOLDER")
    for name, about in (("trust", "let it load: that runs the project's code"), ("untrust", "do not let it load"), ("build", "build it now"), ("upgrade", "bring the file that loads it to this version")):
        folder(work(sub, name, about, one))
    work(sub, "setup", "install Nix in the box", whole)
    work(sub, "gc", "free the space of what no project uses", whole)
    action(sub, "check", "whether everything it needs is well", check)


def folder(p):
    p.add_argument("folder", nargs="?", metavar="FOLDER", help="the project (this folder)")


def project(args):
    """The nearest folder with an environment, as a shell in it would load."""
    at = path(args, args.folder)
    p = at
    while not os.path.exists(os.path.join(p, ".envrc")):
        if p == os.path.dirname(p):
            raise Failure("unknown_project", "no project has programs of its own in %s: swarmbox stack init" % at)
        p = os.path.dirname(p)
    return p


def listed(args):
    o = read(args, "stacks")
    show(args, o, table([["trusted" if p.get("trusted") else "not trusted", "built" if p.get("built") else "not built", p["path"]] for p in o.get("projects", [])]) or "none")


def info(args):
    o = read(args, "stacks/info", folder=project(args))
    show(args, o, facts(o))


def recipes(args):
    r = read(args, "stacks/recipes")["recipes"]
    show(args, r, table([[x["name"], x["about"]] for x in r]))


def init(args):
    return job(args, "stacks", "init", path(args, args.folder), recipe=args.recipe)


def packages(args):
    return job(args, "stacks", args.action + "_packages", project(args), packages=args.packages, build=not args.no_build)


def one(args):
    return job(args, "stacks", args.action, project(args))


def whole(args):
    return job(args, "stacks", args.action)


def check(args):
    o = read(args, "stacks/check")
    show(args, o, table([[c["status"], c["check"], c["detail"] + ("  fix: %s" % c["fix"] if c.get("fix") and c["status"] == "fail" else "")] for c in o.get("checks", [])]))
    return 0 if o.get("ok") else 1
