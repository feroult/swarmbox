#!/usr/bin/env python3
"""A folder in the file viewer: what the viewer says of one that the box may not read, and sizes in the page's language. What is in a folder is the core's
(test_core_files.mjs). Run with: python3 -W error tests/fast/test_folder_listing.py
"""
import json
import os
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

PUBLIC = os.path.join(ROOT, "container", "studio")


def run_node(test, script, cwd=PUBLIC):
    r = subprocess.run(["node", "--input-type=module", "-e", script], cwd=cwd, capture_output=True, text=True, timeout=30)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class FolderListing(unittest.TestCase):
    def test_a_folder_that_may_not_be_read_has_words_of_its_own_and_a_way_on(self):
        out = run_node(self, """
const { setLocale } = await import('./app/i18n.js');
const { describeOpenError } = await import('./viewer/controller.js');
const said = {};
for (const loc of ['en-US', 'pt-BR']) {
  setLocale(loc);
  said[loc] = describeOpenError({ ok: false, error: 'permission_denied', message: 'EACCES: no' }, '~/work/locked');
}
console.log(JSON.stringify(said));
""")
        for loc, said in out.items():
            with self.subTest(locale=loc):
                self.assertEqual((said["actions"], said["folder"]), (["copy", "folder"], "~/work"))
                self.assertNotIn("EACCES", said["title"] + said["hint"])
        self.assertNotEqual(out["en-US"]["title"], out["pt-BR"]["title"])

    def test_sizes_follow_the_page_language(self):
        out = run_node(self, """
const { setLocale } = await import('./app/i18n.js');
const { fmtBytes } = await import('./viewer/utils.js');
const n = 1.5 * 1024 * 1024;
setLocale('en-US'); const en = fmtBytes(n);
setLocale('pt-BR'); const pt = fmtBytes(n);
console.log(JSON.stringify({ en, pt }));
""")
        self.assertEqual((out["en"], out["pt"]), ("1.5 MB", "1,5 MB"))


if __name__ == "__main__":
    unittest.main()
