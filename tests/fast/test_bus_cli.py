"""swarmbox-bus as programs: the broker as a process and the command line against it, with the exit codes, stdin, streams, a stale socket
after kill -9, groups, many clients and 100 messages per second. No multiplexer, no network, no model. Run with: python3 tests/fast/test_bus_cli.py
"""
import concurrent.futures
import io
import json
import os
import queue
import signal
import subprocess
import sys
import threading
import time
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from bus_support import BUS_PATH, Conn, Process, bus, rpc, wait_for  # noqa: E402


def _cli_inproc(p, *args, stdin=b"", env=None):
    """Run bus.main(args) in-process against the real broker socket, returning CompletedProcess."""
    e = dict(p.env, **(env or {}))
    out, err = io.StringIO(), io.StringIO()
    fake_in = type("_Stdin", (), {"buffer": io.BytesIO(stdin if stdin is not None else b"")})()
    rc = 0
    with mock.patch.dict(os.environ, e, clear=True), \
            mock.patch.object(sys, "stdin", fake_in), \
            mock.patch.object(sys, "stdout", out), \
            mock.patch.object(sys, "stderr", err):
        try:
            res = bus.main(list(args))
            rc = res if isinstance(res, int) else 0
        except SystemExit as ex:
            rc = ex.code if isinstance(ex.code, int) else 1
    return subprocess.CompletedProcess(list(args), rc, out.getvalue().encode(), err.getvalue().encode())


def _line(f, timeout=10.0):
    """f.readline() with a deadline (a blocking read with no timeout hangs the file when a line never comes): AssertionError after
    `timeout`. The reader thread left behind ends when the test terminates the process (EOF)."""
    got = []
    t = threading.Thread(target=lambda: got.append(f.readline()), daemon=True)
    t.start()
    t.join(timeout)
    if t.is_alive():
        raise AssertionError("no line within %.0f s" % timeout)
    return got[0]


def _raw_sub(test, p, topic="jobs", group=None):
    """A protocol subscriber (no process) where the subscriber is not what the test is about: the CLI `sub` itself is in
    test_raw_prints_one_line_per_message_whatever_the_body, test_groups_share_between_two_cli_subscribers and the Streams tests."""
    c = Conn(p.path)
    test.addCleanup(c.close)
    rep = c.send({"op": "sub", "topic": topic, "group": group}).line()
    test.assertTrue(rep and rep.get("ok"), rep)
    return c


def _wait_topic(p, topic, timeout=5.0):
    return wait_for(lambda: any(t["topic"] == topic for t in rpc(p.path, {"op": "topics"}).get("result", [])), timeout, 0.005)


class Base(unittest.TestCase):
    def broker(self, **kw):
        p = Process(**kw).start()
        self.addCleanup(p.close)
        return p

    def idle(self):
        p = Process()
        self.addCleanup(p.close)
        return p


class Shared(Base):
    """one broker for the class (a broker process costs ~30 ms of CPU); broker(**kw) still gives a test its own"""
    @classmethod
    def setUpClass(cls):
        cls._broker = Process().start()

    @classmethod
    def tearDownClass(cls):
        cls._broker.close()

    def broker(self, **kw):
        if kw:
            return super().broker(**kw)
        return self._broker

    def tearDown(self):
        wait_for(lambda: not rpc(self._broker.path, {"op": "topics"}).get("result"), 2.0, 0.005)


class Usage(Base):
    def test_no_arguments_and_unknown_things_are_2(self):
        p = self.idle()
        cases = ([], ["frobnicate"], ["pub"], ["pub", "a", "b", "c"], ["pub", "--source"], ["pub", "--nope", "jobs", "x"], ["get", "a"], ["ls"],
                 ["sub"], ["sub", "a", "b"], ["sub", "--nope", "a"], ["sub", "--group"], ["sub", "--group", "g"], ["topics", "x"], ["watch", "x"],
                 ["watch", "--no-screen"], ["ping", "x"], ["restart", "x"], ["serve", "--nope"], ["serve", "--driver", "stub"])
        # Keep real subprocess checks for representative cases, run remaining argv validation in-process
        real_cases = cases[:2]
        inproc_cases = cases[2:]
        if os.environ.get("SWARMBOX_RUNNER_PARALLEL"):
            results = [(a, p.cli(*a)) for a in real_cases]
        else:
            with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
                results = list(pool.map(lambda a: (a, p.cli(*a)), real_cases))
        results += [(a, _cli_inproc(p, *a)) for a in inproc_cases]
        for args, r in results:
            with self.subTest(args=args):
                self.assertEqual(r.returncode, 2, r.stderr)
                self.assertTrue(r.stderr)
                self.assertEqual(r.stdout, b"")

    def test_help_prints_the_docstring_and_exits_0(self):
        p = self.idle()
        r = p.cli("--help")
        self.assertEqual(r.returncode, 0)
        self.assertIn(b"Exit codes: 0 ok, 1 other error, 2 usage, 3 nobody received the message", r.stdout)
        for a in ("-h", "help"):
            r = _cli_inproc(p, a)
            self.assertEqual(r.returncode, 0)
            self.assertIn(b"Exit codes: 0 ok, 1 other error, 2 usage, 3 nobody received the message", r.stdout)

    def test_the_documented_exit_codes_are_the_ones_of_the_code(self):
        self.assertEqual(bus.EXIT, {"no_subscriber": 3, "too_large": 5, "bad_topic": 6, "bad_group": 6, "bad_request": 6, "busy": 7})


class NotRunning(Base):
    def test_every_command_says_4_with_no_traceback(self):
        p = self.idle()
        cases = (["pub", "jobs", "x"], ["topics"], ["sub", "jobs"], ["sub", "--group", "g", "jobs"], ["watch"], ["ping"])
        r0 = p.cli(*cases[0], stdin=b"")
        results = [(cases[0], r0)] + [(a, _cli_inproc(p, *a, stdin=b"")) for a in cases[1:]]
        for args, r in results:
            with self.subTest(args=args):
                self.assertEqual(r.returncode, 4, r.stderr)
                self.assertIn(b"the bus is not running", r.stderr)
                self.assertNotIn(b"Traceback", r.stderr)

    def test_a_stale_socket_after_kill_9_is_4_and_a_new_broker_takes_over(self):
        p = self.broker()
        p.proc.kill()
        p.proc.wait()
        self.assertTrue(os.path.exists(p.path), "kill -9 leaves the socket file")
        r = p.cli("ping")
        self.assertEqual(r.returncode, 4)
        self.assertNotIn(b"Traceback", r.stderr)
        p.start()
        self.assertEqual(_cli_inproc(p, "ping").returncode, 0)

    def test_permission_denied_is_1(self):
        if os.geteuid() == 0:
            self.skipTest("root ignores the mode")
        p = self.broker()
        os.chmod(p.path, 0o000)
        r = _cli_inproc(p, "ping")
        self.assertEqual(r.returncode, 1)
        self.assertIn(b"permission denied", r.stderr)

    def test_a_socket_path_that_is_too_long_is_1(self):
        p = self.idle()
        r = _cli_inproc(p, "ping", env={"SB_BUS_SOCKET": "/tmp/" + "x" * 200})
        self.assertEqual(r.returncode, 1)

    def test_the_default_path_follows_sb_run_dir(self):
        p = self.broker()
        env = {"SB_BUS_SOCKET": ""}
        self.assertEqual(_cli_inproc(p, "ping", env=dict(env, SB_RUN_DIR=p.dir)).returncode, 0)
        self.assertEqual(_cli_inproc(p, "ping", env=dict(env, SB_RUN_DIR=p.dir + "x")).returncode, 4)


class Pub(Shared):
    def test_pub_exit_codes(self):
        p = self.broker()
        r = p.cli("pub", "jobs", "hi")
        self.assertEqual((r.returncode, r.stdout), (3, b""))
        self.assertIn(b"no_subscriber", r.stderr)
        self.assertEqual(_cli_inproc(p, "pub", "no good", "hi").returncode, 6)
        self.assertEqual(_cli_inproc(p, "pub", "tab/x/in", "text").returncode, 6)                 # the tab topics are gone: a slash is not a name
        sub = _raw_sub(self, p)
        r = p.cli("pub", "jobs", '{"run": "ls"}')
        self.assertEqual(r.returncode, 0)
        out = json.loads(r.stdout)
        self.assertRegex(out["id"], r"^[0-9a-f]{6}-\d+$")
        self.assertEqual(out["receivers"], 1)
        sub.close()

    def test_allow_none_and_the_count(self):
        p = self.broker()
        r = p.cli("pub", "--allow-none", "jobs", "hi")
        self.assertEqual((r.returncode, json.loads(r.stdout)["receivers"]), (0, 0))
        r = _cli_inproc(p, "pub", "jobs", "--allow-none", "hi")           # the flag may come anywhere before the end
        self.assertEqual(r.returncode, 0)
        subs = [_raw_sub(self, p), _raw_sub(self, p, group="g"), _raw_sub(self, p, group="g")]
        r = _cli_inproc(p, "pub", "jobs", "x")
        self.assertEqual(json.loads(r.stdout)["receivers"], 2)       # the plain subscriber, and one member of the group
        for c in subs:
            c.close()

    def test_bad_names_are_6(self):
        p = self.broker()
        self.assertEqual(p.cli("pub", "--", "-x", "m").returncode, 6)
        for t in ("a b", "a/b", "x" * 65):
            self.assertEqual(_cli_inproc(p, "pub", "--", t, "m").returncode, 6, t)
        for t in ("-x", "a b", "a/b", "x" * 65):
            self.assertEqual(_cli_inproc(p, "sub", "--", t).returncode, 6, t)
        r = _cli_inproc(p, "sub", "--group", "bad group", "jobs")
        self.assertEqual(r.returncode, 6)
        self.assertIn(b"bad_group", r.stderr)

    def test_topics_prints_one_line_of_json(self):
        p = self.broker()
        self.assertEqual(json.loads(p.cli("topics").stdout), [])
        s = _raw_sub(self, p, group="sysop")
        self.assertEqual(json.loads(_cli_inproc(p, "topics").stdout), [{"topic": "jobs", "subscribers": 1, "groups": {"sysop": 1}}])
        s.close()

    def test_message_forms_text_json_and_stdin(self):
        p = self.broker()
        sub = p.popen("sub", "--raw", "-v", "jobs")
        self.assertIn(b"subscribed", _line(sub.stderr))
        p.cli("pub", "jobs", "plain text with spaces")
        _cli_inproc(p, "pub", "jobs", '{"text": "run the tests"}')
        p.cli("pub", "jobs", "-", stdin=b'{"text":\n "multi line json"}\n')
        _cli_inproc(p, "pub", "jobs", stdin=b"from stdin by default\n")
        _cli_inproc(p, "pub", "jobs", "5")
        got = [_line(sub.stdout).decode().rstrip("\n") for _ in range(5)]
        sub.terminate()
        sub.wait()
        self.assertEqual(got, ["plain text with spaces", '{"text": "run the tests"}', '{"text": "multi line json"}',
                               "from stdin by default", "5"])

    def test_raw_prints_one_line_per_message_whatever_the_body(self):
        # a line reader (`while read -r goal`) must see one goal per published message
        p = self.broker()
        sub = p.popen("sub", "--raw", "-v", "jobs")
        self.assertIn(b"subscribed", _line(sub.stderr))
        msgs = ('"line one\\nline two"', "plain text", "null", '"null"', "5", '"5"', '"a\\rb"', '"é ü"', '{"k": "é\\nx"}', "NaN")
        for i, msg in enumerate(msgs):
            r = p.cli("pub", "jobs", msg) if i == 0 else _cli_inproc(p, "pub", "jobs", msg)
            self.assertEqual(r.returncode, 0, msg)
        got = [_line(sub.stdout).decode().rstrip("\n") for _ in range(10)]
        sub.terminate()
        sub.wait()
        self.assertEqual(got, ['"line one\\nline two"', "plain text", "null", '"null"', "5", '"5"', '"a\\rb"', "é ü", '{"k": "é\\nx"}', "NaN"])

    def test_nan_and_infinity_are_text_and_never_reach_a_subscriber_as_bare_json(self):
        p = self.broker()
        sub = _raw_sub(self, p)          # the lines exactly as the broker sends them to a subscriber
        for i, msg in enumerate(("NaN", "Infinity", "-Infinity", "1e999", "[NaN]")):
            r = p.cli("pub", "jobs", "--", msg) if i == 0 else _cli_inproc(p, "pub", "jobs", "--", msg)
            self.assertEqual(r.returncode, 0, msg)
        envs = [sub.f.readline().decode() for _ in range(5)]
        sub.close()
        for line in envs:
            json.loads(line, parse_constant=lambda c: self.fail("bare %s in %r" % (c, line)))
        self.assertEqual([json.loads(l)["body"] for l in envs], ["NaN", "Infinity", "-Infinity", "1e999", "[NaN]"])
        # a client that sends it anyway (not this CLI) is refused by the broker
        c = Conn(p.path)
        c.send(b'{"op":"pub","topic":"jobs","body":NaN}\n')
        self.assertEqual(c.line()["err"], "bad_request")
        c.close()
        c = Conn(p.path)
        c.send(b'{"op":"pub","topic":"jobs","body":1e999}\n')
        self.assertEqual(c.line()["err"], "bad_request")
        c.close()

    def test_double_dash_ends_the_options(self):
        p = self.broker()
        sub = p.popen("sub", "--raw", "-v", "jobs")
        self.assertIn(b"subscribed", _line(sub.stderr))
        for i, args in enumerate((("--", "jobs", "-5"), ("jobs", "--", "-x"), ("--source", "me", "--", "jobs", "--help"), ("jobs", "--"))):
            r = p.cli("pub", *args, stdin=b"from stdin\n") if i == 0 else _cli_inproc(p, "pub", *args, stdin=b"from stdin\n")
            self.assertEqual(r.returncode, 0, (args, r.stderr))
        got = [_line(sub.stdout).decode().rstrip("\n") for _ in range(4)]
        sub.terminate()
        sub.wait()
        self.assertEqual(got, ["-5", "-x", "--help", "from stdin"])
        for args in (("jobs", "-5"), ("jobs", "--help"), ("jobs", "-x")):           # without `--` a dash word is still an unknown option
            self.assertEqual(_cli_inproc(p, "pub", *args).returncode, 2, args)

    def test_source_flag_and_env(self):
        p = self.broker()
        sub = _raw_sub(self, p)
        _cli_inproc(p, "pub", "--source", "voice", "jobs", "a")
        _cli_inproc(p, "pub", "jobs", "b", env={"SB_BUS_SOURCE": "sysop"})
        _cli_inproc(p, "pub", "jobs", "c")
        srcs = [sub.line()["source"] for _ in range(3)]
        sub.close()
        self.assertEqual(srcs, ["voice", "sysop", "cli"])

    def test_a_big_body_goes_by_stdin_and_arrives_whole(self):
        p = self.broker()
        sub = p.popen("sub", "--raw", "jobs")
        self.assertTrue(_wait_topic(p, "jobs"))
        body = ("0123456789abcdef" * 56 * 1024)[:900 * 1024]
        r = p.cli("pub", "jobs", "-", stdin=body.encode())
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(_line(sub.stdout).decode().rstrip("\n"), body)
        sub.terminate()
        sub.wait()

    def test_too_large_is_5_from_stdin_and_from_a_long_argument(self):
        p = self.broker()
        r = _cli_inproc(p, "pub", "jobs", "-", stdin=b"x" * (bus.MAX_LINE + 10))
        self.assertEqual(r.returncode, 5)
        self.assertIn(b"too large", r.stderr)
        r = p.cli("pub", "jobs", "x" * 120000, stdin=b"")      # under the 128 KiB argv limit, over nothing: no subscriber
        self.assertEqual(r.returncode, 3)
        self.assertEqual(_cli_inproc(p, "ping").returncode, 0)

    def test_invalid_utf8_on_stdin_is_6(self):
        p = self.broker()
        self.assertEqual(_cli_inproc(p, "pub", "jobs", "-", stdin=b"\xff\xfe").returncode, 6)


class Streams(Shared):
    def test_sub_exits_4_when_the_broker_goes_away_and_watch_too(self):
        p = Base.broker(self)
        sub, watch = p.popen("sub", "-v", "jobs"), p.popen("watch", "-v")
        for c in (sub, watch):      # both are connected, or the one that is late says "the bus is not running" instead of "the broker closed the connection"
            self.assertIn(b"subscribed", _line(c.stderr))
        p.stop()
        for c in (sub, watch):
            self.assertEqual(c.wait(10), 4)
            self.assertIn(b"the broker closed the connection", c.stderr.read())

    def test_sub_of_a_bad_topic_is_6(self):
        p = self.broker()
        self.assertEqual(p.cli("sub", "tab/x/in").returncode, 6)

    def test_groups_share_between_two_cli_subscribers(self):
        p = self.broker()
        a, b = p.popen("sub", "--raw", "-v", "--group", "w", "jobs"), p.popen("sub", "--raw", "-v", "--group", "w", "jobs")
        for s in (a, b):
            self.assertIn(b"subscribed", _line(s.stderr))
        # one message at a time, each read (with a deadline) before the next is published: a member that has not read its last message
        # is passed over, so publishing all six at once gives a slow reader fewer and an exact split could wait forever. Both idle,
        # the group is round robin: the six alternate, three each.
        got = queue.Queue()

        def drain(idx, proc):
            for line in proc.stdout:
                got.put((idx, line.decode().strip()))

        for idx, s in enumerate((a, b)):
            threading.Thread(target=drain, args=(idx, s), daemon=True).start()
        outs = ([], [])
        for i in range(6):
            self.assertEqual(_cli_inproc(p, "pub", "jobs", "m%d" % i).returncode, 0)
            try:
                idx, line = got.get(timeout=10)
            except queue.Empty:
                self.fail("m%d reached no member within 10 s" % i)
            outs[idx].append(line)
        for s in (a, b):
            s.terminate()
            s.wait()
        self.assertEqual(sorted(outs[0] + outs[1]), ["m%d" % i for i in range(6)])
        self.assertEqual((len(outs[0]), len(outs[1])), (3, 3))

    def test_ctrl_c_is_130_and_a_closed_pipe_ends_quietly(self):
        p = self.broker()
        sub = p.popen("sub", "jobs")
        self.assertTrue(_wait_topic(p, "jobs"))
        sub.send_signal(signal.SIGINT)
        self.assertEqual(sub.wait(10), 130)
        wait_for(lambda: not rpc(p.path, {"op": "topics"}).get("result"), 2.0, 0.005)
        sub = subprocess.Popen("%s -S %s sub jobs | head -n 1" % (sys.executable, BUS_PATH), shell=True, env=p.env, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        self.assertTrue(_wait_topic(p, "jobs"))
        self.assertEqual(_cli_inproc(p, "pub", "jobs", "one").returncode, 0)
        # the subscriber learns that head is gone only when it writes after head exited: publish until it ends (one more message could
        # reach the pipe before head read the first line and exited, and the subscriber would then wait for a third that never came)
        end = time.monotonic() + 10
        while sub.poll() is None and time.monotonic() < end:
            _cli_inproc(p, "pub", "jobs", "more")
            wait_for(lambda: sub.poll() is not None, 0.05, 0.005)
        out, err = sub.communicate(10)
        self.assertEqual((out.strip().count(b"\n"), err), (0, b""))

    def test_watch_prints_one_json_line_per_message(self):
        p = self.broker()
        w = p.popen("watch", "-v")
        self.assertIn(b"subscribed", _line(w.stderr))
        p.cli("pub", "--allow-none", "--source", "t", "alpha", '{"a": 1}')
        ev = json.loads(_line(w.stdout))
        w.terminate()
        w.wait()
        self.assertEqual((ev["kind"], ev["topic"], ev["receivers"], ev["result"], ev["envelope"]["body"], ev["envelope"]["source"]),
                         ("pub", "alpha", 0, "ok", {"a": 1}, "t"))


class SecondBroker(Base):
    def test_serve_twice_is_8_and_the_first_lives(self):
        p = self.broker()
        r = p.cli("serve")
        self.assertEqual(r.returncode, 8)
        self.assertIn(b"another broker holds", r.stderr)
        self.assertEqual(_cli_inproc(p, "ping").returncode, 0)
        self.assertIsNone(p.proc.poll())

    def test_sigterm_removes_the_socket_and_exits_0(self):
        p = self.broker()
        p.proc.terminate()
        self.assertEqual(p.proc.wait(10), 0)
        self.assertFalse(os.path.exists(p.path))
        self.assertIn("listening on", p.log())

    def test_a_dead_broker_lets_the_next_one_start_at_once(self):
        p = self.broker()
        for _ in range(3):
            p.proc.kill()
            p.proc.wait()
            p.start()
        self.assertEqual(_cli_inproc(p, "ping").returncode, 0)


class Restart(Base):
    def test_restart_signals_the_supervisor_of_the_pid_file(self):
        p = self.idle()
        got = os.path.join(p.dir, "got")
        sup = subprocess.Popen([sys.executable, "-c", "import signal,time,sys\nsignal.signal(signal.SIGUSR1, lambda *a: open(sys.argv[1],'w').write('usr1'))\n"
                                "print('ready', flush=True)\ntime.sleep(30)", got], stdout=subprocess.PIPE)
        self.addCleanup(lambda: (sup.kill(), sup.wait(), sup.stdout.close()))
        self.assertEqual(p.cli("restart").returncode, 1)               # no pid file yet
        _line(sup.stdout)
        with open(os.path.join(p.dir, "bus-supervisor.pid"), "w") as f:
            f.write("%d\n" % sup.pid)
        r = p.cli("restart")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue(wait_for(lambda: os.path.exists(got)))
        for junk in ("", "abc", "1", "999999999"):
            with open(os.path.join(p.dir, "bus-supervisor.pid"), "w") as f:
                f.write(junk)
            self.assertEqual(_cli_inproc(p, "restart").returncode, 1, junk)


class ClientPath(Shared):
    def test_the_client_never_imports_asyncio(self):
        p = self.broker()
        code = ("import sys, runpy\nsys.argv = ['swarmbox-bus', sys.argv[1], 'jobs', 'x']\n"
                "try:\n    runpy.run_path(%r, run_name='__main__')\nexcept SystemExit as e:\n    print('rc', e.code)\n"
                "print('asyncio' in sys.modules)" % BUS_PATH)
        r = subprocess.run([sys.executable, "-S", "-c", code, "pub"], env=p.env, capture_output=True, text=True)
        self.assertIn("rc 3", r.stdout)
        self.assertTrue(r.stdout.strip().endswith("False"), r.stdout + r.stderr)

    def test_the_client_starts_fast(self):
        p = self.broker()
        t = []
        for _ in range(5):
            t0 = time.time()
            p.cli("ping")
            t.append(time.time() - t0)
        t.sort()
        median = t[len(t) // 2]
        print("   swarmbox-bus ping, median of 5: %.1f ms" % (median * 1000), file=sys.stderr)
        self.assertLess(median, 0.25, "a CLI call must stay cheap enough for a shell hook")


class Load(Shared):
    def test_many_clients_in_parallel_all_delivered_once(self):
        p = self.broker()
        subs = [_raw_sub(self, p, group="w") for _ in range(3)]
        seen_by = [[] for _ in subs]

        def read(c, got):               # a member that does not read falls behind and the broker says busy: drain like `sub` does
            try:
                while True:
                    env = c.line()
                    if env is None:
                        return
                    got.append(env["body"])
            except (OSError, ValueError):
                return

        readers = [threading.Thread(target=read, args=(c, got), daemon=True) for c, got in zip(subs, seen_by)]
        for t in readers:
            t.start()
        n_threads, per = 4, 5
        fails = []

        def work(k):       # raw clients: the CLI publisher as a process is test_100_messages_per_second_one_process_each
            for i in range(per):
                r = rpc(p.path, {"op": "pub", "topic": "jobs", "body": "m-%d-%d" % (k, i), "source": "t%d" % k})
                if not r.get("ok"):
                    fails.append(r)

        ts = [threading.Thread(target=work, args=(k,)) for k in range(n_threads)]
        [t.start() for t in ts]
        [t.join() for t in ts]
        self.assertEqual(fails, [])
        rpc(p.path, {"op": "ping"})
        time.sleep(0.05)
        for c in subs:
            c.close()                   # the readers see the end of their stream
        for t in readers:
            t.join(10)
        seen = [m for got in seen_by for m in got]
        self.assertEqual(len(seen), n_threads * per)
        self.assertEqual(len(set(seen)), n_threads * per, "a message went to two members of one group")

    def test_100_messages_per_second_one_process_each(self):
        p = self.broker()
        sub = p.popen("sub", "--raw", "jobs")
        self.assertTrue(_wait_topic(p, "jobs"))
        total, rate = 25, 100
        start = time.time()
        procs = []
        fails = 0
        for i in range(total):
            delay = start + i / rate - time.time()
            if delay > 0:
                time.sleep(delay)
            procs.append(subprocess.Popen([sys.executable, "-S", BUS_PATH, "pub", "jobs", str(i)], env=p.env, stdout=subprocess.DEVNULL))
        for q in procs:
            fails += q.wait(30) != 0
        elapsed = time.time() - start
        self.assertEqual(fails, 0)
        got = []
        sub.stdout.flush()
        end = time.time() + 10
        while len(got) < total and time.time() < end:
            try:
                line = _line(sub.stdout, max(0.1, end - time.time()))
            except AssertionError:
                break
            if not line:
                break
            got.append(int(line))
        sub.terminate()
        sub.wait()
        print("   %d messages in %.1f s, %d delivered" % (total, elapsed, len(got)), file=sys.stderr)
        self.assertEqual(len(got), total)
        self.assertEqual(sorted(got), list(range(total)))


if __name__ == "__main__":
    unittest.main()
