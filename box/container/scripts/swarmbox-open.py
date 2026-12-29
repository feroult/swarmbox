#!/usr/bin/env python3
"""swarmbox-open: open an http(s) URL, or a file of the box, from inside the box on the user's side.

A file (an absolute or relative path of an existing file, or file:///path) opens in the Web Studio's file viewer, at home and
through the tunnel alike; with no Web Studio connected the absolute path is printed for the user to click. A server of the box
is not a file: share its port with `swarmbox preview share` and open the address it prints.

Installed as /usr/local/bin/swarmbox-open, symlinked as /usr/local/bin/xdg-open,
and set as $BROWSER so agents (Claude Code, Codex, OpenCode, Antigravity, gh,
etc.) that click or open an external link do not fail with "Couldn't open your
browser".

It asks the core (docs/core.md, `show`), which tells everyone who has the box before them: the Web Studio opens it (or shows a one-tap toast
when the browser blocks it) and the cockpit copies the URL and shows it as a link. Exit 0 when somebody saw it. With nobody there, or no core,
exit 1, so the calling agent still prints the URL: the terminal's clipboard gets it too (OSC 52 on /dev/tty).

SWARMBOX_TEST_TTY replaces /dev/tty (tests).
"""
import base64
import os
import sys
import urllib.parse

for _d in (os.path.dirname(os.path.realpath(__file__)), "/usr/local/lib/swarmbox"):
    if os.path.isfile(os.path.join(_d, "swarmbox_core.py")):
        sys.path.insert(0, _d)
        break
import swarmbox_core as core  # noqa: E402

MAX_URL_LENGTH = 4096


def validate_url(raw):
    """Return a clean http(s) URL string, or None when invalid/disallowed."""
    if not isinstance(raw, str):
        return None
    url = raw.strip()
    if not url or len(url) > MAX_URL_LENGTH:
        return None
    if any(ord(ch) < 0x20 or ord(ch) == 0x7F or ch.isspace() for ch in url):
        return None
    parsed = urllib.parse.urlsplit(url)
    if parsed.scheme.lower() not in ("http", "https") or not parsed.netloc:
        return None
    return url


def file_target(raw):
    """The absolute path of an existing file named by raw (a path or a file:// URL), else None."""
    if not isinstance(raw, str) or not raw.strip():
        return None
    p = raw.strip()
    if p.lower().startswith("file://"):
        parsed = urllib.parse.urlsplit(p)
        if parsed.netloc not in ("", "localhost"):
            return None
        p = urllib.parse.unquote(parsed.path)
        # file:///abs/x.md#L10 and friends: the fragment is a line, not part of the name
    p = os.path.abspath(os.path.expanduser(p))
    return p if os.path.isfile(p) else None


def show(what, target):
    """Ask the box to open it. How many people have the box before them: they saw it."""
    try:
        return core.Core(client="open", timeout=3.0).call("POST", "/show/actions", {"action": what, "target": target, "args": {}})["result"]["seen_by"]
    except core.CoreError:
        return 0


def emit_osc52(url):
    """Copy url to the host clipboard via OSC 52 on /dev/tty when available."""
    tty_path = os.environ.get("SWARMBOX_TEST_TTY") or "/dev/tty"
    b64 = base64.b64encode(url.encode("utf-8")).decode("ascii")
    seq = f"\x1b]52;c;{b64}\x07".encode("ascii")
    try:
        with open(tty_path, "wb") as fh:
            fh.write(seq)
            fh.flush()
        return True
    except OSError:
        return False


def main(argv=None):
    args = list(sys.argv[1:] if argv is None else argv)
    usage = "usage: swarmbox-open <http(s)://url | file>   (a file named like an option or `help`: swarmbox-open -- FILE)\n"
    if args and args[0] == "--":
        args = args[1:]
    elif args and args[0] in ("-h", "--help", "help"):
        sys.stdout.write(usage)
        return 0
    elif args and args[0].startswith("-"):
        sys.stderr.write("swarmbox-open: unknown option %s\ntry: swarmbox-open --help\n" % args[0])
        return 2
    if len(args) != 1:
        sys.stderr.write(usage)
        return 2

    url = validate_url(args[0])
    if not url:
        path = file_target(args[0])
        if not path:
            sys.stderr.write("swarmbox-open: not an http(s) URL nor an existing file: %s\n" % args[0])
            return 2
        if show("file", path):
            return 0
        # nobody saw it: the path is what the user clicks (the Studio and the cockpit make it a link)
        print(path)
        return 1

    if show("url", url):
        return 0

    # Plain terminal fallback: copy to host clipboard if a tty is attached, then exit 1
    # so the calling agent still prints the URL for the user to open manually.
    copied = emit_osc52(url)
    if _stderr_is_tty():
        sys.stderr.write("swarmbox-open: nobody has the box open%s\n"
                         % ("; the URL was copied to the clipboard" if copied else ""))
    return 1


def _stderr_is_tty():
    try:
        return sys.stderr.isatty()
    except (AttributeError, ValueError):
        return False


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(130)
