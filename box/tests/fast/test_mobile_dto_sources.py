"""A goal's source in the mobile API: the app's own (app, app.voice, app.explain) and the box's names pass, anything else
is `other`. Found end to end: a goal sent from the app showed as "elsewhere" because the DTO did not know `app`.

Run: python3 tests/fast/test_mobile_dto_sources.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import contract  # noqa: E402
from helpers import ROOT  # noqa: E402

DTO = os.path.join(ROOT, "container", "web", "herdr", "mobile-dto.mjs")

HARNESS = r"""
import { mobileSnapshot } from DTO_PATH;
const sources = ['app', 'app.voice', 'app.explain', 'web', 'voice', 'cli', 'schedule', 'telegram'];
const s = { home: '/home/agent', terminals: [], sysop: { up: true, bus: 'connected', state: 'idle',
  turns: sources.map((source, i) => ({ id: `g${i}`, prompt: `goal ${i}`, source, state: 'done', started: 1796078283000 + i })) } };
const snap = mobileSnapshot(s, { seq: 'e1:1', now: 1796078300000, env: {} });
console.log(JSON.stringify(snap));
"""


@unittest.skipUnless(shutil.which("node"), "needs node")
class MobileDtoSourceTests(unittest.TestCase):
    def test_the_apps_sources_pass_and_an_unknown_one_is_other(self):
        tmp = tempfile.mkdtemp(prefix="swarmbox-test-mobile-dto-")
        self.addCleanup(shutil.rmtree, tmp, True)
        run = os.path.join(tmp, "run.mjs")
        with open(run, "w") as f:
            f.write(HARNESS.replace("DTO_PATH", json.dumps(DTO)))
        p = subprocess.run(["node", run], capture_output=True, text=True, timeout=30,
                           env={"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": tmp})
        self.assertEqual(p.returncode, 0, p.stderr)
        snap = json.loads(p.stdout)
        self.assertEqual([g["source"] for g in snap["sysop"]["goals"]],
                         ["app", "app.voice", "app.explain", "web", "voice", "cli", "schedule", "other"])
        self.assertEqual(contract.errors("snapshot", snap), [])


if __name__ == "__main__":
    unittest.main(verbosity=2)
