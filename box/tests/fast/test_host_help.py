"""Every word the host's `swarmbox` handles itself answers `--help` and a usage error by the box's command-line convention.

`swarmbox WORD --help` prints that word's help on stdout and exits 0; `swarmbox WORD --bogus` prints one line saying what was wrong
and "try: swarmbox WORD --help" on stderr, and exits 2. The words are read from the dispatcher (the last `case` of the script), so a
new word is covered without editing this file. A temporary HOME and XDG_* and a fake `podman` that records any call keep every run
away from a box.
"""
import concurrent.futures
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
HOST = os.path.join(ROOT, "container", "host", "swarmbox-host")


def dispatcher_words():
    with open(HOST, encoding="utf-8") as f:
        text = f.read()
    block = text[text.rindex("\ncase ${1-} in\n"):]
    block = block[:block.index("\nesac")]
    return re.findall(r"^    ([a-z][a-z-]*)\) shift; ", block, re.M)


class HostHelp(unittest.TestCase):
    def test_every_word_answers_help_and_a_bogus_option(self):
        words = dispatcher_words()
        self.assertIn("config", words)
        tmp = tempfile.mkdtemp(prefix="swarmbox-test-hosthelp-")
        self.addCleanup(shutil.rmtree, tmp, True)
        fake = os.path.join(tmp, "bin")
        os.mkdir(fake)
        called = os.path.join(tmp, "podman-called")
        with open(os.path.join(fake, "podman"), "w") as f:
            f.write('#!/bin/sh\necho "$*" >> "%s"\nexit 1\n' % called)
        os.chmod(os.path.join(fake, "podman"), 0o755)
        env = {"PATH": fake + ":/usr/bin:/bin", "HOME": tmp, "LANG": "C.UTF-8",
               "XDG_CONFIG_HOME": os.path.join(tmp, "config"), "XDG_DATA_HOME": os.path.join(tmp, "data"),
               "XDG_STATE_HOME": os.path.join(tmp, "state"), "XDG_RUNTIME_DIR": os.path.join(tmp, "run")}

        def run(item):
            word, arg = item
            return word, arg, subprocess.run(["sh", HOST, word, arg], env=env, cwd=tmp, capture_output=True, text=True,
                                             stdin=subprocess.DEVNULL, timeout=30)

        items = [(w, a) for w in words for a in ("--help", "--bogus")]
        with concurrent.futures.ThreadPoolExecutor(max_workers=1 if os.environ.get("SWARMBOX_RUNNER_PARALLEL") else 8) as pool:
            results = list(pool.map(run, items))
        for word, arg, r in results:
            with self.subTest(word=word, arg=arg):
                if arg == "--help":
                    self.assertEqual((r.returncode, r.stderr), (0, ""))
                    self.assertTrue(r.stdout.startswith("usage: swarmbox %s" % word), r.stdout)
                else:
                    self.assertEqual((r.returncode, r.stdout), (2, ""), r.stderr)
                    self.assertLessEqual(len(r.stderr.splitlines()), 2, r.stderr)
                    self.assertIn("try: swarmbox %s --help" % word, r.stderr)
        self.assertFalse(os.path.exists(called), "podman was called")


if __name__ == "__main__":
    unittest.main()
