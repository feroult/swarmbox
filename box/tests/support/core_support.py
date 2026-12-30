"""swarmbox-core as the box runs it, for a test: the launcher, the terminals through the real `swarmbox-tabs watch` on a fake herdr-core, and the real Chat
engine with the fake agent."""
import json
import os
import subprocess
import time
import unittest

import contract
from api_support import AUTHOR, Unix, launcher
from chat_support import chat_world
from helpers import ROOT
from tabs_support import FakeHc
from waiting import wait_until
from warm import Warm


class CoreWorld(unittest.TestCase):
    """A box of a core, the engine and terminals: `self.env` is its environment."""

    def setUp(self):
        self.ft = FakeHc()
        self.addCleanup(self.ft.close)
        self.ft.term("t1", "shell")
        self.ft.save()
        bin_dir = os.path.join(self.ft.dir, "bin")
        os.mkdir(bin_dir)
        warm = Warm(bin_dir, dict({n: os.path.join(ROOT, "container", "scripts", n + ".py") for n in ("swarmbox-tabs", "swarmbox-agents", "swarmbox-state")}, hc=self.ft.bin))
        self.addCleanup(warm.close)
        self.ft.bin = os.path.join(bin_dir, "hc")
        more = {k: v for k, v in self.ft.env().items() if k in ("FAKE_HC_STATE", "SB_TABS_BIN")}
        self.dir, self.env = chat_world(self, REAL_TABS="1", SWARMBOX_CHAT_TABS_CMD=os.path.join(bin_dir, "swarmbox-tabs"), **more)
        self.env["PATH"] = bin_dir + ":" + self.env["PATH"]
        self.env.update(SWARMBOX_TEST_LIB=os.path.join(ROOT, "container", "scripts"), SWARMBOX_TEST_BLOCKS_DIR=os.path.join(ROOT, "container"),
                        SWARMBOX_TEST_RUN_DIR=self.env["SB_RUN_DIR"], SWARMBOX_IMAGE_ADDONS_DIR=os.path.join(ROOT, "container", "addons"))  # not those of the box the tests run in
        self.start()

    def start(self):
        log = open(os.path.join(self.dir, "core.log"), "a")
        self.addCleanup(log.close)
        self.p = subprocess.Popen(["bash", launcher(self, "core"), "run"], env=self.env, stdin=subprocess.DEVNULL, stdout=log, stderr=log)
        self.addCleanup(self.p.wait)
        self.addCleanup(self.p.terminate)
        self.sock = os.path.join(self.dir, "run", "core", "box.sock")
        self.assertTrue(wait_until(lambda: self.get("")["api"], 10), "the core did not start")

    def call(self, method, path, body=None, shape=None):
        c = Unix(self.sock)
        try:
            c.request(method, "/v1" + path, None if body is None else json.dumps(body))
            r = c.getresponse()
            o = json.loads(r.read())
        finally:
            c.close()
        self.assertEqual(r.status, 200, o)
        if shape:
            self.assertEqual(contract.errors(shape, o, "box-v1"), [])
        return o

    def get(self, path, shape=None):
        return self.call("GET", path, shape=shape)

    def change(self, path, **body):
        self.n = getattr(self, "n", 0) + 1
        return self.call("POST", path, dict(body, request={"id": "req_%010d" % (time.time_ns() % 10**9 + self.n), "author": AUTHOR}), "done")

    def until(self, sid, state):
        self.assertTrue(wait_until(lambda: self.get("/sessions/" + sid)["state"] == state, 15), "never %s: %s" % (state, self.get("/sessions/" + sid)))
        return self.get("/sessions/" + sid, "session")
