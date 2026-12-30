"""swarmbox-models answers as the box's other commands do (the convention of tests/fast/test_cli_help.py).

`--help`, `-h` and `help` print the help on stdout and exit 0; an unknown option is one line and "try: swarmbox-models --help" on
stderr, exit 2; no command prints the help on stderr, exit 2 (a usage error, as swarmbox-open or swarmbox-agents do); an unknown model
is exit 2 in fetch, remove, tune and params alike. Offline paths only: no Hub, and the service port is one of the test's own.

No network, no GPU. Run: python3 -W error tests/fast/test_models_cli.py
"""
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import models_support  # noqa: E402
from models_support import LIB, SCRIPTS  # noqa: E402


def free_port():
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    port = s.getsockname()[1]
    s.close()
    return port


# Without SWARMBOX_TEST_MODELS_PORT the command talks to 127.0.0.1:17690, the live box's service: every run here has its own port.
PORT = str(free_port())
assert PORT and PORT != "17690", "SWARMBOX_TEST_MODELS_PORT must be a free port of the test's own"


class Cli(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-models-cli.")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        os.makedirs(os.path.join(self.tmp, "prefix", "models"))
        self.env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": self.tmp, "LANG": "C.UTF-8",
                    "PYTHONPATH": "%s:%s" % (LIB, SCRIPTS), "SWARMBOX_TEST_LIB": SCRIPTS,
                    "XDG_CONFIG_HOME": os.path.join(self.tmp, "config"), "XDG_STATE_HOME": os.path.join(self.tmp, "state"),
                    "SB_RUN_DIR": os.path.join(self.tmp, "run"), "SWARMBOX_TEST_MODELS_PREFIX": os.path.join(self.tmp, "prefix"),
                    "SWARMBOX_TEST_HF_URL": "http://127.0.0.1:%d" % free_port(), "SWARMBOX_TEST_GPU_FREE_MB": "none",
                    "SWARMBOX_TEST_MODELS_PORT": PORT}

    def cli(self, *args, process=False):
        if not self.env.get("SWARMBOX_TEST_MODELS_PORT"):
            raise AssertionError("SWARMBOX_TEST_MODELS_PORT is not set: the command would reach the live service")
        if not process:
            return models_support.run(args, self.env)
        return subprocess.run([sys.executable, "-B", "-m", "swarmbox_models", *args], env=self.env, cwd=self.tmp, capture_output=True,
                              text=True, stdin=subprocess.DEVNULL, timeout=30)

    def test_help_words_print_the_help_on_stdout_and_exit_0(self):
        for word in ("--help", "-h", "help"):
            with self.subTest(word=word):
                r = self.cli(word, process=word == "--help")       # one of them as the program itself
                self.assertEqual((r.returncode, r.stderr), (0, ""))
                self.assertIn("swarmbox-models fetch NAME", r.stdout)
                self.assertIn("swarmbox-models engine", r.stdout, "the docstring lists every command")

    def test_an_unknown_option_is_one_line_and_a_pointer_to_help(self):
        r = self.cli("--bogus", process=True)
        self.assertEqual((r.returncode, r.stdout), (2, ""))
        lines = r.stderr.strip().splitlines()
        self.assertEqual(len(lines), 2, r.stderr)
        self.assertIn("--bogus", lines[0])
        self.assertEqual(lines[1], "try: swarmbox-models --help")

    def test_no_command_is_a_usage_error_with_the_help_on_stderr(self):
        r = self.cli()
        self.assertEqual((r.returncode, r.stdout), (2, ""))
        self.assertIn("swarmbox-models fetch NAME", r.stderr)

    def test_an_unknown_model_is_the_same_usage_error_in_every_command(self):
        for cmd in ("fetch", "remove", "tune", "params"):
            with self.subTest(cmd=cmd):
                r = self.cli(cmd, "no-such-model")
                self.assertEqual((r.returncode, r.stdout), (2, ""))
                self.assertEqual(r.stderr.count("\n"), 1, r.stderr)
                self.assertIn("unknown model 'no-such-model'", r.stderr)
                self.assertNotIn("Traceback", r.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
