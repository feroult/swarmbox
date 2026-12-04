"""Every stylesheet of the Web Studio closes what it opens.

A brace lost in a merge (an `@media` block left open) does not fail any JavaScript check: the browser silently nests every rule after it
inside that block, and those rules apply only at that width. This reads every .css file of container/web/herdr/public and the <style>
elements of its .html pages, and checks that braces balance outside comments and strings. It is checked against a small sheet of its own
too, so a check that stopped finding anything would fail.

Run: python3 tests/fast/test_web_css.py
"""
import os
import re
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

PUBLIC = os.path.join(ROOT, "container", "web", "herdr", "public")
TOKENS = re.compile(r'/\*.*?\*/|"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'|[{}]', re.S)


def unbalanced(css):
    """The line of the first '}' with nothing open, or of the first '{' never closed; None when the sheet balances."""
    stack = []
    for m in TOKENS.finditer(css):
        tok = m.group(0)
        line = css.count("\n", 0, m.start()) + 1
        if tok == "{":
            stack.append(line)
        elif tok == "}":
            if not stack:
                return line
            stack.pop()
    return stack[-1] if stack else None


def sheets():
    for base, _dirs, files in os.walk(PUBLIC):
        for name in sorted(files):
            p = os.path.join(base, name)
            if name.endswith(".css"):
                with open(p, encoding="utf-8") as f:
                    yield os.path.relpath(p, ROOT), f.read()
            elif name.endswith(".html"):
                with open(p, encoding="utf-8") as f:
                    for i, m in enumerate(re.finditer(r"<style[^>]*>(.*?)</style>", f.read(), re.S)):
                        yield "%s <style> %d" % (os.path.relpath(p, ROOT), i + 1), m.group(1)


class Braces(unittest.TestCase):
    def test_the_check_finds_an_open_media_block_and_ignores_braces_in_comments_and_strings(self):
        self.assertIsNone(unbalanced('a { b: 1; }\n/* { */\nc::after { content: "}"; }\n@media (x) { d { e: 2; } }\n'))
        self.assertEqual(unbalanced("a { b: 1; }\n@media (x) {\n  d { e: 2; }\n\nf { g: 3; }\n"), 2)
        self.assertEqual(unbalanced("a { b: 1; }\n}\n"), 2)

    def test_every_stylesheet_of_the_web_studio_closes_its_blocks(self):
        found = list(sheets())
        self.assertTrue(any(name.endswith("app.css") for name, _ in found), "app.css was read")
        bad = ["%s: line %d" % (name, unbalanced(css)) for name, css in found if unbalanced(css) is not None]
        self.assertEqual(bad, [], "a block left open or a stray '}'")


if __name__ == "__main__":
    unittest.main(verbosity=2)
