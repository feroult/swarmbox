"""Which group a command line is of. A group is a module with ABOUT (one line) and add(parser)."""
import importlib
import json
import os
import pkgutil
import sys

from . import common


def groups(env):
    """The groups of the box, and the one each addon brings in its folder `cli`: {name: its module}."""
    here = os.path.dirname(os.path.abspath(__file__))
    addons = env.get("SWARMBOX_IMAGE_ADDONS_DIR") or next(p for p in (os.path.join(here, "..", "..", "addons"), "/usr/local/lib/swarmbox/addons") if os.path.isdir(p) or p[0] == "/")
    try:
        brought = [os.path.join(addons, a, "cli") for a in sorted(os.listdir(addons))]
    except OSError:
        brought = []
    sys.modules["swarmbox_cli"].__path__[1:] = [d for d in brought if os.path.isdir(d)]
    return sorted(m.name for m in pkgutil.iter_modules(sys.modules["swarmbox_cli"].__path__) if m.name not in ("common", "main"))


def run(argv, env=None, out=None, err=None):
    env = dict(os.environ) if env is None else env
    out, err = out or sys.stdout, err or sys.stderr
    names = groups(env)
    word = argv[0] if argv else "help"
    if word in ("help", "-h", "--help"):
        out.write("usage: swarmbox GROUP ACTION ...\n\n" + "".join("  %-10s %s\n" % (n, importlib.import_module("swarmbox_cli." + n).ABOUT) for n in names))
        out.write("\n  swarmbox GROUP --help lists its actions. --json, after an action, prints JSON.\n")
        return 0
    as_json = "--json" in argv
    machine = None
    try:
        if word not in names:
            raise common.Usage("unknown group '%s'" % word, "swarmbox")
        group = importlib.import_module("swarmbox_cli." + word)
        machine = getattr(group, "machine_error", None)
        parser = common.Parser(prog="swarmbox " + word, description=group.ABOUT)
        group.add(parser)
        rest = argv[1:]
        if rest[:1] == ["help"]:
            rest = ["--help"]
        args = parser.parse_args(rest)
        args.env, args.out = env, out
        return args.run(args) or 0
    except common.Shown:
        return 0
    except common.Failure as e:
        special = machine(argv[1:], e) if as_json and machine else None
        if as_json:
            out.write(json.dumps(special or {"error": {"code": e.code, "message": e.message}}) + "\n")
        else:
            err.write("swarmbox: %s\n" % e.message)
            if e.where:
                err.write("try: %s --help\n" % e.where)
        return e.exit
    except BrokenPipeError:
        os.dup2(os.open(os.devnull, os.O_WRONLY), sys.stdout.fileno())
        return 0
