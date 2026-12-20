"""Fast tests of the hermetic brain (docs/sysop-design.md, "The hermetic brain"): what the brain gets and what it does not, run the way the service
runs it: resident (brain.Runtime, docs/sysop-design.md, "The resident process"), the goal's MCP server hosted outside the sandbox (brain.McpHost)
behind the reconnecting proxy, the brain home, the environment by allowlist, the Landlock domain (without the suite's extra folder: only
the brain home and /dev), and the live log of the goal.

The brain is the fake claude of tests/support/fixtures/sysop (a scripted brain over the real MCP server); swarmbox-tabs is the fake of
sysop_support. No model, no herdr-core.

Run: python3 tests/fast/test_sysop_hermetic.py
"""
import json
import os
import socket
import sys
import time
import unittest
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import sysop_support as ss  # noqa: E402

from swarmbox_sysop import brain, events, history, ipc, landlock, mcpserver  # noqa: E402

PRODUCT_GRACE = brain.GRACE_AFTER_DONE


def _read(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return ""


class _Bench:
    """One goal of the resident brain as the service runs it, its MCP server hosted outside the sandbox. A mixin: `bench` and `go` take the
    cleanup to register with, so a class can run its goal once in setUpClass (the goal is the expensive part: three processes) and its tests
    read what it left."""

    @staticmethod
    def bench(o, cleanup):
        o.e = ss.Env()
        cleanup(o.e.cleanup)
        o.tabs = ss.FakeTabs(os.path.join(o.e.dir, "tabs.sock"))
        cleanup(o.tabs.stop)
        o.pth = o.e.paths.make()
        o.gdir = os.path.join(o.pth.goals, "g1")
        os.mkdir(o.gdir, 0o700)
        saved = dict(os.environ)
        cleanup(lambda: (os.environ.clear(), os.environ.update(saved)))
        os.environ.update({k: v for k, v in o.e.env.items() if k.startswith(("SB_", "SWARMBOX_"))})
        os.environ.pop("SWARMBOX_TEST_SANDBOX_DIRS", None)        # the real domain: the fake writes its records in the goal folder
        os.environ["PATH"] = o.e.env["PATH"]
        os.environ.update(o.tabs.cmd_env)
        # the fake writes its records where the brain's domain allows: its home (the goal folder is not the brain's any more)
        records = o.pth.brain_home
        os.makedirs(records, 0o700, exist_ok=True)
        o.log = os.path.join(records, "claude.log")
        o.out = os.path.join(records, "out.jsonl")
        os.environ.update({"SWARMBOX_TEST_FAKE_CLAUDE_LOG": o.log, "SWARMBOX_TEST_FAKE_CLAUDE_OUT": o.out})
        patcher = mock.patch.object(brain, "GRACE_AFTER_DONE", 0.2)
        patcher.start()
        cleanup(patcher.stop)

    @staticmethod
    def go(o, cleanup, steps, sandbox=True, goal="do it"):
        p = os.path.join(o.gdir, "script.json")
        with open(p, "w") as f:
            json.dump(steps, f)
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_SCRIPT"] = p
        cfg = o.e.cfg(max_seconds=30)
        ctx = os.path.join(o.gdir, "context.json")
        ipc.write_json(ctx, {"goal": "g1", "source": "cli", "goal_dir": o.gdir, "audit": o.pth.audit, "countdown": 0,
                             "max_steps": 0, "deadline": time.time() + 30})
        o.events = events.EventLog(os.path.join(o.gdir, "events.jsonl"))
        sock = o.pth.mcp_socket("g1")
        host = brain.McpHost(sock, brain.server_env(ctx, o.pth, ss.LIB), o.events)
        host.start()
        cleanup(host.stop)
        o.sock = sock
        o.home = brain.prepare_home(o.pth.brain_home)
        opts = brain.options(cfg.brain)
        rt = brain.Runtime()
        cleanup(rt.close)
        err = rt.ensure(cfg, opts, o.home, sock, o.pth, ss.LIB, "", sandbox=sandbox)
        if err:
            host.stop()
            o.events.close()
            return brain.Result("failed", err)
        res = rt.run_goal(cfg, goal, o.gdir, lambda: False, lambda: None, time.time() + 30, o.events, opts)
        host.stop()
        o.events.close()
        rt.close()
        return res

    def logged(self):
        with open(self.log) as f:
            return json.load(f)

    def records(self):
        try:
            with open(self.out) as f:
                return [json.loads(x) for x in f]
        except OSError:
            return []


class Hermetic(_Bench, unittest.TestCase):
    """One goal, run once for the class, that every test here reads: the login of the agent and other secrets of the service in the
    environment, the brain's command behind an addon shim, writes inside and outside the sandbox, then say, box_state and done."""

    @classmethod
    def setUpClass(cls):
        super().setUpClass()
        try:
            cls._run_goal()
        except BaseException:
            cls.doClassCleanups()
            raise

    @classmethod
    def _run_goal(cls):
        cleanup = cls.addClassCleanup
        cls.bench(cls, cleanup)
        os.environ.update({"CLAUDE_CODE_OAUTH_TOKEN": "tok", "GH_TOKEN": "other-secret", "OPENAI_API_KEY": "other-secret-2"})
        # as the real CLI: a tool block is written out before its call reaches the server (the order the mcp test asserts)
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_CALL_DELAY"] = "0.05"
        # found in the nested box: the brain's command is a SwarmBox shim (install on first use, then exec), which inside the sandbox can
        # neither take the addon lock in /tmp/swarmbox nor find the user's install (HOME is the brain home). The service resolves it first,
        # installing the addon when it has none yet.
        bindir = os.path.join(cls.e.dir, "shimbin")
        os.makedirs(bindir)
        shim = os.path.join(bindir, "swarmbox-shim")
        with open(shim, "w") as f:
            f.write("#!/bin/sh\necho 'the shim ran inside the sandbox' >&2\nexit 69\n")
        os.chmod(shim, 0o755)
        os.symlink(shim, os.path.join(bindir, "claude"))
        cls.addon_calls = calls = os.path.join(cls.e.dir, "addon-calls")
        with open(os.path.join(bindir, "swarmbox-addon"), "w") as f:
            f.write("#!/bin/sh\necho \"$*\" >> %s\n"
                    "case $1 in\n"
                    "  install) touch %s.installed ;;\n"
                    "  where) [ -e %s.installed ] && [ \"$2 $3\" = 'claude claude' ] && echo %s && exit 0; exit 1 ;;\n"
                    "esac\n" % (calls, calls, calls, os.path.join(ss.FAKE_BIN, "claude")))
        os.chmod(os.path.join(bindir, "swarmbox-addon"), 0o755)
        os.environ["PATH"] = bindir + os.pathsep + os.environ["PATH"]
        cls.outside = os.path.join(cls.e.dir, "outside.txt")
        cls.res = cls.go(cls, cleanup, [{"write": cls.outside}, {"write": os.path.join(cls.pth.brain_home, "work", "inside.txt")},
                                        {"write": os.path.join(cls.gdir, "goal.txt")},
                                        {"tool": "say", "args": {"text": "olhando as abas"}}, {"tool": "box_state"},
                                        {"tool": "done", "args": {"summary": "pronto"}}])

    def test_the_brain_gets_its_own_login_and_home_and_nothing_else_of_the_service(self):
        got = self.logged()
        self.assertIn("CLAUDE_CODE_OAUTH_TOKEN", got["env_names"], "the agent's SECRET_ENV is its login")
        for name in ("GH_TOKEN", "OPENAI_API_KEY", "SB_RUN_DIR"):
            self.assertNotIn(name, got["env_names"], "%s is the service's, not the brain's" % name)
        self.assertEqual(got["home"], self.home["root"])
        self.assertEqual(got["tmpdir"], self.home["tmp"])
        self.assertEqual(got["claude_config_dir"], self.home["config"], "BRAIN_HOME_ENV points the CLI at its own configuration folder")
        self.assertEqual(got["cwd"], self.home["work"], "a fixed working directory: the session does not depend on the goal folder")
        self.assertEqual(oct(os.stat(self.home["root"]).st_mode & 0o777), "0o700")

    def test_the_preset_turns_off_user_and_project_settings_hooks_and_slash_commands(self):
        argv = self.logged()["argv"]
        self.assertEqual(argv[argv.index("--setting-sources") + 1], "")
        self.assertIn("--disable-slash-commands", argv)
        with open(argv[argv.index("--settings") + 1]) as f:
            self.assertEqual(json.load(f), {"disableAllHooks": True}, "the settings file of the agent's read-only folder")
        self.assertEqual(argv[argv.index("--tools") + 1], "")

    def test_the_mcp_server_runs_outside_the_sandbox_and_its_events_join_the_brains(self):
        self.assertEqual(self.res.outcome, "done", self.res.error)
        self.assertEqual(self.res.summary, "pronto")
        got = events.read(os.path.join(self.gdir, "events.jsonl"))
        self.assertEqual([e["seq"] for e in got], list(range(1, len(got) + 1)))
        by = lambda t: [e for e in got if e["type"] == t]       # noqa: E731
        starts = by("action.start")
        self.assertEqual([(e["block"], e["fn"]) for e in starts], [("toolu_fake1_1", "say"), ("toolu_fake1_2", "box_state"), ("toolu_fake1_3", "done")])
        self.assertEqual([(e["id"], e["fn"]) for e in by("call")], [("toolu_fake1_1", "say"), ("toolu_fake1_2", "box_state"), ("toolu_fake1_3", "done")],
                         "the MCP server got the CLI's tool-use id: the call joins its block of the stream exactly")
        self.assertTrue(all(e["ok"] for e in by("call.end")))
        self.assertEqual("".join(e["text"] for e in by("say.delta")), "olhando as abas", "the say streamed before it ran")
        self.assertEqual([e["text"] for e in by("say")], ["olhando as abas"])
        self.assertEqual([e["summary"] for e in by("done")], ["pronto"])
        first_delta = next(e["seq"] for e in got if e["type"] == "say.delta")
        self.assertLess(first_delta, by("call")[0]["seq"], "the text is seen before the call runs")
        # the server wrote the audit of the box (state/sysop/events.jsonl): a folder the brain's domain does not allow
        with open(self.pth.audit) as f:
            self.assertTrue(any('"box_state"' in line for line in f))
        self.assertFalse(os.path.exists(self.sock), "the socket is gone once the brain connected")

    @unittest.skipUnless(landlock.abi(), "Landlock is not available in this kernel or container")
    def test_the_sandbox_denies_writes_outside_the_brain_home(self):
        self.assertEqual(self.res.outcome, "done", self.res.error)
        w = {os.path.basename(r["write"]): r for r in self.records() if "write" in r}
        self.assertFalse(w["outside.txt"]["ok"])
        self.assertIn("ermission", w["outside.txt"]["error"])
        self.assertFalse(os.path.exists(self.outside))
        self.assertTrue(w["inside.txt"]["ok"])
        self.assertFalse(w["goal.txt"]["ok"], "the goal folder changes at each goal: the resident brain's domain does not hold it")

    def test_an_addon_shim_is_resolved_to_the_real_program_outside_the_sandbox(self):
        """the goal's brain command is the shim of setUpClass: it is resolved (and the addon installed) before the sandboxed start"""
        self.assertEqual(self.res.outcome, "done", self.res.error)
        with open(self.addon_calls) as f:
            self.assertEqual(f.read().split("\n")[:3], ["where claude claude", "install claude", "where claude claude"])
        self.assertTrue(os.path.exists(self.log), "the real program ran")
        self.assertEqual(brain.real_program("/usr/bin/env", {"addon": "claude"}), "/usr/bin/env", "a program that is not a shim runs as it is")


class HermeticOneOff(_Bench, unittest.TestCase):
    """goals that need a setting of their own: the sandbox off, a brain that is not logged in"""

    def setUp(self):
        self.bench(self, self.addCleanup)

    def test_with_the_sandbox_off_the_brain_writes_where_it_likes(self):
        outside = os.path.join(self.e.dir, "outside.txt")
        res = self.go(self, self.addCleanup, [{"write": outside}, {"tool": "done", "args": {"summary": "ok"}}], sandbox=False)
        self.assertEqual(res.outcome, "done", res.error)
        self.assertTrue(os.path.exists(outside))

    def test_a_hermetic_brain_without_its_token_says_how_to_log_in(self):
        os.environ.pop("CLAUDE_CODE_OAUTH_TOKEN", None)
        os.environ.pop("ANTHROPIC_API_KEY", None)
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_MODE"] = "notloggedin"
        res = self.go(self, self.addCleanup, [])
        self.assertEqual(res.outcome, "failed")
        self.assertIn("not logged in", res.error)
        self.assertIn("CLAUDE_CODE_OAUTH_TOKEN", res.error)
        self.assertIn("not with a login made in a tab", res.error)


class McpHostSocket(unittest.TestCase):
    def setUp(self):
        self.e = ss.Env()
        self.addCleanup(self.e.cleanup)
        self.pth = self.e.paths.make()

    def test_one_connection_only_and_a_socket_path_too_long_is_refused(self):
        gdir = os.path.join(self.pth.goals, "g1")
        os.makedirs(gdir, 0o700)
        ctx = os.path.join(gdir, "context.json")
        ipc.write_json(ctx, {"goal": "g1", "source": "cli", "goal_dir": gdir, "audit": self.pth.audit})
        sock = self.pth.mcp_socket("g1")
        host = brain.McpHost(sock, brain.server_env(ctx, self.pth, ss.LIB, base=dict(os.environ, **self.e.env)))
        host.start()
        self.addCleanup(host.stop)
        self.assertEqual(oct(os.stat(sock).st_mode & 0o777), "0o600")
        a = socket.socket(socket.AF_UNIX)
        a.connect(sock)
        self.addCleanup(a.close)
        a.sendall(b'{"jsonrpc":"2.0","id":1,"method":"ping"}\n')
        self.assertIn(b'"id": 1', a.recv(4096))
        self.assertTrue(ss.wait_for(lambda: not os.path.exists(sock), 3))
        b = socket.socket(socket.AF_UNIX)
        self.addCleanup(b.close)
        with self.assertRaises(OSError):
            b.connect(sock)
        with self.assertRaises(brain.McpHostError):
            brain.McpHost("/tmp/" + "x" * 120 + ".sock", {}).start()


class ReconnectingProxy(unittest.TestCase):
    """mcp-proxy --reconnect (docs/sysop-design.md, "The resident process"): one brain, a server per goal on the same socket path."""

    def setUp(self):
        self.e = ss.Env()
        self.addCleanup(self.e.cleanup)
        self.pth = self.e.paths.make()
        self.sock = self.pth.mcp_socket("brain")

    def host(self, gid):
        gdir = os.path.join(self.pth.goals, gid)
        os.makedirs(gdir, 0o700)
        ctx = os.path.join(gdir, "context.json")
        ipc.write_json(ctx, {"goal": gid, "source": "cli", "goal_dir": gdir, "audit": self.pth.audit})
        h = brain.McpHost(self.sock, brain.server_env(ctx, self.pth, ss.LIB, base=dict(os.environ, **self.e.env)))
        h.start()
        self.addCleanup(h.stop)
        return h

    def proxy(self):
        import subprocess
        p = subprocess.Popen([sys.executable, "-B", "-m", "swarmbox_sysop", "mcp-proxy", "--reconnect", self.sock], stdin=subprocess.PIPE,
                             stdout=subprocess.PIPE, env=dict(os.environ, PYTHONPATH=ss.LIB))
        self.addCleanup(lambda: (p.kill(), p.wait(), p.stdin.close(), p.stdout.close()))
        return p

    @staticmethod
    def ask(p, rid, method="tools/list"):
        p.stdin.write(json.dumps({"jsonrpc": "2.0", "id": rid, "method": method}).encode() + b"\n")
        p.stdin.flush()
        return json.loads(p.stdout.readline())

    def test_the_proxy_follows_the_server_of_each_goal_and_answers_for_none(self):
        p = self.proxy()
        none = self.ask(p, 1)
        self.assertEqual(none["error"]["message"], mcpserver.NO_GOAL, "no goal: the proxy answers, the brain never hangs")
        a = self.host("g1")
        self.assertIn("tools", self.ask(p, 2)["result"])
        a.stop()
        b = self.host("g2")
        self.assertIn("tools", self.ask(p, 3)["result"], "the same proxy reaches the next goal's server, with no handshake of its own")
        self.assertTrue(ss.wait_for(lambda: not os.path.exists(self.sock), 3), "each server still takes one connection only")
        b.stop()
        self.assertEqual(self.ask(p, 4)["error"]["message"], mcpserver.NO_GOAL)
        self.assertIsNone(p.poll(), "the proxy outlives the servers: the brain keeps its MCP server")


class _ResidentBench:
    """The resident brain (brain.Runtime) with the fake claude in its resident mode, goal after goal, as the service runs it. A mixin: `bench`
    takes the cleanup to register with (a class that plays one sequence of goals for all its tests sets it up in setUpClass)."""

    @staticmethod
    def bench(o, cleanup):
        o.e = ss.Env()
        cleanup(o.e.cleanup)
        o.tabs = ss.FakeTabs(os.path.join(o.e.dir, "tabs.sock"))
        cleanup(o.tabs.stop)
        o.pth = o.e.paths.make()
        saved = dict(os.environ)
        cleanup(lambda: (os.environ.clear(), os.environ.update(saved)))
        os.environ.update({k: v for k, v in o.e.env.items() if k.startswith(("SB_", "SWARMBOX_"))})
        os.environ["PATH"] = o.e.env["PATH"]
        os.environ.update(o.tabs.cmd_env)
        o.log = os.path.join(o.e.dir, "claude.log")
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_LOG"] = o.log
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_SESSION"] = "s-1"
        p = os.path.join(o.e.dir, "script.json")
        with open(p, "w") as f:
            json.dump([{"tool": "done", "args": {"summary": "ok"}}], f)
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_SCRIPT"] = p
        o.cfg = o.e.cfg(max_seconds=30)
        o.opts = brain.options(o.cfg.brain)
        o.home = brain.prepare_home(o.pth.brain_home)
        o.sock = o.pth.mcp_socket("brain")
        o.rt = brain.Runtime()
        cleanup(o.rt.close)
        o.n = 0
        for patcher in (mock.patch.object(brain, "GRACE_AFTER_DONE", 0.1), mock.patch.object(brain, "INTERRUPT_WAIT", 0.5)):
            patcher.start()
            cleanup(patcher.stop)

    @staticmethod
    def play(o, sid="", stop_when_started=False):
        o.n += 1
        gid = "g%d" % o.n
        gdir = os.path.join(o.pth.goals, gid)
        os.makedirs(gdir, 0o700)
        ctx = os.path.join(gdir, "context.json")
        ipc.write_json(ctx, {"goal": gid, "source": "cli", "goal_dir": gdir, "audit": o.pth.audit, "countdown": 0,
                             "deadline": time.time() + 30})
        ev = events.EventLog(os.path.join(gdir, "events.jsonl"))
        host = brain.McpHost(o.sock, brain.server_env(ctx, o.pth, ss.LIB), ev)
        host.start()
        try:
            err = o.rt.ensure(o.cfg, o.opts, o.home, o.sock, o.pth, ss.LIB, sid)
            if err is not None:
                raise AssertionError("the brain did not start: %s" % err)
            stream = os.path.join(gdir, "stream.jsonl")
            # the stop comes once the brain said the init of its turn (it has taken the goal: the interrupt is for this turn, not lost before it)
            stop = (lambda: '"init"' in _read(stream)) if stop_when_started else (lambda: False)
            return o.rt.run_goal(o.cfg, "goal %d" % o.n, gdir, stop, lambda: None, time.time() + 30, ev, o.opts), gdir
        finally:
            host.stop()
            ev.close()

    def logged(self):
        with open(self.log) as f:
            return json.load(f)


class ResidentConversation(_ResidentBench, unittest.TestCase):
    """One sequence of goals, played once for the class: two goals on the session s-1 (two turns of one process), a + New (no session: a new
    process), its process killed, then a goal on s-1 again (a dead process: a new one that resumes the session), and a second goal during which
    that brain dies."""

    @classmethod
    def setUpClass(cls):
        super().setUpClass()
        try:
            cls.bench(cls, cls.addClassCleanup)
            cls.a, cls.adir = cls.play(cls)
            cls.first = cls.logged(cls)
            cls.b, cls.bdir = cls.play(cls, "s-1")
            cls.second = cls.logged(cls)
            cls.play(cls, "")                 # + New: the conversation has no session, the live process does
            cls.fresh = cls.logged(cls)
            os.kill(cls.fresh["pid"], 9)
            cls.died = ss.wait_for(lambda: not cls.rt.alive(), 5)
            os.environ["SWARMBOX_TEST_FAKE_CLAUDE_MODE"] = "crash-after"     # the brain that resumes ends its first goal, then dies in its second
            cls.resumed, _ = cls.play(cls, "s-1")
            cls.again = cls.logged(cls)
            cls.crashed, _ = cls.play(cls, "s-1")
            cls.alive_after_crash = cls.rt.alive()
        except BaseException:
            cls.doClassCleanups()
            raise

    def test_two_goals_are_two_turns_of_one_process_and_each_pays_its_own_cost(self):
        a, b, adir, bdir, first, second = self.a, self.b, self.adir, self.bdir, self.first, self.second
        self.assertEqual((a.outcome, a.summary, b.outcome, b.summary), ("done", "ok", "done", "ok"))
        self.assertEqual((first["pid"], second["goals"]), (second["pid"], 2), "one process, two turns")
        self.assertNotIn("--resume", second["argv"])
        self.assertEqual((a.cost, b.cost), (0.0012, 0.0012), "the CLI reports a total: each goal gets the difference")
        self.assertEqual([e["cost"] for e in events.read(os.path.join(bdir, "events.jsonl")) if e["type"] == "usage"], [0.0012],
                         "the live log of a goal says its own cost too")
        self.assertEqual(b.session_id, "s-1")
        for d in (adir, bdir):
            with open(os.path.join(d, "stream.jsonl")) as f:
                self.assertEqual(sum('"type": "result"' in line for line in f), 1, "each goal keeps the lines of its own turn")

    def test_a_new_conversation_starts_a_new_process_and_a_dead_one_resumes_the_session(self):
        pid, fresh, again = self.second["pid"], self.fresh, self.again
        self.assertNotEqual(fresh["pid"], pid)
        self.assertNotIn("--resume", fresh["argv"])
        self.assertTrue(self.died, "the killed process was seen dead")
        self.assertNotEqual(again["pid"], fresh["pid"])
        self.assertEqual(again["argv"][again["argv"].index("--resume") + 1], "s-1")

    def test_a_brain_that_dies_during_a_goal_fails_it_with_its_last_words(self):
        self.assertEqual(self.resumed.outcome, "done", self.resumed.error)
        self.assertEqual(self.crashed.outcome, "failed")
        self.assertIn("exited with status 3: boom: the brain crashed", self.crashed.error)
        self.assertFalse(self.alive_after_crash)


class Resident(_ResidentBench, unittest.TestCase):
    """goals that need a brain of their own: a refused session, a stop"""

    def setUp(self):
        self.bench(self, self.addCleanup)

    def goal(self, sid="", stop_when_started=False):
        return self.play(self, sid, stop_when_started)

    def test_a_session_the_cli_refuses_to_resume_is_not_given_back(self):
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_MODE"] = "badresume"
        res, _ = self.goal("gone-1")
        self.assertEqual(res.outcome, "failed")
        self.assertIn("No conversation found", res.error, "the words that make the service clear the session")
        self.assertEqual(res.session_id, "", "never saved again: every next goal would fail on it")

    def test_done_ends_the_turn_at_once_and_what_follows_it_is_dropped(self):
        with open(os.environ["SWARMBOX_TEST_FAKE_CLAUDE_SCRIPT"], "w") as f:
            json.dump([{"tool": "done", "args": {"summary": "ok"}}, {"text": "To sum up: all is ok"}, {"sleep": 30}], f)
        with mock.patch.object(brain, "GRACE_AFTER_DONE", PRODUCT_GRACE):
            res, gdir = self.goal()
            ended = time.time()
        evs = events.read(os.path.join(gdir, "events.jsonl"))
        done_t = next(e["t"] for e in evs if e["type"] == "done")
        self.assertEqual((res.outcome, res.summary), ("done", "ok"))
        self.assertLess(ended - done_t, 1.0, "no wait for the brain to end by itself: interrupted right after done")
        self.assertFalse([e for e in evs if e["type"] in ("text", "text.delta")], "the text after done never reaches the page")
        self.assertEqual(res.after_done, len("To sum up: all is ok "), "it is counted for diagnosis")

    def test_stop_interrupts_the_turn_and_a_brain_that_ignores_it_is_killed(self):
        with open(os.environ["SWARMBOX_TEST_FAKE_CLAUDE_SCRIPT"], "w") as f:
            json.dump([{"sleep": 30}], f)
        t0 = time.time()
        with mock.patch.object(brain, "INTERRUPT_WAIT", 3.0):         # the product's wait: a loaded machine still answers within it
            res, _ = self.goal(stop_when_started=True)
        self.assertEqual(res.outcome, "stopped")
        self.assertLess(time.time() - t0, 5)
        self.assertTrue(self.rt.alive(), "the interrupt ended the turn, the process stays")
        self.rt.close()
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_MODE"] = "slow-interrupt"
        with mock.patch.object(brain, "INTERRUPT_WAIT", 0.1):         # the answer comes after 10 s: killed whatever the wait, so a short one
            res, _ = self.goal(stop_when_started=True)
        self.assertEqual(res.outcome, "stopped")
        self.assertFalse(self.rt.alive(), "no end of the turn within INTERRUPT_WAIT: killed")


class SessionAndStopNote(unittest.TestCase):
    def setUp(self):
        self.e = ss.Env()
        self.addCleanup(self.e.cleanup)
        self.pth = self.e.paths.make()

    def test_a_session_saved_before_the_brain_home_is_not_resumed(self):
        ipc.write_json(os.path.join(self.pth.state, "conversation.json"), {"since": 1, "session_id": "old-one"})
        self.assertEqual(history.session_id(self.pth), "", "an id of the user's own configuration folder: not found in the brain home")
        history.save_session_id(self.pth, "new-one")
        self.assertEqual(history.session_id(self.pth), "new-one")
        history.save_stop_note(self.pth, "- `run` in t1: ls (ran)")
        self.assertEqual(history.stop_note(self.pth), "- `run` in t1: ls (ran)")
        self.assertEqual(ipc.read_json(os.path.join(self.pth.state, "conversation.json"))["since"], 1)
        history.save_stop_note(self.pth, "")
        self.assertEqual(history.stop_note(self.pth), "")

    def test_the_note_names_the_calls_that_ran(self):
        note = history.describe_calls([{"tool": "say", "args": {"text": "x"}}, {"tool": "run", "args": {"tab": "t1", "command": "pytest -q"}},
                                       {"tool": "input", "args": {"text": "{Esc}"}, "is_error": True}])
        self.assertEqual(note, "- `run` in t1: pytest -q (ran)\n- `input`: {Esc} (error)")


class Options(unittest.TestCase):
    def test_the_agent_declares_how_its_brain_runs(self):
        o = brain.options("claude")
        self.assertEqual((o["format"], o["resume"], o["stop"], o["home_env"]), ("claude-stream-json", "--resume {session_id}", "INT", "CLAUDE_CONFIG_DIR"))
        self.assertIn("CLAUDE_CODE_OAUTH_TOKEN", o["secrets"])
        self.assertTrue(os.path.isfile(os.path.join(o["agent_dir"], "brain-settings.json")))
        self.assertTrue(o["login"].search("Not logged in"))
        x = brain.options("some-program --mcp {mcp_config}")
        self.assertEqual((x["format"], x["resume"], x["stop"], x["home_env"], x["secrets"]), ("text", "", "TERM", "", []))
        self.assertEqual(brain.options("some-program --output-format stream-json {mcp_config}")["format"], "claude-stream-json")

    def test_the_environment_is_built_not_inherited(self):
        home = {"root": "/b", "config": "/b/config", "tmp": "/b/tmp", "work": "/b/work"}
        env = brain.environment({"FOO": "1"}, {"secrets": ["MY_TOKEN"], "home_env": "CFG"}, home,
                                base={"PATH": "/bin", "MY_TOKEN": "t", "AWS_SECRET": "no", "LANG": "pt_BR.UTF-8", "HOME": "/home/u"})
        self.assertEqual(env, {"PATH": "/bin", "LANG": "pt_BR.UTF-8", "MY_TOKEN": "t", "HOME": "/b", "TMPDIR": "/b/tmp", "CFG": "/b/config", "FOO": "1"})


if __name__ == "__main__":
    unittest.main()
