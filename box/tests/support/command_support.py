"""The command of the box in a test, in this process."""
import contextlib
import io
import json
import os
import sys
from unittest import mock

from helpers import ROOT

for _d in ("scripts", "cli"):
    sys.path.insert(0, os.path.join(ROOT, "container", _d))
from swarmbox_cli import main  # noqa: E402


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
