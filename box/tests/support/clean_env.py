"""The environment of a fast test: that of a CI runner, wherever the suite runs.

A box in use has variables of its own (SB_STATE_DIR, SWARMBOX_NAME, the tokens of its agents) and a home with its state. A test that inherits them reads the
box it runs in, and passes or fails by it. So a fast file starts with what is in KEEP, the switches of the suite itself, a PATH without the programs of
the box, and an empty home. The slow files keep the environment they are given: they are for the real programs, and only a container runs them.

`runner.py` gives this to every fast file. A file run by hand gets it from `import clean_env`, which `helpers.py` does too (fast/test_layout.py checks that each
file has one of the two).
"""
import atexit
import os
import shutil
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


def is_fast(path):
    return os.path.dirname(os.path.abspath(path)) in FAST


def _of_the_box(folder, name):
    return name in OF_THE_BOX or os.path.realpath(os.path.join(folder, name)).startswith(BOX_PROGRAMS)


class Place:
    """A folder for the homes of a run, and the PATH they share: that of `env` without the programs of a box in use, nor what an agent puts before
    them. A folder that has some among others (/usr/local/bin: `hc` beside `node`) is replaced by one of links to the others."""

    def __init__(self, env):
        self.dir = tempfile.mkdtemp(prefix="sbhome-")
        folders = []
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

    def remove(self):
        shutil.rmtree(self.dir, ignore_errors=True)


def _by_hand():
    if DONE in os.environ or not is_fast(sys.argv[0] or "."):
        return
    place, me = Place(os.environ), os.getpid()
    atexit.register(lambda: os.getpid() == me and place.remove())
    place.enter()


_by_hand()
