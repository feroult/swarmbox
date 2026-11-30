"""swarmbox-mobile: pairing codes, the paired devices, unpairing; the files the gateway reads (contracts/m-v1, pair-offer)."""
import datetime
import hashlib
import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import contract  # noqa: E402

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

    def offer(self, *args, **env):
        r = self.run_cli("pair", "--json", *args, **env)
        self.assertEqual(r.returncode, 0, r.stderr)
        return json.loads(r.stdout)

    def test_pair_makes_a_pair_offer_of_the_contract(self):
        offer = self.offer("--name", "devbox", "--url", "http://192.168.1.20:7681")
        self.assertEqual(contract.errors("pair-offer", offer), [])
        self.assertEqual(offer["urls"], ["http://192.168.1.20:7681/m/v1"])
        ends = datetime.datetime.fromisoformat(offer["expires_at"].replace("Z", "+00:00"))
        left = ends - datetime.datetime.now(datetime.timezone.utc)
        self.assertTrue(datetime.timedelta(minutes=4) < left <= datetime.timedelta(minutes=5))

    def test_the_code_is_kept_only_as_its_hash_in_private_files(self):
        code = self.offer()["code"]
        codes = self.read("pairing.json")["codes"]
        self.assertEqual([c["code_sha256"] for c in codes], [hashlib.sha256(code.encode()).hexdigest()])
        self.assertNotIn(code, json.dumps(codes))
        self.assertEqual(stat.S_IMODE(os.stat(self.state).st_mode), 0o700)
        for name in ("pairing.json", "box.json"):
            self.assertEqual(stat.S_IMODE(os.stat(os.path.join(self.state, name)).st_mode), 0o600, name)

    def test_the_box_id_is_made_once(self):
        self.assertEqual(self.offer()["box_id"], self.offer()["box_id"])

    def test_codes_stay_open_side_by_side_and_ended_ones_are_dropped(self):
        os.makedirs(self.state, mode=0o700)
        with open(os.path.join(self.state, "pairing.json"), "w", encoding="utf-8") as f:
            json.dump({"schema": 1, "codes": [{"code_sha256": "old", "expires_at": "2020-01-01T00:00:00Z"}]}, f)
        first, second = self.offer()["code"], self.offer()["code"]
        self.assertNotEqual(first, second)
        hashes = [c["code_sha256"] for c in self.read("pairing.json")["codes"]]
        self.assertEqual(hashes, [hashlib.sha256(c.encode()).hexdigest() for c in (first, second)])

    def test_without_an_address_it_offers_the_web_port(self):
        self.assertEqual(self.offer(SWARMBOX_WEB_PORT="7690")["urls"], ["http://localhost:7690/m/v1"])

    def test_an_address_that_is_not_http_is_refused(self):
        self.assertEqual(self.run_cli("pair", "--url", "ftp://x").returncode, 2)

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
        os.makedirs(self.state, mode=0o700)
        lock = os.path.join(self.state, ".lock")
        open(lock, "w").close()
        r = self.run_cli("pair", SWARMBOX_TEST_MOBILE_LOCK_WAIT="0.2")
        self.assertEqual(r.returncode, 1)
        self.assertIn("busy", r.stderr)
        old = os.stat(lock).st_mtime - 60
        os.utime(lock, (old, old))
        self.offer(SWARMBOX_TEST_MOBILE_LOCK_WAIT="0.2")
        self.assertFalse(os.path.exists(lock))

    def test_devices_shows_a_name_s_control_characters_escaped(self):
        os.makedirs(self.state, mode=0o700)
        with open(os.path.join(self.state, "devices.json"), "w", encoding="utf-8") as f:
            json.dump({"schema": 1, "devices": [{"device_id": "d_1a2b3c4d", "name": "Ph\x1b[2Jone", "platform": "ios",
                                                  "last_seen": "2026-11-30T12:00:00Z"}]}, f)
        out = self.run_cli("devices").stdout
        self.assertNotIn("\x1b", out)
        self.assertIn("Ph\\x1b[2Jone", out)
        self.assertIn("seen 2026-11-30T12:00:00Z", out)

    def test_with_mobile_off_nothing_is_paired(self):
        r = self.run_cli("pair", SWARMBOX_MOBILE_ENABLED="0")
        self.assertEqual(r.returncode, 1)
        self.assertIn("mobile.enabled=0", r.stderr)
        self.assertFalse(os.path.exists(self.state))

    def test_usage(self):
        self.assertEqual(self.run_cli().returncode, 2)
        self.assertEqual(self.run_cli("--help").returncode, 0)
        self.assertEqual(self.run_cli("unpair").returncode, 2)


if __name__ == "__main__":
    unittest.main()
