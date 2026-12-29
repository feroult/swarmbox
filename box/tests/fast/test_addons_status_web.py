"""The Web Studio's reading of the record of the start's installs (<run>/addons.json, container/web/herdr/addons-status.mjs): an agent of
WITH that is queued, installing or failed carries `install` in the launcher's list (listInstalledAgents), and an installed agent never
does. The repository's addons are the image level; HOME and the run folder are scratch folders.
Run: python3 tests/fast/test_addons_status_web.py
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
HARNESS = r"""
const S = await import(process.env.STATUS_MJS);
const P = await import(process.env.FACTS_MJS);
const states = Object.fromEntries(S.installStates(process.env));
const listed = P.listInstalledAgents(process.env).map((a) => [a.id, a.install || null]);
process.stdout.write(JSON.stringify({ states, listed }));
"""


@unittest.skipUnless(shutil.which("node"), "node is not installed")
class InstallStates(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="addons-status-web-")
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)
        self.run_dir = os.path.join(self.tmp, "run")
        self.state = os.path.join(self.tmp, "image-state")
        os.makedirs(self.run_dir)
        os.makedirs(os.path.join(self.state, "claude", "self"))
        with open(os.path.join(self.state, "claude", "self", ".swarmbox-env"), "w") as f:
            f.write("ARCH=amd64\n")

    def record(self, addons, state="installing"):
        with open(os.path.join(self.run_dir, "addons.json"), "w") as f:
            json.dump({"schema": 1, "state": state, "addons": [{"name": n, "state": s} for n, s in addons]}, f)

    def read(self):
        home = os.path.join(self.tmp, "home")
        os.makedirs(home, exist_ok=True)
        env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": home, "SB_RUN_DIR": self.run_dir,
               "SWARMBOX_TEST_IMAGE_ADDONS": os.path.join(ROOT, "container", "addons"),
               "SWARMBOX_TEST_USER_ADDONS": os.path.join(self.tmp, "user-addons"), "SWARMBOX_TEST_IMAGE_STATE": self.state,
               "XDG_CONFIG_HOME": os.path.join(home, ".config"), "SWARMBOX_WITH": "claude,codex,opencode,antigravity,sysop",
               "SWARMBOX_AGENT": "claude",
               "STATUS_MJS": os.path.join(HERDR, "addons-status.mjs"), "FACTS_MJS": os.path.join(HERDR, "tab-facts.mjs")}
        p = subprocess.run(["node", "--input-type=module", "-e", HARNESS], env=env, capture_output=True, text=True, timeout=60,
                           cwd=self.tmp)
        self.assertEqual(p.returncode, 0, p.stderr)
        return json.loads(p.stdout)

    def test_an_agent_of_with_on_its_way_carries_its_state_and_an_installed_one_does_not(self):
        self.record([("claude", "installing"), ("codex", "queued"), ("opencode", "installing"), ("antigravity", "failed"),
                     ("sysop", "queued")])
        got = self.read()
        self.assertEqual(got["states"], {"codex": "queued", "opencode": "installing", "agy": "failed"})
        self.assertEqual(dict(got["listed"]), {"claude": None, "codex": "queued", "opencode": "installing", "agy": "failed"})
        self.assertEqual(got["listed"][0][0], "claude", "the default agent stays first")

    def test_an_installed_addon_in_the_record_or_no_record_gives_no_state(self):
        self.record([("codex", "installed")], state="done")
        self.assertEqual(self.read()["states"], {})
        os.unlink(os.path.join(self.run_dir, "addons.json"))
        got = self.read()
        self.assertEqual(got["states"], {})
        self.assertTrue(all(st is None for _, st in got["listed"]), got)


if __name__ == "__main__":
    unittest.main()
