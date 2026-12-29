"""swarmbox open (docs/previews.md): a file, a folder or an address, before the eyes of the person: in the Web Studio that is open, wherever it is."""
from .common import program

ABOUT = "show a file or an address to the person"


def add(parser):
    parser.add_argument("what", metavar="FILE|URL")
    parser.set_defaults(run=lambda args: program("swarmbox-open", [args.what], args.env))
