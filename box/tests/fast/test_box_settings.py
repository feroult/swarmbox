#!/usr/bin/env python3
"""The settings chosen in the box (container/web/herdr/box-settings.mjs, POST /api/box-settings in admin-ops.mjs applyBoxSettings): set from
the Web Studio with no host command, over the host's values, applied at once; the creation settings stay the host's alone.

The real modules under node, in a mktemp HOME with its own XDG_* folders and a fake environment of the host (SWARMBOX_TEST_HOST_ENVIRON
stands for /proc/1/environ); what a change restarts is replaced by recorders. The shell fragment is the real one.
Run: python3 tests/fast/test_box_settings.py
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
import test_bashrc_fragment as tbf  # noqa: E402
from helpers import ROOT, isolated_child_env  # noqa: E402

HERDR = os.path.join(ROOT, "container", "web", "herdr")
TIMEOUT = 60

# applyBoxSettings with a fake hc and hub, and recorders for what a change restarts; prints {out, calls} as JSON
APPLY = """
import { applyBoxSettings } from %(ops)s;
const hc = { listSnapshot: () => [] };
const hub = { broadcast() {}, buildSnapshot() { return {}; } };
const calls = [];
const deps = {
  startVoiceModelJob: async (m) => { calls.push('fetch:' + m); return m === 'medium' ? { id: 'j1', key: 'voice-model' } : null; },
};
const out = [];
for (const settings of %(steps)s) {
  try { out.push(await applyBoxSettings({ settings }, { hc, hub }, deps)); }
  catch (e) { out.push({ refused: e.code, status: e.status, message: e.message }); }
}
console.log(JSON.stringify({ out, calls }));
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class BoxSettings(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-boxsettings.")
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)
        self.host = os.path.join(self.tmp, "host-environ")
        self.host_env({"SWARMBOX_YOLO": "1", "SWARMBOX_VOICE_LANGUAGE": "en", "SWARMBOX_WEB_PORT": "7700"})
        self.env = isolated_child_env(self.tmp, SWARMBOX_TEST_HOST_ENVIRON=self.host)

    def host_env(self, values):
        with open(self.host, "w") as f:
            f.write("".join("%s=%s\0" % kv for kv in values.items()))

    def node(self, script):
        r = subprocess.run(["node", "--input-type=module", "-e", script], capture_output=True, text=True, timeout=TIMEOUT,
                           env=self.env, cwd=HERDR)
        if r.returncode != 0:
            raise AssertionError(r.stderr)
        return json.loads(r.stdout)

    def apply(self, *steps):
        return self.node(APPLY % {"ops": json.dumps("file://" + os.path.join(HERDR, "admin-ops.mjs")), "steps": json.dumps(steps)})

    def settings_file(self, name):
        return os.path.join(self.env["XDG_CONFIG_HOME"], "swarmbox", name)

    def test_a_value_set_in_the_box_wins_over_the_hosts_and_goes_back_to_it(self):
        got = self.apply({"voice.language": "pt"}, {"voice.language": None})
        field = lambda i: got["out"][i]["config"]["voice"]["settings"]["voice.language"]
        self.assertEqual((field(0)["value"], field(0)["box"]), ("pt", True))
        self.assertEqual((field(1)["value"], field(1)["box"]), ("en", False))

    def test_the_vocabulary_is_one_setting_an_emptied_field_stays_empty_and_restarts_the_voice(self):
        # the host created the box with a vocabulary (the Studio inherits it); Settings empties the field
        self.host_env({"SWARMBOX_VOICE_STT_VOCABULARY": "kubectl, Podman"})
        self.env["SWARMBOX_VOICE_STT_VOCABULARY"] = "kubectl, Podman"
        got = self.apply({"voice.stt.vocabulary": ""}, {"voice.stt.vocabulary": ""}, {"voice.stt.vocabulary": "herdr"},
                         {"voice.stt.vocabulary": None})
        field = lambda i: got["out"][i]["config"]["voice"]["settings"]["voice.stt.vocabulary"]
        self.assertEqual(field(0)["value"], "", "empty is the setting: the host's words do not come back")
        self.assertEqual([o["restart_web"] for o in got["out"]], [True, False, True, True],
                         "the voice starts again when what it reads changes (the host's words to none), not for the same value")
        self.assertEqual(field(2)["value"], "herdr")
        self.assertEqual(field(3)["value"], "kubectl, Podman", "only null (never sent by Settings for this field) forgets it")

    def test_the_creation_settings_are_refused_and_nothing_is_written(self):
        got = self.apply({"WEB_PORT": "1234"}, {"HOST_ACCESS": "1"}, {"HOSTNAME": "x"}, {"WEB": "0"}, {"YOLO": "0", "WEB": "0"})
        self.assertEqual([o.get("refused") for o in got["out"]], ["bad_box_settings"] * 5)
        self.assertFalse(os.path.exists(self.settings_file("box-settings.json")), "a refused change writes nothing")

    def test_a_value_the_host_would_refuse_is_refused(self):
        got = self.apply({"YOLO": "2"}, {"voice.stt.model": "small.en"}, {"BROWSER_URL": "a b"})
        self.assertEqual([o.get("status") for o in got["out"]], [400] * 3)

    def test_each_change_restarts_only_what_reads_it(self):
        got = self.apply({"YOLO": "0"}, {"voice.language": "pt"}, {"voice.stt.model": "medium"},
                         {"voice.stt.model": "small"})
        self.assertEqual(got["calls"], ["fetch:medium", "fetch:small"])
        self.assertEqual([o["restart_web"] for o in got["out"]], [False, True, False, True],
                         "the Web Studio restarts for voice.*, after the download when the model is missing")
        self.assertEqual(got["out"][2]["jobs"], [{"id": "j1", "key": "voice-model"}])

    def test_the_shells_get_the_values_from_the_env_file(self):
        self.apply({"YOLO": "0", "BROWSER_URL": "9222", "voice.stt.vocabulary": "it's SwarmBox, Sysop"})
        base = tbf.Base()
        base.setUp()
        self.addCleanup(base.doCleanups)
        os.makedirs(os.path.join(base.cfg, "swarmbox"), exist_ok=True)
        shutil.copy(self.settings_file("box-settings.env"), os.path.join(base.cfg, "swarmbox", "box-settings.env"))
        r = base.interactive('echo "Y=$SWARMBOX_YOLO B=$SWARMBOX_BROWSER_URL V=$SWARMBOX_VOICE_STT_VOCABULARY"')
        self.assertIn("Y=0 B=http://host.containers.internal:9222 V=it's SwarmBox, Sysop", r.stdout)


if __name__ == "__main__":
    unittest.main()
