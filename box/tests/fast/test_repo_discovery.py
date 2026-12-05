"""container/web/herdr/repo-discovery.mjs through node, on a temp tree: the projects the New agent picker offers (repos one and two levels
under HOME, a nested repo, a worktree, a symlink loop, an unreadable folder, a pinned repo outside HOME) and a folder listing.

One node process answers every case; each test reads its own part.
Run: python3 tests/fast/test_repo_discovery.py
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

MODULE = os.path.join(ROOT, "container", "web", "herdr", "repo-discovery.mjs")

SCRIPT = r"""
const m = await import(process.env.MODULE);
const home = process.env.TREE_HOME;
const other = process.env.TREE_OTHER;
const terminals = [{ address: 't1', cwd: `${home}/alpha`, foreground: { name: 'claude', cwd: `${home}/alpha` }, labels: { 'swarmbox.agent': 'claude', 'swarmbox.repo': `${home}/alpha` } }];
const projects = m.discoverProjects(terminals, [{ cwd: `${other}/zeta` }], home);
const strip = (p) => p.split(home).join('~').split(other).join('@');
console.log(JSON.stringify({
  projects: projects.map((p) => ({ ...p, path: strip(p.path), parts: p.parts.map((x) => ({ ...x, path: strip(x.path) })) })),
  worktree: (({ root, ...rest }) => ({ root: strip(root), ...rest }))(m.resolveGitRepoInfo(`${home}/wt/src`)),
  plain: m.resolveGitRepoInfo(`${other}/plain`),
  listing: (({ path, parent, entries, truncated }) => ({ path: strip(path), parent: strip(parent), truncated,
    entries: entries.map((e) => [e.name, e.is_git, e.is_worktree]) }))(m.listChildDirs(home)),
  unreadable: m.listChildDirs(`${home}/locked`),
  relative: m.listChildDirs('alpha'),
}));
"""


def write(path, text=""):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(text)


def repo(path, branch="main"):
    write(os.path.join(path, ".git", "HEAD"), "ref: refs/heads/%s\n" % branch)


@unittest.skipUnless(shutil.which("node"), "node is not installed")
class RepoDiscovery(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        tmp = tempfile.mkdtemp(prefix="swarmbox-test-repo-discovery.")
        cls.addClassCleanup(shutil.rmtree, tmp, True)
        home, other = os.path.join(tmp, "home"), os.path.join(tmp, "other")
        repo(os.path.join(home, "alpha"))
        repo(os.path.join(home, "alpha", "sub"))                                   # a repo inside a repo
        write(os.path.join(home, "alpha", "mobile", ".envrc"))
        write(os.path.join(home, "alpha", "mobile", "devenv.nix"), "# recipe: flutter\n{ }\n")
        repo(os.path.join(home, "group", "beta"), "feat")                          # two levels down
        repo(os.path.join(home, "group", "deep", "gamma"))                         # three: too deep
        repo(os.path.join(home, ".hidden", "h"))
        repo(os.path.join(home, "node_modules", "n"))
        # a worktree of alpha: a .git file naming its folder in alpha's .git/worktrees
        wt_git = os.path.join(home, "alpha", ".git", "worktrees", "wt")
        write(os.path.join(wt_git, "HEAD"), "ref: refs/heads/sb/wt\n")
        write(os.path.join(wt_git, "commondir"), "../..\n")
        write(os.path.join(home, "wt", ".git"), "gitdir: %s\n" % wt_git)
        os.makedirs(os.path.join(home, "wt", "src"))
        os.symlink(home, os.path.join(home, "loop"))                               # back to HOME
        os.symlink(os.path.join(home, "self"), os.path.join(home, "self"))         # a link to itself
        repo(os.path.join(home, "locked", "delta"))
        os.chmod(os.path.join(home, "locked"), 0)
        cls.addClassCleanup(os.chmod, os.path.join(home, "locked"), 0o700)
        repo(os.path.join(other, "zeta"))
        os.makedirs(os.path.join(other, "plain"))
        cls.root = os.geteuid() == 0
        p = subprocess.run(["node", "--input-type=module", "-e", SCRIPT], capture_output=True, text=True, timeout=30,
                           env={"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": home, "MODULE": MODULE,
                                "TREE_HOME": home, "TREE_OTHER": other, "SB_RUN_DIR": os.path.join(tmp, "run"),
                                "SWARMBOX_IMAGE_ADDONS_DIR": os.path.join(ROOT, "container", "addons")})
        if p.returncode != 0:
            raise AssertionError(p.stderr)
        cls.got = json.loads(p.stdout.strip().splitlines()[-1])

    def project(self, name):
        return next(p for p in self.got["projects"] if p["name"] == name)

    def test_repos_one_and_two_levels_down_a_pinned_one_and_no_more(self):
        names = [p["name"] for p in self.got["projects"]]
        # gamma is too deep, sub is inside alpha, wt is a worktree, h and n are hidden or skipped, delta is in a folder no one can read
        self.assertEqual(names, ["alpha", "beta"] + (["delta"] if self.root else []) + ["zeta"])
        self.assertEqual(self.project("zeta")["path"], "@/zeta")

    def test_a_symlink_loop_lists_each_repo_once_under_its_own_path(self):
        self.assertEqual(self.project("alpha")["path"], "~/alpha")
        self.assertEqual(len([p for p in self.got["projects"] if p["name"] == "alpha"]), 1)

    def test_a_project_carries_its_branch_its_agents_and_its_stack_parts(self):
        alpha, beta = self.project("alpha"), self.project("beta")
        self.assertEqual((alpha["branch"], alpha["active_count"], alpha["is_git"]), ("main", 1, True))
        self.assertEqual(alpha["parts"], [{"name": "mobile", "path": "~/alpha/mobile", "summary": "flutter"}])
        self.assertEqual((beta["branch"], beta["active_count"], beta["parts"]), ("feat", 0, []))

    def test_a_worktree_resolves_to_its_main_checkout_from_a_subfolder(self):
        self.assertEqual(self.got["worktree"], {"root": "~/alpha", "name": "alpha", "branch": "sb/wt", "is_worktree": True})

    def test_a_folder_outside_any_repo_is_none(self):
        self.assertIsNone(self.got["plain"])

    def test_the_folder_listing_follows_links_flags_repos_and_skips_the_rest(self):
        listing = self.got["listing"]
        self.assertEqual((listing["path"], listing["truncated"]), ("~", False))
        self.assertEqual(listing["entries"], [["alpha", True, False], ["group", False, False], ["locked", False, False],
                                              ["loop", False, False], ["wt", True, True]])

    def test_an_unreadable_or_relative_folder_lists_nothing(self):
        if not self.root:
            self.assertIsNone(self.got["unreadable"])
        self.assertIsNone(self.got["relative"])


if __name__ == "__main__":
    unittest.main()
