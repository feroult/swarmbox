#!/usr/bin/python3 -S
"""The command of the box (docs/commands.md): `swarmbox GROUP ACTION`. Each group is a module of swarmbox_cli/ and is a client of an API of the box; nothing here
changes the box by itself. Standard library only."""
import os
import sys

for _d in (os.path.dirname(os.path.realpath(__file__)), "/usr/local/lib/swarmbox/cli"):
    if os.path.isdir(os.path.join(_d, "swarmbox_cli")):
        sys.path[:0] = [_d, os.path.join(_d, "..", "scripts"), "/usr/local/lib/swarmbox"]
        break
from swarmbox_cli import main  # noqa: E402

if __name__ == "__main__":
    sys.exit(main.run(sys.argv[1:]))
