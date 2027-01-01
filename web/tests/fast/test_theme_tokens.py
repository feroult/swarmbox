"""Every colour token the Web Studio's stylesheet reads is defined in each of its five themes, and native controls follow the theme.

app.css reads custom properties with var(--x) and var(--x, fallback). A theme token (one app/themes.js sets on the page) must be set by
every theme, or a theme leaves the rule with no colour (or its hard-coded fallback, the wrong theme's). A theme-independent token is set
on :root in app.css. Anything else is a local custom property: set in a rule of app.css or by one of the Studio's scripts, and read with
a fallback. The status tokens (--ok, --warn, --error) read at AA on every surface, and each theme names its `color-scheme`, which must
agree with its background. Pure Python, no browser. Run: python3 tests/fast/test_theme_tokens.py
"""
import glob
import os
import re
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "box", "tests", "support"))
from helpers import ROOT, WEB  # noqa: E402
from test_theme_contrast import NORMAL, SURFACES, luminance, over, ratio, rgba  # noqa: E402

PUBLIC = WEB
APP_CSS = os.path.join(PUBLIC, "app.css")
THEMES_JS = os.path.join(PUBLIC, "app", "themes.js")
# the rules of the Sysop's panel: its chat, its Events, its composer, its cards and the phone's sheet and dock
SYSOP = re.compile(r"\.(?:sysop-|turn\b|turn-|goal-|live-strip|question-|approval-|mobile-approval|stop-btn|stop-kbd)|#goal-input")
# the same, with the timer runs' rows, the stuck state (card, pill, note, action), the repository's context pill, and the chips and marks of a
# reply (a tab, a check's ok/failed: G62, no em-scaled mono size)
SYSOP_AND_STATES = re.compile(SYSOP.pattern + r"|\.(?:run-|stuck-|repo-ctx-pill|tab-ref|tr-ok|tr-bad)|\[data-axis=\"stuck\"\]")



def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def themes():
    """{theme: {property: value}} of app/themes.js, custom properties and plain ones (color-scheme) alike"""
    found = re.findall(r"\n  '?([\w-]+)'?: \{\n    label: '[^']*',\n    css: \{(.*?)\n    \}", read(THEMES_JS), re.S)
    return {name: dict(re.findall(r"'([\w-]+)': '([^']+)'", body)) for name, body in found}


def rules(css):
    """(selector, declarations) of every rule of a stylesheet, those nested in @media and @supports included"""
    css = re.sub(r"/\*.*?\*/", "", css, flags=re.S)
    out, stack, start = [], [], 0
    for m in re.finditer(r"[{};]", css):
        ch = m.group()
        if ch == "{":
            stack.append([css[start:m.start()].strip().split(";")[-1].strip(), ""])
            start = m.end()
        elif ch == ";":
            if stack:
                stack[-1][1] += css[start:m.end()]
            start = m.end()
        else:
            if stack:
                sel, body = stack.pop()
                body += css[start:m.start()]
                if not sel.startswith("@"):
                    out.append((sel, body))
            start = m.end()
    return out


def uses(body):
    """(name, has_fallback) of every var() a declaration block reads"""
    return [(m.group(1), m.group(2) == ",") for m in re.finditer(r"var\(\s*(--[\w-]+)\s*([,)])", body)]


def declared(body):
    return set(re.findall(r"(?:^|[;{\s])(--[\w-]+)\s*:", body))


class ThemeTokens(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.themes = themes()
        cls.rules = rules(read(APP_CSS))
        cls.root = set()
        cls.local = set()
        for sel, body in cls.rules:
            (cls.root if sel == ":root" else cls.local).update(declared(body))
        scripts = "".join(read(p) for p in glob.glob(os.path.join(PUBLIC, "**", "*.js"), recursive=True)
                          if os.sep + "vendor" + os.sep not in p and p != THEMES_JS)
        cls.scripted = set(re.findall(r"['\"`](--[\w-]+)['\"`]", scripts))

    def test_the_five_themes_set_the_same_tokens_and_the_stylesheet_defaults_them(self):
        self.assertEqual(len(self.themes), 10)
        keys = [set(t) for t in self.themes.values()]
        for name, t in self.themes.items():
            self.assertEqual(set(t), keys[0], "%s sets other tokens than the first theme" % name)
            missing = {k for k in t if k.startswith("--")} - self.root
            self.assertEqual(missing, set(), "app.css :root has no default (before the theme loads) for these tokens")

    def test_every_var_in_the_stylesheet_is_defined_in_every_theme_or_is_a_local_property_with_a_fallback(self):
        theme_tokens = set.intersection(*({k for k in t if k.startswith("--")} for t in self.themes.values()))
        global_tokens = self.root - set().union(*self.themes.values())
        bad = []
        for sel, body in self.rules:
            for name, fallback in uses(body):
                if name in theme_tokens or name in global_tokens:
                    continue
                if name in self.root:
                    bad.append("%s in %s: a :root token not set by every theme" % (name, sel))
                elif name not in self.local and name not in self.scripted:
                    bad.append("%s in %s: defined nowhere" % (name, sel))
                elif not fallback and name not in declared(body):
                    bad.append("%s in %s: a local property read without a fallback" % (name, sel))
        self.assertEqual(bad, [])

    def test_status_tokens_read_at_aa_on_every_surface_and_on_their_own_tint(self):
        for name, t in self.themes.items():
            for s in SURFACES + ("--surface-3",):
                for k in ("--ok", "--warn", "--error"):
                    r = ratio(rgba(t[k]), rgba(t[s]))
                    self.assertGreaterEqual(r, NORMAL, "%s: %s on %s is %.2f:1" % (name, k, s, r))
            for k in ("--ok", "--warn"):  # a popover's badge: the token on 16% of itself over the sheet
                tint = over(rgba(t[k])[:3] + (0.16,), rgba(t["--sheet"]))
                r = ratio(rgba(t[k]), tint)
                self.assertGreaterEqual(r, NORMAL, "%s: a %s badge is %.2f:1" % (name, k, r))
            for k in ("--text", "--text-muted"):
                r = ratio(rgba(t[k]), rgba(t["--surface-3"]))
                self.assertGreaterEqual(r, NORMAL, "%s: %s on --surface-3 is %.2f:1" % (name, k, r))

    def test_the_sysop_rules_take_colour_type_spacing_and_motion_from_the_tokens(self):
        """The Sysop's chat, Events and composer, the timer runs, the stuck state and the repository pill: no colour literal (status via
        --ok/--warn/--error, tints by color-mix of tokens, not the fixed --green/--red/--amber/--peach), four type sizes, all --fs-*
        (the phone's composer keeps 16px, so iOS does not zoom; the name on the first screen is a heading), spacing on the 4px grid (2px for a hairline), and every transition and
        animation on the motion tokens, which prefers-reduced-motion turns off"""
        sizes = {"var(--fs-xs)", "var(--fs-sm)", "var(--fs)", "var(--fs-md)", "inherit"}
        bad = []
        for sel, body in self.rules:
            if not SYSOP_AND_STATES.search(sel) or "CanvasText" in body:
                continue
            where = " ".join(sel.split())
            bad += ["%s: %s" % (where, c) for c in re.findall(r"#[0-9a-fA-F]{3,8}\b|\b(?:rgba?|hsla?)\(", body)]
            bad += ["%s: %s" % (where, t) for t in re.findall(r"var\((--(?:green|red|amber|peach))\)", body)]
            for size in re.findall(r"font-size\s*:\s*([^;]+)", body):
                size = size.split("/*")[0].strip()
                if size not in sizes and not (size == "var(--fs-xl)" and re.search(r"#goal-input|\.sysop-empty-title", sel)):
                    bad.append("%s: font-size %s" % (where, size))
            for prop, val in re.findall(r"(?<![-\w])((?:padding|margin|gap|row-gap|column-gap)(?:-[a-z]+)?)\s*:\s*([^;]+)", body):
                bad += ["%s: %s %s" % (where, prop, val.strip()) for n in re.findall(r"(\d*\.?\d+)px", val) if float(n) % 4 and float(n) != 2]
            for prop, val in re.findall(r"((?:transition|animation)[\w-]*)\s*:\s*([^;]+)", body):
                if re.search(r"(?<![\w.-])\d*\.?\d+m?s\b", val):
                    bad.append("%s: %s %s" % (where, prop, val.strip()))
        self.assertEqual(bad, [])

    def test_motion_is_short_and_nothing_in_the_sysop_moves_under_reduced_motion(self):
        """--dur-slow stays within the 120-200 ms of the brief, and under prefers-reduced-motion no Sysop rule (the live strip's spinner
        included) is given an animation back: it shows a still glyph"""
        css = read(APP_CSS)
        slow = re.search(r"--dur-slow\s*:\s*(\d+)ms", css)
        self.assertLessEqual(int(slow.group(1)), 200)
        reduced = "".join(re.findall(r"@media \(prefers-reduced-motion: reduce\) \{((?:[^{}]*\{[^{}]*\})*[^{}]*)\}", css))
        moving = [" ".join(sel.split()) for sel, body in rules(reduced)
                  if SYSOP_AND_STATES.search(sel)
                  and any(v.split("!")[0].strip() != "none" for v in re.findall(r"animation(?:-name)?\s*:\s*([^;]+)", body))]
        self.assertEqual(moving, [])

    def test_in_a_reply_a_path_stays_in_the_sentence_a_code_block_starts_at_its_edge_and_a_failure_is_a_mark(self):
        """A path (the file chip) inside a reply is inline mono text, not a centred box; <code> inside <pre> drops the inline code's
        padding, which pushed the first line in; a failed turn's sentence reads in --text and only its mark is --error"""
        by = {}
        for sel, body in self.rules:
            for one in sel.split(","):
                by.setdefault(" ".join(one.split()), []).append(body)
        decl = lambda sel, prop: [v.strip() for b in by.get(sel, []) for v in re.findall(r"(?<![-\w])%s\s*:\s*([^;]+)" % prop, b)]
        self.assertEqual(decl(".turn-reply .sysop-file-chip", "display")[-1:], ["inline"])
        self.assertEqual(decl(".turn-reply .sysop-file-chip", "border")[-1:], ["none"])
        self.assertEqual(decl(".turn-reply .sysop-file-chip", "text-align")[-1:], ["left"])
        self.assertEqual(decl(".turn-reply pre code", "padding")[-1:], ["0"])
        self.assertNotIn("var(--error)", decl('.turn-reply[data-state="failed"]', "color"))
        self.assertNotIn("var(--error)", decl('.turn-foot[data-state="failed"]', "color"))
        self.assertIn("var(--error)", decl('.turn-foot[data-state="failed"] .turn-foot-mark', "background-color"))

    def test_the_stuck_state_is_a_solid_pill_from_the_tokens(self):
        """The stuck card, pill and action (docs/stuck-detector.md): colour from --warn and the other tokens, no literal, no fixed
        --amber, and no dashed border (the pattern §4b of the sysop brief bans)"""
        bad = []
        for sel, body in self.rules:
            if not re.search(r"\.stuck-|\[data-axis=\"stuck\"\]", sel) or "CanvasText" in body:
                continue
            where = " ".join(sel.split())
            bad += ["%s: %s" % (where, c) for c in re.findall(r"#[0-9a-fA-F]{3,8}\b|\b(?:rgba?|hsla?)\(|var\(--amber\)|dashed", body)]
        self.assertEqual(bad, [])

    def test_the_sysop_lists_keep_a_gutter_so_text_never_reflows_when_they_start_to_scroll(self):
        """The chat feed, Now and Events keep the scrollbar's room from the start (scrollbar-gutter: stable): without it the width drops
        by the scrollbar's when the list overflows, and lines already read wrap again"""
        gutter = {}
        for sel, body in self.rules:
            for one in sel.split(","):
                for v in re.findall(r"scrollbar-gutter\s*:\s*([^;]+)", body):
                    gutter[" ".join(one.split())] = v.strip()
        self.assertEqual({s: gutter.get(s) for s in (".sysop-feed", ".sysop-now", ".sysop-ev-list")},
                         {".sysop-feed": "stable", ".sysop-now": "stable", ".sysop-ev-list": "stable"})

    def test_each_theme_sets_the_color_scheme_its_background_needs(self):
        for name, t in self.themes.items():
            want = "dark" if luminance(rgba(t["--bg"])) < 0.18 else "light"
            self.assertEqual(t.get("color-scheme"), want, "%s: native controls (selects, scrollbars) must be drawn %s" % (name, want))

    def test_cockpit_themes_match_studio_themes_and_include_light_palettes(self):
        cockpit_src = read(os.path.join(ROOT, "container", "cockpit", "themes.mjs"))
        order_m = re.search(r"export const THEME_ORDER = \[(.*?)\];", cockpit_src, re.S)
        self.assertIsNotNone(order_m)
        order = re.findall(r"'([\w-]+)'", order_m.group(1))
        self.assertEqual(set(order), set(self.themes), "themes.mjs THEME_ORDER and app/themes.js THEMES drifted apart")
        light = [k for k, t in self.themes.items() if t.get("color-scheme") == "light"]
        self.assertEqual(len(light), 4)


if __name__ == "__main__":
    unittest.main(verbosity=2)
