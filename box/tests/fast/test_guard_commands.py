"""A command that a guide, a message or a note tells a person or an agent to run exists: its group, its action and its options."""
import argparse
import importlib
import os
import re
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

sys.path[:0] = [os.path.join(ROOT, "container", "cli"), os.path.join(ROOT, "container", "scripts")]
from swarmbox_cli import common, main  # noqa: E402

TEXT = (".md", ".py", ".sh", ".mjs", ".js", ".html", ".nix", ".conf")
WHERE = ("docs", "container", os.path.join("..", "web"))
# what the command of the host does by itself with the name of a group, and the pages that keep how a thing was before
HOST = {"addon": {"prefetch", "status"}}
SAID = re.compile(r"swarmbox ([a-z0-9-]+)((?: +(?:--?[a-zA-Z][a-z-]*|[a-z][a-z-]*(?:\|[a-z][a-z-]*)*))*)")
EXECUTORS = r"addon|agents|agent-auth|box|browser|disk|doctor|mcp|podman|pubkey|stack|state|tabs|usage|worktree|sysop|voice|models|t3"


def parsers():
    out = {}
    for name in main.groups(dict(os.environ)):
        top = common.Parser(prog=name)
        importlib.import_module("swarmbox_cli." + name).add(top)
        subs = [a for a in top._actions if isinstance(a, argparse._SubParsersAction)]
        out[name] = (top, subs[0].choices if subs else {})
    return out


def options(parser):
    return {o for a in parser._actions for o in a.option_strings}


def code_of(rel, text):
    """The parts of a file that are a command to type: `code` and code blocks of a page, `code` in the rest."""
    if rel.endswith(".md"):
        for block in re.findall(r"^```.*?\n(.*?)^```", text, re.S | re.M):
            for line in block.split("\n"):
                yield re.sub(r"\s#.*|\s{2,}.*", "", line)
        text = re.sub(r"^```.*?^```", "", text, flags=re.S | re.M)
    yield from re.findall(r"`([^`\n]+)`", text)


def files():
    for top in WHERE:
        for d, dirs, names in os.walk(os.path.join(ROOT, top)):
            dirs[:] = [x for x in dirs if x not in ("node_modules", "__pycache__", "dist", "vendor", "tests")]
            for n in names:
                if n.endswith(TEXT) or n == "swarmbox-host":
                    p = os.path.join(d, n)
                    with open(p, encoding="utf-8") as f:
                        yield os.path.relpath(p, ROOT), f.read()


class Commands(unittest.TestCase):
    def test_a_command_that_is_told_exists(self):
        known, wrong = parsers(), []
        for rel, text in files():
            for code in code_of(rel, text):
                for m in SAID.finditer(code):
                    if m.group(1) not in known:
                        continue
                    top, actions = known[m.group(1)]
                    words = m.group(2).split()
                    first = words[0] if words and not words[0].startswith("-") else ""
                    if first and actions and not all(w in actions or w in HOST.get(m.group(1), ()) or w == "help" for w in first.split("|")):
                        wrong.append("%s: %s" % (rel, m.group(0)))
                        continue
                    if first in HOST.get(m.group(1), ()):
                        continue
                    allowed = options(actions[first.split("|")[0]] if first in actions or "|" in first and actions else top)
                    bad = [w for w in words if w.startswith("-") and w not in allowed]
                    if bad:
                        wrong.append("%s: %s (no %s)" % (rel, m.group(0), " ".join(bad)))
        self.assertFalse(wrong, "\n" + "\n".join(sorted(set(wrong))))

    def test_no_option_takes_the_name_of_what_every_action_is_given(self):
        """`args.env` is the environment and `args.out` where it prints: an option with one of these names would be lost."""
        for name, (top, actions) in parsers().items():
            for p in [top, *actions.values()]:
                self.assertFalse({a.dest for a in p._actions} & {"env", "out"}, name)

    def test_no_guide_tells_a_person_to_run_a_program_of_the_box(self):
        with open(os.path.join(ROOT, "container", "config", "agent-notes.md"), encoding="utf-8") as f:
            self.assertNotRegex(f.read(), r"swarmbox-(?:%s)\b" % EXECUTORS)


if __name__ == "__main__":
    unittest.main()
