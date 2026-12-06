"""swarmbox-mobile: the paired devices, unpairing, and the former pairing code's word; the files the gateway reads."""
import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest

SCRIPT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "container", "scripts", "swarmbox-mobile.py")


class MobileCliTests(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.mkdtemp(prefix="swarmbox-test-mobile-")
        self.addCleanup(shutil.rmtree, self.home)
        self.state = os.path.join(self.home, "state", "swarmbox", "mobile")

    def run_cli(self, *args, **env):
        e = {"PATH": os.environ["PATH"], "HOME": self.home, "XDG_STATE_HOME": os.path.join(self.home, "state")}
        e.update(env)
        return subprocess.run([sys.executable, SCRIPT, *args], env=e, capture_output=True, text=True, timeout=30)

    def read(self, name):
        with open(os.path.join(self.state, name), encoding="utf-8") as f:
            return json.load(f)

    def write_devices(self, devices):
        os.makedirs(self.state, mode=0o700, exist_ok=True)
        with open(os.path.join(self.state, "devices.json"), "w", encoding="utf-8") as f:
            json.dump({"schema": 1, "devices": devices}, f)

    def test_pair_says_a_phone_pairs_without_a_code_and_writes_nothing(self):
        r = self.run_cli("pair", "--json")
        self.assertEqual(r.returncode, 1)
        self.assertEqual(r.stdout, "")
        self.assertIn("no code", r.stderr)
        self.assertFalse(os.path.exists(self.state))

    def test_devices_lists_the_paired_phones_and_revoke_unpairs_one(self):
        self.assertIn("No phone is paired", self.run_cli("devices").stdout)
        os.makedirs(self.state, mode=0o700)
        with open(os.path.join(self.state, "devices.json"), "w", encoding="utf-8") as f:
            json.dump({"schema": 1, "devices": [
                {"device_id": "d_1a2b3c4d", "name": "Phone", "platform": "ios", "public_key": "k", "scopes": ["read"]},
                {"device_id": "d_5e6f7a8b", "name": "Tablet", "platform": "android", "public_key": "k", "scopes": ["read"]},
            ]}, f)
        listed = json.loads(self.run_cli("devices", "--json").stdout)
        self.assertEqual([d["device_id"] for d in listed], ["d_1a2b3c4d", "d_5e6f7a8b"])
        self.assertNotIn("public_key", listed[0])
        self.assertEqual(self.run_cli("revoke", "d_1a2b3c4d").returncode, 0)
        self.assertEqual([d["device_id"] for d in json.loads(self.run_cli("devices", "--json").stdout)], ["d_5e6f7a8b"])
        self.assertEqual(self.run_cli("revoke", "d_1a2b3c4d").returncode, 1)

    def test_a_revoked_device_is_kept_as_a_marker_without_its_key_for_30_days(self):
        os.makedirs(self.state, mode=0o700)
        with open(os.path.join(self.state, "devices.json"), "w", encoding="utf-8") as f:
            json.dump({"schema": 1, "devices": [
                {"device_id": "d_00000001", "revoked": True, "revoked_at": "2020-01-01T00:00:00Z"},
                {"device_id": "d_1a2b3c4d", "name": "Phone", "platform": "ios", "public_key": "k", "scopes": ["read"]},
            ]}, f)
        self.assertEqual(self.run_cli("revoke", "d_1a2b3c4d").returncode, 0)
        [marker] = self.read("devices.json")["devices"]
        self.assertEqual(marker["device_id"], "d_1a2b3c4d", "the old marker is gone, the new one kept")
        self.assertTrue(marker["revoked"])
        self.assertNotIn("public_key", marker)

    def test_a_held_lock_makes_it_wait_then_give_up_and_a_stale_one_is_broken(self):
        self.write_devices([{"device_id": "d_1a2b3c4d", "name": "Phone", "platform": "ios", "public_key": "k", "scopes": ["read"]}])
        lock = os.path.join(self.state, ".lock")
        open(lock, "w").close()
        r = self.run_cli("revoke", "d_1a2b3c4d", SWARMBOX_TEST_MOBILE_LOCK_WAIT="0.2")
        self.assertEqual(r.returncode, 1)
        self.assertIn("busy", r.stderr)
        old = os.stat(lock).st_mtime - 60
        os.utime(lock, (old, old))
        self.assertEqual(self.run_cli("revoke", "d_1a2b3c4d", SWARMBOX_TEST_MOBILE_LOCK_WAIT="0.2").returncode, 0)
        self.assertFalse(os.path.exists(lock))
        self.assertEqual(stat.S_IMODE(os.stat(self.state).st_mode), 0o700)
        self.assertEqual(stat.S_IMODE(os.stat(os.path.join(self.state, "devices.json")).st_mode), 0o600)

    def test_admin_allow_opens_the_admin_pairing_for_some_minutes(self):
        r = self.run_cli("admin", "allow", "5")
        self.assertEqual(r.returncode, 0, r.stderr)
        until = self.read("admin-pairing.json")["until"]
        self.assertRegex(until, r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$")
        self.assertEqual(self.run_cli("admin", "allow", "61").returncode, 2)

    def test_admin_gives_a_paired_phone_the_box_administration_and_takes_it_back(self):
        self.write_devices([{"device_id": "d_1a2b3c4d", "name": "Phone", "platform": "ios", "public_key": "k", "scopes": ["read", "goal"]}])
        self.assertEqual(self.run_cli("admin", "d_1a2b3c4d", "on").returncode, 0)
        self.assertEqual(self.read("devices.json")["devices"][0]["scopes"], ["read", "goal", "box.admin"])
        self.assertEqual(self.run_cli("admin", "d_1a2b3c4d", "off").returncode, 0)
        self.assertEqual(self.read("devices.json")["devices"][0]["scopes"], ["read", "goal"])
        self.assertEqual(self.run_cli("admin", "d_99999999", "on").returncode, 1)

    def test_devices_shows_a_name_s_control_characters_escaped(self):
        os.makedirs(self.state, mode=0o700)
        with open(os.path.join(self.state, "devices.json"), "w", encoding="utf-8") as f:
            json.dump({"schema": 1, "devices": [{"device_id": "d_1a2b3c4d", "name": "Ph\x1b[2Jone", "platform": "ios",
                                                  "last_seen": "2026-11-30T12:00:00Z"}]}, f)
        out = self.run_cli("devices").stdout
        self.assertNotIn("\x1b", out)
        self.assertIn("Ph\\x1b[2Jone", out)
        self.assertIn("seen 2026-11-30T12:00:00Z", out)

    def test_with_mobile_off_it_refuses(self):
        r = self.run_cli("devices", SWARMBOX_MOBILE_ENABLED="0")
        self.assertEqual(r.returncode, 1)
        self.assertIn("mobile.enabled=0", r.stderr)
        self.assertFalse(os.path.exists(self.state))

    def test_usage(self):
        self.assertEqual(self.run_cli().returncode, 2)
        self.assertEqual(self.run_cli("--help").returncode, 0)
        self.assertEqual(self.run_cli("unpair").returncode, 2)


if __name__ == "__main__":
    unittest.main()
