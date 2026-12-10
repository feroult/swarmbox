"""container/web/herdr/new-folder.mjs through node, on a temp tree: the folder a New folder makes for a new agent (the Studio's
POST /api/dirs and the app's POST /m/v1/agents with new_folder): made with the folders on its way, git init in it when asked,
all or nothing, and a folder already there refused and left alone.

One node process answers every case; each test reads its own part. A `git` that fails is a script first on PATH.
Run: python3 tests/fast/test_new_folder.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

MODULE = os.path.join(ROOT, "container", "web", "herdr", "new-folder.mjs")

SCRIPT = r"""
import fs from 'node:fs';
const { makeNewFolder } = await import(process.env.MODULE);
const home = process.env.TREE_HOME;
const strip = (p) => p.split(home).join('~');
const refusal = async (fn) => { try { await fn(); return null; } catch (e) { return [e.code, e.status, strip(e.message)]; } };
const out = {};

const deep = await makeNewFolder(`${home}/clients/acme/app`, { gitInit: true });
out.deep = [strip(deep.path), fs.statSync(`${home}/clients/acme/app/.git`).isDirectory()];

const plain = await makeNewFolder(`${home}/notes/../scratch/`);
out.plain = [strip(plain.path), fs.existsSync(`${home}/scratch/.git`)];

fs.writeFileSync(`${home}/scratch/keep.txt`, 'mine');
out.there = [await refusal(() => makeNewFolder(`${home}/scratch`, { gitInit: true })), fs.existsSync(`${home}/scratch/.git`),
  fs.readFileSync(`${home}/scratch/keep.txt`, 'utf8')];
out.relative = await refusal(() => makeNewFolder('relative/x'));

// undo() takes away what that call made and nothing above it
const undone = await makeNewFolder(`${home}/clients/beta/web`);
undone.undo();
out.undo = [fs.existsSync(`${home}/clients/beta`), fs.existsSync(`${home}/clients/acme/app`)];

fs.mkdirSync(`${home}/locked`);
fs.chmodSync(`${home}/locked`, 0o500);
out.denied = ((await refusal(() => makeNewFolder(`${home}/locked/x`))) || []).slice(0, 2);
fs.chmodSync(`${home}/locked`, 0o700);

process.env.PATH = `${process.env.FAKE_GIT}:${process.env.PATH}`;
out.gitFails = [await refusal(() => makeNewFolder(`${home}/teams/red/api`, { gitInit: true })), fs.existsSync(`${home}/teams`)];
console.log(JSON.stringify(out));
"""

GIT_THAT_FAILS = "#!/bin/sh\necho 'hint: something' >&2\necho 'fatal: cannot write the repository' >&2\nexit 128\n"


@unittest.skipUnless(shutil.which("node") and shutil.which("git"), "node and git on PATH")
class NewFolder(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        tmp = tempfile.mkdtemp(prefix="swarmbox-test-newfolder.")
        cls.addClassCleanup(shutil.rmtree, tmp, True)
        home = os.path.join(tmp, "home")
        fake = os.path.join(tmp, "fake-bin")
        os.makedirs(home)
        os.makedirs(fake)
        with open(os.path.join(fake, "git"), "w", encoding="utf-8") as f:
            f.write(GIT_THAT_FAILS)
        os.chmod(os.path.join(fake, "git"), 0o755)
        env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": home, "MODULE": MODULE, "TREE_HOME": home, "FAKE_GIT": fake,
               "GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_NOSYSTEM": "1"}
        p = subprocess.run(["node", "--input-type=module", "-e", SCRIPT], env=env, capture_output=True, text=True, timeout=30)
        if p.returncode != 0:
            raise AssertionError(p.stderr)
        cls.got = json.loads(p.stdout.strip().splitlines()[-1])

    def test_a_folder_is_made_with_the_folders_on_its_way_and_git_init_in_it_when_asked(self):
        self.assertEqual(self.got["deep"], ["~/clients/acme/app", True])
        self.assertEqual(self.got["plain"], ["~/scratch", False])

    def test_a_folder_already_there_is_refused_and_left_alone(self):
        self.assertEqual(self.got["there"], [["folder_exists", 409, "already there: ~/scratch"], False, "mine"])
        self.assertEqual(self.got["relative"], ["bad_arg", 400, "an absolute path is required"])

    def test_undo_takes_away_only_what_that_call_made(self):
        self.assertEqual(self.got["undo"], [False, True])

    @unittest.skipIf(hasattr(os, "geteuid") and os.geteuid() == 0, "root writes anywhere")
    def test_a_folder_that_cannot_be_made_says_it_was_refused(self):
        self.assertEqual(self.got["denied"], ["folder_failed", 403])

    def test_a_git_init_that_fails_leaves_no_folder_and_says_git_s_last_line(self):
        self.assertEqual(self.got["gitFails"], [["git_init_failed", 500, "git init failed, so the folder was not kept: fatal: cannot write the repository"],
                                                False])


if __name__ == "__main__":
    unittest.main()
