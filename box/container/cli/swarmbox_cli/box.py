"""swarmbox box (docs/warden.md): the box itself, restarted or changed from inside it by the machine that runs it. On that machine: `swarmbox restart`, `reset`, `update`."""
from .common import action, actions, facts, job, act, read, show, sure, work

ABOUT = "the box itself: its version, restart it, reset it, update it"


def add(parser):
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.set_defaults(run=shown)
    sub = actions(parser)
    action(sub, "show", "what it runs, and what is pending (the default)", shown)
    action(sub, "about", "its version, and what is not well in it", about)
    action(sub, "key", "the public key it uses with git: a repository that has it as a deploy key can be used from here", key)
    action(sub, "check", "whether a newer version is out", check)
    for name, text in (("restart", "stop it and start it again"), ("reset", "make it again with the settings of now; the files of the person stay"), ("update", "go to the newest version"),
                       ("release", "go back to the published version"), ("rebuild", "build it from a checkout of SwarmBox in it")):
        p = work(sub, name, text, does)
        p.add_argument("--yes", action="store_true", help="do not ask: the agents at work are cut, and come back")
    p.add_argument("--from", dest="source", metavar="FOLDER")
    p.add_argument("--no-cache", action="store_true")


def shown(args):
    o = read(args, "box", fresh=1)
    show(args, o, facts(o))


def about(args):
    o = read(args, "box/about")
    show(args, o, facts({k: v for k, v in o.items() if k != "public_key"}))


def key(args):
    o = {"public_key": read(args, "box/about")["public_key"]}
    show(args, o, o["public_key"] or "there is none")


def check(args):
    o = act(args, "box", "check", timeout=90)
    show(args, o, "%s is out: swarmbox box update" % o["latest"] if o.get("newer") else "this is the newest version" if o.get("latest") else o.get("error") or "it is not known")


def does(args):
    sure(args, "%s the box: the agents at work are cut, and come back" % args.action)
    given = {"from": args.source, "no_cache": args.no_cache} if args.action == "rebuild" else {}
    return job(args, "box", args.action, **given)
