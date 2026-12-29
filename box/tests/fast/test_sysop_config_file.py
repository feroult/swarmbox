"""What was chosen for the sysop: <state>/sysop/config.json, written by the bots service
(container/bots/goals/settings.mjs) and read by the sysop service at the start of each goal (swarmbox_sysop/config.py file_autonomy). Its autonomy wins over SWARMBOX_SYSOP_AUTONOMY;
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
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import test_sysop_service as tss  # noqa: E402
from helpers import ROOT  # noqa: E402

from swarmbox_sysop import ipc  # noqa: E402

SETTINGS_MJS = "file://" + os.path.join(ROOT, "container", "bots", "goals", "settings.mjs")


def choose(file, **values):
    """what is chosen on a page, written as the bots service writes it"""
    script = ("import { Settings } from %s;\nconst s = new Settings(%s, {});\ns.change(s.read().revision, %s, Date.now());"
              % (json.dumps(SETTINGS_MJS), json.dumps(file), json.dumps(values)))
    r = subprocess.run(["node", "--input-type=module", "-e", script], capture_output=True, text=True, timeout=30)
    if r.returncode != 0:
        raise AssertionError(r.stderr)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class ChosenAutonomy(tss.Base):
    def config_file(self):
        return os.path.join(self.e.paths.state, "config.json")

    def goal_autonomy(self, gid):
        return ipc.read_json(os.path.join(self.e.paths.goal_dir(gid), "context.json"))["autonomy"]

    def test_the_level_chosen_holds_from_the_next_goal(self):
        self.start(autonomy="full-auto")
        first = self.goal("one")
        self.wait_state(first)
        self.assertEqual(self.goal_autonomy(first), "full-auto")
        choose(self.config_file(), autonomy="confirm-all")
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
        choose(self.config_file(), autonomy="confirm-risky")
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


class FileSettings(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp(prefix="swarmbox-test-sysopcfg.")
        self.addCleanup(shutil.rmtree, self.dir, True)
        self.file = os.path.join(self.dir, "config.json")

    def test_valid_keys_are_taken_and_an_invalid_one_is_left_out_with_why(self):
        from swarmbox_sysop import config
        with open(self.file, "w") as f:
            json.dump({"brain": "claude", "model": "sonnet", "countdown": 0, "autoname": False, "autocontext": True,
                       "summaries": "on", "autonomy": "auto", "updated_by": "d_1"}, f)
        self.assertEqual(config.file_settings(self.file), ({"brain": "claude", "model": "sonnet", "countdown": 0, "autoname": False,
                                                            "autocontext": True, "summaries": "on", "autonomy": "auto"}, None))
        with open(self.file, "w") as f:
            json.dump({"brain": "claude -p {mcp_config}", "countdown": 2}, f)
        got, why = config.file_settings(self.file)
        self.assertEqual(got, {"countdown": 2})
        self.assertIn("brain", why)

    def test_with_file_lays_the_choices_over_the_variables(self):
        from swarmbox_sysop import config
        cfg = config.load({"SWARMBOX_SYSOP_AUTONAME": "1", "SWARMBOX_SYSOP_COUNTDOWN": "4"})
        got = config.with_file(cfg, {"autoname": False, "countdown": 0})
        self.assertEqual((got.autoname, got.countdown, got.summaries), (False, 0, "auto"))


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class ChosenSettings(tss.Base):
    def config_file(self):
        return os.path.join(self.e.paths.state, "config.json")

    def test_model_and_countdown_chosen_hold_from_the_next_goal(self):
        self.start(countdown=0)
        choose(self.config_file(), countdown=3, model="opus")
        gid = self.goal("one")
        self.wait_state(gid)
        ctx = ipc.read_json(os.path.join(self.e.paths.goal_dir(gid), "context.json"))
        self.assertEqual(ctx["countdown"], 3)
        self.assertEqual(self.status()["settings"]["model"], "opus")

    def test_a_change_between_goals_reaches_the_features_and_status_json(self):
        self.start()
        seen = []
        self.svc.on_settings = seen.append
        choose(self.config_file(), autoname=False, summaries="off")
        for _ in range(200):
            if seen:
                break
            time.sleep(0.02)
        self.assertEqual([(c.autoname, c.summaries) for c in seen], [(False, "off")])
        settings = self.status()["settings"]
        self.assertEqual((settings["autoname"], settings["summaries"]), (False, "off"))


if __name__ == "__main__":
    unittest.main()
