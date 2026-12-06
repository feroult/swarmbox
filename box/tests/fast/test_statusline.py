"""The status line of the agents (container/scripts/swarmbox-statusline.sh): what it prints for the JSON Claude Code or agy hands it.

A real git repository in a temporary folder, a fake HOME so the paths are the same everywhere. Run: python3 tests/fast/test_statusline.py
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

SCRIPT = os.path.join(ROOT, "container", "scripts", "swarmbox-statusline.sh")
AGY_SHIM = os.path.join(ROOT, "container", "addons", "antigravity", "statusline.sh")
SGR = re.compile(r"\x1b\[([0-9;]*)m")


def plain(text):
    return SGR.sub("", text)


def codes(text):
    return {int(c) for m in SGR.findall(text) for c in m.split(";") if c}


@unittest.skipUnless(shutil.which("jq") and shutil.which("git"), "needs jq and git")
class Statusline(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        """one repository for the class (the line only reads it); the test that dirties it puts the file back"""
        cls.tmp = tempfile.mkdtemp(prefix="statusline-")
        cls.addClassCleanup(shutil.rmtree, cls.tmp, ignore_errors=True)
        cls.home = os.path.join(cls.tmp, "home")
        cls.repo = os.path.join(cls.home, "work", "a", "swarmbox")
        os.makedirs(cls.repo)
        git = lambda *a: subprocess.run(("git", "-c", "user.email=t@t", "-c", "user.name=t") + a, cwd=cls.repo, check=True, capture_output=True)
        git("init", "-q", "-b", "main", ".")
        with open(os.path.join(cls.repo, "f"), "w") as f:
            f.write("x\n")
        git("add", "f")
        git("commit", "-q", "-m", "first")

    def run_line(self, doc, raw=None, script=SCRIPT, **env):
        e = {"PATH": os.environ["PATH"], "HOME": self.home, "LANG": "C.UTF-8"}
        e.update(env)
        r = subprocess.run(["bash", script], input=raw if raw is not None else json.dumps(doc), env=e, capture_output=True, text=True, timeout=30)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stderr, "")
        out = r.stdout.rstrip("\n")
        self.assertNotIn("\n", out, "always one line")
        return out

    def claude(self, ctx=34, five=None, week=None, cwd=None, model="Sonnet 5.5"):
        d = {"workspace": {"current_dir": cwd or self.repo}, "model": {"display_name": model}, "context_window": {"used_percentage": ctx}}
        limits = {k: {"used_percentage": v} for k, v in (("five_hour", five), ("seven_day", week)) if v is not None}
        if limits:
            d["rate_limits"] = limits
        return d

    def agy(self, ctx=34, quota=None, width=None, model="Gemini 4 Neon (High)"):
        d = {"product": "antigravity", "workspace": {"current_dir": self.repo}, "model": model,
             "context_window": {"used_percentage": ctx, "total_input_tokens": 88244, "total_output_tokens": 61074}, "cost": {"total_usd": 0.42}}
        if quota is not None:
            d["quota"] = quota
        if width is not None:
            d["terminal_width"] = width
        return d

    def test_the_line_has_the_last_two_folders_the_branch_the_model_and_the_context(self):
        self.assertEqual(plain(self.run_line(self.claude(34.4))), "…/a/swarmbox  main  Sonnet 5.5  34%")

    def test_a_tracked_file_with_changes_adds_the_mark_and_an_untracked_one_does_not(self):
        new, f = os.path.join(self.repo, "new"), os.path.join(self.repo, "f")

        def clean():
            if os.path.exists(new):
                os.unlink(new)
            with open(f, "w") as fh:
                fh.write("x\n")
        self.addCleanup(clean)
        with open(new, "w") as fh:
            fh.write("untracked\n")
        self.assertNotIn(" !", plain(self.run_line(self.claude())))
        with open(f, "a") as fh:
            fh.write("changed\n")
        self.assertIn("main !  ", plain(self.run_line(self.claude())))

    def test_the_home_is_a_tilde_and_a_folder_outside_a_repository_has_no_branch(self):
        self.assertEqual(plain(self.run_line(self.claude(cwd=self.home))), "~  Sonnet 5.5  34%")

    def test_a_limit_appears_only_from_70_and_the_5h_one_first(self):
        self.assertNotIn("5h", plain(self.run_line(self.claude(five=69, week=38))))
        self.assertTrue(plain(self.run_line(self.claude(82, five=93, week=71))).endswith("82%  5h 93%  7d 71%"))

    def test_agy_input_its_model_string_and_quotas_give_the_same_line_without_tokens_or_cost(self):
        quota = {"gemini-weekly": {"remaining_fraction": 0.05, "reset_in_seconds": 560580}, "gemini-5h": {"remaining_fraction": 0.9},
                 "off": {"remaining_fraction": 0.0, "disabled": True}}
        self.assertEqual(plain(self.run_line(self.agy(14.2, quota=quota))), "…/a/swarmbox  main  Gemini 4 Neon (High)  14%  7d 95%")

    def test_the_old_agy_path_still_draws_the_line(self):
        self.assertEqual(plain(self.run_line(self.agy(14), script=AGY_SHIM)), "…/a/swarmbox  main  Gemini 4 Neon (High)  14%")

    def test_the_colors_are_the_terminals_own_and_rise_to_yellow_at_70_and_red_at_90(self):
        self.assertTrue(codes(self.run_line(self.claude(95, five=93, week=75))) <= {0, 31, 33, 34, 35}, "only the 16 colors of the theme")
        self.assertEqual(codes(self.run_line(self.claude(69))) & {31, 33}, set())
        self.assertIn(33, codes(self.run_line(self.claude(70))))
        self.assertNotIn(31, codes(self.run_line(self.claude(89))))
        self.assertIn(31, codes(self.run_line(self.claude(90))))

    def test_no_color_turns_every_escape_off(self):
        out = self.run_line(self.claude(95, 93, 64), NO_COLOR="1")
        self.assertEqual(SGR.findall(out), [])
        self.assertIn("95%  5h 93%", out)

    def test_a_known_width_drops_the_limits_then_the_model_then_the_branch(self):
        d = self.claude(82, five=93, week=71)
        full = plain(self.run_line(d))
        self.assertNotIn("7d", plain(self.run_line(d, COLUMNS=str(len(full) - 1))))
        self.assertEqual(plain(self.run_line(d, COLUMNS="30")), "…/a/swarmbox  main  82%")
        self.assertEqual(plain(self.run_line(d, COLUMNS="10")), "…/a/swarmbox  82%")
        self.assertEqual(plain(self.run_line(self.agy(82, width=25))), "…/a/swarmbox  main  82%", "agy's terminal_width")

    def test_it_never_fails_the_line(self):
        self.assertEqual(self.run_line(None, raw="this is not json"), "")
        self.assertEqual(self.run_line(None, raw=""), "")
        self.assertTrue(plain(self.run_line({"model": {"display_name": "X"}})).endswith("  X"), "no directory: the current one")
        self.assertNotIn("main", plain(self.run_line(self.claude(cwd=os.path.join(self.tmp, "gone", "x")))))

    def bind(self, doc):
        """the session binding the line writes for tab t1 in a run folder of the test's own: <run>/tabs/t1.session.json"""
        run = getattr(self, "_run", None) or tempfile.mkdtemp(prefix="statusline-run-")
        if not getattr(self, "_run", None):
            self._run = run
            self.addCleanup(shutil.rmtree, run, ignore_errors=True)
        self.run_line(doc, HC_TERMINAL_ID="t1", SB_RUN_DIR=run)
        with open(os.path.join(run, "tabs", "t1.session.json"), encoding="utf-8") as f:
            return json.load(f)

    def agy_transcript(self, sid, cli=True):
        """agy's transcript file of session `sid`: under antigravity-cli/brain/ (where agy 1.5.25 writes it) or antigravity/brain/"""
        p = os.path.join(self.home, ".gemini", "antigravity-cli" if cli else "antigravity", "brain", sid, ".system_generated", "logs",
                         "transcript.jsonl")
        os.makedirs(os.path.dirname(p), exist_ok=True)
        open(p, "a").close()
        self.addCleanup(shutil.rmtree, os.path.join(self.home, ".gemini"), ignore_errors=True)
        return p

    def test_agy_reported_transcript_that_is_not_there_binds_the_one_under_antigravity_cli(self):
        sid = "b30bc4e5"
        real = self.agy_transcript(sid)
        said = os.path.join(self.home, ".gemini", "antigravity", "brain", sid, ".system_generated", "logs", "transcript.jsonl")
        d = dict(self.agy(), session_id=sid, transcript_path=said)
        self.assertEqual(self.bind(d)["transcript_path"], real)
        self.agy_transcript(sid, cli=False)                         # once the path agy gives exists, it is the one
        self.assertEqual(self.bind(d)["transcript_path"], said)

    def test_the_binding_is_written_again_when_only_the_transcript_path_changes(self):
        d = dict(self.claude(), session_id="s1", transcript_path="/nowhere/a.jsonl")
        self.assertEqual(self.bind(d)["transcript_path"], "/nowhere/a.jsonl")
        self.assertEqual(self.bind(dict(d, transcript_path="/nowhere/b.jsonl"))["transcript_path"], "/nowhere/b.jsonl")


if __name__ == "__main__":
    unittest.main(verbosity=2)
