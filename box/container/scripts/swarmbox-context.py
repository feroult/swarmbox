#!/usr/bin/env python3
"""swarmbox-context: what an agent that begins here can read first (docs/bots.md, "What an agent reads first").

  swarmbox-context AGENT COMMIT      the file, or nothing; AGENT begins in this folder, which is at COMMIT

Run by the shell function of an agent before it starts it (swarmbox_agents.py, _sb_context), in a terminal and for the Chat. It asks the bots of
the box by their API (bots-v1, `contexts`) and knows none of them. While the text is written it says so in one still line of the terminal (cut to
its width: a line that wraps would stay behind), at most WAIT_S, and Enter begins at once: without it, or with the one before when there is one.
The Chat (SWARMBOX_LAUNCH_WORDS=1) waits too, without a line, when there is no text at all: its card says so. Where there is neither a terminal
nor a Chat nobody would know why, so it does not wait. At the end it tells how the agent began. A box without bots, or whose bots
do not answer, starts agents all the same: it prints nothing, and always exits 0.

Environment: HC_TERMINAL_ID (the tab, or the chat), SWARMBOX_LAUNCH_WORDS=1 (the Chat starts it), SWARMBOX_CONTEXT=0 (the person wants none), HOME, SB_RUN_DIR.
"""
import os
import re
import select
import shutil
import sys
import termios
import time

for _d in (os.path.dirname(os.path.realpath(__file__)), "/usr/local/lib/swarmbox"):
    if os.path.isfile(os.path.join(_d, "swarmbox_core.py")):
        sys.path.insert(0, _d)
        break
import swarmbox_core as core  # noqa: E402

WAIT_S = 30.0
LOOK_S = 0.2
TIMEOUT_S = 5.0
WHY = {"new": "first time", "prefetch": "first time", "behind": "many files or its docs changed since the last one", "stale": "the last one is old",
       "changed": "many files changed"}


def words(said):
    """The line of the terminal: what is being written, why, and what Enter does."""
    why = WHY.get(said["reason"])
    name = re.sub(r"[\x00-\x1f\x7f]", "", said["repository"]) or "this repository"
    return "%s: %s the context of %s%s - Enter starts %s" % (
        said["by"], "rewriting" if said["file"] else "preparing", name, " (%s)" % why if why else "", "with the last one" if said["file"] else "without it")


class Line:
    """The line, while it shows: what is typed is not echoed over it."""

    def __init__(self, text):
        fd = sys.stderr.fileno()
        self.was = termios.tcgetattr(0)
        quiet = list(self.was)
        quiet[3] &= ~termios.ECHO
        termios.tcsetattr(0, termios.TCSANOW, quiet)
        width = os.get_terminal_size(fd).columns or shutil.get_terminal_size().columns
        sys.stderr.write("\r\033[2K\033[2m%s\033[0m" % text[:max(1, width - 1)])
        sys.stderr.flush()

    def end(self):
        termios.tcsetattr(0, termios.TCSANOW, self.was)
        sys.stderr.write("\r\033[2K")
        sys.stderr.flush()


def wait(bots, commit, said):
    """Until it is written. (what there is then, whether the person skipped)"""
    line, end = Line(words(said)), time.monotonic() + WAIT_S
    try:
        while said["state"] == "writing" and time.monotonic() < end:
            if select.select([0], [], [], LOOK_S)[0]:
                os.read(0, 4096)
                return said, True
            said = bots.call("GET", "/contexts?commit=" + commit)
        return said, False
    finally:
        line.end()


def wait_unseen(bots, commit, said):
    """The same for the Chat, which has no terminal to say it on."""
    end = time.monotonic() + WAIT_S
    while said["state"] == "writing" and time.monotonic() < end:
        time.sleep(LOOK_S)
        said = bots.call("GET", "/contexts?commit=" + commit)
    return said


def main(argv):
    if len(argv) != 2 or argv[0].startswith("-"):
        if argv[:1] in (["--help"], ["-h"], ["help"]):
            print(__doc__.split("\n\n")[1])
            return 0
        print("swarmbox-context: AGENT COMMIT\ntry: swarmbox-context --help", file=sys.stderr)
        return 2
    agent, commit = argv
    home = os.environ.get("HOME") or "/"
    tab = os.environ.get("HC_TERMINAL_ID") or ""
    here = {"agent": agent, "tab": tab if re.fullmatch(r"[A-Za-z0-9_.:@-]{1,64}", tab) else None, "folder": core.place_of(os.getcwd(), home), "commit": commit}
    bots = core.Core(client="launcher", timeout=TIMEOUT_S, part="bots")
    given, outcome = None, None
    try:
        if os.environ.get("SWARMBOX_CONTEXT") == "0":
            outcome = "off"
        else:
            said = bots.call("POST", "/contexts", here)
            if said["state"] == "writing" and os.isatty(0) and os.isatty(2):
                said, skipped = wait(bots, commit, said)
                outcome = "skipped" if skipped else None
            elif said["state"] == "writing" and not said["file"] and os.environ.get("SWARMBOX_LAUNCH_WORDS") == "1":
                said = wait_unseen(bots, commit, said)
            given = said["file"] and core.place_path(said["file"], home)
            if given and not (os.path.isfile(given) and os.path.getsize(given)):
                given = None
        bots.call("POST", "/contexts/began", dict(here, given=bool(given), outcome=outcome))
    except (core.CoreError, OSError):
        pass
    if given:
        print(given)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except KeyboardInterrupt:
        sys.exit(130)
