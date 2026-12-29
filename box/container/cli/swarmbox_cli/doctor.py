"""swarmbox doctor (docs/doctor.md): what is not well in the box, and what to do. It looks by itself, not through the box: it must answer when nothing else does."""
from .common import program

ABOUT = "what is not well in the box, and what to do"


def add(parser):
    parser.add_argument("--json", action="store_true", help="print JSON")
    parser.add_argument("--no-color", action="store_true")
    parser.set_defaults(run=lambda args: program("swarmbox-doctor", [f for f, on in (("--json", args.json), ("--no-color", args.no_color)) if on], args.env))
