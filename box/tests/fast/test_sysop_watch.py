"""The watcher of the resident sysop service (swarmbox_sysop/watch.py, `serve --watch`): it starts the service again when it is killed or crashes, and only
then. REAL processes: the Watcher runs in a child python (signals need a main thread) with a scripted child command, and the real `swarmbox-sysop serve
--watch` runs with the real service under it. No multiplexer, no model; the bus is not there (the service says `bus down` and goes on).
Run with: python3 -W error tests/fast/test_sysop_watch.py
"""
import os
import signal
import subprocess
import sys
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import sysop_support as ss  # noqa: E402

from swarmbox_sysop import paths  # noqa: E402

DRIVER = r"""
import sys
sys.path.insert(0, %(lib)r)
from swarmbox_sysop import paths, watch
w = watch.Watcher(paths.Paths(), %(argv)r, log=lambda m: print(m, flush=True), backoff=(0.01, 0.02), crashes=(%(n)d, 30.0))
sys.exit(w.run())
"""


def wait_for(fn, seconds=15.0):
    return ss.wait_for(fn, seconds, 0.01)


def alive(pid):
    try:
        os.kill(pid, 0)
        with open("/proc/%d/stat" % pid) as f:
            return f.read().rsplit(")", 1)[1].split()[0] != "Z"
    except (OSError, IndexError):
        return False


def group_gone(pgid, seconds=10.0):
    """wait until no live process is left in the process group (a group that was sent SIGKILL dies member by member)"""
    def left():
        for name in os.listdir("/proc"):
            if name.isdigit():
                try:
                    with open("/proc/%s/stat" % name) as f:
                        rest = f.read().rsplit(")", 1)[1].split()
                except (OSError, IndexError):
                    continue
                if rest[0] != "Z" and int(rest[3]) == pgid:
                    return True
        return False
    return ss.wait_for(lambda: not left(), seconds, 0.005)


class Scripted(unittest.TestCase):
    """a driver around a child that is a shell script: the script appends to a file at every start and then does what the test says"""

    def setUp(self):
        self.e = ss.Env()
        self.addCleanup(self.e.cleanup)
        self.starts = os.path.join(self.e.dir, "starts")
        self.mode = os.path.join(self.e.dir, "mode")
        self.procs = []
        self.addCleanup(self.stop_all)

    def stop_all(self):
        for p in self.procs:
            try:
                os.killpg(p.pid, signal.SIGKILL)        # the watcher and what it started: a group of their own
            except OSError:
                pass
            p.wait(5)
            group_gone(p.pid)

    def child_script(self):
        # a shell, not a python: the child starts many times per test (pid $$ is the process the watcher started; exec keeps it)
        return ("echo $$ >> '%s'\n"
                "mode=$(cat '%s' 2>/dev/null) || mode=sleep\n"
                "case $mode in\n"
                "  exit*) n=${mode#exit}; exit ${n:-1} ;;\n"
                "  kill9) kill -KILL $$ ;;\n"
                "  selfterm) kill -TERM $$; sleep 5 ;;\n"
                "esac\n"
                "exec sleep 60\n" % (self.starts, self.mode))

    def set_mode(self, m):
        with open(self.mode, "w") as f:
            f.write(m)

    def n_starts(self):
        try:
            with open(self.starts) as f:
                return len(f.read().split())
        except OSError:
            return 0

    def last_pid(self):
        with open(self.starts) as f:
            return int(f.read().split()[-1])

    def start_watcher(self, crashes=5):
        drv = DRIVER % {"lib": ss.LIB, "argv": ["/bin/sh", "-c", self.child_script()], "n": crashes}
        env = dict(self.e.env)
        p = subprocess.Popen([sys.executable, "-c", drv], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL, start_new_session=True)
        self.procs.append(p)
        return p

    def test_a_child_that_is_killed_is_started_again(self):
        w = self.start_watcher()
        self.assertTrue(wait_for(lambda: self.n_starts() == 1))
        first = self.last_pid()
        os.kill(first, signal.SIGKILL)
        self.assertTrue(wait_for(lambda: self.n_starts() == 2), "a kill -9 must not end the service for good")
        self.assertNotEqual(self.last_pid(), first)
        self.assertIsNone(w.poll(), "the watcher itself stays")

    def test_a_clean_exit_a_refused_setting_and_a_sigterm_are_not_restarted(self):
        for mode, rc in (("exit0", 0), ("exit2", 2)):
            with self.subTest(mode=mode):
                self.stop_all()
                for f in (self.starts,):
                    if os.path.exists(f):
                        os.unlink(f)
                self.set_mode(mode)
                w = self.start_watcher()
                self.assertEqual(w.wait(15), rc)
                self.assertEqual(self.n_starts(), 1)
        self.set_mode("selfterm")
        os.unlink(self.starts)
        w = self.start_watcher()
        self.assertEqual(w.wait(15), 0, "a child that ended by SIGTERM was stopped on purpose")
        self.assertEqual(self.n_starts(), 1)

    def test_a_crash_loop_ends_in_giving_up_with_a_file_that_says_so_and_a_second_watcher_wakes_it(self):
        self.set_mode("kill9")
        w = self.start_watcher(crashes=3)
        pth = paths.Paths(self.e.env)
        self.assertTrue(wait_for(lambda: os.path.exists(pth.crashloop)), "the panel and the user are told")
        self.assertEqual(self.n_starts(), 3)
        time.sleep(0.08)
        self.assertEqual(self.n_starts(), 3, "it gave up: no more starts")
        self.assertIsNone(w.poll(), "and it stays alive, waiting for the call")
        with open(pth.crashloop) as f:
            self.assertIn("keeps crashing", f.read())
        self.set_mode("sleep")
        w2 = self.start_watcher()                    # what `swarmbox-addon prepare` does
        self.assertEqual(w2.wait(10), 0, "a second watcher ends at once")
        self.assertTrue(wait_for(lambda: self.n_starts() == 4), "the first one started the service again")
        self.assertTrue(wait_for(lambda: not os.path.exists(pth.crashloop)))
        self.assertTrue(alive(self.last_pid()))

    def test_sigterm_stops_the_child_and_the_watcher_and_leaves_no_file(self):
        w = self.start_watcher()
        self.assertTrue(wait_for(lambda: self.n_starts() == 1))
        child = self.last_pid()
        pth = paths.Paths(self.e.env)
        self.assertTrue(os.path.exists(pth.watch_pidfile))
        w.send_signal(signal.SIGTERM)
        self.assertEqual(w.wait(15), 0)
        self.assertTrue(wait_for(lambda: not alive(child)), "the child went with it")
        self.assertFalse(os.path.exists(pth.watch_pidfile))


class RealService(unittest.TestCase):
    """the real `swarmbox-sysop serve --log --watch`, started once for the class (a watcher and the real service: two interpreters that load the
    whole service), then played through: a second `serve --watch` while the service runs changes nothing; kill -9 the service, it comes back;
    TERM the service, the watch ends. Each test reads its part."""

    @classmethod
    def setUpClass(cls):
        super().setUpClass()
        cls.e = ss.Env()
        cls.addClassCleanup(cls.e.cleanup)
        cls.pth = cls.e.paths
        cls.env = dict(os.environ)
        cls.env.update(cls.e.env)
        cls.env["PYTHONPATH"] = ss.LIB
        cls.watcher = subprocess.Popen(
            [sys.executable, "-B", "-c",
             "import sys; from swarmbox_sysop import cli, watch; "
             "_W = watch.Watcher; watch.Watcher = lambda *a, **k: _W(*a, backoff=(0.05, 0.2), **k); "
             "sys.exit(cli.main(['serve', '--log', '--watch']))"],
            env=cls.env, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        cls.addClassCleanup(cls.cleanup_procs)
        try:
            cls.play()
        except BaseException:
            cls.doClassCleanups()
            raise

    @classmethod
    def play(cls):
        sp = cls.service_pid
        cls.started = bool(wait_for(lambda: sp() and alive(sp()), 20))
        cls.first = sp()
        # a second watch start while the service runs
        r = subprocess.run([sys.executable, "-B", "-m", "swarmbox_sysop", "serve", "--log", "--watch"], env=cls.env, timeout=20, stdin=subprocess.DEVNULL,
                           capture_output=True)
        cls.second_rc = r.returncode
        time.sleep(0.15)
        cls.after_second = sp()
        cls.first_alive = alive(cls.first) if cls.first else False
        # kill -9 of the service, then a TERM
        if cls.first:
            os.kill(cls.first, signal.SIGKILL)
        cls.restarted = bool(wait_for(lambda: sp() not in (None, cls.first) and alive(sp()), 20))
        cls.second = sp()
        cls.watcher_alive_after_kill = cls.watcher.poll() is None
        if cls.restarted:
            os.kill(cls.second, signal.SIGTERM)
        try:
            cls.watch_rc = cls.watcher.wait(20)
        except subprocess.TimeoutExpired:
            cls.watch_rc = None
        cls.second_alive = alive(cls.second) if cls.second else None
        cls.pidfile_left = os.path.exists(cls.pth.watch_pidfile)

    @classmethod
    def cleanup_procs(cls):
        for pid in (cls.service_pid(), cls.watcher.pid):
            if pid and alive(pid):
                try:
                    os.kill(pid, signal.SIGKILL)
                except OSError:
                    pass
        try:
            os.killpg(cls.watcher.pid, signal.SIGKILL)      # whatever else the watcher started (a service that was being replaced)
        except OSError:
            pass
        try:
            cls.watcher.wait(5)
        except subprocess.TimeoutExpired:
            pass
        group_gone(cls.watcher.pid)

    @classmethod
    def service_pid(cls):
        try:
            with open(cls.pth.pidfile) as f:
                return int(f.read().strip())
        except (OSError, ValueError):
            return None

    def test_a_second_watch_start_changes_nothing_when_the_service_runs(self):
        self.assertTrue(self.started, "the service started under the watcher")
        self.assertEqual(self.second_rc, 0)
        self.assertEqual(self.after_second, self.first)
        self.assertTrue(self.first_alive)

    def test_kill_9_of_the_service_brings_it_back_and_a_term_does_not(self):
        self.assertTrue(self.started, "the service started under the watcher")
        self.assertNotEqual(self.first, self.watcher.pid)
        self.assertTrue(self.restarted, "the watcher started a new service")
        self.assertTrue(self.watcher_alive_after_kill)
        self.assertEqual(self.watch_rc, 0, "a stop on purpose ends the watch")
        self.assertFalse(self.second_alive)
        self.assertFalse(self.pidfile_left)


LIGHT = r"""
import sys, json
sys.path.insert(0, %(lib)r)
from swarmbox_sysop.__main__ import _light
fn = _light(%(argv)r)
print(json.dumps([fn is not None, sorted(m for m in sys.modules if m.startswith("swarmbox_sysop."))]))
"""


class LightEntry(unittest.TestCase):
    """the resident processes of the sysop (the watcher, the agent bridge, the brain's MCP proxy) run without the heavy modules: each lives as
    long as the box, and the whole package would cost each one ~12 MB"""

    HEAVY = {"swarmbox_sysop.service", "swarmbox_sysop.brain", "swarmbox_sysop.mcpserver", "swarmbox_sysop.cli"}

    def light(self, argv):
        import json
        r = subprocess.run([sys.executable, "-B", "-c", LIGHT % {"lib": ss.LIB, "argv": argv}], capture_output=True, text=True, timeout=20)
        self.assertEqual(r.returncode, 0, r.stderr)
        return json.loads(r.stdout)

    def test_the_resident_commands_load_no_heavy_module(self):
        for argv in (["serve", "--log", "--dock", "--watch"], ["agent"], ["mcp-proxy", "--reconnect", "/x.sock"]):
            found, mods = self.light(argv)
            self.assertTrue(found, argv)
            self.assertFalse(self.HEAVY & set(mods), (argv, sorted(self.HEAVY & set(mods))))

    def test_any_other_command_goes_to_the_full_cli(self):
        for argv in (["serve", "--log"], ["serve", "--watch", "--bogus"], ["serve", "--watch", "--watch"], ["status"], ["mcp-proxy"],
                     ["mcp-proxy", "a", "b"], ["agent", "x"]):
            self.assertFalse(self.light(argv)[0], argv)


if __name__ == "__main__":
    unittest.main()
