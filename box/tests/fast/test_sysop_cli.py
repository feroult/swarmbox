"""swarmbox-sysop's command line follows the convention of the in-box commands, and docs/sysop.md's settings table follows config.DEFAULTS.

The convention (tests/fast/test_cli_help.py): `--help`, `-h` and `help` print the help on stdout and exit 0; an unknown option prints one
line and "try: swarmbox-sysop --help" on stderr and exits 2. Help and parse errors end before any bus call: the service is never started,
and SB_RUN_DIR and SB_STATE_DIR point at a temporary folder anyway.
"""
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import clean_env  # noqa: E402,F401

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
LIB = os.path.join(ROOT, "container", "addons", "sysop", "lib")
DOC = os.path.join(ROOT, "docs", "sysop.md")
sys.path.insert(0, LIB)

from swarmbox_sysop import config  # noqa: E402
from sysop_support import run_cli  # noqa: E402

WORDS = ("--help", "-h", "help", "--bogus")


class Help(unittest.TestCase):
    def test_help_words_and_an_unknown_option(self):
        tmp = tempfile.mkdtemp(prefix="swarmbox-test-sysopcli-")
        self.addCleanup(shutil.rmtree, tmp, True)
        env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": tmp, "LANG": "C.UTF-8", "PYTHONPATH": LIB,
               "XDG_STATE_HOME": os.path.join(tmp, "state"), "SB_RUN_DIR": os.path.join(tmp, "run"),
               "SB_STATE_DIR": os.path.join(tmp, "state")}
        for word in WORDS:
            if word == "--help":       # one of them as the program itself
                r = subprocess.run([sys.executable, "-B", "-m", "swarmbox_sysop", word], env=env, cwd=tmp, capture_output=True, text=True,
                                   stdin=subprocess.DEVNULL, timeout=30)
            else:
                r = subprocess.CompletedProcess(word, *run_cli(env, word))
            with self.subTest(word=word):
                if word != "--bogus":
                    self.assertEqual((r.returncode, r.stderr), (0, ""))
                    self.assertIn("usage: swarmbox-sysop", r.stdout)
                    self.assertNotIn("SUPPRESS", r.stdout)
                else:
                    self.assertEqual((r.returncode, r.stdout), (2, ""))
                    self.assertEqual(r.stderr.splitlines()[1:], ["try: swarmbox-sysop --help"])


class SettingsTable(unittest.TestCase):
    def test_every_default_of_the_code_is_in_the_docs_table(self):
        rows = {}
        with open(DOC, encoding="utf-8") as f:
            for line in f:
                m = re.match(r"\| `([^`]+)` \| `([^`]*)` \|", line)
                if m:
                    rows[m.group(1)] = m.group(2)
        for key, default in config.DEFAULTS.items():
            with self.subTest(key=key):
                name = "sysop." + key if "sysop." + key in rows else config.ENV[key]
                self.assertIn(name, rows)
                self.assertEqual(rows[name], default)


if __name__ == "__main__":
    unittest.main()
