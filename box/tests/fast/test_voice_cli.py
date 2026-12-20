"""`swarmbox-voice` answers --help, -h, help and an unknown option as the box's other commands do (tests/fast/test_cli_help.py).

The convention: `--help`, `-h` and `help` print the help on stdout and exit 0; an unknown option prints one line and
"try: swarmbox-voice --help" on stderr and exits 2; no arguments prints the help on stderr and exits 2 (as swarmbox-box and
swarmbox-bus). Real program: python3 -m swarmbox_voice, with a temporary HOME and its own run folder, so no bus is reached.
Run with: python3 -W error tests/fast/test_voice_cli.py
"""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import voice_support  # noqa: E402

WORDS = ("--help", "-h", "help", "--bogus")


class VoiceCli(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-voicecli-")
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def voice(self, *args):
        run = os.path.join(self.tmp, "run")
        env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": self.tmp, "LANG": "C.UTF-8", "SB_RUN_DIR": run,
               "SB_BUS_SOCKET": os.path.join(run, "bus.sock"), "XDG_RUNTIME_DIR": run,
               "PYTHONPATH": os.path.join(voice_support.VOICE, "lib"), **voice_support.NO_DOWNLOADS}
        return subprocess.run([sys.executable, "-B", "-m", "swarmbox_voice", *args], env=env, cwd=self.tmp, capture_output=True,
                              text=True, stdin=subprocess.DEVNULL, timeout=30)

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
                    self.assertIn("swarmbox-voice say TEXT", r.stdout)

    def test_no_arguments_prints_the_help_on_stderr_and_exits_2(self):
        r = self.voice()
        self.assertEqual((r.returncode, r.stdout), (2, ""))
        self.assertTrue(r.stderr.startswith("usage: swarmbox-voice"), r.stderr)


if __name__ == "__main__":
    unittest.main()
