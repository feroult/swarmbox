"""WCAG AA contrast of the Web Studio in its five themes, computed from the CSS tokens of container/web/herdr/public/app/themes.js.

Every text token the UI paints (text, muted, dim, the accents) must read at 4.5:1 on every surface it sits on, the label of a primary
button on both stops of its gradient, an accent label on the translucent accent background, and the focus ring (the accent) at 3:1
against the surfaces around it. Pure Python, no browser. Run: python3 tests/fast/test_theme_contrast.py
"""
import os
import re
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

THEMES_JS = os.path.join(ROOT, "container", "web", "herdr", "public", "app", "themes.js")
TEXT = ("--text", "--text-muted", "--text-dim", "--accent", "--accent-bright")
# the opaque surfaces text sits on; --surface-hover is a hover state, where only the stronger text tokens must hold
SURFACES = ("--bg", "--surface", "--sheet", "--surface-2", "--band")
NORMAL, NON_TEXT = 4.5, 3.0


def themes():
    with open(THEMES_JS, encoding="utf-8") as f:
        src = f.read()
    found = re.findall(r"\n  '?([\w-]+)'?: \{\n    label: '[^']*',\n    css: \{(.*?)\n    \}", src, re.S)
    return {name: dict(re.findall(r"'(--[\w-]+)': '([^']+)'", body)) for name, body in found}


def rgba(value):
    value = value.strip()
    if value.startswith("#"):
        return tuple(int(value[i:i + 2], 16) for i in (1, 3, 5)) + (1.0,)
    m = re.fullmatch(r"rgba?\(([^)]*)\)", value)
    assert m, "not a colour: %r" % value
    parts = [float(p) for p in m.group(1).split(",")]
    return tuple(parts[:3]) + ((parts[3] if len(parts) > 3 else 1.0),)


def over(top, bottom):
    a = top[3]
    return tuple(t * a + b * (1 - a) for t, b in zip(top[:3], bottom[:3])) + (1.0,)


def luminance(c):
    def lin(v):
        v /= 255
        return v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4
    return 0.2126 * lin(c[0]) + 0.7152 * lin(c[1]) + 0.0722 * lin(c[2])


def ratio(fg, bg):
    hi, lo = sorted((luminance(fg), luminance(bg)), reverse=True)
    return (hi + 0.05) / (lo + 0.05)


class ThemeContrast(unittest.TestCase):
    def setUp(self):
        self.themes = themes()
        self.assertEqual(len(self.themes), 8, "the eight themes of app/themes.js")

    def check(self, theme, fg, bg, need, what):
        r = ratio(fg, bg)
        self.assertGreaterEqual(r, need, "%s: %s is %.2f:1, below %.1f:1" % (theme, what, r, need))

    def test_every_text_token_reads_at_aa_on_every_surface_of_its_theme(self):
        for name, t in self.themes.items():
            for s in SURFACES:
                bg = rgba(t[s])
                for k in TEXT:
                    self.check(name, rgba(t[k]), bg, NORMAL, "%s on %s" % (k, s))
                # a chip or a row tinted with the theme's accent background
                self.check(name, rgba(t["--accent-bright"]), over(rgba(t["--accent-bg"]), bg), NORMAL,
                           "--accent-bright on --accent-bg over %s" % s)
            for k in ("--text", "--text-muted"):
                self.check(name, rgba(t[k]), rgba(t["--surface-hover"]), NORMAL, "%s on --surface-hover" % k)

    def test_primary_button_labels_read_at_aa_on_both_stops_of_the_gradient(self):
        for name, t in self.themes.items():
            for g in ("--btn-grad-1", "--btn-grad-2"):
                self.check(name, rgba(t["--btn-text"]), rgba(t[g]), NORMAL, "--btn-text on %s" % g)

    def test_the_focus_ring_stands_out_from_the_surfaces_around_it(self):
        for name, t in self.themes.items():
            for s in SURFACES + ("--surface-hover",):
                self.check(name, rgba(t["--accent"]), rgba(t[s]), NON_TEXT, "the focus ring (--accent) on %s" % s)


if __name__ == "__main__":
    unittest.main(verbosity=2)
