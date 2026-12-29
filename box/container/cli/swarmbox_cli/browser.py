"""swarmbox browser (docs/browser.md): the browser the agents of the box use."""
from .common import Usage, act, action, actions, facts, read, show

ABOUT = "the browser the agents use"
FACTS = ("running", "mode", "profile", "idle_minutes", "connections", "remote")


def add(parser):
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.set_defaults(run=shown)
    sub = actions(parser)
    action(sub, "show", "whether it runs, and what is open in it (the default)", shown)
    action(sub, "start", "start it now; it starts by itself when an agent needs it", does)
    action(sub, "stop", "stop it", does)
    action(sub, "mode", "one browser for all the agents, or one for each", mode).add_argument("mode", choices=("shared", "isolated"))
    p = action(sub, "set", "when it stops by itself, and whether it keeps its logins", settings)
    p.add_argument("--idle-minutes", type=int, metavar="N", help="0: never")
    p.add_argument("--profile", choices=("fresh", "kept"))
    action(sub, "open", "open a page in it", opened).add_argument("url", metavar="URL")
    action(sub, "close", "close a page of it", closed).add_argument("tab", metavar="TAB")


def said(args, o):
    show(args, o, "\n".join([facts(o, FACTS)] + ["%s  %s  %s" % (t.get("id"), t.get("url"), t.get("title")) for t in o["tabs"]]))


def shown(args):
    said(args, read(args, "browser"))


def does(args):
    said(args, act(args, "browser", args.action, timeout=60))


def mode(args):
    said(args, act(args, "browser", "mode", args.mode, timeout=220))


def settings(args):
    if args.idle_minutes is None and args.profile is None:
        raise Usage("give --idle-minutes or --profile")
    said(args, act(args, "browser", "settings", idle_minutes=args.idle_minutes, profile=args.profile))


def opened(args):
    t = act(args, "browser", "open_tab", args.url, timeout=60)["tab"]
    show(args, t, t.get("id") or "opened")


def closed(args):
    act(args, "browser", "close_tab", args.tab)
    show(args, {}, "closed")
