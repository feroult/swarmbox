"""The worktree flows at their edges (container/scripts/swarmbox-worktree.py and the Studio side that words them), each in a throwaway
repository under mktemp: no work is lost (cleanup, Undo after merge --clean, sync, Discard, a refusing merge hook), the state is true
(a detached source or worktree, a base that is gone, a squash that landed, a base checked out elsewhere) and git's words are worded.

Run: python3 tests/fast/test_worktree_edges.py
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
from helpers import ROOT  # noqa: E402
from test_worktree import WorktreeCase, git, run_wt, wt  # noqa: E402

HERDR = os.path.join(ROOT, "container", "web", "herdr")
APP = os.path.join(HERDR, "public", "app")


class EdgeCase(WorktreeCase):
    def setUp(self):
        super().setUp()
        tabs = os.path.join(self.tmp, "fake-tabs")
        with open(tabs, "w", encoding="utf-8") as f:
            f.write("#!/bin/sh\n[ \"$1\" = list ] && echo '[]'\n")
        os.chmod(tabs, 0o755)
        self.env["SWARMBOX_TEST_TABS_BIN"] = tabs      # never the box's own swarmbox-tabs

    def commit(self, path, name, text="x\n"):
        with open(os.path.join(path, name), "w", encoding="utf-8") as f:
            f.write(text)
        git(path, "add", name)
        git(path, "commit", "-q", "--no-verify", "-m", name)     # the hooks of a repository are shared by its worktrees
        return git(path, "rev-parse", "HEAD")

    def branches(self):
        return git(self.repo, "for-each-ref", "--format=%(refname:short)", "refs/heads/").split()

    def raises(self, code, fn, *a, **kw):
        with self.assertRaises(wt.WorktreeError) as ctx:
            fn(*a, **kw)
        self.assertEqual(ctx.exception.code, code, ctx.exception.message)
        return ctx.exception


class NoWorkIsLost(EdgeCase):
    def test_cleanup_holds_a_detached_worktree_whose_commits_are_on_no_branch(self):
        made = wt.create_worktree(self.repo, env=self.env)
        git(made["path"], "checkout", "-q", "--detach")
        self.commit(made["path"], "orphan.py")
        later = time.time() + 30 * 86400
        res = wt.cleanup_worktrees(env=self.env, cwd=self.repo, now=later)
        it = [i for i in res["items"] if i["path"] == made["path"]][0]
        self.assertEqual((it["stale"], it["candidate"], it["keeps_branch"]), (True, False, False))
        self.assertIn("1 commit on no branch", it["held"])
        self.assertNotIn("its branch is kept", wt.format_cleanup(res))
        wt.cleanup_worktrees(apply=True, env=self.env, cwd=self.repo, now=later)
        self.assertTrue(os.path.isdir(made["path"]), "the commit on no branch is still there")

    def test_undo_after_merge_clean_puts_the_branch_back_before_main_lets_go(self):
        made = wt.create_worktree(self.repo, env=self.env)
        tip = self.commit(made["path"], "feature.py")
        pre = git(self.repo, "rev-parse", "HEAD")
        wt.merge_worktree(made["path"], clean=True, env=self.env)
        self.assertNotIn(made["branch"], self.branches())
        res = wt.undo_merge(self.repo, env=self.env)
        self.assertEqual(res["restored_branch"], made["branch"])
        self.assertEqual(git(self.repo, "rev-parse", made["branch"]), tip)
        self.assertEqual(git(self.repo, "rev-parse", "HEAD"), pre)

    def test_sync_refuses_while_the_users_rebase_is_stopped_and_leaves_it_alone(self):
        made = wt.create_worktree(self.repo, env=self.env)
        self.commit(made["path"], "one.py")
        self.commit(made["path"], "two.py")
        self.commit(self.repo, "main.py")
        env = {**os.environ, "GIT_SEQUENCE_EDITOR": "sed -i 1s/^pick/edit/", "GIT_CONFIG_GLOBAL": "/dev/null",
               "GIT_COMMITTER_NAME": "T", "GIT_COMMITTER_EMAIL": "t@example.com"}
        subprocess.run(["git", "rebase", "-q", "-i", "HEAD~1"], cwd=made["path"], env=env, check=True, capture_output=True)
        e = self.raises("operation_in_progress", wt.sync_worktree, made["path"], env=self.env)  # sync would commit into it
        self.assertEqual(e.extra["operation"], "rebase")
        self.assertTrue(os.path.isdir(git(made["path"], "rev-parse", "--path-format=absolute", "--git-path", "rebase-merge")),
                        "the user's rebase is still in progress")

    def test_a_refusing_merge_hook_leaves_main_where_it_was_and_is_named(self):
        hooks = os.path.join(self.repo, ".git", "hooks")
        os.makedirs(hooks, exist_ok=True)
        for name in ("pre-commit", "pre-merge-commit"):
            with open(os.path.join(hooks, name), "w", encoding="utf-8") as f:
                f.write("#!/bin/sh\necho 'checking style'\necho 'lint: 2 errors in app.py' >&2\nexit 1\n")
            os.chmod(os.path.join(hooks, name), 0o755)
        for squash in (True, False):
            made = wt.create_worktree(self.repo, env=self.env)
            self.commit(made["path"], "f%d.py" % squash)
            if not squash:
                os.unlink(os.path.join(hooks, "pre-commit"))
                self.commit(self.repo, "main.py")       # no fast-forward: a real merge commit, which runs pre-merge-commit
            pre = git(self.repo, "rev-parse", "HEAD")
            e = self.raises("merge_hook_failed", wt.merge_worktree, made["path"], squash=squash, env=self.env)
            self.assertIn("pre-commit" if squash else "pre-merge-commit", e.extra["hook"])
            self.assertEqual(e.extra["line"], "lint: 2 errors in app.py")
            self.assertEqual(git(self.repo, "rev-parse", "HEAD"), pre)
            self.assertEqual(git(self.repo, "status", "--porcelain"), "", "no staged squash, no half merge")


class TheStateIsTrue(EdgeCase):
    def test_a_detached_source_stores_a_real_base_and_an_old_head_record_reads_as_its_commit(self):
        git(self.repo, "checkout", "-q", "--detach")
        self.assertEqual(wt.create_worktree(self.repo, env=self.env)["base"], "main")
        git(self.repo, "branch", "-q", "-m", "main", "trunk")
        start = git(self.repo, "rev-parse", "HEAD")
        made = wt.create_worktree(self.repo, env=self.env)
        self.assertEqual(made["base"], start)
        meta = os.path.join(wt.worktree_root(self.env), ".meta", made["id"] + ".json")
        with open(meta, encoding="utf-8") as f:
            rec = json.load(f)
        with open(meta, "w", encoding="utf-8") as f:
            json.dump({**rec, "base": "HEAD"}, f)       # what an older box stored
        self.commit(made["path"], "a.py")
        st = wt.status_worktree(made["path"], env=self.env)
        self.assertEqual((st["base"], st["ahead"]), (start, 1))

    def test_a_missing_base_is_said_and_never_read_as_empty(self):
        git(self.repo, "branch", "-q", "feature")
        made = wt.create_worktree(self.repo, base="feature", env=self.env)
        git(self.repo, "branch", "-q", "-D", "feature")
        st = wt.status_worktree(made["path"], env=self.env)
        self.assertEqual((st["base_missing"], st["empty"], st["can_merge"], st["merge_block"]["code"]),
                         (True, False, False, "base_missing"))
        self.raises("base_missing", wt.diff_worktree, made["path"], env=self.env)
        self.raises("base_missing", wt.remove_worktree, made["path"], env=self.env)
        self.assertTrue(os.path.isdir(made["path"]))

    def test_a_squash_that_landed_is_not_ahead_and_squash_clean_ends_to_end(self):
        kept = wt.create_worktree(self.repo, env=self.env)
        self.commit(kept["path"], "kept.py")
        wt.merge_worktree(kept["path"], squash=True, env=self.env)
        st = wt.status_worktree(kept["path"], env=self.env)
        self.assertEqual((st["ahead"], st["landed"]), (0, True))
        made = wt.create_worktree(self.repo, env=self.env)
        self.commit(made["path"], "gone.py")
        res = wt.merge_worktree(made["path"], squash=True, clean=True, env=self.env)
        self.assertEqual((res["strategy"], res["cleaned"], res["clean_error"]), ("squash", True, None))
        self.assertFalse(os.path.exists(made["path"]))
        self.assertNotIn(made["branch"], self.branches())

    def test_a_base_checked_out_in_another_worktree_blocks_merge_and_names_it(self):
        git(self.repo, "branch", "-q", "dev")
        holder = os.path.join(self.tmp, "dev-checkout")
        git(self.repo, "worktree", "add", "-q", holder, "dev")
        made = wt.create_worktree(self.repo, base="dev", env=self.env)
        self.commit(made["path"], "f.py")
        st = wt.status_worktree(made["path"], env=self.env)
        self.assertFalse(st["can_merge"])
        self.assertEqual(st["merge_block"], {"code": "base_checked_out_elsewhere", "base": "dev", "worktree": os.path.realpath(holder)})
        self.assertEqual(st["conflict_files"], [])
        e = self.raises("base_checked_out_elsewhere", wt.merge_worktree, made["path"], env=self.env)
        self.assertEqual(e.extra["worktree"], os.path.realpath(holder))

    def test_a_detached_worktree_offers_no_merge(self):
        made = wt.create_worktree(self.repo, env=self.env)
        git(made["path"], "checkout", "-q", "--detach")
        sha = self.commit(made["path"], "d.py")
        st = wt.status_worktree(made["path"], env=self.env)
        self.assertEqual((st["branch"], st["can_merge"], st["merge_block"]), ("", False, {"code": "detached_head", "head": sha[:len(st["head"])]}))


class GitWordsAreWorded(EdgeCase):
    def test_a_refused_ref_name_is_its_own_code_and_never_a_hint_line(self):
        e = self.raises("invalid_branch_name", wt._git, self.repo, "branch", "a..b")
        self.assertTrue(e.message.startswith("fatal:"), e.message)

    def test_a_worktree_with_submodules_gets_its_own_code_and_merge_clean_still_merges(self):
        lib = os.path.join(self.tmp, "lib")
        os.makedirs(lib)
        git(lib, "init", "-q", "-b", "main")
        self.commit(lib, "lib.py")
        made = wt.create_worktree(self.repo, env=self.env)
        git(made["path"], "-c", "protocol.file.allow=always", "submodule", "add", "-q", lib, "lib")
        git(made["path"], "commit", "-q", "-m", "add lib")
        res = wt.merge_worktree(made["path"], clean=True, env=self.env)
        self.assertEqual((res["cleaned"], res["clean_error"]["err"]), (False, "worktree_has_submodules"))
        self.assertIn("submodule deinit", res["clean_error"]["msg"])
        self.assertTrue(os.path.isdir(made["path"]))

    def test_remove_and_cleanup_forget_a_folder_deleted_by_hand_and_offer_its_merged_branch(self):
        made = wt.create_worktree(self.repo, env=self.env)
        self.commit(made["path"], "f.py")
        wt.merge_worktree(made["path"], env=self.env)
        shutil.rmtree(made["path"])
        res = wt.cleanup_worktrees(env=self.env, cwd=self.repo)
        it = [i for i in res["items"] if i["branch"] == made["branch"]]
        self.assertEqual([(i["kind"], i["candidate"]) for i in it], [("branch", True)])
        other = wt.create_worktree(self.repo, env=self.env)
        shutil.rmtree(other["path"])
        self.assertEqual(wt.remove_worktree(other["path"], env=self.env)["pruned"], True)
        self.assertNotIn(other["path"], git(self.repo, "worktree", "list"))


# The Studio side under node, with no page drawn: a fake document that keeps every element it made, and a fetch that answers from
# globalThis.reply and records each call.
class MainIsHeldOnlyByItsWork(EdgeCase):
    """Only a change git tracks holds the main checkout: an untracked file stays put through a merge, a pull, a push and an undo
    (unless one would write over it), and an agent's own worktrees inside the repository are not even an untracked file."""

    def test_worktrees_nested_in_main_are_nobodys_uncommitted_work(self):
        made = wt.create_worktree(self.repo, env=self.env)
        self.commit(made["path"], "feature.py")
        git(self.repo, "worktree", "add", "-q", "-b", "agent-a", os.path.join(self.repo, ".claude", "worktrees", "agent-a"))
        os.makedirs(os.path.join(self.repo, "notes"))
        git(self.repo, "worktree", "add", "-q", "-b", "agent-b", os.path.join(self.repo, "notes", "agent-b"))
        with open(os.path.join(self.repo, "notes", "todo.txt"), "w", encoding="utf-8") as f:
            f.write("mine\n")                                 # a folder with a worktree and a file of its own is still work
        st = wt.status_worktree(made["path"], env=self.env)
        self.assertEqual((st["main_dirty"], st["main_untracked_count"]), (False, 1))
        rs = wt.repo_status(self.repo, env=self.env)
        self.assertEqual((rs["dirty"], rs["untracked_count"]), (False, 1))
        self.assertEqual(wt.merge_worktree(made["path"], env=self.env)["strategy"], "fast-forward")
        self.assertTrue(os.path.isfile(os.path.join(self.repo, "notes", "todo.txt")))

    def test_an_untracked_file_is_refused_only_where_the_merge_or_undo_would_write(self):
        made = wt.create_worktree(self.repo, env=self.env)
        self.commit(made["path"], "feature.py", "theirs\n")
        with open(os.path.join(self.repo, "feature.py"), "w", encoding="utf-8") as f:
            f.write("mine\n")
        pre = git(self.repo, "rev-parse", "HEAD")
        e = self.raises("untracked_in_the_way", wt.merge_worktree, made["path"], env=self.env)
        self.assertEqual(e.extra["files"], ["feature.py"])
        self.assertEqual(git(self.repo, "rev-parse", "HEAD"), pre)
        os.rename(os.path.join(self.repo, "feature.py"), os.path.join(self.repo, "scratch.txt"))
        git(made["path"], "rm", "-q", "app.py")
        git(made["path"], "commit", "-q", "--no-verify", "-m", "drop app")
        wt.merge_worktree(made["path"], env=self.env)
        with open(os.path.join(self.repo, "app.py"), "w", encoding="utf-8") as f:
            f.write("new\n")                                  # made after the merge deleted it: undo would bring the old back
        self.assertTrue(wt.repo_status(self.repo, env=self.env)["can_undo_merge"])
        e = self.raises("untracked_in_the_way", wt.undo_merge, self.repo, env=self.env)
        self.assertEqual(e.extra["files"], ["app.py"])
        os.unlink(os.path.join(self.repo, "app.py"))
        self.assertEqual(wt.undo_merge(self.repo, env=self.env)["restored_sha"], pre)
        with open(os.path.join(self.repo, "scratch.txt"), encoding="utf-8") as f:
            self.assertEqual(f.read(), "mine\n")


class MainFollowsItsUpstream(EdgeCase):
    """A branch merged upstream (a pull request) while main here is behind: the box fetches, says it landed there, and pulls main
    by fast-forward in place of a merge that would fork main from origin."""

    def setUp(self):
        super().setUp()
        self.bare = os.path.join(self.tmp, "origin.git")
        git(self.tmp, "init", "-q", "--bare", "-b", "main", self.bare)
        git(self.repo, "remote", "add", "origin", self.bare)
        git(self.repo, "push", "-q", "-u", "origin", "main")
        self.other = os.path.join(self.tmp, "other")             # another machine, or GitHub merging a pull request
        git(self.tmp, "clone", "-q", self.bare, self.other)

    def land_upstream(self, branch):
        """Squash-merge branch (pushed to origin) into origin's main, as a pull request does, and delete it there."""
        git(self.other, "fetch", "-q", "origin")
        git(self.other, "merge", "-q", "--squash", "origin/" + branch)
        git(self.other, "-c", "user.name=T", "-c", "user.email=t@example.com", "commit", "-q", "--no-verify", "-m", "PR")
        git(self.other, "push", "-q", "origin", "main", ":" + branch)

    def test_a_branch_merged_by_pull_request_is_said_and_pulling_main_lands_it(self):
        made = wt.create_worktree(self.repo, env=self.env)
        self.commit(made["path"], "feature.py")
        git(made["path"], "push", "-q", "origin", "HEAD:refs/heads/" + made["branch"])
        self.land_upstream(made["branch"])
        self.assertFalse(wt.status_worktree(made["path"], env=self.env)["landed_upstream"], "not known before a fetch")
        self.assertEqual(run_wt(["fetch", self.repo], self.env, check=True).stdout.count('"changed": true'), 1)
        st = wt.status_worktree(made["path"], env=self.env)
        self.assertEqual((st["ahead"], st["landed_upstream"], st["base_upstream"], st["main_behind_origin"]),
                         (1, True, "origin/main", 1))
        self.raises("landed_upstream", wt.merge_worktree, made["path"], env=self.env)
        res = wt.pull_repo(self.repo, env=self.env)
        self.assertEqual((res["commits"], res["up_to_date"]), (1, False))
        st = wt.status_worktree(made["path"], env=self.env)
        self.assertEqual((st["ahead"], st["landed"], st["landed_upstream"]), (0, True, False))
        self.assertTrue(wt.pull_repo(self.repo, env=self.env)["up_to_date"])

    def test_a_branch_merged_by_pull_request_is_removed_without_force_while_main_here_is_behind(self):
        made = wt.create_worktree(self.repo, env=self.env)
        self.commit(made["path"], "feature.py")
        git(made["path"], "push", "-q", "origin", "HEAD:refs/heads/" + made["branch"])
        self.raises("unmerged_commits", wt.remove_worktree, made["path"], env=self.env)
        self.land_upstream(made["branch"])
        run_wt(["fetch", self.repo], self.env, check=True)
        res = wt.remove_worktree(made["path"], env=self.env)
        self.assertEqual((os.path.isdir(made["path"]), res["branch_deleted"]), (False, True))

    def test_pull_refuses_a_main_with_commits_of_its_own_and_a_main_without_upstream(self):
        self.commit(self.other, "theirs.py")
        git(self.other, "push", "-q", "origin", "main")
        self.commit(self.repo, "mine.py")
        pre = git(self.repo, "rev-parse", "HEAD")
        e = self.raises("diverged", wt.pull_repo, self.repo, env=self.env)
        self.assertEqual((e.extra["ahead"], e.extra["behind"]), (1, 1))
        self.assertEqual(git(self.repo, "rev-parse", "HEAD"), pre)
        git(self.repo, "branch", "-q", "--unset-upstream")
        self.raises("no_upstream", wt.pull_repo, self.repo, env=self.env)
        git(self.repo, "remote", "remove", "origin")
        self.assertFalse(wt.fetch_repo(self.repo, env=self.env)["fetched"])


NODE_SETUP = r"""
const made = [];
const el = (tag) => {
  const n = { tag, children: [], listeners: {}, style: { cssText: '', setProperty() {} }, dataset: {}, attrs: {}, textContent: '',
    disabled: false, className: '', innerHTML: '' };
  n.classList = { add: (...c) => { n.className += ' ' + c.join(' '); }, remove() {}, toggle() {}, contains: () => false };
  n.setAttribute = (k, v) => { n.attrs[k] = v; };
  n.getAttribute = (k) => n.attrs[k];
  n.removeAttribute = (k) => { delete n.attrs[k]; };
  n.addEventListener = (ev, fn) => { (n.listeners[ev] = n.listeners[ev] || []).push(fn); };
  n.append = (...c) => n.children.push(...c);
  n.appendChild = (c) => { n.children.push(c); return c; };
  n.querySelector = () => null;
  n.querySelectorAll = () => [];
  made.push(n);
  return n;
};
globalThis.document = { activeElement: null, getElementById: () => null, createElement: el, createDocumentFragment: () => el('#frag'),
  querySelector: () => null, querySelectorAll: () => [], body: el('body') };
globalThis.requestAnimationFrame = () => 0;
const calls = [];
globalThis.reply = { status: 200, body: { ok: true } };
globalThis.fetch = async (url, opts = {}) => {
  calls.push(`${opts.method || 'GET'} ${url}${opts.body ? ' ' + opts.body : ''}`);
  const r = globalThis.reply;
  return { ok: r.status < 400, status: r.status, json: async () => r.body };
};
const i18n = await import('./i18n.js');
const { state } = await import('./state.js');
const ui = await import('./ui-chrome.js');
const w = await import('./worktrees.js');
const click = async (n) => { for (const fn of n.listeners.click || []) await fn({}); };
const button = (text) => made.find((n) => n.tag === 'button' && n.textContent === text);
"""


def run_node(test, body, cwd=APP):
    home = tempfile.mkdtemp(prefix="swarmbox-test-wt-node.")
    test.addCleanup(shutil.rmtree, home, True)
    env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": home, "XDG_CONFIG_HOME": os.path.join(home, ".config"),
           "XDG_DATA_HOME": os.path.join(home, ".local", "share"), "SB_RUN_DIR": home, "SB_BUS_SOCKET": os.path.join(home, "bus.sock")}
    r = subprocess.run(["node", "--input-type=module", "-e", body + "\nprocess.exit(0);\n"], cwd=cwd, env=env,
                       capture_output=True, text=True, timeout=30)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout.strip().splitlines()[-1])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class StartedFromAnotherWorktree(EdgeCase):
    """A worktree started from an agent's worktree (a new agent opened from its tab): the source holds its branch, so a base there
    could never be merged into, and a worktree already in main was held open by it."""

    def test_a_worktree_made_from_a_worktree_merges_where_its_source_does(self):
        src = wt.create_worktree(self.repo, env=self.env)
        made = wt.create_worktree(src["path"], env=self.env)
        self.assertEqual(made["base"], "main")
        self.commit(made["path"], "f.py")
        st = wt.status_worktree(made["path"], env=self.env)
        self.assertEqual((st["base"], st["merge_block"], st["can_merge"]), ("main", None, True))

    def test_a_worktree_already_in_main_is_empty_though_its_base_is_another_worktree(self):
        src = wt.create_worktree(self.repo, env=self.env)
        made = wt.create_worktree(self.repo, base=src["branch"], env=self.env)     # a record made before the base was chosen so
        self.commit(made["path"], "done.py")
        self.commit(src["path"], "other.py")                                        # the source moved on: one behind it
        git(self.repo, "merge", "-q", "--no-edit", made["branch"])                  # merged into main elsewhere
        st = wt.status_worktree(made["path"], env=self.env)
        self.assertEqual((st["ahead"], st["landed"], st["landed_in"], st["empty"]), (0, True, "main", True))
        res = wt.remove_worktree(made["path"], env=self.env)
        self.assertTrue(res["branch_deleted"])
        self.assertNotIn(made["branch"], self.branches())

    def test_removing_a_worktree_repoints_those_based_on_its_branch(self):
        src = wt.create_worktree(self.repo, env=self.env)
        made = wt.create_worktree(self.repo, base=src["branch"], env=self.env)
        self.commit(src["path"], "src.py")
        res = wt.merge_worktree(src["path"], clean=True, env=self.env)
        self.assertTrue(res["cleaned"])
        st = wt.status_worktree(made["path"], env=self.env)
        self.assertEqual((st["base"], st["base_missing"]), ("main", False))


class StudioSide(unittest.TestCase):
    def test_discard_and_remove_asks_twice_names_the_commits_and_says_a_refusal(self):
        got = run_node(self, NODE_SETUP + r"""
const toasts = [];
state.pendingWorktrees = [{ path: '/w/a', repo_name: 'shop', branch: 'sb/wt-a', ahead: 3, dirty: false, can_merge: true }];
try { w.openPendingWorktreesPopover(); } catch (_) {}
const btn = button(i18n.t('worktrees.discard_remove'));
await click(btn);
const armed = { calls: calls.splice(0), text: btn.textContent };
globalThis.reply = { status: 409, body: { error: 'worktree_has_submodules', message: 'fatal: ...' } };
await click(btn).catch(() => {});
console.log(JSON.stringify({ armed, second: calls.splice(0), words: w.wtErrorText(globalThis.reply.body, '') }));
""")
        self.assertEqual(got["armed"], {"calls": [], "text": "Discard & remove (3 commits)"})
        self.assertEqual(got["second"], ['POST /api/worktrees/remove {"path":"/w/a","force":true}'])
        self.assertIn("submodule deinit", got["words"])

    def test_a_refused_push_goes_once_its_upstream_has_the_head_as_a_terminal_push_leaves_it(self):
        got = run_node(self, NODE_SETUP + r"""
const mw = await import('../../mobile-worktrees.mjs');
const job = { kind: 'push', state: 'push_failed', head_start: 'abc', error: 'refused', output: '' };
const cases = { refused: { head: 'abc', upstream: 'origin/main', ahead_origin: 1 },
  pushed_elsewhere: { head: 'abc', upstream: 'origin/main', ahead_origin: 0 },
  no_upstream: { head: 'abc', upstream: '', ahead_origin: 0 },
  moved_on: { head: 'def', upstream: 'origin/main', ahead_origin: 2 } };
const out = {};
for (const [k, rs] of Object.entries(cases)) out[k] = [!!w.shownPushJob({ ...rs, verify_job: job }), !!mw.pushJobView(job, rs)];
console.log(JSON.stringify(out));
""")
        self.assertEqual(got, {"refused": [True, True], "pushed_elsewhere": [False, False], "no_upstream": [True, True],
                               "moved_on": [False, False]})

    def test_a_branch_merged_upstream_offers_pulling_main_in_place_of_a_merge(self):
        got = run_node(self, NODE_SETUP + r"""
const st = { ok: true, path: '/w/a', repo_root: '/r', branch: 'sb/wt-a', base: 'main', ahead: 1, behind: 0, dirty: false,
  can_merge: true, main_dirty: false, landed_upstream: true, base_upstream: 'origin/main', main_branch: 'main',
  main_upstream: 'origin/main', main_ahead_origin: 0, main_behind_origin: 2, commits: [], files: [] };
const answers = { '/api/tabs/': st, '/api/worktrees/repo-status': { ok: true }, '/api/worktrees/main/action': { ok: true, commits: 2 } };
globalThis.fetch = async (url, opts = {}) => {
  calls.push(`${opts.method || 'GET'} ${url}${opts.body ? ' ' + opts.body : ''}`);
  const body = Object.entries(answers).find(([k]) => url.startsWith(k))[1];
  return { ok: true, status: 200, json: async () => body };
};
state.terminals = [{ address: 't1', labels: {} }];
const mk = document.createElement;
document.createElement = (tag) => { const n = mk(tag); n.querySelector = () => mk('span'); return n; };   // the popover fills its parts
const out = {};
for (const [name, extra] of Object.entries({ landed: {}, diverged: { main_ahead_origin: 1 } })) {
  Object.assign(st, extra);
  made.length = 0;
  await w.openWorktreePopover('t1', { status: st });
  const label = (n) => (n.innerHTML || '') + n.textContent;
  out[name] = { buttons: made.filter((n) => n.tag === 'button').map(label).filter((x) => /Pull|merge|Merge/.test(x)),
    note: (made.find((n) => n.attrs.role === 'note') || {}).textContent || '' };
  const rm = made.find((n) => n.tag === 'button' && label(n).includes('Close & remove worktree'));
  (out.removable = out.removable || []).push(Boolean(rm));
  if (name === 'diverged' && rm) { calls.length = 0; await click(rm); out.removed = calls.filter((c) => c.startsWith('POST')); }
  if (name === 'landed') {
    calls.length = 0;
    await click(made.find((n) => n.tag === 'button' && label(n).includes('Pull main from origin/main')));
    out.posted = calls.filter((c) => c.startsWith('POST'));
  }
}
console.log(JSON.stringify(out));
""")
        self.assertEqual(len(got["landed"]["buttons"]), 1, got)
        self.assertIn("Pull main from origin/main", got["landed"]["buttons"][0])
        self.assertIn("2 commits", got["landed"]["buttons"][0])
        self.assertEqual(got["posted"], ['POST /api/worktrees/main/action {"repo":"/r","action":"pull"}'])
        self.assertEqual(got["diverged"]["buttons"], [], "no merge, which would fork main from origin, and no pull")
        self.assertIn("rebase", got["diverged"]["note"])
        self.assertEqual(got["removable"], [True, True], "nothing to lose: close & remove is offered, pull or not")
        self.assertEqual(got["removed"], ['POST /api/worktrees/remove {"path":"/w/a","terminal":"t1"}'], "unforced")

    def test_the_repository_status_fetches_in_the_background_at_most_once_a_minute(self):
        got = run_node(self, r"""
const { createWorktreeHub } = await import('./worktree-ops.mjs');
const ran = [];
let fetched = 0;
const hub = createWorktreeHub({ hc: { listSnapshot: () => [] }, eventClients: new Set(), buildSnapshot: () => ({}), broadcast() {},
  typePrompt: async () => {},
  runWt: async (args) => { ran.push(args[0]); if (args[0] === 'fetch') fetched += 1; return args[0] === 'fetch' ? { changed: true } : { repo_root: '/r' }; } });
await hub.fetchSoon('/r/');
await hub.fetchSoon('/r');
await hub.fetchSoon('/other');
console.log(JSON.stringify({ ran, fetched }));
""", cwd=HERDR)
        self.assertEqual(got["fetched"], 2, "once for /r (with or without its slash), once for /other")
        self.assertEqual(got["ran"], ["fetch", "repo-status", "fetch", "repo-status"], "a fetch that changed refs reads the status again")

    def test_codes_are_worded_in_both_languages_with_their_parameters(self):
        got = run_node(self, NODE_SETUP + r"""
const out = {};
for (const loc of ['en-US', 'pt-BR']) {
  i18n.setLocale(loc);
  out[loc] = {
    hook: w.wtErrorText({ error: 'merge_hook_failed', hook: '.git/hooks/pre-commit', line: 'lint: 2 errors' }),
    busy: w.wtErrorText({ error: 'operation_in_progress', operation: 'cherry-pick' }),
    block: w.mergeBlockText({ base: 'dev', merge_block: { code: 'base_checked_out_elsewhere', base: 'dev', worktree: '/w/dev' } }),
    detached: w.mergeBlockText({ merge_block: { code: 'detached_head', head: '0123456789' } }),
    handoff: w.formatHandoffToast({ handoff: { mode: 'manual_push', push: true, code: 'no_verifier' } }, 'fallback'),
    untracked: w.wtErrorText({ error: 'untracked_in_the_way', files: ['notes.md', 'build'] }),
    diverged: w.wtErrorText({ error: 'diverged', base: 'main', upstream: 'origin/main' }),
  };
}
console.log(JSON.stringify(out));
""")
        for loc, words in got.items():
            self.assertIn(".git/hooks/pre-commit", words["hook"], loc)
            self.assertIn("lint: 2 errors", words["hook"], loc)
            self.assertIn("cherry-pick", words["busy"], loc)
            self.assertIn("/w/dev", words["block"], loc)
            self.assertIn("0123456", words["detached"], loc)
            self.assertNotIn("89", words["detached"], loc)
            self.assertNotEqual(words["handoff"], "fallback", loc)
            self.assertIn("notes.md, build", words["untracked"], loc)
            self.assertIn("origin/main", words["diverged"], loc)
        self.assertNotEqual(got["en-US"]["handoff"], got["pt-BR"]["handoff"])

    def test_the_card_says_a_missing_base_and_a_blocked_merge_is_no_conflict(self):
        got = run_node(self, r"""
const c = await import('./card-status.js');
const gone = c.workAxis({ base: 'feature', base_missing: true, ahead: 0, can_merge: false, merge_block: { code: 'base_missing' } });
const elsewhere = c.workAxis({ base: 'dev', ahead: 2, can_merge: false, merge_block: { code: 'base_checked_out_elsewhere' } });
console.log(JSON.stringify({ gone: gone.key, step: c.nextStep('idle', gone), glyph: c.WORK_GLYPH.base_missing, elsewhere: elsewhere.key }));
""")
        self.assertEqual(got, {"gone": "base_missing", "step": None, "glyph": "?", "elsewhere": "unmerged"})

    def test_closing_a_tab_removes_only_a_truly_empty_worktree(self):
        got = run_node(self, r"""
const { closeTabSession } = await import('./routes-tabs.mjs');
const out = {};
for (const [name, st] of Object.entries({
  empty: { ok: true, managed: true, empty: true },
  gone: { ok: true, managed: true, empty: false, base_missing: true },
  unknown: { ok: true, managed: true },
})) {
  const ran = [];
  const hc = { terminals: new Map([['t1', { address: 't1', labels: { 'swarmbox.worktree': '/w/a' } }]]), call: async () => ({}) };
  const worktreeHub = { closingWorktrees: new Set(), closeTerminalCleanly: async () => {}, forgetCachedWorktree() {},
    refreshPendingWorktrees() {} };
  const hub = { broadcast() {}, buildSnapshot: () => ({}) };
  const runWt = async (args) => { ran.push(args[0]); return args[0] === 'status' ? st : { ok: true }; };
  const r = await closeTabSession('t1', {}, { hc, hub, worktreeHub, runWt });
  out[name] = { ran, cleaned: r.body.auto_cleaned_worktree };
}
console.log(JSON.stringify(out));
""", cwd=HERDR)
        self.assertEqual(got["empty"], {"ran": ["status", "remove"], "cleaned": True})
        self.assertEqual(got["gone"], {"ran": ["status"], "cleaned": False})
        self.assertEqual(got["unknown"], {"ran": ["status"], "cleaned": False})


if __name__ == "__main__":
    unittest.main()
