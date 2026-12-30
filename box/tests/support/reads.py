"""What each fast test reads of the repository, and so which tests an edit can break: the selection of `sh tests/run.sh loop`.

A test that passed passes again while everything it read is the same. So the loop starts each program of a test with a small library (reads.c, by
LD_PRELOAD) that logs the files it opens, the folders it lists and the names it asks about, and keeps, for a file that passed, what each of them was.
The next loop runs the files for which one is not so any more, those that failed, those it does not know yet, and the guards. Nobody writes down which
test belongs to which file, and a test that reads the edited one is never left out.

What it does not see: the machine (its programs, its clock, its network), a program that is not linked with the C library (esbuild), and a link on the
way to a file that leads elsewhere now. That, and a flaky test, is for `commit` and `fast`, which take nothing from here: they run all their files, without the library. Linux with a C compiler only; elsewhere, and with
SWARMBOX_RUNNER_SELECT=areas, the loop selects by the table of areas.py.
"""
import ctypes
import hashlib
import importlib.machinery
import json
import os
import shutil
import stat
import subprocess
import sys

import clean_env

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
SOURCE = os.path.join(HERE, "reads.c")
VERSION = 2
LEFT_OUT = (".git", "node_modules", "__pycache__", ".devenv")      # folders that no test looks into for what may change while it runs
KEPT = 4      # the last states a file passed in: going back to a branch, or taking an edit back, runs nothing again
# what the runner itself does to every test, or has read before the test does; the programs a test is skipped without; what does not matter to one
OF_ALL = ("areas.py", "clean_env.py", "reap_run.py", "runner.py", "js_reporter.mjs", "reads.c", "reads.py")
PROGRAMS = ("node", "shellcheck", "actionlint", "dash", "zsh", "jq", "cc", "strace")
NO_MATTER = ("SWARMBOX_TEST_READS", "SWARMBOX_TEST_TIMINGS", "SWARMBOX_RUNNER_SELECT", "SWARMBOX_RUNNER_PARALLEL", "SWARMBOX_TESTS_DIR")


def folder():
    """Where the library and the memory are kept; SWARMBOX_TEST_READS names another one (the tests of this)."""
    return os.environ.get("SWARMBOX_TEST_READS") or os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.join(os.path.expanduser("~"), ".cache"), "swarmbox-tests")


def wanted():
    return sys.platform.startswith("linux") and os.environ.get("SWARMBOX_RUNNER_SELECT") != "areas"


def library():
    """The library, built when its source changed; None when it cannot be (no compiler, a home that cannot be written)."""
    with open(SOURCE, "rb") as f:
        name = "reads-%s.so" % hashlib.sha256(f.read()).hexdigest()[:12]
    out = os.path.join(folder(), name)
    if _loads(out):
        return out
    cc = shutil.which("cc") or shutil.which("gcc") or shutil.which("clang")
    if not cc:
        return None
    new = "%s.%d" % (out, os.getpid())
    try:
        os.makedirs(folder(), exist_ok=True)
        done = subprocess.run([cc, "-O2", "-shared", "-fPIC", "-o", new, SOURCE, "-ldl"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if done.returncode == 0 and _loads(new):
            os.replace(new, out)
            return out
        os.unlink(new)
    except OSError:
        pass
    return None


def _loads(path):
    """Whether it is there, whole: what cannot be loaded is only complained of, and the program runs without it."""
    return os.path.exists(path) and subprocess.run(["true"], env=dict(os.environ, LD_PRELOAD=path), stderr=subprocess.PIPE).stderr == b""


def _followed():
    """The tree that the library in this process follows ("<root>/"), or None. The library takes its variables out of the environment."""
    lib = ctypes.CDLL(None)
    if not hasattr(lib, "sbreads_root"):
        return None
    lib.sbreads_root.restype = ctypes.c_char_p
    return os.fsdecode(lib.sbreads_root())


def begin(argv, root=ROOT):
    """Start this program again with the library in it: a forked unit reads files in its own process too. Returns when it is there, or cannot be."""
    if not wanted() or root + os.sep in (os.environ.get("SBREADS_ROOT"), _followed()):
        return
    lib = library()
    if lib:
        env = dict(os.environ, LD_PRELOAD=lib, SBREADS_ROOT=root + os.sep)
        os.execve(sys.executable, [sys.executable] + argv, env)


def on(root=ROOT):
    """Whether the library is in this process, for this tree."""
    return wanted() and _followed() == root + os.sep


def follow(log):
    """From here on this process, and all it starts, log to `log`. An import lists the folders of sys.path: that is not a test that looks at what is
    in them, or a new test file would run all the others. It asks for a name in each folder until one has it."""
    lib = ctypes.CDLL(None)
    lib.sbreads_to(os.fsencode(log))
    finder = importlib.machinery.FileFinder
    fill, find = finder._fill_cache, finder.find_spec

    def quietly(self):
        lib.sbreads_importing(1)
        try:
            fill(self)
        finally:
            lib.sbreads_importing(0)

    def asking(self, name, target=None):
        spec = find(self, name, target)
        if spec is None:
            for end in ("", ".py"):
                lib.sbreads_ask(os.fsencode(os.path.join(self.path, name.rpartition(".")[2] + end)))
        return spec
    finder._fill_cache, finder.find_spec = quietly, asking


def _name(kind, path):
    """What a line of the log is about: (kind, path). Of git's own files it is which files are tracked (the guards, which always run, see to the rest);
    a compiled file is its source."""
    parts = path.replace("\1", "\n").rstrip("/").split("/")
    if ".git" in parts:
        return "G", ""
    if "__pycache__" in parts:
        if kind != "R" or not path.endswith(".pyc"):
            return None
        return "R", "/".join(parts[:-2] + [parts[-1].split(".")[0] + ".py"])
    return kind, "/".join(parts)


def parse(text):
    """{(kind, path from the root)} of a log; None when the log is not whole. A file that was read needs no line that it is there."""
    lines = [x for x in text.split("\n") if x]
    if any(len(x) < 2 or x[1] != " " or x[0] == "!" for x in lines):
        return None
    found = set(_name(x[0], x[2:]) for x in lines) - {None}
    return set(x for x in found if x[0] != "E" or ("R", x[1]) not in found)


class Now:
    """What the files are now, each looked at once."""

    def __init__(self, root=ROOT):
        self.root, self.known = root, {}

    def state(self, kind, path):
        key = kind + " " + path
        if key not in self.known:
            self.known[key] = base() if kind == "=" else self._look(kind, os.path.join(self.root, path))
        return self.known[key]

    def _look(self, kind, full):
        try:
            if kind == "G":
                return _hash(subprocess.run(["git", "-C", self.root, "ls-files", "-z"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout)
            if kind == "E":
                s = os.lstat(full)
                link = "l%s " % os.readlink(full) if stat.S_ISLNK(s.st_mode) else ""
                if link:
                    s = os.stat(full) if os.path.exists(full) else s
                return "%s%o" % (link, s.st_mode) + ("" if stat.S_ISDIR(s.st_mode) else " %d" % s.st_size)
            if kind == "R" and not os.path.isdir(full):
                with open(full, "rb") as f:
                    return _hash(f.read()) + ("x" if os.access(full, os.X_OK) else "")
            with os.scandir(full) as d:
                names = sorted(e.name + ("@" if e.is_symlink() else "/" if e.is_dir() else "") for e in d if e.name != "__pycache__")
            return _hash(os.fsencode("\0".join(names)))
        except OSError:
            return "-"


def _hash(data):
    return hashlib.sha256(data).hexdigest()[:16]


def base():
    """What every test stands on beside the files it reads: another python or node, another way to start it, a program that is there now, is another
    state."""
    h = hashlib.sha256(sys.version.encode())
    for name in PROGRAMS:
        where = shutil.which(name)
        s = os.stat(where) if where and name == "node" else None
        h.update(("%s %s %s\n" % (name, where, s and (s.st_size, s.st_mtime_ns))).encode())
    for name, value in sorted(os.environ.items()):
        if name.startswith(("LANG", "LC_") + clean_env.SWITCHES) and name not in NO_MATTER:
            h.update(("%s=%s\n" % (name, value)).encode("utf-8", "surrogateescape"))
    for name in OF_ALL:
        with open(os.path.join(HERE, name), "rb") as f:
            h.update(f.read())
    return h.hexdigest()[:16]


class Memory:
    """{test file: {"failed": bool, "passed": [{what it read: state}]}}, in the cache folder of the user, for all the worktrees of the repository."""

    def __init__(self, path=None, root=ROOT):
        self.path, self.now = path or os.path.join(folder(), "reads.json"), Now(root)
        self.files, self.before = self._load(), self._folders()

    def _load(self):
        """What is kept, without what is not as learn() writes it: such a file is not known."""
        try:
            with open(self.path) as f:
                data = json.load(f)
            files = data["files"].items() if data["version"] == VERSION else ()
            return dict((f, {"failed": e["failed"], "passed": e["passed"]}) for f, e in files if self._whole(e))
        except (OSError, ValueError, KeyError, TypeError, AttributeError):
            return {}

    @staticmethod
    def _whole(e):
        return (isinstance(e, dict) and isinstance(e.get("failed"), bool) and isinstance(e.get("passed"), list)
                and all(isinstance(p, dict) and "= " in p and all(k[1:2] == " " and isinstance(v, str) for k, v in p.items()) for p in e["passed"]))

    def _folders(self):
        """What is in each folder before the tests run: what comes or goes meanwhile, a test may have seen or not."""
        now, out, todo = Now(self.now.root), {}, [""]
        while todo:
            at = todo.pop()
            out[at] = now.state("L", at)
            try:
                with os.scandir(os.path.join(self.now.root, at)) as d:
                    todo += [os.path.join(at, e.name) for e in d if e.is_dir(follow_symlinks=False) and e.name not in LEFT_OUT]
            except OSError:      # gone already, or not to be read
                pass
        return out

    def why(self, rel):
        """Why the file has to run ("new", "failed", or the first thing that changed); None: it passed with all as it is."""
        known = self.files.get(rel)
        if not known:
            return "new"
        if known["failed"]:
            return "failed"
        changed = "new"
        for seen in known["passed"]:
            changed = next((k for k, was in seen.items() if self.now.state(k[0], k[2:]) != was), None)
            if changed is None:
                return None
        return changed

    def select(self, fast_files, since=()):
        """{file: why} of what has to run; `since`: paths whose readers run even if they passed with them as they are (loop --since)."""
        out = dict((f, w) for f, w in ((f, self.why(f)) for f in fast_files) if w)
        for f in fast_files if since else ():
            seen = self.files.get(f, {}).get("passed") or [{}]
            out.update((f, p) for p in since if f not in out and any(k + " " + p in seen[0] for k in "REL"))
        return out

    def learn(self, ran, began):
        """`ran`: {file: (whether it passed, the text of its logs)}, of files that ran whole. What changed while they ran proves nothing."""
        now, files = Now(self.now.root), self._load()
        for rel, (passed, text) in ran.items():
            old = files.get(rel) or {"failed": False, "passed": []}
            found = parse(text)
            seen = dict(("%s %s" % x, now.state(*x)) for x in (found or set()) | {("=", "")})
            if passed and (not found or any(self._touched(now, k[0], k[2:], began) for k in seen)):
                files[rel] = {"failed": True, "passed": old["passed"]}
            elif passed:
                files[rel] = {"failed": False, "passed": [seen] + [p for p in old["passed"] if p != seen][:KEPT - 1]}
            else:
                files[rel] = {"failed": True, "passed": old["passed"]}
        new = "%s.%d" % (self.path, os.getpid())
        try:
            os.makedirs(os.path.dirname(self.path), exist_ok=True)
            with open(new, "w") as f:
                json.dump({"version": VERSION, "files": files}, f, separators=(",", ":"))
            os.replace(new, self.path)
        except OSError:
            pass

    def _touched(self, now, kind, path, began):
        """Whether it changed since `began`. The time of a change (ctime) is of any: content put back with its old date, a file moved over it, its mode.
        What is not there, and what a folder holds, is told by the folder."""
        if kind in "=G":
            return False
        full = os.path.join(self.now.root, path)
        try:
            is_dir = os.path.isdir(full)
            if not is_dir and max(os.lstat(full).st_ctime, os.stat(full).st_ctime) > began:
                return True
        except OSError:
            is_dir = False
        at = path if is_dir and kind != "E" else os.path.dirname(path)
        while at and at not in self.before and not os.path.isdir(os.path.join(self.now.root, at)):
            at = os.path.dirname(at)      # nor was its folder there
        return at in self.before and self.before[at] != now.state("L", at)
