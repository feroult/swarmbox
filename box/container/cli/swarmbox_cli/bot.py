"""swarmbox bot (docs/bots.md): the bots of the box, the Sysop first. What is said goes to the main bot when no other is named."""
import time

from .common import Failure, action, actions, ago, bots, secret, show, table, typed

ABOUT = "the bots: ask for something, allow it, stop it"


def add(parser):
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.set_defaults(run=listed)
    sub = actions(parser)
    action(sub, "list", "the bots of the box (the default)", listed)
    one(sub, "show", "its conversations, what runs, and what waits for a person", shown)
    p = one(sub, "ask", "ask it for something", ask)
    p.add_argument("text", nargs="+", metavar="TEXT", help="- reads it from standard input")
    p.add_argument("--thread", metavar="THREAD", help="in another conversation")
    p.add_argument("--wait", action="store_true", help="wait for its answer, and print it")
    for name, about in (("allow", "allow what it wants to do"), ("deny", "do not allow it")):
        one(sub, name, about, decide).add_argument("ask", nargs="?", metavar="ASK", help="when it waits for more than one")
    p = one(sub, "answer", "answer its question", answer)
    p.add_argument("text", nargs="+", metavar="TEXT")
    p = one(sub, "stop", "stop what it does", stop)
    p.add_argument("--thread", metavar="THREAD")
    p.add_argument("--all", action="store_true", help="and what waits in the queue")
    p = one(sub, "thread", "its conversations", thread)
    p.add_argument("what", nargs="?", choices=("list", "new", "clear", "archive", "unarchive", "rename"), default="list")
    p.add_argument("name", nargs="?", metavar="THREAD", help="its id or its name; for `new`, the name")
    p.add_argument("to", nargs="?", metavar="NAME", help="for `rename`")
    p.add_argument("--about", metavar="FOLDER", help="for `new`: the repository or folder it is about")
    p = one(sub, "routine", "what it does at a time, or when something happens", routine)
    p.add_argument("what", nargs="?", choices=("list", "pause", "resume", "cancel", "restore"), default="list")
    p.add_argument("name", nargs="?", metavar="ROUTINE")
    p = one(sub, "memory", "what it wrote down", memory)
    p.add_argument("what", nargs="?", choices=("list", "show", "remove"), default="list")
    p.add_argument("name", nargs="?", metavar="NOTE")
    p = one(sub, "login", "sign it in: begin, then give the code; or give it up, or forget the account", login)
    p.add_argument("what", nargs="?", choices=("start", "code", "cancel", "forget"), default="start")
    p = action(sub, "main", "who takes what is said when no conversation is open", main)
    p.add_argument("name", nargs="?", metavar="BOT", help="none: nobody")


def one(sub, name, about, run):
    p = action(sub, name, about, run)
    p.add_argument("--bot", metavar="BOT", help="not the main one")
    return p


def of(args):
    if args.bot:
        return args.bot
    name = bots(args, "GET", "")["main_bot"]
    if not name:
        raise Failure("no_main_bot", "no bot is the main one: say which with --bot, or choose it with swarmbox bot main")
    return name


def at(args):
    return "/bots/" + of(args)


def view(args):
    return bots(args, "GET", at(args))


def named(args, all_, name, key="name"):
    hit = [x for x in all_ if name in (x["id"], x.get(key))]
    if len(hit) != 1:
        raise Failure("not_found" if not hit else "ambiguous", "%s: %s" % (name, "nothing of that name" if not hit else "more than one"))
    return hit[0]


def thread_of(args, v, name=None):
    return named(args, v["threads"], name) if name else v["threads"][0]


def listed(args):
    o = bots(args, "GET", "")
    show(args, o["bots"], table([[b["id"], b["name"] + (" (main)" if b["main"] else ""), b["state"], (b["problem"] or {}).get("message") or b["about"]] for b in o["bots"]]) or "none")


def shown(args):
    v = view(args)
    turns = {t["id"]: t for t in v["turns"]}
    lines = ["%s: %s" % (v["bot"]["name"], v["bot"]["state"] + (", " + v["bot"]["problem"]["message"] if v["bot"]["problem"] else ""))]
    for t in v["threads"]:
        if t["archived"]:
            continue
        now = turns.get(t["turn_id"]) if t["state"] in ("working", "waiting") else None
        lines.append("%s  %s  %s" % (t["name"], t["state"], (now or {}).get("text") or t["preview"]))
        lines += ["  waits: %s  %s" % (a["id"], a["text"].split("\n")[0][:160]) for a in t["asks"]]
    show(args, v, "\n".join(lines))


def ask(args):
    v = view(args)
    t = thread_of(args, v, args.thread)
    o = bots(args, "POST", "%s/threads/%s/messages" % (at(args), t["id"]), {"text": typed(args.text), "spoken": False, "command": None})
    if not args.wait:
        return show(args, o, o["turn_id"])
    after = o["cursor"] or v["cursor"]
    while True:
        v = view(args)
        turn = next((x for x in v["turns"] if x["id"] == o["turn_id"]), None)
        waits = [a for x in v["threads"] for a in x["asks"] if a["turn_id"] == o["turn_id"]]
        if turn and turn["state"] in ("done", "stopped", "failed"):
            break
        if waits:
            show(args, turn, "it waits for you: %s\nswarmbox bot %s" % (waits[0]["text"], "allow, or deny" if waits[0]["kind"] == "approval" else "answer TEXT"))
            return 1
        page = bots(args, "GET", "/events?after=%s&limit=200&wait_s=20" % after, timeout=60)
        after = page["cursor"]
        if not page["events"]:
            time.sleep(0.2)
    if turn["state"] == "failed":
        raise Failure(turn["problem"]["code"], turn["problem"]["message"])
    show(args, turn, turn["reply"] or turn["state"])


def waiting(args, kind, name=None):
    asks = [a for t in view(args)["threads"] for a in t["asks"] if a["kind"] == kind and (not name or a["id"] == name)]
    if len(asks) != 1:
        raise Failure("nothing_asked" if not asks else "ambiguous", "it waits for nothing of the kind" if not asks else "it waits for %d things: %s" % (len(asks), ", ".join(a["id"] for a in asks)))
    return asks[0]


def decide(args):
    a = waiting(args, "approval", args.ask)
    o = bots(args, "POST", at(args) + "/answers", {"ask_id": a["id"], "decision": args.action})
    show(args, o, "%s: %s" % ("allowed" if args.action == "allow" else "denied", a["text"].split("\n")[0][:160]))


def answer(args):
    a = waiting(args, "question")
    show(args, bots(args, "POST", at(args) + "/answers", {"ask_id": a["id"], "text": typed(args.text)}), "answered")


def stop(args):
    t = thread_of(args, view(args), args.thread)
    o = bots(args, "POST", "%s/threads/%s/actions" % (at(args), t["id"]), {"action": "stop_all"} if args.all else {"action": "stop", "turn_id": None})
    show(args, o, "stopped")


def thread(args):
    v = view(args)
    if args.what == "list":
        return show(args, v["threads"], table([[t["id"], t["name"], "archived" if t["archived"] else t["state"], t["scope"] or "", t["preview"]] for t in v["threads"]]))
    if args.what == "new":
        o = bots(args, "POST", at(args) + "/threads", {"name": args.name or "New", "scope": args.about, "autonomy": None})
        return show(args, o, o["thread_id"])
    t = thread_of(args, v, args.name)
    where = "%s/threads/%s" % (at(args), t["id"])
    o = bots(args, "PATCH", where, {"name": args.to}) if args.what == "rename" else bots(args, "POST", where + "/actions", {"action": args.what})
    show(args, o, "done")


def routine(args):
    all_ = view(args)["blocks"].get("routines") or []
    if args.what == "list":
        return show(args, all_, table([[r["id"], r["state"], r["name"], r["how"]] for r in all_]) or "none")
    r = named(args, all_, args.name)
    show(args, bots(args, "POST", "%s/routines/%s" % (at(args), r["id"]), {"action": args.what}), "done")


def memory(args):
    if args.what == "list":
        notes = view(args)["blocks"].get("memory") or []
        return show(args, notes, table([[n["name"], ago(n["changed_at"]), n["preview"]] for n in notes]) or "nothing")
    where = "%s/memory/%s" % (at(args), args.name)
    if args.what == "show":
        n = bots(args, "GET", where)
        return show(args, n, n["text"])
    show(args, bots(args, "POST", where, {"action": "remove"}), "removed")


def login(args):
    body = {"action": args.what}
    if args.what == "code":
        body["code"] = secret("the code")
    o = bots(args, "POST", at(args) + "/login", body, timeout=60)
    now = view(args)["blocks"].get("login") or {}
    show(args, o, now.get("url") or now.get("state") or "done")


def main(args):
    if not args.name:
        return show(args, {"main_bot": bots(args, "GET", "")["main_bot"]}, bots(args, "GET", "")["main_bot"] or "none")
    show(args, bots(args, "PATCH", "", {"main_bot": None if args.name == "none" else args.name}), "done")
