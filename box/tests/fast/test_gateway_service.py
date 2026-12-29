"""swarmbox-gateway as the box runs it: its launcher, its port, a real core behind it, a telephone that signs, and `swarmbox device` for the owner.
What it refuses and why is in test_gateway_*.mjs; this is that the pieces fit together.

Run: python3 tests/fast/test_gateway_service.py
"""
import json
import os
import shutil
import socket
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import contract  # noqa: E402
from api_support import launcher  # noqa: E402
from command_support import Command  # noqa: E402
from core_support import CoreWorld  # noqa: E402
from helpers import ROOT, reserve_port  # noqa: E402
from waiting import wait_until  # noqa: E402

PHONE = os.path.join(ROOT, "tests", "support", "gateway", "phone.mjs")


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Gateway(CoreWorld, Command):
    def setUp(self):
        super().setUp()
        port, hold = reserve_port()
        self.addCleanup(hold.close)
        self.port, self.base = port, "http://127.0.0.1:%d" % port
        self.env.update(SWARMBOX_TEST_WEB_PORT=str(port), SWARMBOX_TEST_WEB_IFACE="127.0.0.1")
        self.key = os.path.join(self.dir, "phone.json")
        self.open()

    def open(self):
        log = open(os.path.join(self.dir, "gateway.log"), "a")
        self.addCleanup(log.close)
        self.gateway = subprocess.Popen(["bash", launcher(self, "gateway"), "run"], env=self.env, stdin=subprocess.DEVNULL, stdout=log, stderr=log)
        self.addCleanup(self.gateway.wait)
        self.addCleanup(self.gateway.terminate)
        self.assertTrue(wait_until(self.listens, 10), "the gateway did not start")

    def listens(self):
        with socket.socket() as s:
            return s.connect_ex(("127.0.0.1", self.port)) == 0

    def phone(self, *args):
        p = subprocess.run(["node", PHONE, self.key, self.base, *args], env=self.env, capture_output=True, text=True, timeout=30)
        self.assertTrue(p.stdout, p.stderr)
        o = json.loads(p.stdout)
        return o["status"], o["body"]

    def test_a_telephone_is_let_in_works_outlives_the_gateway_and_is_let_in_no_more(self):
        self.assertTrue(wait_until(lambda: self.phone("pair", "My phone")[0] == 200, 10), "the box never had a name")
        status, hello = self.phone("call", "GET", "/gateway/v1")
        self.assertEqual((status, contract.errors("hello", hello, "gateway-v1"), hello["you"]["as"], hello["blocks"]["box"]), (200, [], "device", True))
        status, o = self.phone("call", "POST", "/box/v1/sessions", json.dumps({"agent": "demo", "view": "chat", "folder": {"root": "home", "path": ""}, "worktree": None, "mode": None, "model": None,
                                                                               "title": None, "resume": None, "context": True, "keep": True, "message": None}))
        self.assertEqual(status, 200, o)
        self.assertIn(o["session"]["id"], [s["id"] for s in self.get("/sessions")["sessions"]])
        listening = subprocess.run(["node", PHONE, self.key, self.base, "listen", "/box/v1/listen", "1"], env=self.env, capture_output=True, text=True, timeout=30)
        self.assertEqual(json.loads(listening.stdout.splitlines()[0])["op"], "listening")

        self.assertIn("My phone", self.ok("device"))
        self.assertEqual(self.ok("device", "deny", "my phone", "talk", "terminals", "manage"), "My phone: see approve files")
        self.gateway.kill()
        self.gateway.wait()
        self.no("unavailable", "device")
        self.open()
        status, o = self.phone("call", "POST", "/box/v1/sessions/%s/actions" % o["session"]["id"], json.dumps({"action": "close"}))
        self.assertEqual((status, o["error"]["code"]), (403, "forbidden"))
        self.assertEqual(self.phone("call", "GET", "/box/v1/sessions")[0], 200)

        self.assertEqual(self.ok("device", "allow", "My phone", "terminals"), "My phone: see approve files terminals")
        self.assertEqual(self.cli("device", "allow", "My phone", "everything")[0], 2)
        self.ok("device", "rename", "My phone", "Pocket")
        self.no("not_found", "device", "revoke", "My phone", "--yes")
        self.no("no_notices", "device", "try", "Pocket")
        self.assertEqual(self.cli("device", "revoke", "Pocket")[0], 2, "a program says --yes")
        self.assertEqual(self.ok("device", "revoke", "Pocket", "--yes"), "revoked")
        self.assertEqual(self.phone("call", "GET", "/box/v1/sessions")[1]["error"]["code"], "unpaired")
        self.assertEqual(self.ok("device", "list", "--json"), [])


if __name__ == "__main__":
    unittest.main(verbosity=2)
