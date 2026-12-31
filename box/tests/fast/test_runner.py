"""The test runner tests/run.sh (a front end of tests/support/runner.py).

The runner runs every selected test file as `python3 [-W error] file` under tests/support/reap_run.py, reads the count of tests from the
unittest summary and prints one line per file ("<file> <status> <ran> tests, <skipped> skipped, <s> s") and a total. The selectors
are the folders tests/fast, tests/slow and tests/e2e, and the macos list. These tests run it on a few small files only; they never run
a whole suite from inside the suite.
Run: python3 tests/fast/test_runner.py
"""
import contextlib
import io
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import shutil
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402
import areas  # noqa: E402
import reads  # noqa: E402
import runner as runner_mod  # noqa: E402

# the runners these tests start never write the timing cache of the user (a test that needs one points it at a temporary file)
os.environ["SWARMBOX_TEST_TIMINGS"] = ""
RUNNER = os.path.join(ROOT, "tests", "run.sh")
TESTS = os.path.join(ROOT, "tests")


def run(*args, env=None):
    return subprocess.run(["sh", RUNNER, *args], capture_output=True, text=True, cwd=ROOT, timeout=300, env=env)


def run_inproc(*args, env=None):
    """Run runner.main(args) in-process without spawning sh + python3, returning a CompletedProcess-like result."""
    out, err = io.StringIO(), io.StringIO()
    tests_dir = (env or {}).get("SWARMBOX_TESTS_DIR") or TESTS
    old_tests = runner_mod.TESTS
    old_use_fork = runner_mod.USE_FORK
    use_fork = (
        sys.platform.startswith("linux")
        and hasattr(os, "fork")
        and not (env or os.environ).get("SWARMBOX_RUNNER_SUBPROCESS")
    )
    runner_mod.TESTS = tests_dir
    runner_mod.USE_FORK = use_fork
    rc = 0
    try:
        with contextlib.ExitStack() as stack:
            if env is not None:
                stack.enter_context(mock.patch.dict(os.environ, env, clear=True))
            stack.enter_context(contextlib.redirect_stdout(out))
            stack.enter_context(contextlib.redirect_stderr(err))
            try:
                rc = runner_mod.main(list(args))
            except SystemExit as e:
                if e.code is None:
                    rc = 0
                elif isinstance(e.code, int):
                    rc = e.code
                else:
                    err.write("%s\n" % (e.code,))
                    rc = 1
    finally:
        runner_mod.TESTS = old_tests
        runner_mod.USE_FORK = old_use_fork
    return subprocess.CompletedProcess(["runner", *args], rc, out.getvalue(), err.getvalue())


def on_disk(layer):
    out = []
    for base, prefix in ((TESTS, ""), (areas.WEB_TESTS, "web/")):
        d = os.path.join(base, layer)
        out += sorted("%s%s/%s" % (prefix, layer, f) for f in (os.listdir(d) if os.path.isdir(d) else ()) if re.match(r"test_.*\.(py|mjs)$", f))
    return out


def fake_tests(files):
    """A tests folder of its own (SWARMBOX_TESTS_DIR) with the given fast files; returns (folder, env)."""
    tmp = tempfile.mkdtemp(prefix="swarmbox-test-runner.")
    os.mkdir(os.path.join(tmp, "fast"))
    for name, body in files.items():
        with open(os.path.join(tmp, "fast", name), "w") as f:
            f.write(body)
    return tmp, dict(os.environ, SWARMBOX_TESTS_DIR=tmp)


def fake_git_repo(test_files, extra_files=None):
    """A temporary git repo with tests/fast/ files committed; returns (repo_dir, env)."""
    tmp = tempfile.mkdtemp(prefix="swarmbox-test-runner-git.")
    os.makedirs(os.path.join(tmp, "tests", "fast"))
    for name, body in test_files.items():
        with open(os.path.join(tmp, "tests", "fast", name), "w") as f:
            f.write(body)
    for rel, body in (extra_files or {}).items():
        p = os.path.join(tmp, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "w") as f:
            f.write(body)
    git_env = dict(os.environ, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@t", GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@t")
    subprocess.run(["git", "init", "-q"], cwd=tmp, check=True, env=git_env)
    subprocess.run(["git", "add", "."], cwd=tmp, check=True, env=git_env)
    subprocess.run(["git", "commit", "-q", "-m", "init"], cwd=tmp, check=True, env=git_env)
    env = dict(os.environ, SWARMBOX_TESTS_DIR=os.path.join(tmp, "tests"))
    return tmp, env


GOOD = "import unittest\nclass T(unittest.TestCase):\n    def test_x(self):\n        pass\nunittest.main()\n"
BAD = "import unittest\nclass T(unittest.TestCase):\n    def test_x(self):\n        self.fail('no')\nunittest.main()\n"


class Runner(unittest.TestCase):
    def test_is_posix_sh_and_selectors_list_their_folders(self):
        with open(RUNNER) as f:
            self.assertEqual(f.readline().rstrip("\n"), "#!/bin/sh")
        p = run("fast", "--list")
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertEqual(p.stdout.split(), on_disk("fast"), "fast")
        for sel, want in (("slow", on_disk("slow")), ("all", on_disk("fast") + on_disk("slow"))):
            p = run_inproc(sel, "--list")
            self.assertEqual(p.returncode, 0, p.stderr)
            self.assertEqual(p.stdout.split(), want, sel)
        self.assertEqual(run_inproc("--list").stdout.split(), on_disk("fast"), "fast is the default")
        e2e = run_inproc("e2e", "--list").stdout.split()
        self.assertTrue(all(x.startswith("e2e/") and x.endswith(".sh") for x in e2e), "e2e runs only the wrappers that start the container: %s" % e2e)
        self.assertFalse([x for x in run_inproc("all", "--list").stdout.split() if x.startswith("e2e/")], "the e2e harnesses are never part of all")

    def test_shuffle_prints_its_seed_and_the_same_seed_gives_the_same_order(self):
        tmp, env = fake_tests({"test_%s.py" % c: GOOD for c in "abcdef"})
        self.addCleanup(shutil.rmtree, tmp, True)
        first = run_inproc("fast", "-v", "-j", "1", "--shuffle", "7", env=env).stdout
        self.assertIn("shuffle seed 7", first)
        again = run_inproc("fast", "-v", "-j", "1", "--shuffle", "7", env=env).stdout
        order = lambda t: [l.split()[0] for l in t.splitlines() if l.endswith("s") and " OK " in l]  # noqa: E731
        self.assertEqual(len(order(first)), 6)
        self.assertEqual(order(first), order(again))

    def test_the_macos_list_names_fast_files_only(self):
        p = run_inproc("macos", "--list")
        self.assertEqual(p.returncode, 0, p.stderr)
        listed = p.stdout.split()
        self.assertGreater(len(listed), 10)
        self.assertTrue(set(listed) <= set(on_disk("fast")), set(listed) - set(on_disk("fast")))

    def test_only_runs_the_named_files_an_unknown_name_is_an_error_and_repeat_runs_each_n_times(self):
        tmp, env = fake_tests({"test_good.py": GOOD, "test_other.py": GOOD})
        self.addCleanup(shutil.rmtree, tmp, True)
        p = run_inproc("--only", "test_good.py,test_probe_missing.py", env=env)
        self.assertEqual(p.returncode, 2, p.stdout + p.stderr)
        self.assertIn("test_probe_missing.py", p.stderr)
        # compact by default: no per-file OK line, concise summary only
        p_compact = run_inproc("--only", "test_good.py", "--werror", env=env)
        self.assertEqual(p_compact.returncode, 0, p_compact.stdout + p_compact.stderr)
        self.assertNotIn("test_good.py OK", p_compact.stdout)
        self.assertNotIn("%", p_compact.stdout + p_compact.stderr, "how far it is, is for a terminal")
        self.assertRegex(p_compact.stdout, r"(?m)^TOTAL 1 files, (\d+) tests, 0 failed files")
        self.assertNotIn("slowest files:", p_compact.stdout)
        # --timings shows slowest files; -v / SWARMBOX_TEST_VERBOSE=1 shows per-file OK lines
        p_timings = run_inproc("--only", "fast/test_good.py", "--timings", env=env)
        self.assertEqual(p_timings.returncode, 0, p_timings.stdout + p_timings.stderr)
        self.assertIn("slowest files:", p_timings.stdout)
        p = run_inproc("--only", "test_good.py", "-v", "--werror", env=env)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertRegex(p.stdout, r"(?m)^fast/test_good\.py OK \d+ tests, \d+ skipped, [\d.]+ s$")
        self.assertRegex(p.stdout, r"(?m)^TOTAL 1 files, (\d+) tests, 0 failed files")
        self.assertIn("slowest files:", p.stdout)
        self.assertNotIn("test_other.py", p.stdout)
        p_env_v = run_inproc("--only", "test_good.py", env=dict(env, SWARMBOX_TEST_VERBOSE="1"))
        self.assertRegex(p_env_v.stdout, r"(?m)^fast/test_good\.py OK 1 tests")
        self.assertEqual(run_inproc("slow", "--only", "test_good.py", env=env).returncode, 2, "test_good.py is not a slow test")
        p = run_inproc("--only", "test_good.py", "-v", "--repeat", "2", env=env)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertEqual(len(re.findall(r"(?m)^fast/test_good\.py OK", p.stdout)), 2)
        self.assertIn("TOTAL 2 runs", p.stdout)

    def test_a_failing_file_makes_the_runner_fail_and_files_run_in_parallel(self):
        tmp, env = fake_tests({"test_bad.py": BAD, "test_good.py": GOOD})
        self.addCleanup(shutil.rmtree, tmp, True)
        for j in ("1", "2"):
            p = run_inproc("-j", j, env=env)
            self.assertEqual(p.returncode, 1, p.stdout + p.stderr)
            self.assertRegex(p.stdout, r"(?m)^fast/test_bad\.py FAIL")
            self.assertIn("    rerun: sh tests/run.sh --only fast/test_bad.py", p.stdout)
            self.assertNotIn("test_good.py OK", p.stdout)
            self.assertRegex(p.stdout, r"TOTAL 2 files, 2 tests, 1 failed files")
        p = run_inproc("-v", "--github", env=env)
        self.assertRegex(p.stdout, r"(?m)^fast/test_good\.py OK 1 tests")
        self.assertIn("::error title=fast/test_bad.py failed::", p.stdout)
        # the default -j is the CPUs up to MAX_DEFAULT_JOBS (an explicit -j may be larger)
        self.assertIn("-j %d)" % min(os.cpu_count() or 2, runner_mod.MAX_DEFAULT_JOBS), p.stdout)

    def test_failure_output_extracts_actionable_block_beyond_15_lines(self):
        verbose_fail = (
            "import unittest\n"
            "class T(unittest.TestCase):\n"
            "    def test_x(self):\n"
            "        self.fail('ROOT_CAUSE_MARKER\\n' + '\\n'.join('detail %d' % i for i in range(25)))\n"
            "unittest.main()\n"
        )
        tmp, env = fake_tests({"test_long_fail.py": verbose_fail})
        self.addCleanup(shutil.rmtree, tmp, True)
        p = run_inproc(env=env)
        self.assertEqual(p.returncode, 1)
        self.assertIn("ROOT_CAUSE_MARKER", p.stdout, "failure extraction must preserve the first FAIL header, not only the last 15 lines")
        self.assertIn("    rerun: sh tests/run.sh --only fast/test_long_fail.py", p.stdout)

    def test_a_file_gets_no_terminal_and_the_terminal_of_the_runner_is_left_as_it_was(self):
        """A file once started a full-screen panel on the developer's terminal and left it in raw mode (the lines of the output no longer returned to
        the first column). The runner gives every file /dev/null as its stdin, and puts its own terminal back whatever happened."""
        import pty
        import select
        import termios
        body = ("import os, unittest\nclass T(unittest.TestCase):\n    def test_no_terminal(self):\n"
                "        self.assertFalse(os.isatty(0))\nunittest.main()\n")
        tmp, env = fake_tests({"test_tty.py": body})
        self.addCleanup(shutil.rmtree, tmp, True)
        master, slave = pty.openpty()
        self.addCleanup(os.close, master)
        self.addCleanup(os.close, slave)
        before = termios.tcgetattr(slave)
        p = subprocess.Popen(["sh", RUNNER], stdin=slave, stdout=slave, stderr=slave, env=env, cwd=ROOT, start_new_session=True)
        out = b""
        deadline = time.time() + 120
        while p.poll() is None and time.time() < deadline:
            if select.select([master], [], [], 0.02)[0]:
                out += os.read(master, 65536)
        self.assertEqual(p.poll(), 0, out.decode(errors="replace"))
        self.assertRegex(out.decode(), r"\r +\d+%  0/1 files, 0 failed, 0 s\x1b\[K", "on a terminal it says at once how far it is")
        self.assertRegex(out.decode(), r"\r\x1b\[KTOTAL 1 files", "and that line is gone before the next")
        try:
            after = termios.tcgetattr(slave)
        except termios.error:
            return       # macOS: the terminal of a session that has ended cannot be asked any more; nothing of it is left to be found changed
        self.assertEqual(after, before, "the runner left its terminal changed")

    def test_a_file_over_its_time_limit_is_killed_and_reported(self):
        tmp, env = fake_tests({"test_hang.py": "import time\ntime.sleep(60)\n"})
        self.addCleanup(shutil.rmtree, tmp, True)
        p = run_inproc("--timeout", "0.05", env=env)
        self.assertEqual(p.returncode, 1, p.stdout + p.stderr)
        self.assertRegex(p.stdout, r"(?m)^fast/test_hang\.py FAIL")
        self.assertIn("time limit", p.stdout)

    def test_multi_class_file_shards_safely_and_respects_module_hooks(self):
        sharded = (
            "import unittest\n"
            "class A(unittest.TestCase):\n    def test_a(self): pass\n"
            "class B(unittest.TestCase):\n    def test_b(self): pass\n"
            "class C(unittest.TestCase):\n    @unittest.skip('s')\n    def test_c(self): pass\n"
            "if __name__ == '__main__':\n    unittest.main()\n"
        )
        tmp_log = tempfile.mkdtemp(prefix="swarmbox-test-runner.")
        self.addCleanup(shutil.rmtree, tmp_log, True)
        hook_file = os.path.join(tmp_log, "hooks")
        hooked = (
            "import unittest\n"
            "def setUpModule():\n    open(%r, 'a').write('x')\n"
            "class A(unittest.TestCase):\n    def test_a(self): pass\n"
            "class B(unittest.TestCase):\n    def test_b(self): pass\n"
            "if __name__ == '__main__':\n    unittest.main()\n" % hook_file
        )
        folder, env = fake_tests({"test_sharded.py": sharded, "test_hooked.py": hooked})
        self.addCleanup(shutil.rmtree, folder, True)
        p = run_inproc("-v", "-j", "4", env=env)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertRegex(p.stdout, r"(?m)^fast/test_sharded\.py OK 3 tests, 1 skipped, [\d.]+ s$")
        self.assertRegex(p.stdout, r"(?m)^fast/test_hooked\.py OK 2 tests, 0 skipped, [\d.]+ s$")
        self.assertRegex(p.stdout, r"TOTAL 2 files, 5 tests, 0 failed files")
        with open(hook_file) as f:
            self.assertEqual(f.read(), "x", "setUpModule must run once, not once per class")

    def test_aggregate_shards_sums_active_work_without_queue_gap_inflation(self):
        shards = [
            {"file": "fast/test_x.py", "rc": 0, "timeout": False, "ran": 3, "skipped": 0, "skips": {},
             "secs": 0.6, "reaped": 0, "text": "ok", "start": 100.0, "end": 100.6},
            {"file": "fast/test_x.py", "rc": 0, "timeout": False, "ran": 2, "skipped": 0, "skips": {},
             "secs": 0.4, "reaped": 0, "text": "ok", "start": 135.0, "end": 135.4},
        ]
        agg = runner_mod._aggregate_shards("fast/test_x.py", shards)
        self.assertEqual(agg["secs"], 0.6, "queue gap between shards must not inflate duration")
        self.assertEqual(agg["shard_max"], 0.6)
        self.assertEqual(agg["work_secs"], 1.0)
        self.assertEqual(agg["shards"], 2)
        self.assertEqual(agg["ran"], 5)
        # A bloated 20s file sharded into 10 x 2.0s shards is STILL caught by over_budget
        bloated = [
            {"file": "fast/test_bloated.py", "rc": 0, "timeout": False, "ran": 1, "skipped": 0, "skips": {},
             "secs": 2.0, "reaped": 0, "text": "ok", "start": float(i), "end": float(i + 2)}
            for i in range(10)
        ]
        agg_bloated = runner_mod._aggregate_shards("fast/test_bloated.py", bloated)
        self.assertEqual(agg_bloated["work_secs"], 20.0)
        ob = runner_mod.over_budget([agg, agg_bloated])
        self.assertEqual([x[0] for x in ob], ["test_bloated.py"])

    @unittest.skipUnless(runner_mod.USE_FORK, "the reasons are collected in the forked child (Linux)")
    def test_skip_reasons_per_file_a_skipped_total_and_the_files_that_ran_nothing(self):
        reasons = (
            "import io, unittest\n"
            "@unittest.skipUnless(False, 'needs the image')\n"
            "class A(unittest.TestCase):\n    def test_a(self): pass\n    def test_b(self): pass\n"
            "class B(unittest.TestCase):\n    def test_c(self): pass\n"
            "    @unittest.skip('one  more\\nreason')\n    def test_d(self): pass\n"
            "    def test_inner(self):\n"   # a test that runs tests inside itself: their skips are not the file's
            "        inner = unittest.FunctionTestCase(lambda: unittest.TestCase.skipTest(None, 'inner'))\n"
            "        unittest.TextTestRunner(stream=io.StringIO()).run(inner)\n"
            "if __name__ == '__main__':\n    unittest.main()\n"
        )
        none = ("import unittest\nclass C(unittest.TestCase):\n    @classmethod\n    def setUpClass(cls):\n"
                "        raise unittest.SkipTest('no podman here')\n    def test_x(self): pass\nunittest.main()\n")
        folder, env = fake_tests({"test_reasons.py": reasons, "test_none.py": none, "test_good.py": GOOD})
        self.addCleanup(shutil.rmtree, folder, True)
        p = run_inproc("-v", "-j", "4", env=env)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertRegex(p.stdout, r"(?m)^fast/test_reasons\.py OK 5 tests, 3 skipped, [\d.]+ s\n    skipped 2: needs the image\n"
                                   r"    skipped 1: one more reason\n")
        self.assertRegex(p.stdout, r"(?m)^fast/test_none\.py OK 0 tests, 1 skipped, [\d.]+ s\n    skipped 1: no podman here\n")
        self.assertRegex(p.stdout, r"(?m)^SKIPPED 4 of 6 tests$")
        self.assertEqual(re.findall(r"(?m)^ran nothing: .*$", p.stdout), ["ran nothing: test_none.py (1 skipped)"])
        self.assertNotIn("reap_run: skips", p.stdout)
        # compact mode still summarizes skip reasons and ran-nothing
        p_compact = run_inproc("-j", "4", env=env)
        self.assertRegex(p_compact.stdout, r"(?m)^SKIPPED 4 of 6 tests\n    skipped 2: needs the image\n")
        self.assertEqual(re.findall(r"(?m)^ran nothing: .*$", p_compact.stdout), ["ran nothing: test_none.py (1 skipped)"])

    def test_a_fast_file_over_its_time_is_named_and_far_over_it_fails(self):
        known = sorted(f for f in runner_mod.push_tier()[0] if f.endswith(".py"))[0]
        nap = "import time, unittest\nclass T(unittest.TestCase):\n    def test_x(self):\n        time.sleep(0.06)\nunittest.main()\n"
        folder, env = fake_tests({"test_nap.py": nap, known: nap})
        self.addCleanup(shutil.rmtree, folder, True)
        for budget, code in ((60, 0), (0.05, 0), (0.001, 1)):
            with mock.patch.object(runner_mod, "BUDGET_S", budget), mock.patch.object(runner_mod, "OVER_BUDGET", 10), \
                    mock.patch.object(runner_mod, "SUITE_S", 0.0001 if budget > 1 else 60), \
                    mock.patch.object(runner_mod.os, "getloadavg", return_value=(0.0, 0.0, 0.0)):  # a busy machine gives a file more time
                p = run_inproc(env=env)
            self.assertEqual("over budget: the fast files took" in p.stdout, budget > 1, "all of them together: said, and no failure")
            self.assertEqual([p.returncode, "test_nap.py took" in p.stdout], [code, budget < 1], p.stdout)
            self.assertNotIn("%s took" % known, p.stdout, "it waits for the push: it is not held to the time of a commit")

    @unittest.skipUnless(sys.platform.startswith("linux"), "reap_run adopts orphans with a Linux child subreaper (prctl)")
    def test_orphans_left_by_a_file_are_killed_and_counted(self):
        tmp = tempfile.mkdtemp(prefix="swarmbox-test-runner.")
        self.addCleanup(shutil.rmtree, tmp, True)
        pidfile = os.path.join(tmp, "pid")
        leak = ("import subprocess, unittest\nclass T(unittest.TestCase):\n    def test_x(self):\n"
                "        p = subprocess.Popen(['sleep', '60'], start_new_session=True)\n"
                "        open(%r, 'w').write(str(p.pid))\nunittest.main()\n" % pidfile)
        folder, env = fake_tests({"test_leak.py": leak})
        self.addCleanup(shutil.rmtree, folder, True)
        p = run_inproc(env=env)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertRegex(p.stdout, r"(?m)^fast/test_leak\.py OK 1 tests, 0 skipped, [\d.]+ s, reaped 1$")
        with open(pidfile) as f:
            pid = int(f.read())
        self.addCleanup(lambda: os.path.exists("/proc/%d" % pid) and os.kill(pid, 9))
        self.assertFalse(os.path.exists("/proc/%d" % pid) and "sleep" in open("/proc/%d/cmdline" % pid).read())

    @unittest.skipUnless(sys.platform.startswith("linux"), "reap_run adopts orphans with a Linux child subreaper (prctl)")
    def test_what_a_killed_unit_started_in_a_session_of_its_own_ends_with_the_run(self):
        with tempfile.TemporaryDirectory() as d:
            os.makedirs(os.path.join(d, "fast"))
            note = os.path.join(d, "pid")
            with open(os.path.join(d, "fast", "test_a.py"), "w") as f:
                f.write("import subprocess, time, unittest\nclass T(unittest.TestCase):\n    def test_x(self):\n"
                        "        p = subprocess.Popen(['sleep', '60'], start_new_session=True)\n        open(%r, 'w').write(str(p.pid))\n        time.sleep(60)\nunittest.main()\n" % note)
            with open(os.path.join(d, "fast", "test_b.py"), "w") as f:
                f.write("import os, time, unittest\nclass T(unittest.TestCase):\n    def test_x(self):\n"
                        "        while not (os.path.exists(%r) and open(%r).read()): time.sleep(0.01)\n        self.fail('no')\nunittest.main()\n" % (note, note))
            r = run("fast", "--fail-fast", "-j", "2", env=dict(os.environ, SWARMBOX_TESTS_DIR=d))
            self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
            with open(note) as f:
                pid = int(f.read())
            self.addCleanup(lambda: os.path.exists("/proc/%d" % pid) and os.kill(pid, 9))
            self.assertFalse(os.path.exists("/proc/%d" % pid))

    def test_a_dead_orphan_is_collected_while_the_tests_run(self):
        # one that waits to be collected is a member of its group still: whoever waits for the group to be gone waited for its whole limit
        orphan = ("import os, subprocess, time, unittest\nclass T(unittest.TestCase):\n    def test_x(self):\n"
                  "        pid = int(subprocess.check_output(['sh', '-c', 'sleep 0.05 > /dev/null & echo $!']))\n"
                  "        end = time.monotonic() + 10\n"
                  "        while os.path.exists('/proc/%d' % pid):\n"
                  "            self.assertLess(time.monotonic(), end)\n"
                  "            time.sleep(0.01)\nunittest.main()\n")
        folder, env = fake_tests({"test_orphan.py": orphan})
        self.addCleanup(shutil.rmtree, folder, True)
        for args, more in ((("-j", "1"), {}), (("-j", "1"), {"SWARMBOX_RUNNER_SUBPROCESS": "1"})):     # forked, and through reap_run.py
            p = run_inproc(*args, env=dict(env, **more))
            self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
            self.assertNotIn("reaped", p.stdout)

    @unittest.skipUnless(sys.platform.startswith("linux"), "reap_run lists the children of a process in /proc (Linux)")
    def test_a_leaked_process_that_is_slow_to_die_is_counted_once(self):
        # on a loaded machine a SIGKILLed orphan may still be listed (not yet a zombie) when the subreaper looks again: it was
        # counted on every scan ("reaped 4" for one process). Here it is shown alive for three more scans, deterministically; in a
        # process of its own, since the reaping waits for every child of the process that runs it
        script = (
            "import subprocess, sys\n"
            "sys.path.insert(0, %r)\n"
            "import reap_run\n"
            "p = subprocess.Popen(['sleep', '60'])\n"
            "real_drain, real_kids, n = reap_run._drain_zombies, reap_run.children_of, [0]\n"
            "def drain():\n"
            "    n[0] += 1\n"
            "    return False if n[0] <= 4 else real_drain()\n"
            "def kids(me):\n"
            "    return [(pid, 'R' if n[0] <= 4 else st) for pid, st in real_kids(me)]\n"
            "reap_run._drain_zombies, reap_run.children_of = drain, kids\n"
            "count, left = reap_run.reap_orphans()\n"
            "print(count, len(left), p.poll() is not None or p.wait(5) is not None)\n"
        ) % os.path.join(TESTS, "support")
        r = subprocess.run([sys.executable, "-c", script], capture_output=True, text=True, timeout=30)
        self.assertEqual(r.stdout.split(), ["1", "1", "True"], r.stdout + r.stderr)

    def test_usage_errors_exit_2_and_the_runner_starts_nothing_dangerous(self):
        self.assertEqual(run("--nonsense").returncode, 2, ["--nonsense"])
        for args in (["--repeat", "0"], ["-j", "x"], ["--only"], ["--area"], ["--area", "no-such-area"], ["--since"]):
            self.assertEqual(run_inproc(*args).returncode, 2, args)
        with open(os.path.join(TESTS, "support", "runner.py")) as f:
            src = f.read()
        for bad in ("pkill", "killall", "kill-server", "podman system", "rm -rf /", "--all"):
            self.assertNotIn(bad, src)

    def test_only_standard_modules_are_imported_before_the_fork(self):
        # a module of this repository imported by the parent would carry its import-time state (environment, working folder) into every file
        std = getattr(sys, "stdlib_module_names", None)
        if std is None:
            self.skipTest("sys.stdlib_module_names needs Python 3.10")
        self.assertEqual([m for m in runner_mod.PREIMPORT if m.split(".")[0] not in std], [])
        self.assertIn("unittest", runner_mod.PREIMPORT)

    def test_commit_is_fast_without_what_waits_for_the_push(self):
        files, classes = runner_mod.push_tier()
        self.assertEqual(run_inproc("commit", "--list").stdout.split(), [f for f in on_disk("fast") if os.path.basename(f) not in files])
        self.assertFalse(files & set(classes), "a file that waits whole needs no class")
        self.assertEqual(run_inproc("smoke", "--list").stdout.split(), on_disk("slow"), "smoke is slow")

    def test_a_class_that_waits_for_the_push_runs_with_fast_and_in_its_area_but_not_at_a_commit(self):
        two = ("import unittest\nclass Quick(unittest.TestCase):\n    def test_q(self):\n        print('ran quick')\n"
               "class Long(unittest.TestCase):\n    def test_l(self):\n        self.fail('ran long')\nunittest.main()\n")
        folder, env = fake_tests({"test_two.py": two, "test_whole.py": BAD, "test_good.py": GOOD})
        self.addCleanup(shutil.rmtree, folder, True)
        listed = os.path.join(folder, "push.list")
        with open(listed, "w") as f:
            f.write("# a comment\ntest_whole.py   # all of it\ntest_two.py::Long\n")
        times = os.path.join(folder, "times.json")
        with mock.patch.object(runner_mod, "PUSH_LIST", listed):
            for args in (("-j", "1"), ("-j", "4"), ("-j", "4"), ("--shuffle", "3")):      # the third has the durations of the one before
                p = run_inproc("commit", *args, env=dict(env, SWARMBOX_TEST_TIMINGS=times))
                self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
                self.assertRegex(p.stdout, r"(?m)^TOTAL 2 files, 2 tests, 0 failed files")
                self.assertIn("commit: 1 files and 1 classes wait for the push", p.stdout)
            p = run_inproc("fast", env=env)
            self.assertRegex(p.stdout, r"(?m)^TOTAL 3 files, 4 tests, 2 failed files")
            self.assertRegex(run_inproc("--only", "test_two.py", env=env).stdout, r"(?m)^TOTAL 1 files, 2 tests, 1 failed")
            with open(listed, "w") as f:
                f.write("test_two.py::Long\ntest_two.py::Quick\n")
            self.assertEqual(run_inproc("commit", env=env).returncode, 2, "a file with no class left is named whole")

    def test_areas_are_valid_and_area_flag_selects_area_plus_guards(self):
        fast_basenames = set(os.path.basename(f) for f in on_disk("fast"))
        required = {"guards", "herdr", "sysop", "voice", "host", "tabs", "start", "worktree", "addons", "release", "runner"}
        self.assertTrue(required <= set(areas.AREAS), required - set(areas.AREAS))
        for g in areas.GUARDS:
            self.assertIn(g, fast_basenames)
        for name, files in areas.AREAS.items():
            for f in files:
                self.assertIn(f, fast_basenames, "area %s references missing %s" % (name, f))
        p_guards = run_inproc("--area", "guards", "--list")
        self.assertEqual(p_guards.returncode, 0, p_guards.stderr)
        self.assertEqual(p_guards.stdout.split(), sorted("fast/%s" % g for g in areas.GUARDS))
        p_csv = run_inproc("--area", "tabs,start", "--list")
        p_rep = run_inproc("--area", "tabs", "--area", "start", "--list")
        self.assertEqual(p_csv.returncode, 0, p_csv.stderr)
        self.assertEqual(p_csv.stdout.split(), p_rep.stdout.split())
        self.assertIn("fast/test_tabs.py", p_csv.stdout.split())
        self.assertIn("fast/test_serve_steps.py", p_csv.stdout.split())
        for g in areas.GUARDS:
            self.assertIn("fast/%s" % g, p_csv.stdout.split())
        p_bad = run_inproc("--area", "unknown_xyz")
        self.assertEqual(p_bad.returncode, 2)
        self.assertIn("available:", p_bad.stderr)
        self.assertIn("herdr", p_bad.stderr)

    def test_fail_fast_stops_running_and_queued_jobs_in_fork_and_subprocess_modes(self):
        slow = "import time, unittest\nclass T(unittest.TestCase):\n    def test_slow(self):\n        time.sleep(30)\nunittest.main()\n"
        # Pad test_fail.py slightly so it is sorted early and starts immediately alongside one slow job.
        fast_fail = BAD + ("# pad\n" * 40)
        tmp, env = fake_tests({
            "test_fail.py": fast_fail,
            "test_slow_a.py": slow,
            "test_slow_b.py": slow,
        })
        self.addCleanup(shutil.rmtree, tmp, True)
        for mode, extra_env in (("fork", {}), ("subprocess", {"SWARMBOX_RUNNER_SUBPROCESS": "1"})):
            run_env = dict(env, **extra_env)
            t0 = time.monotonic()
            p = run_inproc("-j", "2", "--fail-fast", env=run_env)
            elapsed = time.monotonic() - t0
            self.assertEqual(p.returncode, 1, "%s: %s" % (mode, p.stdout + p.stderr))
            self.assertLess(elapsed, 10.0, "%s: fail-fast took %.1fs" % (mode, elapsed))
            self.assertRegex(p.stdout, r"(?m)^fast/test_fail\.py FAIL")
            self.assertNotIn("test_slow_b.py OK", p.stdout)
            self.assertNotIn("test_slow_a.py OK", p.stdout)

    @unittest.skipUnless(runner_mod.USE_FORK, "the forked units are Linux only")
    def test_fail_fast_kills_a_forked_unit_that_has_not_reached_its_setsid(self):
        # A loaded machine may not schedule a freshly forked unit before the failure of another is seen: the unit is still in the
        # group of the runner, a killpg of its PID finds no group, and the runner waited for the whole sleep(30) of the slow file.
        # Here the slow units hold before their setsid until they are killed (at most 20 s), deterministically.
        slow = "import time, unittest\nclass T(unittest.TestCase):\n    def test_slow(self):\n        time.sleep(30)\nunittest.main()\n"
        tmp, env = fake_tests({"test_fail.py": BAD + ("# pad\n" * 40), "test_slow_a.py": slow, "test_slow_b.py": slow})
        self.addCleanup(shutil.rmtree, tmp, True)
        real = runner_mod._exec_in_child

        def unscheduled(abs_path, *a):
            if "slow" in abs_path:
                end = time.monotonic() + 20
                while time.monotonic() < end:
                    time.sleep(0.01)
            return real(abs_path, *a)
        t0 = time.monotonic()
        with mock.patch.object(runner_mod, "_exec_in_child", unscheduled):
            p = run_inproc("-j", "2", "--fail-fast", env=env)
        self.assertEqual(p.returncode, 1, p.stdout + p.stderr)
        self.assertRegex(p.stdout, r"(?m)^fast/test_fail\.py FAIL")
        self.assertLess(time.monotonic() - t0, 10.0, p.stdout)

    def test_every_sysop_test_file_belongs_to_an_area(self):
        in_area = set(f for files in areas.AREAS.values() for f in files)
        sysop = [os.path.basename(f) for f in on_disk("fast") if os.path.basename(f).startswith("test_sysop_")]
        self.assertEqual(sorted(f for f in sysop if f not in in_area), [])

    def test_a_studio_sysop_change_selects_the_studio_sysop_tests(self):
        fast = on_disk("fast")
        for path in ("web/app/sysop-chat.js", "web/app.css",
                     "web/app/i18n/sysop.js", "web/sysoplive.js"):
            selected, _, fallback = areas.resolve_changed([path], fast)
            self.assertFalse(fallback, path)
            self.assertIn("web/fast/test_sysop_labels.py", selected, path)

    def test_loop_maps_mjs_tests_and_explicit_support_rules_without_full_fallback(self):
        fast = on_disk("fast")
        for rel, want in (
            ("tests/fast/test_core_rules.mjs", "fast/test_core_rules.mjs"),
            ("web/tests/fast/test_bots_panel.mjs", "web/fast/test_bots_panel.mjs"),
        ):
            selected, _, fallback = areas.resolve_changed([rel], fast)
            self.assertFalse(fallback, rel)
            self.assertEqual(selected, sorted(set([want] + ["fast/%s" % g for g in areas.GUARDS])), rel)
        for rel, want in (
            ("tests/support/core/kit.mjs", "fast/test_core_rules.mjs"),
            ("tests/support/t3/kit.mjs", "fast/test_t3_rules.mjs"),
            ("container/config/agent-notes.md", "fast/test_sysop_digest.py"),
            ("container/addons/codex/install.sh", "fast/test_addon_codex.py"),
        ):
            selected, _, fallback = areas.resolve_changed([rel], fast)
            self.assertFalse(fallback, rel)
            self.assertIn(want, selected, rel)
            self.assertLess(len(selected), len(fast), rel)

    def test_loop_clean_tree_domain_edit_test_edit_and_since(self):
        base_tests = {
            "test_layout.py": GOOD,
            "test_dockerfile.py": GOOD,
            "test_guard_agents.py": GOOD,
            "test_guard_mux.py": GOOD,
            "test_herdr_backend.py": GOOD,
            "test_stack.py": GOOD,
            "test_worktree.py": GOOD,
        }
        repo, env = fake_git_repo(base_tests, {
            "container/cockpit/main.mjs": "// v1\n",
            "container/scripts/swarmbox-stack.py": "# v1\n",
            "Dockerfile": "FROM scratch\n",
        })
        self.addCleanup(shutil.rmtree, repo, True)

        # Clean tree: runs guards only and prints note.
        p = run_inproc("loop", env=env)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertIn("loop: clean tree, running guards", p.stdout)
        self.assertRegex(p.stdout, r"TOTAL 4 files, 4 tests, 0 failed files")
        self.assertNotIn("test_herdr_backend.py", p.stdout)

        # Domain edit: herdr file -> herdr tests + guards.
        herdr_file = os.path.join(repo, "container", "cockpit", "main.mjs")
        with open(herdr_file, "w") as f:
            f.write("// v2\n")
        listed = run_inproc("loop", "--list", env=env).stdout.split()
        self.assertIn("fast/test_herdr_backend.py", listed)
        self.assertIn("fast/test_layout.py", listed)
        self.assertNotIn("fast/test_stack.py", listed)
        # Restore herdr file.
        with open(herdr_file, "w") as f:
            f.write("// v1\n")

        # Direct test-file edit (untracked new .py and .mjs test files): included directly + guards.
        for fname, content in (("test_custom_feature.py", GOOD), ("test_custom_js.mjs", "import test from 'node:test';\ntest('ok', () => {});\n")):
            new_test = os.path.join(repo, "tests", "fast", fname)
            with open(new_test, "w") as f:
                f.write(content)
            listed = run_inproc("loop", "--list", env=env).stdout.split()
            self.assertIn("fast/%s" % fname, listed, fname)
            self.assertIn("fast/test_layout.py", listed, fname)
            self.assertNotIn("fast/test_stack.py", listed, fname)
            os.remove(new_test)

        # --since / --ref diffs against a git ref even when working tree is clean.
        with open(os.path.join(repo, "container", "scripts", "swarmbox-stack.py"), "w") as f:
            f.write("# v2\n")
        git_env = dict(os.environ, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@t", GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@t")
        subprocess.run(["git", "add", "container/scripts/swarmbox-stack.py"], cwd=repo, check=True, env=git_env)
        subprocess.run(["git", "commit", "-q", "-m", "stack change"], cwd=repo, check=True, env=git_env)
        self.assertEqual(len(run_inproc("loop", "--list", env=env).stdout.split()), 4)
        since_list = run_inproc("loop", "--since", "HEAD~1", "--list", env=env).stdout.split()
        ref_list = run_inproc("loop", "--ref", "HEAD~1", "--list", env=env).stdout.split()
        self.assertEqual(since_list, ref_list)
        self.assertIn("fast/test_stack.py", since_list)
        self.assertNotIn("fast/test_herdr_backend.py", since_list)
        self.assertEqual(run_inproc("loop", "--since", "no-such-ref-xyz", env=env).returncode, 2)

    def test_loop_falls_back_to_the_commit_suite_on_shared_infra_and_unmapped_files(self):
        base_tests = {
            "test_layout.py": GOOD,
            "test_dockerfile.py": GOOD,
            "test_guard_agents.py": GOOD,
            "test_guard_mux.py": GOOD,
            "test_stack.py": GOOD,
            "test_worktree.py": GOOD,
        }
        shared_files = {
            "Dockerfile": "FROM scratch\n",
            "tests/support/helpers.py": "# helper\n",
            "container/scripts/swarmbox-agents.py": "# agents\n",
            "container/entrypoint.sh": "#!/bin/sh\n",
            "container/config/bashrc.sh": "# bashrc\n",
        }
        repo, env = fake_git_repo(base_tests, shared_files)
        self.addCleanup(shutil.rmtree, repo, True)
        listed = os.path.join(repo, ".git", "push.list")
        with open(listed, "w") as f:
            f.write("test_worktree.py\n")
        patcher = mock.patch.object(runner_mod, "PUSH_LIST", listed)
        patcher.start()
        self.addCleanup(patcher.stop)
        at_commit = sorted("fast/%s" % n for n in base_tests if n != "test_worktree.py")

        for shared, orig in shared_files.items():
            p_abs = os.path.join(repo, shared)
            with open(p_abs, "a") as f:
                f.write("# edit\n")
            p = run_inproc("loop", env=env)
            self.assertEqual(p.returncode, 0, "%s: %s" % (shared, p.stdout + p.stderr))
            self.assertIn("shared infra changed", p.stdout, shared)
            self.assertEqual(run_inproc("loop", "--list", env=env).stdout.split(), at_commit, shared)
            with open(p_abs, "w") as f:
                f.write(orig)

        # Unmapped production file also falls back safely to the commit suite.
        unmapped = os.path.join(repo, "container", "scripts", "brand_new_unmapped.py")
        os.makedirs(os.path.dirname(unmapped), exist_ok=True)
        with open(unmapped, "w") as f:
            f.write("# new\n")
        p = run_inproc("loop", env=env)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertIn("unmapped file changed", p.stdout)
        self.assertEqual(run_inproc("loop", "--list", env=env).stdout.split(), at_commit)

    def test_loop_runs_for_a_support_file_the_tests_that_stand_on_it(self):
        folder = tempfile.mkdtemp(prefix="swarmbox-test-runner.")
        self.addCleanup(shutil.rmtree, folder, True)
        for rel, text in {
            "support/world.py": "", "support/deep.py": "from world import World\n", "support/lonely.py": "",
            "support/chat/kit.mjs": "", "support/core/kit.mjs": "", "support/core/engine.mjs": "import './kit.mjs';\n",
            "fast/test_direct.py": "import os, world\n", "fast/test_through.py": "import deep\n", "fast/test_word.py": "# the world of a worldly test\n",
            "fast/test_chat.mjs": "import '../support/chat/kit.mjs';\n", "fast/test_core.mjs": "import '../support/core/engine.mjs';\n",
            "fast/test_joined.py": "KIT = os.path.join(HERE, 'support', 'core', 'kit.mjs')\nCASES = os.path.join(HERE, 'fixtures', 'stuck', name)\n",
        }.items():
            os.makedirs(os.path.dirname(os.path.join(folder, rel)), exist_ok=True)
            with open(os.path.join(folder, rel), "w") as f:
                f.write(text)
        for path, users in (("world.py", ["test_direct.py", "test_through.py"]), ("lonely.py", []), ("chat/kit.mjs", ["test_chat.mjs"]),
                            ("core/kit.mjs", ["test_core.mjs", "test_joined.py"]), ("fixtures/stuck/one.txt", ["test_joined.py"])):
            got = [f for f in areas.users_of_support("tests/support/" + path, folder) if f.startswith("fast/")]
            self.assertEqual(got, ["fast/" + u for u in users], path)

    def test_loop_implies_fail_fast_and_no_fail_fast_overrides_it(self):
        repo, env = fake_git_repo({
            "test_layout.py": BAD + ("# pad\n" * 40),
            "test_dockerfile.py": "import time, unittest\nclass T(unittest.TestCase):\n    def test_s(self):\n        time.sleep(30)\nunittest.main()\n",
            "test_guard_agents.py": GOOD,
            "test_guard_mux.py": GOOD,
        })
        self.addCleanup(shutil.rmtree, repo, True)
        t0 = time.monotonic()
        p = run_inproc("loop", "-j", "2", env=env)
        self.assertEqual(p.returncode, 1, p.stdout + p.stderr)
        self.assertLess(time.monotonic() - t0, 10.0)
        self.assertNotIn("test_dockerfile.py OK", p.stdout)

        # Replace sleeping guard with a fast passing guard and verify --no-fail-fast runs all 4 guards.
        with open(os.path.join(repo, "tests", "fast", "test_dockerfile.py"), "w") as f:
            f.write(GOOD)
        p_all = run_inproc("loop", "-j", "1", "--no-fail-fast", env=env)
        self.assertEqual(p_all.returncode, 1, p_all.stdout + p_all.stderr)
        self.assertRegex(p_all.stdout, r"TOTAL 4 files, 4 tests, 1 failed files")


TWO_CLASSES = (
    "import unittest\n"
    "class A(unittest.TestCase):\n    def test_a1(self): pass\n    def test_a2(self): pass\n    def test_a3(self): pass\n"
    "class B(unittest.TestCase):\n    def test_b(self): pass\n"
    "unittest.main()\n"
)


class ChangedPaths(unittest.TestCase):
    """git names files from the repository root, where the box is box/: the loop maps them as the box's own paths."""

    def test_box_paths_lose_the_prefix_and_root_paths_keep_theirs(self):
        repo = tempfile.mkdtemp(prefix="swarmbox-test-areas.")
        self.addCleanup(shutil.rmtree, repo, True)
        env = dict(os.environ, GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_SYSTEM="/dev/null", GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@x",
                   GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@x")
        g = lambda *a: subprocess.run(["git", "-c", "gc.auto=0", "-c", "maintenance.auto=0", *a], cwd=repo, env=env, check=True, capture_output=True)
        g("init", "-q", "--template=", "-b", "main")
        for rel in ("box/container/x.sh", "README.md", "site/index.html"):
            os.makedirs(os.path.dirname(os.path.join(repo, rel)) or repo, exist_ok=True)
            with open(os.path.join(repo, rel), "w") as f:
                f.write("a\n")
        g("add", "-A")
        g("commit", "-q", "-m", "x")
        base = subprocess.run(["git", "rev-parse", "HEAD"], cwd=repo, env=env, capture_output=True, text=True).stdout.strip()
        for rel in ("box/container/x.sh", "README.md", "site/index.html"):
            with open(os.path.join(repo, rel), "a") as f:
                f.write("b\n")
        with open(os.path.join(repo, "box", "new.py"), "w") as f:
            f.write("x\n")
        want = ["README.md", "container/x.sh", "new.py", "site/index.html"]
        with mock.patch.dict(os.environ, env):
            for since in (None, base):
                paths, err = areas.git_changed_files(os.path.join(repo, "box"), since)
                self.assertIsNone(err)
                self.assertEqual(sorted(paths), want, "since=%s" % since)


@unittest.skipUnless(runner_mod.USE_FORK, "the timings are measured in the forked child (Linux)")
class Reads(unittest.TestCase):
    """The selection of `loop` by what each test read (support/reads.py)."""

    def setUp(self):
        self.root, self.cache = tempfile.mkdtemp(), tempfile.mkdtemp()
        for d in (self.root, self.cache):
            self.addCleanup(shutil.rmtree, d, True)
        self.put("a.txt", "a")
        self.put("d/one", "")

    def put(self, name, text):
        path = os.path.join(self.root, name)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as f:
            f.write(text)
        return path

    def memory(self):
        return reads.Memory(os.path.join(self.cache, "m.json"), self.root)

    def why(self):
        return self.memory().why("t")

    def learn(self, passed=True, text="R a.txt\nE gone\nL d\n", meanwhile=None):
        m = self.memory()
        began = time.time() + 5      # all that is here is of before
        if meanwhile:
            meanwhile()
            began = 0
        m.learn({"t": (passed, text)}, began)

    def test_a_file_runs_again_when_something_it_read_listed_or_asked_about_is_different(self):
        self.assertEqual(self.why(), "new")
        self.learn()
        self.assertIsNone(self.why())
        for name, text, why, back in (("a.txt", "b", "R a.txt", "a"), ("gone", "", "E gone", None), ("d/two", "", "L d", None)):
            self.put(name, text)
            self.assertEqual(self.why(), why)
            self.put(name, back) if back else os.unlink(os.path.join(self.root, name))
            self.assertIsNone(self.why(), "%s is as it was" % name)
        self.put("d/one", "what is in a file that was only listed is not read")
        self.assertIsNone(self.why())
        os.chmod(os.path.join(self.root, "a.txt"), 0o700)
        self.assertEqual(self.why(), "R a.txt")

    def test_what_a_name_is_counts_where_it_was_only_asked_about_or_listed(self):
        def link(to, name):
            os.symlink(to, os.path.join(self.root, name))
        for change in (lambda p: self.put("a.txt", "longer"), lambda p: os.chmod(p, 0o600), lambda p: (os.unlink(p), os.mkdir(p)),
                       lambda p: (os.rename(p, p + "2"), link("a.txt2", "a.txt")), lambda p: (os.unlink(p), link("nowhere", "a.txt"))):
            os.chmod(self.put("a.txt", "a"), 0o644)
            self.learn(text="E a.txt\n")
            self.assertIsNone(self.why())
            change(os.path.join(self.root, "a.txt"))
            self.assertEqual(self.why(), "E a.txt")
            shutil.rmtree(self.root)
        self.put("d/one", "")
        self.learn(text="L d\n")
        os.unlink(os.path.join(self.root, "d/one"))
        os.mkdir(os.path.join(self.root, "d/one"))
        self.assertIsNotNone(self.why(), "the same name, a folder now")

    def test_a_state_it_passed_in_before_is_known_and_a_failure_runs_until_it_passes(self):
        self.learn()
        self.put("a.txt", "b")
        self.learn(passed=False)
        self.assertEqual(self.why(), "failed")
        self.learn()
        self.assertIsNone(self.why())
        self.put("a.txt", "a")
        self.assertIsNone(self.why(), "back to the first state")

    def test_what_the_tests_stand_on_is_part_of_the_state(self):
        with mock.patch.dict(os.environ, SWARMBOX_TEST_X="1"):
            self.learn()
            self.assertIsNone(self.why())
        self.assertEqual(self.why(), "= ", "a switch of the suite")
        self.learn()
        with mock.patch.object(reads.shutil, "which", return_value=None):
            self.assertEqual(self.why(), "= ", "a program a test is skipped without")
        self.assertIsNone(self.why())
        with mock.patch.object(reads, "OF_ALL", ("push.list",)):
            self.assertEqual(self.why(), "= ", "the runner")

    def test_the_switch_and_another_tree_leave_the_selection_to_the_areas(self):
        for select, root, on in (("reads", "/r/", True), ("areas", "/r/", False), ("reads", "/other/", False), ("reads", None, False)):
            with mock.patch.dict(os.environ, SWARMBOX_RUNNER_SELECT=select), mock.patch.object(reads, "_followed", return_value=root):
                self.assertEqual(reads.on("/r"), on and sys.platform.startswith("linux"))

    def test_what_changed_while_the_test_ran_proves_nothing(self):
        path = os.path.join(self.root, "a.txt")

        def dated():      # as cp -p, rsync -t and an older file moved over it leave it
            self.put("a.txt", "b")
            os.utime(path, (1, 1))
        for name, meanwhile, text in (("edited", dated, "R a.txt\n"), ("deleted", lambda: os.unlink(path), "R a.txt\n"),
                                      ("made", lambda: self.put("gone", ""), "E gone\n"), ("made in a new folder", lambda: self.put("n/gone", ""), "E n/gone\n"),
                                      ("listed", lambda: self.put("d/two", ""), "L d\n")):
            with self.subTest(name):
                self.put("a.txt", "a")
                self.learn(text=text, meanwhile=meanwhile)
                self.assertEqual(self.why(), "failed")

    def test_a_log_that_is_not_whole_and_a_cache_that_is_not_ours_prove_nothing(self):
        for text in ("", "R a.txt\n! \n", "R a.txt\nR"):
            self.learn(text=text)
            self.assertEqual(self.why(), "failed", text)
        self.learn()
        with open(os.path.join(self.cache, "m.json")) as f:
            good = f.read()
        e = json.loads(good)["files"]["t"]
        for bad in ("", good[:-9], "[]", "null", "\0", '{"version": 2}', '{"version": 2, "files": []}', '{"version": 2, "files": null}'):
            self.put(os.path.join(self.cache, "m.json"), bad)
            self.assertEqual(self.why(), "new", bad)
        for entry in (None, [], {}, {"failed": False}, {"failed": 0, "passed": e["passed"]}, {"failed": False, "passed": None}, {"failed": False, "passed": [1]},
                      {"failed": False, "passed": [{}]}, {"failed": False, "passed": [{"": ""}]}, {"failed": False, "passed": [dict(e["passed"][0], R="")]}):
            self.put(os.path.join(self.cache, "m.json"), json.dumps({"version": reads.VERSION, "files": {"t": entry, "u": e}}))
            self.assertEqual((self.why(), self.memory().why("u")), ("new", None), entry)
        self.learn()
        self.assertIsNone(self.why(), "and it is written again")

    def test_since_adds_the_readers_of_what_differs_and_a_compiled_file_is_its_source(self):
        self.learn(text="R a.txt\nR lib/__pycache__/m.cpython-313.pyc\nR box/.git/index\n")
        m = self.memory()
        self.assertEqual(m.select(["t"]), {})
        self.assertEqual(m.select(["t"], ["other"]), {})
        self.assertEqual(m.select(["t"], ["lib/m.py"]), {"t": "lib/m.py"})
        self.assertEqual(sorted(m.files["t"]["passed"][0]), ["= ", "G ", "R a.txt", "R lib/m.py"])

    CC = shutil.which("cc") or shutil.which("gcc") or shutil.which("clang")

    def test_without_a_compiler_or_with_a_library_that_does_not_load_there_is_none_or_a_new_one(self):
        with mock.patch.dict(os.environ, SWARMBOX_TEST_READS=self.cache):
            with mock.patch.object(reads.shutil, "which", return_value=None):
                self.assertIsNone(reads.library())
            with mock.patch.object(reads.shutil, "which", return_value="/bin/false"):
                self.assertIsNone(reads.library())
            if not (runner_mod.USE_FORK and self.CC):
                self.skipTest("needs Linux and a C compiler")
            lib = reads.library()
            with open(lib, "r+b") as f:
                f.truncate(3000)
            self.assertEqual(reads.library(), lib)
            self.assertTrue(reads._loads(lib), "it was built again")

    @unittest.skipUnless(runner_mod.USE_FORK and CC, "needs Linux and a C compiler")
    def test_the_real_loop_runs_what_reads_the_edited_file_in_any_program(self):
        """One file a way to read, list or ask, each about something of its own: all pass, nothing runs, and each edit brings back its own alone."""
        ways = {      # name: (a python line, what is changed)
            "sh": ("subprocess.check_output(['sh', '-c', 'cd ../; cat sh.txt'], env={'PATH': '/usr/bin:/bin'})", "sh.txt"),
            "own": ("open('../own.txt').close()", "own.txt"),
            "system": ("os.system('cat ../system.txt > /dev/null')", "system.txt"),
            "dirfd": ("os.stat('dirfd.txt', dir_fd=os.open('..', os.O_RDONLY))", "dirfd.txt"),
            "link": ("os.readlink('../link')", "link"),
            "up": ("open('../to/../up.txt').close()", "far/up.txt"),
            "missing": ("self.assertIsNone(__import__('importlib.util').util.find_spec('sb_missing'))", "box/tests/fast/sb_missing.py"),
            "fold": ("subprocess.check_call(['ls', '../fold'], stdout=subprocess.DEVNULL)", "fold/new"),
        }
        if shutil.which("node"):
            js = "subprocess.check_call(['node', '-e', %r])"
            ways.update({"nodelist": (js % "require('fs').readdirSync('../nodelist')", "nodelist/new"), "nodestat": (js % "require('fs').statSync('../nodestat.txt')", "nodestat.txt"),
                         "noderead": (js % "require('fs').readFileSync('../noderead.txt')", "noderead.txt")})
        fast = "box/tests/fast/"
        for name, (line, _) in ways.items():
            self.put(fast + "test_%s.py" % name, "import os, subprocess, unittest\nclass T(unittest.TestCase):\n    def test_x(self):\n        %s\nunittest.main()\n" % line)
        self.put(fast + "test_env.py", "import subprocess, unittest\nclass T(unittest.TestCase):\n    def test_x(self):\n"
                 "        self.assertEqual(subprocess.check_output(['env'], env={'A': '1'}), b'A=1\\n')\nunittest.main()\n")
        for name in ("sh.txt", "own.txt", "system.txt", "dirfd.txt", "far/up.txt", "far/in/x", "fold/x", "nodelist/x", "nodestat.txt", "noderead.txt"):
            self.put(name, "a")
        os.symlink("a.txt", os.path.join(self.root, "link"))
        os.symlink("far/in", os.path.join(self.root, "to"))
        other = tempfile.mkdtemp()      # and the tree is reached by a link
        self.addCleanup(shutil.rmtree, other)
        os.symlink(self.root, other + "/r")
        env = dict(os.environ, SWARMBOX_TESTS_DIR=other + "/r/box/tests", SWARMBOX_TEST_READS=self.cache, SWARMBOX_RUNNER_SELECT="reads")

        def loop(*more):
            r = run("loop", "--no-fail-fast", "-v", *more, env=env)
            return r.returncode, sorted(re.findall(r"^fast/test_(\w+)\.py (\w+)", r.stdout, re.M))
        self.assertEqual(loop(), (0, sorted((n, "OK") for n in list(ways) + ["env"])))
        for name, (_, changed) in ways.items():
            path = os.path.join(self.root, changed)
            if name == "link":
                os.unlink(path)
                os.symlink("own.txt", path)
            else:
                self.put(changed, "other")
        self.assertEqual(loop("--list")[0], 0, "which learns nothing")
        rc, ran = loop()
        self.assertEqual(ran, sorted((n, "FAIL" if n == "missing" else "OK") for n in ways), "each was seen to read what was changed, and the one that reads nothing did not run")
        self.assertEqual((rc, loop()), (1, (1, [("missing", "FAIL")])), "it failed last time")


class Timings(unittest.TestCase):
    def cache(self):
        d = tempfile.mkdtemp(prefix="swarmbox-test-runner-cache.")
        self.addCleanup(shutil.rmtree, d, True)
        return os.path.join(d, "sub", "timings.json")

    @unittest.skipUnless(runner_mod.USE_FORK, "the timings are measured in the forked child (Linux)")
    def test_a_run_records_each_class_and_test_and_hides_the_timings_line(self):
        folder, env = fake_tests({"test_two.py": TWO_CLASSES, "test_bad.py": BAD})
        self.addCleanup(shutil.rmtree, folder, True)
        path = self.cache()
        env["SWARMBOX_TEST_TIMINGS"] = path
        p = run_inproc("-j", "1", env=env)
        self.assertEqual(p.returncode, 1, p.stdout + p.stderr)
        self.assertNotIn("reap_run: timings", p.stdout, "the failure tail shows the output of the test, not the timings")
        files = runner_mod.load_timings(path)
        self.assertEqual(sorted(files), ["fast/test_bad.py", "fast/test_two.py"])
        two = files["fast/test_two.py"]
        self.assertIsInstance(two["import"], float)
        self.assertEqual(sorted(two["classes"]), ["A", "B"])
        self.assertEqual(sorted(two["classes"]["A"]["tests"]), ["test_a1", "test_a2", "test_a3"])

    def test_the_cache_is_off_for_another_tests_folder_and_with_an_empty_variable(self):
        with mock.patch.dict(os.environ, {"SWARMBOX_TEST_TIMINGS": ""}):
            self.assertIsNone(runner_mod.timings_path())
        env = dict(os.environ)
        env.pop("SWARMBOX_TEST_TIMINGS", None)
        old = runner_mod.TESTS
        try:
            with mock.patch.dict(os.environ, env, clear=True):
                runner_mod.TESTS = tempfile.gettempdir()
                self.assertIsNone(runner_mod.timings_path(), "the tests of this runner never write the cache of the real suite")
                runner_mod.TESTS = TESTS
                os.environ["XDG_CACHE_HOME"] = "/nonexistent-cache"
                self.assertEqual(runner_mod.timings_path(), "/nonexistent-cache/swarmbox-tests/timings.json")
        finally:
            runner_mod.TESTS = old

    def test_with_a_history_the_longest_units_go_first_and_a_long_class_is_split_by_method(self):
        folder, env = fake_tests({"test_two.py": TWO_CLASSES, "test_small.py": GOOD})
        self.addCleanup(shutil.rmtree, folder, True)
        hist = {
            "fast/test_two.py": {"import": 0.1, "classes": {
                "A": {"setup": 0.5, "tests": {"test_a1": 4.0, "test_a2": 4.0, "test_a3": 4.0}},
                "B": {"setup": 0.0, "tests": {"test_b": 1.0}}}},
            "fast/test_small.py": {"import": 0.1, "classes": {"T": {"setup": 0.0, "tests": {"test_x": 0.2}}}},
        }
        old = runner_mod.TESTS
        runner_mod.TESTS = folder
        self.addCleanup(setattr, runner_mod, "TESTS", old)
        units = runner_mod._plan_units(["fast/test_small.py", "fast/test_two.py"], 4, True, hist)
        self.assertEqual(units[-1]["file"], "fast/test_small.py", "the shortest unit runs last")
        self.assertEqual([u["est"] for u in units], sorted((u["est"] for u in units), reverse=True))
        parts = [u["classes"] for u in units if u["file"] == "fast/test_two.py"]
        named = sorted(n for c in parts for n in c)
        self.assertEqual(named, ["A.test_a1", "A.test_a2", "A.test_a3", "B"], "every test of the file runs, once")
        self.assertGreater(len(parts), 2)
        # a history that does not name exactly the methods of the class (one added since, one inherited) never splits it by method
        hist["fast/test_two.py"]["classes"]["A"]["tests"].pop("test_a3")
        parts = [u["classes"] for u in runner_mod._plan_units(["fast/test_two.py"], 4, True, hist)]
        self.assertNotIn("A.test_a1", [n for c in parts if c for n in c])
        # and the plan runs: every test once, the file reported once
        hist["fast/test_two.py"]["classes"]["A"]["tests"]["test_a3"] = 4.0
        path = self.cache()
        os.makedirs(os.path.dirname(path))
        with open(path, "w") as f:
            json.dump({"version": runner_mod.TIMINGS_VERSION, "files": hist}, f)
        env["SWARMBOX_TEST_TIMINGS"] = path
        p = run_inproc("-v", "-j", "4", env=env)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertRegex(p.stdout, r"(?m)^fast/test_two\.py OK 4 tests, 0 skipped")
        self.assertRegex(p.stdout, r"TOTAL 2 files, 5 tests, 0 failed files")
        a = runner_mod.load_timings(path)["fast/test_two.py"]["classes"]["A"]
        self.assertEqual(sorted(a["tests"]), ["test_a1", "test_a2", "test_a3"], "the parts of a split class are put together again")

    def test_sharding_threshold_is_capped_by_budget_even_in_large_suites(self):
        folder, _ = fake_tests({"test_two.py": TWO_CLASSES, "test_small.py": GOOD})
        self.addCleanup(shutil.rmtree, folder, True)
        # Simulate a large suite (total=400s, jobs=8 -> total/jobs*0.5 = 25s >> BUDGET_S=2s).
        # A 5s multi-class file must STILL shard because cap is bounded by BUDGET_S.
        hist = {
            "fast/test_two.py": {"import": 0.1, "classes": {
                "A": {"setup": 0.0, "tests": {"test_a1": 1.0, "test_a2": 1.0, "test_a3": 1.0}},
                "B": {"setup": 0.0, "tests": {"test_b": 2.0}}}},
            "fast/test_small.py": {"import": 0.1, "classes": {"T": {"setup": 0.0, "tests": {"test_x": 395.0}}}},
        }
        old = runner_mod.TESTS
        runner_mod.TESTS = folder
        self.addCleanup(setattr, runner_mod, "TESTS", old)
        units = runner_mod._plan_units(["fast/test_small.py", "fast/test_two.py"], 8, True, hist)
        two_units = [u for u in units if u["file"] == "fast/test_two.py"]
        self.assertGreater(len(two_units), 1, "a 5s file must shard even when total/jobs*0.5 exceeds it")

    @unittest.skipUnless(shutil.which("node"), "needs node")
    def test_mjs_files_run_first_class_record_timings_and_trigger_ran_nothing(self):
        js_ok = "import test from 'node:test';\nimport assert from 'node:assert/strict';\ntest('works', () => { assert.equal(1, 1); });\n"
        js_skip = "import test from 'node:test';\ntest('skipped', { skip: 'no browser' }, () => {});\n"
        js_fail = "import test from 'node:test';\nimport assert from 'node:assert/strict';\ntest('boom', () => { assert.equal(1, 2); });\n"
        folder, env = fake_tests({"test_js_ok.mjs": js_ok, "test_js_skip.mjs": js_skip, "test_js_fail.mjs": js_fail})
        self.addCleanup(shutil.rmtree, folder, True)
        path = self.cache()
        env["SWARMBOX_TEST_TIMINGS"] = path
        p = run_inproc("-j", "2", env=env)
        self.assertEqual(p.returncode, 1, p.stdout + p.stderr)
        self.assertRegex(p.stdout, r"(?m)^fast/test_js_fail\.mjs FAIL 1 tests, 0 skipped")
        self.assertIn("    rerun: sh tests/run.sh --only fast/test_js_fail.mjs", p.stdout)
        self.assertIn("ran nothing: test_js_skip.mjs (1 skipped)", p.stdout)
        self.assertIn("skipped 1: no browser", p.stdout)
        files = runner_mod.load_timings(path)
        for name in ("fast/test_js_ok.mjs", "fast/test_js_skip.mjs", "fast/test_js_fail.mjs"):
            self.assertIn(name, files)
            self.assertIsInstance(files[name].get("total"), float)
        # LPT scheduling uses recorded .mjs totals
        hist = {"fast/test_js_ok.mjs": {"total": 4.5}, "fast/test_js_skip.mjs": {"total": 0.1}}
        old = runner_mod.TESTS
        runner_mod.TESTS = folder
        self.addCleanup(setattr, runner_mod, "TESTS", old)
        units = runner_mod._plan_units(["fast/test_js_skip.mjs", "fast/test_js_ok.mjs"], 2, True, hist)
        self.assertEqual([u["file"] for u in units], ["fast/test_js_ok.mjs", "fast/test_js_skip.mjs"])


if __name__ == "__main__":
    unittest.main()
