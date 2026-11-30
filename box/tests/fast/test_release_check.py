"""Dev/release-check.sh, the read-only check the owner runs before tagging v2.0.0.

A fixture repository (a mktemp folder, its own git repository on branch main) satisfies every condition; the script
passes on it. Each violated condition is then made in a fresh copy and the script must exit 1 with a FAIL line that names
the condition. The script must never change anything: the fixture (files and .git) is hashed before and after every run.
Run: python3 tests/fast/test_release_check.py
"""
import hashlib
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT, REPO, DEFAULT_IMAGE_REPO  # noqa: E402

SCRIPT = os.path.join(ROOT, "dev", "release-check.sh")

# paths from the repository root: the policy files and .github/ there, the box's own files under box/
REQUIRED = ["README.md", "LICENSE", "SECURITY.md", "CODE_OF_CONDUCT.md", "box/CHANGELOG.md", "CONTRIBUTING.md",
            "box/THIRD_PARTY_NOTICES.md", "box/docs/security-review.md", "box/docs/release-checklist.md", "box/docs/design.md",
            ".github/workflows/ci.yml", ".github/workflows/release.yml", ".github/dependabot.yml", ".grype.yaml"]

DESIGN = "# Design\n\n- The first public version is `2.0.0`; `<org>` is a placeholder.\n"
CHANGELOG = "# Changelog\n\n## [2.0.0] - Unreleased\n\n### Added\n\n- things\n"
REVIEW = ("# Security review\n\n| ID | Severity | Location | Finding | Status | Test |\n|---|---|---|---|---|---|\n"
          "| SR-01 | low | `a` | x | fixed | t |\n| SR-02 | info | `b` | y | documented | t |\n")
WORKFLOW = "name: x\non:\n  push:\n    tags: ['v*.*.*']\njobs:\n  a:\n    runs-on: ubuntu-24.04\n    steps:\n      - run: echo hi\n"


def git(repo, *args):
    env = dict(os.environ, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@example.com", GIT_COMMITTER_NAME="t",
               GIT_COMMITTER_EMAIL="t@example.com", GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_SYSTEM="/dev/null")
    return subprocess.run(["git", "-C", repo, "-c", "gc.auto=0", "-c", "maintenance.auto=0"] + list(args),
                          env=env, check=True, capture_output=True, text=True).stdout


def write(repo, name, text):
    path = os.path.join(repo, name)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def make_repo(parent):
    repo = tempfile.mkdtemp(prefix="relcheck-", dir=parent)
    git(repo, "init", "-q", "--template=", "-b", "main")     # no sample hooks: fewer files for every copy
    for name in REQUIRED:
        write(repo, name, "text\n")
    write(repo, "box/docs/design.md", DESIGN)
    write(repo, "box/CHANGELOG.md", CHANGELOG)
    write(repo, "box/docs/security-review.md", REVIEW)
    write(repo, "box/THIRD_PARTY_NOTICES.md", "# Notices\n\nAll packages listed.\n")
    for wf in (".github/workflows/ci.yml", ".github/workflows/release.yml", ".github/dependabot.yml"):
        write(repo, wf, WORKFLOW)
    git(repo, "add", "-A")
    git(repo, "commit", "-q", "-m", "fixture")
    return repo


def tree_hash(repo):
    # The working tree plus the repository's refs and HEAD. Git's own bookkeeping files (the index's stat cache, which
    # `git status` rewrites on macOS, and similar) are not part of "the release check changed something".
    h = hashlib.sha256()
    for base, dirs, files in os.walk(repo):
        dirs[:] = sorted(d for d in dirs if d != ".git")
        for f in sorted(files):
            p = os.path.join(base, f)
            h.update(os.path.relpath(p, repo).encode())
            if os.path.islink(p):
                h.update(os.readlink(p).encode())
            else:
                with open(p, "rb") as fh:
                    h.update(fh.read())
    env = dict(os.environ, GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_SYSTEM="/dev/null")
    for args in (["rev-parse", "HEAD"], ["symbolic-ref", "-q", "HEAD"], ["for-each-ref"]):
        out = subprocess.run(["git", "-C", repo] + args, env=env, capture_output=True).stdout
        h.update(out)
    return h.hexdigest()


_NO_YAML_BIN = None     # a folder whose python3 cannot import yaml (set by Base.setUpClass)


def no_yaml_bin(parent):
    fake = os.path.join(parent, "no-yaml-bin")
    os.makedirs(fake, exist_ok=True)
    write(fake, "python3", "#!/bin/sh\nexit 1\n")
    os.chmod(os.path.join(fake, "python3"), 0o755)
    return fake


def run(repo, yaml=False, **extra):
    """yaml=False runs the check with no PyYAML (the reduced workflow check), sparing a python3 start per run (~20 ms): the PyYAML
    path is ReadOnly.test_passes_on_a_good_fixture_and_prints_one_line_per_condition and RealRepository, where python3 has yaml."""
    env = dict(os.environ, SWARMBOX_RELEASE_REPO=repo, GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_SYSTEM="/dev/null")
    if not yaml and _NO_YAML_BIN:
        env["PATH"] = _NO_YAML_BIN + os.pathsep + env["PATH"]
    env.update(extra)
    return subprocess.run(["sh", SCRIPT], env=env, capture_output=True, text=True)


class Base(unittest.TestCase):
    """The fixture repository is made once per class (git init, add, commit) and copied for each case: a copy is the same repository."""

    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp(prefix="swarmbox-test-relcheck-")
        cls.template = make_repo(cls.tmp)
        global _NO_YAML_BIN
        _NO_YAML_BIN = no_yaml_bin(cls.tmp)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def fresh(self):
        repo = os.path.join(tempfile.mkdtemp(prefix="relcheck-", dir=self.tmp), "repo")
        shutil.copytree(self.template, repo, symlinks=True, ignore=shutil.ignore_patterns("*.lock"))
        return repo

    def commit(self, repo, msg="change"):
        git(repo, "add", "-A")
        git(repo, "commit", "-q", "-m", msg)

    def assertFails(self, r, name):
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertRegex(r.stdout, r"(?m)^FAIL %s " % name, r.stdout)
        self.assertIn("RELEASE CHECK FAILED", r.stdout)


class ReadOnly(Base):
    """A good fixture passes, and no run changes the fixture."""

    def test_passes_on_a_good_fixture_and_prints_one_line_per_condition(self):
        repo = self.fresh()
        r = run(repo, yaml=True)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("RELEASE CHECK OK", r.stdout)
        for name in ("tree", "branch", "version", "changelog", "notices", "security-review", "files", "workflows", "tag", "owner-todo"):
            self.assertRegex(r.stdout, r"(?m)^OK %s " % name, name)
        self.assertNotRegex(r.stdout, r"(?m)^FAIL")

    def test_never_modifies_anything(self):
        for mutate in (lambda repo: None, lambda repo: write(repo, "dirty.txt", "x")):
            repo = self.fresh()
            mutate(repo)
            before = tree_hash(repo)
            run(repo)
            self.assertEqual(tree_hash(repo), before)


class TreeAndBranch(Base):
    """A dirty tree, another branch, and all of them at once."""

    def test_dirty_tree(self):
        repo = self.fresh()
        write(repo, "README.md", "changed\n")
        self.assertFails(run(repo), "tree")
        repo = self.fresh()
        write(repo, "untracked.txt", "x")
        self.assertFails(run(repo), "tree")

    def test_wrong_branch(self):
        repo = self.fresh()
        git(repo, "checkout", "-q", "-b", "feature")
        r = run(repo)
        self.assertFails(r, "branch")
        self.assertIn("feature", r.stdout)
        self.assertEqual(run(repo, SWARMBOX_RELEASE_BRANCH="feature").returncode, 0)

    def test_several_failures_are_all_reported(self):
        repo = self.fresh()
        git(repo, "tag", "v2.0.0")
        git(repo, "checkout", "-q", "-b", "feature")
        write(repo, "later.txt", "x")
        self.commit(repo)
        write(repo, "x.txt", "x")
        r = run(repo)
        self.assertEqual(r.returncode, 1)
        for name in ("tree", "branch", "tag"):
            self.assertRegex(r.stdout, r"(?m)^FAIL %s " % name)
        self.assertIn("RELEASE CHECK FAILED 3", r.stdout)


class VersionAndTag(Base):
    """The changelog entry, the first public version and the tag of the release."""

    def test_missing_changelog_entry(self):
        repo = self.fresh()
        write(repo, "box/CHANGELOG.md", "# Changelog\n\n## [1.9.0] - 2020-01-01\n")
        self.commit(repo)
        r = run(repo)
        self.assertFails(r, "changelog")
        self.assertIn("2.0.0", r.stdout)

    def test_a_later_release_than_the_first_public_version_is_checked_against_its_own_tag(self):
        repo = self.fresh()
        write(repo, "box/CHANGELOG.md", "# Changelog\n\n## [2.0.1] - 2026-11-11\n\n- fix\n\n## [2.0.0] - 2026-11-11\n\n- first\n")
        self.commit(repo)
        git(repo, "tag", "v2.0.0")   # the first release exists; the new one must not
        r = run(repo)
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertIn("v2.0.1 does not exist yet", r.stdout)
        git(repo, "tag", "v2.0.1")   # made on HEAD, as before a push: fine
        r = run(repo)
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertIn("v2.0.1 exists and points at HEAD", r.stdout)
        write(repo, "later.txt", "x")
        self.commit(repo)   # HEAD moved on: the tag is on another commit than the one checked
        self.assertFails(run(repo), "tag")

    def test_a_changelog_older_than_the_first_public_version_fails(self):
        repo = self.fresh()
        write(repo, "box/CHANGELOG.md", "# Changelog\n\n## [2.0.0] - 2026-11-11\n\n## [2.0.0] - again\n")
        write(repo, "box/docs/design.md", "# Design\n\n- The first public version is `2.1.0`.\n")
        self.commit(repo)
        self.assertFails(run(repo), "version")

    def test_a_tag_on_another_commit_than_head_fails(self):
        repo = self.fresh()
        git(repo, "tag", "v2.0.0")
        write(repo, "later.txt", "x")
        self.commit(repo)
        r = run(repo)
        self.assertFails(r, "tag")
        self.assertIn("v2.0.0", r.stdout)

    def test_a_tag_on_head_is_the_state_just_before_a_push_and_passes(self):
        repo = self.fresh()
        git(repo, "tag", "v2.0.0")
        r = run(repo)
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertIn("v2.0.0 exists and points at HEAD", r.stdout)


class ReducedWorkflowCheck(Base):
    """The workflow check without PyYAML."""

    def test_without_pyyaml_a_workflow_that_is_empty_tabbed_or_unbalanced_fails_and_a_good_one_passes(self):
        # the reduced check (no PyYAML on the machine: a python3 that cannot import yaml comes first in PATH)
        env = {"PATH": no_yaml_bin(self.tmp) + os.pathsep + os.environ["PATH"]}
        repo = self.fresh()
        r = run(repo, **env)
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertRegex(r.stdout, r"(?m)^OK workflows reduced", r.stdout)
        # each of the three files is checked on its own and named when it fails: three bad cases per run, one per file
        files = (".github/workflows/ci.yml", ".github/workflows/release.yml", ".github/dependabot.yml")
        rounds = ((("an empty file", ""), ("a tab for indentation", "jobs:\n\ta: 1\n"), ("an unclosed [", WORKFLOW + "x: [1, 2\n")),
                  (("an unclosed {", WORKFLOW + "x: {a: 1\n"), ("a closed [ and an unclosed {", WORKFLOW + "x: [1]\ny: {a: 1\n"), None))
        for cases in rounds:
            repo = self.fresh()
            for f, case in zip(files, cases):
                if case:
                    write(repo, f, case[1])
            self.commit(repo)
            r = run(repo, **env)
            self.assertFails(r, "workflows")
            line = re.search(r"(?m)^FAIL workflows .*$", r.stdout).group(0)
            for f, case in zip(files, cases):
                with self.subTest(case[0] if case else "a good " + f):
                    if case:
                        self.assertIn(" " + f, line)
                    else:
                        self.assertNotIn(f, line)


class RealRepository(unittest.TestCase):
    """Read-only on the real repository too."""

    def test_the_real_repository_is_not_modified_by_a_run(self):
        # Read-only on the real repository too: the tracked-file listing and the index are unchanged.
        before = subprocess.run(["git", "-C", REPO, "ls-files", "-s"], capture_output=True, text=True).stdout
        index = os.path.join(REPO, ".git", "index")
        mtime = os.stat(index).st_mtime_ns if os.path.isfile(index) else None
        subprocess.run(["sh", SCRIPT], env=dict(os.environ, SWARMBOX_RELEASE_REPO=REPO), capture_output=True, text=True)
        after = subprocess.run(["git", "-C", REPO, "ls-files", "-s"], capture_output=True, text=True).stdout
        self.assertEqual(before, after)
        if mtime is not None:
            self.assertEqual(os.stat(index).st_mtime_ns, mtime)


if __name__ == "__main__":
    unittest.main()
