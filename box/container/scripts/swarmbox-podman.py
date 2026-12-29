#!/usr/bin/env python3
"""swarmbox-podman: what the nested Podman of the box holds, and freeing its space (docs/nested-podman.md, "Freeing space").

  swarmbox-podman status [--json]            the space it takes, its images, containers and volumes
  swarmbox-podman prune WHAT [--older-than D] free space: stopped, dangling, unused, volumes or all
  swarmbox-podman rm KIND NAME...            remove an image, a container or a volume (KIND: image, container, volume)
  swarmbox-podman api [--json]               how the API service (podman -c <box> from the host) runs, and whether it runs now
  swarmbox-podman api on-demand|always       choose it; it applies at once (the containers keep running)

prune stopped    removes the containers that do not run (their own files go with them) and the pods that have none running
prune dangling   removes the images without a name (what a rebuild left)
prune unused     removes every image no container uses, named or not
prune volumes    removes the volumes no container uses: their data goes with them
prune all        stopped, then unused (never the volumes)
--older-than D   only images made more than D ago (Podman's until filter, e.g. 24h): the automatic cleanup never takes the image a
                 pull or a build is making at that moment

api on-demand    the default: the service starts at the first connection and ends after 2 minutes without one (~55 MB less)
api always       the service runs all the time (a client that cannot bear the second the first connection takes)

Nothing that runs or is in use is ever removed: prune takes only what Podman itself calls unused, and rm never forces (it refuses a
container that runs, and Podman refuses an image or a volume a container uses). The storage is the volume <box>-containers, kept by
`swarmbox reset`.
Exit codes: 0 done, 1 failed, 2 usage, 3 not available here (no podman).

Standard library only. Test-only variables: SWARMBOX_PODMAN_PROGRAM (the podman program to run, default podman), SWARMBOX_TEST_RUN_DIR
(the run folder, where the supervisor of the API service leaves its pid), SWARMBOX_TEST_PROC (the /proc to read).
"""
import json
import re
import os
import shutil
import signal
import subprocess
import sys

PODMAN = os.environ.get("SWARMBOX_PODMAN_PROGRAM", "podman")
PRUNE = ("stopped", "dangling", "unused", "volumes", "all")
KINDS = ("image", "container", "volume")
# a name or an ID as Podman takes it, never an option: mongo, a1b2c3, docker.io/library/node:22, node@sha256:...
NAME_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_.:/@+-]{0,254}$")
# states of a container that a plain `podman rm` leaves alone, and so does this command, with its own word
LIVE_STATES = ("running", "paused", "restarting", "stopping")
DF_TYPES = {"Images": "images", "Containers": "containers", "Local Volumes": "volumes"}


class Fail(Exception):
    def __init__(self, msg, code=1):
        super().__init__(msg)
        self.code = code


def say(msg):
    print(msg, file=sys.stderr, flush=True)


def human(n):
    n = float(n or 0)
    for unit in ("B", "kB", "MB", "GB", "TB"):
        if n < 1000 or unit == "TB":
            return ("%d %s" % (n, unit)) if unit == "B" else ("%.1f %s" % (n, unit))
        n /= 1000
    return "%d B" % n


def podman(args, check=True):
    """Run podman ARGS: its stdout. A failure raises Fail with the last line it wrote; no podman, Fail code 3."""
    if not shutil.which(PODMAN):
        raise Fail("no podman in this box", 3)
    r = subprocess.run([PODMAN] + args, capture_output=True, text=True)
    if check and r.returncode != 0:
        last = [line for line in (r.stderr or r.stdout).splitlines() if line.strip()]
        raise Fail((last[-1] if last else "podman %s failed" % args[0]).replace("Error: ", ""))
    return r


def podman_json(args):
    out = podman(args + ["--format", "json"]).stdout.strip()
    try:
        data = json.loads(out) if out else []
    except ValueError:
        raise Fail("podman %s gave no JSON" % " ".join(args))
    return data if isinstance(data, list) else []


def space():
    """`podman system df`: per kind its count, how many are in use, its size and what could be freed (bytes)."""
    out = {}
    for row in podman_json(["system", "df"]):
        key = DF_TYPES.get(row.get("Type"))
        if key:
            out[key] = {"total": int(row.get("Total") or 0), "active": int(row.get("Active") or 0),
                        "size": int(row.get("RawSize") or 0), "reclaimable": int(row.get("RawReclaimable") or 0)}
    for key in DF_TYPES.values():
        out.setdefault(key, {"total": 0, "active": 0, "size": 0, "reclaimable": 0})
    return out


def images():
    out = []
    for im in podman_json(["images"]):
        names = [n for n in (im.get("Names") or []) if n and "<none>" not in n]
        out.append({"id": str(im.get("Id") or "")[:12], "names": names, "size": int(im.get("Size") or 0),
                    "created": int(im.get("Created") or 0), "containers": int(im.get("Containers") or 0),
                    "dangling": bool(im.get("Dangling")) if "Dangling" in im else not names})
    return sorted(out, key=lambda i: (-i["size"], i["id"]))


def containers():
    out = []
    for c in podman_json(["ps", "-a", "--pod"]):   # --pod: without it PodName is empty
        names = c.get("Names") or []
        state = str(c.get("State") or "")
        out.append({"id": str(c.get("Id") or "")[:12], "name": names[0] if names else str(c.get("Id") or "")[:12],
                    "image": str(c.get("Image") or ""), "state": state, "status": str(c.get("Status") or ""),
                    "created": int(c.get("Created") or 0), "pod": str(c.get("PodName") or ""), "pod_id": str(c.get("Pod") or ""),
                    "infra": bool(c.get("IsInfra")),
                    "running": state in LIVE_STATES})
    return sorted(out, key=lambda c: (not c["running"], -c["created"], c["name"]))


def volumes():
    unused = {v.get("Name") for v in podman_json(["volume", "ls", "--filter", "dangling=true"])}
    out = []
    for v in podman_json(["volume", "ls"]):
        name = str(v.get("Name") or "")
        out.append({"name": name, "created": str(v.get("CreatedAt") or ""), "in_use": name not in unused})
    return sorted(out, key=lambda v: v["name"])


def idle_pods(cs):
    """The pods none of whose containers runs (by ID): prune stopped removes them with their containers. `podman pod prune` would
    take only the exited ones, never a pod that was created and not started."""
    busy = {c["pod_id"] for c in cs if c["running"] and c["pod_id"]}
    return sorted({c["pod_id"] for c in cs if c["pod_id"] and c["pod_id"] not in busy})


def stopped(cs):
    """The containers prune stopped removes: those that do not run, outside a pod or in a pod where none runs (a stopped container of a
    pod that still runs stays, as it is part of that pod)."""
    busy = {c["pod_id"] for c in cs if c["running"] and c["pod_id"]}
    return [c for c in cs if not c["running"] and c["pod_id"] not in busy]


def status():
    ims, cs, vs = images(), containers(), volumes()
    return {
        "available": True,
        "space": space(),
        "images": ims,
        "containers": cs,
        "volumes": vs,
        # what each prune would remove, by count (the bytes of images share layers: space.images.reclaimable says the total)
        "prune": {"stopped": len(stopped(cs)), "dangling": sum(1 for i in ims if i["dangling"]),
                  "unused": sum(1 for i in ims if not i["containers"]), "volumes": sum(1 for v in vs if not v["in_use"])},
    }


def cmd_status(args):
    as_json = "--json" in args
    extra = [a for a in args if a != "--json"]
    if extra:
        raise Fail("status takes only --json, not %s" % extra[0], 2)
    try:
        st = status()
    except Fail as e:
        if e.code == 3 and as_json:
            print(json.dumps({"available": False, "reason": str(e)}))
            return 0
        raise
    if as_json:
        print(json.dumps(st))
        return 0
    sp = st["space"]
    for key, label in (("images", "images"), ("containers", "containers"), ("volumes", "volumes")):
        s = sp[key]
        print("%-11s %4d, %d in use   %9s   %9s can be freed" % (label, s["total"], s["active"], human(s["size"]), human(s["reclaimable"])))
    p = st["prune"]
    print()
    print("stopped containers: %d    images without a name: %d    images no container uses: %d    volumes no container uses: %d"
          % (p["stopped"], p["dangling"], p["unused"], p["volumes"]))
    if p["stopped"] or p["unused"]:
        print("free them: swarmbox container prune all  (volumes: swarmbox container prune volumes)")
    return 0


def total_size():
    return sum(s["size"] for s in space().values())


def removed_lines(r):
    return [line for line in r.stdout.splitlines() if line.strip() and not line.startswith(("Deleted", "Total"))]


def prune_one(what, older_than=None):
    if what == "stopped":
        say("swarmbox-podman: removing the stopped containers and the pods with none running")
        cs = containers()
        n = 0
        for pod in idle_pods(cs):
            # never --force: a container of the pod that started in the meantime makes Podman refuse, and the pod stays
            r = podman(["pod", "rm", pod], check=False)
            if r.returncode == 0:
                n += sum(1 for c in cs if c["pod_id"] == pod)
            else:
                say("swarmbox-podman: pod %s kept: %s" % (pod[:12], (r.stderr.strip().splitlines() or ["refused"])[-1]))
        n += len(removed_lines(podman(["container", "prune", "--force"])))
        say("swarmbox-podman: %d removed" % n)
    elif what in ("dangling", "unused"):
        say("swarmbox-podman: removing the images %s" % ("without a name" if what == "dangling" else "no container uses"))
        args = ["image", "prune", "--force"] + (["--all"] if what == "unused" else [])
        if older_than:
            args += ["--filter", "until=%s" % older_than]
        n = len(removed_lines(podman(args)))
        say("swarmbox-podman: %d removed" % n)
    elif what == "volumes":
        say("swarmbox-podman: removing the volumes no container uses")
        n = len(removed_lines(podman(["volume", "prune", "--force"])))
        say("swarmbox-podman: %d removed" % n)


def cmd_prune(args):
    older_than = None
    if len(args) == 3 and args[1] == "--older-than" and re.fullmatch(r"[0-9]+[smh]", args[2]):
        older_than, args = args[2], args[:1]
    if len(args) != 1 or args[0] not in PRUNE:
        raise Fail("prune takes one of: %s (and --older-than D, e.g. 24h)" % ", ".join(PRUNE), 2)
    before = total_size()
    for what in (("stopped", "unused") if args[0] == "all" else (args[0],)):
        prune_one(what, older_than)
    freed = max(0, before - total_size())
    say("swarmbox-podman: freed %s" % human(freed))
    return 0


def cmd_rm(args):
    if len(args) < 2 or args[0] not in KINDS:
        raise Fail("rm takes a kind (%s) and one or more names" % ", ".join(KINDS), 2)
    kind, names = args[0], args[1:]
    for n in names:
        if not NAME_RE.match(n):
            raise Fail("not a name or an ID: %s" % n, 2)
    failed = 0
    for n in names:
        try:
            if kind == "container":
                st = podman(["container", "inspect", "--format", "{{.State.Status}}", n]).stdout.strip()
                if st in LIVE_STATES:
                    raise Fail("%s is %s: stop it first" % (n, st))
                podman(["rm", n])
            elif kind == "image":
                podman(["rmi", n])
            else:
                podman(["volume", "rm", n])
            say("swarmbox-podman: removed %s %s" % (kind, n))
        except Fail as e:
            if e.code == 3:
                raise
            say("swarmbox-podman: %s %s: %s" % (kind, n, e))
            failed += 1
    return 1 if failed else 0


# ---- the API service (entrypoint step 8, podman_api): its mode in <config>/podman.json, applied by its supervisor on USR1
API_MODES = ("on-demand", "always")


def config_file():
    base = os.environ.get("XDG_CONFIG_HOME") or ""
    if not base.startswith("/"):
        base = os.path.join(os.path.expanduser("~"), ".config")
    return os.path.join(base, "swarmbox", "podman.json")


def api_mode():
    try:
        with open(config_file()) as f:
            mode = json.load(f).get("api")
    except (OSError, ValueError, AttributeError):
        mode = None
    return mode if mode in API_MODES else "on-demand"


def api_running():
    """True when a `podman system service` runs in this box"""
    proc = os.environ.get("SWARMBOX_TEST_PROC", "/proc")
    try:
        names = os.listdir(proc)
    except OSError:
        return False
    for n in names:
        if n.isdigit():
            try:
                with open(os.path.join(proc, n, "cmdline"), "rb") as f:
                    args = f.read().split(b"\0")
            except OSError:
                continue
            if args[:3] == [b"podman", b"system", b"service"]:
                return True
    return False


def supervisor_pid():
    run = os.environ.get("SWARMBOX_TEST_RUN_DIR") or os.environ.get("SB_RUN_DIR") or "/tmp/swarmbox"
    try:
        with open(os.path.join(run, "podman-supervisor.pid")) as f:
            return int(f.read().strip())
    except (OSError, ValueError):
        return None


def cmd_api(args):
    if args in ([], ["--json"]):
        st = {"mode": api_mode(), "running": api_running(), "supervised": supervisor_pid() is not None}
        if args:
            print(json.dumps(st))
        else:
            print("%s, %s now" % (st["mode"], "running" if st["running"] else "not running"))
        return 0
    if len(args) != 1 or args[0] not in API_MODES:
        raise Fail("api takes on-demand or always", 2)
    path = config_file()
    try:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        tmp = path + ".tmp"
        with open(tmp, "w") as f:
            json.dump({"api": args[0]}, f)
            f.write("\n")
        os.replace(tmp, path)
    except OSError as e:
        raise Fail("cannot write %s: %s" % (path, e.strerror))
    pid = supervisor_pid()
    if pid is None:
        say("swarmbox-podman: API service: %s (from the next start of the box)" % args[0])
        return 0
    try:
        os.kill(pid, signal.SIGUSR1)
    except OSError as e:
        raise Fail("saved, but the service could not be restarted (%s): it applies at the next start of the box" % e.strerror)
    say("swarmbox-podman: API service: %s" % args[0])
    return 0


COMMANDS = {"status": cmd_status, "prune": cmd_prune, "rm": cmd_rm, "api": cmd_api}
HELP = __doc__.split("\n\n")[1]
HELP_WORDS = ("-h", "--help")


def sub_help(word):
    lines = [line for line in __doc__.splitlines() if line.startswith(("  swarmbox-podman %s " % word, "%s " % word))]
    return "\n".join(lines)


def main(argv):
    if not argv:
        say(HELP)
        say("try: swarmbox-podman --help")
        return 2
    if argv[0] in ("-h", "--help", "help"):
        print(HELP)
        return 0
    fn = COMMANDS.get(argv[0])
    if not fn:
        say("swarmbox-podman: unknown command '%s'" % argv[0])
        say("try: swarmbox-podman --help")
        return 2
    if argv[1:2] and argv[1] in HELP_WORDS:
        print(sub_help(argv[0]))
        return 0
    try:
        return fn(argv[1:])
    except Fail as e:
        say("swarmbox-podman: %s" % e)
        if e.code == 2:
            say("try: swarmbox-podman --help")
        return e.code
    except KeyboardInterrupt:
        return 130
    except BrokenPipeError:
        return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
