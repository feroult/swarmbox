"""swarmbox t3 (docs/t3.md): T3 Code, another client of the box."""
import sys
import time

from swarmbox_cli.common import Failure, act, action, actions, before_the_person, read, show

ABOUT = "T3 Code, another window on the agents: whether it is up, and opening it"
SAYS = {"up": "T3 Code is up", "starting": "T3 Code is starting: it needs one agent of the box installed, and some seconds",
        "absent": "T3 Code is not installed: swarmbox addon install t3 (about 150 MB to download, 520 MB on disk)"}

ABSENT = {"addon": "t3", "state": "absent", "installed": False, "version": None, "urls": None}
CONNECTS = {"off": "T3 Connect is off", "preparing": "T3 Connect: getting its tunnel ready", "signing_in": "T3 Connect waits for you", "starting": "T3 Connect: making the link",
            "on": "T3 Connect is on: the T3 app of your account reaches this box", "unreachable": "T3 Connect is on, and other machines do not reach this box now"}
UNDER_WAY = ("preparing", "signing_in", "starting")


def add(parser):
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.set_defaults(run=status)
    sub = actions(parser)
    action(sub, "status", "whether it is up, and the address to open it at (the default)", status)
    action(sub, "open", "open it in the browser of the person", opened)
    action(sub, "pair", "a link that opens it in one browser or phone that does not reach it by its address, for 15 minutes: it is a password", pair)
    p = action(sub, "connect", "reach it from the T3 app of another machine, by T3 Connect: T3's own tunnel, with your T3 account, not the login of this box", connect)
    how = p.add_mutually_exclusive_group()
    how.add_argument("--status", action="store_true", help="only how it is")
    how.add_argument("--off", action="store_true", help="turn it off, or give up a sign-in; T3 takes the box out of your account")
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


def connect(args):
    """Waits for the person, as T3's own command does. A cut leaves the sign-in under way: the same command goes on with it."""
    if args.status:
        c = read(args, "pages/connect", addon="t3")
    else:
        c = act(args, "pages", "disconnect" if args.off else "connect", "t3")
    said = None
    while not (args.status or args.off or args.json) and c["state"] in UNDER_WAY:
        if c["state"] != said:
            said = c["state"]
            sys.stderr.write(CONNECTS[said] + "\n")
            if c["sign_in"]:
                sys.stderr.write("Open this in any browser, signed in to your T3 account, and check that the code is the same:\n  %s\n  %s\n" % (c["sign_in"]["url"], c["sign_in"]["code"]))
            sys.stderr.flush()
        time.sleep(2)
        c = read(args, "pages/connect", addon="t3")
    if said and c["state"] == "off":
        raise Failure("not_connected", "T3 Connect stays off: %s" % (c["message"] or "it was given up"))
    lines = [CONNECTS[c["state"]] + (" (%s)" % c["account"] if c["account"] else ""), c["message"]]
    if c["sign_in"]:
        lines += [c["sign_in"]["url"], c["sign_in"]["code"]]
    show(args, c, "\n".join(x for x in lines if x))
