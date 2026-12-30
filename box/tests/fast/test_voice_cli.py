"""`swarmbox-voice` answers --help, -h, help and an unknown option as the box's other commands do (tests/fast/test_cli_help.py).

The convention: `--help`, `-h` and `help` print the help on stdout and exit 0; an unknown option prints one line and
"try: swarmbox-voice --help" on stderr and exits 2; no arguments prints the help on stderr and exits 2 (as swarmbox-box). The words run in
this process (main), one of them also as the real program: python3 -m swarmbox_voice, with a temporary HOME and its own run folder.
Run with: python3 -W error tests/fast/test_voice_cli.py
"""
import contextlib
import io
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import voice_support  # noqa: E402

from swarmbox_voice import __main__ as vmain  # noqa: E402

WORDS = ("--help", "-h", "help", "--bogus")


class VoiceCli(unittest.TestCase):
    def voice(self, *args):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            try:
                rc = vmain.main(list(args))
            except SystemExit as e:        # argparse
                rc = e.code or 0
        return subprocess.CompletedProcess(args, rc, out.getvalue(), err.getvalue())

    def test_the_help_words_and_an_unknown_option(self):
        for word in WORDS:
            with self.subTest(word):
                r = self.voice(word)
                if word == "--bogus":
                    self.assertEqual((r.returncode, r.stdout), (2, ""))
                    self.assertEqual(r.stderr.splitlines(), ["swarmbox-voice: unrecognized arguments: --bogus", "try: swarmbox-voice --help"])
                else:
                    self.assertEqual((r.returncode, r.stderr), (0, ""))
                    self.assertTrue(r.stdout.startswith("usage: swarmbox-voice"), r.stdout)
                    self.assertIn("swarmbox-voice serve", r.stdout)

    def test_no_arguments_prints_the_help_on_stderr_and_exits_2(self):
        tmp = tempfile.mkdtemp(prefix="swarmbox-test-voicecli-")
        self.addCleanup(shutil.rmtree, tmp, True)
        env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": tmp, "LANG": "C.UTF-8", "SB_RUN_DIR": os.path.join(tmp, "run"),
               "XDG_RUNTIME_DIR": os.path.join(tmp, "run"), "PYTHONPATH": os.path.join(voice_support.VOICE, "lib"), **voice_support.NO_DOWNLOADS}
        r = subprocess.run([sys.executable, "-B", "-m", "swarmbox_voice"], env=env, cwd=tmp, capture_output=True, text=True,
                           stdin=subprocess.DEVNULL, timeout=30)
        self.assertEqual((r.returncode, r.stdout), (2, ""))
        self.assertTrue(r.stderr.startswith("usage: swarmbox-voice"), r.stderr)


if __name__ == "__main__":
    unittest.main()
