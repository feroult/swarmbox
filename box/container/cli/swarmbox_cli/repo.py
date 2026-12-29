"""swarmbox repo (docs/worktrees.md): the main checkout of a repository: what it lacks, and bringing it up to date, checking and sending it."""
from .common import act, action, actions, facts, job, path, read, show, table, work

ABOUT = "the main checkout of a repository: status, pull, commit, check, push"


def add(parser):
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.set_defaults(run=status, repository=None)
    sub = actions(parser)
    one(sub, "status", "how it is (the default)", status)
    one(sub, "check", "who is at work where a new agent would start", check)
    one(sub, "pull", "bring in what the remote has", pull)
    one(sub, "commit", "ask its agent to commit", commit)
    p = one(sub, "merge-all", "merge every worktree that is ready", merge_all, work)
    for k in ("squash", "clean", "verify", "push"):
        p.add_argument("--" + k, action="store_true")
    one(sub, "verify", "check it, by its agent or by the command of the project", verify, work).add_argument("--push", action="store_true", help="and send it")
    one(sub, "push", "send it", push, work)
    one(sub, "fix-push", "ask its agent why the push was refused", fix)
    one(sub, "undo-merge", "take the last merge back, while nothing came after it", undo)
    one(sub, "folders", "the folders in one, and where agents were opened lately", folders)
    p = action(sub, "new-folder", "make a folder to work in", new)
    p.add_argument("repository", metavar="FOLDER")
    p.add_argument("--git", action="store_true", help="as a new repository")


def one(sub, name, about, run, how=action):
    p = how(sub, name, about, run)
    p.add_argument("repository", nargs="?", metavar="REPOSITORY", help="its folder (this one)")
    return p


def at(args):
    return path(args, args.repository)


def status(args):
    s = read(args, "repositories/status", path=at(args))
    show(args, s, facts(s))


def check(args):
    s = read(args, "repositories/check", path=at(args))
    show(args, s, table([[a["agent"], a["state"], a["title"]] for a in s.get("here", [])]) or "nobody is there")


def done(name, **given):
    def run(args):
        o = act(args, "repositories", name, at(args), timeout=300, **{k: getattr(args, k) for k in given})
        show(args, o, "asked %s" % (o["agent"]["title"] or o["agent"]["agent"]) if isinstance((o or {}).get("agent"), dict) else facts(o or {}) or "done")
    return run


pull, commit, fix, undo = done("pull"), done("commit"), done("fix_push"), done("undo_merge")


def merge_all(args):
    return job(args, "repositories", "merge_all", at(args), **{k: True for k in ("squash", "clean", "verify", "push") if getattr(args, k)})


def verify(args):
    return job(args, "repositories", "verify", at(args), push=args.push)


def push(args):
    return job(args, "repositories", "push", at(args))


def folders(args):
    o = read(args, "folders/in", path=at(args)) if args.repository else read(args, "folders")
    show(args, o, table([[f.get("name", ""), "git" if f.get("git") else "", f["path"]] for f in o.get("folders") or o.get("recent") or []]) or "none")


def new(args):
    o = act(args, "folders", "create", at(args), git=args.git)
    show(args, o, o["path"])
