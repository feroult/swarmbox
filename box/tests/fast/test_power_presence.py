"""power-presence.mjs: the gateway's part of swarmbox-power (docs/power.md). presence.json exists while a client is in the
foreground and says when one last changed (a client whose socket came back by itself, quiet, keeps it in the foreground without
counting as a change); traffic.json says when a preview was last visited, written at most once per interval.
Nothing else is written. A temporary SB_RUN_DIR; node runs the module directly."""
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

SCRIPT = r"""
import fs from 'node:fs';
import { createPowerPresence } from './power-presence.mjs';
let t = 1_796_800_000_000;
const p = createPowerPresence({ env: { SB_RUN_DIR: process.env.RUN }, now: () => t, renewMs: 3_600_000 });
const read = (f) => (fs.existsSync(f) ? JSON.parse(fs.readFileSync(f, 'utf8')) : null);
const out = {};
const a = {}, b = {};
p.set(a, { state: 'background' });
out.background_only = read(p.presenceFile);
t += 5000;
p.set(a, { state: 'foreground' });
out.foreground = read(p.presenceFile);
t += 7000;
p.set(b, { state: 'background' });
out.other_in_background = read(p.presenceFile);
p.remove(a);
out.foreground_gone = read(p.presenceFile);
p.traffic();
out.traffic = read(p.trafficFile);
t += 3000;
p.traffic();
out.traffic_soon_after = read(p.trafficFile);
t += 10000;
p.traffic();
out.traffic_later = read(p.trafficFile);
t += 60000;
p.set(b, { state: 'foreground', quiet: true });
out.quiet_reconnect = read(p.presenceFile);
p.stop();
out.after_stop = read(p.presenceFile);
out.files = fs.readdirSync(process.env.RUN + '/power').sort();
console.log(JSON.stringify(out));
"""


@unittest.skipUnless(NODE, "node is not installed")
class PowerPresence(unittest.TestCase):
    def test_presence_and_traffic(self):
        tmp = tempfile.mkdtemp(prefix="swarmbox-test-powerpresence-")
        self.addCleanup(shutil.rmtree, tmp, True)
        p = subprocess.run([NODE, "--input-type=module", "-e", SCRIPT], cwd=HERDR, env=dict(os.environ, RUN=tmp),
                           capture_output=True, text=True, timeout=20)
        self.assertEqual(p.returncode, 0, p.stderr)
        out = json.loads(p.stdout)
        t0 = 1_796_800_000
        self.assertIsNone(out["background_only"])
        self.assertEqual(out["foreground"], {"until": t0 + 5 + 30, "active_at": t0 + 5})
        self.assertEqual(out["other_in_background"]["active_at"], t0 + 5)
        self.assertIsNone(out["foreground_gone"])
        self.assertEqual(out["traffic"], {"at": t0 + 12})
        self.assertEqual(out["traffic_soon_after"], {"at": t0 + 12})
        self.assertEqual(out["traffic_later"], {"at": t0 + 25})
        self.assertEqual(out["quiet_reconnect"], {"until": t0 + 85 + 30, "active_at": t0 + 5})
        self.assertIsNone(out["after_stop"])
        self.assertEqual(out["files"], ["traffic.json"])


if __name__ == "__main__":
    unittest.main()
