"""runWorktreeCmd (pins-store.mjs) reads the whole JSON report of swarmbox-worktree.

`diff` keeps up to 256 KiB of diff, and JSON escaping makes its report longer than that: a report cut at its start used to parse
as nothing, and /api/worktrees/diff answered 200 with `null` (the View diff button then showed an error). A fake worktree program
prints the reports, so no git and no box is needed.

Run: python3 tests/fast/test_worktree_cmd_output.py
"""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

PINS_STORE = os.path.join(ROOT, "container", "web", "herdr", "pins-store.mjs")

FAKE_WT = r"""#!/usr/bin/env python3
import json, sys
if sys.argv[1] == "diff":
    # 300 000 newlines: each becomes two characters in JSON, so the report is past 512 KiB
    print(json.dumps({"ok": True, "branch": "b", "base": "main", "diff": "\n" * 300000, "truncated": True}))
else:
    print("{not json")
"""

SCRIPT = """
import assert from 'node:assert/strict';
const { runWorktreeCmd } = await import(process.env.PINS_STORE);
const d = await runWorktreeCmd(['diff', '/x']);
assert.equal(d.ok, true);
assert.equal(d.diff.length, 300000);
await assert.rejects(runWorktreeCmd(['status', '/x']), (e) => e.code === 'worktree_bad_output');
console.log('WT_OUTPUT_OK');
"""


class WorktreeCmdOutput(unittest.TestCase):
    def test_a_long_report_parses_whole_and_an_unparseable_one_is_an_error(self):
        tmp = tempfile.mkdtemp(prefix="swarmbox-test-wtout.")
        self.addCleanup(shutil.rmtree, tmp, True)
        fake = os.path.join(tmp, "fake-worktree")
        with open(fake, "w", encoding="utf-8") as f:
            f.write(FAKE_WT)
        os.chmod(fake, 0o755)
        script = os.path.join(tmp, "run.mjs")
        with open(script, "w", encoding="utf-8") as f:
            f.write(SCRIPT)
        env = {
            "PATH": os.environ.get("PATH", "/usr/local/bin:/usr/bin:/bin"),
            "HOME": tmp,
            "XDG_CONFIG_HOME": os.path.join(tmp, ".config"),
            "XDG_DATA_HOME": os.path.join(tmp, ".local", "share"),
            "XDG_STATE_HOME": os.path.join(tmp, ".local", "state"),
            "SB_RUN_DIR": os.path.join(tmp, "run"),
            "SWARMBOX_TEST_WORKTREE_BIN": fake,
            "PINS_STORE": PINS_STORE,
        }
        p = subprocess.run(["node", script], env=env, capture_output=True, text=True, timeout=30)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout, p.stderr))
        self.assertIn("WT_OUTPUT_OK", p.stdout)


if __name__ == "__main__":
    unittest.main()
