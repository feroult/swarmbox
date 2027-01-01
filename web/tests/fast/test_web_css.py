"""Every stylesheet of the Web Studio closes what it opens, and app.css styles no class that nothing builds.

A brace lost in a merge (an `@media` block left open) does not fail any JavaScript check: the browser silently nests every rule after it
inside that block, and those rules apply only at that width. This reads every .css file of web/ and the <style>
elements of its .html pages, and checks that braces balance outside comments and strings. It is checked against a small sheet of its own
too, so a check that stopped finding anything would fail.

A rule whose class no page, script or server module names is dead weight that looks alive (`.m-tab`, `.spop-badge-btn` and `.step-icon`
were). Every class in app.css must be named, as a word, in a .js, .html or .mjs file of the Web Studio, or start with a prefix that code
builds from a value (DYNAMIC, each with the file that builds it, which is checked to still do so).

Run: python3 tests/fast/test_web_css.py
"""
import os
import re
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "box", "tests", "support"))
from helpers import ROOT, WEB  # noqa: E402

PUBLIC = WEB
TOKENS = re.compile(r'/\*.*?\*/|"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'|[{}]', re.S)


def unbalanced(css):
    """The line of the first '}' with nothing open, or of the first '{' never closed; None when the sheet balances."""
    stack = []
    line = 1
    pos = 0
    for m in TOKENS.finditer(css):
        tok = m.group(0)
        line += css.count("\n", pos, m.start())
        pos = m.start()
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


# Class prefixes the code completes at run time, and the file that does (None: a vendored library, not in this repository)
DYNAMIC = {
    "is-": "app/sysop-events.js",       # `is-${a.state}`, `is-${evPhase}`; also worktrees.js, palette.js, sysop-context.js
    "tune-": "app/settings-models.js",  # `tune-${c.state}`
    "tr-": "app/sysop-chat.js",         # `tr-${seg.t}`
    "xterm-": None,                            # the terminal's own DOM, built by xterm.js (/vendor)
}
CLASS = re.compile(r"\.(-?[_a-zA-Z][\w-]*)")


def css_classes(css):
    """The class names in the selectors of a sheet (comments, strings and declarations left out)."""
    css = re.sub(r'/\*.*?\*/|"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'', '""', css, flags=re.S)
    found = set()
    for sel in re.findall(r"([^{};]*)\{", css):
        if not sel.strip().startswith("@"):
            found.update(CLASS.findall(sel))
    return found


def unnamed(classes, words, prefixes=tuple(DYNAMIC)):
    return sorted(c for c in classes if c not in words and not c.startswith(prefixes))


def source_words():
    words = set()
    for base, dirs, files in os.walk(WEB):
        dirs[:] = [d for d in dirs if d != "node_modules"]
        for name in files:
            if name.endswith((".js", ".mjs", ".html")):
                with open(os.path.join(base, name), encoding="utf-8") as f:
                    words.update(re.findall(r"[\w-]+", f.read()))
    return words


class Braces(unittest.TestCase):
    def test_a_phone_on_its_side_keeps_the_size_of_the_text(self):
        """Only Safari on an iPhone does otherwise, which no browser of the tests shows."""
        with open(os.path.join(PUBLIC, "app.css"), encoding="utf-8") as f:
            self.assertRegex(f.read(), r"(?m)^html \{[^}]*-webkit-text-size-adjust: 100%;")

    def test_the_check_finds_an_open_media_block_and_ignores_braces_in_comments_and_strings(self):
        self.assertIsNone(unbalanced('a { b: 1; }\n/* { */\nc::after { content: "}"; }\n@media (x) { d { e: 2; } }\n'))
        self.assertEqual(unbalanced("a { b: 1; }\n@media (x) {\n  d { e: 2; }\n\nf { g: 3; }\n"), 2)
        self.assertEqual(unbalanced("a { b: 1; }\n}\n"), 2)

    def test_every_stylesheet_of_the_web_studio_closes_its_blocks(self):
        found = list(sheets())
        self.assertTrue(any(name.endswith("app.css") for name, _ in found), "app.css was read")
        bad = ["%s: line %d" % (name, unbalanced(css)) for name, css in found if unbalanced(css) is not None]
        self.assertEqual(bad, [], "a block left open or a stray '}'")


class DeadClasses(unittest.TestCase):
    def test_the_check_finds_a_class_nothing_names_and_spares_the_built_ones(self):
        sheet = '.a-b:hover, .gone > .a-b { x: 1; }\n/* .old */\n@media (max-width: 860px) { .is-x .c { y: ".5"; } }\nd::after { content: ".q"; }\n'
        self.assertEqual(css_classes(sheet), {"a-b", "gone", "is-x", "c"})
        self.assertEqual(unnamed(css_classes(sheet), {"a-b", "c"}), ["gone"])

    def test_every_class_of_app_css_is_named_in_the_studio_or_built_from_a_prefix(self):
        with open(os.path.join(PUBLIC, "app.css"), encoding="utf-8") as f:
            classes = css_classes(f.read())
        self.assertGreater(len(classes), 500, "app.css was read")
        self.assertEqual(unnamed(classes, source_words()), [], "classes of app.css that nothing names: delete their rules")

    def test_each_dynamic_prefix_is_still_built_where_it_says(self):
        for prefix, rel in DYNAMIC.items():
            if rel is None:
                continue
            with open(os.path.join(WEB, rel), encoding="utf-8") as f:
                self.assertIn(prefix + "${", f.read(), "%s no longer builds %s* classes: take the prefix out of DYNAMIC" % (rel, prefix))


if __name__ == "__main__":
    unittest.main(verbosity=2)
