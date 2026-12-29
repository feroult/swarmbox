"""swarmbox voice (docs/voice.md): what turns speech into text in the box."""
from swarmbox_cli.common import action, actions, program

ABOUT = "what turns speech into text: its models, its use of the GPU"


def add(parser):
    sub = actions(parser)
    p = action(sub, "model", "the models, and bringing one", lambda args: runs(args, "model", args.what, *([args.name] if args.name else [])))
    p.add_argument("what", nargs="?", choices=("list", "fetch", "remove"), default="list")
    p.add_argument("name", nargs="?", metavar="MODEL")
    action(sub, "gpu", "the part that uses the GPU", lambda args: runs(args, "gpu", args.what)).add_argument("what", nargs="?", choices=("status", "install", "remove"), default="status")


def runs(args, *argv):
    return program("swarmbox-addon", ["run", "voice", "swarmbox-voice", "--"] + list(argv), args.env)
