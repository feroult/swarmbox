"""The settings files of the box survive damage, races and upgrades (web/herdr/state-file.mjs and its users; swarmbox-preview's registry).

- a damaged file (not JSON, or a newer schema) is never replaced: a write is refused with a sentence that names it, and the file
  stays byte for byte as it was;
- a rewrite keeps the keys it does not know, of the file and of each entry;
- a write that fails leaves no temporary file, and the theme says it was not saved;

Real programs: the modules under node and the scripts under python3, with HOME and XDG_* in a mktemp folder.
Run with: python3 -W error tests/fast/test_state_files.py
"""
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
PREVIEW_CLI = os.path.join(SCRIPTS, "swarmbox-preview.py")


def mod(name):
    return json.dumps("file://" + os.path.join(HERDR, name))


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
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
    def test_previews_registry(self):
        f = os.path.join(self.state, "previews.json")
        self.put(f, b'{"ports": {"3000": ')
        r = self.py(PREVIEW_CLI, "add", "3001")
        self.assertEqual(r.returncode, 1)
        self.assert_refused(f, r.stderr, b'{"ports": {"3000": ')
        self.assertIn("this file is damaged: %s" % f, self.py(PREVIEW_CLI, "ls").stderr)


class UnknownKeysAreKept(Base):
    FUTURE = {"from_the_future": [1, 2]}

    def test_previews_registry(self):
        f = os.path.join(self.state, "previews.json")
        self.put(f, dict(self.FUTURE, domains=["a.example"], ports={"3000": dict(self.FUTURE, name="app"), "x": {"odd": 1}}))
        self.assertEqual(self.py(PREVIEW_CLI, "add", "3001").returncode, 0)
        d = self.doc(f)
        self.assertEqual(d["from_the_future"], [1, 2])
        self.assertEqual(d["ports"]["3000"]["from_the_future"], [1, 2])
        self.assertEqual(sorted(d["ports"]), ["3000", "3001", "x"])


class AtomicWrites(Base):
    def test_a_read_only_folder_fails_the_write_and_leaves_nothing(self):
        if os.geteuid() == 0:
            self.skipTest("root writes in a read-only folder")
        os.makedirs(self.env["SB_RUN_DIR"], exist_ok=True)
        for d in (self.config, self.env["SB_RUN_DIR"]):
            os.chmod(d, 0o500)
            self.addCleanup(os.chmod, d, 0o700)
        r = self.node("""
          import { writeActiveTab } from %s;
          import { writeJsonAtomic } from %s;
          writeActiveTab('w1:t1');
          let said = '';
          try { writeJsonAtomic(%s, {}); } catch (e) { said = e.code; }
          console.log(said);""" % (mod("hc-client.mjs"), mod("state-file.mjs"), json.dumps(os.path.join(self.config, "prompts.json"))))
        self.assertEqual(r.stdout.strip(), "EACCES", "what was not saved says so")
        self.assertEqual(os.listdir(self.config), [])
        self.assertEqual(os.listdir(self.env["SB_RUN_DIR"]), [])

    def test_a_failed_rename_removes_its_temporary_file(self):
        target = os.path.join(self.config, "prompts.json")
        os.makedirs(os.path.join(target, "in-the-way"))
        said = self.node_refusal("import { writeJsonAtomic } from %s;\nwriteJsonAtomic(%s, {}, { fsync: true });"
                                 % (mod("state-file.mjs"), json.dumps(target)))
        self.assertNotEqual(said, "written")
        self.assertEqual(sorted(os.listdir(self.config)), ["prompts.json"])


if __name__ == "__main__":
    unittest.main()
