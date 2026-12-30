"""The environment of a fast test: that of a CI runner, wherever the suite runs.

A box in use has variables of its own (SB_STATE_DIR, SWARMBOX_NAME, the tokens of its agents) and a home with its state. A test that inherits them reads the
box it runs in, and passes or fails by it. So a fast file starts with what is in KEEP, the switches of the suite itself, a PATH without the programs of
the box, and an empty home. The slow files keep the environment they are given: they are for the real programs, and only a container runs them.

It cannot reach the containers of the machine either: before every other program comes a guard under the names of REAL. A fake of a test comes before the
guard; when the fake is missing or cannot be run (a noexec folder, a file still open for writing), a shell goes on along PATH, and the real podman
once fetched a real image that way. The guard fails, and the runner fails the run that called it.

`runner.py` gives this to every fast file. A file run by hand gets it from `import clean_env`, which `helpers.py` does too (fast/test_layout.py checks that each
file has one of the two).
"""
import atexit
import os
import shutil
import socketserver
import sys
import tempfile

_BOX = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
FAST = (os.path.join(_BOX, "tests", "fast"), os.path.join(os.path.dirname(_BOX), "web", "tests", "fast"))   # the box's, and those of the pages
KEEP = ("PATH", "TMPDIR", "LANG", "LC_ALL", "LC_CTYPE", "USER", "LOGNAME")
# the switches of the suite (tests/README.md), and those of python for a run by hand
SWITCHES = ("SWARMBOX_TEST", "SWARMBOX_RUNNER_", "SWARMBOX_IMAGE_", "SWARMBOX_REAL_", "SB_TEST_", "PYTHON")
DONE = "SWARMBOX_TEST_CLEAN"      # set once it is clean: what a test starts keeps what the test gave it
BOX_PROGRAMS = "/usr/local/lib/swarmbox/"
OF_THE_BOX = ("hc", "herdr-core", "swarmbox")
REAL = ("podman", "docker", "buildah", "skopeo")
GUARD = """#!/bin/sh
echo "${0##*/} $* (in $PWD)" >> "${0%/*}/reached"
echo "a fast test called the real ${0##*/}: its fake is not on PATH, or could not be run" >&2
exit 125
"""


# shutdown() of a server waits for its loop to look: half a second by default, in every test that has one
socketserver.BaseServer.serve_forever.__defaults__ = (0.01,)


def is_fast(path):
    return os.path.dirname(os.path.abspath(path)) in FAST


def wants_clean(program):
    """Whether a python file run by hand gets the clean environment: every test but the slow ones, wherever it is. A copy of a fast test in another
    folder (an old version, to compare) once ran in that of the box in use, and wrote over the journal of its bots."""
    folder, name = os.path.split(os.path.abspath(program or "."))
    return name.startswith("test_") and os.path.basename(folder) != "slow"


def _of_the_box(folder, name):
    return name in OF_THE_BOX or os.path.realpath(os.path.join(folder, name)).startswith(BOX_PROGRAMS)


class Place:
    """A folder for the homes of a run, and the PATH they share: that of `env` without the programs of a box in use, nor what an agent puts before
    them. A folder that has some among others (/usr/local/bin: `hc` beside `node`) is replaced by one of links to the others."""

    def __init__(self, env):
        self.dir = tempfile.mkdtemp(prefix="sbhome-")
        self.guard = os.path.join(self.dir, "guard")
        os.mkdir(self.guard)
        for n in REAL:
            with open(os.path.join(self.guard, n), "w") as f:
                f.write(GUARD)
            os.chmod(f.name, 0o755)
        folders = [self.guard]
        for d in env.get("PATH", "/usr/bin:/bin").split(os.pathsep):
            if not d or d.startswith(BOX_PROGRAMS) or "/.claude/" in d or not os.path.isdir(d):
                continue
            names = os.listdir(d)
            keep = [n for n in names if not _of_the_box(d, n)] if len(names) < 1000 else names      # not the system's folder of all programs
            if len(keep) < len(names):
                links = os.path.join(self.dir, "bin%d" % len(folders))
                os.mkdir(links)
                for n in keep:
                    os.symlink(os.path.join(d, n), os.path.join(links, n))
                d = links
            folders.append(d)
        self.path = os.pathsep.join(folders)

    def cleaned(self, env):
        """`env` as a fast test gets it, with an empty home of its own."""
        out = {k: v for k, v in env.items() if k in KEEP or k.startswith(SWITCHES)}
        out.setdefault("LANG", "C.UTF-8")
        out.update({"PATH": self.path, "HOME": tempfile.mkdtemp(prefix="home-", dir=self.dir), DONE: "1"})
        return out

    def enter(self):
        """Make this process a clean one."""
        env = self.cleaned(os.environ)
        os.environ.clear()
        os.environ.update(env)

    def reached(self):
        """The calls that got to the guard, one a line."""
        try:
            with open(os.path.join(self.guard, "reached")) as f:
                return f.read().splitlines()
        except OSError:
            return []

    def remove(self):
        shutil.rmtree(self.dir, ignore_errors=True)


def _by_hand():
    if DONE in os.environ or not wants_clean(sys.argv[0]):
        return
    place, me = Place(os.environ), os.getpid()
    atexit.register(lambda: os.getpid() == me and place.remove())
    place.enter()


_by_hand()
