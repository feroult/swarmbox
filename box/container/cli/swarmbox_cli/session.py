"""swarmbox session: the agents and the shells of the box, in a terminal or in the Chat (docs/core.md). The same actions for both."""
import time

import swarmbox_core

from .common import Failure, Usage, act, action, actions, ago, core, path, query, read, session_of, show, table, typed

ABOUT = "the agents and the shells of the box: open, talk to, read, close"
WHO = "its id, its address (t3, c3), its number or its title; nothing: the one this command runs in"


def add(parser):
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.set_defaults(run=listed, all=False)
    sub = actions(parser)
    p = action(sub, "list", "all of them (the default)", listed)
    p.add_argument("--all", action="store_true", help="also those the bots keep to themselves")
    one(sub, "show", "how one is", shown)
    p = action(sub, "open", "a new one: an agent, or a shell without --agent", opened)
    p.add_argument("--agent", metavar="AGENT", help="one of `swarmbox agent list`; yolo: the one the box chooses")
    p.add_argument("--in", dest="folder", metavar="FOLDER", default=None, help="where it works (this folder)")
    p.add_argument("--title", metavar="TITLE")
    p.add_argument("--chat", action="store_true", help="in the Chat, not in a terminal")
    p.add_argument("--worktree", nargs="?", const="", metavar="BASE", help="in a new worktree of the repository, from BASE (its main branch)")
    p.add_argument("--resume", action="store_true", help="with the last conversation there (a terminal)")
    p.add_argument("--no-context", action="store_true", help="without what the box knows about the repository")
    p.add_argument("--not-kept", action="store_true", help="it ends with the box (a terminal)")
    p.add_argument("--mode", metavar="MODE")
    p.add_argument("--model", metavar="MODEL", help="in the Chat")
    p.add_argument("--message", metavar="TEXT", help="what it begins with; - reads it")
    p.add_argument("--front", action="store_true", help="also bring it to the front of the person's screen")
    p = one(sub, "send", "a message to its agent, or a command to its shell", send)
    p.add_argument("text", nargs="+", metavar="TEXT", help="- reads it from standard input")
    p.add_argument("--when", choices=("now", "idle", "if_idle"), default="now", help="also during a turn; after it (the Chat); or only when it is free")
    p.add_argument("--wait", action="store_true", help="wait for the end of its turn, and print its answer")
    p = one(sub, "answer", "answer what it asks (the Chat; in a terminal, `keys`)", answer)
    p.add_argument("text", nargs="+", metavar="TEXT", help="the number or the words of an option, or words of your own for a question")
    p = one(sub, "wait", "wait until it is free, asks something, failed or closed", wait)
    p.add_argument("--max", type=float, metavar="SECONDS", default=None)
    p = one(sub, "screen", "what is on it now, as text, the secrets removed", screen)
    p.add_argument("--lines", type=int, metavar="N")
    one(sub, "asked", "the last messages of the person in a chat", asked)
    p = one(sub, "history", "the conversation of a chat", history)
    p.add_argument("--before", metavar="ITEM")
    p = one(sub, "keys", "type as at the keyboard: {Enter} {Esc} {C-c} {Up} are keys, {{ and }} are braces", keys)
    p.add_argument("text", nargs="+", metavar="TEXT")
    one(sub, "front", "bring it to the front of the person's screen", front)
    p = one(sub, "rename", "give it a title", rename)
    p.add_argument("title", nargs="+", metavar="TITLE")
    p.add_argument("--by-program", action="store_true", help="a title found by a program does not take the place of a person's")
    p = one(sub, "set", "its mode, its model, its effort (the Chat), or whether it is there after the box stops", settings)
    for k in ("mode", "model", "effort"):
        p.add_argument("--" + k)
    p.add_argument("--kept", choices=("yes", "no"))
    for name, about in (("stop", "end its turn"), ("park", "settle it: its program ends, and it stays in the list"), ("resume", "a settled or interrupted one goes on"), ("close", "end it"),
                        ("to-chat", "go on in the Chat"), ("to-terminal", "go on in a terminal")):
        one(sub, name, about, does).set_defaults(does=name.replace("-", "_"))


def one(sub, name, about, run):
    p = action(sub, name, about, run)
    p.add_argument("session", metavar="SESSION", nargs=None if name in ("send", "answer", "keys", "rename") else "?", help=WHO + (" (. for this one)" if name in ("send", "answer", "keys", "rename") else ""))
    return p


def mine(args):
    return session_of(args, None if args.session == "." else args.session)


def row(s, tab):
    where = ("~/" if s["folder"]["root"] == "home" else "/") + s["folder"]["path"]
    return [tab or "-", s["state"] + (" (stuck)" if s["stuck_since"] else ""), s["agent"] or "shell", s["title"], where.rstrip("/") or "/", ago(s["changed_at"]), s["waits_for"] or ""]


def tabs(args):
    return {r.get("session"): r["tab"] for r in read(args, "screens")["screens"]}


def listed(args):
    try:
        sessions = [s for s in swarmbox_core.Core(args.env).sessions() if args.all or s["listed"]]
    except swarmbox_core.CoreError as e:
        raise Failure(e.code, e.message)
    if args.json:
        return show(args, sessions, "")
    at = tabs(args)
    show(args, sessions, table([row(s, at.get(s["id"])) for s in sessions]) or "none")


def shown(args):
    s = mine(args)
    show(args, s, table([[k, s[k] if not isinstance(s[k], dict) else ", ".join("%s: %s" % x for x in s[k].items())] for k in s if s[k] not in (None, "", False)]))


def opened(args):
    agent = args.agent
    if agent == "yolo":
        agent = default(args)
    text = typed([args.message]) if args.message else None
    message = {"text": text, "images": []} if text else None
    later = message if agent and not args.chat else None       # a terminal takes it once its agent can listen
    s = core(args, "POST", "/sessions", {
        "agent": None if agent in (None, "shell") else agent, "view": "chat" if args.chat else "terminal", "folder": swarmbox_core.place_of(path(args, args.folder), args.env.get("HOME") or "/"),
        "worktree": None if args.worktree is None else {"base": args.worktree or None}, "mode": args.mode, "model": args.model, "title": args.title, "resume": "last" if args.resume else None,
        "context": not args.no_context, "keep": not args.not_kept, "message": None if later else message}, 180)["session"]
    if args.front:
        act(args, "screens", "focus", s["id"])
    if later:
        s = until(args, s, 120)
        say(args, s, text, "now")
    show(args, s, "%s  %s" % (s["id"], tabs(args).get(s["id"]) or ""))


def default(args):
    """The agent the box chooses: the one of the setting, else the first that is installed."""
    chosen = next((i["value"] for i in read(args, "settings")["items"] if i["id"] == "AGENT"), None)
    agent = chosen or next((a["id"] for a in core(args, "GET", "")["agents"] if a["installed"]), None)
    if not agent:
        raise Failure("no_agent", "no agent is installed: swarmbox addon list")
    return agent


def say(args, s, text, when):
    return core(args, "POST", "/sessions/%s/messages" % s["id"], {"content": {"text": text, "images": []}, "when": when}, 180)


def until(args, s, most=None, after=None, turn=False):
    """The session once it is free, asks, failed or closed. `after`: a place in the journal since when its turn must have ended (`turn`)."""
    end = None if most is None else time.monotonic() + most
    if not after:
        after = core(args, "GET", "/sessions")["cursor"]
        s = core(args, "GET", "/sessions/" + s["id"])
    while turn or s["state"] in ("working", "starting"):
        left = 50 if end is None else end - time.monotonic()
        if left <= 0:
            raise Failure("timeout", "%s is still %s" % (s["title"], s["state"]))
        o = core(args, "GET", query("/events", after=after, limit=1000, wait_s=max(1, int(min(50, left)))), timeout=90)
        after = o["cursor"]
        for e in o["events"]:
            if e["session_id"] == s["id"] and "session" in e["data"]:
                s = e["data"]["session"]
                turn = turn and e["type"] not in ("session.turn_ended", "session.waiting", "session.closed")
        if o["reset"]:
            s, turn = core(args, "GET", "/sessions/" + s["id"]), False
    return s


def send(args):
    s, text = mine(args), typed(args.text)
    after = core(args, "GET", "/sessions")["cursor"]
    o = say(args, s, text, args.when)
    if not args.wait:
        return show(args, o, "sent")
    s = until(args, s, after=after, turn=True)
    show(args, s, s["waits_for"] and "it asks: %s" % s["waits_for"] or last(args, s) or s["state"])


def last(args, s):
    """The whole last answer of a chat; of a terminal, its beginning, which is what the box knows."""
    if s["view"] != "chat":
        return s["last_reply"]
    texts = [i["text"] for i in core(args, "GET", "/sessions/%s/conversation" % s["id"])["items"] if i["type"] == "text" and not i["parent"]]
    return texts[-1] if texts else s["last_reply"]


def answer(args):
    s, text = mine(args), typed(args.text)
    asks = core(args, "GET", "/sessions/%s/conversation" % s["id"])["asks"] if s["view"] == "chat" else []
    if not asks:
        raise Failure("nothing_asked", "it asks nothing here" if s["view"] == "chat" else "it is in a terminal: read it with `screen`, answer it with `keys`")
    ask = asks[0]

    def pick(options, word):
        return next((o for n, o in enumerate(options, 1) if word.strip().lower() in (str(n), o["id"].lower(), o["label"].lower())), None)
    body = {"ask_id": ask["id"], "option": None, "answers": None, "note": None}
    if ask["questions"]:
        lines = text.split("\n")
        if len(lines) < len(ask["questions"]):
            raise Usage("it asks %d things: one line for each" % len(ask["questions"]))
        body["answers"] = {}
        for q, line in zip(ask["questions"], lines):
            words = line.split(",") if q["many"] else [line]
            body["answers"][q["id"]] = [(pick(q["options"], w) or {}).get("id") or w.strip() for w in words]
    else:
        chosen = pick(ask["options"], text)
        if not chosen:
            raise Usage("one of: %s" % ", ".join("%d %s" % (n, o["label"]) for n, o in enumerate(ask["options"], 1)))
        body["option"] = chosen["id"]
    show(args, core(args, "POST", "/sessions/%s/answers" % s["id"], body)["session"], "answered")


def wait(args):
    s = until(args, mine(args), args.max)
    show(args, s, s["state"] + (": " + s["waits_for"] if s["waits_for"] else ""))


def screen(args):
    o = read(args, "screens/text", session=mine(args)["id"], lines=args.lines)
    show(args, o, o["text"])


def asked(args):
    o = read(args, "screens/asked", session=mine(args)["id"])["requests"]
    show(args, o, "\n\n".join(r["text"] for r in o))


def history(args):
    o = core(args, "GET", query("/sessions/%s/conversation" % mine(args)["id"], before=args.before))
    show(args, o, "\n\n".join("%s%s" % ("> " if i["type"] == "user" else "", i.get("text") or i.get("title") or i["type"]) for i in o["items"]))


def keys(args):
    act(args, "screens", "keys", mine(args)["id"], text=typed(args.text), timeout=120)
    show(args, {}, "typed")


def front(args):
    act(args, "screens", "focus", mine(args)["id"])
    show(args, {}, "done")


def rename(args):
    s = core(args, "PATCH", "/sessions/" + mine(args)["id"], {"title": typed(args.title), **({"title_by": "program"} if args.by_program else {})})["session"]
    show(args, s, s["title"])


def settings(args):
    given = {k: getattr(args, k) for k in ("mode", "model", "effort") if getattr(args, k)}
    if args.kept:
        given["kept"] = args.kept == "yes"
    if not given:
        raise Usage("nothing to change")
    show(args, core(args, "PATCH", "/sessions/" + mine(args)["id"], given)["session"], "done")


def does(args):
    s = core(args, "POST", "/sessions/%s/actions" % mine(args)["id"], {"action": args.does}, 60)["session"]
    show(args, s, s["state"])
