"""swarmbox setting (docs/configuration.md): what the box can be told. The ones only the host changes are changed there: `swarmbox config`."""
import json

from .common import Failure, act, action, actions, read, show, table

ABOUT = "what the box can be told, and changing it"


def add(parser):
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.set_defaults(run=listed)
    sub = actions(parser)
    action(sub, "list", "all of them (the default)", listed)
    action(sub, "get", "one of them", get).add_argument("name", metavar="NAME")
    p = action(sub, "set", "change one", change)
    p.add_argument("name", metavar="NAME")
    p.add_argument("value", metavar="VALUE")
    action(sub, "unset", "give one back to what the host or the box says", change).add_argument("name", metavar="NAME")


def every(args):
    o = read(args, "settings")
    return o, {s["id"]: s for s in o["items"]}


def one(args, all_):
    return all_.get(args.name) or next((s for k, s in all_.items() if k.lower() == args.name.lower()), None) or fail(args.name)


def fail(name):
    raise Failure("unknown_setting", "no setting %s: swarmbox setting list" % name)


def listed(args):
    o, all_ = every(args)
    show(args, o["items"], table([[k, json.dumps(s["value"]) if not isinstance(s["value"], str) else s["value"], s["from"]] for k, s in all_.items()]))


def get(args):
    s = one(args, every(args)[1])
    show(args, s, s["value"] if isinstance(s["value"], str) else json.dumps(s["value"]))


def change(args):
    o, all_ = every(args)
    s = one(args, all_)
    value = None
    if args.action == "set":
        value = args.value
        if s["type"] == "toggle":
            value = {"on": True, "true": True, "1": True, "yes": True, "off": False, "false": False, "0": False, "no": False}.get(value.lower(), value)
        elif s["type"] == "number":
            try:
                value = json.loads(value)
            except ValueError:
                pass
    r = act(args, "settings", "set", revision=o["revision"], values={s["id"]: value}, timeout=120)
    for f in r["failed"]:
        raise Failure("not_started_again", "%s is changed, but %s: %s" % (s["id"], f["what"], f["message"]))
    show(args, r, "changed" + (": it is being brought (%s)" % ", ".join(j["id"] for j in r["jobs"]) if r["jobs"] else ""))
