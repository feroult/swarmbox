"""The waits of swarmbox-power against a real Claude Code (docs/power.md, "What was measured"): what it says after a turn, and what its hooks tell the
box, are what the box was built on. A canary for a new version of Claude Code: it fails when the strings or the hook events change.

A private herdr-core in a short temporary folder (never the live one), the real `claude` (its binary, not the box's shim: the shim sets
SB_RUN_DIR to the live box's) with the box's layer of hooks pointed at this repository's swarmbox-power, the cheapest model, and two
turns: a background `sleep` (an inferred wait), then a Monitor and a one-shot cron (the hooks' waits). It spends a few cents of the
account's usage.

Run with: SWARMBOX_TEST_REAL_CLAUDE=1 CLAUDE_CODE_OAUTH_TOKEN=... python3 tests/slow/test_power_real_claude.py
(SWARMBOX_TEST_CLAUDE_BIN: the binary, default ~/.local/bin/claude)
"""
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

POWER = os.path.join(ROOT, "container", "scripts", "swarmbox-power.py")
TABS = os.path.join(ROOT, "container", "scripts", "swarmbox-tabs.py")
HOOKS = os.path.join(ROOT, "container", "addons", "claude", "agent", "power-hooks.json")
CLAUDE = os.environ.get("SWARMBOX_TEST_CLAUDE_BIN") or os.path.expanduser("~/.local/bin/claude")
ENABLED = (os.environ.get("SWARMBOX_TEST_REAL_CLAUDE") == "1" and bool(os.environ.get("CLAUDE_CODE_OAUTH_TOKEN"))
           and shutil.which("hc") is not None and os.access(CLAUDE, os.X_OK))


def wait_for(fn, seconds, step=1.0):
    end = time.time() + seconds
    while time.time() < end:
        v = fn()
        if v:
            return v
        time.sleep(step)
    return fn()


@unittest.skipUnless(ENABLED, "set SWARMBOX_TEST_REAL_CLAUDE=1 and CLAUDE_CODE_OAUTH_TOKEN (and have hc and the claude binary)")
class RealClaude(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.d = tempfile.mkdtemp(prefix="sbpw-", dir="/tmp")        # short: herdr-core's socket path is at most 107 bytes
        env = {k: v for k, v in os.environ.items() if not k.startswith("HC_") and k != "CLAUDE_CODE_OAUTH_TOKEN"}
        for k, sub in (("XDG_STATE_HOME", "state"), ("XDG_RUNTIME_DIR", "run"), ("XDG_CONFIG_HOME", "config"), ("SB_RUN_DIR", "sbrun")):
            env[k] = os.path.join(cls.d, sub)
            os.makedirs(env[k], mode=0o700)
        env["SB_BUS_SOCKET"] = os.path.join(cls.d, "bus.sock")
        cls.env = env
        work = os.path.join(cls.d, "work")
        os.makedirs(work)
        subprocess.run(["git", "init", "-q", work], check=True)
        with open(HOOKS, encoding="utf-8") as f:
            layer = f.read().replace("swarmbox-power hook claude", "%s %s hook claude" % (sys.executable, POWER))
        with open(os.path.join(cls.d, "layer.json"), "w", encoding="utf-8") as f:
            f.write(layer)
        token = os.path.join(cls.d, "token")             # a terminal gets the core's environment, not hc's: the token goes by a file
        fd = os.open(token, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(fd, "w") as f:
            f.write(os.environ["CLAUDE_CODE_OAUTH_TOKEN"])
        run = os.path.join(cls.d, "run.sh")
        with open(run, "w", encoding="utf-8") as f:     # claude's login breaks under other XDG folders: it gets the user's
            f.write('#!/bin/bash\ncd %s\nexec env -u XDG_STATE_HOME -u XDG_RUNTIME_DIR -u XDG_CONFIG_HOME CLAUDE_CODE_OAUTH_TOKEN="$(cat %s)" '
                    '%s --dangerously-skip-permissions --model haiku --settings %s/layer.json\n' % (work, token, CLAUDE, cls.d))
        os.chmod(run, 0o700)
        cls.hc("server", "start")
        out = cls.hc("run", "--bg", run)
        cls.tab = json.loads(out.strip().splitlines()[-1])["address"]

    @classmethod
    def tearDownClass(cls):
        cls.hc("kill", cls.tab, check=False)
        time.sleep(3)
        cls.hc("server", "stop", check=False)
        for p in os.listdir("/proc"):                   # what the stack left (the agent's shells): by its folder, never by name
            if p.isdigit():
                try:
                    with open("/proc/%s/environ" % p, "rb") as f:
                        if cls.d.encode() in f.read():
                            os.kill(int(p), signal.SIGTERM)
                except OSError:
                    pass
        slug = os.path.join(cls.d, "work").replace("/", "-")    # Claude Code's own records of this session, by its folder
        for left in (os.path.expanduser(os.path.join("~", ".claude", "projects", slug)), "/tmp/claude-%d/%s" % (os.getuid(), slug)):
            shutil.rmtree(left, ignore_errors=True)
        shutil.rmtree(cls.d, ignore_errors=True)

    @classmethod
    def hc(cls, *args, check=True):
        return subprocess.run(["hc"] + list(args), env=cls.env, capture_output=True, text=True, timeout=60, check=check).stdout

    def status(self):
        try:
            return json.loads(self.hc("get", self.tab, "--json")).get("status") or {}
        except (ValueError, subprocess.CalledProcessError):
            return {}

    def turn(self, prompt):
        """Type the prompt, and wait for the turn's end: the status after it."""
        def ready():
            st = self.status()
            if st.get("state") == "blocked" and "trust" in str(st.get("msg")):   # the first start: trust the folder (its second option)
                self.hc("keys", self.tab, "down", "enter")
                return False
            return st.get("state") in ("idle", "done") or (st.get("state") == "working" and st.get("msg"))
        self.assertTrue(wait_for(ready, 90, 2.0), self.status())
        self.hc("send", self.tab, prompt)
        self.assertTrue(wait_for(lambda: self.status().get("state") == "working" and not self.status().get("msg"), 60, 0.3))  # its turn began
        time.sleep(3)                                                # and it says its end only once its hooks have run (Stop)
        return wait_for(lambda: self.status() if self.status().get("state") != "working" or self.status().get("msg") else None, 180)

    def power(self, *args):
        env = dict(self.env, SWARMBOX_POWER_TABS_CMD="%s %s" % (sys.executable, TABS), SWARMBOX_POWER_CPU_BUSY="1000",
                   SWARMBOX_POWER_PTS_DIR=os.path.join(self.d, "run"))
        return subprocess.run([sys.executable, POWER] + list(args), env=env, capture_output=True, text=True, timeout=60).stdout

    def test_1_a_background_command_it_will_be_told_about_is_a_wait(self):
        st = self.turn('Run `sleep 240; echo deploy-ok` with the Bash tool, run_in_background true. Reply "ok" and end your turn.')
        self.assertEqual((st.get("state"), st.get("msg")), ("working", "1 shell still running"))
        self.assertIn("wait   claude in tab %s awaits 1 background task" % self.tab, self.power())

    def test_2_its_hooks_give_its_monitor_and_its_cron(self):
        self.turn('Do exactly this, then reply "ok": (1) Monitor: an until-loop waiting for the file %s/flag (sleep 5), '
                  'timeout 600000; (2) CronCreate, recurring false, for the minute 30 minutes from now (run `date` first), '
                  'prompt "say: cron".' % self.d)
        waits = json.loads(self.power("waits", "--json"))
        kinds = sorted(w["what"].split(" ")[0] for w in waits if w["source"] == "agent")
        self.assertEqual(kinds, ["cron", "monitor"], waits)
        cron = [w for w in waits if w["what"].startswith("cron")][0]
        self.assertAlmostEqual(cron["next"], time.time() + 1800, delta=180)
        with open(os.path.join(self.env["SB_RUN_DIR"], "power", "agents", os.listdir(os.path.join(self.env["SB_RUN_DIR"], "power", "agents"))[0])) as f:
            self.assertNotIn("say: cron", f.read())


if __name__ == "__main__":
    unittest.main()
