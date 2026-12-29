"""swarmbox preview (docs/previews.md): the servers of the box, reached through its web port by a name of their own."""
import subprocess
import sys
import urllib.parse

from .common import Failure, act, action, actions, core, show

ABOUT = "share a server of the box, and the address to give for it"


def add(parser):
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.set_defaults(run=shown)
    sub = actions(parser)
    action(sub, "list", "the shared ports, and the servers nobody shared yet (the default)", shown)
    p = action(sub, "share", "share a port: the server listens on 127.0.0.1:PORT in the box, and its addresses are printed, the one to give first", share)
    p.add_argument("port", metavar="PORT")
    p.add_argument("--name", help="also answer at NAME.DOMAIN: small letters, digits and -; the address stays when the server moves to another port")
    p.add_argument("--open", action="store_true", help="also open it in the browser of the person")
    p = action(sub, "url", "only the address to give for a shared port", url)
    p.add_argument("port", metavar="PORT")
    p = action(sub, "stop", "stop sharing: the server itself goes on", stop)
    which = p.add_mutually_exclusive_group(required=True)
    which.add_argument("ports", nargs="*", metavar="PORT", default=[])
    which.add_argument("--down", action="store_true", help="the ports nobody listens on anymore")
    which.add_argument("--all", action="store_true")
    p = action(sub, "domain", "the domains the previews answer at (`swarmbox remote setup`, on the host, sets one up)", domain)
    p.add_argument("change", nargs="?", choices=("add", "remove"))
    p.add_argument("name", nargs="?", metavar="DOMAIN")


def addresses(preview):
    return preview["urls"]["public"] + preview["urls"]["local"]


def shown(args):
    s = core(args, "GET", "/previews")["state"]
    lines = []
    for p in s["previews"]:
        what = "  ".join(addresses(p)) if p["shared"] else "not shared: %s" % (p["command"] or (p["repository"] or {}).get("name", ""))
        lines.append("%-6d %-9s  %-12s  %s" % (p["port"], p["status"], p["name"] or "", what))
    show(args, s, "\n".join(lines) or "nothing is shared: swarmbox preview share PORT")


def share(args):
    given = {} if args.name is None else {"name": args.name.strip().lower()}
    p = act(args, "previews", "share", args.port, **given)
    urls = addresses(p)
    show(args, p, "\n".join(urls))
    if not p["listening"]:
        sys.stderr.write("swarmbox: nobody listens on 127.0.0.1:%d yet: the address answers once the server is up\n" % p["port"])
    if not p["urls"]["public"]:
        sys.stderr.write("swarmbox: only at home: `swarmbox remote setup`, on the host, gives the previews a public address\n")
    if args.open:
        subprocess.run(["swarmbox-open", urls[0]], check=False, timeout=10, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def url(args):
    p = core(args, "GET", "/previews/address?port=" + urllib.parse.quote(args.port))["state"]
    show(args, p, addresses(p)[0])


def stop(args):
    if args.down or args.all:
        gone = act(args, "previews", "prune" if args.down else "stop")["stopped"]
    else:
        gone = [p for port in args.ports for p in act(args, "previews", "stop", port)["stopped"]]
    show(args, gone, "no longer shared: %s" % (" ".join(map(str, gone)) or "none"))
    missing = [p for p in args.ports if p not in map(str, gone)]
    if missing:
        raise Failure("not_shared", "not shared: %s" % " ".join(missing))


def domain(args):
    if not args.change:
        domains = core(args, "GET", "/previews")["state"]["domains"]
        text = "\n".join(d["name"] + ("  (from the host)" if d["from"] == "host" else "") for d in domains)
    else:
        domains = act(args, "previews", "domain_" + args.change, args.name)["domains"]
        text = "\n".join(domains)
    show(args, domains, text or "no public domain: the previews answer only at home")
