"""swarmbox job: the long works of the box, begun by anybody. They go on whoever looks."""
from .common import action, actions, ago, core, finish, show, table

ABOUT = "the long works of the box: an install, a build, a push"


def add(parser):
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.set_defaults(run=listed)
    sub = actions(parser)
    action(sub, "list", "those that run and those that ended (the default)", listed)
    for name, about, run in (("show", "one of them", shown), ("wait", "follow one to its end", wait), ("stop", "stop one that can be stopped", stop)):
        action(sub, name, about, run).add_argument("id", metavar="JOB")


def listed(args):
    jobs = core(args, "GET", "/jobs")["jobs"]
    show(args, jobs, table([[j["id"], j["state"], j["kind"], ago(j["started_at"]), j["target"] or "", (j["problem"] or {}).get("message") or j["message"] or j["progress"] or ""] for j in jobs]) or "nothing")


def shown(args):
    j = core(args, "GET", "/jobs/" + args.id)
    show(args, j, "%s  %s  %s\n%s" % (j["kind"], j["target"] or "", j["state"], (j["problem"] or {}).get("message") or j["message"] or j["progress"] or ""))


def wait(args):
    return finish(args, core(args, "GET", "/jobs/" + args.id))


def stop(args):
    j = core(args, "POST", "/jobs/%s/actions" % args.id, {"action": "stop"})["job"]
    show(args, j, j["state"])
