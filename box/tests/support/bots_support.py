"""swarmbox-bots as the box runs it, for a test: the launcher and the real sysop beside it, whose brain is the fake claude."""
import json
import os
import socket
import subprocess
import sys
import time
import unittest

import contract
import sysop_support as ss
from api_support import AUTHOR, Unix, launcher
from helpers import ROOT
from waiting import wait_until

SCRIPTS = os.path.join(ROOT, "container", "scripts")


class BotsWorld(unittest.TestCase):
    """The bots service and the terminals it works in: `self.env` is its environment, `run_sysop()` starts the sysop beside it."""

    def setUp(self):
        self.e = ss.Env()
        self.addCleanup(self.e.cleanup)
        d = self.e.dir
        self.tabs = ss.FakeTabs(os.path.join(d, "tabs.sock"))
        self.addCleanup(self.tabs.stop)
        self.script_file = os.path.join(d, "script.json")
        bin_dir = os.path.join(d, "bin")
        os.mkdir(bin_dir)
        with open(os.path.join(bin_dir, "swarmbox-sysop"), "w") as f:
            f.write("#!/bin/sh\nPYTHONPATH=%s:%s exec %s -B -m swarmbox_sysop \"$@\"\n" % (ss.LIB, SCRIPTS, sys.executable))
        os.chmod(f.name, 0o755)
        record = os.path.join(self.e.env["HOME"], ".local", "share", "swarmbox", "addons", "sysop", "current")
        os.makedirs(record)
        open(os.path.join(record, ".swarmbox-env"), "w").close()
        self.env = dict(self.e.env, **self.tabs.cmd_env)
        self.env.update(PATH=bin_dir + ":" + self.env["PATH"], XDG_STATE_HOME=self.env["SB_STATE_DIR"], SB_STATE_DIR=os.path.join(self.env["SB_STATE_DIR"], "swarmbox"),
                        SWARMBOX_TEST_LIB=SCRIPTS, SWARMBOX_TEST_BLOCKS_DIR=os.path.join(ROOT, "container"), SWARMBOX_TEST_RUN_DIR=self.env["SB_RUN_DIR"],
                        SWARMBOX_TEST_FAKE_CLAUDE_SCRIPT=self.script_file, SWARMBOX_SYSOP_PRESEED="0", SWARMBOX_SYSOP_AUTONOMY="confirm-risky", SWARMBOX_SYSOP_COUNTDOWN="0",
                        SWARMBOX_TEST_SETTLE="0.05,0.5,0.05")
        os.makedirs(self.e.paths.run, exist_ok=True)      # a box where it ran before: the service watches the folder from its start, and does not look for it every 2 s
        self.tabs.model._env = self.env      # the script of the model is told by the environment of the box
        self.bots = self.start(["bash", launcher(self, "bots"), "run"], "bots.log")
        self.sock = os.path.join(self.env["SB_RUN_DIR"], "bots", "bots.sock")
        self.assertTrue(wait_until(lambda: os.path.exists(self.sock), 10), "the service did not start")

    def start(self, args, log):
        with open(os.path.join(self.e.dir, log), "a") as f:
            p = subprocess.Popen(args, env=self.env, stdin=subprocess.DEVNULL, stdout=f, stderr=f)
        self.addCleanup(p.wait)
        self.addCleanup(p.terminate)
        return p

    def script(self, *steps):
        with open(self.script_file, "w") as f:
            json.dump(list(steps), f)

    def call(self, method, path, body=None, shape="done", ok=200):
        c = Unix(self.sock)
        try:
            c.request(method, "/v1" + path, None if body is None else json.dumps(body))
            r = c.getresponse()
            o = json.loads(r.read())
        finally:
            c.close()
        self.assertEqual(r.status, ok, o)
        self.assertEqual(contract.errors(shape if ok == 200 else "error", o, "bots-v1"), [])
        return o

    def view(self):
        return self.call("GET", "/bots/sysop", shape="view")

    def change(self, method, path, ok=200, **body):
        self.n = getattr(self, "n", 0) + 1
        return self.call(method, "/bots/sysop/" + path, dict(body, request={"id": "req_%010d" % (time.time_ns() % 10**9 + self.n), "author": AUTHOR}), ok=ok)

    def until(self, fn, what):
        self.assertTrue(wait_until(lambda: fn(self.view()), 15), "%s: %s" % (what, json.dumps(self.view())[:3000]))
        return self.view()

    def turn(self, tid):
        return next(t for t in self.view()["turns"] if t["id"] == tid)

    def run_sysop(self):
        self.start([os.path.join(self.e.dir, "bin", "swarmbox-sysop"), "serve", "--log"], "sysop.log")
        self.until(lambda v: v["bot"]["state"] == "idle", "it never came up")
        self.assertTrue(wait_until(self.listening, 10), "its control socket")      # it says it is idle a moment before it listens

    def listening(self):
        with socket.socket(socket.AF_UNIX) as s:
            return s.connect_ex(os.path.join(self.e.paths.run, "control.sock")) == 0
