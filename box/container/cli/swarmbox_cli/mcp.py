"""swarmbox mcp (docs/mcp.md): the MCP servers every agent of the box gets. A secret is typed unseen or read from standard input, never written on the line."""
import json
import sys
import urllib.parse

from .common import Usage, act, action, actions, read, secret, show, table

ABOUT = "the MCP servers the agents get"


def add(parser):
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.set_defaults(run=listed)
    sub = actions(parser)
    action(sub, "list", "all of them, and what each still needs (the default)", listed)
    p = named(sub, "add", "add one: a program of the box (--command) or a server (--url)", new)
    p.add_argument("--command", metavar="PROGRAM")
    p.add_argument("--arg", action="append", default=[], metavar="ARGUMENT")
    p.add_argument("--env", dest="variables", action="append", default=[], metavar="NAME=VALUE", help="${secret:NAME} stands for a secret")
    p.add_argument("--lazy", action="store_true", help="it starts at the first use")
    p.add_argument("--url", metavar="URL")
    p.add_argument("--transport", choices=("http", "sse"))
    p.add_argument("--header", action="append", default=[], metavar="NAME=VALUE")
    p.add_argument("--bearer", metavar="SECRET", help="signs in with this secret")
    p.add_argument("--oauth", action="store_true", help="signs in with an account: `swarmbox mcp login`")
    p.add_argument("--agents", metavar="A,B", help="only for these agents")
    p.add_argument("--description", metavar="TEXT")
    p.add_argument("--secret", action="append", default=[], metavar="NAME", help="asks for its value")
    p.add_argument("--replace", action="store_true")
    p.add_argument("--spec", action="store_true", help="all of it as JSON on standard input: {config, secrets, replace}")
    named(sub, "edit", "change one: {config, secrets} as JSON on standard input, null takes a field out", edit)
    for name, about in (("enable", "give it to the agents"), ("disable", "keep it, and give it to nobody"), ("remove", "remove one"), ("test", "start it as an agent would, and list what it can do"),
                        ("logout", "forget its account")):
        named(sub, name, about, does)
    p = named(sub, "secret", "set one of its secrets", put)
    p.add_argument("key", metavar="SECRET")
    p.add_argument("--unset", action="store_true")
    named(sub, "login", "sign in to it: open the address, then give the one the browser ended at", login)
    p = action(sub, "probe", "whether the box reaches a server, and how it signs in there", probe)
    p.add_argument("url", metavar="URL")
    action(sub, "search", "look in the public registry", search).add_argument("words", nargs="+", metavar="WORD")


def named(sub, name, about, run):
    p = action(sub, name, about, run)
    p.add_argument("server", metavar="SERVER")
    return p


def pairs(given, what):
    for g in given:
        if "=" not in g:
            raise Usage("%s is NAME=VALUE: not %s" % (what, g))
    return dict(g.split("=", 1) for g in given) or None


def listed(args):
    o = read(args, "mcp")
    show(args, o, table([[s["name"], s.get("state") or "", s.get("transport") or "", s.get("description") or ""] for s in o["servers"]]) or "none")


def said(args, o):
    s = o.get("server") or {}
    show(args, o, "%s: %s" % (args.server, s.get("state") or "done"))


def spec():
    try:
        o = json.load(sys.stdin)
        if isinstance(o, dict):
            return o
    except ValueError:
        pass
    raise Usage("standard input is not the JSON of a server")


def new(args):
    if args.spec:
        given = spec()
    else:
        if bool(args.command) == bool(args.url):
            raise Usage("give --command or --url")
        headers = pairs(args.header, "--header") or {}
        if args.bearer:
            headers["Authorization"] = "Bearer ${secret:%s}" % args.bearer
        config = {"command": args.command, "args": args.arg or None, "env": pairs(args.variables, "--env"), "lazy": args.lazy or None, "url": args.url, "transport": args.transport,
                  "headers": headers or None, "auth": {"type": "oauth"} if args.oauth else None, "agents": args.agents.split(",") if args.agents else None, "description": args.description}
        keys = list(dict.fromkeys(args.secret + ([args.bearer] if args.bearer else [])))
        given = {"config": {k: v for k, v in config.items() if v is not None}, "secrets": {k: secret(k) for k in keys} or None, "replace": args.replace or None}
    said(args, act(args, "mcp", "add", args.server, config=given.get("config"), secrets=given.get("secrets"), replace=given.get("replace"), timeout=90))


def edit(args):
    given = spec()
    said(args, act(args, "mcp", "edit", args.server, config=given.get("config"), secrets=given.get("secrets"), timeout=90))


def does(args):
    o = act(args, "mcp", args.action, args.server, timeout=120)
    if args.action != "test":
        return said(args, o)
    show(args, o, table([[t["name"], (t.get("description") or "").split("\n")[0][:100]] for t in o["tools"]]) if o.get("ok") else o.get("message") or "it did not answer")
    return 0 if o.get("ok") else 1


def put(args):
    core_value = None if args.unset else secret(args.key)
    # null takes it out: act() leaves out what is null, so it is said here
    from .common import core
    said(args, core(args, "POST", "/mcp/actions", {"action": "secret", "target": args.server, "args": {"key": args.key, "value": core_value}}, 90)["result"])


def login(args):
    """The browser of the person comes back to an address that nobody answers: what it says there is what finishes it."""
    back = "http://localhost:7681/mcp/callback"
    o = act(args, "mcp", "login", args.server, return_to=back, timeout=120)
    sys.stderr.write("open this, and sign in:\n%s\n" % o["url"])
    landed = secret("the address the browser ended at")
    q = {k: v[0] for k, v in urllib.parse.parse_qs(urllib.parse.urlsplit(landed).query).items()}
    said(args, act(args, "mcp", "login_finish", state=q.get("state"), code=q.get("code"), issuer=q.get("iss"), error=q.get("error"), error_description=q.get("error_description"), timeout=120))


def probe(args):
    o = read(args, "mcp/probe", url=args.url)
    show(args, o, o.get("message") or json.dumps(o))


def search(args):
    o = read(args, "mcp/registry", q=" ".join(args.words))
    show(args, o, table([[s.get("name", ""), s.get("description", "")] for s in o.get("servers") or o.get("results") or []]) or "nothing found")
