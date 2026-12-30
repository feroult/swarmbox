"""swarmbox t3 (docs/t3.md): T3 Code, another client of the box."""
import sys

from swarmbox_cli.common import act, action, actions, before_the_person, read, show

ABOUT = "T3 Code, another window on the agents: whether it is up, and opening it"
SAYS = {"up": "T3 Code is up", "starting": "T3 Code is starting: it needs one agent of the box installed, and some seconds",
        "absent": "T3 Code is not installed: swarmbox addon install t3 (about 150 MB to download, 520 MB on disk)"}

ABSENT = {"addon": "t3", "state": "absent", "installed": False, "version": None, "urls": None}


def add(parser):
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.set_defaults(run=status)
    sub = actions(parser)
    action(sub, "status", "whether it is up, and the address to open it at (the default)", status)
    action(sub, "open", "open it in the browser of the person", opened)
    action(sub, "pair", "a link that opens it in one browser or phone that does not reach it by its address, for 15 minutes: it is a password", pair)
    action(sub, "restart", "start it again; the agents go on working", lambda args: said(args, act(args, "pages", "restart", "t3")))


def addresses(urls):
    return urls["public"] + urls["local"] if urls else []


def said(args, o):
    show(args, o, o["message"])


def at_home(urls):
    if not urls["public"]:
        sys.stderr.write("swarmbox: only on the computer of the box: `swarmbox remote setup`, on the host, gives it a public address\n")


def status(args):
    s = next((p for p in read(args, "pages")["pages"] if p["addon"] == "t3"), ABSENT)
    urls = addresses(s["urls"])
    show(args, s, "\n".join([SAYS[s["state"]] + (" (%s)" % s["version"] if s["state"] == "up" and s["version"] else "")] + urls[:1]))
    if s["installed"] and not urls:
        sys.stderr.write("swarmbox: it has no address: `swarmbox t3 open` gives it one\n")
    elif urls:
        at_home(s["urls"])


def opened(args):
    urls = act(args, "pages", "share", "t3")["urls"]
    url = addresses(urls)[0]
    before_the_person(url, args.env)
    show(args, {"url": url, "urls": urls}, url)
    at_home(urls)


def pair(args):
    p = act(args, "pages", "pair", "t3")
    show(args, p, p["link"])
    sys.stderr.write("For one device, until %d minutes from now. It is a password: do not share it. After that the address is %s\n" % (p["minutes"], p["url"]))
