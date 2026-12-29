"""The launcher of the blocks of the box (container/scripts/swarmbox-block.sh): the locale it gives them, and whom `restart` may signal.

The real launcher in front of a block that says what it got; everything in a mktemp folder. Run with: python3 -W error tests/fast/test_block_launcher.py
"""
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from api_support import launcher  # noqa: E402
from helpers import ROOT  # noqa: E402


class Launcher(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="sbl-", dir="/tmp")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.program = launcher(self, "core")
        os.makedirs(os.path.join(self.tmp, "blocks", "core"))
        with open(os.path.join(self.tmp, "blocks", "core", "main.mjs"), "w") as f:
            f.write("const { LANG, LC_ALL, LC_CTYPE } = process.env; console.log([LC_ALL, LC_CTYPE, LANG].find(Boolean));")

    def run_it(self, word, **env):
        base = {"PATH": os.environ["PATH"], "HOME": self.tmp, "SWARMBOX_TEST_LIB": os.path.join(ROOT, "container", "scripts"),
                "SWARMBOX_TEST_BLOCKS_DIR": os.path.join(self.tmp, "blocks"), "SWARMBOX_TEST_RUN_DIR": self.tmp}
        return subprocess.run(["bash", self.program, word], env=dict(base, **env), capture_output=True, text=True, timeout=30)

    def test_a_block_has_a_utf8_locale_whatever_the_host_said_so_an_accent_typed_alone_is_not_dropped(self):
        for given, got in (({}, "C.UTF-8"), ({"LANG": "C"}, "C.UTF-8"), ({"LANG": "pt_BR.UTF-8"}, "pt_BR.UTF-8"), ({"LC_ALL": "POSIX", "LANG": "pt_BR.UTF-8"}, "C.UTF-8"),
                           ({"LC_CTYPE": "C", "LANG": "en_US.utf8"}, "C.UTF-8")):
            r = self.run_it("run", **given)
            self.assertEqual((r.stdout.strip(), r.returncode), (got, 0), (given, r.stderr))

    def test_a_service_runs_in_the_small_mode_of_node_and_what_it_starts_does_not(self):
        with open(os.path.join(self.tmp, "blocks", "core", "main.mjs"), "w") as f:
            f.write("import { execFileSync } from 'node:child_process'; const small = 'typeof WebAssembly';"
                    "console.log(eval(small), String(execFileSync('node', ['-p', small])).trim());")
        self.assertEqual(self.run_it("run").stdout.split(), ["undefined", "object"])

    def test_restart_signals_the_supervisor_that_the_file_names_and_nothing_else(self):
        child = subprocess.Popen(["sleep", "60"])
        self.addCleanup(child.wait)
        self.addCleanup(child.kill)
        gone = subprocess.Popen(["true"])
        gone.wait()
        self.assertNotEqual(self.run_it("restart").returncode, 0, "no supervisor")
        for bad in ("", "0", "1", "-1", "x", "12 34", str(gone.pid)):
            with open(os.path.join(self.tmp, "core-supervisor.pid"), "w") as f:
                f.write(bad + "\n")
            r = self.run_it("restart")
            self.assertEqual((r.returncode, r.stdout), (1, ""), bad)
        self.assertIsNone(child.poll())
        with open(os.path.join(self.tmp, "core-supervisor.pid"), "w") as f:
            f.write("%d\n" % child.pid)
        self.assertEqual(self.run_it("restart").returncode, 0)
        self.assertEqual(child.wait(10), -signal.SIGUSR1)

    def test_what_it_does_not_know_is_a_usage_error(self):
        self.assertEqual((self.run_it("fly").returncode, self.run_it("--help").returncode), (2, 0))


if __name__ == "__main__":
    unittest.main()
