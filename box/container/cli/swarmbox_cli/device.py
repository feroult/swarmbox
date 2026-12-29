"""swarmbox device (docs/gateway.md): the telephones and tablets paired with the box, and what each one may do."""
import swarmbox_core

from .common import Failure, Usage, action, actions, ago, show, sure, table

ABOUT = "the telephones paired with the box, and what each may do"
MAY = {"see": "everything that can be read but files", "talk": "sessions, messages, answers to an agent, bots", "approve": "what a bot asks before it acts",
       "files": "what is in the files of the box", "terminals": "to type in a terminal", "manage": "the rest: worktrees, previews, addons, settings, power"}


def add(parser):
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.set_defaults(run=listed)
    sub = actions(parser)
    action(sub, "list", "the paired devices (the default)", listed)
    for name, about in (("allow", "let it do more"), ("deny", "let it do less")):
        p = one(sub, name, about, change)
        p.add_argument("permission", nargs="+", metavar="PERMISSION", help="; ".join("%s: %s" % m for m in MAY.items()))
    one(sub, "rename", "give it another name", rename).add_argument("name", metavar="NAME")
    one(sub, "try", "send it a notice now", lambda args: does(args, "try_notice", "sent"))
    one(sub, "revoke", "let it in no more", revoke).add_argument("--yes", action="store_true", help="without asking")


def one(sub, name, about, run):
    p = action(sub, name, about, run)
    p.add_argument("device", metavar="DEVICE", help="its id or its name")
    return p


def gateway(args, method, where, body=None):
    try:
        return swarmbox_core.Core(args.env, part="gateway").call(method, where, body)
    except swarmbox_core.CoreError as e:
        raise Failure(e.code, e.message)


def of(args):
    all_ = gateway(args, "GET", "/devices")["devices"]
    hit = [d for d in all_ if d["id"] == args.device] or [d for d in all_ if d["name"].lower() == args.device.lower()]
    if len(hit) != 1:
        raise Failure("ambiguous" if hit else "not_found", "%s: %s" % (args.device, "more than one, give its id" if hit else "no such device"))
    return hit[0]


def listed(args):
    o = gateway(args, "GET", "/devices")
    seen = lambda d: "online" if d["online"] else ago(d["seen_at"]) + " ago" if d["seen_at"] else "never"  # noqa: E731
    show(args, o["devices"], table([[d["id"], d["name"], d["platform"], seen(d), " ".join(d["permissions"]) or "nothing"] for d in o["devices"]]) or "none: a telephone pairs itself, from the app")


def change(args):
    d = of(args)
    wrong = [p for p in args.permission if p not in MAY]
    if wrong:
        raise Usage("no permission %s: they are %s" % (wrong[0], ", ".join(MAY)), "swarmbox device " + args.action)
    left = [p for p in MAY if (p in d["permissions"] or p in args.permission if args.action == "allow" else p in d["permissions"] and p not in args.permission)]
    o = gateway(args, "PATCH", "/devices/" + d["id"], {"permissions": left})
    show(args, o["device"], "%s: %s" % (d["name"], " ".join(left) or "nothing"))


def rename(args):
    show(args, gateway(args, "PATCH", "/devices/" + of(args)["id"], {"name": args.name})["device"], "done")


def does(args, what, said):
    show(args, gateway(args, "POST", "/devices/%s/actions" % of(args)["id"], {"action": what}), said)


def revoke(args):
    sure(args, "Let %s in no more" % of(args)["name"])
    does(args, "revoke", "revoked")
