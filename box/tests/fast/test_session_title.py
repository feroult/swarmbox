"""Fast tests for cleanSessionTitle (container/web/herdr/pins-store.mjs): the one cleaner of every tab title.

A title shows what it says: no bidi override that reverses it, no zero-width character hiding in it, NFC, and a 60-grapheme cap
that never splits an emoji, a flag or an accented letter. A title that cleans to nothing is refused with bad_title.

Run: python3 tests/fast/test_session_title.py
"""
import json
import os
import shutil
import subprocess
import sys
import unicodedata
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

HERDR = os.path.join(ROOT, "container", "web", "herdr")


def run_node(js):
    return subprocess.run(["node", "--input-type=module", "-e", js], capture_output=True, text=True, cwd=ROOT)


@unittest.skipUnless(shutil.which("node"), "node is not installed")
class SessionTitleTest(unittest.TestCase):
    def clean(self, *titles):
        js = r"""
const { cleanSessionTitle } = await import(%s);
const inputs = %s;
process.stdout.write(JSON.stringify(inputs.map((t) => cleanSessionTitle(t))));
""" % (json.dumps("file://" + os.path.join(HERDR, "pins-store.mjs")), json.dumps(list(titles)))
        p = run_node(js)
        self.assertEqual(p.returncode, 0, p.stderr)
        return json.loads(p.stdout)

    def test_invisible_and_direction_changing_characters_go(self):
        got = self.clean(
            "api\u200b-server \u202edesrever",                                   # the spoof: renders "api-server reversed"
            "a\u202ab\u202bc\u202cd\u202de\u2066f\u2067g\u2068h\u2069i\u200ej\u200fk\u061cl",
            "x\u200cy\u200dz\u2060w\ufeffv\u00adu",                                # zero-width, word joiner, BOM, soft hyphen
            "tab\x00one\x1b[31m\x7fred\x85next\x9bline\u2028sep",                # C0, DEL, C1, line separator
            "lone \ud800high and \udc00low",
            "  many \t\n  spaces\u00a0\u3000here  ",
        )
        self.assertEqual(got, [
            "api-server desrever",
            "abcdefghijkl",
            "xyzwvu",
            "tab one [31m red next line sep",
            "lone high and low",
            "many spaces here",
        ])

    def test_nfc(self):
        self.assertEqual(self.clean("cafe\u0301 Ac\u0327a\u0303o"), ["caf\u00e9 A\u00e7\u00e3o"])

    def test_the_cap_counts_graphemes_and_never_splits_one(self):
        family = "\U0001F468\u200d\U0001F469\u200d\U0001F467"                  # one picture, joined by ZWJ
        flag_br = "\U0001F1E7\U0001F1F7"
        england = "\U0001F3F4\U000E0067\U000E0062\U000E0065\U000E006E\U000E0067\U000E007F"
        thumbs = "\U0001F44D\U0001F3FD"
        combining = "e\u0301\u0302"                                            # NFC: one letter and a mark, one grapheme
        cases = [
            "a" * 59 + family + "zz",
            "a" * 59 + flag_br + "zz",
            "a" * 59 + england + "zz",
            "a" * 59 + thumbs,
            combining * 61,
            "\U0001F600" * 70,                                                 # surrogate pairs: .slice(0, 60) cut one in half
            "word " * 11 + "x" * 10,                                           # cut on a space: no trailing space
        ]
        got = self.clean(*cases)
        self.assertEqual(got, [
            "a" * 59 + family,
            "a" * 59 + flag_br,
            "a" * 59 + england,
            "a" * 59 + thumbs,
            unicodedata.normalize("NFC", combining) * 60,
            "\U0001F600" * 60,
            ("word " * 11 + "x" * 10)[:60].rstrip(),
        ])
        self.assertEqual(self.clean("ok " + family + " ok"), ["ok " + family + " ok"], "a joiner between emoji stays")

    def test_a_title_that_cleans_to_nothing_is_bad_title(self):
        js = r"""
import assert from 'node:assert/strict';
const { renameTabSession } = await import(%s);
const hc = { terminals: new Map(), call: () => { throw new Error('no call for an empty title'); } };
for (const title of ['', '   ', '\u202e\u200b\ufeff', '\x00\x1b']) {
  const out = await renameTabSession('t1', { title }, { hc, hub: {} });
  assert.equal(out.status, 400, JSON.stringify(title));
  assert.equal(out.body.error, 'bad_title');
}
""" % json.dumps("file://" + os.path.join(HERDR, "routes-tabs.mjs"))
        p = run_node(js)
        self.assertEqual(p.returncode, 0, p.stderr)


if __name__ == "__main__":
    unittest.main()
