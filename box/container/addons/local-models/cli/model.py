"""swarmbox model (docs/local-models.md): the language models that run in the box."""
from swarmbox_cli.common import Failure, Usage, act, action, actions, facts, job, read, show, size, table, work

ABOUT = "the language models that run in the box"
CHOICES = ("device", "context", "idle", "vision")


def add(parser):
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.set_defaults(run=listed)
    sub = actions(parser)
    action(sub, "list", "those the box knows, and the one in use (the default)", listed)
    action(sub, "show", "what is loaded, and how", shown)
    action(sub, "search", "look for one in Hugging Face", search).add_argument("words", nargs="+", metavar="WORD")
    action(sub, "files", "the models of one repository there, and how each fits here", files).add_argument("repository", metavar="OWNER/NAME")
    p = work(sub, "add", "add a .gguf file of Hugging Face, and download it", new)
    p.add_argument("file", metavar="ADDRESS")
    p.add_argument("--name", metavar="NAME")
    for name, about in (("fetch", "download one"), ("remove", "remove one from the disk"), ("tune", "measure how it runs fastest here")):
        work(sub, name, about, does).add_argument("model", metavar="MODEL")
    p = action(sub, "use", "choose the one the box runs, and how; `host` gives a choice back to the host", use)
    p.add_argument("model", nargs="?", metavar="MODEL")
    for k in CHOICES:
        p.add_argument("--" + k, metavar="VALUE")
    action(sub, "unload", "free its memory", unload)
    p = action(sub, "set", "how one is loaded: context=8192 kv=auto ...", parameters)
    p.add_argument("model", metavar="MODEL")
    p.add_argument("values", nargs="*", metavar="NAME=VALUE", help="nothing: all of them as they were")
    action(sub, "headroom", "the memory of the GPU that is left free", headroom).add_argument("mb", metavar="MB", help="auto: the box chooses")
    p = work(sub, "engine", "bring the program that runs them to its newest version, or back", engine)
    p.add_argument("what", choices=("update", "reset"))
    p.add_argument("engine", nargs="?", metavar="ENGINE", choices=("llamacpp", "basalt"))
    p.add_argument("--version", metavar="TAG")


def now(args):
    o = read(args, "models")
    if not o["available"]:
        raise Failure("models_not_installed", "swarmbox addon install local-models")
    return o


def listed(args):
    o = now(args)
    show(args, o["models"], table([["*" if m["name"] == o.get("model") else " ", m["name"], size(m.get("size") or 0), "here" if m.get("installed") else "", m.get("description") or ""] for m in o["models"]]) or "none")


def shown(args):
    o = now(args)
    show(args, o, facts({k: v for k, v in o.items() if k != "models"}))


def search(args):
    o = read(args, "models/search", q=" ".join(args.words))
    show(args, o, table([[r.get("id") or r.get("repo") or "", str(r.get("downloads") or "")] for r in o.get("results") or []]) or "nothing found")


def files(args):
    o = read(args, "models/files", repository=args.repository)
    show(args, o, table([[f.get("name") or f.get("file") or "", size(f.get("size") or 0), str(f.get("fit") or "")] for f in o.get("files") or []]) or "none")


def new(args):
    return job(args, "models", "add", args.file, name=args.name)


def does(args):
    return job(args, "models", args.action, args.model)


def use(args):
    given = {k: getattr(args, k) for k in ("model",) + CHOICES if getattr(args, k)}
    if not given:
        raise Usage("nothing to change")
    o = act(args, "models", "use", timeout=120, **given)
    show(args, o, "the box runs %s" % o.get("model"))


def unload(args):
    show(args, act(args, "models", "unload", timeout=60), "done")


def parameters(args):
    try:
        given = dict(v.split("=", 1) for v in args.values)
    except ValueError:
        raise Usage("a value is NAME=VALUE")
    o = act(args, "models", "parameters" if given else "parameters_reset", args.model, **given)
    show(args, o, facts(o or {}) or "done")


def headroom(args):
    if args.mb != "auto" and not args.mb.isdigit():
        raise Usage("a number of MB, or auto")
    show(args, act(args, "models", "headroom", **({} if args.mb == "auto" else {"mb": int(args.mb)})), "done")


def engine(args):
    return job(args, "models", "engine_" + args.what, args.engine, version=args.version)
