"""Subset the fonts that fonts.css embeds as data: URIs to Latin plus every character of index.html, main.js and style.css.

Run it in this folder after the page gains a character (fonttools comes from this folder's stack, devenv.nix):
    python3 subset-fonts.py
It reads and rewrites fonts.css in place, so it keeps only glyphs the embedded fonts still have. A character outside the subset
needs the full fonts first: `git show 0bec6bc:site/fonts.css > fonts.css`, then run it again.
"""
import base64
import io
import os
import re

from fontTools import subset
from fontTools.ttLib import TTFont

HERE = os.path.dirname(os.path.abspath(__file__))
CSS = os.path.join(HERE, "fonts.css")
PAGE = ("index.html", "main.js", "style.css")
LATIN = (set(range(0x20, 0x7F)) | set(range(0xA0, 0x180)) | set(range(0x2010, 0x2028)) | set(range(0x2030, 0x203B))
         | {0x20AC, 0x2122})
URI = re.compile(r'url\("?data:font/woff2;base64,([A-Za-z0-9+/=]+)"?\)')


def page_codepoints():
    used = set()
    for name in PAGE:
        with open(os.path.join(HERE, name), encoding="utf-8") as f:
            used |= {ord(c) for c in f.read() if ord(c) >= 0x20}
    return sorted(LATIN | used)


def shrink(data, codepoints):
    font = TTFont(io.BytesIO(data))
    family = font["name"].getDebugName(1) or ""
    opts = subset.Options()
    opts.flavor = "woff2"
    opts.hinting = False                  # browsers draw these sizes well unhinted; hinting is most of a mono font's bytes
    opts.name_IDs = ["*"]
    opts.name_languages = ["*"]
    opts.notdef_outline = True
    # Inter: the default features plus the cv11 and ss01 that style.css turns on. JetBrains Mono: no ligatures (style.css
    # turns them off), so only kerning and marks.
    opts.layout_features = (opts.layout_features + ["cv11", "ss01"] if "Inter" in family
                            else ["kern", "mark", "mkmk", "ccmp", "locl"])
    sub = subset.Subsetter(opts)
    sub.populate(unicodes=codepoints)
    sub.subset(font)
    out = io.BytesIO()
    font.save(out)
    print("%-24s %7d -> %6d bytes, %d glyphs" % (family, len(data), len(out.getvalue()), font["maxp"].numGlyphs))
    return out.getvalue()


def main():
    with open(CSS, encoding="utf-8") as f:
        css = f.read()
    cps = page_codepoints()
    new = URI.sub(lambda m: 'url("data:font/woff2;base64,%s")' % base64.b64encode(shrink(base64.b64decode(m.group(1)), cps)).decode(),
                  css)
    with open(CSS, "w", encoding="utf-8") as f:
        f.write(new)
    print("fonts.css %d -> %d bytes" % (len(css.encode()), len(new.encode())))


if __name__ == "__main__":
    main()
