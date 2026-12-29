"""Which switches of the box's active tab a Web Studio page follows (public/app/follow-tab.js), and what the server says of each one
(hc-client.mjs activeTab): who moved it, for the pages and the size log.

Real programs: the modules under node.
Run with: python3 -W error tests/fast/test_follow_tab.py
"""
import json
import os
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

WEB = os.path.join(ROOT, "container", "studio")


def run_node(test, body, **env):
    r = subprocess.run(["node", "--input-type=module", "-e", body], cwd=WEB, capture_output=True, text=True, timeout=30,
                       env=dict(os.environ, **env))
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout.strip().splitlines()[-1])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class FollowTab(unittest.TestCase):
    def follows(self, **over):
        case = dict({"active": "t2", "by": "phone", "last": "t1", "activeId": "t1", "known": True}, **over)
        return run_node(self, """
const { followsActive } = await import('./app/follow-tab.js');
console.log(JSON.stringify(followsActive(%s, 1000000)));""" % json.dumps(case))

    def test_an_idle_page_follows_another_page(self):
        self.assertTrue(self.follows(typedMs=1000000 - 30000))

    def test_a_page_typed_in_stays_when_another_page_switches(self):
        self.assertFalse(self.follows(typedMs=1000000 - 29000))

    def test_a_page_typed_in_still_follows_a_program_of_the_box(self):
        self.assertTrue(self.follows(typedMs=999999, by=""))

    def test_a_page_with_a_message_half_written_stays_whoever_switches(self):
        self.assertFalse(self.follows(writing=True, by=""))
        self.assertFalse(self.follows(writing=True, typedMs=0))

    def test_an_old_snapshot_never_pulls_the_page_back(self):
        self.assertFalse(self.follows(last="t2"))
        self.assertFalse(self.follows(switchedMs=999000))


if __name__ == "__main__":
    unittest.main()
