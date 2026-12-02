"""The marks of tabs whose shell loads a project's environment (container/web/herdr/stack-loading.mjs, docs/stacks-design.md 7.1):
bashrc.sh writes $SB_RUN_DIR/stack-loading/<tab> ("<project>\\t<start, epoch s>"), and the snapshot reports the live tabs that have
one, so the Web Studio covers their terminal with its loader.

One node run reads a mktemp folder of marks; each test checks one rule of its answer.

Run: python3 tests/fast/test_stack_loading_web.py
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

MODULE = os.path.join(ROOT, "container", "web", "herdr", "stack-loading.mjs")
NODE = shutil.which("node")
NOW = 1_800_000_000

SCRIPT = r"""
import { readStackLoading } from %s;
const terms = [{ address: 'live' }, { address: 'stale' }, { address: 'quiet' }];
process.stdout.write(JSON.stringify({
  marks: readStackLoading(terms, process.env.DIR, %d * 1000),
  missing: readStackLoading(terms, process.env.DIR + '/none', %d * 1000),
}));
"""


@unittest.skipUnless(NODE, "node not installed")
class StackLoading(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        tmp = tempfile.mkdtemp()
        cls.addClassCleanup(shutil.rmtree, tmp, ignore_errors=True)
        marks = {"live": "mobile\t%d\n" % (NOW - 4), "gone": "mobile\t%d\n" % NOW, "stale": "mobile\t%d\n" % (NOW - 3600)}
        for name, text in marks.items():
            with open(os.path.join(tmp, name), "w") as f:
                f.write(text)
        env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "DIR": tmp, "SB_RUN_DIR": tmp}
        p = subprocess.run([NODE, "--input-type=module", "-e", SCRIPT % (json.dumps("file://" + MODULE), NOW, NOW)],
                           env=env, capture_output=True, text=True, timeout=20)
        if p.returncode != 0:
            raise AssertionError(p.stderr)
        cls.out = json.loads(p.stdout)

    def test_a_live_tab_with_a_mark_is_reported_with_its_project_and_start(self):
        self.assertEqual(self.out["marks"]["live"], {"project": "mobile", "at": (NOW - 4) * 1000})

    def test_the_mark_of_a_tab_that_is_gone_is_ignored(self):
        self.assertNotIn("gone", self.out["marks"])

    def test_a_mark_older_than_ten_minutes_is_ignored(self):
        self.assertNotIn("stale", self.out["marks"])

    def test_no_folder_is_no_tab(self):
        self.assertEqual(self.out["missing"], {})


if __name__ == "__main__":
    unittest.main(verbosity=2)
