"""swarmbox power (docs/power.md): may the box sleep, what keeps it awake, and what it must wake for. The core decides; this asks it.

`state`, `prepare`, `abort` and `resumed` are for the machine that runs the box, and answer in the words of contracts/power-v1."""
import json
import os
import sys

from .common import Failure, Usage, act, action, actions, ago, core, here, moment, seconds, show

ABOUT = "may the box sleep, what keeps it awake, and what it must wake for"
MACHINE = ("state", "prepare", "abort", "resumed")


def add(parser):
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.set_defaults(run=shown)
    sub = actions(parser)
    action(sub, "show", "what keeps the box awake, what was asked of it, and when it must run again (the default)", shown)
    p = action(sub, "hold", "keep the box awake for a while", hold)
    p.add_argument("duration", type=seconds, metavar="DURATION", help="90s, 30m, 2h, 1d; at most 7d")
    p.add_argument("why", nargs="*", metavar="WHY")
    p = action(sub, "wake", "at a time, the box says TEXT to the agent of this session, waking up for it", wake)
    when = p.add_mutually_exclusive_group(required=True)
    when.add_argument("--in", dest="within", type=seconds, metavar="DURATION")
    when.add_argument("--at", type=moment, metavar="TIME", help="HH:MM or ISO 8601")
    session(p)
    p.add_argument("text", nargs="+", metavar="TEXT")
    p = action(sub, "wait", "the caller waits on something it polls (a CI run, a deploy): the box stays awake for it, then wakes now and then for the poll", wait)
    p.add_argument("--every", type=seconds, metavar="DURATION", help="how often it polls")
    p.add_argument("--max", type=seconds, metavar="DURATION", default=7200, help="for how long, at most 7d (2h)")
    p.add_argument("--pid", type=int, help="it ends with this process")
    session(p)
    p.add_argument("why", nargs="+", metavar="WHY")
    p = action(sub, "release", "end a hold, a wake or a wait, or all of them", release)
    which = p.add_mutually_exclusive_group(required=True)
    which.add_argument("id", nargs="?", metavar="ID")
    which.add_argument("--all", action="store_true")
    for name, about in (("state", "for the machine that runs the box: may it sleep now"), ("prepare", "for that machine: it is about to put the box to sleep")):
        p = action(sub, name, about, machine)
        p.add_argument("--mode", choices=("conservative", "balanced", "aggressive"), default="balanced")
        p.add_argument("--min-sleep", type=seconds, metavar="DURATION", help="the shortest sleep that is worth it, from 1m to 1d")
    action(sub, "abort", "for that machine: it did not put the box to sleep after all", machine)
    action(sub, "resumed", "for that machine: the box runs again", machine)
    action(sub, "log", "the last answers that machine got", log)
    p = action(sub, "hook", "for an agent's own hooks: its event, as JSON on standard input", hook)
    p.add_argument("agent", metavar="AGENT")


def session(p):
    p.add_argument("--session", metavar="SESSION", help="another session, by its id or its tab")


def mine(args):
    return args.session or args.env.get("HC_TERMINAL_ID") or None


def shown(args):
    s = core(args, "GET", "/power")["state"]
    lines = []
    if s["awake"]:
        lines.append("stays awake:")
        lines += ["  %-5s  %s%s" % (a["kind"], a["what"], ", until %s" % here(a["until"]) if a["until"] else "") for a in s["awake"]]
    else:
        lines.append("%s: quiet for %s" % ("may sleep" if s["may_sleep"] else "may sleep soon", ago(s["quiet_since"])))
    if s["asked"]:
        lines.append("asked of it:")
        for a in s["asked"]:
            when = "at %s" % here(a["at"]) if a["kind"] == "wake" else "until %s" % here(a["until"])
            lines.append("  %s  %s  %s  %s" % (a["id"], a["kind"], when, a["what"] + (": " + a["text"] if a["text"] else "")))
    if s["next_wake"]:
        lines.append("must run again at %s: %s" % (here(s["next_wake"]["at"]), s["next_wake"]["what"]))
    if s["last_sleep"]:
        lines.append("last slept from %s to %s" % (here(s["last_sleep"]["from"]), here(s["last_sleep"]["to"])))
    show(args, s, "\n".join(lines))


def hold(args):
    a = act(args, "power", "hold", for_s=args.duration, why=" ".join(args.why))
    show(args, a, "%s: awake until %s" % (a["id"], here(a["until"])))


def wake(args):
    who = mine(args)
    if not who:
        raise Usage("run it in the session it is for, or give --session", "swarmbox power wake")
    a = act(args, "power", "wake", at=args.at, in_s=args.within, session=who, text=" ".join(args.text))
    show(args, a, "%s: at %s the box says it to %s: %s" % (a["id"], here(a["at"]), "this session" if not args.session else args.session, a["text"]))


def wait(args):
    a = act(args, "power", "wait", for_s=args.max, every_s=args.every, pid=args.pid, session=mine(args), why=" ".join(args.why))
    show(args, a, "%s: waits until %s%s" % (a["id"], here(a["until"]), ", or until process %d ends" % args.pid if args.pid else ""))


def release(args):
    gone = act(args, "power", "release", None if args.all else args.id)["released"]
    show(args, gone, "released: %s" % (" ".join(gone) or "nothing"))


def machine(args):
    name = args.action
    if name == "state":
        query = "/power/host?mode=" + args.mode + ("&min_sleep_s=%d" % args.min_sleep if args.min_sleep else "")
        answer = core(args, "GET", query)["state"]
    else:
        given = {"mode": args.mode, "min_sleep_s": args.min_sleep} if name == "prepare" else {}
        answer = act(args, "power", name, timeout=120.0, **given)      # `prepare` writes the disks out
    args.out.write(json.dumps(answer) + "\n")


def machine_error(argv, failure):
    """A failure in the words of power-v1 (its schema `error`), for the actions of that machine. It names nothing of the box."""
    if not any(a in MACHINE for a in argv[:1]):
        return None
    if failure.exit == 2:
        return {"err": "usage", "msg": failure.message}
    return {"err": "internal", "msg": "the box could not answer (swarmbox power, in the box, says why)"}


def log(args):
    answers = core(args, "GET", "/power/log")["state"]["answers"]
    show(args, answers, "\n".join("%s  %-7s  %s" % (a["at"], a["call"], json.dumps(a["answer"])) for a in answers) or "that machine asked nothing yet")


# ---- the hooks of an agent

def ancestor(name, proc="/proc"):
    """The pid of the nearest ancestor with this name: the agent that runs the hook, through its shell."""
    pid = os.getppid()
    for _ in range(8):
        try:
            with open(os.path.join(proc, str(pid), "stat"), encoding="utf-8", errors="replace") as f:
                st = f.read()
        except OSError:
            return None
        if st[st.find("(") + 1:st.rfind(")")] == name:
            return pid
        pid = int(st.rpartition(")")[2].split()[1])
        if pid <= 1:
            return None
    return None


def said(event):
    """An event of the addon's adapter (agent/power.py) in the words of the core: times in ms."""
    ms = lambda s: None if s is None else int(s * 1000)     # noqa: E731
    out = {"own": str(event["session"])[:100]}
    if event.get("end"):
        out["end"] = True
    if event.get("monitor"):
        out["monitor"] = {"id": event["monitor"][0], "lasts_ms": ms(event["monitor"][1])}
    if event.get("cron"):
        out["cron"] = dict(event["cron"][1], id=event["cron"][0], next=ms(event["cron"][1].get("next")))
    if event.get("wakeup"):
        out["wakeup"] = ms(event["wakeup"])
    for k in ("uncron", "monitors", "crons"):
        if event.get(k) is not None:
            out[k] = event[k]
    return out


def hook(args):
    """A hook never fails its agent: what it could not tell goes to standard error."""
    try:
        import swarmbox_agents
        who = args.env.get("HC_TERMINAL_ID")
        agent = swarmbox_agents.get(args.agent, args.env)
        adapter = swarmbox_agents.hook(args.agent, "power", args.env) if agent else None
        payload = json.loads(sys.stdin.read() or "{}")
        event = adapter.event(payload) if who and adapter else None
        if event and event.get("session"):
            act(args, "power", "agent", who, timeout=8.0, pid=ancestor(agent.get("cmd") or args.agent), **said(event))
    except Exception as e:  # noqa: BLE001
        sys.stderr.write("swarmbox power hook: %s\n" % (e.message if isinstance(e, Failure) else "%s: %s" % (type(e).__name__, e)))
