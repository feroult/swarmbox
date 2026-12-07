"""Bringing a row into view without moving the page: scrollWithin of public/app/ui-chrome.js, the one way the app scrolls a list to
its selection. scrollIntoView scrolls every scrollable ancestor too: from a list inside the phone's sheet it moved #app and left a
black band under the sheet (G67, G70).

Real programs: the module under node, over boxes whose rects follow their scrollTop and scrollLeft.
Run with: python3 -W error tests/fast/test_scroll_within.py
"""
import json
import os
import re
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

PUBLIC = os.path.join(ROOT, "container", "web", "herdr", "public")
APP = os.path.join(PUBLIC, "app")


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class ScrollWithin(unittest.TestCase):
    def test_only_the_given_box_scrolls_to_the_nearest_edge_and_a_row_too_big_shows_its_start(self):
        # a 100 x 50 box at (0, 0) in a page that scrolls too; rows are laid out in the box's content, moved by its scroll
        body = r"""
const { scrollWithin } = await import('./ui-chrome.js');
const page = { scrollTop: 0, scrollLeft: 0 };
const box = { scrollTop: 0, scrollLeft: 0, clientTop: 0, clientLeft: 0, clientHeight: 50, clientWidth: 100, parent: page,
  getBoundingClientRect: () => ({ top: -page.scrollTop, left: -page.scrollLeft }),
  contains: (n) => n.parent === box };
const row = (top, h, left = 0, w = 80) => ({ parent: box, getBoundingClientRect: () => {
  const t = top - box.scrollTop - page.scrollTop, l = left - box.scrollLeft - page.scrollLeft;
  return { top: t, bottom: t + h, left: l, right: l + w }; } });
const out = [];
const at = () => [box.scrollTop, box.scrollLeft, page.scrollTop, page.scrollLeft];
scrollWithin(box, row(70, 20)); out.push(at());          // below: its bottom on the box's bottom
scrollWithin(box, row(50, 20)); out.push(at());          // already in view: nothing moves
scrollWithin(box, row(10, 20)); out.push(at());          // above: its top on the box's top
scrollWithin(box, row(200, 90)); out.push(at());         // taller than the box: its top
scrollWithin(box, row(200, 20, 150, 40)); out.push(at()); // to the right: its right edge on the box's
scrollWithin(box, { parent: page, getBoundingClientRect: () => ({ top: 900, bottom: 920, left: 0, right: 10 }) }); out.push(at());
console.log(JSON.stringify(out));
"""
        r = subprocess.run(["node", "--input-type=module", "-e", body], cwd=APP, capture_output=True, text=True, timeout=30)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(json.loads(r.stdout), [[40, 0, 0, 0], [40, 0, 0, 0], [10, 0, 0, 0], [200, 0, 0, 0], [200, 90, 0, 0],
                                                [200, 90, 0, 0]], "a row outside the box moves nothing")

    def test_no_code_of_the_page_calls_scroll_into_view(self):
        # the page's own code; public/viewer is the file viewer's own page, with no sheet around it
        files = [os.path.join(PUBLIC, "app.js")] + [os.path.join(d, f) for d, _, fs in os.walk(APP) for f in fs if f.endswith(".js")]
        found = []
        for path in files:
            with open(path, encoding="utf-8") as f:
                for n, line in enumerate(f, 1):
                    if re.search(r"scrollIntoView\s*(\?\.)?\s*\(", line):
                        found.append("%s:%d" % (os.path.relpath(path, PUBLIC), n))
        self.assertEqual(found, [], "use scrollWithin(container, el) of app/ui-chrome.js: scrollIntoView scrolls #app too")


if __name__ == "__main__":
    unittest.main()
