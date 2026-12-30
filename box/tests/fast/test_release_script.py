"""dev/release.sh: from a written CHANGELOG to a published, verified release.

Each test builds a real git repository (a bare "origin", a clone with tags, the files the script touches) in a mktemp folder and runs the
real script in it. The gate and the release check are replaced by `true` or `false` (SWARMBOX_RELEASE_CHECK_CMD, _RCHECK_CMD): they are
tested on their own (test_dev_check.py, test_release_check.py). `curl` is a fake that answers the GitHub API and the downloads from canned
text, so nothing touches the network. The script never runs against this repository.
Run with: python3 tests/fast/test_release_script.py
"""
import hashlib
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT, REPO  # noqa: E402

RELEASE = os.path.join(ROOT, "dev", "release.sh")

CHANGELOG = """# Changelog

All notable changes are listed here.

## [2.0.6] - 2026-11-11

- Changed: the web terminal has no scrollbar by default because tmux owns the scrollback.

## [2.0.5] - 2026-11-11

- Added: a progress line for the image pull in swarmbox update.

[2.0.6]: https://github.com/example/proj/releases/tag/v2.0.6
[2.0.5]: https://github.com/example/proj/releases/tag/v2.0.5
"""

ITEMS = "- Fixed: the mouse wheel scrolls tmux five lines per event instead of two, which was too little.\n"
FRAG_README = "# Changelog fragments\n\n- Not an item: README.md must be ignored.\n"

FAKE_CURL = r"""#!/bin/sh
d=$FAKE_DIR
url=
out=
while [ $# -gt 0 ]; do
    case $1 in
        -o) out=$2; shift ;;
        -H|-m) shift ;;
        -*) ;;
        *) url=$1 ;;
    esac
    shift
done
put() { if [ -n "$out" ]; then cat > "$out"; else cat; fi; }
count() { n=$(cat "$d/$1" 2> /dev/null || echo 0); n=$((n + 1)); echo "$n" > "$d/$1"; echo "$n"; }
case $url in
    */actions/runs/*/jobs*)
        put <<'EOT'
{
  "total_count": 3,
  "jobs": [
    {
      "id": 1, "run_id": 777, "status": "completed", "conclusion": "failure", "started_at": "2026-11-11T10:00:00Z", "name": "linux (ubuntu-24.04)",
      "steps": [
        { "name": "Set up job", "status": "completed", "conclusion": "success", "number": 1 },
        { "name": "Unit tests", "status": "completed", "conclusion": "failure", "number": 2 }
      ]
    },
    {
      "id": 2, "run_id": 777, "status": "completed", "conclusion": "success", "started_at": "2026-11-11T10:00:00Z", "name": "macos",
      "steps": [ { "name": "Set up job", "status": "completed", "conclusion": "success", "number": 1 } ]
    },
    {
      "id": 3, "run_id": 777, "status": "completed", "conclusion": "skipped", "started_at": "2026-11-11T10:00:00Z", "name": "browser tests",
      "steps": []
    }
  ]
}
EOT
        ;;
    */actions/workflows/ci.yml/runs\?head_sha=*)
        n=$(count ci_calls)
        case ${FAKE_CI:-ok} in
            none) printf '{"total_count": 0, "workflow_runs": []}' | put; exit 0 ;;
            ok) st=completed; cc='"success"' ;;
            fail) st=completed; cc='"failure"' ;;
            slow) if [ "$n" -lt 3 ]; then st=in_progress; cc=null; else st=completed; cc='"success"'; fi ;;
        esac
        put <<EOT
{
  "total_count": 1,
  "workflow_runs": [
    {
      "id": 777,
      "name": "ci",
      "head_sha": "abc",
      "status": "$st",
      "conclusion": $cc,
      "repository": { "id": 5, "name": "proj" }
    }
  ]
}
EOT
        ;;
    */releases/download/*/swarmbox.sha256)
        n=$(count pub_calls)
        [ "$n" -ge "${FAKE_PUBLISH_AFTER:-1}" ] || exit 22
        put < "$d/sha"
        ;;
    */releases/download/*/swarmbox)
        put < "$d/swarmbox"
        ;;
    *) exit 22 ;;
esac
"""


_TEMPLATE_DIR = None
_GENV = None


def _build_template():
    """The repository every test copies, made once per process (by the first class that needs it; the runner runs each class of this file
    as its own process when it shards it, so this is not a setUpModule), removed when the module's tests are over."""
    global _TEMPLATE_DIR, _GENV
    if _TEMPLATE_DIR:
        return
    _TEMPLATE_DIR = tempfile.mkdtemp(prefix="swarmbox-test-release-tpl.")
    unittest.addModuleCleanup(_remove_template)
    _GENV = dict(os.environ, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@example.com", GIT_COMMITTER_NAME="t",
                 GIT_COMMITTER_EMAIL="t@example.com", GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_SYSTEM="/dev/null",
                 # no `git maintenance run --auto --detach` after every commit, fetch and push (a process each, left running)
                 GIT_CONFIG_COUNT="2", GIT_CONFIG_KEY_0="maintenance.auto", GIT_CONFIG_VALUE_0="false",
                 GIT_CONFIG_KEY_1="gc.auto", GIT_CONFIG_VALUE_1="0")
    origin = os.path.join(_TEMPLATE_DIR, "origin.git")
    work = os.path.join(_TEMPLATE_DIR, "work")
    fake = os.path.join(_TEMPLATE_DIR, "fake")
    os.mkdir(fake)

    def g(*args, cwd=None):
        subprocess.run(["git", *args], cwd=cwd or work, env=_GENV, capture_output=True, text=True, check=True)

    def put(name, text, mode=None):
        p = os.path.join(work, "box", name)   # the repository has the box in box/, like the real one
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "w") as f:
            f.write(text)
        if mode:
            os.chmod(p, mode)

    # --template= : no sample hooks, description or info/exclude, a third fewer files for every test to copy
    g("init", "-q", "--template=", "--bare", "-b", "main", origin, cwd=_TEMPLATE_DIR)
    g("clone", "-q", "--template=", origin, work, cwd=_TEMPLATE_DIR)
    g("checkout", "-q", "-b", "main")
    put("CHANGELOG.md", CHANGELOG)
    put("changelog.d/README.md", FRAG_README)
    put("container/host/swarmbox-host", '#!/bin/sh\nSCRIPT_VERSION=2.0.6\n[ "${1:-}" = version ] && echo "$SCRIPT_VERSION"\n', 0o755)
    put("container/host/VERSION", "2.0.6\n")
    put("container/host/DEFAULTS", "SWARMBOX_DEFAULT_IMAGE_REPO='ghcr.io/example/proj'\n")
    os.makedirs(os.path.join(work, "box", "dev"))
    shutil.copy(RELEASE, os.path.join(work, "box", "dev", "release.sh"))
    g("add", "-A")
    g("commit", "-q", "-m", "release: 2.0.6")
    g("tag", "-a", "v2.0.6", "-m", "2.0.6")
    put("tweak.txt", "x")
    g("add", "-A")
    g("commit", "-q", "-m", "fix: the mouse wheel scrolls five lines per event")
    g("push", "-q", "origin", "main", "v2.0.6")
    with open(os.path.join(fake, "curl"), "w") as f:
        f.write(FAKE_CURL)
    os.chmod(os.path.join(fake, "curl"), 0o755)
    script = "#!/bin/sh\n[ \"$1\" = version ] && echo 2.0.7\n"
    with open(os.path.join(fake, "swarmbox"), "w") as f:
        f.write(script)
    with open(os.path.join(fake, "sha"), "w") as f:
        f.write("%s  swarmbox\n" % hashlib.sha256(script.encode()).hexdigest())


def _remove_template():
    global _TEMPLATE_DIR
    if _TEMPLATE_DIR:
        shutil.rmtree(_TEMPLATE_DIR, True)
        _TEMPLATE_DIR = None


class ReleaseCase(unittest.TestCase):
    READONLY_ORIGIN = False

    @classmethod
    def setUpClass(cls):
        _build_template()

    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-release.")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.repo = os.path.join(self.tmp, "work")
        self.work = os.path.join(self.repo, "box")   # the box's folder of the repository: where release.sh runs
        self.fake = os.path.join(self.tmp, "fake")
        self.genv = dict(_GENV)
        if self.READONLY_ORIGIN:
            self.origin = os.path.join(_TEMPLATE_DIR, "origin.git")
            shutil.copytree(os.path.join(_TEMPLATE_DIR, "work"), self.repo)
            shutil.copytree(os.path.join(_TEMPLATE_DIR, "fake"), self.fake)
        else:
            self.origin = os.path.join(self.tmp, "origin.git")
            shutil.copytree(_TEMPLATE_DIR, self.tmp, dirs_exist_ok=True)
            cfg = os.path.join(self.repo, ".git", "config")
            with open(cfg) as f:
                text = f.read()
            with open(cfg, "w") as f:
                f.write(text.replace(_TEMPLATE_DIR, self.tmp))

    # -- helpers ---------------------------------------------------------------------------------------------------
    def g(self, *args, cwd=None):
        return subprocess.run(["git", *args], cwd=cwd or self.work, env=self.genv, capture_output=True, text=True, check=True).stdout.strip()

    def put(self, name, text, mode=None):
        p = os.path.join(self.work, name)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "w") as f:
            f.write(text)
        if mode:
            os.chmod(p, mode)

    def read(self, name):
        with open(os.path.join(self.work, name)) as f:
            return f.read()

    def set_sha(self, sha):
        with open(os.path.join(self.fake, "sha"), "w") as f:
            f.write("%s  swarmbox\n" % sha)

    def write_items(self, items=ITEMS, name="20261112-mouse-wheel.md"):
        self.put("changelog.d/" + name, items)

    def run_release(self, *args, **env):
        self.tmpdir = os.path.join(self.tmp, "tmpdir")   # the backup of the changelog lands here, not in the /tmp of the machine
        os.makedirs(self.tmpdir, exist_ok=True)
        e = dict(self.genv, TMPDIR=self.tmpdir, PATH=self.fake + os.pathsep + os.environ["PATH"], FAKE_DIR=self.fake, SWARMBOX_RELEASE_CHECK_CMD="true",
                 SWARMBOX_RELEASE_RCHECK_CMD="true", SWARMBOX_RELEASE_SLUG="example/proj", SWARMBOX_RELEASE_API="http://fake",
                 SWARMBOX_RELEASE_DL="http://fake", SWARMBOX_RELEASE_POLL="0", SWARMBOX_RELEASE_NO_IMAGE_CHECK="1")
        e.update(env)
        return subprocess.run(["sh", os.path.join(self.work, "dev", "release.sh"), *args], cwd=self.work, env=e, capture_output=True,
                              text=True, timeout=60)

    def head(self):
        return self.g("rev-parse", "HEAD")


class ChangelogGate(ReleaseCase):
    READONLY_ORIGIN = True
    def assert_not_ready(self, r, problem):
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("is not ready for 2.0.7", r.stderr)
        self.assertIn(problem, r.stderr)

    def test_empty_fragments_dir_stops_with_instructions_that_carry_the_commits_and_a_model(self):
        r = self.run_release("--dry-run")
        self.assert_not_ready(r, "no changelog fragments in changelog.d/")
        self.assertIn("fix: the mouse wheel scrolls five lines per event", r.stderr, "the commits since the last tag")
        self.assertNotIn("release: 2.0.6", r.stderr.split("These are the commits")[1].split("This is the last entry")[0], "only commits after the tag")
        self.assertIn("## [2.0.6] - 2026-11-11", r.stderr, "the last entry as a model")
        self.assertIn("web terminal has no scrollbar", r.stderr)
        self.assertIn("changelog.d/", r.stderr)
        self.assertIn("sh dev/release.sh", r.stderr, "how to run it again")
        self.assertIn("Do not touch CHANGELOG.md, version numbers or dates", r.stderr)

    def test_a_fragment_that_says_nothing_yet_is_refused_and_the_problem_is_named(self):
        # one run for the placeholders: the gate lists every such line (up to three), so each of the three forms must be named
        unwritten = ("- TODO: write this one properly later on", "- Changed: something about the thing, to be written...", "- TBD what changed in this release")
        for problem, items in (('have no "- " items', ("just some prose with no bullet",)), ("too short", ("- fix",)), ("looks like a placeholder", unwritten)):
            with self.subTest(problem):
                self.write_items("".join(t + "\n" for t in items))
                r = self.run_release("--dry-run")
                self.assert_not_ready(r, problem)
        named = r.stderr.split("looks like a placeholder:", 1)[1].split("What to do", 1)[0]
        for t in unwritten:
            self.assertIn(t, named)

    def test_an_entry_for_the_new_version_that_already_exists_is_refused(self):
        self.put("CHANGELOG.md", CHANGELOG.replace("## [2.0.6]", "## [2.0.7] - 2026-11-12\n\n- early entry that should not be here yet\n\n## [2.0.6]", 1))
        self.g("add", "CHANGELOG.md")
        self.g("commit", "-q", "-m", "early changelog")
        self.write_items()
        self.assert_not_ready(self.run_release("--dry-run"), "already an entry for 2.0.7")

    def test_a_good_entry_passes_and_a_dry_run_changes_nothing(self):
        self.write_items()
        before = self.read("CHANGELOG.md")
        r = self.run_release("--dry-run")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("changelog: 1 item(s) from 1 fragment(s) in changelog.d/", r.stdout)
        self.assertIn("Nothing was changed", r.stdout)
        self.assertEqual(self.read("CHANGELOG.md"), before)
        self.assertTrue(os.path.exists(os.path.join(self.work, "changelog.d/20261112-mouse-wheel.md")))
        self.assertEqual(self.read("container/host/VERSION"), "2.0.6\n")


class Versions(ReleaseCase):
    READONLY_ORIGIN = True

    def test_the_default_is_the_next_patch_and_minor_and_major_work(self):
        self.write_items()
        self.g("tag", "-a", "v2.1.0-beta.1", "-m", "beta")   # a prerelease tag is not taken for the last release
        for args, want in (((), "2.0.7"), (("patch",), "2.0.7"), (("minor",), "2.1.0"), (("major",), "3.0.0"), (("2.0.10",), "2.0.10")):
            with self.subTest(args):
                r = self.run_release("--dry-run", *args)
                self.assertEqual(r.returncode, 0, r.stderr)
                self.assertIn("release: 2.0.6 -> %s (from the tag v2.0.6)" % want, r.stdout)

    def test_a_version_that_is_not_newer_or_not_a_version_is_refused(self):
        self.write_items()
        not_newer, not_a_version = "is not newer than the last release (2.0.6)", "the version must look like"
        for bad, why in (("2.0.6", not_newer), ("1.9.0", not_newer), ("v2.0.7", not_a_version), ("2.0", not_a_version),
                         ("2.0.7-beta.1", not_a_version)):
            with self.subTest(bad):
                r = self.run_release("--dry-run", bad)
                self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
                self.assertIn(why, r.stderr)


class Preconditions(ReleaseCase):
    def test_a_release_is_made_from_main(self):
        self.write_items()
        self.g("checkout", "-q", "-b", "feature")
        r = self.run_release("--dry-run")
        self.assertEqual(r.returncode, 1)
        self.assertIn("from main", r.stderr)

    def test_changes_to_anything_but_the_changelog_stop_it(self):
        self.write_items()
        self.put("tweak.txt", "changed")
        self.put("new.txt", "x")   # not tracked: it stops it too
        r = self.run_release("--dry-run")
        self.assertEqual(r.returncode, 1)
        self.assertIn("tweak.txt", r.stderr)
        self.assertIn("new.txt", r.stderr)

    def test_a_main_behind_origin_stops_it(self):
        self.write_items()
        other = os.path.join(self.tmp, "other")
        self.g("clone", "-q", self.origin, other, cwd=self.tmp)
        with open(os.path.join(other, "o.txt"), "w") as f:
            f.write("o")
        self.g("add", "-A", cwd=other)
        self.g("commit", "-q", "-m", "elsewhere", cwd=other)
        self.g("push", "-q", "origin", "main", cwd=other)
        r = self.run_release("--dry-run")
        self.assertEqual(r.returncode, 1)
        self.assertIn("behind", r.stderr)


class Bump(ReleaseCase):
    READONLY_ORIGIN = True
    def test_bump_only_rewrites_the_three_files_and_commits_nothing(self):
        self.write_items("- Added: a second fragment committed on a branch to prove ordering and merging.\n", name="20261111-first.md")
        self.g("add", "changelog.d/20261111-first.md")
        self.g("commit", "-q", "-m", "feat: first fragment")
        self.write_items()
        head = self.head()
        r = self.run_release("--bump-only")
        self.assertEqual(r.returncode, 0, r.stderr)
        text = self.read("CHANGELOG.md")
        self.assertRegex(
            text,
            r"## \[2\.0\.7\] - \d{4}-\d{2}-\d{2}\n\n- Added: a second fragment committed.*\n- Fixed: the mouse wheel.*\n\n## \[2\.0\.6\]",
        )
        self.assertIn("[2.0.7]: https://github.com/example/proj/releases/tag/v2.0.7\n[2.0.6]: ", text)
        self.assertEqual(text.count("## [2.0.7]"), 1)
        self.assertNotIn("README.md must be ignored", text)
        self.assertFalse(os.path.exists(os.path.join(self.work, "changelog.d/20261111-first.md")))
        self.assertFalse(os.path.exists(os.path.join(self.work, "changelog.d/20261112-mouse-wheel.md")))
        self.assertTrue(os.path.exists(os.path.join(self.work, "changelog.d/README.md")))
        self.assertEqual(self.read("container/host/VERSION"), "2.0.7\n")
        self.assertIn("\nSCRIPT_VERSION=2.0.7\n", self.read("container/host/swarmbox-host"))
        self.assertTrue(os.stat(os.path.join(self.work, "container/host/swarmbox-host")).st_mode & stat.S_IXUSR, "the mode of the script stays")
        self.assertEqual(self.head(), head, "no commit")
        self.assertEqual(os.listdir(self.tmpdir), [], "the backup of the changelog is removed when the script stops after the bump")


FAKE_PODMAN = """#!/bin/sh
# podman manifest inspect REPO:TAG: the text of $FAKE_DIR/manifest.<tag kind>, one kind per tag of the release 2.0.7
case $3 in
    *:2.0.7) kind=new ;;
    *:2.0) kind=series ;;
    *:latest) kind=latest ;;
    *) exit 1 ;;
esac
cat "$FAKE_DIR/manifest.$kind"
"""


def write_fake_podman(fake):
    with open(os.path.join(fake, "podman"), "w") as f:
        f.write(FAKE_PODMAN)
    os.chmod(os.path.join(fake, "podman"), 0o755)


def write_manifests(fake, new=2, series=2, latest=2, series_digest="a", latest_digest="a"):
    def text(archs, digest):   # `podman manifest inspect` prints one "architecture" line per image of the list
        return '{\n  "digest": "%s",\n  "manifests": [\n%s\n  ]\n}\n' % (digest, ",\n".join('    {"platform": {\n      "architecture": "arch%d"\n    }}' % i for i in range(archs)))
    for kind, archs, digest in (("new", new, "a"), ("series", series, series_digest), ("latest", latest, latest_digest)):
        with open(os.path.join(fake, "manifest." + kind), "w") as f:
            f.write(text(archs, digest))


class FullRelease(ReleaseCase):
    def test_the_whole_flow_commits_pushes_waits_for_the_ci_tags_and_verifies(self):
        # the image check included: three tags of one image with two architectures are verified (the ways it fails: ImageVerification)
        self.write_items()
        write_fake_podman(self.fake)
        write_manifests(self.fake)
        r = self.run_release(FAKE_CI="slow", FAKE_PUBLISH_AFTER="3", SWARMBOX_RELEASE_NO_IMAGE_CHECK="")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("RELEASED 2.0.7", r.stdout)
        self.assertIn("ci: passed", r.stdout)
        self.assertIn("verified: the checksum matches and the published script says 2.0.7", r.stdout)
        self.assertIn(":2.0.7, :2.0 and :latest are the same image, with 2 architectures", r.stdout)
        self.assertEqual(self.g("log", "-1", "--format=%s"), "release: 2.0.7")
        self.assertNotIn("Co-Authored-By", self.g("log", "-1", "--format=%B"))
        self.assertEqual(self.g("rev-parse", "main", cwd=self.origin), self.head(), "main is pushed")
        self.assertEqual(self.g("rev-parse", "v2.0.7^{commit}", cwd=self.origin), self.head(), "the tag is on the release commit")
        self.assertEqual(self.g("cat-file", "-t", "v2.0.7", cwd=self.origin), "tag", "an annotated tag")
        self.assertIn("- Fixed: the mouse wheel", self.g("show", "HEAD:./CHANGELOG.md"), "the author's text is in the release commit")
        self.assertEqual(self.g("status", "--porcelain"), "")

    def test_no_wait_stops_after_the_tag_and_the_branch_site_of_the_website_moves_to_the_release(self):
        self.write_items()
        r = self.run_release("--no-wait")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("tag v2.0.7 pushed", r.stdout)
        self.assertNotIn("RELEASED", r.stdout)
        self.assertEqual(self.g("rev-parse", "v2.0.7^{commit}", cwd=self.origin), self.head())
        self.assertEqual(self.g("rev-parse", "site", cwd=self.origin), self.head())

    def test_a_branch_site_that_cannot_move_does_not_fail_the_release(self):
        self.g("push", "-q", "origin", "v2.0.6^{commit}:refs/heads/site")
        self.g("commit", "-q", "--allow-empty", "-m", "only on site")
        self.g("push", "-q", "origin", "HEAD:refs/heads/site")
        self.g("reset", "-q", "--hard", "HEAD~1")
        on_site = self.g("rev-parse", "site", cwd=self.origin)
        self.write_items()
        r = self.run_release("--no-wait")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("the branch site was NOT moved", r.stderr)
        self.assertEqual(self.g("rev-parse", "site", cwd=self.origin), on_site)

    def test_a_ci_that_fails_leaves_no_tag_and_names_the_jobs_that_did_not_pass(self):
        self.write_items()
        r = self.run_release(FAKE_CI="fail")
        self.assertEqual(r.returncode, 1)
        self.assertIn("failure linux (ubuntu-24.04)", r.stderr, "the job that failed, although some of its steps passed")
        self.assertNotIn("macos", r.stderr)
        self.assertNotIn("browser tests", r.stderr, "a skipped job is not a failure")
        tags = self.g("tag", "--list", cwd=self.origin)
        self.assertNotIn("v2.0.7", tags)
        self.assertEqual(self.g("tag", "--list", "v2.0.7"), "")


class FailedRelease(ReleaseCase):
    """A gate or a release check that fails leaves the repository as it was, and the one it would push to (its own, not the shared one)."""

    def test_a_gate_that_fails_puts_the_files_back_and_keeps_the_authors_text(self):
        self.write_items()
        head, orig = self.head(), self.read("CHANGELOG.md")
        r = self.run_release(SWARMBOX_RELEASE_CHECK_CMD="false")
        self.assertEqual(r.returncode, 1)
        self.assertIn("the gate failed", r.stderr)
        self.assertEqual(self.read("CHANGELOG.md"), orig, "CHANGELOG.md is untouched")
        self.assertEqual(self.read("changelog.d/20261112-mouse-wheel.md"), ITEMS, "the fragment is kept")
        self.assertEqual(self.read("container/host/VERSION"), "2.0.6\n")
        self.assertIn("SCRIPT_VERSION=2.0.6", self.read("container/host/swarmbox-host"))
        self.assertEqual(self.head(), head)
        self.assertEqual(self.g("status", "--porcelain"), "?? box/changelog.d/20261112-mouse-wheel.md")
        self.assertNotIn("v2.0.7", self.g("tag", "--list", cwd=self.origin))

    def test_a_release_check_that_fails_undoes_the_commit_and_restores_the_files(self):
        self.write_items()
        head, orig = self.head(), self.read("CHANGELOG.md")
        r = self.run_release(SWARMBOX_RELEASE_RCHECK_CMD="false")
        self.assertEqual(r.returncode, 1)
        self.assertIn("release check failed", r.stderr)
        self.assertEqual(self.head(), head, "the release commit was undone")
        self.assertEqual(self.read("CHANGELOG.md"), orig)
        self.assertEqual(self.read("changelog.d/20261112-mouse-wheel.md"), ITEMS)
        self.assertEqual(self.read("container/host/VERSION"), "2.0.6\n")
        self.assertEqual(self.g("rev-parse", "main", cwd=self.origin), head, "nothing was pushed")


class VerifyCase(ReleaseCase):
    """The last part of the script alone (from the wait for the published files on), after a tag that is taken for pushed: a whole release for
    each way the verification can fail would do the same commit, push and tag every time. That a whole release gets there, and passes, is
    FullRelease.test_the_whole_flow_commits_pushes_waits_for_the_ci_tags_and_verifies."""
    READONLY_ORIGIN = True
    VERSIONS, WAIT = "# ---------------------------------------------------------------- preconditions\n", \
        "# ---------------------------------------------------------------- wait for the release and verify it\n"

    def setUp(self):
        super().setUp()
        with open(RELEASE) as f:
            text = f.read()
        for mark in (self.VERSIONS, self.WAIT):
            self.assertEqual(text.count(mark), 1, "release.sh has other sections now")
        self.put("dev/release.sh", text.split(self.VERSIONS)[0] + "slug=example/proj new=2.0.7\n" + text.split(self.WAIT)[1])

    def verify(self, problem, **env):
        r = self.run_release(**env)
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertIn(problem, r.stderr)
        self.assertNotIn("RELEASED", r.stdout)


class PublishedScript(VerifyCase):
    """The published script is verified after the tag: its checksum and the version it reports."""

    def test_a_published_script_whose_checksum_does_not_match_is_a_failure(self):
        self.set_sha("0" * 64)
        self.verify("checksum")

    def test_a_published_script_that_reports_another_version_is_a_failure(self):
        script = "#!/bin/sh\n[ \"$1\" = version ] && echo 2.0.6\n"
        with open(os.path.join(self.fake, "swarmbox"), "w") as f:
            f.write(script)
        self.set_sha(hashlib.sha256(script.encode()).hexdigest())
        self.verify("says '2.0.6', not 2.0.7")


class ImageVerification(VerifyCase):
    """After the tag the script checks that the image tags of the release (2.0.7, 2.0 and latest) are one manifest list with at least two architectures.
    The tags that agree are verified in FullRelease.test_the_whole_flow_commits_pushes_waits_for_the_ci_tags_and_verifies."""

    def test_a_tag_that_is_another_image_or_a_single_architecture_is_a_failure(self):
        write_fake_podman(self.fake)
        for label, manifests in (("the series tag is another image", {"series_digest": "b"}), ("latest is another image", {"latest_digest": "b"}),
                                 ("one architecture", {"new": 1, "series": 1, "latest": 1})):
            with self.subTest(label):
                write_manifests(self.fake, **manifests)
                self.verify("the image tags do not agree", SWARMBOX_RELEASE_NO_IMAGE_CHECK="")


class NoTagMode(ReleaseCase):
    """--no-tag pushes the release commit on main and hands tagging to the protected cut-release workflow."""

    def test_no_tag_pushes_main_without_creating_a_tag(self):
        self.write_items()
        r = self.run_release("--no-tag")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("cut-release.yml", r.stdout)
        tags = subprocess.run(["git", "-C", self.origin, "tag"], capture_output=True, text=True, check=True).stdout.splitlines()
        self.assertNotIn("v2.0.7", tags)
        log = subprocess.run(["git", "-C", self.origin, "log", "-n", "1", "--pretty=%s"], capture_output=True, text=True, check=True).stdout.strip()
        self.assertEqual(log, "release: 2.0.7")


class Housekeeping(unittest.TestCase):
    def test_the_script_parses_and_is_executable_and_linted_by_ci(self):
        self.assertEqual(subprocess.run(["sh", "-n", RELEASE], capture_output=True, text=True).returncode, 0)
        self.assertTrue(os.stat(RELEASE).st_mode & stat.S_IXUSR)
        with open(os.path.join(REPO, ".github", "workflows", "ci.yml")) as f:
            self.assertIn("dev/release.sh", f.read())


if __name__ == "__main__":
    unittest.main()
