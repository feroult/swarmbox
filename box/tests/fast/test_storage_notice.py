"""The storage notice of the sidebar (public/app/storage-notice.js): when the disk is worth a word, and that asking never keeps a sleeping box awake.

Run: python3 -W error tests/fast/test_storage_notice.py
"""
import json
import os
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

NOTICE_HARNESS = r"""
import assert from 'node:assert/strict';

const fetched = [];
let nextResponse = { ok: false, status: 503, json: async () => ({}) };
globalThis.fetch = async (url, opts) => {
  fetched.push({ url, headers: opts && opts.headers ? opts.headers : {} });
  return nextResponse;
};
globalThis.document = {
  visibilityState: 'visible',
  querySelectorAll: () => [],
  querySelector: () => null,
  getElementById: () => null,
};

const { pollStorage, storageNoticeLevel } = await import(NOTICE_PATH);
assert.equal(storageNoticeLevel({ available: true, disk: { level: 'ok' } }), '');
assert.equal(storageNoticeLevel({ available: true, disk: { level: 'warn' } }), 'warn');
assert.equal(storageNoticeLevel({ available: true, disk: { level: 'critical' } }), 'critical');
assert.equal(storageNoticeLevel({ available: false, disk: { level: 'critical' } }), '');

// 503 from a sleeping host is ignored quietly and sends X-SwarmBox-Background: 1
await pollStorage();
assert.equal(fetched.length, 1);
assert.equal(fetched[0].url, '/box/v1/storage');
assert.equal(fetched[0].headers['X-SwarmBox-Background'], '1');

// Hidden tab does not poll at all
globalThis.document.visibilityState = 'hidden';
await pollStorage();
assert.equal(fetched.length, 1);

console.log('STORAGE_NOTICE_OK');
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class StorageNotice(unittest.TestCase):
    def test_it_asks_as_the_background_and_not_at_all_from_a_hidden_tab(self):
        notice = os.path.join(ROOT, "container", "web", "herdr", "public", "app", "storage-notice.js")
        p = subprocess.run(["node", "--input-type=module", "-e", NOTICE_HARNESS.replace("NOTICE_PATH", json.dumps("file://" + notice))],
                           capture_output=True, text=True, timeout=30)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout, p.stderr))
        self.assertIn("STORAGE_NOTICE_OK", p.stdout)


if __name__ == "__main__":
    unittest.main(verbosity=2)
