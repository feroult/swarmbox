#!/usr/bin/python3 -S
"""swarmbox-worktree: Git worktree capability for SwarmBox (CLI and library, Python stdlib only).

Manages isolated Git worktrees under $SB_DATA_DIR/worktrees/<repo>/<id> (default ~/.local/share/swarmbox/worktrees)
so multiple coding agents can work concurrently on the same repository without colliding on one working tree.

  swarmbox-worktree inspect DIR
  swarmbox-worktree list [REPO_DIR]
  swarmbox-worktree scan
  swarmbox-worktree remove-orphan PATH
  swarmbox-worktree create DIR [--base REF] [--branch NAME] [--no-copy-env]
  swarmbox-worktree adopt PATH [--base REF] [--onto BRANCH]
  swarmbox-worktree restore PATH --repo DIR --branch NAME [--base REF]
  swarmbox-worktree status PATH [--base REF] [--commits N] [--files N]
  swarmbox-worktree diff PATH [--base REF] [--file FILE]
  swarmbox-worktree sync PATH [--base REF] [--rebase]
  swarmbox-worktree merge PATH [--base REF] [--squash] [--clean]
  swarmbox-worktree remove PATH [--force] [--keep-branch]
  swarmbox-worktree cleanup [REPO_DIR] [--days N] [--yes] [--table]
  swarmbox-worktree repo-status DIR
  swarmbox-worktree undo-merge DIR
  swarmbox-worktree fetch DIR
  swarmbox-worktree pull DIR
  swarmbox-worktree push DIR [--stream]
  swarmbox-worktree verify DIR [--cmd CMD]
  swarmbox-worktree recap [REPO_DIR] [--since EPOCH] [--peek] [--text]
  swarmbox-worktree guard [DIR] [--agent NAME] [--exclude TAB] [--shell]

cleanup lists the managed worktrees that are merged or idle for N days (default 14) and held by nothing (no uncommitted change,
session, open tab or current directory), with their size, and the sb/* branches merged with no worktree; it removes them only with
--yes (dry run by default). --table prints a table in place of JSON.

Output: JSON on stdout (recap --text prints a one-screen text instead). Failures print {"err": CODE, "msg": TEXT} and exit non-zero
(1 failure, 2 usage).
"""
import codecs
import contextlib
import fcntl
import hashlib
import json
import os
import re
import secrets
import select
import shutil
import signal
import stat
import subprocess
import sys
import time

for _d in (os.path.dirname(os.path.realpath(__file__)), "/usr/local/lib/swarmbox"):
    if os.path.isfile(os.path.join(_d, "swarmbox_agents.py")):
        sys.path.insert(0, _d)
        break
import swarmbox_agents  # noqa: E402  - the agent registry: which programs are agents (docs/addons.md)
from swarmbox_settings import setting  # noqa: E402

GIT_TIMEOUT = 20.0
MAX_ENV_BYTES = 64 * 1024
SKIP_ENV_NAMES = frozenset({".env.example", ".env.sample", ".env.template", ".env.dist"})
EXIT = {"usage": 2, "bad_arg": 2}


class WorktreeError(Exception):
    def __init__(self, code, message="", extra=None):
        super().__init__("%s: %s" % (code, message) if message else code)
        self.code = code
        self.message = message
        self.extra = extra or {}


class Signalled(BaseException):
    """SIGTERM (the Web Studio ending a command it waited on too long), raised where Python would raise KeyboardInterrupt for Ctrl-C."""

    def __init__(self, signo):
        super().__init__(signo)
        self.signo = signo


class Interrupted(BaseException):
    """A command this one started was stopped by Ctrl-C or SIGTERM: one line for the user, and the exit status (130, 143)."""

    def __init__(self, message, status):
        super().__init__(message)
        self.message = message
        self.status = status


def _on_sigterm(signo, _frame):
    raise Signalled(signo)


def _interrupt_status(exc):
    return 128 + (exc.signo if isinstance(exc, Signalled) else signal.SIGINT)


def _stop_group(p, grace=2.0):
    """End a child started with start_new_session=True and everything in its process group: SIGTERM, a short wait, then SIGKILL."""
    try:
        os.killpg(p.pid, signal.SIGTERM)
    except OSError:
        pass
    deadline = time.monotonic() + grace
    while time.monotonic() < deadline:
        if p.poll() is not None:
            try:
                os.killpg(p.pid, 0)         # the leader is gone; a member of its group (git's hook) may not be
            except OSError:
                break
        time.sleep(0.05)
    try:
        os.killpg(p.pid, signal.SIGKILL)
    except OSError:
        pass
    try:
        p.wait(timeout=grace)
    except subprocess.TimeoutExpired:
        pass


def config_dir(env=None):
    e = os.environ if env is None else env
    home = e.get("HOME") or os.path.expanduser("~")
    v = (e.get("XDG_CONFIG_HOME") or "").strip()
    base = (v.rstrip("/") or "/") if v.startswith("/") else os.path.join(home, ".config")
    return os.path.join(base, "swarmbox")


def data_dir(env=None):
    e = os.environ if env is None else env
    home = e.get("HOME") or os.path.expanduser("~")
    v = (e.get("XDG_DATA_HOME") or "").strip()
    base = (v.rstrip("/") or "/") if v.startswith("/") else os.path.join(home, ".local", "share")
    return os.path.join(base, "swarmbox")


def worktree_root(env=None):
    e = os.environ if env is None else env
    override = (e.get("SB_WORKTREE_ROOT") or "").strip()
    if override:
        return os.path.abspath(override)
    return os.path.join(data_dir(e), "worktrees")


def _meta_dir(root):
    return os.path.join(root, ".meta")


def read_prefs(env=None):
    """When an agent gets a worktree of its own (ask, auto or off), and whether .env files go with it: two settings of the box."""
    return {"mode": setting("worktrees.when", "ask", env), "copy_env": setting("worktrees.copy_env", True, env)}


def _git(cwd, *args, check=True, timeout=GIT_TIMEOUT):
    try:
        p = subprocess.run(
            ["git", *args],
            cwd=cwd,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            timeout=timeout,
        )
    except FileNotFoundError:
        raise WorktreeError("no_git", "git is not installed")
    except subprocess.TimeoutExpired:
        raise WorktreeError("timeout", "git %s timed out" % (args[0] if args else ""))
    except OSError as e:
        raise WorktreeError("git_error", str(e))
    if check and p.returncode != 0:
        raise WorktreeError(*_git_failure(p.stderr or p.stdout))
    return p


def _git_failure(output):
    """(code, message) of a failed git command: its first `fatal:` or `error:` line (never a `hint:`, which only says how to silence
    advice), with the codes the Studio words: a refused ref name, a worktree git will not remove because it holds submodules."""
    lines = [ln.strip() for ln in str(output or "").splitlines() if ln.strip()]
    said = [ln for ln in lines if ln.startswith(("fatal:", "error:"))]
    msg = (said or [ln for ln in lines if not ln.startswith("hint:")] or ["git failed"])[0]
    low = msg.lower()
    if "is not a valid branch name" in low or "not a valid ref name" in low or "invalid branch name" in low:
        return "invalid_branch_name", msg
    if "submodule" in low:
        return "worktree_has_submodules", msg + " (run `git submodule deinit --all` in the worktree, or remove its folder by hand)"
    return "git_error", msg


def _slug(text, fallback="repo", limit=28):
    s = re.sub(r"[^A-Za-z0-9._-]+", "-", str(text or "")).strip(".-").lower()
    return (s[:limit].strip(".-")) or fallback


def _real(p):
    return os.path.realpath(os.path.expanduser(str(p)))


def _load_all_meta(root):
    mdir = _meta_dir(root)
    out = {}
    try:
        names = sorted(os.listdir(mdir))
    except OSError:
        return out
    for name in names:
        if not name.endswith(".json") or name.startswith("repo-"):
            continue
        fp = os.path.join(mdir, name)
        try:
            with open(fp, encoding="utf-8") as f:
                d = json.load(f)
            if isinstance(d, dict) and d.get("path"):
                d["_meta_file"] = fp
                out[_real(d["path"])] = d
        except (OSError, ValueError):
            continue
    return out


def _save_meta(root, rec):
    mdir = _meta_dir(root)
    os.makedirs(mdir, mode=0o700, exist_ok=True)
    fp = os.path.join(mdir, "%s.json" % rec["id"])
    tmp = "%s.tmp.%d" % (fp, os.getpid())
    data = {k: v for k, v in rec.items() if not k.startswith("_")}
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2)
        f.write("\n")
    os.chmod(tmp, 0o600)
    os.replace(tmp, fp)
    return fp


def _delete_meta(root, wt_path):
    meta = _load_all_meta(root).get(_real(wt_path))
    if meta and meta.get("_meta_file"):
        try:
            os.unlink(meta["_meta_file"])
        except OSError:
            pass


def _repo_meta_path(root, repo_root):
    h = hashlib.sha1(_real(repo_root).encode("utf-8")).hexdigest()[:12]
    return os.path.join(_meta_dir(root), "repo-%s.json" % h)


def _load_last_merge(root, repo_root):
    fp = _repo_meta_path(root, repo_root)
    try:
        with open(fp, encoding="utf-8") as f:
            d = json.load(f)
        if isinstance(d, dict) and d.get("pre_sha") and d.get("post_sha"):
            return d
    except (OSError, ValueError):
        pass
    return None


def _save_last_merge(root, repo_root, data):
    mdir = _meta_dir(root)
    os.makedirs(mdir, mode=0o700, exist_ok=True)
    fp = _repo_meta_path(root, repo_root)
    tmp = "%s.tmp.%d" % (fp, os.getpid())
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2)
        f.write("\n")
    os.chmod(tmp, 0o600)
    os.replace(tmp, fp)
    return fp


def _clear_last_merge(root, repo_root):
    fp = _repo_meta_path(root, repo_root)
    try:
        os.unlink(fp)
    except OSError:
        pass


def _full_head_sha(cwd):
    r = _git(cwd, "rev-parse", "HEAD", check=False)
    return r.stdout.strip() if r.returncode == 0 else ""


def _upstream_status(cwd):
    r = _git(cwd, "rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{upstream}", check=False)
    if r.returncode != 0 or not r.stdout.strip():
        return "", 0, 0
    upstream = r.stdout.strip()
    ahead, behind = _ahead_behind(cwd, upstream, "HEAD")
    return upstream, ahead, behind


def _tail_bytes(text, max_bytes):
    raw = text.encode("utf-8", errors="replace")
    if len(raw) <= max_bytes:
        return text
    return raw[-max_bytes:].decode("utf-8", errors="ignore")


def detect_verify_cmd(repo_root, env=None):
    """Auto-detect a project verification/test command for repo_root."""
    if not repo_root or not os.path.isdir(repo_root):
        return ""
    rr = _real(repo_root)

    # Override file: .swarmbox-check (first non-comment non-empty line)
    override_file = os.path.join(rr, ".swarmbox-check")
    if os.path.isfile(override_file):
        try:
            with open(override_file, encoding="utf-8", errors="replace") as f:
                for raw in f:
                    ln = raw.strip()
                    if ln and not ln.startswith("#"):
                        return ln
        except OSError:
            pass

    # a) Makefile with test: or check: target
    makefile = os.path.join(rr, "Makefile")
    if os.path.isfile(makefile):
        try:
            with open(makefile, encoding="utf-8", errors="replace") as f:
                mk = f.read(65536)
            if re.search(r"^test\s*:(?!=)", mk, re.M):
                return "make test"
            if re.search(r"^check\s*:(?!=)", mk, re.M):
                return "make check"
        except OSError:
            pass

    # b) package.json with scripts.test (ignoring npm init default placeholder)
    pkg_json = os.path.join(rr, "package.json")
    if os.path.isfile(pkg_json):
        try:
            with open(pkg_json, encoding="utf-8", errors="replace") as f:
                pkg = json.load(f)
            if isinstance(pkg, dict):
                scripts = pkg.get("scripts")
                if isinstance(scripts, dict):
                    t = str(scripts.get("test") or "").strip()
                    if t and "no test specified" not in t:
                        return "npm test"
        except (OSError, ValueError):
            pass

    # c) pyproject.toml, pytest.ini, or tests/ dir with .py files
    has_py_tests = (
        os.path.isfile(os.path.join(rr, "pyproject.toml"))
        or os.path.isfile(os.path.join(rr, "pytest.ini"))
    )
    if not has_py_tests:
        tests_dir = os.path.join(rr, "tests")
        if os.path.isdir(tests_dir):
            for _, _, filenames in os.walk(tests_dir):
                if any(fn.endswith(".py") for fn in filenames):
                    has_py_tests = True
                    break
    if has_py_tests:
        path_env = (env.get("PATH") if isinstance(env, dict) else None)
        return "pytest" if shutil.which("pytest", path=path_env) else "python3 -m unittest"

    # d) Cargo.toml
    if os.path.isfile(os.path.join(rr, "Cargo.toml")):
        return "cargo test"

    # e) go.mod
    if os.path.isfile(os.path.join(rr, "go.mod")):
        return "go test ./..."

    return ""


def _is_under(path, root):
    rp, rr = _real(path), _real(root)
    return rp == rr or rp.startswith(rr + os.sep)


def _current_branch(cwd):
    r = _git(cwd, "symbolic-ref", "--quiet", "--short", "HEAD", check=False)
    if r.returncode == 0 and r.stdout.strip():
        return r.stdout.strip()
    return ""


def _registered_worktrees(cwd):
    """The real paths of every worktree git knows for the repository at cwd (its main checkout included)."""
    r = _git(cwd, "worktree", "list", "--porcelain", check=False)
    return {_real(ln[len("worktree "):]) for ln in (r.stdout.splitlines() if r.returncode == 0 else []) if ln.startswith("worktree ")}


NESTED_SCAN_MAX = 2000


def _only_worktrees(path, wts, budget):
    """True when path is a registered worktree, or a folder that holds nothing but them (folders of them, at any depth): what an
    agent's own worktrees inside the repository look like (Claude Code's .claude/worktrees/agent-*), never work of the repository.
    budget (a one-item list) bounds the walk: a folder too big to look through is not called one."""
    rp = _real(path)
    if rp in wts:
        return True
    if os.path.islink(path) or not os.path.isdir(path):
        return False
    try:
        entries = list(os.scandir(path))
    except OSError:
        return False
    if not entries:
        return False
    for e in entries:
        budget[0] -= 1
        if budget[0] < 0 or not _only_worktrees(e.path, wts, budget):
            return False
    return True


def _status_parts(cwd, upstream=False):
    """One `git status --porcelain=v2 --branch` of the checkout at cwd: its branch, the paths with a change git tracks (staged,
    modified, deleted, renamed, unmerged), the untracked paths as git lists them (a wholly untracked folder is one entry, ending in
    "/"), and with upstream=True the upstream and the counts against it (`# branch.ab +A -B`, only while the upstream exists).
    An untracked folder that holds only worktrees of the repository is left out: nested worktrees are nobody's uncommitted work.
    None when git status fails."""
    # no optional lock: a look never stands in the way of an agent that commits at that moment
    args = ["--no-optional-locks", "-c", "core.quotePath=false", "status", "--porcelain=v2", "--branch"] + ([] if upstream else ["--no-ahead-behind"])
    r = _git(cwd, *args, check=False)
    if r.returncode != 0:
        return None
    head, up, ab = None, "", None
    tracked, untracked = [], []
    for ln in r.stdout.splitlines():
        if ln.startswith("# branch.head "):
            head = ln[len("# branch.head "):].strip()
        elif ln.startswith("# branch.upstream "):
            up = ln[len("# branch.upstream "):].strip()
        elif ln.startswith("# branch.ab "):
            ab = ln[len("# branch.ab "):].split()
        elif ln.startswith("? "):
            untracked.append(ln[2:])
        elif ln.strip() and not ln.startswith("#"):
            # "1 XY sub mH mI mW hH hI path", "2 ... path<TAB>orig", "u ... path": the path is the last field before any tab
            tracked.append(ln.split("\t", 1)[0].split(" ", 8 if ln.startswith("1 ") else 9 if ln.startswith("2 ") else 10)[-1])
    if untracked:
        wts = _registered_worktrees(cwd)
        if len(wts) > 1:
            budget = [NESTED_SCAN_MAX]
            untracked = [u for u in untracked
                         if u.startswith('"') or not _only_worktrees(os.path.join(cwd, u.rstrip("/")), wts, budget)]
    if head is None or head == "(detached)":
        head = _current_branch(cwd)       # detached: "" (and a branch really named "(detached)" is still found)
    ahead = behind = 0
    if not upstream or not up or not ab:
        up = ""                           # no upstream, or one whose branch is gone: as `rev-parse @{upstream}` fails
    else:
        try:
            ahead, behind = int(ab[0].lstrip("+")), int(ab[1].lstrip("-"))
        except (ValueError, IndexError):
            up, ahead, behind = _upstream_status(cwd)
    return {"branch": head, "tracked": tracked, "untracked": untracked, "upstream": up, "ahead": ahead, "behind": behind}


def _status_summary(cwd, upstream=False):
    """(branch, dirty count, upstream, ahead, behind): _status_parts in short, the dirty count every tracked change and every
    untracked path but nested worktrees."""
    parts = _status_parts(cwd, upstream=upstream)
    if parts is None:
        return (_current_branch(cwd), 0) + (_upstream_status(cwd) if upstream else ("", 0, 0))
    return (parts["branch"], len(parts["tracked"]) + len(parts["untracked"]), parts["upstream"], parts["ahead"], parts["behind"])


def _main_changes(repo_root):
    """(tracked, untracked) paths of the main checkout. Only a tracked change stops a merge, pull, push or undo there: an untracked
    file stays where it is through all of them, unless one of them would write a file at its path (_untracked_in_the_way)."""
    parts = _status_parts(repo_root)
    if parts is None:
        return [], []
    return parts["tracked"], parts["untracked"]


def _untracked_in_the_way(untracked, paths):
    """The untracked paths (a folder ends in "/") that a change writing `paths` would overwrite, or a file in a folder of them."""
    hit = []
    for u in untracked:
        for p in paths:
            if p == u or p.startswith(u if u.endswith("/") else u + "/"):
                hit.append(u.rstrip("/"))
                break
    return hit


def _changed_paths(repo_root, from_ref, to_ref, diff_filter="A"):
    """The paths `git diff --diff-filter` names between two refs (A: those to_ref adds), renames as a delete and an add."""
    r = _git(repo_root, "-c", "core.quotePath=false", "diff", "--name-only", "--no-renames", "--diff-filter=" + diff_filter,
             from_ref, to_ref, check=False)
    return [ln for ln in r.stdout.splitlines() if ln] if r.returncode == 0 else []


def _refuse_untracked_in_the_way(repo_root, untracked, from_ref, to_ref, what, diff_filter="A"):
    if not untracked:
        return
    hit = _untracked_in_the_way(untracked, _changed_paths(repo_root, from_ref, to_ref, diff_filter))
    if hit:
        raise WorktreeError(
            "untracked_in_the_way",
            "%s would overwrite untracked %s in the main checkout: %s; move or delete %s first"
            % (what, "file" if len(hit) == 1 else "files", ", ".join(hit[:10]), "it" if len(hit) == 1 else "them"),
            {"files": hit[:20]},
        )


def _branch_and_dirty(cwd):
    return _status_summary(cwd)[:2]


def _head_sha(cwd):
    r = _git(cwd, "rev-parse", "--short", "HEAD", check=False)
    return r.stdout.strip() if r.returncode == 0 else ""


def _default_base(repo_root):
    cur = _current_branch(repo_root)
    if cur:
        return cur
    for cand in ("main", "master"):
        r = _git(repo_root, "show-ref", "--verify", "--quiet", "refs/heads/" + cand, check=False)
        if r.returncode == 0:
            return cand
    return "HEAD"


def _new_base(repo_root, start_sha):
    """The base a new worktree stores: the repository's branch (its checked-out one, else main or master), else the commit it starts
    from. Never the literal HEAD, which would follow whatever the main checkout points at later."""
    b = _default_base(repo_root)
    return b if b != "HEAD" else start_sha


def _mergeable_base(repo_root, candidate, start_sha, skip=()):
    """candidate when the Studio can merge into it (it exists and no linked worktree, other than those in skip, has it checked out:
    a merge runs in the main checkout, which git will not switch to a branch held elsewhere), else the repository's branch."""
    if candidate and _base_exists(repo_root, candidate) and not _checked_out_elsewhere(repo_root, candidate, (repo_root,) + tuple(skip)):
        return candidate
    return _new_base(repo_root, start_sha)


def _noted_base(repo_root, branch):
    """The branch this one was made from, where a program that made it wrote it down (branch.<name>.<...>merge-base in git's config, as gh and
    editors do); '' when nobody did. A branch of a remote is read as the local one of that name, where a merge can go."""
    if not branch:
        return ""
    r = _git(repo_root, "config", "--get-regexp", r"^branch\..*merge-base$", check=False)
    for ln in r.stdout.splitlines() if r.returncode == 0 else []:
        key, _, value = ln.partition(" ")
        if key.rpartition(".")[0] != "branch." + branch or not value.strip():
            continue
        name = re.sub(r"^refs/(heads|remotes)/", "", value.strip())
        for cand in (name.partition("/")[2], name):
            if cand and cand != branch and _git(repo_root, "show-ref", "--verify", "--quiet", "refs/heads/" + cand, check=False).returncode == 0:
                return cand
        if not name.startswith("-") and _base_exists(repo_root, name):
            return name
    return ""


def _created_from(wt_path, branch):
    """The commit a worktree's branch was made at (the first entry of its reflog), else its fork point: what an old record's literal
    base HEAD meant when the worktree was made."""
    if branch:
        r = _git(wt_path, "reflog", "--format=%H", "refs/heads/" + branch, "--", check=False)
        shas = r.stdout.split() if r.returncode == 0 else []
        if shas:
            return shas[-1]
    return _full_head_sha(wt_path)


def _base_exists(cwd, base_ref):
    return bool(base_ref) and _git(cwd, "rev-parse", "--verify", "--quiet", base_ref + "^{commit}", check=False).returncode == 0


def inspect_dir(target, env=None):
    """Inspect a directory for Git repository & worktree membership."""
    if not target or not os.path.isdir(os.path.expanduser(str(target))):
        return {"is_git": False, "path": str(target or "")}
    cwd = _real(target)
    # one git call for the three paths and the short HEAD (one line each, in this order). Outside a work tree it prints nothing;
    # with no commit yet the three paths are printed and HEAD fails (exit 128), as `rev-parse --short HEAD` alone would.
    rp = _git(cwd, "rev-parse", "--path-format=absolute", "--show-toplevel", "--git-common-dir", "--git-dir", "--short", "HEAD", check=False)
    lines = rp.stdout.splitlines()
    if not ((rp.returncode == 0 and len(lines) == 4) or (rp.returncode != 0 and len(lines) == 3)) or not lines[0].strip():
        return {"is_git": False, "path": cwd}
    head = lines[3].strip() if rp.returncode == 0 else ""
    wt_path = _real(lines[0].strip())
    common_abs = _real(lines[1].strip()) if lines[1].strip() else ""
    git_abs = _real(lines[2].strip()) if lines[2].strip() else ""
    is_wt = bool(common_abs and git_abs and common_abs != git_abs)
    # Main repository root is the parent of common .git dir when in a linked worktree
    repo_root = _real(os.path.dirname(common_abs)) if is_wt and os.path.basename(common_abs) == ".git" else wt_path
    repo_name = os.path.basename(repo_root) or "repo"
    branch, dirty_n = _branch_and_dirty(wt_path)
    root = worktree_root(env)
    meta = _load_all_meta(root).get(wt_path)
    managed = bool(meta) or (is_wt and _is_under(wt_path, root))
    base = (meta or {}).get("base") or ((_noted_base(repo_root, branch) or _default_base(repo_root)) if is_wt else branch)
    if meta and base == "HEAD" and is_wt:
        # a record made from a detached source stored the literal HEAD: it meant the commit the worktree started from
        base = _created_from(wt_path, branch) or base
        if base != "HEAD":
            try:
                _save_meta(root, {**meta, "base": base})
            except OSError:
                pass
    return {
        "is_git": True,
        "path": cwd,
        "worktree_path": wt_path,
        "repo_root": repo_root,
        "repo_name": repo_name,
        "is_worktree": is_wt,
        "managed": managed,
        "outside": is_wt and not _is_under(wt_path, root),
        "branch": branch,
        "base": base,
        "head": head,
        "dirty": dirty_n > 0,
        "uncommitted_count": dirty_n,
        "id": (meta or {}).get("id", ""),
    }


def _copy_local_files(src_root, dst_root, copy_env=True):
    """Copy root .env* files (mode 0600, <= 64 KiB) and optional .swarmbox-worktree entries."""
    copied = []
    src_real = _real(src_root)
    dst_real = _real(dst_root)

    def copy_one(rel_path):
        rel = rel_path.strip().lstrip("/")
        if not rel or ".." in rel.split("/") or rel.startswith(".git"):
            return
        sp = os.path.join(src_real, rel)
        dp = os.path.join(dst_real, rel)
        if not os.path.isfile(sp) or os.path.islink(sp):
            return
        if not _is_under(sp, src_real):
            return
        if os.path.exists(dp):
            return
        try:
            st = os.stat(sp)
            if st.st_size > MAX_ENV_BYTES:
                return
            os.makedirs(os.path.dirname(dp), exist_ok=True)
            shutil.copyfile(sp, dp)
            os.chmod(dp, 0o600 if os.path.basename(rel).startswith(".env") else (st.st_mode & 0o777))
            copied.append(rel)
        except OSError:
            pass

    if copy_env:
        try:
            for name in sorted(os.listdir(src_real)):
                if (name == ".env" or name.startswith(".env.")) and name not in SKIP_ENV_NAMES:
                    copy_one(name)
        except OSError:
            pass

    manifest = os.path.join(src_real, ".swarmbox-worktree")
    if os.path.isfile(manifest) and not os.path.islink(manifest):
        try:
            with open(manifest, encoding="utf-8") as f:
                for raw in f:
                    ln = raw.split("#", 1)[0].strip()
                    if ln:
                        copy_one(ln)
        except OSError:
            pass
    return copied


def _adopt_stacks(source_wt, wt_path, env=None):
    """The stacks of a new worktree (docs/stacks-design.md): `swarmbox-stack adopt` trusts every project that is trusted in the source
    checkout with the same environment files. Only run when the worktree has an .envrc; best effort, never a reason to fail."""
    r = _git(wt_path, "ls-files", "-z", "--", ".envrc", "*/.envrc", check=False)
    if r.returncode != 0 or ".envrc" not in r.stdout:
        return []
    e = dict(os.environ if env is None else env)
    prog = e.get("SWARMBOX_WORKTREE_STACK_BIN") or shutil.which("swarmbox-stack", path=e.get("PATH"))
    if not prog:
        return []
    try:
        out = subprocess.run([prog, "adopt", source_wt, wt_path], env=e, capture_output=True, text=True, timeout=120)
        return json.loads(out.stdout or "{}").get("projects", []) if out.returncode == 0 else []
    except (OSError, ValueError, subprocess.SubprocessError):
        return []


@contextlib.contextmanager
def _one_at_a_time(repo_root):
    """Hold the repository while git adds a worktree: git reads the records of the others, and dies on one another git is still writing
    ("failed to read .git/worktrees/x/commondir"). The lock is of the folder itself, so it leaves no file."""
    fd = os.open(repo_root, os.O_RDONLY)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX)
        yield
    finally:
        os.close(fd)


def create_worktree(target_dir, base=None, branch=None, copy_env=None, env=None):
    """Create a new isolated Git worktree from target_dir's current HEAD (or explicit base)."""
    info = inspect_dir(target_dir, env=env)
    if not info.get("is_git"):
        raise WorktreeError("not_a_git_repo", "directory is not inside a git repository: %s" % target_dir)
    if not info.get("head"):
        raise WorktreeError("no_commits", "repository has no commits yet; make an initial commit first")

    repo_root = info["repo_root"]
    source_wt = info["worktree_path"]
    repo_name = info["repo_name"]
    start_point = (base or "").strip() or "HEAD"

    # Verify start_point resolves to a commit
    chk = _git(source_wt, "rev-parse", "--verify", start_point + "^{commit}", check=False)
    if chk.returncode != 0:
        raise WorktreeError("bad_base", "cannot resolve base ref %r" % start_point)
    # a detached source has no branch to merge back into: the default branch if there is one, else the commit it starts from.
    # A source that is itself a linked worktree (an agent's) holds its branch, so a merge into it could never run: the new worktree
    # merges where the source would (its base), else into the repository's branch.
    start_sha = chk.stdout.strip()
    if (base or "").strip():
        base_ref = base.strip()
    elif info.get("is_worktree"):
        base_ref = _mergeable_base(repo_root, info.get("base"), start_sha)
    else:
        base_ref = info["branch"] or _new_base(repo_root, start_sha)

    root = worktree_root(env)
    repo_dir = os.path.join(root, _slug(repo_name, "repo", 32))
    os.makedirs(repo_dir, mode=0o700, exist_ok=True)

    wt_id = None
    wt_branch = None
    wt_path = None
    for _ in range(12):
        tok = secrets.token_hex(2)
        cand_id = "wt-" + tok
        cand_branch = branch.strip() if branch else ("sb/" + cand_id)
        if not re.fullmatch(r"[A-Za-z0-9._/-]{1,64}", cand_branch) or ".." in cand_branch or cand_branch.startswith("-"):
            raise WorktreeError("bad_arg", "invalid branch name: %r" % cand_branch)
        cand_path = os.path.join(repo_dir, _slug(cand_branch.replace("/", "-"), cand_id, 36))
        if os.path.exists(cand_path):
            if branch:
                cand_path = "%s-%s" % (cand_path, tok)
            else:
                continue
        ref_chk = _git(repo_root, "show-ref", "--verify", "--quiet", "refs/heads/" + cand_branch, check=False)
        if ref_chk.returncode == 0:
            if branch:
                raise WorktreeError("branch_exists", "branch already exists: %s" % cand_branch)
            continue
        wt_id, wt_branch, wt_path = cand_id, cand_branch, cand_path
        break
    if not wt_path:
        raise WorktreeError("git_error", "could not allocate unique worktree path")

    with _one_at_a_time(repo_root):
        _git(source_wt, "worktree", "add", "-b", wt_branch, wt_path, start_point)

    prefs = read_prefs(env)
    do_copy = prefs["copy_env"] if copy_env is None else bool(copy_env)
    copied = _copy_local_files(source_wt, wt_path, copy_env=do_copy)

    rec = {
        "id": wt_id,
        "path": _real(wt_path),
        "repo_root": repo_root,
        "repo_name": repo_name,
        "branch": wt_branch,
        "base": base_ref,
        "created_at": int(time.time()),
    }
    _save_meta(root, rec)
    # Started from a folder inside the checkout (a part of a repository, such as mobile/): the same folder in the new worktree is
    # where its agent starts.
    sub = os.path.relpath(_real(target_dir), _real(source_wt))
    start = _real(wt_path)
    if sub != "." and not sub.startswith("..") and os.path.isdir(os.path.join(wt_path, sub)):
        start = _real(os.path.join(wt_path, sub))
    return {
        "ok": True,
        **rec,
        "start_path": start,
        "copied_files": copied,
        "uncommitted_in_source": bool(info.get("dirty")),
        "stacks": _adopt_stacks(source_wt, wt_path, env),
    }


def _merge_dry_run(repo_root, base_ref, branch):
    """Run in-memory `git merge-tree --write-tree` to detect conflicts without touching working trees."""
    r = _git(repo_root, "merge-tree", "--write-tree", "--name-only", base_ref, branch, check=False)
    if r.returncode == 0:
        return True, []
    # Output format when conflicted: tree oid, blank or conflict filenames, then informational lines
    files = []
    lines = r.stdout.splitlines()
    for ln in lines[1:]:
        s = ln.strip()
        if not s:
            break
        if s not in files:
            files.append(s)
    # Fallback parse for "CONFLICT (...): ... in <file>"
    if not files:
        for ln in lines:
            m = re.search(r"CONFLICT \([^)]+\):.*\bin\s+(.+)$", ln)
            if m:
                fn = m.group(1).strip()
                if fn not in files:
                    files.append(fn)
    return False, files[:20]


def _ahead_behind(repo_root, base_ref, branch):
    r = _git(repo_root, "rev-list", "--left-right", "--count", "%s...%s" % (base_ref, branch), check=False)
    if r.returncode != 0:
        return 0, 0
    parts = r.stdout.strip().split()
    if len(parts) != 2:
        return 0, 0
    try:
        return int(parts[1]), int(parts[0])  # ahead (right), behind (left)
    except ValueError:
        return 0, 0


def _collect_commits(cwd, base_ref, target_ref, limit=12):
    r = _git(
        cwd,
        "log",
        "--format=%h%x1f%s%x1f%cr%x1f%ct%x1f%an",
        "-n",
        str(limit),
        "%s..%s" % (base_ref, target_ref),
        check=False,
    )
    if r.returncode != 0 or not r.stdout:
        return []
    out = []
    for ln in r.stdout.splitlines():
        if not ln:
            continue
        parts = ln.split("\x1f", 4)
        if len(parts) == 5:
            # rel_time is git's words (English); time (epoch seconds) lets a page say it in its own language
            out.append({"sha": parts[0], "subject": parts[1], "rel_time": parts[2], "time": int(parts[3]) if parts[3].isdigit() else None,
                        "author": parts[4]})
    return out


def _collect_diff_files(cwd, base_ref, target_ref, limit=30):
    rng = "%s...%s" % (base_ref, target_ref)
    ns = _git(cwd, "diff", "--name-status", "-z", rng, check=False)
    st_map = {}
    order = []
    if ns.returncode == 0 and ns.stdout:
        toks = ns.stdout.split("\0")
        i = 0
        n = len(toks)
        while i < n:
            code = toks[i]
            if not code:
                i += 1
                continue
            ch = code[0]
            if ch in ("R", "C"):
                if i + 2 < n:
                    path = toks[i + 2]
                    st_map[path] = ch
                    order.append(path)
                i += 3
            else:
                if i + 1 < n:
                    path = toks[i + 1]
                    st_map[path] = ch
                    order.append(path)
                i += 2

    nm = _git(cwd, "diff", "--numstat", "-z", rng, check=False)
    num_map = {}
    if nm.returncode == 0 and nm.stdout:
        toks = nm.stdout.split("\0")
        i = 0
        n = len(toks)
        while i < n:
            tok = toks[i]
            if not tok:
                i += 1
                continue
            parts = tok.split("\t", 2)
            if len(parts) != 3:
                i += 1
                continue
            added = int(parts[0]) if parts[0].isdigit() else 0
            deleted = int(parts[1]) if parts[1].isdigit() else 0
            if parts[2] == "":
                path = toks[i + 2] if i + 2 < n else (toks[i + 1] if i + 1 < n else "")
                i += 3
            else:
                path = parts[2]
                i += 1
            if path:
                num_map[path] = (added, deleted)
                if path not in st_map:
                    st_map[path] = "M"
                    order.append(path)

    entries = []
    total_added = 0
    total_deleted = 0
    for path in order:
        added, deleted = num_map.get(path, (0, 0))
        total_added += added
        total_deleted += deleted
        entries.append({
            "path": path,
            "status": st_map.get(path, "M"),
            "added": added,
            "deleted": deleted,
        })
    diff_stat = {
        "files": len(entries),
        "insertions": total_added,
        "deletions": total_deleted,
    }
    return entries[:limit], diff_stat


def status_worktree(target_path, base=None, env=None, commits_limit=12, files_limit=30):
    """Return full status of a worktree, including in-memory mergeability check. The mobile app's worktree screen asks for
    longer lists (--commits 50 --files 100) than the Studio's popover."""
    info = inspect_dir(target_path, env=env)
    if not info.get("is_git") or not info.get("is_worktree"):
        raise WorktreeError("not_a_worktree", "path is not a linked git worktree: %s" % target_path)
    wt_path = info["worktree_path"]
    repo_root = info["repo_root"]
    branch = info["branch"]
    base_ref = (base or "").strip() or info["base"] or _default_base(repo_root)
    target_ref = branch or "HEAD"
    mp = _status_parts(repo_root, upstream=True) or {"branch": _current_branch(repo_root), "tracked": [], "untracked": [],
                                                       "upstream": "", "ahead": 0, "behind": 0}
    main_branch, main_upstream, main_ahead_origin, main_behind_origin = mp["branch"], mp["upstream"], mp["ahead"], mp["behind"]
    # a base that was deleted or renamed: nothing can be counted against it (0/0 would read as "nothing to merge")
    base_missing = not _base_exists(wt_path, base_ref)
    ahead, behind = (0, 0) if base_missing else _ahead_behind(wt_path, base_ref, target_ref)
    landed = ahead > 0 and _changes_landed(repo_root, base_ref, target_ref)
    landed_in = base_ref if landed else ""
    if landed:
        ahead = 0                          # squash-merged (or cherry-picked): its changes are in the base, nothing is left to merge
    elif ahead > 0 and main_branch and main_branch != base_ref:
        # based on another branch (an agent's worktree it was started from) but already in the main checkout's branch, or in its
        # upstream: nothing would be lost, so it closes and is removed like one merged into its base
        for ref in (main_branch, main_upstream):
            if ref and _changes_landed(repo_root, ref, target_ref):
                landed, landed_in, ahead = True, ref, 0
                break
    # merged upstream (a pull request, or main pushed from elsewhere) while the local base is behind: its changes are all in the
    # base's upstream. Merging into the local base would then fork it from its upstream; pulling the base is what lands it.
    base_upstream = "" if base_missing else _upstream_of(repo_root, base_ref)
    landed_upstream = bool(ahead > 0 and base_upstream and _changes_landed(repo_root, base_upstream, target_ref))
    can_merge = True
    conflict_files = []
    merge_block = None                     # why Merge is not offered, as a code the Studio words: {"code": ..., ...}
    if base_missing:
        merge_block = {"code": "base_missing", "base": base_ref}
    elif not branch:
        merge_block = {"code": "detached_head", "head": info["head"]}
    else:
        holder = _checked_out_elsewhere(repo_root, base_ref, (repo_root, wt_path))
        if holder:
            merge_block = {"code": "base_checked_out_elsewhere", "base": base_ref, "worktree": holder}
    if merge_block:
        can_merge = False
    elif ahead > 0:
        can_merge, conflict_files = _merge_dry_run(repo_root, base_ref, branch)
    commits = _collect_commits(wt_path, base_ref, target_ref, limit=commits_limit) if ahead > 0 else []
    files, diff_stat = _collect_diff_files(wt_path, base_ref, target_ref, limit=files_limit) if ahead > 0 else ([], {"files": 0, "insertions": 0, "deletions": 0})
    verify_cmd = detect_verify_cmd(repo_root, env=env)
    empty = (not info["dirty"]) and ahead == 0 and not base_missing
    return {
        "ok": True,
        "id": info["id"],
        "path": wt_path,
        "repo_root": repo_root,
        "repo_name": info["repo_name"],
        "branch": branch,
        "base": base_ref,
        "head": info["head"],
        "managed": info["managed"],
        "outside": info["outside"],
        "dirty": info["dirty"],
        "uncommitted_count": info["uncommitted_count"],
        "ahead": ahead,
        "behind": behind,
        "main_dirty": len(mp["tracked"]) > 0,
        "main_uncommitted_count": len(mp["tracked"]),
        "main_untracked_count": len(mp["untracked"]),
        "main_branch": main_branch,
        "main_upstream": main_upstream,
        "main_ahead_origin": main_ahead_origin,
        "main_behind_origin": main_behind_origin,
        "can_merge": can_merge,
        "merge_block": merge_block,
        "base_missing": base_missing,
        "landed": landed,
        "landed_in": landed_in,
        "base_upstream": base_upstream,
        "landed_upstream": landed_upstream,
        "conflict_files": conflict_files,
        "commits": commits,
        "files": files,
        "diff_stat": diff_stat,
        "verify_cmd": verify_cmd,
        "empty": empty,
    }


def _upstream_of(repo_root, branch):
    """The upstream of a local branch ("origin/main"), or "" when it has none or it is gone."""
    r = _git(repo_root, "rev-parse", "--abbrev-ref", "--symbolic-full-name", branch + "@{upstream}", check=False)
    up = r.stdout.strip() if r.returncode == 0 else ""
    return up if up and _base_exists(repo_root, up) else ""


def _changes_landed(repo_root, base_ref, target_ref):
    """True when merging target into base would change nothing: its commits were squash-merged or cherry-picked into the base."""
    r = _git(repo_root, "merge-tree", "--write-tree", base_ref, target_ref, check=False)
    tree = r.stdout.split("\n", 1)[0].strip() if r.returncode == 0 else ""
    b = _git(repo_root, "rev-parse", base_ref + "^{tree}", check=False)
    return bool(tree) and b.returncode == 0 and tree == b.stdout.strip()


def _checked_out_elsewhere(repo_root, branch, skip):
    """The path of a worktree, other than those in skip, that has branch checked out ("" when none): git will not let the main
    checkout switch to it, so a merge into it cannot run there."""
    r = _git(repo_root, "worktree", "list", "--porcelain", check=False)
    skip = {_real(p) for p in skip}
    path = ""
    for ln in r.stdout.splitlines() if r.returncode == 0 else []:
        if ln.startswith("worktree "):
            path = ln[len("worktree "):]
        elif ln == "branch refs/heads/" + branch and path and _real(path) not in skip:
            return _real(path)
    return ""

# A folder this young under the worktree root may be a worktree being made (`git worktree add` runs before its record is written):
# scan leaves it alone, neither adopted nor called an orphan.
SCAN_MIN_AGE = 60.0


def _managed_dirs(root):
    """The folders <root>/<repo>/<name>, where create_worktree puts worktrees (never .meta, never a link)."""
    out = []
    try:
        repos = sorted(os.listdir(root))
    except OSError:
        return out
    for r in repos:
        rdir = os.path.join(root, r)
        if r.startswith(".") or os.path.islink(rdir) or not os.path.isdir(rdir):
            continue
        try:
            names = sorted(os.listdir(rdir))
        except OSError:
            continue
        for n in names:
            d = os.path.join(rdir, n)
            if not os.path.islink(d) and os.path.isdir(d):
                out.append(d)
    return out


def _worktree_top(d):
    """(top, repo_root) when d is the top of a linked worktree git knows, else None: one rev-parse, no status."""
    r = _git(d, "rev-parse", "--path-format=absolute", "--show-toplevel", "--git-common-dir", "--git-dir", check=False)
    lines = [ln.strip() for ln in r.stdout.splitlines()]
    if r.returncode != 0 or len(lines) != 3 or not all(lines):
        return None
    top, common, gitdir = _real(lines[0]), _real(lines[1]), _real(lines[2])
    if top != _real(d) or common == gitdir or os.path.basename(common) != ".git":
        return None
    return top, _real(os.path.dirname(common))


def _adopt_meta(root, top, repo_root, meta_ids):
    """The record a worktree under the root lost (or never had): what create_worktree would have written. Its id is the one its
    folder name carries (sb-wt-1a2b: wt-1a2b) when that id is free, else one made from its path."""
    m = re.fullmatch(r"sb-(wt-[0-9a-f]{4,8})", os.path.basename(top))
    wt_id = m.group(1) if m and m.group(1) not in meta_ids else "wt-" + hashlib.sha1(top.encode()).hexdigest()[:8]
    try:
        created = int(os.stat(top).st_mtime)
    except OSError:
        created = int(time.time())
    rec = {
        "id": wt_id,
        "path": top,
        "repo_root": repo_root,
        "repo_name": os.path.basename(repo_root) or "repo",
        "branch": _current_branch(top),
        "base": _noted_base(repo_root, _current_branch(top)) or _new_base(repo_root, _full_head_sha(top)),
        "created_at": created,
        "adopted": True,
    }
    _save_meta(root, rec)
    meta_ids.add(wt_id)
    return rec


def _start_onto(path, repo_root, onto):
    """A worktree nobody worked in yet begins at another branch. Refused when something in it would be lost."""
    if onto.startswith("-") or not _base_exists(repo_root, onto):
        raise WorktreeError("bad_base", "cannot resolve base ref %r" % onto)
    branch = _current_branch(path)
    own = _git(path, "rev-list", "--count", "HEAD", "--not", *(["--exclude=" + branch] if branch else []), "--branches", "--remotes", check=False)
    if (_status_parts(path) or {"tracked": ["?"]})["tracked"] or own.returncode != 0 or own.stdout.strip() != "0":
        raise WorktreeError("not_empty", "there is work in this worktree already: it stays where it began")
    _git(path, "reset", "--hard", onto)


def adopt_worktree(target_path, base=None, env=None, onto=None):
    """A worktree another program made, as if create_worktree had: its record, with the base it was made from. One under the worktree root also gets what
    a new worktree gets from the main checkout; one elsewhere is somebody's own, and only its record is written. One that create_worktree made keeps
    its record. `onto`: nobody worked in it yet, and it begins at this branch, which is its base too."""
    root = worktree_root(env)
    top = _worktree_top(_real(os.path.expanduser(str(target_path))))
    if not top:
        raise WorktreeError("not_a_worktree", "not the folder of a git worktree: %s" % target_path)
    path, repo_root = top
    base_ref = (onto or base or "").strip()
    if base_ref and (base_ref.startswith("-") or not _base_exists(repo_root, base_ref)):
        raise WorktreeError("bad_base", "cannot resolve base ref %r" % base_ref)
    if onto:
        _start_onto(path, repo_root, base_ref)
    meta = _load_all_meta(root)
    rec, stacks = meta.get(path), []
    if not rec:
        rec = _adopt_meta(root, path, repo_root, {m.get("id") for m in meta.values()})
        if _is_under(path, root):
            _copy_local_files(repo_root, path, copy_env=read_prefs(env)["copy_env"])
            stacks = _adopt_stacks(repo_root, path, env)
    if base_ref and rec.get("adopted") and rec.get("base") != base_ref:
        rec = {**rec, "base": base_ref}
        _save_meta(root, rec)
    return {"ok": True, **rec, "branch": _current_branch(path) or rec.get("branch"), "stacks": stacks}


def restore_worktree(target_path, repo, branch, base=None, env=None):
    """A worktree that was cleaned, again in the same folder (an agent knows its conversation by it): from its branch, or from its base when the
    branch went with it. One that is there is left as it is."""
    path, repo_root = _real(target_path), _real(repo)
    if os.path.isdir(path):
        return {"ok": True, "path": path, "restored": False}
    if not os.path.isdir(repo_root):
        raise WorktreeError("not_a_git_repo", "its repository is gone: %s" % repo)
    if not branch or branch.startswith("-"):
        raise WorktreeError("bad_arg", "invalid branch name: %r" % branch)
    _git(repo_root, "worktree", "prune", check=False)
    there = _git(repo_root, "show-ref", "--verify", "--quiet", "refs/heads/" + branch, check=False).returncode == 0
    if not there and (not base or base.startswith("-") or not _base_exists(repo_root, base)):
        raise WorktreeError("base_missing", "neither %s nor the branch it was made from is there any more" % branch, {"base": base or ""})
    os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
    _git(repo_root, "worktree", "add", *([path, branch] if there else ["--no-track", "-b", branch, path, base]))
    root = worktree_root(env)
    if _is_under(path, root):
        rec = _adopt_meta(root, path, repo_root, {m.get("id") for m in _load_all_meta(root).values()})
        if base and _base_exists(repo_root, base):
            _save_meta(root, {**rec, "base": base})
        _copy_local_files(repo_root, path, copy_env=read_prefs(env)["copy_env"])
        _adopt_stacks(repo_root, path, env)
    return {"ok": True, "path": path, "restored": True, "branch": branch}


def scan_worktrees(env=None):
    """Every folder under the worktree root, sorted out: the worktrees git knows (one with no record gets one back, so the Studio
    lists it again) and the orphans, folders git does not know as a worktree (what a removal left, or a worktree whose git entry
    was pruned). The Studio's Stacks page lists the stacks of the former and offers to remove the latter."""
    root = worktree_root(env)
    meta = _load_all_meta(root)
    meta_ids = {m.get("id") for m in meta.values()}
    now = time.time()
    worktrees, orphans, adopted = [], [], []
    for d in _managed_dirs(root):
        rd = _real(d)
        try:
            if now - os.stat(rd).st_mtime < SCAN_MIN_AGE and rd not in meta:
                continue
        except OSError:
            continue
        wt = _worktree_top(rd)
        if not wt:
            orphans.append(rd)
            continue
        if rd not in meta:
            _adopt_meta(root, wt[0], wt[1], meta_ids)
            adopted.append(rd)
        worktrees.append(rd)
    return {"root": _real(root), "worktrees": worktrees, "orphans": orphans, "adopted": adopted}


def _rmtree_writable(path):
    """shutil.rmtree, making a read-only folder writable first (a project's .devenv holds copies from the Nix store, read-only)."""
    def onerror(func, p, exc):
        parent = os.path.dirname(p)
        try:
            os.chmod(parent, os.stat(parent).st_mode | stat.S_IWUSR | stat.S_IXUSR)
            if not os.path.islink(p) and os.path.isdir(p):
                os.chmod(p, os.stat(p).st_mode | stat.S_IRWXU)
        except OSError:
            pass
        func(p)
    if sys.version_info >= (3, 12):
        shutil.rmtree(path, onexc=onerror)
    else:
        shutil.rmtree(path, onerror=onerror)


def remove_orphan(target_path, env=None):
    """Delete an orphan folder of the worktree root (one scan_worktrees calls an orphan, nothing else)."""
    rd = _real(target_path)
    if rd not in scan_worktrees(env)["orphans"]:
        raise WorktreeError("not_an_orphan", "not an orphan folder of the worktree root: %s" % target_path)
    _rmtree_writable(rd)
    _delete_meta(worktree_root(env), rd)
    return {"ok": True, "path": rd}


OUTSIDE_MAX = 50     # of one repository


def _outside_worktrees(repos, root, known):
    """[(path, repo_root)] of the worktrees git knows that are neither under the root nor in `known`, whoever made them. Nothing is written down."""
    out = []
    for rr in sorted({_real(r) for r in repos if r}):
        if os.path.isdir(rr):
            out += [(p, rr) for p in sorted(_registered_worktrees(rr)) if p != rr and p not in known and not _is_under(p, root) and os.path.isdir(p)][:OUTSIDE_MAX]
    return out


def _lines_of(env, name):
    """The folders who runs this for the core says, a line each."""
    e = os.environ if env is None else env
    return [_real(p) for p in (e.get(name) or "").split("\n") if p.startswith("/")]


def list_worktrees(repo_filter=None, env=None):
    """List the worktrees (and optionally filter by repo_root): those of the box, and then those that are elsewhere, of its repositories and of
    SWARMBOX_WORKTREES_REPOS. A worktree under the root that lost its record gets it back first (scan_worktrees), so none is left out."""
    scan_worktrees(env)
    root = worktree_root(env)
    meta_map = _load_all_meta(root)
    filter_real = None
    if repo_filter:
        inf = inspect_dir(repo_filter, env=env)
        filter_real = inf.get("repo_root") if inf.get("is_git") else _real(repo_filter)

    out = []
    for wt_path, meta in sorted(meta_map.items(), key=lambda kv: kv[1].get("created_at", 0)):
        if filter_real and _real(meta.get("repo_root", "")) != filter_real:
            continue
        if not os.path.isdir(wt_path):
            # Prune stale metadata whose folder no longer exists
            _delete_meta(root, wt_path)
            continue
        try:
            st = status_worktree(wt_path, base=meta.get("base"), env=env)
            st["created_at"] = meta.get("created_at", 0)
            out.append(st)
        except WorktreeError:
            continue
    repos = [filter_real] if filter_real else [m.get("repo_root") for m in meta_map.values()] + _lines_of(env, "SWARMBOX_WORKTREES_REPOS")
    for wt_path, _ in _outside_worktrees(repos, root, meta_map):
        try:
            out.append({**status_worktree(wt_path, env=env), "created_at": _last_activity(wt_path)})
        except WorktreeError:
            continue
    return out


def _merge_step(repo_root, pre_sha, hooks, *args):
    """One git step of a merge into the main checkout. When it fails, the checkout goes back to pre_sha (no staged squash, no half
    merge: it was clean before the merge) and the error names the hook that refused it, with the last line it printed."""
    r = _git(repo_root, *args, check=False)
    if r.returncode == 0:
        return r
    _git(repo_root, "reset", "--hard", "--quiet", pre_sha, check=False)
    ran = [h for h in (_hook_path(repo_root, n) for n in hooks) if h]
    if not ran:
        raise WorktreeError(*_git_failure(r.stderr or r.stdout))
    lines = [ln.strip() for ln in (r.stdout + "\n" + r.stderr).splitlines() if ln.strip()]
    said = [ln for ln in lines if not ln.startswith(("hint:", "Squash commit", "Automatic merge", "Not committing merge"))]
    last = (said or lines or ["(no output)"])[-1]
    hook = ", ".join(ran)
    raise WorktreeError("merge_hook_failed", "the %s hook refused the merge: %s" % (hook, last), {"hook": hook, "line": last})


def merge_worktree(target_path, base=None, squash=False, clean=False, env=None):
    """Cleanly merge a worktree branch into its base branch, refusing dirty or conflicted merges."""
    st = status_worktree(target_path, base=base, env=env)
    if st["dirty"]:
        raise WorktreeError(
            "dirty_worktree",
            "worktree has %s; commit them first" % plural(st["uncommitted_count"], "uncommitted change"),
            {"uncommitted_count": st["uncommitted_count"]},
        )
    if st["base_missing"]:
        raise WorktreeError("base_missing", "the base branch %s no longer exists" % st["base"], {"base": st["base"]})
    if not st["branch"]:
        raise WorktreeError("detached_head", "worktree is on a detached HEAD; create a branch before merging")
    if st["ahead"] == 0:
        raise WorktreeError("nothing_to_merge", "worktree branch %s has no commits ahead of %s" % (st["branch"], st["base"]))
    if st["main_dirty"]:
        raise WorktreeError(
            "dirty_base",
            "main repository (%s) has %s; commit or stash there first, or open a PR"
            % (st["repo_name"], plural(st["main_uncommitted_count"], "uncommitted change")),
        )
    if st["landed_upstream"]:
        raise WorktreeError(
            "landed_upstream",
            "%s is already in %s; pull %s instead of merging it again" % (st["branch"], st["base_upstream"], st["base"]),
            {"base": st["base"], "upstream": st["base_upstream"]},
        )
    block = st.get("merge_block") or {}
    if block.get("code") == "base_checked_out_elsewhere":
        raise WorktreeError(
            "base_checked_out_elsewhere",
            "%s is checked out in another worktree (%s); merge there or open a PR" % (st["base"], block["worktree"]),
            {"base": st["base"], "worktree": block["worktree"]},
        )
    if st["main_branch"] != st["base"]:
        raise WorktreeError(
            "base_not_checked_out",
            "main repository is on branch %r, not %r; switch branch there or open a PR"
            % (st["main_branch"] or "HEAD", st["base"]),
        )
    if not st["can_merge"]:
        raise WorktreeError(
            "merge_conflict",
            "merge conflict with %s in: %s" % (st["base"], ", ".join(st["conflict_files"]) or "unknown files"),
            {"conflict_files": st["conflict_files"]},
        )

    repo_root = st["repo_root"]
    branch = st["branch"]
    base_ref = st["base"]
    _refuse_untracked_in_the_way(repo_root, _main_changes(repo_root)[1], base_ref, branch, "the merge of %s" % branch)
    pre_sha = _full_head_sha(repo_root)
    branch_sha = _full_head_sha(st["path"])
    commits_list = [c["subject"] for c in st["commits"]]
    changed_files = [f["path"] for f in st["files"]]
    if squash:
        _merge_step(repo_root, pre_sha, ("pre-commit", "prepare-commit-msg", "commit-msg"), "merge", "--squash", branch)
        _merge_step(repo_root, pre_sha, ("pre-commit", "prepare-commit-msg", "commit-msg"),
                    "commit", "-m", "Merge worktree %s into %s" % (branch, base_ref))
        strategy = "squash"
    else:
        ff = _git(repo_root, "merge", "--ff-only", branch, check=False)
        if ff.returncode == 0:
            strategy = "fast-forward"
        else:
            _merge_step(repo_root, pre_sha, ("pre-merge-commit", "prepare-commit-msg", "commit-msg"), "merge", "--no-edit", branch)
            strategy = "merge"

    post_sha = _full_head_sha(repo_root)
    _save_last_merge(
        worktree_root(env),
        repo_root,
        {
            "pre_sha": pre_sha,
            "post_sha": post_sha,
            "branch": branch,
            "branch_sha": branch_sha,
            "base": base_ref,
            "strategy": strategy,
            "commits": st["ahead"],
            "merged_at": int(time.time()),
        },
    )

    cleaned = False
    clean_error = None
    if clean and not st["outside"]:        # one that is elsewhere is somebody's own: it goes only when it is asked for by itself
        # the merge has landed: a remove git refuses (submodules...) is said beside it, never as a failed merge
        try:
            remove_worktree(st["path"], force=False, keep_branch=False, env=env)
            cleaned = True
        except WorktreeError as e:
            clean_error = {"err": e.code, "msg": e.message}

    return {
        "ok": True,
        "branch": branch,
        "base": base_ref,
        "repo_root": repo_root,
        "strategy": strategy,
        "commits": st["ahead"],
        "pre_sha": pre_sha,
        "post_sha": post_sha,
        "commits_list": commits_list,
        "files": changed_files,
        "cleaned": cleaned,
        "clean_error": clean_error,
    }


def repo_status(repo_dir, env=None):
    """Inspect a repository's main working tree, upstream status, verify cmd, and undo-merge state."""
    info = inspect_dir(repo_dir, env=env)
    if not info.get("is_git"):
        raise WorktreeError("not_a_git_repo", "directory is not inside a git repository: %s" % repo_dir)
    repo_root = info["repo_root"]
    # dirty: a change git tracks, the only kind that stops a merge, pull, push or undo; untracked files are counted apart
    mp = _status_parts(repo_root, upstream=True) or {"branch": _current_branch(repo_root), "tracked": [], "untracked": [],
                                                       "upstream": "", "ahead": 0, "behind": 0}
    branch, upstream, ahead_origin, behind_origin = mp["branch"], mp["upstream"], mp["ahead"], mp["behind"]
    dirty_n = len(mp["tracked"])
    head = _head_sha(repo_root)
    full_head = _full_head_sha(repo_root)
    dirty = dirty_n > 0
    verify_cmd = detect_verify_cmd(repo_root, env=env)
    last_merge = _load_last_merge(worktree_root(env), repo_root)
    can_undo = bool(last_merge and not dirty and full_head and full_head == last_merge.get("post_sha"))
    return {
        "ok": True,
        "repo_root": repo_root,
        "repo_name": info["repo_name"],
        "branch": branch,
        "head": head,
        "dirty": dirty,
        "uncommitted_count": dirty_n,
        "untracked_count": len(mp["untracked"]),
        "upstream": upstream,
        "ahead_origin": ahead_origin,
        "behind_origin": behind_origin,
        "verify_cmd": verify_cmd,
        "can_undo_merge": can_undo,
        "last_merge": last_merge,
    }


def diff_worktree(target_path, base=None, file_path=None, max_bytes=262144, env=None):
    """Return unified diff between base and worktree branch (optionally for a single file)."""
    info = inspect_dir(target_path, env=env)
    if not info.get("is_git") or not info.get("is_worktree"):
        raise WorktreeError("not_a_worktree", "path is not a linked git worktree: %s" % target_path)
    wt_path = info["worktree_path"]
    repo_root = info["repo_root"]
    branch = info["branch"]
    base_ref = (base or "").strip() or info["base"] or _default_base(repo_root)
    target_ref = branch or "HEAD"
    if not _base_exists(wt_path, base_ref):
        raise WorktreeError("base_missing", "the base branch %s no longer exists" % base_ref, {"base": base_ref})
    args = ["diff", "%s...%s" % (base_ref, target_ref)]
    if file_path:
        args.extend(["--", file_path])
    r = _git(wt_path, *args)
    raw = r.stdout or ""
    raw_bytes = raw.encode("utf-8", errors="replace")
    truncated = False
    if max_bytes and len(raw_bytes) > max_bytes:
        raw = raw_bytes[:max_bytes].decode("utf-8", errors="ignore")
        truncated = True
    return {
        "ok": True,
        "branch": branch,
        "base": base_ref,
        "file": file_path or "",
        "diff": raw,
        "truncated": truncated,
    }


_IN_PROGRESS = (("rebase-merge", "rebase"), ("rebase-apply", "rebase"), ("MERGE_HEAD", "merge"), ("CHERRY_PICK_HEAD", "cherry-pick"),
                ("REVERT_HEAD", "revert"), ("BISECT_LOG", "bisect"))


def _operation_in_progress(cwd):
    """The git operation stopped half-way in the worktree at cwd ("rebase", "merge", "cherry-pick", "revert", "bisect"), or ""."""
    r = _git(cwd, "rev-parse", *[a for n, _ in _IN_PROGRESS for a in ("--git-path", n)], check=False)
    paths = r.stdout.splitlines() if r.returncode == 0 else []
    for p, (_, what) in zip(paths, _IN_PROGRESS):
        if os.path.exists(p if os.path.isabs(p) else os.path.join(cwd, p)):
            return what
    return ""


def sync_worktree(target_path, base=None, rebase=False, env=None):
    """Update a clean worktree from its base branch via merge or rebase; aborts cleanly on conflict. Refuses while a rebase, merge,
    cherry-pick, revert or bisect is in progress there, so the only operation it ever aborts is the one it started."""
    busy = _operation_in_progress(target_path)
    if busy:
        raise WorktreeError("operation_in_progress", "a %s is in progress in the worktree; finish or abort it first" % busy,
                            {"operation": busy})
    st = status_worktree(target_path, base=base, env=env)
    if st["base_missing"]:
        raise WorktreeError("base_missing", "the base branch %s no longer exists" % st["base"], {"base": st["base"]})
    if st["dirty"]:
        raise WorktreeError(
            "dirty_worktree",
            "worktree has %s; commit or stash them first" % plural(st["uncommitted_count"], "uncommitted change"),
            {"uncommitted_count": st["uncommitted_count"]},
        )
    wt_path = st["path"]
    base_ref = st["base"]
    branch = st["branch"]
    mode = "rebase" if rebase else "merge"
    if rebase:
        r = _git(wt_path, "rebase", base_ref, check=False)
    else:
        r = _git(wt_path, "merge", "--no-edit", base_ref, check=False)
    if r.returncode != 0:
        cf = _git(wt_path, "diff", "--name-only", "--diff-filter=U", check=False)
        conflict_files = [ln.strip() for ln in cf.stdout.splitlines() if ln.strip()]
        if not conflict_files:
            for ln in (r.stdout + "\n" + r.stderr).splitlines():
                m = re.search(r"CONFLICT \([^)]+\):.*\bin\s+(.+)$", ln)
                if m:
                    fn = m.group(1).strip()
                    if fn not in conflict_files:
                        conflict_files.append(fn)
        left = _operation_in_progress(wt_path)          # none was in progress before: whatever is left is the one sync started
        if left == "rebase":
            _git(wt_path, "rebase", "--abort", check=False)
        elif left == "merge":
            _git(wt_path, "merge", "--abort", check=False)
        if not conflict_files:
            raise WorktreeError(*_git_failure(r.stderr or r.stdout))
        raise WorktreeError(
            "sync_conflict",
            "sync (%s) conflict with %s in: %s" % (mode, base_ref, ", ".join(conflict_files) or "unknown files"),
            {"conflict_files": conflict_files},
        )
    ahead, behind = _ahead_behind(wt_path, base_ref, branch or "HEAD")
    return {
        "ok": True,
        "branch": branch,
        "base": base_ref,
        "mode": mode,
        "ahead": ahead,
        "behind": behind,
    }


def undo_merge(repo_dir, env=None):
    """Safely undo the last recorded SwarmBox merge on repo_root if HEAD hasn't moved and tree is clean."""
    info = inspect_dir(repo_dir, env=env)
    if not info.get("is_git"):
        raise WorktreeError("not_a_git_repo", "directory is not inside a git repository: %s" % repo_dir)
    repo_root = info["repo_root"]
    root = worktree_root(env)
    last_merge = _load_last_merge(root, repo_root)
    if not last_merge:
        raise WorktreeError("undo_unavailable", "no recent merge recorded for %s" % info["repo_name"])
    tracked, untracked = _main_changes(repo_root)
    if tracked:
        raise WorktreeError(
            "dirty_base",
            "main repository (%s) has %s; commit or stash first" % (info["repo_name"], plural(len(tracked), "uncommitted change")),
        )
    full_head = _full_head_sha(repo_root)
    if full_head != last_merge.get("post_sha"):
        raise WorktreeError("undo_unavailable", "HEAD has changed since the last merge; cannot safely undo")
    pre_sha = last_merge["pre_sha"]
    # reset --hard brings back the files the merge deleted: an untracked file made since at one of their paths would be lost
    _refuse_untracked_in_the_way(repo_root, untracked, full_head, pre_sha, "the undo")
    # merge --clean deleted the worktree's branch: put it back at the merged tip first, so the commits are on a branch again
    # before main lets go of them
    branch, tip = last_merge.get("branch", ""), last_merge.get("branch_sha", "")
    if not tip and last_merge.get("strategy") in ("fast-forward", "merge"):     # a record from before branch_sha was kept
        tip = last_merge["post_sha"] + ("^2" if last_merge["strategy"] == "merge" else "")
    restored_branch = ""
    if branch and tip and _git(repo_root, "show-ref", "--verify", "--quiet", "refs/heads/" + branch, check=False).returncode != 0:
        _git(repo_root, "branch", branch, tip)
        restored_branch = branch
    _git(repo_root, "reset", "--hard", pre_sha)
    _clear_last_merge(root, repo_root)
    return {
        "ok": True,
        "repo_root": repo_root,
        "restored_sha": pre_sha,
        "undone_branch": branch,
        "restored_branch": restored_branch,
    }


# One ref of `git push --porcelain`: "<flag>\t<from>:<to>\t<summary>", the flag " " fast-forward, "+" forced, "-" deleted,
# "*" new, "!" rejected, "=" up to date. Porcelain says what happened to each ref in words that are never translated, where the
# human output says "Everything up-to-date" (translated) and nothing at all about a ref that was already there.
_PORCELAIN_REF = re.compile(r"^([ +\-*!=])\t([^\t:]*):([^\t]*)\t(.*)$")


def _short_ref(ref):
    for pre in ("refs/heads/", "refs/tags/"):
        if ref.startswith(pre):
            return ref[len(pre):]
    return ref


def _human_push_line(line):
    """A porcelain ref line as git's own output writes it (" ! [rejected] main -> main (fetch first)"); "Done" goes; else the line."""
    if line == "Done":
        return None
    m = _PORCELAIN_REF.match(line)
    if not m:
        return line
    flag, src, dst, summary = m.groups()
    r = re.match(r"^(.*?)(?: \(([^)]*)\))?$", summary)
    head, why = r.group(1), r.group(2)
    return " %s %s %s -> %s%s" % (flag, head, _short_ref(src), _short_ref(dst), " (%s)" % why if why else "")


class _PushOutput:
    """Turns the porcelain lines of a push stream into git's human lines as they come, and keeps them for _push_outcome. A line is held
    back only while it may still be one (a flag and a tab, or the start of "Done"): progress counters pass at once."""

    def __init__(self):
        self.pending = ""
        self.refs = []

    def _line(self, line):
        m = _PORCELAIN_REF.match(line)
        if m:
            self.refs.append(m.groups())
        out = _human_push_line(line)
        return None if out is None else out + "\n"

    def feed(self, text):
        parts = (self.pending + text).split("\n")
        self.pending = parts.pop()
        out = [x for x in (self._line(ln) for ln in parts) if x is not None]
        p = self.pending
        if p and not (re.match(r"^[ +\-*!=]\t", p) or "Done".startswith(p) or (len(p) == 1 and p in " +-*!=")):
            out.append(p)
            self.pending = ""
        return "".join(out)

    def close(self):
        p, self.pending = self.pending, ""
        if not p:
            return ""
        line = self._line(p)
        return line.rstrip("\n") if line else ""


def _push_outcome(repo_root, refs, branch, ahead, from_sha):
    """What the push did to the branch, from its porcelain ref line: (commits sent, the remote's tip before it, up to date). An up-to-date
    ref sent nothing, even when the local view of the upstream was behind and counted commits ahead (they were pushed from elsewhere)."""
    ref = next((r for r in refs if r[1] == "refs/heads/" + branch), refs[0] if refs else None)
    if not ref:
        return ahead, from_sha, False
    flag, _src, _dst, summary = ref
    if flag == "=":
        return 0, "", True
    if flag in (" ", "+"):
        m = re.match(r"^([0-9a-f]{4,})\.\.\.?([0-9a-f]{4,})", summary)
        if m:
            n = _git(repo_root, "rev-list", "--count", "%s..HEAD" % m.group(1), check=False)
            if n.returncode == 0 and n.stdout.strip().isdigit():
                return int(n.stdout.strip()), m.group(1), False
            return ahead, m.group(1), False
    return ahead, from_sha, False


def _push_failure_reason(output):
    """The line that says why a push failed: git's own last line ("error: failed to push some refs") never does;
    the reason is above it (a rejected ref, or what a pre-push hook printed)."""
    lines = [ln.strip() for ln in str(output or "").splitlines() if ln.strip()]
    useful = [ln for ln in lines if not ln.startswith(("error: failed to push", "hint:", "To "))]
    return (useful or lines or ["git push failed"])[-1]


def _pre_push_hook(repo_root):
    """The pre-push hook git will run (it honours core.hooksPath), relative to repo_root when inside it; "" when none."""
    return _hook_path(repo_root, "pre-push")


def _hook_path(repo_root, name):
    """The hook `name` git will run in repo_root (it honours core.hooksPath), relative to repo_root when inside it; "" when none."""
    r = _git(repo_root, "rev-parse", "--git-path", "hooks/" + name, check=False)
    hook = r.stdout.strip() if r.returncode == 0 else ""
    if not hook:
        return ""
    full = hook if os.path.isabs(hook) else os.path.join(repo_root, hook)
    if not (os.path.isfile(full) and os.access(full, os.X_OK)):
        return ""
    rel = os.path.relpath(_real(full), _real(repo_root))
    return full if rel.startswith("..") else rel


# A push with --stream runs a pre-push hook that may run a whole test suite: it gets this long, not GIT_TIMEOUT.
PUSH_STREAM_TIMEOUT = 900.0


def _push_streamed(repo_root, args, timeout):
    """Run git push --porcelain with its output (and the hook's) copied to stderr as it comes, its ref lines as git's human ones;
    returns (returncode, output, the porcelain refs)."""
    try:
        p = subprocess.Popen(
            ["git", *args],
            cwd=repo_root,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            start_new_session=True,
        )
    except FileNotFoundError:
        raise WorktreeError("no_git", "git is not installed")
    except OSError as e:
        raise WorktreeError("git_error", str(e))
    deadline = time.monotonic() + timeout
    dec = codecs.getincrementaldecoder("utf-8")(errors="replace")
    porcelain = _PushOutput()
    chunks = []
    timed_out = False
    try:
        while True:
            left = deadline - time.monotonic()
            if left <= 0:
                timed_out = True
                break
            ready, _, _ = select.select([p.stdout], [], [], min(left, 1.0))
            if not ready:
                continue
            chunk = os.read(p.stdout.fileno(), 65536)
            if not chunk:
                break
            text = porcelain.feed(dec.decode(chunk))
            chunks.append(text)
            if not text:
                continue
            try:
                sys.stderr.write(text)
                sys.stderr.flush()
            except (OSError, ValueError):
                pass
    except (KeyboardInterrupt, Signalled) as e:
        # git and its hook run in their own session: Ctrl-C reached only this process, so it ends them
        _stop_group(p)
        p.stdout.close()
        raise Interrupted("push stopped: git and its pre-push hook were ended; nothing was pushed unless git said so above",
                          _interrupt_status(e))
    if timed_out:
        try:
            os.killpg(p.pid, 15)
        except OSError:
            pass
    p.stdout.close()
    rc = p.wait()
    rest = porcelain.feed(dec.decode(b"", final=True)) + porcelain.close()
    if rest:
        try:
            sys.stderr.write(rest)
            sys.stderr.flush()
        except (OSError, ValueError):
            pass
    out = "".join(chunks) + rest
    if timed_out:
        raise WorktreeError("timeout", "git push timed out after %ds" % int(timeout), {"output": _tail_bytes(out, 65536)})
    return rc, out, porcelain.refs


FETCH_TIMEOUT = 30.0


def _fetch_remote(repo_root, branch):
    """The remote a fetch of repo_root reads: its branch's upstream remote, else origin; "" when it has neither."""
    if branch:
        r = _git(repo_root, "config", "--get", "branch.%s.remote" % branch, check=False)
        rem = r.stdout.strip() if r.returncode == 0 else ""
        if rem and rem != ".":
            return rem
    return "origin" if _git(repo_root, "remote", "get-url", "origin", check=False).returncode == 0 else ""


def _remote_refs(repo_root, remote):
    r = _git(repo_root, "for-each-ref", "--format=%(refname) %(objectname)", "refs/remotes/%s/" % remote, check=False)
    return r.stdout if r.returncode == 0 else ""


def fetch_repo(repo_dir, env=None):
    """git fetch of the main checkout's remote, so that what the box says against origin (behind it, already in it) is true.
    Never asks for anything: no terminal prompt, no tty for ssh (a key that needs a passphrase fails instead of waiting), and no
    automatic maintenance left running after it. Touches only the remote-tracking refs, never a branch or a working tree."""
    info = inspect_dir(repo_dir, env=env)
    if not info.get("is_git"):
        raise WorktreeError("not_a_git_repo", "directory is not inside a git repository: %s" % repo_dir)
    repo_root = info["repo_root"]
    remote = _fetch_remote(repo_root, _current_branch(repo_root))
    if not remote:
        return {"ok": True, "repo_root": repo_root, "remote": "", "fetched": False, "changed": False}
    before = _remote_refs(repo_root, remote)
    try:
        p = subprocess.run(
            ["git", "-c", "maintenance.auto=false", "-c", "gc.auto=0", "fetch", "--quiet", "--no-tags", remote],
            cwd=repo_root, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
            timeout=FETCH_TIMEOUT, start_new_session=True,
            env={**os.environ, "GIT_TERMINAL_PROMPT": "0", "GCM_INTERACTIVE": "never"},
        )
    except FileNotFoundError:
        raise WorktreeError("no_git", "git is not installed")
    except subprocess.TimeoutExpired:
        raise WorktreeError("fetch_failed", "git fetch %s took more than %d seconds" % (remote, FETCH_TIMEOUT), {"remote": remote})
    if p.returncode != 0:
        _, msg = _git_failure(p.stderr or p.stdout)
        raise WorktreeError("fetch_failed", "git fetch %s failed: %s" % (remote, msg), {"remote": remote})
    return {"ok": True, "repo_root": repo_root, "remote": remote, "fetched": True, "changed": _remote_refs(repo_root, remote) != before}


def pull_repo(repo_dir, env=None):
    """Bring the main checkout's branch up to its upstream: fetch, then fast-forward only. Refuses what a fast-forward cannot do
    without losing or mixing work: a change git tracks there, a branch with commits of its own (diverged: its agent rebases it),
    an untracked file at a path the pull would write, a rebase or merge stopped half-way."""
    info = inspect_dir(repo_dir, env=env)
    if not info.get("is_git"):
        raise WorktreeError("not_a_git_repo", "directory is not inside a git repository: %s" % repo_dir)
    repo_root = info["repo_root"]
    busy = _operation_in_progress(repo_root)
    if busy:
        raise WorktreeError("main_operation_in_progress", "a %s is in progress in the main checkout; finish or abort it first" % busy,
                            {"operation": busy})
    branch = _current_branch(repo_root)
    if not branch:
        raise WorktreeError("detached_head", "repository is on a detached HEAD; checkout a branch before pulling")
    if not _upstream_of(repo_root, branch):
        raise WorktreeError("no_upstream", "%s has no upstream branch to pull from" % branch, {"base": branch})
    tracked, untracked = _main_changes(repo_root)
    if tracked:
        raise WorktreeError(
            "dirty_base",
            "main repository (%s) has %s; commit or stash first" % (info["repo_name"], plural(len(tracked), "uncommitted change")),
        )
    fetch_repo(repo_root, env=env)
    upstream = _upstream_of(repo_root, branch)
    if not upstream:
        raise WorktreeError("no_upstream", "the upstream of %s is gone" % branch, {"base": branch})
    ahead, behind = _ahead_behind(repo_root, upstream, branch)
    pre_sha = _full_head_sha(repo_root)
    if behind == 0:
        return {"ok": True, "repo_root": repo_root, "branch": branch, "upstream": upstream, "commits": 0, "up_to_date": True,
                "pre_sha": pre_sha, "post_sha": pre_sha}
    if ahead > 0:
        raise WorktreeError(
            "diverged",
            "%s has %s that %s does not, and %s has %d new; rebase %s on %s first (ask the agent on %s)"
            % (branch, plural(ahead, "commit"), upstream, upstream, behind, branch, upstream, branch),
            {"base": branch, "upstream": upstream, "ahead": ahead, "behind": behind},
        )
    _refuse_untracked_in_the_way(repo_root, untracked, "HEAD", upstream, "the pull of %s" % upstream)
    _git(repo_root, "merge", "--ff-only", "--quiet", upstream)
    return {"ok": True, "repo_root": repo_root, "branch": branch, "upstream": upstream, "commits": behind, "up_to_date": False,
            "pre_sha": pre_sha, "post_sha": _full_head_sha(repo_root)}


def push_repo(repo_dir, env=None, stream=False):
    """Push repo_root's current branch to its upstream (or origin if no upstream yet).

    With stream, git's progress and the pre-push hook's output go to stderr as they come (the Web Studio shows them
    live), the first line names the hook, and a refused push carries the whole output."""
    info = inspect_dir(repo_dir, env=env)
    if not info.get("is_git"):
        raise WorktreeError("not_a_git_repo", "directory is not inside a git repository: %s" % repo_dir)
    repo_root = info["repo_root"]
    dirty_n = len(_main_changes(repo_root)[0])         # untracked files are not pushed, and nothing is lost by pushing without them
    if dirty_n > 0:
        raise WorktreeError(
            "dirty_base",
            "main repository (%s) has %s; commit or stash first" % (info["repo_name"], plural(dirty_n, "uncommitted change")),
        )
    branch = _current_branch(repo_root)
    if not branch:
        raise WorktreeError("detached_head", "repository is on a detached HEAD; checkout a branch before pushing")
    upstream, ahead, _ = _upstream_status(repo_root)
    if upstream:
        args = ["push"]
        r = _git(repo_root, "rev-parse", "--short", upstream, check=False)
        from_sha = r.stdout.strip() if r.returncode == 0 else ""
    else:
        rem = _git(repo_root, "remote", "get-url", "origin", check=False)
        if rem.returncode != 0:
            raise WorktreeError("no_remote", "no upstream branch or origin remote configured")
        args = ["push", "-u", "origin", branch]
        from_sha = ""
        # a new branch sends what no branch of the remote has, not its whole history
        n = _git(repo_root, "rev-list", "--count", "HEAD", "--not", "--remotes=origin", check=False)
        ahead = int(n.stdout.strip() or 0) if n.returncode == 0 else 0
    hook = _pre_push_hook(repo_root)
    if stream:
        if hook:
            try:
                sys.stderr.write("swarmbox: running the pre-push hook %s\n" % hook)
                sys.stderr.flush()
            except (OSError, ValueError):
                pass
        rc, output, refs = _push_streamed(repo_root, args[:1] + ["--porcelain", "--progress"] + args[1:], PUSH_STREAM_TIMEOUT)
    else:
        p = _git(repo_root, *(args[:1] + ["--porcelain"] + args[1:]), check=False, timeout=60.0)
        conv = _PushOutput()
        human = conv.feed(p.stdout or "") + conv.close()
        rc, output, refs = p.returncode, (p.stderr or "") + human, conv.refs
    if rc != 0:
        extra = {"hook": hook}
        if stream:
            extra["output"] = _tail_bytes(output, 65536)
        raise WorktreeError("push_failed", _push_failure_reason(output), extra)
    commits, from_sha, up_to_date = _push_outcome(repo_root, refs, branch, ahead, from_sha)
    return {
        "ok": True,
        "repo_root": repo_root,
        "branch": branch,
        "upstream": upstream or "origin/" + branch,
        "head": _head_sha(repo_root),
        "from": from_sha,
        "commits": commits,
        # nothing was sent: the upstream already had the branch (pushed from elsewhere; the local view of it was behind)
        "up_to_date": up_to_date,
        "hook": hook,
    }


def verify_repo(repo_dir, cmd=None, timeout=180, env=None):
    """Run verification command in repo_root and return structured result with tail output."""
    info = inspect_dir(repo_dir, env=env)
    if not info.get("is_git"):
        raise WorktreeError("not_a_git_repo", "directory is not inside a git repository: %s" % repo_dir)
    repo_root = info["repo_root"]
    resolved = (cmd or "").strip() or detect_verify_cmd(repo_root, env=env)
    if not resolved:
        raise WorktreeError("no_verify_cmd", "no verification command detected")
    t0 = time.monotonic()
    # its own session, so that Ctrl-C, SIGTERM or the timeout end the whole test run and not only its shell
    p = subprocess.Popen(
        ["sh", "-lc", resolved],
        cwd=repo_root,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        errors="replace",
        env=env,
        start_new_session=True,
    )
    try:
        out, _ = p.communicate(timeout=timeout)
        dur_ms = int((time.monotonic() - t0) * 1000)
        res = {
            "ok": p.returncode == 0,
            "exit_code": p.returncode,
            "cmd": resolved,
            "duration_ms": dur_ms,
            "output": _tail_bytes(out or "", 16 * 1024),
        }
        _record_verify(info, res, env=env)
        return res
    except (KeyboardInterrupt, Signalled) as e:
        _stop_group(p)
        raise Interrupted("verify stopped: the test command (%s) was ended" % resolved, _interrupt_status(e))
    except subprocess.TimeoutExpired:
        dur_ms = int((time.monotonic() - t0) * 1000)
        _stop_group(p)
        try:
            out, _ = p.communicate(timeout=2)
        except (subprocess.TimeoutExpired, ValueError, OSError):
            out = ""
        res = {
            "ok": False,
            "exit_code": 124,
            "cmd": resolved,
            "duration_ms": dur_ms,
            "output": _tail_bytes(out, 16 * 1024),
        }
        _record_verify(info, res, env=env)
        return res


# ---- recap: what changed in each worktree since the user last looked -------------------------------------------------------------

RECAP_DEFAULT_WINDOW = 24 * 3600   # the first recap (no marker yet) looks back this far
RECAP_MAX_COMMITS = 8
RECAP_MAX_FILES = 12


def recap_seen_path(env=None):
    return os.path.join(data_dir(env), "recap-seen.json")


def read_recap_seen(env=None):
    try:
        with open(recap_seen_path(env), encoding="utf-8") as f:
            d = json.load(f)
        t = d.get("seen_at") if isinstance(d, dict) else None
        return int(t) if isinstance(t, (int, float)) and t > 0 else None
    except (OSError, ValueError):
        return None


def write_recap_seen(at, env=None):
    p = recap_seen_path(env)
    os.makedirs(os.path.dirname(p), mode=0o700, exist_ok=True)
    tmp = "%s.tmp.%d" % (p, os.getpid())
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump({"seen_at": int(at)}, f)
        f.write("\n")
    os.replace(tmp, p)


def _record_verify(info, result, env=None):
    """Keep the last verify result in a managed worktree's record, for the recap's test status."""
    if not info.get("is_worktree"):
        return
    root = worktree_root(env)
    rec = _load_all_meta(root).get(info["worktree_path"])
    if not rec or not rec.get("id"):
        return
    rec["last_verify"] = {
        "ok": bool(result.get("ok")),
        "exit_code": result.get("exit_code"),
        "cmd": result.get("cmd", ""),
        "at": int(time.time()),
        "head": _full_head_sha(info["worktree_path"]),
    }
    try:
        _save_meta(root, rec)
    except OSError:
        pass


def _agents_by_worktree(paths, env=None):
    """{worktree path: [agent kinds]} from the open tabs (best effort: no tabs program, no agents)."""
    e = os.environ if env is None else env
    try:
        r = subprocess.run(_tabs_cmd(e) + ["list"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, timeout=5.0, env=e)
        tabs = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else []
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return {}
    out = {}
    for row in tabs if isinstance(tabs, list) else []:
        if not isinstance(row, dict):
            continue
        ag = _tab_agent_kind(row, e)
        tcwd = _expand_tab_dir(row.get("dir") or row.get("cwd") or "", env=e)
        if not ag or not tcwd:
            continue
        treal = _real(tcwd)
        for p in paths:
            if (treal == p or treal.startswith(p + os.sep)) and ag not in out.setdefault(p, []):
                out[p].append(ag)
    return out


def _recap_one(meta, since, env=None):
    info = inspect_dir(meta["path"], env=env)
    if not info.get("is_git") or not info.get("is_worktree"):
        return None
    wt_path = info["worktree_path"]
    base_ref = meta.get("base") or info["base"]
    target = info["branch"] or "HEAD"
    rng = "%s..%s" % (base_ref, target)
    # one log with the files of each commit; a commit counts when it is newer than `since` (git's --since keeps the same second)
    r = _git(wt_path, "log", "-n", "200", "--name-only", "--format=%x1e%h%x1f%s%x1f%ct", "--since=@%d" % since, rng, check=False)
    commits, files = [], []
    for block in (r.stdout.split("\x1e") if r.returncode == 0 else []):
        lines = block.strip("\n").split("\n")
        parts = lines[0].split("\x1f", 2)
        if len(parts) != 3 or not parts[2].isdigit() or int(parts[2]) <= since:
            continue
        commits.append({"sha": parts[0], "subject": parts[1], "time": int(parts[2])})
        for fn in lines[1:]:
            if fn.strip() and fn not in files:
                files.append(fn)
    tests = None
    lv = meta.get("last_verify")
    if isinstance(lv, dict) and lv.get("at"):
        tests = {
            "ok": bool(lv.get("ok")),
            "cmd": lv.get("cmd", ""),
            "at": lv["at"],
            "new": lv["at"] > since,
            "stale": bool(lv.get("head")) and lv.get("head") != _full_head_sha(wt_path),
        }
    ahead, behind = _ahead_behind(wt_path, base_ref, target)
    return {
        "id": meta.get("id") or info["id"],
        "path": wt_path,
        "repo_name": info["repo_name"],
        "branch": info["branch"],
        "base": base_ref,
        "ahead": ahead,
        "behind": behind,
        "uncommitted_count": info["uncommitted_count"],
        "commits_count": len(commits),
        "commits": commits[:RECAP_MAX_COMMITS],
        "files_count": len(files),
        "files": files[:RECAP_MAX_FILES],
        "tests": tests,
        "agents": [],
        "active": bool(commits) or bool(tests and tests["new"]),
    }


def recap(repo_filter=None, since=None, mark=True, now=None, env=None):
    """Per managed worktree: the commits and files since `since` (default: the last recap; a day back the first time), the last verify
    result, uncommitted changes and the agents open in it. Marks now as seen unless mark is False."""
    now = int(time.time() if now is None else now)
    seen = read_recap_seen(env)
    if since is None:
        since = seen if seen else now - RECAP_DEFAULT_WINDOW
    scan_worktrees(env)
    filter_real = None
    if repo_filter:
        inf = inspect_dir(repo_filter, env=env)
        filter_real = inf.get("repo_root") if inf.get("is_git") else _real(repo_filter)
    items = []
    for wt_path, meta in sorted(_load_all_meta(worktree_root(env)).items(), key=lambda kv: kv[1].get("created_at", 0)):
        if filter_real and _real(meta.get("repo_root", "")) != filter_real:
            continue
        if not os.path.isdir(wt_path):
            continue
        try:
            item = _recap_one(meta, since, env=env)
        except WorktreeError:
            item = None
        if item:
            items.append(item)
    agents = _agents_by_worktree([i["path"] for i in items], env=env) if items else {}
    for i in items:
        i["agents"] = agents.get(i["path"], [])
    if mark:
        write_recap_seen(now, env)
    return {
        "ok": True,
        "since": since,
        "now": now,
        "first": seen is None,
        "marked": bool(mark),
        "worktrees": items,
        "active_count": sum(1 for i in items if i["active"]),
        "quiet_count": sum(1 for i in items if not i["active"]),
    }


def plural(n, one, other=None):
    """"1 day", "14 days": the count and its noun (other defaults to one + "s")."""
    return "%d %s" % (n, one if n == 1 else (other or one + "s"))


def _ago(t, now):
    d = max(0, int(now - t))
    if d < 90:
        return "just now"
    if d < 90 * 60:
        return "%dm ago" % (d // 60)
    if d < 36 * 3600:
        return "%dh ago" % round(d / 3600)
    return "%dd ago" % round(d / 86400)


def format_recap(rc):
    """The recap as a one-screen text."""
    now = rc["now"]
    items = rc["worktrees"]
    if not items:
        return "No worktrees yet. `swarmbox worktree create DIR` or New agent › worktree starts one.\n"
    head = "Since %s (%s)" % (time.strftime("%Y-%m-%d %H:%M", time.localtime(rc["since"])), _ago(rc["since"], now))
    if rc.get("first"):
        head += ", first recap"
    changed = plural(rc["active_count"], "worktree") + " changed" if rc["active_count"] else "no worktree changed"
    lines = [head + ": %s, %d quiet" % (changed, rc["quiet_count"])]
    for i in items:
        if not i["active"]:
            continue
        who = " (%s)" % ", ".join(i["agents"]) if i["agents"] else ""
        lines.append("")
        lines.append("* %s  %s%s" % (i["repo_name"], i["branch"] or "(detached)", who))
        facts = [plural(i["commits_count"], "commit"), plural(i["files_count"], "file") + " touched"]
        t = i["tests"]
        if t:
            facts.append("tests %s %s%s" % ("passed" if t["ok"] else "FAILED", _ago(t["at"], now), " (older than HEAD)" if t["stale"] else ""))
        else:
            facts.append("tests not run")
        if i["uncommitted_count"]:
            facts.append(plural(i["uncommitted_count"], "uncommitted file"))
        facts.append("%s ahead of %s" % (plural(i["ahead"], "commit"), i["base"]))
        lines.append("  " + " | ".join(facts))
        for c in i["commits"]:
            lines.append("    %s %s" % (c["sha"], c["subject"]))
        if i["commits_count"] > len(i["commits"]):
            lines.append("    ... %d more" % (i["commits_count"] - len(i["commits"])))
        if i["files"]:
            more = " (+%d)" % (i["files_count"] - len(i["files"])) if i["files_count"] > len(i["files"]) else ""
            lines.append("  files: " + ", ".join(i["files"]) + more)
    quiet = [i for i in items if not i["active"]]
    if quiet:
        lines.append("")
        lines.append("Quiet: " + ", ".join("%s%s" % (i["branch"] or i["id"], " (%s)" % plural(i["uncommitted_count"], "uncommitted file")
                                                     if i["uncommitted_count"] else "") for i in quiet))
    return "\n".join(lines) + "\n"


def _sweep_usage(env=None):
    """Copy the agents' newest requests into the usage ledger (swarmbox-usage --ingest, docs/usage.md) while the worktree is still
    there: a record without a branch takes the one of its folder, which is gone after the remove. Best effort and bounded: a box
    without swarmbox-usage, or a sweep that fails, does not stop a remove. SWARMBOX_WORKTREE_USAGE_BIN names the program (tests)."""
    e = os.environ if env is None else env
    prog = e.get("SWARMBOX_WORKTREE_USAGE_BIN") or shutil.which("swarmbox-usage", path=e.get("PATH"))
    if not prog:
        return
    try:
        subprocess.run([prog, "--ingest"], env=e, capture_output=True, text=True, timeout=120)
    except (OSError, subprocess.SubprocessError):
        pass


def remove_worktree(target_path, force=False, keep_branch=False, env=None):
    """Remove a worktree safely; refuses dirty or unmerged worktrees unless force=True. git forgets the worktrees whose folder is
    gone first (worktree prune): one deleted by hand loses its record, and its branch stays."""
    root = worktree_root(env)
    meta = _load_all_meta(root).get(_real(target_path))
    if meta and meta.get("repo_root") and os.path.isdir(meta["repo_root"]):
        _git(meta["repo_root"], "worktree", "prune", check=False)
        if not os.path.isdir(_real(target_path)):
            _delete_meta(root, target_path)
            return {"ok": True, "path": _real(target_path), "repo_root": meta["repo_root"], "branch": meta.get("branch", ""),
                    "branch_deleted": False, "pruned": True}
    st = status_worktree(target_path, env=env)
    if not force:
        if st["dirty"]:
            raise WorktreeError("dirty_worktree", "worktree has uncommitted changes (pass --force to discard)")
        if st["base_missing"]:
            raise WorktreeError("base_missing", "the base branch %s no longer exists, so what is not merged cannot be told "
                                "(pass --force to discard)" % st["base"], {"base": st["base"]})
        if st["ahead"] > 0 and not st["landed_upstream"]:     # already in the base's upstream (a pull request): nothing is lost
            raise WorktreeError("unmerged_commits", "worktree has %s ahead of %s (merge first or pass --force)" % (plural(st["ahead"], "unmerged commit"), st["base"]))

    repo_root = st["repo_root"]
    wt_path = st["path"]
    branch = st["branch"]

    _sweep_usage(env)
    args = ["worktree", "remove"]
    if force:
        args.append("--force")
    args.append(wt_path)
    _git(repo_root, *args)
    _git(repo_root, "worktree", "prune", check=False)
    _delete_meta(root, wt_path)

    branch_deleted = False
    if branch and not keep_branch and (branch.startswith("sb/") or force):
        # a squash-merged branch (in the base, or in its upstream) holds nothing more, though git's -d cannot see it
        flag = "-D" if force or st["landed"] or st["landed_upstream"] else "-d"
        r = _git(repo_root, "branch", flag, branch, check=False)
        branch_deleted = r.returncode == 0
    if branch_deleted:
        _repoint_dependents(root, repo_root, branch, st["base"])

    return {
        "ok": True,
        "path": wt_path,
        "repo_root": repo_root,
        "branch": branch,
        "branch_deleted": branch_deleted,
    }


def _repoint_dependents(root, repo_root, gone, its_base):
    """The worktrees whose base was the branch just deleted (started from that worktree) take its base, else the repository's
    branch: never a base that is gone."""
    for meta in _load_all_meta(root).values():
        if meta.get("base") != gone or _real(meta.get("repo_root") or "") != _real(repo_root) or not os.path.isdir(meta["path"]):
            continue
        new = _mergeable_base(repo_root, its_base, _full_head_sha(meta["path"]))
        if new and new != gone:
            _save_meta(root, {**meta, "base": new})


def _tabs_cmd(env=None):
    e = os.environ if env is None else env
    override = (e.get("SWARMBOX_TEST_TABS_BIN") or "").strip()
    if override:
        return [override]
    here = os.path.dirname(os.path.abspath(__file__))
    sib = os.path.join(here, "swarmbox-tabs.py")
    if os.path.isfile(sib):
        return [sys.executable, sib]
    return ["swarmbox-tabs"]


def _tab_agent_kind(row, env=None):
    """The agent a swarmbox session list row runs, by the registry's detection order. The swarmbox.agent label (sticky) counts only while
    the foreground is not a plain shell: an agent that runs as `node` is still seen, a tab whose agent has exited is not."""
    return swarmbox_agents.detect(row, env)


def _expand_tab_dir(raw_dir, env=None):
    s = str(raw_dir or "").strip()
    if not s:
        return ""
    e = os.environ if env is None else env
    home = (e.get("HOME") or os.path.expanduser("~")).rstrip("/")
    if s == "~":
        return home
    if s.startswith("~/"):
        return home + s[1:]
    return s


# ---- cleanup: the worktrees and sb/* branches that can go ----------------------------------------------------------------------

CLEANUP_DAYS = 14


def _dir_size(path):
    """Bytes on disk under path (links not followed, a hard-linked file counted once); unreadable entries are skipped."""
    total, seen = 0, set()
    for dirpath, dirnames, filenames in os.walk(path, onerror=lambda e: None):
        for n in dirnames + filenames:
            try:
                st = os.lstat(os.path.join(dirpath, n))
            except OSError:
                continue
            if st.st_nlink > 1 and not stat.S_ISDIR(st.st_mode):
                key = (st.st_dev, st.st_ino)
                if key in seen:
                    continue
                seen.add(key)
            total += getattr(st, "st_blocks", 0) * 512 or st.st_size
    return total


def _human_size(n):
    for unit in ("B", "KiB", "MiB", "GiB"):
        if n < 1024 or unit == "GiB":
            return ("%d %s" % (n, unit)) if unit == "B" else ("%.1f %s" % (n, unit))
        n /= 1024.0
    return "%d B" % n


def _last_activity(wt_path, created_at=0):
    """When the worktree last moved: its HEAD commit, its own reflog (commit, checkout, reset) or its creation, the latest of them.
    Not the index, which a plain `git status` rewrites."""
    times = [int(created_at or 0)]
    r = _git(wt_path, "log", "-1", "--format=%ct", "HEAD", check=False)
    if r.returncode == 0 and r.stdout.strip().isdigit():
        times.append(int(r.stdout.strip()))
    r = _git(wt_path, "rev-parse", "--absolute-git-dir", check=False)
    if r.returncode == 0 and r.stdout.strip():
        try:
            times.append(int(os.stat(os.path.join(r.stdout.strip(), "logs", "HEAD")).st_mtime))
        except OSError:
            pass
    return max(times)


def _open_tabs(env=None):
    """[(tab id, name, agent kind or "", real dir)] of every open tab, or None when swarmbox-tabs cannot tell."""
    e = os.environ if env is None else env
    try:
        r = subprocess.run(_tabs_cmd(e) + ["list"], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=5.0, env=e)
        rows = json.loads(r.stdout) if r.returncode == 0 else None
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return None
    if not isinstance(rows, list):
        return None
    out = []
    for row in rows:
        if not isinstance(row, dict):
            continue
        d = _expand_tab_dir(row.get("dir") or row.get("cwd") or "", env=e)
        if d:
            tid = str(row.get("tab") or row.get("id") or "")
            out.append((tid, str(row.get("title") or row.get("name") or tid), _tab_agent_kind(row, e), _real(d)))
    return out


def _is_ancestor(repo_root, commit, base_ref):
    return bool(commit) and _git(repo_root, "merge-base", "--is-ancestor", commit, base_ref, check=False).returncode == 0


def _merged_branches(repo_root, base_ref):
    """{branch: last commit time} of the local sb/* branches whose tip is in base_ref and that no worktree has checked out."""
    used = set()
    r = _git(repo_root, "worktree", "list", "--porcelain", check=False)
    for ln in r.stdout.splitlines():
        if ln.startswith("branch refs/heads/"):
            used.add(ln[len("branch refs/heads/"):])
    r = _git(repo_root, "for-each-ref", "--merged=" + base_ref, "--format=%(refname:short)\t%(committerdate:unix)",
             "refs/heads/sb/", check=False)
    out = {}
    for ln in r.stdout.splitlines() if r.returncode == 0 else []:
        name, _, ts = ln.partition("\t")
        if name and name != base_ref and name not in used:
            out[name] = int(ts) if ts.isdigit() else 0
    return out


def cleanup_worktrees(repo_filter=None, days=CLEANUP_DAYS, apply=False, env=None, now=None, cwd=None):
    """The managed worktrees (and the sb/* branches left without one) that can go, and why the others stay.

    A worktree is a candidate when it is merged (its HEAD is in its base: nothing would be lost) or stale (no commit, checkout or
    reset for `days` days), and nothing holds it: no uncommitted or untracked change, no open tab (agent or shell) in it, no session of the
    box (SWARMBOX_WORKTREES_HELD: a parked one has no tab), not the current directory. One where every session is settled
    (SWARMBOX_WORKTREES_SETTLED) goes when it is merged: the box makes it again when somebody writes there. One outside of the root is listed and never a candidate. A merged one goes with its sb/* branch; a stale unmerged one goes
    with its branch kept, so no commit is lost. A local sb/* branch that no worktree checks out and that is in the base is a
    candidate too. Nothing is removed unless apply=True (the CLI's --yes)."""
    if days is None or days < 0:
        raise WorktreeError("bad_arg", "--days must be 0 or more")
    now = time.time() if now is None else now
    here = _real(cwd or os.getcwd())
    scan_worktrees(env)
    root = worktree_root(env)
    filter_real = None
    if repo_filter:
        inf = inspect_dir(repo_filter, env=env)
        filter_real = inf.get("repo_root") if inf.get("is_git") else _real(repo_filter)
    tabs = _open_tabs(env)
    sessions = _lines_of(env, "SWARMBOX_WORKTREES_HELD")
    settled = _lines_of(env, "SWARMBOX_WORKTREES_SETTLED")
    items, repos = [], {}
    metas = sorted(_load_all_meta(root).items(), key=lambda kv: kv[1].get("created_at", 0))
    # git forgets the worktrees whose folder was deleted by hand (their record goes too): their merged branch is offered below
    for rr in sorted({_real(m.get("repo_root", "")) for _, m in metas if m.get("repo_root")} | ({filter_real} if filter_real else set())):
        if os.path.isdir(rr) and (not filter_real or rr == filter_real):
            _git(rr, "worktree", "prune", check=False)
    near = [filter_real] if filter_real else [m.get("repo_root") for _, m in metas] + _lines_of(env, "SWARMBOX_WORKTREES_REPOS")
    metas += [(p, {"repo_root": rr}) for p, rr in _outside_worktrees(near, root, dict(metas))]
    for wt_path, meta in metas:
        if filter_real and _real(meta.get("repo_root", "")) != filter_real:
            continue
        if not os.path.isdir(wt_path):
            if meta.get("repo_root") and os.path.isdir(meta["repo_root"]):
                if apply:
                    _delete_meta(root, wt_path)
                repos.setdefault(_real(meta["repo_root"]), _default_base(_real(meta["repo_root"])))
            continue
        info = inspect_dir(wt_path, env=env)
        if not info.get("is_worktree"):
            continue
        repo_root, branch = info["repo_root"], info["branch"]
        base = info["base"] or _default_base(repo_root)
        repos.setdefault(repo_root, base)
        head = _git(wt_path, "rev-parse", "HEAD", check=False).stdout.strip()
        merged = _is_ancestor(repo_root, head, base)
        idle = max(0.0, now - _last_activity(wt_path, meta.get("created_at")))
        stale = idle >= days * 86400
        held = []
        if info["dirty"]:
            held.append(plural(info["uncommitted_count"], "uncommitted change"))
        if tabs is None:
            held.append("cannot tell which tabs are open (swarmbox-tabs failed)")
        else:
            for tid, name, agent, d in tabs:
                if _is_under(d, wt_path):
                    held.append("an open %s tab (%s)" % (agent or "shell", name))
        if any(_is_under(p, wt_path) for p in sessions):
            held.append("a session")
        elif not merged and any(_is_under(p, wt_path) for p in settled):
            held.append("a settled session, and it is not merged")
        if not _is_under(wt_path, root):
            held.append("made outside of the box: remove it by itself")
        if _is_under(here, wt_path):
            held.append("the current directory")
        if not merged and not branch:
            # a detached HEAD: its commits that no branch holds would be lost with the folder
            lost = _git(wt_path, "rev-list", "--count", "HEAD", "--not", "--branches", check=False)
            n = int(lost.stdout.strip() or 0) if lost.returncode == 0 and lost.stdout.strip().isdigit() else 0
            if n:
                held.append(plural(n, "commit") + " on no branch")
        reasons = (["merged into " + base] if merged else []) + (["idle %s" % plural(int(idle // 86400), "day")] if stale else [])
        items.append({
            "kind": "worktree", "path": wt_path, "repo_root": repo_root, "repo_name": info["repo_name"], "branch": branch,
            "base": base, "merged": merged, "stale": stale, "idle_days": int(idle // 86400), "size": _dir_size(wt_path),
            "reasons": reasons, "held": held, "candidate": bool(reasons) and not held,
            "keeps_branch": bool(branch) and (not merged or not branch.startswith("sb/")),
        })
    if filter_real and filter_real not in repos and os.path.isdir(filter_real):
        repos[filter_real] = _default_base(filter_real)
    for repo_root, base in sorted(repos.items()):
        for name, ts in sorted(_merged_branches(repo_root, base).items()):
            idle = max(0.0, now - ts)
            items.append({
                "kind": "branch", "path": "", "repo_root": repo_root, "repo_name": os.path.basename(repo_root), "branch": name,
                "base": base, "merged": True, "stale": idle >= days * 86400, "idle_days": int(idle // 86400), "size": 0,
                "reasons": ["merged into " + base], "held": [], "candidate": True, "keeps_branch": False,
            })
    cands = [it for it in items if it["candidate"]]
    out = {"ok": True, "dry_run": not apply, "days": days, "items": items, "candidates": len(cands),
           "reclaimable": sum(it["size"] for it in cands), "removed": [], "failed": []}
    if not apply:
        return out
    swept = False
    for it in cands:
        try:
            if it["kind"] == "branch":
                _git(it["repo_root"], "branch", "-D", it["branch"])     # its tip is in the base: -D only spares -d's HEAD check
            else:
                if not swept:
                    _sweep_usage(env)
                    swept = True
                _git(it["repo_root"], "worktree", "remove", it["path"])  # no --force: git refuses a worktree changed since the scan
                _git(it["repo_root"], "worktree", "prune", check=False)
                _delete_meta(root, it["path"])
                if it["branch"] and not it["keeps_branch"]:
                    _git(it["repo_root"], "branch", "-D", it["branch"], check=False)
            out["removed"].append({"kind": it["kind"], "path": it["path"], "branch": it["branch"]})
        except WorktreeError as e:
            out["failed"].append({"kind": it["kind"], "path": it["path"], "branch": it["branch"], "err": e.code, "msg": e.message})
    out["ok"] = not out["failed"]
    return out


def format_cleanup(res):
    """The cleanup result as a table for a terminal: one row per item (its columns as wide as their longest value), the why and
    the folder under it, then what --yes would remove or what it did."""
    rows = []
    for it in res["items"]:
        why = ", ".join(it["reasons"]) or "not merged, active in the last %s" % plural(res["days"], "day")
        if it["held"]:
            why += "; held by " + ", ".join(it["held"])
        elif it["candidate"] and it["kind"] == "worktree" and it["keeps_branch"]:
            why += "; its branch is kept"
        rows.append(("remove" if it["candidate"] else "keep", it["kind"], it["branch"] or "(detached)",
                     _human_size(it["size"]) if it["kind"] == "worktree" else "-", why, it["path"] or "%s (branch only)" % it["repo_name"]))
    lines = []
    if rows:
        w = [max(len(r[c]) for r in rows) for c in range(4)]
        for mark, kind, branch, size, why, where in rows:
            lines.append("%s  %s  %s  %s  %s" % (mark.ljust(w[0]), kind.ljust(w[1]), branch.ljust(w[2]), size.rjust(w[3]), why))
            lines.append("%s%s" % (" " * (w[0] + 2), where))
    else:
        lines.append("No managed worktree or merged sb/* branch.")
    lines.append("")
    cands = [it for it in res["items"] if it["candidate"]]
    n_wt = sum(1 for it in cands if it["kind"] == "worktree")
    what = " and ".join(x for x in (plural(n_wt, "worktree") if n_wt else "",
                                    plural(len(cands) - n_wt, "branch", "branches") if len(cands) > n_wt else "") if x)
    if res["dry_run"]:
        if not cands:
            lines.append("Nothing to remove (dry run).")
        else:
            lines.append("--yes would remove %s and free %s. Dry run: nothing was removed." % (what, _human_size(res["reclaimable"])))
    else:
        lines.append("Removed %d of %d%s." % (len(res["removed"]), len(cands), ", %d failed" % len(res["failed"]) if res["failed"] else ""))
        for f in res["failed"]:
            lines.append("  failed: %s %s: %s" % (f["kind"], f["path"] or f["branch"], f["msg"]))
    return "\n".join(lines)


def _repo_worktree_paths(repo_root):
    """The real paths of every checkout of the repository (its main folder first, then its linked worktrees)."""
    r = _git(repo_root, "worktree", "list", "--porcelain", check=False)
    return [_real(ln[len("worktree "):]) for ln in (r.stdout.splitlines() if r.returncode == 0 else []) if ln.startswith("worktree ")]


def find_agent_tabs(target_dir, exclude_tab=None, env=None):
    """The live agent tabs that matter to a new agent in target_dir: those in its working tree ("collision", or None), and, when
    target_dir is the repository's main checkout, those in its linked worktrees ("elsewhere", a list): the work there runs in
    parallel, so a new agent defaults to a worktree of its own. None when target_dir is not in a Git repository or the tabs can't
    be listed."""
    e = os.environ if env is None else env
    info = inspect_dir(target_dir, env=e)
    if not info.get("is_git"):
        return None
    target_wt = os.path.realpath(info["worktree_path"])
    excl = str(exclude_tab if exclude_tab is not None else (e.get("HC_TERMINAL_ID") or "")).strip()
    try:
        r = subprocess.run(
            _tabs_cmd(e) + ["list"],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            timeout=5.0,
            env=e,
        )
        if r.returncode != 0 or not r.stdout.strip():
            return None
        tabs = json.loads(r.stdout)
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return None
    if not isinstance(tabs, list):
        return None
    is_main = not info.get("is_worktree")
    others = None  # the repository's linked worktrees, listed once a tab outside the target needs them
    colliding = []
    elsewhere = []
    for row in tabs:
        if not isinstance(row, dict):
            continue
        tid = str(row.get("tab") or row.get("id") or "")
        if excl and tid == excl:
            continue
        ag = _tab_agent_kind(row, e)
        if not ag:
            continue
        tcwd = _expand_tab_dir(row.get("dir") or row.get("cwd") or "", env=e)
        if not tcwd or not os.path.isdir(tcwd):
            continue
        treal = os.path.realpath(tcwd)
        tab = {"id": tid, "name": str(row.get("title") or row.get("name") or tid), "agent": ag}
        if treal == target_wt or treal.startswith(target_wt + os.sep):
            colliding.append(tab)
            continue
        if not is_main:
            continue
        if others is None:
            others = [p for p in _repo_worktree_paths(info["repo_root"]) if p != target_wt]
        if any(treal == p or treal.startswith(p + os.sep) for p in others):
            elsewhere.append(tab)
    collision = {
        "repo_root": info["repo_root"],
        "repo_name": info["repo_name"],
        "branch": info.get("branch") or info.get("base") or "HEAD",
        "worktree_path": target_wt,
        "dirty": bool(info.get("dirty")),
        "active_tabs": colliding,
    } if colliding else None
    return {"collision": collision, "elsewhere": elsewhere, "repo_name": info["repo_name"],
            "branch": info.get("branch") or info.get("base") or "HEAD"}


def _apply_worktree_labels(tab_id, wt, agent="", env=None):
    """Best-effort attach worktree metadata labels to the current terminal tab so Web Studio
    immediately displays the branch chip and topbar Merge button."""
    if not tab_id or not isinstance(wt, dict):
        return
    e = os.environ if env is None else env
    pairs = []
    if wt.get("path"):
        pairs.append("swarmbox.worktree=%s" % wt["path"])
    if wt.get("branch"):
        pairs.append("swarmbox.branch=%s" % wt["branch"])
    if wt.get("base"):
        pairs.append("swarmbox.base=%s" % wt["base"])
    if wt.get("repo_root"):
        pairs.append("swarmbox.repo=%s" % wt["repo_root"])
    if agent:
        pairs.append("swarmbox.agent=%s" % agent)
    if not pairs:
        return
    try:
        subprocess.run(
            _tabs_cmd(e) + ["label", str(tab_id)] + pairs,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=4.0,
            env=e,
        )
    except (OSError, subprocess.TimeoutExpired):
        pass


def guard_shell_launch(target_dir, agent="", exclude_tab=None, env=None):
    """Interactive shell collision guard invoked before launching an agent in a terminal.

    Honors the setting `worktrees.when` (`ask` | `auto` | `off`):
    - `off`, or no agent in the working tree nor (from the main checkout) in the repository's worktrees -> {"action": "same", ...}
    - `auto` -> creates an isolated worktree, labels the current tab, returns {"action": "worktree", "path": ...}
    - `ask` -> prompts on /dev/tty (or stdin in tests) with [W] New worktree / [S] Same folder / [C] Cancel
    The result names the agents in the working tree ("collision") or in the repository's other worktrees ("elsewhere").
    """
    e = os.environ if env is None else env
    prefs = read_prefs(env=e)
    if prefs.get("mode") == "off":
        return {"action": "same", "reason": "mode_off"}
    found = find_agent_tabs(target_dir, exclude_tab=exclude_tab, env=e)
    if not found or not (found["collision"] or found["elsewhere"]):
        return {"action": "same", "reason": "no_collision"}
    col = found["collision"]
    tabs = col["active_tabs"] if col else found["elsewhere"]
    why = {"collision": col} if col else {"elsewhere": found["elsewhere"]}

    tab_id = str(exclude_tab if exclude_tab is not None else (e.get("HC_TERMINAL_ID") or "")).strip()
    names = ", ".join("%s (%s)" % (x["name"], x["agent"]) for x in tabs[:3])
    n = len(tabs)
    plural_s = "s" if n > 1 else ""

    if prefs.get("mode") == "auto":
        wt = create_worktree(target_dir, env=e)
        _apply_worktree_labels(tab_id, wt, agent=agent, env=e)
        where = ("in %s" % found["branch"]) if col else "in other worktrees"
        sys.stderr.write(
            "\n  \033[1;35mworktree\033[0m: isolated \033[1;36m%s\033[0m into \033[1;36m%s\033[0m (%d active agent%s %s)\n"
            % (found["repo_name"], wt["branch"], n, plural_s, where)
        )
        sys.stderr.flush()
        return {"action": "worktree", "path": wt["path"], "branch": wt["branch"], **why}

    # Interactive prompt (`ask` mode) — write and read via /dev/tty so stdout stays pure for `--shell`
    use_stdio = e.get("SWARMBOX_TEST_GUARD_STDIN") == "1"
    tty_in = None
    tty_out = None
    try:
        if use_stdio:
            tty_in = sys.stdin
            tty_out = sys.stderr
        else:
            tty_in = open("/dev/tty", "r", encoding="utf-8", errors="replace")
            tty_out = open("/dev/tty", "w", encoding="utf-8", errors="replace")
    except OSError:
        return {"action": "same", "reason": "no_tty", **why}

    try:
        env_note = ", copies .env" if prefs.get("copy_env", True) else ""
        head = ("Collision in %s (%s)\033[0m — %d active agent%s already here: %s"
                % (found["repo_name"], found["branch"], n, plural_s, names)) if col else (
                "%s has %d active agent%s in other worktrees\033[0m: %s" % (found["repo_name"], n, plural_s, names))
        tty_out.write(
            "\n  \033[1;35m%s\n"
            "  \033[1;36m[W]\033[0m New worktree (isolated branch%s)   "
            "\033[1m[S]\033[0m Same folder   "
            "\033[2m[C]\033[0m Cancel\n"
            "  Choice [W/s/c]: "
            % (head, env_note)
        )
        tty_out.flush()
        line = tty_in.readline()
    except KeyboardInterrupt:
        try:
            tty_out.write("\n")
            tty_out.flush()
        except OSError:
            pass
        return {"action": "cancel", "reason": "interrupted", **why}
    finally:
        if not use_stdio:
            try:
                tty_in.close()
            except OSError:
                pass
            try:
                tty_out.close()
            except OSError:
                pass

    if line == "":
        return {"action": "cancel", "reason": "eof", **why}
    ans = line.strip().lower()
    if ans in ("c", "cancel", "q", "quit"):
        return {"action": "cancel", "reason": "user_cancel", **why}
    if ans in ("s", "same"):
        return {"action": "same", "reason": "user_same", **why}
    # Default (Enter or w/worktree/y/yes): create isolated worktree
    wt = create_worktree(target_dir, env=e)
    _apply_worktree_labels(tab_id, wt, agent=agent, env=e)
    try:
        if use_stdio:
            sys.stderr.write("  Isolated in worktree %s (%s)\n" % (wt["branch"], wt["path"]))
            sys.stderr.flush()
        else:
            with open("/dev/tty", "w", encoding="utf-8", errors="replace") as f:
                f.write("  \033[1;32m✓\033[0m Isolated in worktree \033[1;36m%s\033[0m\n" % wt["branch"])
                f.flush()
    except OSError:
        pass
    return {"action": "worktree", "path": wt["path"], "branch": wt["branch"], **why}


def _parse_args(argv, takes=(), flags=()):
    opts, rest, i = {}, [], 0
    while i < len(argv):
        x = argv[i]
        if x in takes:
            if i + 1 >= len(argv):
                raise WorktreeError("usage", "%s takes a value" % x)
            opts[x] = argv[i + 1]
            i += 2
        elif x in flags:
            opts[x] = True
            i += 1
        elif x.startswith("-"):
            raise WorktreeError("usage", "unknown option %s" % x)
        else:
            rest.append(x)
            i += 1
    return opts, rest


def run_cli(argv, env=None):
    if not argv:
        raise WorktreeError(
            "usage",
            "command required: inspect, list, scan, remove-orphan, create, status, diff, sync, merge, remove, cleanup, repo-status, undo-merge, fetch, pull, push, verify, recap, guard",
        )
    cmd, a = argv[0], argv[1:]
    if cmd == "inspect":
        _, rest = _parse_args(a)
        if len(rest) != 1:
            raise WorktreeError("usage", "usage: inspect DIR")
        return inspect_dir(rest[0], env=env)
    if cmd == "list":
        _, rest = _parse_args(a)
        if len(rest) > 1:
            raise WorktreeError("usage", "usage: list [REPO_DIR]")
        return list_worktrees(rest[0] if rest else None, env=env)
    if cmd == "scan":
        _, rest = _parse_args(a)
        if rest:
            raise WorktreeError("usage", "usage: scan")
        return scan_worktrees(env=env)
    if cmd == "remove-orphan":
        _, rest = _parse_args(a)
        if len(rest) != 1:
            raise WorktreeError("usage", "usage: remove-orphan PATH")
        return remove_orphan(rest[0], env=env)
    if cmd == "create":
        opts, rest = _parse_args(a, ("--base", "--branch"), ("--no-copy-env",))
        if len(rest) != 1:
            raise WorktreeError("usage", "usage: create DIR [--base REF] [--branch NAME] [--no-copy-env]")
        return create_worktree(
            rest[0],
            base=opts.get("--base"),
            branch=opts.get("--branch"),
            copy_env=False if "--no-copy-env" in opts else None,
            env=env,
        )
    if cmd == "adopt":
        opts, rest = _parse_args(a, ("--base", "--onto"), ())
        if len(rest) != 1:
            raise WorktreeError("usage", "usage: adopt PATH [--base REF] [--onto BRANCH]")
        return adopt_worktree(rest[0], base=opts.get("--base"), env=env, onto=opts.get("--onto"))
    if cmd == "restore":
        opts, rest = _parse_args(a, ("--repo", "--branch", "--base"), ())
        if len(rest) != 1 or "--repo" not in opts or "--branch" not in opts:
            raise WorktreeError("usage", "usage: restore PATH --repo DIR --branch NAME [--base REF]")
        return restore_worktree(rest[0], opts["--repo"], opts["--branch"], base=opts.get("--base"), env=env)
    if cmd == "status":
        opts, rest = _parse_args(a, ("--base", "--commits", "--files"), ())
        if len(rest) != 1:
            raise WorktreeError("usage", "usage: status PATH [--base REF] [--commits N] [--files N]")
        limits = {}
        for flag, name in (("--commits", "commits_limit"), ("--files", "files_limit")):
            if flag in opts:
                if not opts[flag].isdigit() or not 1 <= int(opts[flag]) <= 500:
                    raise WorktreeError("usage", "%s takes a number from 1 to 500" % flag)
                limits[name] = int(opts[flag])
        return status_worktree(rest[0], base=opts.get("--base"), env=env, **limits)
    if cmd == "diff":
        opts, rest = _parse_args(a, ("--base", "--file"), ())
        if len(rest) != 1:
            raise WorktreeError("usage", "usage: diff PATH [--base REF] [--file FILE]")
        return diff_worktree(rest[0], base=opts.get("--base"), file_path=opts.get("--file"), env=env)
    if cmd == "sync":
        opts, rest = _parse_args(a, ("--base",), ("--rebase",))
        if len(rest) != 1:
            raise WorktreeError("usage", "usage: sync PATH [--base REF] [--rebase]")
        return sync_worktree(rest[0], base=opts.get("--base"), rebase="--rebase" in opts, env=env)
    if cmd == "merge":
        opts, rest = _parse_args(a, ("--base",), ("--squash", "--clean"))
        if len(rest) != 1:
            raise WorktreeError("usage", "usage: merge PATH [--base REF] [--squash] [--clean]")
        return merge_worktree(rest[0], base=opts.get("--base"), squash="--squash" in opts, clean="--clean" in opts, env=env)
    if cmd == "remove":
        opts, rest = _parse_args(a, (), ("--force", "--keep-branch"))
        if len(rest) != 1:
            raise WorktreeError("usage", "usage: remove PATH [--force] [--keep-branch]")
        return remove_worktree(rest[0], force="--force" in opts, keep_branch="--keep-branch" in opts, env=env)
    if cmd == "cleanup":
        opts, rest = _parse_args(a, ("--days",), ("--yes", "--table"))
        if len(rest) > 1:
            raise WorktreeError("usage", "usage: cleanup [REPO_DIR] [--days N] [--yes] [--table]")
        try:
            days = int(opts.get("--days", CLEANUP_DAYS))
        except ValueError:
            raise WorktreeError("bad_arg", "--days expects a whole number of days")
        res = cleanup_worktrees(rest[0] if rest else None, days=days, apply="--yes" in opts, env=env)
        return ("__text__", format_cleanup(res), 0 if res["ok"] else 1) if "--table" in opts else res
    if cmd == "repo-status":
        _, rest = _parse_args(a)
        if len(rest) != 1:
            raise WorktreeError("usage", "usage: repo-status DIR")
        return repo_status(rest[0], env=env)
    if cmd == "undo-merge":
        _, rest = _parse_args(a)
        if len(rest) != 1:
            raise WorktreeError("usage", "usage: undo-merge DIR")
        return undo_merge(rest[0], env=env)
    if cmd == "fetch":
        _, rest = _parse_args(a)
        if len(rest) != 1:
            raise WorktreeError("usage", "usage: fetch DIR")
        return fetch_repo(rest[0], env=env)
    if cmd == "pull":
        _, rest = _parse_args(a)
        if len(rest) != 1:
            raise WorktreeError("usage", "usage: pull DIR")
        return pull_repo(rest[0], env=env)
    if cmd == "push":
        opts, rest = _parse_args(a, (), ("--stream",))
        if len(rest) != 1:
            raise WorktreeError("usage", "usage: push DIR [--stream]")
        return push_repo(rest[0], env=env, stream=bool(opts.get("--stream")))
    if cmd == "verify":
        opts, rest = _parse_args(a, ("--cmd",), ())
        if len(rest) != 1:
            raise WorktreeError("usage", "usage: verify DIR [--cmd CMD]")
        return verify_repo(rest[0], cmd=opts.get("--cmd"), env=env)
    if cmd == "recap":
        opts, rest = _parse_args(a, ("--since",), ("--peek", "--text"))
        if len(rest) > 1:
            raise WorktreeError("usage", "usage: recap [REPO_DIR] [--since EPOCH] [--peek] [--text]")
        since = None
        if "--since" in opts:
            if not opts["--since"].isdigit():
                raise WorktreeError("bad_arg", "--since expects epoch seconds")
            since = int(opts["--since"])
        res = recap(rest[0] if rest else None, since=since, mark=not ("--peek" in opts or since is not None), env=env)
        return ("__text__", format_recap(res)) if "--text" in opts else res
    if cmd == "guard":
        opts, rest = _parse_args(a, ("--agent", "--exclude"), ("--shell",))
        if len(rest) > 1:
            raise WorktreeError("usage", "usage: guard [DIR] [--agent NAME] [--exclude TAB] [--shell]")
        target = rest[0] if rest else os.getcwd()
        res = guard_shell_launch(
            target,
            agent=opts.get("--agent", ""),
            exclude_tab=opts.get("--exclude"),
            env=env,
        )
        if "--shell" in opts:
            return ("__shell__", res)
        return res
    raise WorktreeError("usage", "unknown command %s" % cmd)


# The modes a person reads (a table, a text, the path for the shell): their errors are a line on stderr; every other mode answers JSON
# on stdout, which the Web Studio and the sysop read.
HUMAN_MODES = {"cleanup": "--table", "recap": "--text", "guard": "--shell"}


def main(argv):
    if argv[:1] in (["-h"], ["--help"], ["help"]):
        print(__doc__)
        return 0
    human = bool(argv) and HUMAN_MODES.get(argv[0]) in argv[1:]
    try:
        out, rc = run_cli(argv), 0
    except Interrupted as e:
        sys.stderr.write("swarmbox-worktree: %s\n" % e.message)
        return e.status
    except WorktreeError as e:
        rc = EXIT.get(e.code, 1)
        if human:
            sys.stderr.write("swarmbox-worktree: %s\n" % e.message)
        if e.code == "usage":
            sys.stderr.write("try: swarmbox-worktree --help\n")
        if human:
            return rc
        out = {"err": e.code, "msg": e.message}
        out.update(e.extra)
    if isinstance(out, tuple) and len(out) == 2 and out[0] == "__text__":
        sys.stdout.write(out[1])
        return 0
    if isinstance(out, tuple) and len(out) == 3 and out[0] == "__text__":
        print(out[1])
        return out[2]
    if isinstance(out, tuple) and len(out) == 2 and out[0] == "__shell__":
        res = out[1]
        if res.get("action") == "cancel":
            return 130
        if res.get("action") == "worktree" and res.get("path"):
            print(res["path"])
        return 0
    print(json.dumps(out, ensure_ascii=False))
    return 1 if rc == 0 and isinstance(out, dict) and out.get("failed") else rc


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, _on_sigterm)
    try:
        status = swarmbox_agents.run_main(main, sys.argv[1:])
    except Signalled as sig:
        status = 128 + sig.signo
    sys.exit(status)
