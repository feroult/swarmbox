"""The in-box commands (container/scripts/swarmbox-*) answer --help, -h, help and an unknown option the same way.

The convention: `--help`, `-h` and `help` print the help on stdout and exit 0; an unknown command or option prints one line and
"try: <cmd> --help" on stderr and exits 2. The commands whose contract is JSON on stdout (swarmbox-tabs, -worktree, -pins, -state)
print their {"err": "usage", ...} there instead, still with exit 2. Each command runs once per word, with a temporary HOME and no box.
"""
import concurrent.futures
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SCRIPTS = os.path.join(ROOT, "container", "scripts")

JSON_ERRORS = {"swarmbox-tabs.py", "swarmbox-worktree.py", "swarmbox-pins.py", "swarmbox-state.py"}
# not covered here, each for its reason
OTHERS = {
    "swarmbox-doctor.py": "its command line is being reworked with its log checks",
    "swarmbox-addon.sh": "shared with the host's `swarmbox addon`: a usage error is 64 there (test_addon_manifest)",
    "swarmbox-install.sh": "runs as `podman run IMAGE install`, outside the box; it has no `help` word",
    "swarmbox-attach.sh": "sourced by the shell, not a command",
}
WORDS = ("--help", "-h", "help", "--bogus")


def scripts():
    return sorted(n for n in os.listdir(SCRIPTS) if n.startswith("swarmbox-") and n.endswith((".py", ".sh")) and n not in OTHERS)


def interpreter(path):
    with open(path) as f:
        first = f.readline()
    if "python" in first:
        return [sys.executable]
    return ["bash"] if "bash" in first else ["sh"]


class Help(unittest.TestCase):
    def test_every_command_answers_help_and_an_unknown_option_alike(self):
        tmp = tempfile.mkdtemp(prefix="swarmbox-test-clihelp-")
        self.addCleanup(shutil.rmtree, tmp, True)
        env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": tmp, "LANG": "C.UTF-8",
               "XDG_CONFIG_HOME": os.path.join(tmp, "config"), "XDG_DATA_HOME": os.path.join(tmp, "data"),
               "XDG_STATE_HOME": os.path.join(tmp, "state"), "XDG_RUNTIME_DIR": os.path.join(tmp, "run"),
               "SB_RUN_DIR": os.path.join(tmp, "run"), "SWARMBOX_TEST_RUN_DIR": os.path.join(tmp, "run"),
               "SWARMBOX_TEST_LIB": SCRIPTS}

        def run(item):
            name, word = item
            path = os.path.join(SCRIPTS, name)
            r = subprocess.run(interpreter(path) + [path, word], env=env, cwd=tmp, capture_output=True, text=True,
                               stdin=subprocess.DEVNULL, timeout=30)
            return name, word, r

        items = [(n, w) for n in scripts() for w in WORDS]
        with concurrent.futures.ThreadPoolExecutor(max_workers=1 if os.environ.get("SWARMBOX_RUNNER_PARALLEL") else 8) as pool:
            results = list(pool.map(run, items))
        self.assertGreaterEqual(len(results), 40)
        for name, word, r in results:
            base = name.rsplit(".", 1)[0]
            with self.subTest(cmd=name, word=word):
                if word != "--bogus":
                    self.assertEqual((r.returncode, r.stderr), (0, ""))
                    self.assertTrue(r.stdout.strip())
                elif name in JSON_ERRORS:
                    self.assertEqual(r.returncode, 2)
                    self.assertEqual(json.loads(r.stdout)["err"], "usage")
                else:
                    self.assertEqual((r.returncode, r.stdout), (2, ""))
                    self.assertIn("%s --help" % base, r.stderr)


if __name__ == "__main__":
    unittest.main()
