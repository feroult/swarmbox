"""The settings files of the box survive damage, races and upgrades (web/herdr/state-file.mjs and its users; swarmbox-pins,
swarmbox-worktree's pins and prefs, swarmbox-preview's registry; the sysop audit log written by the Web Studio).

- a damaged file (not JSON, or a newer schema) is never replaced: a write is refused with a sentence that names it, and the file
  stays byte for byte as it was;
- a rewrite keeps the keys it does not know, of the file and of each entry;
- pins.json has one lock (pins.json.lock, an flock) for its three writers;
- a write that fails leaves no temporary file, and the theme says it was not saved;
- the Studio's audit lines rotate as the sysop's own (audit.py).

Real programs: the modules under node and the scripts under python3, with HOME and XDG_* in a mktemp folder.
Run with: python3 -W error tests/fast/test_state_files.py
"""
import importlib.util
import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import textwrap
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT, isolated_child_env  # noqa: E402

HERDR = os.path.join(ROOT, "container", "web", "herdr")
SCRIPTS = os.path.join(ROOT, "container", "scripts")
PINS_CLI = os.path.join(SCRIPTS, "swarmbox-pins.py")
WORKTREE_CLI = os.path.join(SCRIPTS, "swarmbox-worktree.py")
PREVIEW_CLI = os.path.join(SCRIPTS, "swarmbox-preview.py")
DAMAGED = b'{"pins": [ {"id": "p_1"'          # a write cut short


def mod(name):
    return json.dumps("file://" + os.path.join(HERDR, name))


def load_script(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


@unittest.skipUnless(shutil.which("node") and shutil.which("flock"), "node and flock needed")
class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-state.")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.env = isolated_child_env(self.tmp, SWARMBOX_TEST_WEB_PORT="7681")
        self.config = os.path.join(self.env["XDG_CONFIG_HOME"], "swarmbox")
        self.state = os.path.join(self.env["XDG_STATE_HOME"], "swarmbox")
        os.makedirs(self.config, mode=0o700)

    def node(self, body, check=True):
        r = subprocess.run(["node", "--input-type=module", "-e", textwrap.dedent(body)], capture_output=True, text=True,
                           env=self.env, timeout=60)
        if check:
            self.assertEqual(r.returncode, 0, r.stderr)
        return r

    def node_refusal(self, body):
        """what a writer threw (its message), run as `body`: its import lines, then the calls"""
        lines = textwrap.dedent(body).strip().splitlines()
        imports = [x for x in lines if x.startswith("import ")]
        calls = [x for x in lines if not x.startswith("import ")]
        r = self.node("%s\ntry {\n%s\n  console.log('written');\n} catch (e) { console.log(e.message); }\n"
                      % ("\n".join(imports), "\n".join(calls)))
        return r.stdout.strip()

    def py(self, script, *args):
        return subprocess.run([sys.executable, script] + list(args), capture_output=True, text=True, env=self.env, timeout=60)

    def put(self, path, data):
        os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
        with open(path, "wb") as f:
            f.write(data if isinstance(data, bytes) else (json.dumps(data) + "\n").encode())

    def raw(self, path):
        with open(path, "rb") as f:
            return f.read()

    def doc(self, path):
        with open(path) as f:
            return json.load(f)

    def assert_refused(self, path, said, before):
        self.assertIn("this file is damaged: %s" % path, said)
        self.assertEqual(self.raw(path), before, "the file stays as it was")
        self.assertEqual([n for n in os.listdir(os.path.dirname(path)) if ".tmp" in n], [], "no temporary file is left")


class DamagedFilesAreNeverReplaced(Base):
    def test_devices_json(self):
        mobile = os.path.join(self.state, "mobile")
        f = os.path.join(mobile, "devices.json")
        self.put(f, b'{"schema": 1, "devices": [{"device_id": "d_1"')
        said = self.node_refusal("""
          import { createMobileStore } from %s;
          const s = createMobileStore({ dir: %s });
          s.addDevice({ name: 'p', platform: 'ios', publicKey: 'k', scopes: [] });""" % (mod("mobile-store.mjs"), json.dumps(mobile)))
        self.assert_refused(f, said, self.raw(f))

    def test_pins_json_for_its_three_writers_and_a_newer_schema(self):
        f = os.path.join(self.config, "pins.json")
        self.put(f, DAMAGED)
        said = self.node_refusal("import { writePins } from %s;\nwritePins([{ id: 'p_2', cwd: '/' }]);" % mod("pins-store.mjs"))
        self.assert_refused(f, said, DAMAGED)
        r = self.py(PINS_CLI, "add", "--cwd", self.tmp)
        self.assertEqual(json.loads(r.stdout)["err"], "state_damaged")
        self.assert_refused(f, json.loads(r.stdout)["msg"], DAMAGED)
        listed = self.py(PINS_CLI, "list")
        self.assertIn("this file is damaged: %s" % f, listed.stdout, "reading says so instead of listing no pins")
        wt = load_script(WORKTREE_CLI, "swarmbox_worktree_damaged")
        wt._purge_pins_for_worktree(self.tmp, env=self.env)
        self.assertEqual(self.raw(f), DAMAGED)

        newer = (json.dumps({"schema": 2, "pins": [{"id": "p_1", "cwd": "/"}]}) + "\n").encode()
        self.put(f, newer)
        said = self.node_refusal("import { writePins } from %s;\nwritePins([]);" % mod("pins-store.mjs"))
        self.assertIn("written by a newer version of SwarmBox: %s" % f, said)
        self.assertEqual(self.raw(f), newer)

    def test_language_json(self):
        f = os.path.join(self.config, "language.json")
        self.put(f, b'{"ui": "pt-BR",')
        said = self.node_refusal("import { writeLanguagePrefs } from %s;\nwriteLanguagePrefs({ ui: 'en-US' });" % mod("agent-language.mjs"))
        self.assert_refused(f, said, self.raw(f))

    def test_session_and_worktree_prefs(self):
        for name, call in (("session-prefs.json", "writeSessionPrefs({ boot_mode: 'parked' })"),
                           ("worktree-prefs.json", "writeWorktreePrefs({ mode: 'auto' })")):
            with self.subTest(name):
                f = os.path.join(self.config, name)
                self.put(f, b"[not json")
                said = self.node_refusal("import { %s } from %s;\n%s;" % (call.split("(")[0], mod("pins-store.mjs"), call))
                self.assert_refused(f, said, b"[not json")
        f = os.path.join(self.config, "worktree-prefs.json")
        r = self.py(WORKTREE_CLI, "prefs", "set", "--mode", "off")
        self.assertNotEqual(r.returncode, 0)
        self.assert_refused(f, r.stdout + r.stderr, b"[not json")
        self.assertEqual(json.loads(self.py(WORKTREE_CLI, "prefs").stdout).get("damaged"), f, "reading names the damaged file")

    def test_previews_registry(self):
        f = os.path.join(self.state, "previews.json")
        self.put(f, b'{"ports": {"3000": ')
        r = self.py(PREVIEW_CLI, "add", "3001")
        self.assertEqual(r.returncode, 1)
        self.assert_refused(f, r.stderr, b'{"ports": {"3000": ')
        self.assertIn("this file is damaged: %s" % f, self.py(PREVIEW_CLI, "ls").stderr)


class UnknownKeysAreKept(Base):
    FUTURE = {"from_the_future": [1, 2]}

    def test_devices_json(self):
        mobile = os.path.join(self.state, "mobile")
        f = os.path.join(mobile, "devices.json")
        self.put(f, dict(self.FUTURE, schema=1, devices=[dict(self.FUTURE, device_id="d_1", name="old")]))
        self.node("""
          import { createMobileStore } from %s;
          const s = createMobileStore({ dir: %s });
          s.touch('d_1');
          s.addDevice({ name: 'p', platform: 'ios', publicKey: 'k', scopes: [] });""" % (mod("mobile-store.mjs"), json.dumps(mobile)))
        d = self.doc(f)
        self.assertEqual(d["from_the_future"], [1, 2])
        self.assertEqual(d["devices"][0]["from_the_future"], [1, 2])
        self.assertTrue(d["devices"][0]["last_seen"])
        self.assertEqual(len(d["devices"]), 2)

    def test_pins_json_through_each_writer(self):
        f = os.path.join(self.config, "pins.json")
        gone = os.path.join(self.tmp, "wt-gone")
        self.put(f, dict(self.FUTURE, schema=1, pins=[dict(self.FUTURE, id="p_1", cwd=self.tmp, agent="shell"),
                                                      {"id": "p_wt", "cwd": gone}, "not a pin"]))
        self.node("import { writeSessionPrefs } from %s;\nwriteSessionPrefs({ boot_mode: 'autostart' });" % mod("pins-store.mjs"))
        self.assertEqual(self.py(PINS_CLI, "update", "p_1", "--title", "kept").returncode, 0)
        load_script(WORKTREE_CLI, "swarmbox_worktree_keys")._purge_pins_for_worktree(gone, env=self.env)
        d = self.doc(f)
        self.assertEqual(d["from_the_future"], [1, 2])
        self.assertEqual([p["id"] if isinstance(p, dict) else p for p in d["pins"]], ["p_1", "not a pin"])
        self.assertEqual((d["pins"][0]["from_the_future"], d["pins"][0]["title"], d["pins"][0]["autostart"]), ([1, 2], "kept", True))

    def test_language_and_prefs(self):
        for name in ("language.json", "session-prefs.json", "worktree-prefs.json"):
            self.put(os.path.join(self.config, name), self.FUTURE)
        self.node("""
          import { writeLanguagePrefs } from %s;
          import { writeSessionPrefs, writeWorktreePrefs } from %s;
          writeLanguagePrefs({ ui: 'pt-BR' });
          writeSessionPrefs({ boot_mode: 'parked' });
          writeWorktreePrefs({ mode: 'off' });""" % (mod("agent-language.mjs"), mod("pins-store.mjs")))
        self.assertEqual(self.py(WORKTREE_CLI, "prefs", "set", "--copy-env", "0").returncode, 0)
        for name, key, want in (("language.json", "ui", "pt-BR"), ("session-prefs.json", "boot_mode", "parked"),
                                ("worktree-prefs.json", "mode", "off")):
            d = self.doc(os.path.join(self.config, name))
            self.assertEqual((d["from_the_future"], d[key]), ([1, 2], want), name)
        self.assertIs(self.doc(os.path.join(self.config, "worktree-prefs.json"))["copy_env"], False)

    def test_previews_registry(self):
        f = os.path.join(self.state, "previews.json")
        self.put(f, dict(self.FUTURE, domains=["a.example"], ports={"3000": dict(self.FUTURE, name="app"), "x": {"odd": 1}}))
        self.assertEqual(self.py(PREVIEW_CLI, "add", "3001").returncode, 0)
        d = self.doc(f)
        self.assertEqual(d["from_the_future"], [1, 2])
        self.assertEqual(d["ports"]["3000"]["from_the_future"], [1, 2])
        self.assertEqual(sorted(d["ports"]), ["3000", "3001", "x"])


class OneLockForPins(Base):
    def test_three_writers_in_parallel_keep_every_pin(self):
        n = 200
        f = os.path.join(self.config, "pins.json")
        doomed = [os.path.join(self.tmp, "wt-%d" % i) for i in range(n)]
        self.put(f, {"schema": 1, "pins": [{"id": "p_wt%d" % i, "cwd": d} for i, d in enumerate(doomed)]})
        node = subprocess.Popen(["node", "--input-type=module", "-e",
                                 "import { updatePins } from %s;\n"
                                 "for (let i = 0; i < %d; i++) updatePins((pins) => { pins.push({ id: `p_node${i}`, cwd: '/' }); });"
                                 % (mod("pins-store.mjs"), n)], env=self.env, stderr=subprocess.PIPE, text=True)
        pins_py = subprocess.Popen([sys.executable, "-c",
                                    "import importlib.util, sys\n"
                                    "s = importlib.util.spec_from_file_location('p', sys.argv[1]); m = importlib.util.module_from_spec(s)\n"
                                    "s.loader.exec_module(m)\n"
                                    "for i in range(%d): m.add_pin('/', pin_id='p_py%%d' %% i)\n" % n, PINS_CLI],
                                   env=self.env, stderr=subprocess.PIPE, text=True)
        wt_py = subprocess.Popen([sys.executable, "-c",
                                  "import importlib.util, sys\n"
                                  "s = importlib.util.spec_from_file_location('w', sys.argv[1]); m = importlib.util.module_from_spec(s)\n"
                                  "s.loader.exec_module(m)\n"
                                  "for d in sys.argv[2:]: m._purge_pins_for_worktree(d)\n", WORKTREE_CLI] + doomed,
                                 env=self.env, stderr=subprocess.PIPE, text=True)
        for p in (node, pins_py, wt_py):
            _, err = p.communicate(timeout=300)
            self.assertEqual(p.returncode, 0, err)
        ids = [p["id"] for p in self.doc(f)["pins"]]
        self.assertEqual(sorted(ids), sorted(["p_node%d" % i for i in range(n)] + ["p_py%d" % i for i in range(n)]))


class AtomicWrites(Base):
    def test_a_read_only_folder_fails_the_write_and_leaves_nothing(self):
        if os.geteuid() == 0:
            self.skipTest("root writes in a read-only folder")
        os.makedirs(self.env["SB_RUN_DIR"], exist_ok=True)
        for d in (self.config, self.env["SB_RUN_DIR"]):
            os.chmod(d, 0o500)
            self.addCleanup(os.chmod, d, 0o700)
        r = self.node("""
          import { saveTheme } from %s;
          import { writeActiveTab } from %s;
          writeActiveTab('w1:t1');
          console.log(JSON.stringify(saveTheme('nord')));""" % (mod("themes.mjs"), mod("hc-client.mjs")))
        self.assertEqual(r.stdout.strip(), "false", "the theme was not saved and says so")
        self.assertEqual(os.listdir(self.config), [])
        self.assertEqual(os.listdir(self.env["SB_RUN_DIR"]), [])

    def test_a_failed_rename_removes_its_temporary_file(self):
        target = os.path.join(self.config, "pins.json")
        os.makedirs(os.path.join(target, "in-the-way"))
        said = self.node_refusal("import { writeJsonAtomic } from %s;\nwriteJsonAtomic(%s, {}, { fsync: true });"
                                 % (mod("state-file.mjs"), json.dumps(target)))
        self.assertNotEqual(said, "written")
        self.assertEqual(sorted(os.listdir(self.config)), ["pins.json"])


class StudioAuditLines(Base):
    def test_they_rotate_under_the_lock_and_keep_three_old_files(self):
        sysop = os.path.join(self.state, "sysop")
        f = os.path.join(sysop, "events.jsonl")
        self.node("""
          import { requireAudit } from %s;
          for (let i = 0; i < 8; i++) requireAudit('mobile.test', { i }, { file: %s, maxFile: 10 });""" % (mod("sysop-store.mjs"), json.dumps(f)))
        self.assertEqual(sorted(os.listdir(sysop)), ["events.jsonl", "events.jsonl.1", "events.jsonl.2", "events.jsonl.3", "events.jsonl.lock"])
        with open(f) as fh:
            self.assertEqual([json.loads(x)["i"] for x in fh], [7])
        with open(f + ".1") as fh:
            self.assertEqual([json.loads(x)["i"] for x in fh], [6])
        self.assertEqual(stat.S_IMODE(os.stat(f).st_mode), 0o600)


if __name__ == "__main__":
    unittest.main()
