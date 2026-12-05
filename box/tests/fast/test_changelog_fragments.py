"""Guards the format of the real changelog fragments (changelog.d/README.md), the rules dev/release.sh relies on: the file name,
one `- Added:|Changed:|Fixed:|Removed:` item per line, long enough to say something, and en-US spelling. Not the wording.
Run: python3 tests/fast/test_changelog_fragments.py
"""
import glob
import os
import re
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

FRAG_DIR = os.path.join(ROOT, "changelog.d")
NAME = re.compile(r"^\d{8}-[a-z0-9]+(?:-[a-z0-9]+)*\.md$")
ITEM = re.compile(r"^- (?:Added|Changed|Fixed|Removed): \S")
MIN_ITEM = 25
BRITISH = re.compile(r"\b(?:colour|labell|catalogue|behaviour|favourite|honour|cancell|centre|licence|initialis|organis|recognis|"
                     r"customis|optimis|normalis|serialis|synchronis|summaris|analyse)\w*", re.I)


def fragments():
    return sorted(p for p in glob.glob(os.path.join(FRAG_DIR, "*.md")) if os.path.basename(p) != "README.md")


class TestChangelogFragments(unittest.TestCase):

    def test_every_fragment_is_named_by_date_and_slug(self):
        for path in fragments():
            with self.subTest(fragment=os.path.basename(path)):
                self.assertRegex(os.path.basename(path), NAME)

    def test_every_line_is_a_typed_item_long_enough_to_say_something(self):
        for path in fragments():
            with open(path, encoding="utf-8") as f:
                lines = f.read().splitlines()
            with self.subTest(fragment=os.path.basename(path)):
                self.assertTrue(lines, "empty fragment")
            for n, line in enumerate(lines, 1):
                with self.subTest(fragment=os.path.basename(path), line=n):
                    self.assertRegex(line, ITEM)
                    self.assertGreaterEqual(len(line.split(":", 1)[1].strip()), MIN_ITEM)

    def test_no_fragment_uses_a_british_spelling(self):
        for path in fragments():
            with open(path, encoding="utf-8") as f:
                found = BRITISH.findall(f.read())
            with self.subTest(fragment=os.path.basename(path)):
                self.assertEqual(found, [])


if __name__ == "__main__":
    unittest.main()
