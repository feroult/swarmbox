"""swarmbox t3 (docs/t3.md): T3 Code, another client of the box."""
from swarmbox_cli.common import action, actions, program

ABOUT = "T3 Code: a link that lets one device in"


def add(parser):
    action(actions(parser), "pair", "a link that opens it in one browser or phone, for 15 minutes: it is a password", lambda args: program("swarmbox-t3", ["pair"], args.env))
