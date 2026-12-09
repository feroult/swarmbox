"""power-wakes.mjs: the gateway types a wake's text into its tab at its time (docs/power.md). Due: sent and removed; to come: left;
the agent busy: kept for the next tick; the tab gone: dropped; more than an hour late: dropped unsent; a text that starts with "/" goes
with --slash; a damaged file is removed. A temporary SB_RUN_DIR and a fake send; no tab of the box is typed into."""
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
NODE = shutil.which("node")
T = 1_796_800_000

SCRIPT = r"""
import fs from 'node:fs';
import { createPowerWakes } from './power-wakes.mjs';
const T = Number(process.env.T) * 1000;
const sent = [];
const answers = JSON.parse(process.env.ANSWERS);
const w = createPowerWakes({
  env: { SB_RUN_DIR: process.env.RUN }, now: () => T, log: () => {},
  send: async (args) => { sent.push(args); return answers[args[1]] || { ok: true }; },
});
await w.tick();
console.log(JSON.stringify({ sent, left: fs.readdirSync(w.dir).sort() }));
"""


@unittest.skipUnless(NODE, "node is not installed")
class PowerWakes(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-powerwakes-")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.dir = os.path.join(self.tmp, "power", "wakes")
        os.makedirs(self.dir)

    def wake(self, wid, at, tab, text):
        with open(os.path.join(self.dir, wid + ".json"), "w") as f:
            json.dump({"id": wid, "made": T - 60, "at": at, "tab": tab, "text": text}, f)

    def tick(self, answers=None):
        p = subprocess.run([NODE, "--input-type=module", "-e", SCRIPT], cwd=HERDR, capture_output=True, text=True, timeout=20,
                           env=dict(os.environ, RUN=self.tmp, T=str(T), ANSWERS=json.dumps(answers or {})))
        self.assertEqual(p.returncode, 0, p.stderr)
        return json.loads(p.stdout)

    def test_what_is_sent_kept_and_dropped(self):
        self.wake("w00000001", T - 5, "t1", "check the CI")
        self.wake("w00000002", T + 600, "t2", "later")
        self.wake("w00000003", T - 5, "t3", "go on")
        self.wake("w00000004", T - 5, "t4", "go on")
        self.wake("w00000005", T - 3601, "t5", "too late")
        self.wake("w00000006", T - 5, "t6", "/loop again")
        with open(os.path.join(self.dir, "w00000007.json"), "w") as f:
            f.write('{"id": "w00000007", "at": "soon"}')
        out = self.tick({"t3": {"err": "busy_tab"}, "t4": {"err": "no_such_tab"}})
        self.assertEqual(sorted(out["sent"]), [["send", "t1", "--run", "check the CI"], ["send", "t3", "--run", "go on"],
                                               ["send", "t4", "--run", "go on"], ["send", "t6", "--run", "/loop again", "--slash"]])
        self.assertEqual(out["left"], ["w00000002.json", "w00000003.json"])


if __name__ == "__main__":
    unittest.main()
