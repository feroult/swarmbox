"""swarmbox worktree (docs/worktrees.md): the worktrees of the box, one for each agent that works beside others. An agent commits and resolves; the box merges,
syncs and removes. What the main checkout needs is in `swarmbox repo`."""
from .common import act, action, actions, facts, path, read, session_of, show, table, work

ABOUT = "the worktrees of the agents: what each holds, merge it, remove it"


def add(parser):
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.set_defaults(run=listed)
    sub = actions(parser)
    action(sub, "list", "all of them (the default)", listed)
    one(sub, "status", "one of them: its branch, its commits, whether it fits its base", status)
    one(sub, "diff", "what its commits change", diff).add_argument("--file", metavar="FILE")
    p = action(sub, "create", "a new one of the repository in REPOSITORY (this folder)", create)
    p.add_argument("repository", nargs="?", metavar="REPOSITORY")
    p.add_argument("--base", metavar="REF")
    p.add_argument("--branch", metavar="NAME")
    p = one(sub, "commit", "ask its agent to commit; with --merge, the box merges it after", commit)
    p.add_argument("--merge", action="store_true")
    merging(p)
    p.add_argument("--session", metavar="SESSION", help="the agent to ask, when there are many")
    p = one(sub, "merge", "merge it into its base", merge)
    merging(p)
    one(sub, "resolve", "ask its agent to bring the base in and resolve what does not fit", resolve).add_argument("--session", metavar="SESSION")
    one(sub, "cancel-merge", "do not merge it after all", cancel)
    one(sub, "sync", "bring its base in", sync).add_argument("--rebase", action="store_true")
    one(sub, "remove", "remove it, with its agents", remove).add_argument("--force", action="store_true", help="also with work that would be lost")
    p = action(sub, "old", "those that are merged or idle and held by nothing: what `clean` removes", old)
    p.add_argument("--days", type=int, metavar="N", help="idle for so many days (14)")
    work(sub, "clean", "remove the old ones", clean)


def one(sub, name, about, run):
    p = action(sub, name, about, run)
    p.add_argument("worktree", nargs="?", metavar="WORKTREE", help="its folder, its branch, its name or its id (this folder)")
    return p


def merging(p):
    p.add_argument("--squash", action="store_true", help="as one commit")
    p.add_argument("--clean", action="store_true", help="and remove it, with its agents")
    p.add_argument("--verify", action="store_true", help="and check the base after")
    p.add_argument("--push", action="store_true", help="and push the base once it is checked")


def options(args):
    return {k: True for k in ("squash", "clean", "verify", "push") if getattr(args, k)}


def of(args):
    given = args.worktree
    if not given:
        return path(args, None)
    for w in read(args, "worktrees")["worktrees"]:
        if given in (w["worktree"], w.get("branch"), w["path"].rstrip("/").rsplit("/", 1)[-1]):
            return w["path"]
    return path(args, given)


def asks(args):
    return session_of(args, args.session)["id"] if args.session else None


def listed(args):
    all_ = read(args, "worktrees")["worktrees"]
    rows = [[w.get("repo_name") or "", w.get("branch"), "+%s -%s" % (w.get("ahead", 0), w.get("behind", 0)), "changed" if w.get("dirty") else "", ", ".join(a["agent"] for a in w["agents"]), w["path"]] for w in all_]
    show(args, all_, table(rows) or "none")


def status(args):
    s = read(args, "worktrees/status", worktree=of(args))
    show(args, s, facts(s))


def diff(args):
    d = read(args, "worktrees/diff", worktree=of(args), file=args.file)
    show(args, d, d["diff"].rstrip("\n") or "nothing is committed in it that %s does not have" % d["base"])


def create(args):
    w = act(args, "worktrees", "create", path(args, args.repository), base=args.base, branch=args.branch, timeout=90)
    show(args, w, w["path"])


def commit(args):
    o = act(args, "worktrees", "commit", of(args), session=asks(args), then=options(args) if args.merge else None)
    show(args, o, "asked %s" % (o["agent"]["title"] or o["agent"]["agent"]) + (": it is merged when it is committed" if o["waiting"] else ""))


def merge(args):
    o = act(args, "worktrees", "merge", of(args), timeout=300, **options(args))
    show(args, o, "%s is in %s (%s)" % (o["branch"], o["base"], str(o.get("post_sha") or "")[:12]))


def resolve(args):
    o = act(args, "worktrees", "resolve", of(args), session=asks(args))
    show(args, o, "asked %s" % (o["agent"]["title"] or o["agent"]["agent"]))


def cancel(args):
    o = act(args, "worktrees", "cancel_merge", of(args))
    show(args, o, "done" if o["cancelled"] else "no merge waited")


def sync(args):
    o = act(args, "worktrees", "sync", of(args), rebase=args.rebase, timeout=300)
    show(args, o, facts(o))


def remove(args):
    o = act(args, "worktrees", "remove", of(args), force=args.force, timeout=120)
    show(args, o, "removed")


def old(args):
    o = read(args, "worktrees/old", days=args.days)
    show(args, o, table([[i.get("repo_name") or "", i.get("branch") or "", size(i), i.get("reason") or i.get("why") or "", i.get("path") or ""] for i in o.get("items", [])]) or "none")


def size(i):
    from .common import size as human
    return human(i.get("size") or 0)


def clean(args):
    from .common import job
    return job(args, "storage", "clean", "worktrees")
