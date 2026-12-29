#!/usr/bin/env python3
"""swarmbox-disk: disk usage summary and safe storage cleanups inside the box (docs/storage.md).

  swarmbox-disk status [--json]              filesystem usage, bucket breakdown and available cleanups
  swarmbox-disk clean TARGET                 free space: containers, nix, worktrees, caches, agents or safe

clean containers   runs `swarmbox container prune all` (stopped containers and unused images; never volumes)
clean nix          runs `swarmbox stack gc` (unused Nix store paths and deduplication)
clean worktrees    runs `swarmbox-worktree cleanup --yes` (merged or idle worktrees held by nothing)
clean agents       removes old self-updating agent binaries in ~/.local/share/<agent>/versions (keeps active + 1 previous)
clean caches       clears package caches (~/.cache/{pnpm,npm,pip,nix,node} and pnpm store)
clean safe         Tier 1 automatic cleanup: old agent binaries and dangling nested Podman images

`status` stays fast: it reads filesystem statistics via statvfs (reporting space available to the user, f_bavail),
asks `swarmbox-podman`, `nix path-info`, and `swarmbox-worktree`, and measures only small bounded folders. It never
walks all of $HOME or /nix/store. Anything outside the tracked buckets appears in the `system` remainder so totals
reconcile with `df`.

Exit codes: 0 done, 1 failed, 2 usage, 3 program not available.

Standard library only. Test-only variables: SWARMBOX_TEST_HOME, SWARMBOX_TEST_STATVFS,
SWARMBOX_DISK_PODMAN_BIN, SWARMBOX_DISK_STACK_BIN, SWARMBOX_DISK_WORKTREE_BIN, SWARMBOX_DISK_NIX_BIN,
SWARMBOX_DISK_PNPM_BIN.
"""
import json
import os
import shutil
import stat
import subprocess
import sys
import time

for _d in (os.path.dirname(os.path.realpath(__file__)), "/usr/local/lib/swarmbox"):
    if os.path.isfile(os.path.join(_d, "swarmbox_agents.py")):
        sys.path.insert(0, _d)
        break
import swarmbox_agents  # noqa: E402  - the agent registry (docs/addons.md)

GIB = 1 << 30
WARN_FREE_BYTES = 5 * GIB
CRIT_FREE_BYTES = 2 * GIB
WARN_PERCENT = 80.0
CRIT_PERCENT = 92.0

SUBPROC_TIMEOUT = 10
CLEAN_TIMEOUT = 600
MAX_WALK_ENTRIES = 100000
WALK_DEADLINE_SECONDS = 3.0

CLEAN_TARGETS = ("containers", "nix", "worktrees", "caches", "agents", "safe")
CACHE_SUBDIRS = ("pnpm", "npm", "pip", "nix", "node")
NIX_CONFIG_PREFIX = "sandbox = false\nexperimental-features = nix-command flakes\n"


class Fail(Exception):
    def __init__(self, msg, code=1):
        super().__init__(msg)
        self.code = code


def say(msg):
    print(msg, file=sys.stderr, flush=True)


def human(n):
    v = float(n or 0)
    for unit in ("B", "kB", "MB", "GB", "TB"):
        if v < 1000 or unit == "TB":
            return ("%d %s" % (v, unit)) if unit == "B" else ("%.1f %s" % (v, unit))
        v /= 1000
    return "%d B" % n


def plural(n, one, other=None):
    return "%d %s" % (n, one if n == 1 else (other or one + "s"))


def get_home():
    test_home = os.environ.get("SWARMBOX_TEST_HOME")
    if test_home:
        return test_home
    return os.environ.get("HOME") or os.path.expanduser("~")


def data_home(home):
    if os.environ.get("SWARMBOX_TEST_HOME"):
        return os.path.join(home, ".local", "share")
    xdg = (os.environ.get("XDG_DATA_HOME") or "").strip()
    if xdg.startswith("/"):
        return xdg.rstrip("/") or "/"
    return os.path.join(home, ".local", "share")


def cache_home(home):
    if os.environ.get("SWARMBOX_TEST_HOME"):
        return os.path.join(home, ".cache")
    xdg = (os.environ.get("XDG_CACHE_HOME") or "").strip()
    if xdg.startswith("/"):
        return xdg.rstrip("/") or "/"
    return os.path.join(home, ".cache")


def resolve_bin(env_key, default_name, extra_candidates=()):
    """Resolve a companion binary, honoring an explicit test env hook (empty string disables it)."""
    if env_key in os.environ:
        val = os.environ[env_key].strip()
        if not val:
            return None
        if os.path.sep in val:
            return val if os.access(val, os.X_OK) else None
        return shutil.which(val)
    for cand in extra_candidates:
        if cand and os.access(cand, os.X_OK):
            return cand
    return shutil.which(default_name)


def disk_usage(home):
    """Filesystem usage at home using f_bavail (space writable by non-root user)."""
    override = os.environ.get("SWARMBOX_TEST_STATVFS")
    if override:
        try:
            d = json.loads(override)
            free = max(0, int(d["free"]))
            used = max(0, int(d["used"]))
            total = max(0, int(d["total"])) if "total" in d else used + free
        except (ValueError, KeyError, TypeError) as e:
            raise Fail("invalid SWARMBOX_TEST_STATVFS: %s" % e)
    else:
        path = home if os.path.exists(home) else "/"
        try:
            st = os.statvfs(path)
        except OSError as e:
            raise Fail("cannot read filesystem stats for %s: %s" % (path, e.strerror))
        free = max(0, int(st.f_bavail * st.f_frsize))
        used = max(0, int((st.f_blocks - st.f_bfree) * st.f_frsize))
        total = used + free
    percent = round(used * 100.0 / total, 1) if total > 0 else 0.0
    if free < CRIT_FREE_BYTES or percent >= CRIT_PERCENT:
        level = "critical"
    elif free < WARN_FREE_BYTES or percent >= WARN_PERCENT:
        level = "warn"
    else:
        level = "ok"
    return {
        "path": home,
        "total": total,
        "used": used,
        "free": free,
        "percent": percent,
        "level": level,
    }


def bounded_dir_size(path, max_entries=MAX_WALK_ENTRIES, timeout=WALK_DEADLINE_SECONDS):
    """Iterative, non-symlink-following directory size in bytes, deduplicating hardlinks."""
    if not path or os.path.islink(path) or not os.path.isdir(path):
        return 0
    total = 0
    seen_inodes = set()
    stack = [path]
    count = 0
    deadline = time.monotonic() + timeout
    while stack:
        cur = stack.pop()
        if count >= max_entries or time.monotonic() >= deadline:
            break
        try:
            with os.scandir(cur) as it:
                for entry in it:
                    count += 1
                    if count > max_entries:
                        break
                    try:
                        if entry.is_symlink():
                            continue
                        st = entry.stat(follow_symlinks=False)
                        if stat.S_ISDIR(st.st_mode):
                            stack.append(entry.path)
                        elif stat.S_ISREG(st.st_mode):
                            if st.st_nlink > 1:
                                key = (st.st_dev, st.st_ino)
                                if key in seen_inodes:
                                    continue
                                seen_inodes.add(key)
                            total += st.st_size
                    except OSError:
                        continue
        except OSError:
            continue
    return total


def clear_dir_contents(path):
    """Safely remove all children inside a real (non-symlink) directory. Returns approximate bytes removed."""
    if not path or os.path.islink(path) or not os.path.isdir(path):
        return 0
    freed = 0
    try:
        entries = list(os.scandir(path))
    except OSError:
        return 0
    for entry in entries:
        try:
            if entry.is_symlink():
                os.unlink(entry.path)
            else:
                st = entry.stat(follow_symlinks=False)
                if stat.S_ISDIR(st.st_mode):
                    sub = bounded_dir_size(entry.path)
                    shutil.rmtree(entry.path, ignore_errors=True)
                    freed += sub
                else:
                    os.unlink(entry.path)
                    freed += st.st_size
        except OSError:
            continue
    return freed


# ------------------------------------------------------------------ buckets

def bucket_containers():
    prog = resolve_bin("SWARMBOX_DISK_PODMAN_BIN", "swarmbox-podman")
    if not prog:
        return {"size": 0, "reclaimable": 0, "available": False, "detail": "swarmbox-podman not found"}
    try:
        r = subprocess.run([prog, "status", "--json"], capture_output=True, text=True, timeout=SUBPROC_TIMEOUT)
    except (OSError, subprocess.TimeoutExpired):
        return {"size": 0, "reclaimable": 0, "available": False, "detail": "swarmbox-podman did not answer"}
    if r.returncode != 0 or not r.stdout.strip():
        return {"size": 0, "reclaimable": 0, "available": False, "detail": (r.stderr.strip().splitlines() or ["unavailable"])[-1]}
    try:
        data = json.loads(r.stdout)
    except ValueError:
        return {"size": 0, "reclaimable": 0, "available": False, "detail": "invalid JSON from swarmbox-podman"}
    if not isinstance(data, dict) or data.get("available") is False:
        return {"size": 0, "reclaimable": 0, "available": False, "detail": str((data or {}).get("reason") or "not available")}
    sp = data.get("space") or {}
    img = sp.get("images") or {}
    cnt = sp.get("containers") or {}
    vol = sp.get("volumes") or {}
    size = int(img.get("size") or 0) + int(cnt.get("size") or 0) + int(vol.get("size") or 0)
    # volumes are excluded from reclaimable because `prune all` never touches volumes
    reclaimable = int(img.get("reclaimable") or 0) + int(cnt.get("reclaimable") or 0)
    parts = []
    if int(img.get("total") or 0):
        parts.append(plural(int(img["total"]), "image"))
    if int(cnt.get("total") or 0):
        parts.append(plural(int(cnt["total"]), "container"))
    if int(vol.get("total") or 0):
        parts.append(plural(int(vol["total"]), "volume"))
    return {"size": size, "reclaimable": reclaimable, "available": True, "detail": ", ".join(parts)}


def bucket_nix():
    prog = resolve_bin("SWARMBOX_DISK_NIX_BIN", "nix", extra_candidates=("/nix/var/swarmbox/profile/bin/nix",))
    if not prog:
        return {"size": 0, "available": False}
    env = dict(os.environ)
    env["NIX_CONFIG"] = NIX_CONFIG_PREFIX + env.get("NIX_CONFIG", "")
    try:
        r = subprocess.run([prog, "path-info", "--all", "--json"], env=env, capture_output=True, text=True, timeout=SUBPROC_TIMEOUT)
    except (OSError, subprocess.TimeoutExpired):
        return {"size": 0, "available": False}
    if r.returncode != 0 or not r.stdout.strip():
        return {"size": 0, "available": False}
    try:
        data = json.loads(r.stdout)
    except ValueError:
        return {"size": 0, "available": False}
    vals = data.values() if isinstance(data, dict) else (data if isinstance(data, list) else [])
    size = sum(int(v.get("narSize") or 0) for v in vals if isinstance(v, dict))
    return {"size": size, "available": True}


def bucket_worktrees(dhome):
    wt_root = (os.environ.get("SB_WORKTREE_ROOT") or "").strip() if not os.environ.get("SWARMBOX_TEST_HOME") else ""
    if not wt_root:
        wt_root = os.path.join(dhome, "swarmbox", "worktrees")
    dir_size = bounded_dir_size(wt_root)
    prog = resolve_bin("SWARMBOX_DISK_WORKTREE_BIN", "swarmbox-worktree")
    if not prog:
        return {"size": dir_size, "reclaimable": 0, "count": 0, "available": False}
    try:
        r = subprocess.run([prog, "cleanup"], capture_output=True, text=True, timeout=SUBPROC_TIMEOUT)
    except (OSError, subprocess.TimeoutExpired):
        return {"size": dir_size, "reclaimable": 0, "count": 0, "available": False}
    if r.returncode != 0 or not r.stdout.strip():
        return {"size": dir_size, "reclaimable": 0, "count": 0, "available": False}
    try:
        data = json.loads(r.stdout)
    except ValueError:
        return {"size": dir_size, "reclaimable": 0, "count": 0, "available": False}
    if not isinstance(data, dict) or not data.get("ok"):
        return {"size": dir_size, "reclaimable": 0, "count": 0, "available": False}
    reclaimable = max(0, int(data.get("reclaimable") or 0))
    count = max(0, int(data.get("candidates") or 0))
    items_size = sum(int(it.get("size") or 0) for it in (data.get("items") or []) if isinstance(it, dict) and it.get("kind") == "worktree")
    size = max(dir_size, items_size, reclaimable)
    return {"size": size, "reclaimable": reclaimable, "count": count, "available": True}


def bucket_addons(dhome):
    return {"size": bounded_dir_size(os.path.join(dhome, "swarmbox", "addons"))}


def _inspect_versions_dir(versions_dir, launcher):
    """Inspect one agent versions folder: returns (total_size, prunable_list[(name, size, path)]).

    Keeps the active target of `launcher` plus the 1 most recently modified other regular file;
    if no active target points into versions_dir, keeps the 2 most recently modified regular files.
    Never follows symlinks or touches directories.
    """
    if not os.path.isdir(versions_dir) or os.path.islink(versions_dir):
        return 0, []
    real_versions = os.path.realpath(versions_dir)
    entries = []
    try:
        with os.scandir(versions_dir) as it:
            for e in it:
                try:
                    if e.is_symlink():
                        continue
                    st = e.stat(follow_symlinks=False)
                    if not stat.S_ISREG(st.st_mode):
                        continue
                    entries.append((st.st_mtime_ns, e.name, st.st_size, e.path))
                except OSError:
                    continue
    except OSError:
        return 0, []
    total_size = sum(e[2] for e in entries)
    if len(entries) <= 2:
        return total_size, []
    active_name = None
    if launcher and os.path.lexists(launcher):
        try:
            target = os.path.realpath(launcher)
            if os.path.dirname(target) == real_versions:
                base = os.path.basename(target)
                if any(name == base for _, name, _, _ in entries):
                    active_name = base
        except OSError:
            active_name = None
    if active_name is not None:
        others = sorted((e for e in entries if e[1] != active_name), key=lambda x: (x[0], x[1]), reverse=True)
        prunable = [(name, sz, p) for _, name, sz, p in others[1:]]
    else:
        ordered = sorted(entries, key=lambda x: (x[0], x[1]), reverse=True)
        prunable = [(name, sz, p) for _, name, sz, p in ordered[2:]]
    return total_size, prunable


def inspect_agent_versions(home, dhome):
    """Inspect versioned self-updating agent binaries for every agent in the registry."""
    env = dict(os.environ, HOME=home)
    try:
        registered = swarmbox_agents.agents(env)
    except Exception:
        registered = []
    total_size = 0
    prunable = []
    seen_dirs = set()
    for ag in registered:
        aid = ag.get("id") or ""
        cmd = ag.get("cmd") or aid
        if not aid:
            continue
        versions_dir = os.path.join(dhome, aid, "versions")
        if os.path.islink(versions_dir) or not os.path.isdir(versions_dir):
            continue
        key = os.path.realpath(versions_dir)
        if key in seen_dirs:
            continue
        seen_dirs.add(key)
        launcher = os.path.join(home, ".local", "bin", cmd)
        sz, pr = _inspect_versions_dir(versions_dir, launcher)
        total_size += sz
        prunable.extend(pr)
    return total_size, prunable


def bucket_agents(home, dhome):
    total_size, prunable = inspect_agent_versions(home, dhome)
    reclaimable = sum(sz for _, sz, _ in prunable)
    return {"size": total_size, "reclaimable": reclaimable, "old_versions": len(prunable)}


def cache_paths(dhome, chome):
    return [os.path.join(dhome, "pnpm", "store")] + [os.path.join(chome, name) for name in CACHE_SUBDIRS]


def bucket_caches(dhome, chome):
    total = sum(bounded_dir_size(p) for p in cache_paths(dhome, chome))
    return {"size": total, "reclaimable": total}


def collect_status():
    home = get_home()
    dhome = data_home(home)
    chome = cache_home(home)
    disk = disk_usage(home)
    containers = bucket_containers()
    nix = bucket_nix()
    worktrees = bucket_worktrees(dhome)
    addons = bucket_addons(dhome)
    agents = bucket_agents(home, dhome)
    caches = bucket_caches(dhome, chome)
    tracked = (
        containers["size"]
        + nix["size"]
        + worktrees["size"]
        + addons["size"]
        + agents["size"]
        + caches["size"]
    )
    system = {"size": max(0, disk["used"] - tracked)}
    buckets = {
        "containers": containers,
        "nix": nix,
        "worktrees": worktrees,
        "addons": addons,
        "agents": agents,
        "caches": caches,
        "system": system,
    }
    actions = [
        {"id": "containers", "reclaimable": containers["reclaimable"], "available": containers["available"], "safe": False},
        {"id": "nix", "reclaimable": None, "available": nix["available"], "safe": False},
        {"id": "worktrees", "reclaimable": worktrees["reclaimable"], "available": worktrees["available"], "safe": False},
        {"id": "agents", "reclaimable": agents["reclaimable"], "available": True, "safe": True},
        {"id": "caches", "reclaimable": caches["reclaimable"], "available": True, "safe": True},
    ]
    return {"disk": disk, "buckets": buckets, "actions": actions}


# ------------------------------------------------------------------ commands

def cmd_status(args):
    as_json = "--json" in args
    extra = [a for a in args if a != "--json"]
    if extra:
        raise Fail("status takes only --json, not %s" % extra[0], 2)
    st = collect_status()
    if as_json:
        print(json.dumps(st))
        return 0
    d = st["disk"]
    b = st["buckets"]
    print("disk        %9s / %9s used (%.1f%%, %s free) [%s]"
          % (human(d["used"]), human(d["total"]), d["percent"], human(d["free"]), d["level"]))
    print()

    def row(name, size, note=""):
        print("%-11s %9s%s" % (name, human(size), ("   " + note) if note else ""))

    c = b["containers"]
    if c["available"]:
        note = ("%s can be freed" % human(c["reclaimable"])) + ((" (%s)" % c["detail"]) if c["detail"] else "")
    else:
        note = "not available" + ((" (%s)" % c["detail"]) if c["detail"] else "")
    row("containers", c["size"], note)
    row("nix", b["nix"]["size"], "run `swarmbox storage clean nix` to collect" if b["nix"]["available"] else "not set up")
    w = b["worktrees"]
    if w["available"]:
        note = "%s can be freed (%s)" % (human(w["reclaimable"]), plural(w["count"], "candidate"))
    else:
        note = "not available"
    row("worktrees", w["size"], note)
    row("addons", b["addons"]["size"])
    ag = b["agents"]
    row("agents", ag["size"], "%s can be freed (%s)" % (human(ag["reclaimable"]), plural(ag["old_versions"], "old version")))
    row("caches", b["caches"]["size"], "%s can be freed" % human(b["caches"]["reclaimable"]))
    row("system", b["system"]["size"], "host OS, host images and workspace files")
    return 0


def clean_agents(home, dhome):
    _, prunable = inspect_agent_versions(home, dhome)
    freed = 0
    for _, sz, path in prunable:
        try:
            os.unlink(path)
            freed += sz
        except OSError:
            pass
    return freed


def clean_caches(home, dhome, chome):
    freed = 0
    for name in CACHE_SUBDIRS:
        freed += clear_dir_contents(os.path.join(chome, name))
    pnpm_store = os.path.join(dhome, "pnpm", "store")
    if os.path.isdir(pnpm_store) and not os.path.islink(pnpm_store):
        before = bounded_dir_size(pnpm_store)
        pnpm = resolve_bin("SWARMBOX_DISK_PNPM_BIN", "pnpm")
        if pnpm:
            env = dict(os.environ)
            env["HOME"] = home
            env["XDG_DATA_HOME"] = dhome
            env["XDG_CACHE_HOME"] = chome
            try:
                subprocess.run([pnpm, "store", "prune"], env=env, capture_output=True, text=True, timeout=120)
            except (OSError, subprocess.TimeoutExpired):
                pass
            after = bounded_dir_size(pnpm_store)
            freed += max(0, before - after)
        else:
            freed += clear_dir_contents(pnpm_store)
    return freed


def clean_containers():
    prog = resolve_bin("SWARMBOX_DISK_PODMAN_BIN", "swarmbox-podman")
    if not prog:
        raise Fail("no swarmbox-podman in this box", 3)
    home = get_home()
    free_before = disk_usage(home)["free"]
    size_before = bucket_containers()["size"]
    try:
        r = subprocess.run([prog, "prune", "all"], timeout=CLEAN_TIMEOUT)
    except (OSError, subprocess.TimeoutExpired) as e:
        raise Fail("swarmbox container prune all failed: %s" % e)
    if r.returncode != 0:
        raise Fail("swarmbox container prune all failed (exit %d)" % r.returncode, r.returncode)
    free_after = disk_usage(home)["free"]
    size_after = bucket_containers()["size"]
    return max(0, free_after - free_before, size_before - size_after)


def clean_nix():
    prog = resolve_bin("SWARMBOX_DISK_STACK_BIN", "swarmbox-stack")
    if not prog:
        raise Fail("no swarmbox-stack in this box", 3)
    home = get_home()
    free_before = disk_usage(home)["free"]
    size_before = bucket_nix()["size"]
    try:
        r = subprocess.run([prog, "gc"], timeout=CLEAN_TIMEOUT)
    except (OSError, subprocess.TimeoutExpired) as e:
        raise Fail("swarmbox stack gc failed: %s" % e)
    if r.returncode != 0:
        raise Fail("swarmbox stack gc failed (exit %d)" % r.returncode, r.returncode)
    free_after = disk_usage(home)["free"]
    size_after = bucket_nix()["size"]
    return max(0, free_after - free_before, size_before - size_after)


def clean_worktrees(dhome):
    prog = resolve_bin("SWARMBOX_DISK_WORKTREE_BIN", "swarmbox-worktree")
    if not prog:
        raise Fail("no swarmbox-worktree in this box", 3)
    home = get_home()
    free_before = disk_usage(home)["free"]
    wt_before = bucket_worktrees(dhome)["size"]
    try:
        r = subprocess.run([prog, "cleanup", "--yes"], capture_output=True, text=True, timeout=CLEAN_TIMEOUT)
    except (OSError, subprocess.TimeoutExpired) as e:
        raise Fail("swarmbox worktree clean failed: %s" % e)
    if r.returncode != 0:
        detail = (r.stderr or r.stdout).strip().splitlines()
        raise Fail("swarmbox worktree clean failed: %s" % (detail[-1] if detail else "exit %d" % r.returncode), r.returncode)
    free_after = disk_usage(home)["free"]
    wt_after = bucket_worktrees(dhome)["size"]
    return max(0, free_after - free_before, wt_before - wt_after)


def clean_safe(home, dhome):
    freed = clean_agents(home, dhome)
    prog = resolve_bin("SWARMBOX_DISK_PODMAN_BIN", "swarmbox-podman")
    if prog:
        free_before = disk_usage(home)["free"]
        size_before = bucket_containers()["size"]
        try:
            # only images left unnamed for a day: one a pull or a build is making right now has no name yet either
            r = subprocess.run([prog, "prune", "dangling", "--older-than", "24h"], capture_output=True, text=True, timeout=CLEAN_TIMEOUT)
            if r.returncode == 0:
                free_after = disk_usage(home)["free"]
                size_after = bucket_containers()["size"]
                freed += max(0, free_after - free_before, size_before - size_after)
        except (OSError, subprocess.TimeoutExpired):
            pass
    return freed


def cmd_clean(args):
    if len(args) != 1 or args[0] not in CLEAN_TARGETS:
        raise Fail("clean takes one of: %s" % ", ".join(CLEAN_TARGETS), 2)
    target = args[0]
    home = get_home()
    dhome = data_home(home)
    chome = cache_home(home)
    if target == "containers":
        freed = clean_containers()
    elif target == "nix":
        freed = clean_nix()
    elif target == "worktrees":
        freed = clean_worktrees(dhome)
    elif target == "agents":
        freed = clean_agents(home, dhome)
    elif target == "caches":
        freed = clean_caches(home, dhome, chome)
    else:
        freed = clean_safe(home, dhome)
    say("swarmbox-disk: freed %s" % human(freed))
    return 0


COMMANDS = {"status": cmd_status, "clean": cmd_clean}
HELP = __doc__.split("\n\n")[1]
HELP_WORDS = ("-h", "--help")


def sub_help(word):
    lines = [line for line in __doc__.splitlines() if line.startswith(("  swarmbox-disk %s " % word, "%s " % word))]
    return "\n".join(lines)


def main(argv):
    if not argv:
        say(HELP)
        say("try: swarmbox-disk --help")
        return 2
    if argv[0] in ("-h", "--help", "help"):
        print(HELP)
        return 0
    fn = COMMANDS.get(argv[0])
    if not fn:
        say("swarmbox-disk: unknown command '%s'" % argv[0])
        say("try: swarmbox-disk --help")
        return 2
    if argv[1:2] and argv[1] in HELP_WORDS:
        print(sub_help(argv[0]))
        return 0
    try:
        return fn(argv[1:])
    except Fail as e:
        say("swarmbox-disk: %s" % e)
        if e.code == 2:
            say("try: swarmbox-disk --help")
        return e.code
    except KeyboardInterrupt:
        return 130
    except BrokenPipeError:
        return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
