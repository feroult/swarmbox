"""Fast tests for container/scripts/swarmbox-worktree.py using real temporary Git repositories.

Covers: inspect (main repo, managed worktree, external worktree, non-git dir), create (HEAD start,
root .env copy with 0600 mode, skipping .env.example and oversized files, .swarmbox-worktree manifest,
uncommitted source detection), status (ahead/behind, in-memory git merge-tree clean & conflict detection),
merge (fast-forward, squash, --clean, refusing dirty worktree / dirty base / wrong branch / conflict),
remove (refusing dirty/unmerged without --force, --force cleanup), cleanup (merged/idle worktrees and merged sb/* branches,
what holds one, dry run by default), and prefs persistence.

Run: python3 tests/fast/test_worktree.py
"""
import importlib.util
import io
import json
import os
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import time
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT, REPO  # noqa: E402

WT_SCRIPT = os.path.join(ROOT, "container", "scripts", "swarmbox-worktree.py")
_spec = importlib.util.spec_from_file_location("swarmbox_worktree_mod", WT_SCRIPT)
wt = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(wt)


# no `git maintenance run --auto --detach` after every commit, merge and fetch (a process each, left running)
NO_MAINTENANCE = {"GIT_CONFIG_COUNT": "2", "GIT_CONFIG_KEY_0": "maintenance.auto", "GIT_CONFIG_VALUE_0": "false",
                  "GIT_CONFIG_KEY_1": "gc.auto", "GIT_CONFIG_VALUE_1": "0"}


def git(cwd, *args):
    r = subprocess.run(
        ["git", *args],
        cwd=cwd,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        check=True,
        env={
            **os.environ,
            "GIT_AUTHOR_NAME": "Test",
            "GIT_AUTHOR_EMAIL": "test@example.com",
            "GIT_COMMITTER_NAME": "Test",
            "GIT_COMMITTER_EMAIL": "test@example.com",
            "GIT_CONFIG_GLOBAL": "/dev/null",
            "GIT_CONFIG_SYSTEM": "/dev/null",
            **NO_MAINTENANCE,
        },
    )
    return r.stdout.strip()


def run_wt(args, env, input="", check=False):
    """The command line of the module (main) in this process, with `env` as the whole environment: a python start spared per call.
    The real program runs as a process in prefs get, the cancelled guard (exit 130) and repo-status."""
    out, err = io.StringIO(), io.StringIO()
    with mock.patch.dict(os.environ, env, clear=True), mock.patch.object(sys, "stdin", io.StringIO(input)), \
            mock.patch.object(sys, "stdout", out), mock.patch.object(sys, "stderr", err):
        try:
            rc = wt.main(list(args))
        except SystemExit as e:
            rc = e.code if isinstance(e.code, int) else 1
    r = subprocess.CompletedProcess(args, rc, out.getvalue(), err.getvalue())
    if check:
        r.check_returncode()
    return r


class WorktreeCase(unittest.TestCase):
    """A real repository (made once per class and copied for each test) under a mktemp HOME. The tests are in several classes so that
    the runner can run them side by side."""

    @classmethod
    def setUpClass(cls):
        env_patch = mock.patch.dict(os.environ, NO_MAINTENANCE)    # the module's own git calls inherit this process's environment
        env_patch.start()
        cls.addClassCleanup(env_patch.stop)
        cls._tpl_tmp = tempfile.mkdtemp(prefix="swarmbox-test-wt-tpl.")
        cls.addClassCleanup(shutil.rmtree, cls._tpl_tmp, True)
        cls._tpl_repo = os.path.join(cls._tpl_tmp, "shop-api")
        os.makedirs(cls._tpl_repo, exist_ok=True)
        git(cls._tpl_repo, "init", "-q", "--template=", "-b", "main")     # no sample hooks: fewer files for every copy
        git(cls._tpl_repo, "config", "user.name", "Test")
        git(cls._tpl_repo, "config", "user.email", "test@example.com")
        with open(os.path.join(cls._tpl_repo, "app.py"), "w", encoding="utf-8") as f:
            f.write("def greet():\n    return 'hello'\n")
        git(cls._tpl_repo, "add", "app.py")
        git(cls._tpl_repo, "commit", "-q", "-m", "initial")

    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-wt.")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.home = os.path.join(self.tmp, "home")
        self.repo = os.path.join(self.home, "shop-api")
        shutil.copytree(self._tpl_repo, self.repo)
        self.env = {
            "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
            "HOME": self.home,
            "XDG_CONFIG_HOME": os.path.join(self.home, ".config"),
            "XDG_DATA_HOME": os.path.join(self.home, ".local", "share"),
            "GIT_AUTHOR_NAME": "Test",
            "GIT_AUTHOR_EMAIL": "test@example.com",
            "GIT_COMMITTER_NAME": "Test",
            "GIT_COMMITTER_EMAIL": "test@example.com",
            "GIT_CONFIG_GLOBAL": "/dev/null",
            "GIT_CONFIG_SYSTEM": "/dev/null",
            # hermetic: never the box's own swarmbox-stack (a test that needs one gives a fake)
            "SWARMBOX_WORKTREE_STACK_BIN": os.path.join(self.tmp, "no-stack"),
            "SWARMBOX_WORKTREE_USAGE_BIN": os.path.join(self.tmp, "no-usage"),
            **NO_MAINTENANCE,
        }


class InspectAndCreate(WorktreeCase):
    """Inspect and create (the .env files and the manifest)."""

    def test_inspect_non_git_and_main_repo(self):
        plain = os.path.join(self.tmp, "plain")
        os.makedirs(plain)
        self.assertFalse(wt.inspect_dir(plain, env=self.env)["is_git"])
        info = wt.inspect_dir(self.repo, env=self.env)
        self.assertTrue(info["is_git"])
        self.assertFalse(info["is_worktree"])
        self.assertEqual(info["repo_name"], "shop-api")
        self.assertEqual(info["branch"], "main")
        self.assertFalse(info["dirty"])

    def commit_part(self, files):
        for rel, text in files.items():
            os.makedirs(os.path.dirname(os.path.join(self.repo, rel)), exist_ok=True)
            with open(os.path.join(self.repo, rel), "w", encoding="utf-8") as f:
                f.write(text)
        git(self.repo, "add", "-A")
        git(self.repo, "commit", "-q", "-m", "part")

    def test_a_worktree_made_from_a_part_starts_in_the_same_part(self):
        self.commit_part({"mobile/pubspec.yaml": "name: app\n"})
        os.makedirs(os.path.join(self.repo, "scratch"))        # untracked: not in the new worktree
        res = wt.create_worktree(os.path.join(self.repo, "mobile"), env=self.env)
        self.assertEqual(res["start_path"], os.path.join(res["path"], "mobile"))
        res2 = wt.create_worktree(self.repo, env=self.env)
        self.assertEqual(res2["start_path"], res2["path"], "made from the root: its root")
        res3 = wt.create_worktree(os.path.join(self.repo, "scratch"), env=self.env)
        self.assertEqual(res3["start_path"], res3["path"], "a folder the worktree does not have: its root")

    def test_a_worktree_with_an_envrc_asks_the_stack_to_adopt_its_projects(self):
        log = os.path.join(self.tmp, "stack.log")
        fake = os.path.join(self.tmp, "fake-stack")
        with open(fake, "w", encoding="utf-8") as f:
            f.write('#!/bin/sh\necho "$*" >> "%s"\necho \'{"projects": [{"project": "mobile", "trusted": true}]}\'\n' % log)
        os.chmod(fake, 0o755)
        env = dict(self.env, SWARMBOX_WORKTREE_STACK_BIN=fake)
        res = wt.create_worktree(self.repo, env=env)
        self.assertEqual(res["stacks"], [])
        self.assertFalse(os.path.exists(log), "no .envrc: the stack is not asked")
        self.commit_part({"mobile/.envrc": "use devenv\n", "mobile/devenv.nix": "{ }\n"})
        res = wt.create_worktree(self.repo, env=env)
        self.assertEqual(res["stacks"], [{"project": "mobile", "trusted": True}])
        with open(log) as f:
            self.assertEqual(f.read().split(), ["adopt", os.path.realpath(self.repo), res["path"]])

    def test_a_failing_stack_never_fails_the_worktree(self):
        self.commit_part({"mobile/.envrc": "use devenv\n"})
        env = dict(self.env, SWARMBOX_WORKTREE_STACK_BIN="/bin/false")
        res = wt.create_worktree(self.repo, env=env)
        self.assertTrue(res["ok"])
        self.assertEqual(res["stacks"], [])

    def test_create_copies_root_env_and_manifest_skips_examples_and_large_files(self):
        with open(os.path.join(self.repo, ".env"), "w", encoding="utf-8") as f:
            f.write("SECRET=123\n")
        with open(os.path.join(self.repo, ".env.local"), "w", encoding="utf-8") as f:
            f.write("PORT=3000\n")
        with open(os.path.join(self.repo, ".env.example"), "w", encoding="utf-8") as f:
            f.write("SECRET=\n")
        with open(os.path.join(self.repo, ".env.huge"), "wb") as f:
            f.write(b"x" * (wt.MAX_ENV_BYTES + 10))
        os.makedirs(os.path.join(self.repo, "cfg"), exist_ok=True)
        with open(os.path.join(self.repo, "cfg", "local.json"), "w", encoding="utf-8") as f:
            f.write('{"dev": true}\n')
        with open(os.path.join(self.repo, ".swarmbox-worktree"), "w", encoding="utf-8") as f:
            f.write("# extra local files\ncfg/local.json\n../escape.txt\n")

        res = wt.create_worktree(self.repo, env=self.env)
        self.assertTrue(res["ok"])
        self.assertTrue(res["branch"].startswith("sb/wt-"))
        self.assertEqual(res["base"], "main")
        self.assertTrue(res["uncommitted_in_source"])
        self.assertIn(".env", res["copied_files"])
        self.assertIn(".env.local", res["copied_files"])
        self.assertIn("cfg/local.json", res["copied_files"])
        self.assertNotIn(".env.example", res["copied_files"])
        self.assertNotIn(".env.huge", res["copied_files"])

        env_dst = os.path.join(res["path"], ".env")
        self.assertEqual(stat.S_IMODE(os.stat(env_dst).st_mode), 0o600)
        # Stored under $XDG_DATA_HOME/swarmbox/worktrees/shop-api/
        self.assertIn(os.path.join(".local", "share", "swarmbox", "worktrees", "shop-api"), res["path"])

        info = wt.inspect_dir(res["path"], env=self.env)
        self.assertTrue(info["is_worktree"])
        self.assertTrue(info["managed"])
        self.assertEqual(info["repo_root"], os.path.realpath(self.repo))


class MergeAndRemove(WorktreeCase):
    """Merge, the in-memory conflict check, remove, and an external worktree with the prefs."""

    def test_clean_merge_and_remove_workflow(self):
        created = wt.create_worktree(self.repo, env=self.env)
        wt_path = created["path"]

        st0 = wt.status_worktree(wt_path, env=self.env)
        self.assertTrue(st0["empty"])
        self.assertEqual(st0["ahead"], 0)

        # Make a commit inside the worktree
        with open(os.path.join(wt_path, "feature.py"), "w", encoding="utf-8") as f:
            f.write("VALUE = 42\n")
        # Dirty worktree refuses merge and refuses non-force remove
        with self.assertRaises(wt.WorktreeError) as ctx:
            wt.merge_worktree(wt_path, env=self.env)
        self.assertEqual(ctx.exception.code, "dirty_worktree")
        with self.assertRaises(wt.WorktreeError) as ctx:
            wt.remove_worktree(wt_path, force=False, env=self.env)
        self.assertEqual(ctx.exception.code, "dirty_worktree")

        git(wt_path, "add", "feature.py")
        git(wt_path, "commit", "-m", "add feature")

        st1 = wt.status_worktree(wt_path, env=self.env)
        self.assertFalse(st1["dirty"])
        self.assertFalse(st1["empty"])
        self.assertEqual(st1["ahead"], 1)
        self.assertTrue(st1["can_merge"])
        self.assertEqual(st1["conflict_files"], [])

        # Unmerged commits refuse non-force remove
        with self.assertRaises(wt.WorktreeError) as ctx:
            wt.remove_worktree(wt_path, force=False, env=self.env)
        self.assertEqual(ctx.exception.code, "unmerged_commits")

        # A tracked change on main blocks local merge safely
        app = os.path.join(self.repo, "app.py")
        with open(app, encoding="utf-8") as f:
            app_text = f.read()
        with open(app, "a", encoding="utf-8") as f:
            f.write("# dirty main\n")
        with self.assertRaises(wt.WorktreeError) as ctx:
            wt.merge_worktree(wt_path, env=self.env)
        self.assertEqual(ctx.exception.code, "dirty_base")
        with open(app, "w", encoding="utf-8") as f:
            f.write(app_text)

        # Seed a pin for this worktree and an unrelated pin to verify merge --clean purges only the removed worktree's pin
        pins_file = os.path.join(wt.config_dir(self.env), "pins.json")
        os.makedirs(os.path.dirname(pins_file), exist_ok=True)
        with open(pins_file, "w", encoding="utf-8") as f:
            json.dump({"schema": 1, "pins": [
                {"id": "p-wt", "cwd": wt_path, "auto": True, "worktree": {"path": wt_path, "branch": created["branch"]}},
                {"id": "p-main", "cwd": self.repo, "auto": False},
            ]}, f)

        # Clean merge with --clean removes worktree, branch, and its pin
        m = wt.merge_worktree(wt_path, clean=True, env=self.env)
        self.assertTrue(m["ok"])
        self.assertEqual(m["strategy"], "fast-forward")
        self.assertTrue(m["cleaned"])
        self.assertFalse(os.path.exists(wt_path))
        self.assertTrue(os.path.isfile(os.path.join(self.repo, "feature.py")))
        self.assertEqual(wt.list_worktrees(env=self.env), [])
        with open(pins_file, encoding="utf-8") as f:
            remaining_pins = json.load(f)["pins"]
        self.assertEqual([p["id"] for p in remaining_pins], ["p-main"])

    def test_in_memory_conflict_detection_leaves_main_repo_clean(self):
        created = wt.create_worktree(self.repo, env=self.env)
        wt_path = created["path"]

        # Modify same line on main and in worktree
        with open(os.path.join(self.repo, "app.py"), "w", encoding="utf-8") as f:
            f.write("def greet():\n    return 'main-change'\n")
        git(self.repo, "add", "app.py")
        git(self.repo, "commit", "-m", "main edit")

        with open(os.path.join(wt_path, "app.py"), "w", encoding="utf-8") as f:
            f.write("def greet():\n    return 'wt-change'\n")
        git(wt_path, "add", "app.py")
        git(wt_path, "commit", "-m", "wt edit")

        st = wt.status_worktree(wt_path, env=self.env)
        self.assertFalse(st["can_merge"])
        self.assertIn("app.py", st["conflict_files"])
        # Main repo must remain completely clean (merge-tree runs in memory)
        self.assertFalse(st["main_dirty"])

        with self.assertRaises(wt.WorktreeError) as ctx:
            wt.merge_worktree(wt_path, env=self.env)
        self.assertEqual(ctx.exception.code, "merge_conflict")
        self.assertIn("app.py", ctx.exception.extra.get("conflict_files", []))

        # Force remove cleans up conflicted worktree
        rem = wt.remove_worktree(wt_path, force=True, env=self.env)
        self.assertTrue(rem["ok"])
        self.assertTrue(rem["branch_deleted"])

    def test_detects_external_worktree_passively_and_prefs_roundtrip(self):
        ext_path = os.path.join(self.tmp, "manual-wt")
        git(self.repo, "worktree", "add", "-b", "ext-branch", ext_path, "HEAD")
        info = wt.inspect_dir(ext_path, env=self.env)
        self.assertTrue(info["is_worktree"])
        self.assertFalse(info["managed"])
        self.assertEqual(info["branch"], "ext-branch")

        self.assertEqual(wt.read_prefs(env=self.env), {"mode": "ask", "copy_env": True})
        updated = wt.write_prefs(mode="auto", copy_env=False, env=self.env)
        self.assertEqual(updated, {"mode": "auto", "copy_env": False})
        self.assertEqual(wt.read_prefs(env=self.env), {"mode": "auto", "copy_env": False})

        # CLI smoke check
        p = subprocess.run([sys.executable, WT_SCRIPT, "prefs", "get"], env=self.env, capture_output=True, text=True, check=True)
        self.assertEqual(json.loads(p.stdout), {"mode": "auto", "copy_env": False})


class ScanAndOrphans(WorktreeCase):
    """The folders under the worktree root (scan): a worktree that lost its record gets it back, so the Studio lists it again; a
    folder git does not know as a worktree is an orphan, and only an orphan can be deleted with remove-orphan."""

    def _age(self, path):
        old = os.stat(path).st_mtime - 2 * wt.SCAN_MIN_AGE
        os.utime(path, (old, old))

    def test_a_worktree_that_lost_its_record_is_listed_again(self):
        made = wt.create_worktree(self.repo, env=self.env)
        self._age(made["path"])
        meta_file = os.path.join(wt.worktree_root(self.env), ".meta", made["id"] + ".json")
        os.unlink(meta_file)

        listed = wt.list_worktrees(env=self.env)
        self.assertEqual([w["path"] for w in listed], [made["path"]])
        with open(meta_file, encoding="utf-8") as f:
            rec = json.load(f)
        self.assertEqual((rec["id"], rec["branch"], rec["base"], rec["adopted"]), (made["id"], made["branch"], "main", True))
        self.assertEqual(wt.scan_worktrees(env=self.env)["adopted"], [], "adopted once")

    def test_a_folder_made_less_than_a_minute_ago_is_left_alone(self):
        made = wt.create_worktree(self.repo, env=self.env)
        os.unlink(os.path.join(wt.worktree_root(self.env), ".meta", made["id"] + ".json"))
        young = os.path.join(wt.worktree_root(self.env), "shop-api", "sb-wt-beef")
        os.makedirs(young)
        scan = wt.scan_worktrees(env=self.env)
        self.assertEqual((scan["worktrees"], scan["orphans"], scan["adopted"]), ([], [], []))

    def test_a_remove_copies_the_agents_usage_into_the_ledger_while_the_worktree_is_still_there(self):
        made = wt.create_worktree(self.repo, env=self.env)
        seen = os.path.join(self.tmp, "usage-saw")
        fake = os.path.join(self.tmp, "fake-usage")
        with open(fake, "w", encoding="utf-8") as f:
            f.write("#!/bin/sh\n[ -d %r ] && echo \"$1 there\" > %r\n" % (made["path"], seen))
        os.chmod(fake, 0o755)
        self.env["SWARMBOX_WORKTREE_USAGE_BIN"] = fake
        wt.remove_worktree(made["path"], env=self.env)
        self.assertFalse(os.path.exists(made["path"]))
        with open(seen, encoding="utf-8") as f:
            self.assertEqual(f.read(), "--ingest there\n")

    def test_only_an_orphan_is_removed_read_only_parts_included(self):
        made = wt.create_worktree(self.repo, env=self.env)
        self._age(made["path"])
        orphan = os.path.join(wt.worktree_root(self.env), "shop-api", "sb-wt-dead")
        ro = os.path.join(orphan, "mobile", ".devenv", "copy")
        os.makedirs(ro)
        with open(os.path.join(ro, "f"), "w") as f:
            f.write("x")
        os.chmod(ro, 0o555)
        self.addCleanup(lambda: os.path.isdir(ro) and os.chmod(ro, 0o755))
        self._age(orphan)

        scan = wt.scan_worktrees(env=self.env)
        self.assertEqual((scan["worktrees"], scan["orphans"]), ([made["path"]], [wt._real(orphan)]))
        for not_orphan in (made["path"], self.repo, os.path.join(orphan, "mobile")):
            r = run_wt(["remove-orphan", not_orphan], self.env)
            self.assertEqual((r.returncode, json.loads(r.stdout)["err"]), (1, "not_an_orphan"), not_orphan)
        self.assertTrue(os.path.isdir(made["path"]))

        r = run_wt(["remove-orphan", orphan], self.env, check=True)
        self.assertEqual(json.loads(r.stdout), {"ok": True, "path": wt._real(orphan)})
        self.assertFalse(os.path.exists(orphan))
        self.assertEqual(wt.scan_worktrees(env=self.env)["orphans"], [])


class Cleanup(WorktreeCase):
    """cleanup: a dry run by default; only a merged or idle worktree that nothing holds goes, and an unmerged one keeps its branch."""

    LATER = 30 * 86400

    def setUp(self):
        super().setUp()
        self.tabs_json = os.path.join(self.tmp, "tabs.json")
        self._tabs([])
        fake = os.path.join(self.tmp, "fake-tabs")
        with open(fake, "w", encoding="utf-8") as f:
            f.write("#!/bin/sh\n[ \"$1\" = list ] && exec cat %r\n" % self.tabs_json)
        os.chmod(fake, 0o755)
        self.env["SWARMBOX_TEST_TABS_BIN"] = fake      # never the box's own swarmbox-tabs

    def _tabs(self, rows):
        with open(self.tabs_json, "w", encoding="utf-8") as f:
            json.dump(rows, f)

    def _commit(self, path, name):
        with open(os.path.join(path, name), "w", encoding="utf-8") as f:
            f.write("x\n")
        git(path, "add", name)
        git(path, "commit", "-q", "-m", name)

    def _branches(self):
        return git(self.repo, "for-each-ref", "--format=%(refname:short)", "refs/heads/").split()

    def _by_branch(self, res):
        return {it["branch"]: it for it in res["items"]}

    def test_a_merged_worktree_goes_with_its_branch_only_with_yes(self):
        made = wt.create_worktree(self.repo, env=self.env)
        self._commit(made["path"], "feature.py")
        wt.merge_worktree(made["path"], env=self.env)

        dry = wt.cleanup_worktrees(env=self.env, cwd=self.repo)
        it = self._by_branch(dry)[made["branch"]]
        self.assertEqual((dry["dry_run"], it["candidate"], it["merged"], it["held"]), (True, True, True, []))
        self.assertGreater(it["size"], 0)
        self.assertEqual(dry["reclaimable"], it["size"])
        self.assertTrue(os.path.isdir(made["path"]), "a dry run removes nothing")

        done = wt.cleanup_worktrees(apply=True, env=self.env, cwd=self.repo)
        self.assertEqual(done["removed"], [{"kind": "worktree", "path": made["path"], "branch": made["branch"]}])
        self.assertFalse(os.path.exists(made["path"]))
        self.assertNotIn(made["branch"], self._branches())
        self.assertEqual(wt.list_worktrees(env=self.env), [])

    def test_an_unmerged_worktree_stays_until_idle_and_then_keeps_its_branch(self):
        made = wt.create_worktree(self.repo, env=self.env)
        self._commit(made["path"], "wip.py")

        self.assertFalse(self._by_branch(wt.cleanup_worktrees(env=self.env, cwd=self.repo))[made["branch"]]["candidate"])
        later = time.time() + self.LATER
        it = self._by_branch(wt.cleanup_worktrees(env=self.env, cwd=self.repo, now=later))[made["branch"]]
        self.assertEqual((it["candidate"], it["merged"], it["stale"], it["keeps_branch"]), (True, False, True, True))

        wt.cleanup_worktrees(apply=True, days=14, env=self.env, cwd=self.repo, now=later)
        self.assertFalse(os.path.exists(made["path"]))
        self.assertIn(made["branch"], self._branches(), "the unmerged commit is kept in its branch")

    def test_a_change_an_open_tab_a_pin_or_the_current_directory_holds_a_worktree(self):
        later = time.time() + self.LATER
        made = wt.create_worktree(self.repo, env=self.env)
        def held(**kw):
            res = wt.cleanup_worktrees(apply=True, env=self.env, now=later, **{"cwd": self.repo, **kw})
            return res["items"][0]["held"], res["removed"]

        with open(os.path.join(made["path"], "scratch.txt"), "w", encoding="utf-8") as f:
            f.write("x\n")
        self.assertEqual(held(), (["1 uncommitted change"], []))
        os.unlink(os.path.join(made["path"], "scratch.txt"))

        self._tabs([{"tab": "t1", "title": "Fix", "dir": made["path"], "cmd": "claude"}])
        self.assertEqual(held(), (["an open claude tab (Fix)"], []))
        with open(self.tabs_json, "w") as f:
            f.write("not json")
        self.assertEqual(held(), (["cannot tell which tabs are open (swarmbox-tabs failed)"], []))
        self._tabs([])

        os.makedirs(wt.config_dir(self.env), exist_ok=True)
        pins = os.path.join(wt.config_dir(self.env), "pins.json")
        with open(pins, "w", encoding="utf-8") as f:
            json.dump({"pins": [{"id": "p_1", "cwd": made["path"]}]}, f)
        self.assertEqual(held(), (["a pinned session"], []))
        os.unlink(pins)

        self.assertEqual(held(cwd=made["path"]), (["the current directory"], []))
        self.assertTrue(os.path.isdir(made["path"]))

    def test_a_merged_sb_branch_without_a_worktree_goes_and_an_unmerged_one_is_not_listed(self):
        git(self.repo, "branch", "sb/done")
        git(self.repo, "checkout", "-q", "-b", "sb/wip")
        self._commit(self.repo, "wip.py")
        git(self.repo, "checkout", "-q", "main")

        res = wt.cleanup_worktrees(self.repo, env=self.env, cwd=self.repo)
        self.assertEqual([(it["kind"], it["branch"], it["candidate"]) for it in res["items"]], [("branch", "sb/done", True)])
        wt.cleanup_worktrees(self.repo, apply=True, env=self.env, cwd=self.repo)
        self.assertEqual(sorted(self._branches()), ["main", "sb/wip"])

    def test_cli_table_and_bad_days(self):
        made = wt.create_worktree(self.repo, env=self.env)
        long = wt.create_worktree(self.repo, branch="sb/a-branch-name-longer-than-any-column-was", env=self.env)
        with open(os.path.join(long["path"], "scratch.txt"), "w", encoding="utf-8") as f:
            f.write("x\n")
        r = run_wt(["cleanup", "--table", "--days", "0"], self.env)
        self.assertEqual(r.returncode, 0, r.stdout)
        rows = [ln for ln in r.stdout.splitlines() if ln.startswith(("remove ", "keep "))]
        self.assertEqual(len({ln.index(" idle 0 days") for ln in rows}), 1, "the columns line up:\n" + r.stdout)
        self.assertIn("held by 1 uncommitted change", r.stdout)
        self.assertIn("--yes would remove 1 worktree and free ", r.stdout)
        self.assertTrue(os.path.isdir(made["path"]))
        r = run_wt(["cleanup", "--days", "soon"], self.env)
        self.assertEqual((r.returncode, json.loads(r.stdout)["err"]), (2, "bad_arg"))


class ShellGuard(WorktreeCase):
    """The shell guard and the .bashrc fragment."""

    def test_shell_guard_ask_auto_off_cancel_and_labels(self):
        # Fake swarmbox-tabs returning one active agent (t1) in self.repo and logging label calls
        label_log = os.path.join(self.tmp, "labels.log")
        fake_tabs = os.path.join(self.tmp, "fake-tabs")
        with open(fake_tabs, "w", encoding="utf-8") as f:
            f.write(
                "#!/bin/sh\n"
                "if [ \"$1\" = list ]; then\n"
                "  printf '%s\\n' '[{\"tab\":\"t1\",\"name\":\"fix-auth\",\"title\":\"Fix Auth\",\"dir\":\"~/shop-api\",\"cmd\":\"antigravity\"}]'\n"
                "elif [ \"$1\" = label ]; then\n"
                "  shift\n"
                f"  printf '%s\\n' \"$*\" >> {label_log!r}\n"
                "  printf '%s\\n' '{\"ok\":true}'\n"
                "fi\n"
            )
        os.chmod(fake_tabs, 0o755)
        genv = {
            **self.env,
            "SWARMBOX_TEST_TABS_BIN": fake_tabs,
            "SWARMBOX_TEST_GUARD_STDIN": "1",
            "HC_TERMINAL_ID": "t2",
        }

        # Excluding the only colliding tab -> no collision
        r_self = run_wt(
            ["guard", "--shell", "--agent", "agy", "--exclude", "t1", self.repo],
            genv, check=True,
        )
        self.assertEqual(r_self.stdout.strip(), "")

        # Mode off -> no prompt, no worktree
        wt.write_prefs(mode="off", env=genv)
        r_off = run_wt(
            ["guard", "--shell", "--agent", "agy", self.repo],
            genv, check=True,
        )
        self.assertEqual(r_off.stdout.strip(), "")

        # Mode ask + 'c' -> exit 130 (cancel)
        wt.write_prefs(mode="ask", env=genv)
        r_cancel = subprocess.run(
            [sys.executable, WT_SCRIPT, "guard", "--shell", "--agent", "agy", self.repo],
            input="c\n", env=genv, capture_output=True, text=True,
        )
        self.assertEqual(r_cancel.returncode, 130)
        self.assertIn("Collision in shop-api", r_cancel.stderr)

        # Mode ask + 's' -> same folder (exit 0, empty stdout)
        r_same = run_wt(
            ["guard", "--shell", "--agent", "agy", self.repo],
            genv, input="s\n", check=True,
        )
        self.assertEqual(r_same.stdout.strip(), "")

        # Mode ask + Enter (default W) -> creates isolated worktree AND labels current tab t2
        r_wt = run_wt(
            ["guard", "--shell", "--agent", "agy", self.repo],
            genv, input="\n", check=True,
        )
        wt_path = r_wt.stdout.strip()
        self.assertTrue(os.path.isdir(wt_path), wt_path)
        self.assertNotEqual(os.path.realpath(wt_path), os.path.realpath(self.repo))
        with open(label_log, encoding="utf-8") as f:
            lbl_lines = f.read().splitlines()
        self.assertTrue(any(ln.startswith("t2 ") and "swarmbox.worktree=" in ln and "swarmbox.agent=agy" in ln for ln in lbl_lines), lbl_lines)

        # Mode auto -> creates worktree without prompting
        wt.write_prefs(mode="auto", env=genv)
        r_auto = run_wt(
            ["guard", "--shell", "--agent", "claude", self.repo],
            genv, check=True,
        )
        wt_path2 = r_auto.stdout.strip()
        self.assertTrue(os.path.isdir(wt_path2), wt_path2)
        self.assertNotEqual(wt_path2, wt_path)

    def test_from_the_main_checkout_an_agent_in_a_worktree_asks_or_isolates_and_from_another_worktree_it_does_not(self):
        busy = wt.create_worktree(self.repo, env=self.env)
        fake_tabs = os.path.join(self.tmp, "fake-tabs-wt")
        with open(fake_tabs, "w", encoding="utf-8") as f:
            f.write(
                "#!/bin/sh\n"
                "if [ \"$1\" = list ]; then\n"
                f"  printf '%s\\n' '[{{\"tab\":\"t1\",\"name\":\"wt-agent\",\"dir\":\"{busy['path']}\",\"cmd\":\"claude\"}}]'\n"
                "else\n"
                "  printf '%s\\n' '{\"ok\":true}'\n"
                "fi\n"
            )
        os.chmod(fake_tabs, 0o755)
        genv = {**self.env, "SWARMBOX_TEST_TABS_BIN": fake_tabs, "SWARMBOX_TEST_GUARD_STDIN": "1", "HC_TERMINAL_ID": "t2"}

        wt.write_prefs(mode="ask", env=genv)
        r_same = run_wt(["guard", "--shell", "--agent", "claude", self.repo], genv, input="s\n", check=True)
        self.assertIn("shop-api has 1 active agent in other worktrees", r_same.stderr)
        self.assertEqual(r_same.stdout.strip(), "")

        # from another worktree, chosen as the place: no prompt (no input to read), the same folder
        idle = wt.create_worktree(self.repo, env=self.env)
        r_there = run_wt(["guard", "--shell", "--agent", "claude", idle["path"]], genv, check=True)
        self.assertEqual((r_there.stdout.strip(), r_there.stderr), ("", ""))

        wt.write_prefs(mode="auto", env=genv)
        r_auto = run_wt(["guard", "--shell", "--agent", "claude", self.repo], genv, check=True)
        made = r_auto.stdout.strip()
        self.assertTrue(os.path.isdir(made), made)
        self.assertNotIn(os.path.realpath(made), [os.path.realpath(p) for p in (self.repo, busy["path"], idle["path"])])

    def test_bashrc_interactive_tty_guard_isolates_manual_agy_and_skips_print_mode(self):
        import pty
        import select
        import time

        fake_bin = os.path.join(self.tmp, "bin")
        os.makedirs(fake_bin, exist_ok=True)
        run_log = os.path.join(self.tmp, "agy-runs.log")
        with open(os.path.join(fake_bin, "agy"), "w", encoding="utf-8") as f:
            f.write(f"#!/bin/sh\necho \"cwd=$(pwd) args=$*\" >> {run_log}\n")
        os.chmod(os.path.join(fake_bin, "agy"), 0o755)

        fake_tabs = os.path.join(self.tmp, "fake-tabs-tty")
        with open(fake_tabs, "w", encoding="utf-8") as f:
            f.write(
                "#!/bin/sh\n"
                "if [ \"$1\" = list ]; then\n"
                "  printf '%s\\n' '[{\"tab\":\"t1\",\"name\":\"active-agy\",\"dir\":\"~/shop-api\",\"cmd\":\"antigravity\"}]'\n"
                "else\n"
                "  printf '%s\\n' '{\"ok\":true}'\n"
                "fi\n"
            )
        os.chmod(fake_tabs, 0o755)

        wt.write_prefs(mode="auto", env=self.env)
        env = {
            **self.env,
            "PATH": fake_bin + ":" + os.environ.get("PATH", "/usr/bin:/bin"),
            "SWARMBOX_DIRS_SH": os.path.join(ROOT, "container", "scripts", "dirs.sh"),
            "SWARMBOX_IMAGE_ADDONS_DIR": os.path.join(ROOT, "container", "addons"),
            "SWARMBOX_IMAGE_SHIMS_DIR": fake_bin,
            "SWARMBOX_STARSHIP_INIT": "/nonexistent",
            "SWARMBOX_VENV": "/nonexistent",
            "SWARMBOX_TEST_WORKTREE_BIN": WT_SCRIPT,
            "SWARMBOX_TEST_TABS_BIN": fake_tabs,
            "SWARMBOX_AGENTS_BIN": os.path.join(ROOT, "container", "scripts", "swarmbox-agents.py"),   # the agent functions of the registry
            "HC_TERMINAL_ID": "t2",
        }
        bashrc = os.path.join(ROOT, "container", "config", "bashrc.sh")

        # Run bash -i on a real PTY:
        # 1) `agy -p hi` skips the guard and stays in self.repo
        # 2) `agy` triggers auto-worktree guard and runs inside the newly created worktree!
        master, slave = pty.openpty()
        proc = subprocess.Popen(
            ["/bin/bash", "--norc", "-i"],
            cwd=self.repo,
            env=env,
            stdin=slave,
            stdout=slave,
            stderr=slave,
            close_fds=True,
        )
        os.close(slave)
        try:
            cmds = f"source {bashrc}\nagy -p hi\nSWARMBOX_WORKTREE_GUARD=0 agy\nagy\nexit\n".encode()
            os.write(master, cmds)
            deadline = time.time() + 10.0
            while time.time() < deadline:
                if proc.poll() is not None:
                    break
                r, _, _ = select.select([master], [], [], 0.1)
                if r:
                    try:
                        os.read(master, 4096)
                    except OSError:
                        break
            proc.wait(timeout=5.0)
        finally:
            if proc.poll() is None:
                proc.kill()
                proc.wait(timeout=2.0)
            os.close(master)

        with open(run_log, encoding="utf-8") as f:
            lines = f.read().splitlines()
        self.assertEqual(len(lines), 3, lines)
        self.assertTrue(lines[0].startswith(f"cwd={os.path.realpath(self.repo)} "), lines)
        self.assertTrue(lines[1].startswith(f"cwd={os.path.realpath(self.repo)} "), lines)
        self.assertIn("/worktrees/shop-api/sb-wt-", lines[2], lines)


class Verify(WorktreeCase):
    """The verify command: detection and runs."""

    def test_detect_verify_cmd_precedence_and_override(self):
        d = os.path.join(self.tmp, "detect-repo")
        os.makedirs(d)
        self.assertEqual(wt.detect_verify_cmd(d), "")

        # f) go.mod
        with open(os.path.join(d, "go.mod"), "w", encoding="utf-8") as f:
            f.write("module example.com/app\n")
        self.assertEqual(wt.detect_verify_cmd(d), "go test ./...")

        # e) Cargo.toml takes precedence over go.mod
        with open(os.path.join(d, "Cargo.toml"), "w", encoding="utf-8") as f:
            f.write("[package]\nname = 'app'\n")
        self.assertEqual(wt.detect_verify_cmd(d), "cargo test")

        # d) Python tests (pytest on PATH vs missing)
        os.makedirs(os.path.join(d, "tests", "unit"), exist_ok=True)
        with open(os.path.join(d, "tests", "unit", "test_x.py"), "w", encoding="utf-8") as f:
            f.write("def test_ok(): pass\n")
        fake_bin = os.path.join(self.tmp, "pytest-bin")
        os.makedirs(fake_bin, exist_ok=True)
        with open(os.path.join(fake_bin, "pytest"), "w", encoding="utf-8") as f:
            f.write("#!/bin/sh\nexit 0\n")
        os.chmod(os.path.join(fake_bin, "pytest"), 0o755)
        self.assertEqual(wt.detect_verify_cmd(d, env={"PATH": fake_bin}), "pytest")
        self.assertEqual(wt.detect_verify_cmd(d, env={"PATH": "/nonexistent-dir"}), "python3 -m unittest")

        # c) package.json default placeholder is ignored; real script wins
        with open(os.path.join(d, "package.json"), "w", encoding="utf-8") as f:
            json.dump({"scripts": {"test": 'echo "Error: no test specified" && exit 1'}}, f)
        self.assertEqual(wt.detect_verify_cmd(d, env={"PATH": "/nonexistent-dir"}), "python3 -m unittest")
        with open(os.path.join(d, "package.json"), "w", encoding="utf-8") as f:
            json.dump({"scripts": {"test": "vitest run"}}, f)
        self.assertEqual(wt.detect_verify_cmd(d), "npm test")

        # a) Makefile check: and test:
        with open(os.path.join(d, "Makefile"), "w", encoding="utf-8") as f:
            f.write("test := ignored\ncheck:\n\techo ok\n")
        self.assertEqual(wt.detect_verify_cmd(d), "make check")
        with open(os.path.join(d, "Makefile"), "w", encoding="utf-8") as f:
            f.write("test:\n\techo ok\ncheck:\n\techo ok\n")
        self.assertEqual(wt.detect_verify_cmd(d), "make test")

        # dev/check.sh is NOT hardcoded; it must not override standard conventions or auto-detect on its own
        os.makedirs(os.path.join(d, "dev"), exist_ok=True)
        with open(os.path.join(d, "dev", "check.sh"), "w", encoding="utf-8") as f:
            f.write("#!/bin/sh\nexit 0\n")
        self.assertEqual(wt.detect_verify_cmd(d), "make test")

        d_only_dev = os.path.join(self.tmp, "only-dev-check")
        os.makedirs(os.path.join(d_only_dev, "dev"), exist_ok=True)
        with open(os.path.join(d_only_dev, "dev", "check.sh"), "w", encoding="utf-8") as f:
            f.write("#!/bin/sh\nexit 0\n")
        self.assertEqual(wt.detect_verify_cmd(d_only_dev), "")

        # .swarmbox-check overrides everything
        with open(os.path.join(d, ".swarmbox-check"), "w", encoding="utf-8") as f:
            f.write("\n# custom verification\n  ./scripts/run-ci.sh --fast  \nsecond-line\n")
        self.assertEqual(wt.detect_verify_cmd(d), "./scripts/run-ci.sh --fast")

        # The swarmbox repository itself declares its verification command via .swarmbox-check
        self.assertTrue(os.path.isfile(os.path.join(REPO, ".swarmbox-check")))
        self.assertEqual(wt.detect_verify_cmd(REPO), "sh box/dev/check.sh")

    def test_verify_repo_pass_fail_tail_and_missing_cmd(self):
        # No verify command detected -> WorktreeError("no_verify_cmd")
        with self.assertRaises(wt.WorktreeError) as ctx:
            wt.verify_repo(self.repo, env=self.env)
        self.assertEqual(ctx.exception.code, "no_verify_cmd")

        # Explicit passing command via CLI
        p_ok = run_wt(
            ["verify", self.repo, "--cmd", "echo ALL_GOOD"],
            self.env, check=True,
        )
        r_ok = json.loads(p_ok.stdout)
        self.assertTrue(r_ok["ok"])
        self.assertEqual(r_ok["exit_code"], 0)
        self.assertIn("ALL_GOOD", r_ok["output"])
        self.assertIsInstance(r_ok["duration_ms"], int)

        # Failing command via CLI still exits 0 with ok=False so callers can read structured JSON
        p_fail = run_wt(
            ["verify", self.repo, "--cmd", "echo BOOM >&2; exit 3"],
            self.env, check=True,
        )
        r_fail = json.loads(p_fail.stdout)
        self.assertFalse(r_fail["ok"])
        self.assertEqual(r_fail["exit_code"], 3)
        self.assertIn("BOOM", r_fail["output"])

        # Output tail is capped at 16 KiB
        r_big = wt.verify_repo(self.repo, cmd="head -c 30000 /dev/zero | tr '\\0' A; echo TAIL_END", env=self.env)
        self.assertTrue(r_big["ok"])
        self.assertLessEqual(len(r_big["output"].encode("utf-8")), 16 * 1024)
        self.assertIn("TAIL_END", r_big["output"])


class Recap(WorktreeCase):
    """recap: per worktree, the commits and files since the last look, the last verify result and the agents in it."""

    def setUp(self):
        super().setUp()
        self.tabs = os.path.join(self.tmp, "fake-tabs")    # never the box's own swarmbox-tabs
        with open(self.tabs, "w", encoding="utf-8") as f:
            f.write("#!/bin/sh\necho '[]'\n")
        os.chmod(self.tabs, 0o755)
        self.env["SWARMBOX_TEST_TABS_BIN"] = self.tabs

    def _commit(self, path, name, msg):
        with open(os.path.join(path, name), "w", encoding="utf-8") as f:
            f.write(msg + "\n")
        git(path, "add", name)
        git(path, "commit", "-q", "-m", msg)

    def test_commits_and_files_since_the_last_look_then_quiet(self):
        busy = wt.create_worktree(self.repo, env=self.env)
        idle = wt.create_worktree(self.repo, env=self.env)
        self._commit(busy["path"], "cart.py", "add cart")
        self._commit(busy["path"], "pay.py", "add payment")

        rc = wt.recap(env=self.env)
        self.assertTrue(rc["first"])
        by = {i["id"]: i for i in rc["worktrees"]}
        self.assertEqual([c["subject"] for c in by[busy["id"]]["commits"]], ["add payment", "add cart"])
        self.assertEqual(sorted(by[busy["id"]]["files"]), ["cart.py", "pay.py"])
        self.assertTrue(by[busy["id"]]["active"])
        self.assertFalse(by[idle["id"]]["active"])
        self.assertEqual((rc["active_count"], rc["quiet_count"]), (1, 1))

        again = wt.recap(now=rc["now"] + 5, env=self.env)
        self.assertEqual((again["first"], again["since"], again["active_count"]), (False, rc["now"], 0), "seen once, quiet after")

    def test_peek_and_since_leave_the_marker(self):
        wt.create_worktree(self.repo, env=self.env)
        run_wt(["recap", "--peek"], self.env, check=True)
        self.assertIsNone(wt.read_recap_seen(self.env))
        out = json.loads(run_wt(["recap", "--since", "1"], self.env, check=True).stdout)
        self.assertEqual((out["since"], out["marked"]), (1, False))
        self.assertIsNone(wt.read_recap_seen(self.env))
        self.assertEqual(json.loads(run_wt(["recap", "--since", "x"], self.env).stdout)["err"], "bad_arg")

    def test_verify_result_shows_as_test_status_and_goes_stale_on_a_new_commit(self):
        made = wt.create_worktree(self.repo, env=self.env)
        wt.verify_repo(made["path"], cmd="exit 1", env=self.env)
        t = wt.recap(env=self.env)["worktrees"][0]["tests"]
        self.assertEqual((t["ok"], t["new"], t["stale"]), (False, True, False))
        self.assertFalse(wt.recap(mark=False, env=self.env)["worktrees"][0]["tests"]["new"], "seen by the last recap")
        self._commit(made["path"], "fix.py", "fix it")
        t = wt.recap(since=0, mark=False, env=self.env)["worktrees"][0]["tests"]
        self.assertTrue(t["stale"])

    def test_text_names_the_agent_commits_and_quiet_worktrees(self):
        r = run_wt(["recap", "--text", "--peek"], self.env, check=True)
        self.assertEqual(r.stdout.count("\n"), 1, "nothing to show is one line")
        self.assertTrue(r.stdout.startswith("No worktrees yet."), r.stdout)
        busy = wt.create_worktree(self.repo, env=self.env)
        idle = wt.create_worktree(self.repo, env=self.env)
        with open(os.path.join(idle["path"], "scratch.txt"), "w", encoding="utf-8") as f:
            f.write("x\n")
        self._commit(busy["path"], "cart.py", "add cart")
        with open(self.tabs, "w", encoding="utf-8") as f:
            f.write("#!/bin/sh\necho '[{\"tab\":\"t1\",\"dir\":\"%s\",\"cmd\":\"claude\"}]'\n" % busy["path"])
        r = run_wt(["recap", "--text"], self.env, check=True)
        self.assertIn("* shop-api  %s (claude)" % busy["branch"], r.stdout)
        self.assertIn("add cart", r.stdout)
        self.assertIn("tests not run", r.stdout)
        self.assertIn("Quiet: %s (1 uncommitted file)" % idle["branch"], r.stdout)


class StatusAndSync(WorktreeCase):
    """Status (commits, files, diff, upstream) and sync."""

    def test_status_commits_files_diff_and_upstream(self):
        # Set up bare origin remote and push main
        bare = os.path.join(self.tmp, "origin.git")
        git(self.tmp, "init", "--bare", bare)
        git(self.repo, "remote", "add", "origin", bare)
        git(self.repo, "push", "-u", "origin", "main")

        # Add a verify script in repo
        with open(os.path.join(self.repo, ".swarmbox-check"), "w", encoding="utf-8") as f:
            f.write("echo verified\n")
        git(self.repo, "add", ".swarmbox-check")
        git(self.repo, "commit", "-m", "add check")

        # Main is now 1 commit ahead of origin/main
        created = wt.create_worktree(self.repo, env=self.env)
        wt_path = created["path"]

        # Make two commits in worktree: add new file, modify app.py
        with open(os.path.join(wt_path, "new_mod.py"), "w", encoding="utf-8") as f:
            f.write("a = 1\nb = 2\n")
        git(wt_path, "add", "new_mod.py")
        git(wt_path, "commit", "-m", "add new_mod")

        with open(os.path.join(wt_path, "app.py"), "w", encoding="utf-8") as f:
            f.write("def greet():\n    return 'hi'\n    # extra\n")
        git(wt_path, "add", "app.py")
        git(wt_path, "commit", "-m", "update greet")

        st = wt.status_worktree(wt_path, env=self.env)
        self.assertEqual(st["ahead"], 2)
        self.assertEqual(len(st["commits"]), 2)
        self.assertEqual([c["subject"] for c in st["commits"]], ["update greet", "add new_mod"])
        self.assertTrue(all(c["sha"] and c["rel_time"] and isinstance(c["time"], int) for c in st["commits"]))

        files_by_path = {f["path"]: f for f in st["files"]}
        self.assertIn("new_mod.py", files_by_path)
        self.assertEqual(files_by_path["new_mod.py"]["status"], "A")
        self.assertEqual(files_by_path["new_mod.py"]["added"], 2)
        self.assertEqual(files_by_path["new_mod.py"]["deleted"], 0)
        self.assertIn("app.py", files_by_path)
        self.assertEqual(files_by_path["app.py"]["status"], "M")
        self.assertEqual(st["diff_stat"]["files"], 2)
        self.assertGreaterEqual(st["diff_stat"]["insertions"], 4)
        self.assertEqual(st["main_upstream"], "origin/main")
        self.assertEqual(st["main_ahead_origin"], 1)
        self.assertEqual(st["main_behind_origin"], 0)
        self.assertEqual(st["verify_cmd"], "echo verified")

        # diff_worktree full, single file, and truncated
        df_all = wt.diff_worktree(wt_path, env=self.env)
        self.assertTrue(df_all["ok"])
        self.assertFalse(df_all["truncated"])
        self.assertIn("new_mod.py", df_all["diff"])
        self.assertIn("app.py", df_all["diff"])

        df_one = wt.diff_worktree(wt_path, file_path="app.py", env=self.env)
        self.assertEqual(df_one["file"], "app.py")
        self.assertIn("app.py", df_one["diff"])
        self.assertNotIn("new_mod.py", df_one["diff"])

        df_trunc = wt.diff_worktree(wt_path, max_bytes=32, env=self.env)
        self.assertTrue(df_trunc["truncated"])
        self.assertLessEqual(len(df_trunc["diff"].encode("utf-8")), 32)

        # CLI diff check
        p = run_wt(
            ["diff", wt_path, "--file", "new_mod.py"],
            self.env, check=True,
        )
        cli_df = json.loads(p.stdout)
        self.assertTrue(cli_df["ok"])
        self.assertIn("new_mod.py", cli_df["diff"])

    def test_sync_worktree_merge_rebase_and_conflict_abort(self):
        created = wt.create_worktree(self.repo, env=self.env)
        wt_path = created["path"]

        # Advance main with non-conflicting file
        with open(os.path.join(self.repo, "main_only.txt"), "w", encoding="utf-8") as f:
            f.write("from main\n")
        git(self.repo, "add", "main_only.txt")
        git(self.repo, "commit", "-m", "main_only")

        # Worktree makes a dirty change -> sync refuses
        with open(os.path.join(wt_path, "wt_only.txt"), "w", encoding="utf-8") as f:
            f.write("from wt\n")
        with self.assertRaises(wt.WorktreeError) as ctx:
            wt.sync_worktree(wt_path, env=self.env)
        self.assertEqual(ctx.exception.code, "dirty_worktree")

        git(wt_path, "add", "wt_only.txt")
        git(wt_path, "commit", "-m", "wt_only")

        # Clean merge sync
        s1 = wt.sync_worktree(wt_path, rebase=False, env=self.env)
        self.assertTrue(s1["ok"])
        self.assertEqual(s1["mode"], "merge")
        self.assertEqual(s1["behind"], 0)
        self.assertTrue(os.path.isfile(os.path.join(wt_path, "main_only.txt")))

        # Advance main again and test rebase sync via CLI
        with open(os.path.join(self.repo, "main_two.txt"), "w", encoding="utf-8") as f:
            f.write("two\n")
        git(self.repo, "add", "main_two.txt")
        git(self.repo, "commit", "-m", "main_two")

        p = run_wt(
            ["sync", wt_path, "--rebase"],
            self.env, check=True,
        )
        s2 = json.loads(p.stdout)
        self.assertTrue(s2["ok"])
        self.assertEqual(s2["mode"], "rebase")
        self.assertEqual(s2["behind"], 0)

        # Now create a conflict on app.py and test both merge and rebase abort cleanly
        with open(os.path.join(self.repo, "app.py"), "w", encoding="utf-8") as f:
            f.write("def greet():\n    return 'main-conflict'\n")
        git(self.repo, "add", "app.py")
        git(self.repo, "commit", "-m", "main conflict")

        with open(os.path.join(wt_path, "app.py"), "w", encoding="utf-8") as f:
            f.write("def greet():\n    return 'wt-conflict'\n")
        git(wt_path, "add", "app.py")
        git(wt_path, "commit", "-m", "wt conflict")

        for use_rebase in (False, True):
            with self.assertRaises(wt.WorktreeError) as ctx:
                wt.sync_worktree(wt_path, rebase=use_rebase, env=self.env)
            self.assertEqual(ctx.exception.code, "sync_conflict")
            self.assertIn("app.py", ctx.exception.extra.get("conflict_files", []))
            # Worktree MUST be left completely clean (no leftover merge/rebase state)
            self.assertEqual(git(wt_path, "status", "--porcelain"), "")


class UndoAndPush(WorktreeCase):
    """Merge undo, the repository status and the push to a bare origin."""

    def test_merge_undo_repo_status_and_push_to_bare_origin(self):
        bare = os.path.join(self.tmp, "remote.git")
        git(self.tmp, "init", "--bare", "-b", "main", bare)
        git(self.repo, "remote", "add", "origin", bare)

        # Push initial main without upstream yet (uses origin)
        p_init = wt.push_repo(self.repo, env=self.env)
        self.assertTrue(p_init["ok"])
        self.assertEqual(p_init["upstream"], "origin/main")

        rs0 = wt.repo_status(self.repo, env=self.env)
        self.assertTrue(rs0["ok"])
        self.assertEqual(rs0["upstream"], "origin/main")
        self.assertEqual(rs0["ahead_origin"], 0)
        self.assertEqual(rs0["behind_origin"], 0)
        self.assertFalse(rs0["can_undo_merge"])
        self.assertIsNone(rs0["last_merge"])

        # Create worktree, commit, and merge
        created = wt.create_worktree(self.repo, env=self.env)
        wt_path = created["path"]
        with open(os.path.join(wt_path, "feat.py"), "w", encoding="utf-8") as f:
            f.write("X = 1\n")
        git(wt_path, "add", "feat.py")
        git(wt_path, "commit", "-m", "add feat")

        pre_head = git(self.repo, "rev-parse", "HEAD")
        m = wt.merge_worktree(wt_path, clean=True, env=self.env)
        post_head = git(self.repo, "rev-parse", "HEAD")
        self.assertEqual(m["pre_sha"], pre_head)
        self.assertEqual(m["post_sha"], post_head)
        self.assertEqual(m["commits_list"], ["add feat"])
        self.assertEqual(m["files"], ["feat.py"])

        # Persistent last_merge metadata file has mode 0600 and does not pollute list_worktrees
        meta_fp = wt._repo_meta_path(wt.worktree_root(self.env), self.repo)
        self.assertTrue(os.path.isfile(meta_fp))
        self.assertEqual(stat.S_IMODE(os.stat(meta_fp).st_mode), 0o600)
        self.assertEqual(wt.list_worktrees(env=self.env), [])

        # repo-status CLI shows ahead_origin=1 and can_undo_merge=True
        p_rs = subprocess.run(
            [sys.executable, WT_SCRIPT, "repo-status", self.repo],
            env=self.env, capture_output=True, text=True, check=True,
        )
        rs1 = json.loads(p_rs.stdout)
        self.assertEqual(rs1["ahead_origin"], 1)
        self.assertTrue(rs1["can_undo_merge"])
        self.assertEqual(rs1["last_merge"]["post_sha"], post_head)

        # Undo refused while a tracked file is changed
        app = os.path.join(self.repo, "app.py")
        with open(app, encoding="utf-8") as f:
            app_text = f.read()
        with open(app, "a", encoding="utf-8") as f:
            f.write("# dirty\n")
        self.assertFalse(wt.repo_status(self.repo, env=self.env)["can_undo_merge"])
        with self.assertRaises(wt.WorktreeError) as ctx:
            wt.undo_merge(self.repo, env=self.env)
        self.assertEqual(ctx.exception.code, "dirty_base")
        with open(app, "w", encoding="utf-8") as f:
            f.write(app_text)

        # Undo succeeds via CLI and restores pre_sha
        p_undo = run_wt(
            ["undo-merge", self.repo],
            self.env, check=True,
        )
        undone = json.loads(p_undo.stdout)
        self.assertTrue(undone["ok"])
        self.assertEqual(undone["restored_sha"], pre_head)
        self.assertEqual(git(self.repo, "rev-parse", "HEAD"), pre_head)
        self.assertFalse(os.path.exists(os.path.join(self.repo, "feat.py")))
        self.assertFalse(wt.repo_status(self.repo, env=self.env)["can_undo_merge"])

        # Second merge followed by a new manual commit -> undo must be refused
        c2 = wt.create_worktree(self.repo, env=self.env)
        with open(os.path.join(c2["path"], "f2.py"), "w", encoding="utf-8") as f:
            f.write("Y = 2\n")
        git(c2["path"], "add", "f2.py")
        git(c2["path"], "commit", "-m", "add f2")
        wt.merge_worktree(c2["path"], clean=True, env=self.env)

        with open(os.path.join(self.repo, "manual.txt"), "w", encoding="utf-8") as f:
            f.write("manual\n")
        git(self.repo, "add", "manual.txt")
        git(self.repo, "commit", "-m", "manual commit")

        self.assertFalse(wt.repo_status(self.repo, env=self.env)["can_undo_merge"])
        with self.assertRaises(wt.WorktreeError) as ctx:
            wt.undo_merge(self.repo, env=self.env)
        self.assertEqual(ctx.exception.code, "undo_unavailable")

        # Push succeeds via CLI and brings ahead_origin back to 0
        p_push = run_wt(
            ["push", self.repo],
            self.env, check=True,
        )
        pushed = json.loads(p_push.stdout)
        self.assertTrue(pushed["ok"])
        self.assertEqual(wt.repo_status(self.repo, env=self.env)["ahead_origin"], 0)

        # Simulate another clone pushing to bare origin so repo is behind_origin=1
        other = os.path.join(self.tmp, "other-clone")
        git(self.tmp, "clone", "-b", "main", bare, other)
        git(other, "config", "user.name", "Other")
        git(other, "config", "user.email", "other@example.com")
        with open(os.path.join(other, "remote_only.txt"), "w", encoding="utf-8") as f:
            f.write("remote\n")
        git(other, "add", "remote_only.txt")
        git(other, "commit", "-m", "remote commit")
        git(other, "push", "origin", "main")
        git(self.repo, "fetch", "origin")
        self.assertEqual(wt.repo_status(self.repo, env=self.env)["behind_origin"], 1)


    def test_a_push_a_pre_push_hook_refuses_says_what_the_hook_said(self):
        bare = os.path.join(self.tmp, "remote.git")
        git(self.tmp, "init", "--bare", "-b", "main", bare)
        git(self.repo, "remote", "add", "origin", bare)
        hooks = os.path.join(self.tmp, "hooks")
        os.mkdir(hooks)
        git(self.repo, "config", "core.hooksPath", hooks)
        hook = os.path.join(hooks, "pre-push")
        with open(hook, "w", encoding="utf-8") as f:
            f.write("#!/bin/sh\necho 'pre-push: the checks failed; nothing was pushed.' >&2\nexit 1\n")
        os.chmod(hook, 0o755)
        with self.assertRaises(wt.WorktreeError) as ctx:
            wt.push_repo(self.repo, env=self.env)
        self.assertEqual(ctx.exception.code, "push_failed")
        self.assertEqual(ctx.exception.message, "pre-push: the checks failed; nothing was pushed.")

    def test_a_streamed_push_names_the_hook_copies_its_output_and_counts_the_commits(self):
        bare = os.path.join(self.tmp, "remote.git")
        git(self.tmp, "init", "--bare", "-b", "main", bare)
        git(self.repo, "remote", "add", "origin", bare)
        wt.push_repo(self.repo, env=self.env)
        before = git(self.repo, "rev-parse", "--short", "HEAD")
        for name in ("a.txt", "b.txt"):
            with open(os.path.join(self.repo, name), "w", encoding="utf-8") as f:
                f.write(name)
            git(self.repo, "add", name)
            git(self.repo, "commit", "-m", "add " + name)
        hooks = os.path.join(self.repo, "hooks")
        os.mkdir(hooks)
        git(self.repo, "config", "core.hooksPath", "hooks")
        with open(os.path.join(hooks, "pre-push"), "w", encoding="utf-8") as f:
            f.write("#!/bin/sh\necho 'ok  test_a.py'\n")
        os.chmod(os.path.join(hooks, "pre-push"), 0o755)
        git(self.repo, "add", "hooks")
        git(self.repo, "commit", "-m", "add hook")
        p = run_wt(["push", self.repo, "--stream"], self.env, check=True)
        res = json.loads(p.stdout)
        self.assertEqual((res["commits"], res["from"], res["hook"]), (3, before, os.path.join("hooks", "pre-push")))
        lines = p.stderr.splitlines()
        self.assertEqual(lines[0], "swarmbox: running the pre-push hook hooks/pre-push")
        self.assertIn("ok  test_a.py", lines[1:])
        self.assertIn("   %s..%s main -> main" % (before, res["head"]), lines, "git's own line for the ref, not porcelain")
        self.assertFalse([ln for ln in lines if "\t" in ln or ln == "Done"], "no porcelain line reaches the log")
        self.assertFalse(res["up_to_date"])

    def commit_pushed_elsewhere(self, bare):
        """A commit the remote already has while this clone's view of the upstream is one behind: it was pushed from elsewhere."""
        git(self.tmp, "init", "--bare", "-b", "main", bare)
        git(self.repo, "remote", "add", "origin", bare)
        wt.push_repo(self.repo, env=self.env)
        with open(os.path.join(self.repo, "c.txt"), "w", encoding="utf-8") as f:
            f.write("c")
        git(self.repo, "add", "c.txt")
        git(self.repo, "commit", "-m", "add c")
        git(self.repo, "push", "-q", "origin", "main")
        git(self.repo, "update-ref", "refs/remotes/origin/main", "HEAD~1")
        self.assertEqual(wt.repo_status(self.repo, env=self.env)["ahead_origin"], 1)

    def test_a_push_the_upstream_already_had_says_nothing_was_sent_though_the_branch_looked_ahead(self):
        self.commit_pushed_elsewhere(os.path.join(self.tmp, "remote.git"))
        for argv in (["push", self.repo, "--stream"], ["push", self.repo]):
            p = run_wt(argv, self.env, check=True)
            res = json.loads(p.stdout)
            self.assertEqual((res["commits"], res["from"], res["up_to_date"]), (0, "", True), argv)
            self.assertEqual(wt.repo_status(self.repo, env=self.env)["ahead_origin"], 0, "and the branch is level with it after")
        self.assertIn(" = [up to date] main -> main", run_wt(["push", self.repo, "--stream"], self.env, check=True).stderr.splitlines())

    def test_a_push_the_remote_rejects_says_why_in_git_s_own_words(self):
        bare = os.path.join(self.tmp, "remote.git")
        self.commit_pushed_elsewhere(bare)
        other = os.path.join(self.tmp, "other-clone")
        git(self.tmp, "clone", "-q", "-b", "main", bare, other)
        git(other, "config", "user.name", "Other")
        git(other, "config", "user.email", "other@example.com")
        git(other, "commit", "-q", "--allow-empty", "-m", "remote commit")
        git(other, "push", "-q", "origin", "main")
        git(self.repo, "commit", "-q", "--allow-empty", "-m", "local commit")
        for stream in (True, False):
            with self.assertRaises(wt.WorktreeError) as ctx:
                wt.push_repo(self.repo, env=self.env, stream=stream)
            self.assertEqual((ctx.exception.code, ctx.exception.message), ("push_failed", "! [rejected] main -> main (fetch first)"))

    def test_a_new_branch_counts_the_commits_no_branch_of_the_remote_has(self):
        self.commit_pushed_elsewhere(os.path.join(self.tmp, "remote.git"))
        git(self.repo, "fetch", "-q", "origin")
        git(self.repo, "checkout", "-q", "-b", "feat")
        git(self.repo, "commit", "-q", "--allow-empty", "-m", "f1")
        git(self.repo, "commit", "-q", "--allow-empty", "-m", "f2")
        res = wt.push_repo(self.repo, env=self.env, stream=True)
        self.assertEqual((res["commits"], res["up_to_date"], res["upstream"]), (2, False, "origin/feat"))


def _gone(pid, timeout=5.0):
    """Whether process pid has ended (a zombie waiting for its reaper counts as ended)."""
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        try:
            with open("/proc/%d/stat" % pid) as f:
                if f.read().rsplit(")", 1)[1].split()[0] == "Z":
                    return True
        except (OSError, IndexError):
            return True
        time.sleep(0.05)
    return False


class Interrupts(WorktreeCase):
    """Ctrl-C and SIGTERM during a streamed push or a verify: what the command started ends with it, and one line says so."""

    def wait_for(self, path, p):
        deadline = time.monotonic() + 20
        while time.monotonic() < deadline:
            try:
                with open(path) as f:
                    return int(f.read().split()[0])
            except (OSError, IndexError, ValueError):
                pass
            if p.poll() is not None:
                self.fail("the command ended first: %r" % (p.communicate(),))
            time.sleep(0.05)
        self.fail("%s never appeared" % path)

    def interrupt(self, argv, pids, signo, **extra):
        """Run the real program; once it started its child (every file of pids written), send signo to the program alone."""
        p = subprocess.Popen([sys.executable, WT_SCRIPT, *argv], env=dict(self.env, **extra), stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                             text=True)
        self.addCleanup(lambda: p.poll() is None and p.kill())
        started = [self.wait_for(path, p) for path in pids]
        p.send_signal(signo)
        out, err = p.communicate(timeout=20)
        return p.returncode, out, err, started

    def test_a_streamed_push_stops_git_and_its_hook(self):
        bare = os.path.join(self.tmp, "remote.git")
        git(self.tmp, "init", "--bare", "-b", "main", bare)
        git(self.repo, "remote", "add", "origin", bare)
        real_git = shutil.which("git")
        fake_bin = os.path.join(self.tmp, "fake-bin")
        os.makedirs(fake_bin)
        with open(os.path.join(fake_bin, "git"), "w", encoding="utf-8") as f:
            # push: a "hook" that sleeps in the background, and git waiting on it; anything else is the real git
            f.write('#!/bin/sh\nif [ "$1" = push ]; then\n  sleep 60 & echo $! > "$PIDS.hook"\n  echo $$ > "$PIDS.git"\n'
                    '  wait\n  exit 0\nfi\nexec %s "$@"\n' % real_git)
        os.chmod(os.path.join(fake_bin, "git"), 0o755)
        self.env["PATH"] = fake_bin + os.pathsep + self.env["PATH"]
        for signo, status in ((signal.SIGINT, 130), (signal.SIGTERM, 143)):
            base = os.path.join(self.tmp, "pids-%d" % signo)
            rc, out, err, started = self.interrupt(["push", self.repo, "--stream"], [base + ".git", base + ".hook"], signo,
                                                   PIDS=base)
            self.assertEqual(rc, status, err)
            self.assertEqual(out, "")
            self.assertEqual(err.splitlines(), ["swarmbox-worktree: push stopped: git and its pre-push hook were ended; nothing "
                                                "was pushed unless git said so above"])
            for pid in started:
                self.assertTrue(_gone(pid), "pid %d still runs after %s" % (pid, signo))

    def test_verify_stops_its_test_command(self):
        pidfile = os.path.join(self.tmp, "test.pid")
        rc, out, err, started = self.interrupt(["verify", self.repo, "--cmd", "sleep 60 & echo $! > %s; wait" % pidfile],
                                               [pidfile], signal.SIGINT)
        self.assertEqual((rc, out), (130, ""))
        self.assertNotIn("Traceback", err)
        self.assertTrue(err.startswith("swarmbox-worktree: verify stopped: the test command"), err)
        self.assertTrue(_gone(started[0]))


class CliErrors(WorktreeCase):
    """The modes a person reads say an error in a line on stderr; the JSON modes keep their JSON; a usage error points to --help."""

    def test_human_modes_say_errors_on_stderr_and_json_modes_keep_json(self):
        for argv in (["recap", "--since", "x", "--text"], ["cleanup", "--days", "x", "--table"], ["guard", "a", "b", "--shell"]):
            r = run_wt(argv, self.env)
            self.assertEqual(r.returncode, 2, argv)
            self.assertEqual(r.stdout, "", argv)
            self.assertTrue(r.stderr.startswith("swarmbox-worktree: "), (argv, r.stderr))
        r = run_wt(["recap", "--since", "x"], self.env)
        self.assertEqual((r.returncode, json.loads(r.stdout)["err"], r.stderr), (2, "bad_arg", ""))

    def test_a_usage_error_points_to_help(self):
        for argv in ([], ["frob"], ["list", "--bogus"]):
            r = run_wt(argv, self.env)
            self.assertEqual((r.returncode, json.loads(r.stdout)["err"]), (2, "usage"), argv)
            self.assertEqual(r.stderr, "try: swarmbox-worktree --help\n", argv)


class TabAgentKind(unittest.TestCase):
    """Which agent a `swarmbox-tabs list` row runs, for the collision check."""

    def test_the_agent_label_counts_while_the_foreground_is_not_a_shell(self):
        # An agent the process name does not tell (OpenCode through node) is still found by its label.
        self.assertEqual(wt._tab_agent_kind({"tab": "t1", "cmd": "node", "agent": "opencode"}), "opencode")
        self.assertEqual(wt._tab_agent_kind({"tab": "t1", "cmd": "2.1.332", "agent": "antigravity"}), "agy")

    def test_a_label_on_a_plain_shell_is_not_an_agent(self):
        self.assertEqual(wt._tab_agent_kind({"tab": "t1", "cmd": "bash", "agent": "claude"}), "")
        self.assertEqual(wt._tab_agent_kind({"tab": "t1", "cmd": "-bash", "agent": "claude"}), "")

    def test_status_and_command_still_win(self):
        self.assertEqual(wt._tab_agent_kind({"tab": "t1", "cmd": "node", "status": {"app": "claude-code"}}), "claude")
        self.assertEqual(wt._tab_agent_kind({"tab": "t1", "cmd": "agy"}), "agy")
        self.assertEqual(wt._tab_agent_kind({"tab": "t1", "cmd": "node", "name": "claude-2"}), "")


class WorktreeOpsPrompts(unittest.TestCase):
    """Agent terminal handoff prompts (container/web/herdr/agent-language.mjs, in English here; the other languages are in
    test_agent_language.py)."""

    def test_prompts_are_project_agnostic(self):
        ops_path = os.path.join(ROOT, "container", "web", "herdr", "agent-language.mjs")
        script = (
            f"import {{ buildVerifyHandoffPrompt, buildCommitPrompt, buildResolveConflictPrompt }} "
            f"from {json.dumps('file://' + ops_path)};\n"
            "console.log(JSON.stringify({\n"
            "  verifyPush: buildVerifyHandoffPrompt({ mergedBranches: ['sb/wt-1'], base: 'develop', push: true }, 'npm test', 'en-US'),\n"
            "  verifyNoPush: buildVerifyHandoffPrompt({ mergedBranches: ['a', 'b'], commitsSummary: ['c1'], files: ['f1.js'], push: false }, '', 'en-US'),\n"
            "  verifyLocal: buildVerifyHandoffPrompt({ push: false }, 'pytest', 'en-US'),\n"
            "  commitMain: buildCommitPrompt('main', 'en-US'),\n"
            "  commitWt: buildCommitPrompt('worktree', 'en-US'),\n"
            "  resolve: buildResolveConflictPrompt('develop', 'en-US'),\n"
            "}));\n"
        )
        r = subprocess.run(
            ["node", "--input-type=module", "-e", script],
            capture_output=True, text=True, check=True,
        )
        out = json.loads(r.stdout)
        origin = "[UI action] "
        for key, text in out.items():
            self.assertTrue(text.startswith(origin), key)
            body = text[len(origin):]
            self.assertNotIn("dev/check.sh", body, key)
            self.assertNotIn("swarmbox", body.lower(), key)
        self.assertIn("Merged branch sb/wt-1 into develop.", out["verifyPush"])
        self.assertIn("`npm test`", out["verifyPush"])
        self.assertIn("push develop to origin", out["verifyPush"])
        self.assertIn("Merged branches a, b into main.", out["verifyNoPush"])
        self.assertIn("Do not push yet", out["verifyNoPush"])
        self.assertIn("Local commits on main are ready for verification.", out["verifyLocal"])
        self.assertIn("`pytest`", out["verifyLocal"])
        self.assertIn("clean git commit", out["commitMain"])
        self.assertIn("clean git commit", out["commitWt"])
        self.assertIn("git merge develop", out["resolve"])


class QueuedCommitAndMerge(unittest.TestCase):
    """Commit & merge: worktree-ops.mjs merges a worktree once its agent ends a turn with it committed."""

    def run_hub(self, statuses):
        """Queues a merge for tab t1, ends one turn per status in `statuses`; returns what each turn did."""
        ops_path = os.path.join(ROOT, "container", "web", "herdr", "worktree-ops.mjs")
        script = (
            f"import {{ createWorktreeHub }} from {json.dumps('file://' + ops_path)};\n"
            f"const statuses = {json.dumps(statuses)};\n"
            "const toasts = []; const prompts = []; let merges = 0;\n"
            "const hub = createWorktreeHub({ hc: {}, eventClients: new Set(), buildSnapshot: () => ({}),\n"
            "  runWt: async () => statuses.shift(), broadcast: (m) => toasts.push(m),\n"
            "  typePrompt: async (tid, text) => prompts.push([tid, text]) });\n"
            "hub.queueMergeAfterCommit('t1', '/wt/a', async () => { merges += 1; });\n"
            "const turns = []; const n = statuses.length;\n"
            "for (let i = 0; i < n; i += 1) turns.push(await hub.onAgentTurnEnded('t1'));\n"
            "turns.push(await hub.onAgentTurnEnded('t1'));\n"
            "console.log(JSON.stringify({ turns, merges, toasts, prompts, queued: hub.isMergeQueued('t1') }));\n"
        )
        r = subprocess.run(["node", "--input-type=module", "-e", script], capture_output=True, text=True, check=True)
        return json.loads(r.stdout)

    def test_waits_while_dirty_then_merges_once_committed(self):
        dirty = {"dirty": True, "ahead": 0, "can_merge": True, "branch": "sb/wt-1", "base": "main"}
        clean = {"dirty": False, "ahead": 2, "can_merge": True, "main_dirty": False, "branch": "sb/wt-1", "base": "main"}
        out = self.run_hub([dirty, clean])
        self.assertEqual(out["turns"], ["waiting", "merged", None])
        self.assertEqual(out["merges"], 1)
        self.assertFalse(out["queued"])
        self.assertEqual(out["toasts"], [{"type": "toast", "kind": "ok", "message": "Committed and merged sb/wt-1 into main"}])

    def test_a_conflict_asks_the_agent_once_then_gives_up(self):
        conflict = {"dirty": False, "ahead": 1, "can_merge": False, "branch": "sb/wt-1", "base": "main"}
        out = self.run_hub([conflict, conflict])
        self.assertEqual(out["turns"], ["resolving", "conflict", None])
        self.assertEqual(out["merges"], 0)
        self.assertEqual(len(out["prompts"]), 1)
        self.assertIn("git merge main", out["prompts"][0][1])
        self.assertEqual(out["toasts"][-1]["kind"], "error")

    def test_a_dirty_base_stops_without_merging(self):
        st = {"dirty": False, "ahead": 1, "can_merge": True, "main_dirty": True, "branch": "sb/wt-1", "base": "main"}
        out = self.run_hub([st])
        self.assertEqual(out["turns"], ["main_dirty", None])
        self.assertEqual(out["merges"], 0)
        self.assertIn("main has uncommitted changes", out["toasts"][0]["message"])

    def test_a_branch_already_in_the_upstream_stops_without_merging(self):
        st = {"dirty": False, "ahead": 1, "can_merge": True, "main_dirty": False, "landed_upstream": True,
              "base_upstream": "origin/main", "branch": "sb/wt-1", "base": "main"}
        out = self.run_hub([st])
        self.assertEqual(out["turns"], ["landed_upstream", None])
        self.assertEqual(out["merges"], 0)
        self.assertIn("already in origin/main", out["toasts"][0]["message"])


class RepoAgentsElsewhere(unittest.TestCase):
    """The worktree check (worktree-ops.mjs) names, for the main checkout, the agents in the repository's worktrees, so a new agent
    defaults to a worktree of its own."""

    def test_an_agent_in_a_worktree_counts_for_the_main_folder_only_and_one_in_another_repo_never(self):
        tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, tmp, True)
        repo = os.path.join(tmp, "shop")
        other = os.path.join(tmp, "blog")
        for d in (repo, other):
            os.makedirs(d)
            git(d, "init", "-q", "-b", "main")
            git(d, "commit", "-q", "--allow-empty", "-m", "init")
        wt_path = os.path.join(tmp, "wt-1")
        git(repo, "worktree", "add", "-q", "-b", "sb/wt-1", wt_path)
        ops_path = os.path.join(ROOT, "container", "web", "herdr", "worktree-ops.mjs")
        script = (
            f"import {{ createWorktreeHub }} from {json.dumps('file://' + ops_path)};\n"
            f"const repo = {json.dumps(repo)}, wt = {json.dumps(wt_path)}, other = {json.dumps(other)};\n"
            "const inspect = { [repo]: { is_git: true, repo_root: repo, repo_name: 'shop', worktree_path: repo, branch: 'main' },\n"
            "  [wt]: { is_git: true, is_worktree: true, repo_root: repo, repo_name: 'shop', worktree_path: wt, branch: 'sb/wt-1' } };\n"
            "const hub = createWorktreeHub({ hc: {}, eventClients: new Set(), buildSnapshot: () => ({}), broadcast() {},\n"
            "  runWt: async (args) => inspect[args[1]], typePrompt: async () => {} });\n"
            "const agent = (address, cwd) => ({ address, name: address, foreground: { name: 'claude', cwd } });\n"
            "const shell = { address: 't9', name: 't9', foreground: { name: 'bash', cwd: wt } };\n"
            "const names = (info) => [info.collision && info.collision.active_tabs.map((x) => x.address), info.repo_agents.map((x) => x.address)];\n"
            "const fromMain = await hub.inspectWorkingTreeForCwd(repo, [agent('t1', wt), agent('t2', other), shell]);\n"
            "const fromWt = await hub.inspectWorkingTreeForCwd(wt, [agent('t3', repo), agent('t1', wt)]);\n"
            "console.log(JSON.stringify({ fromMain: names(fromMain), fromWt: names(fromWt) }));\n"
        )
        env = {**os.environ, "HOME": tmp, "XDG_CONFIG_HOME": os.path.join(tmp, "cfg"), "XDG_STATE_HOME": os.path.join(tmp, "state")}
        r = subprocess.run(["node", "--input-type=module", "-e", script], capture_output=True, text=True, env=env, timeout=30)
        self.assertEqual(r.returncode, 0, r.stderr)
        out = json.loads(r.stdout)
        self.assertEqual(out["fromMain"], [None, ["t1"]])
        self.assertEqual(out["fromWt"], [["t1"], []])


if __name__ == "__main__":
    unittest.main()
