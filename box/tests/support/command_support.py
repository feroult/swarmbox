"""The command of the box in a test, in this process."""
import contextlib
import io
import json
import os
import sys
import time
from unittest import mock

from helpers import ROOT

for _d in ("scripts", "cli"):
    sys.path.insert(0, os.path.join(ROOT, "container", _d))
from swarmbox_cli import bot, common, main  # noqa: E402


def cli(*argv, env=None, stdin=""):
    """(exit code, standard output, standard error)"""
    out, err = io.StringIO(), io.StringIO()
    with mock.patch.object(sys, "stdin", io.StringIO(stdin)), contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        rc = main.run(list(argv), env or {}, out, err)
    return rc, out.getvalue(), err.getvalue()


class Command:
    """For a test case with the environment of a box in `self.env`."""

    def cli(self, *argv, stdin="", **env):
        return cli(*argv, env=dict(self.env, **env), stdin=stdin)

    def ok(self, *argv, **kw):
        rc, out, err = self.cli(*argv, **kw)
        self.assertEqual(rc, 0, out + err)
        return json.loads(out) if "--json" in argv else out.rstrip("\n")

    def no(self, code, *argv, **kw):
        rc, out, err = self.cli(*argv, "--json", **kw)
        self.assertEqual([rc != 0, json.loads(out)["error"]["code"]], [True, code], out + err)
        return rc


class OneBox(Command):
    """The tests of a class ask one box, started once: `WORLD` is its test case (CoreWorld, BotsWorld), and `self.world` the box. A test leaves what it
    finds: it closes what it opened, and looks for its own things by their names. The commands that look again after a pause do so at once."""
    WORLD = None

    @classmethod
    def setUpClass(cls):
        super().setUpClass()
        cls.world = cls.WORLD()
        cls.addClassCleanup(cls.end)
        cls.world.setUp()
        cls.env = cls.world.env
        for module in (common, bot):
            quick = mock.patch.object(module, "time", Quick())
            quick.start()
            cls.addClassCleanup(quick.stop)

    @classmethod
    def end(cls):
        if not cls.world.doCleanups():
            raise AssertionError("the box did not end well")


class Quick:
    """The module `time`, whose sleep is short."""

    def __getattr__(self, name):
        return getattr(time, name)

    @staticmethod
    def sleep(seconds):
        time.sleep(min(seconds, 0.01))
