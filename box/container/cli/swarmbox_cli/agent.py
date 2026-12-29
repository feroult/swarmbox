"""swarmbox agent: which agents the box has, and their accounts (docs/agents.md). A secret is typed unseen or read from standard input, and is never shown."""
from .common import act, action, actions, core, facts, read, secret, show, table

ABOUT = "the agents of the box, and signing each one in"


def add(parser):
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.set_defaults(run=listed)
    sub = actions(parser)
    action(sub, "list", "the agents, and whether each is installed and signed in (the default)", listed)
    for name, about, run in (("login", "begin to sign one in: the address to open, and its code", login), ("code", "the code the page of the account gave", code),
                             ("cancel", "give a sign-in up", cancel), ("logout", "forget its account", logout), ("key", "sign it in with a key of the API", key)):
        p = action(sub, name, about, run)
        p.add_argument("agent", metavar="AGENT")
    p.add_argument("--variable", metavar="NAME", help="the variable of the agent that takes the key")
    p = action(sub, "endpoint", "use a server of the person's own, which speaks as OpenAI", endpoint)
    p.add_argument("agent", metavar="AGENT")
    p.add_argument("url", metavar="URL")
    p.add_argument("model", metavar="MODEL")
    p.add_argument("--key", action="store_true", help="it asks for a key: typed unseen, or from standard input")


def listed(args):
    agents = core(args, "GET", "")["agents"]
    logins = {a["id"]: a for a in read(args, "logins")["agents"]}
    if args.json:
        return show(args, [dict(a, login=logins.get(a["id"])) for a in agents], "")
    show(args, None, table([[a["id"], a["name"], "installed" if a["installed"] else "not installed", "+".join(a["views"]), said(logins.get(a["id"]) or {})] for a in agents]))


def said(a):
    return "signed in" + (" as %s" % a["account"] if a.get("account") else "") if a.get("connected") else "signing in" if a.get("pending") else ""


def gives(args, o):
    a = next((x for x in o["agents"] if x["id"] == args.agent), {})
    show(args, a, facts(a))


def login(args):
    gives(args, act(args, "logins", "start", args.agent, timeout=60))


def code(args):
    gives(args, act(args, "logins", "code", args.agent, code=secret("the code"), timeout=60))


def cancel(args):
    gives(args, act(args, "logins", "cancel", args.agent))


def logout(args):
    gives(args, act(args, "logins", "disconnect", args.agent))


def key(args):
    gives(args, act(args, "logins", "api_key", args.agent, key=secret("the key"), variable=args.variable))


def endpoint(args):
    gives(args, act(args, "logins", "endpoint", args.agent, url=args.url, model=args.model, key=secret("the key") if args.key else None))
