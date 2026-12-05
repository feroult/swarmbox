#!/usr/bin/env python3
"""A folder in the file viewer: the server's listing (file-preview.mjs listDirectory) and what the viewer says of it.

A folder the box may not read is a 403 permission_denied that the viewer words with its own title, hint and next steps; a big folder
lists its first entries by name (folders first) and says how many it left out; sizes are written in the page's language.
Run with: python3 -W error tests/fast/test_folder_listing.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

HERDR = os.path.join(ROOT, "container", "web", "herdr")
PUBLIC = os.path.join(HERDR, "public")


def run_node(test, script, cwd=HERDR):
    r = subprocess.run(["node", "--input-type=module", "-e", script], cwd=cwd, capture_output=True, text=True, timeout=30)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class FolderListing(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-folders-")
        self.addCleanup(shutil.rmtree, self.tmp, True)

    @unittest.skipIf(hasattr(os, "geteuid") and os.geteuid() == 0, "root reads a chmod 000 folder")
    def test_an_unreadable_folder_is_permission_denied_and_the_viewer_words_it(self):
        locked = os.path.join(self.tmp, "locked")
        os.mkdir(locked)
        os.chmod(locked, 0)
        self.addCleanup(os.chmod, locked, 0o700)
        out = run_node(self, """
const { listDirectory } = await import('./file-preview.mjs');
let err = null;
try { listDirectory(%s, %s); } catch (e) { err = { status: e.status, code: e.code, message: e.message }; }
const { setLocale } = await import('./public/app/i18n.js');
const { describeOpenError } = await import('./public/viewer/controller.js');
const said = {};
for (const loc of ['en-US', 'pt-BR']) {
  setLocale(loc);
  said[loc] = describeOpenError({ ok: false, error: err.code, message: err.message }, '~/work/locked');
}
console.log(JSON.stringify({ err, said }));
""" % (json.dumps(locked), json.dumps(self.tmp)))
        self.assertEqual((out["err"]["status"], out["err"]["code"]), (403, "permission_denied"))
        for loc, said in out["said"].items():
            with self.subTest(locale=loc):
                self.assertEqual((said["actions"], said["folder"]), (["copy", "folder"], "~/work"))
                self.assertNotIn(out["err"]["message"], said["title"] + said["hint"])
        self.assertNotEqual(out["said"]["en-US"]["title"], out["said"]["pt-BR"]["title"])

    def test_a_big_folder_lists_its_first_entries_by_name_and_counts_the_rest(self):
        names = ["f%03d.txt" % i for i in range(590)] + ["Zeta", "alpha", "d009", "d010"]
        for n in reversed(names):
            p = os.path.join(self.tmp, n)
            if n.endswith(".txt"):
                open(p, "w").close()
            else:
                os.mkdir(p)
        os.symlink(os.path.join(self.tmp, "alpha"), os.path.join(self.tmp, "link-to-dir"))
        out = run_node(self, """
const { listDirectory } = await import('./file-preview.mjs');
const r = listDirectory(%s, %s);
console.log(JSON.stringify({ names: r.items.map((i) => i.name), truncated: r.truncated, omitted: r.omitted, more: r.omittedAtLeast }));
""" % (json.dumps(self.tmp), json.dumps(self.tmp)))
        self.assertEqual(len(out["names"]), 500)
        self.assertEqual(out["names"][:6], ["alpha", "d009", "d010", "link-to-dir", "Zeta", "f000.txt"])
        self.assertEqual(out["names"][-1], "f494.txt")
        self.assertEqual((out["truncated"], out["omitted"], out["more"]), (True, 95, False))

    def test_sizes_follow_the_page_language(self):
        out = run_node(self, """
const { setLocale } = await import('./app/i18n.js');
const { fmtBytes } = await import('./viewer/utils.js');
const n = 1.5 * 1024 * 1024;
setLocale('en-US'); const en = fmtBytes(n);
setLocale('pt-BR'); const pt = fmtBytes(n);
console.log(JSON.stringify({ en, pt }));
""", cwd=PUBLIC)
        self.assertEqual((out["en"], out["pt"]), ("1.5 MB", "1,5 MB"))


if __name__ == "__main__":
    unittest.main()
