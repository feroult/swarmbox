"""The phone's sysop setting: <state>/sysop/config.json, written by the Web Studio's writeSysopConfig (PATCH /m/v1/sysop/config) and read
by the sysop service at the start of each goal (swarmbox_sysop/config.py file_autonomy). Its autonomy wins over SWARMBOX_SYSOP_AUTONOMY;
a damaged file is said once and ignored; the service alone writes status.json, with the level it uses.

The real writer under node and the real service with the fake bus and the fake brain of test_sysop_service.
Run with: python3 -W error tests/fast/test_sysop_config_file.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import test_sysop_service as tss  # noqa: E402
from helpers import ROOT, isolated_child_env  # noqa: E402

from swarmbox_sysop import ipc  # noqa: E402

STORE_MJS = "file://" + os.path.join(ROOT, "container", "web", "herdr", "sysop-store.mjs")


def write_config_like_the_phone(file, autonomy):
    """writeSysopConfig, as the PATCH of the mobile API calls it."""
    tmp = tempfile.mkdtemp(prefix="swarmbox-test-sysopcfg.")
    try:
        script = ("import { writeSysopConfig } from %s;\n"
                  "console.log(JSON.stringify(writeSysopConfig({ autonomy: %s }, { by: 'd_test', file: %s })));"
                  % (json.dumps(STORE_MJS), json.dumps(autonomy), json.dumps(file)))
        r = subprocess.run(["node", "--input-type=module", "-e", script], capture_output=True, text=True, timeout=30,
                           env=isolated_child_env(tmp))
        if r.returncode != 0:
            raise AssertionError(r.stderr)
        return json.loads(r.stdout)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class PhoneAutonomy(tss.Base):
    def config_file(self):
        return os.path.join(self.e.paths.state, "config.json")

    def goal_autonomy(self, gid):
        return ipc.read_json(os.path.join(self.e.paths.goal_dir(gid), "context.json"))["autonomy"]

    def test_the_level_set_on_the_phone_holds_from_the_next_goal(self):
        self.start(autonomy="full-auto")
        first = self.goal("one")
        self.wait_state(first)
        self.assertEqual(self.goal_autonomy(first), "full-auto")
        write_config_like_the_phone(self.config_file(), "confirm-all")
        second = self.goal("two")
        self.wait_state(second)
        self.assertEqual(self.goal_autonomy(second), "confirm-all", "the policy of the goal")
        self.assertEqual(self.status()["settings"]["autonomy"], "confirm-all", "status.json says the level in use")

    def test_the_writer_keeps_other_keys_and_leaves_status_json_to_the_service(self):
        os.makedirs(self.e.paths.state, exist_ok=True)
        with open(self.config_file(), "w") as f:
            json.dump({"autonomy": "auto", "from_the_future": {"x": 1}}, f)
        os.makedirs(self.e.paths.run, exist_ok=True)
        with open(self.e.paths.status, "w") as f:
            f.write('{"settings": {"autonomy": "full-auto"}}\n')
        write_config_like_the_phone(self.config_file(), "confirm-risky")
        got = ipc.read_json(self.config_file())
        self.assertEqual((got["autonomy"], got["from_the_future"]), ("confirm-risky", {"x": 1}))
        self.assertEqual(ipc.read_json(self.e.paths.status)["settings"]["autonomy"], "full-auto")

    def test_a_damaged_file_is_said_once_and_the_default_holds(self):
        self.start(autonomy="auto")
        logs = []
        self.svc.log = logs.append
        with open(self.config_file(), "w") as f:
            f.write('{"autonomy": "confirm-all"')
        for text in ("one", "two"):
            gid = self.goal(text)
            self.wait_state(gid)
            self.assertEqual(self.goal_autonomy(gid), "auto")
        said = [m for m in logs if "config.json" in m]
        self.assertEqual(len(said), 1, logs)
        self.assertIn("autonomy stays auto", said[0])


if __name__ == "__main__":
    unittest.main()
