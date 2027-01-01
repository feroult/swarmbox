"""The command of the box, `swarmbox GROUP ACTION` (container/cli): what all groups share, and the group `power` against the real core with no agent. An agent
that gets its message, and Claude Code's own hooks, are in tests/e2e/power.sh."""
import http.server
import importlib.util
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import contract  # noqa: E402
from api_support import launcher  # noqa: E402
from helpers import ROOT  # noqa: E402
from waiting import wait_until  # noqa: E402

from command_support import OneBox, Quick, cli  # noqa: E402
from swarmbox_cli import bot, common, power  # noqa: E402
import swarmbox_core  # noqa: E402


class T3Connect(unittest.TestCase):
    """`swarmbox t3 connect` waits for the person: what it says as the sign-in goes on, with a core that answers each time the next state."""

    def connect(self, *states, argv=()):
        spec = importlib.util.spec_from_file_location("t3_command", os.path.join(ROOT, "container", "addons", "t3", "cli", "t3.py"))
        t3 = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(t3)
        off = {"addon": "t3", "state": "off", "sign_in": None, "account": None, "message": None}
        coming = iter([{**off, **s} for s in states])
        parser = common.Parser()
        t3.add(parser)
        args = parser.parse_args(["connect", *argv])
        args.out, args.env, err = io.StringIO(), {}, io.StringIO()
        with mock.patch.object(t3, "act", lambda *a, **k: next(coming)), mock.patch.object(t3, "read", lambda *a, **k: next(coming)), \
                mock.patch.object(t3.time, "sleep"), mock.patch.object(sys, "stderr", err):
            try:
                args.run(args)
            except common.Failure as e:
                return e.message, err.getvalue()
        return args.out.getvalue(), err.getvalue()

    def test_it_gives_the_code_once_and_ends_with_the_account_or_with_why_not(self):
        asking = {"state": "signing_in", "sign_in": {"url": "https://accounts.example.com/device", "code": "ABCD-EFGH", "expires_at": "2026-12-30T15:10:00Z"}}
        out, err = self.connect({"state": "preparing"}, asking, asking, {"state": "starting"}, {"state": "on", "account": "person@example.com"})
        self.assertEqual([err.count("ABCD-EFGH"), out], [1, "T3 Connect is on: the T3 app of your account reaches this box (person@example.com)\n"])
        self.assertEqual(self.connect(asking, {"message": "the code expired"})[0], "T3 Connect stays off: the code expired")
        self.assertEqual(self.connect({}, argv=["--off"]), ("T3 Connect is off\n", ""))
        self.assertIn("ABCD-EFGH", self.connect(asking, argv=["--status"])[0])


class Shared(unittest.TestCase):
    def test_help_is_an_answer_and_a_wrong_line_says_where_to_look(self):
        for argv in ((), ("help",), ("--help",), ("power", "help"), ("power", "--help"), ("power", "wake", "-h")):
            with self.subTest(argv=argv):
                rc, out, err = cli(*argv)
                self.assertEqual([rc, err, "usage" in out], [0, "", True])
        for argv, where in ((("nope",), "swarmbox"), (("power", "nope"), "swarmbox power"), (("power", "hold"), "swarmbox power hold"), (("power", "--bogus"), "swarmbox power")):
            with self.subTest(argv=argv):
                rc, out, err = cli(*argv)
                self.assertEqual([rc, out, "try: %s --help\n" % where in err], [2, "", True])

    def test_a_failure_is_one_shape_in_json_and_its_exit_code_says_its_kind(self):
        rc, out, err = cli("power", "hold", "x", "--json")
        self.assertEqual([rc, json.loads(out)["error"]["code"], err], [2, "usage", ""])
        rc, out, _ = cli("power", "--json", env={"SB_RUN_DIR": "/nowhere"})
        self.assertEqual([rc, json.loads(out)["error"]["code"]], [4, "unavailable"])
        self.assertEqual([common.Failure(c, "").exit for c in ("not_found", "unavailable", "outcome_unknown")], [1, 4, 5])

    def test_the_program_finds_its_groups_where_it_runs(self):
        r = subprocess.run([sys.executable, "-S", os.path.join(ROOT, "container", "cli", "swarmbox.py"), "help"], capture_output=True, text=True, timeout=20)
        self.assertEqual([r.returncode, "  power " in r.stdout], [0, True], r.stderr)

    def test_a_program_of_the_box_finds_the_others_which_no_terminal_does(self):
        """`swarmbox doctor` in a terminal warned of what was well: it could not find who tells it"""
        with tempfile.TemporaryDirectory() as d:
            for name, text in (("swarmbox-doctor", "exec swarmbox-other"), ("swarmbox-other", "echo found")):
                with open(os.path.join(d, name), "w") as f:
                    f.write("#!/bin/sh\n%s\n" % text)
                os.chmod(f.name, 0o755)
            r = subprocess.run([sys.executable, "-S", os.path.join(ROOT, "container", "cli", "swarmbox.py"), "doctor"], capture_output=True, text=True, timeout=20,
                               env={"PATH": "/usr/bin:/bin", "HOME": d, "SWARMBOX_BIN_DIR": d})
        self.assertEqual([r.returncode, r.stdout], [0, "found\n"], r.stderr)

    def test_times(self):
        self.assertEqual([common.seconds(t) for t in ("90", "90s", "30M", "2h", "1d")], [90, 90, 1800, 7200, 86400])
        for bad in ("", "0", "x", "1w", "-3m"):
            self.assertRaises(common.argparse.ArgumentTypeError, common.seconds, bad)
        self.assertEqual(common.moment("2026-12-10T12:00:00-03:00"), "2026-12-10T15:00:00.000Z")
        self.assertTrue(0 < common.epoch(common.moment("09:30")) - common.time.time() <= 86400)
        for bad in ("25:00", "tomorrow", "2026-13-01T00:00"):
            self.assertRaises(common.argparse.ArgumentTypeError, common.moment, bad)


class Scripted(unittest.TestCase):
    """The answers a real core gives at a bad time, or that no test can wait for: here each is a line."""
    S = {"id": "s1", "title": "one", "view": "chat", "state": "working", "waits_for": None, "agent": "demo"}

    def run_with(self, answers, *argv):
        """`answers`: {(method, the beginning of the path): the answers in order, the last one for ever}. Gives rc, out, err and what was asked."""
        asked = []

        def call(core, method, where, body=None, timeout=None):
            asked.append((method, where, body))
            self.assertLess(len(asked), 500, "it asks for ever")
            time.sleep(0.001)
            said = max((k for k in answers if k[0] == method and where.startswith(k[1])), key=lambda k: len(k[1]))
            o = answers[said].pop(0) if len(answers[said]) > 1 else answers[said][0]
            if isinstance(o, Exception):
                raise o
            return o
        with mock.patch.object(swarmbox_core.Core, "call", call), mock.patch.object(swarmbox_core.Core, "sessions", lambda core: [self.S]), \
                mock.patch.object(common, "time", Quick()), mock.patch.object(bot, "time", Quick()):
            rc, out, err = cli(*argv, "--json")
        return rc, json.loads(out) if out else None, err, asked

    def test_a_wait_that_is_too_long_ends_and_says_so(self):
        events = {"events": [], "cursor": "c", "reset": False}
        rc, out, _, asked = self.run_with({("GET", "/sessions"): [{"cursor": "c"}], ("GET", "/sessions/s1"): [self.S], ("GET", "/events"): [events]}, "session", "wait", "s1", "--max", "0.02")
        self.assertEqual((rc, out["error"]["code"], out["error"]["message"]), (5, "timeout", "one is still working"))
        self.assertIn("wait_s=1", asked[-1][1], "the core is not asked to hold it longer than what is left")

    def test_a_change_of_nothing_is_a_wrong_line_and_nothing_is_asked(self):
        rc, out, _, asked = self.run_with({}, "session", "set", "s1")
        self.assertEqual((rc, out["error"]["code"], asked), (2, "usage", []))

    def test_an_answer_is_chosen_by_its_number_its_id_or_its_words_and_a_wrong_one_lists_them(self):
        options = [{"id": "yes", "label": "Allow"}, {"id": "no", "label": "Deny"}]
        conv = {"asks": [{"id": "a1", "questions": [], "options": options}]}
        for word, option in (("2", "no"), ("YES", "yes"), ("deny", "no")):
            _, _, _, asked = self.run_with({("GET", "/sessions/s1/conv"): [conv], ("POST", "/sessions/s1/answers"): [{"session": self.S}]}, "session", "answer", "s1", word)
            self.assertEqual((asked[-1][0], asked[-1][2]["option"]), ("POST", option), word)
        rc, out, _, _ = self.run_with({("GET", "/sessions/s1/conv"): [conv]}, "session", "answer", "s1", "3")
        self.assertEqual((rc, out["error"]["message"]), (2, "one of: 1 Allow, 2 Deny"))

    def test_a_turn_of_a_bot_that_failed_is_a_failure_in_its_words(self):
        turn = {"id": "u1", "state": "failed", "problem": {"code": "quota", "message": "no quota left"}, "reply": None}
        view = {"threads": [{"id": "t1", "name": "main", "asks": []}], "turns": [turn], "cursor": "c"}
        rc, out, _, _ = self.run_with({("GET", "/bots/b"): [view], ("POST", "/bots/b/threads/t1/messages"): [{"turn_id": "u1", "cursor": "c"}]}, "bot", "ask", "--bot", "b", "--wait", "hello")
        self.assertEqual((rc, out["error"]["code"], out["error"]["message"]), (1, "quota", "no quota left"))

    def test_a_job_is_followed_over_a_core_that_starts_again_and_not_over_a_refusal(self):
        away, refused = swarmbox_core.CoreError("unavailable", "away"), swarmbox_core.CoreError("not_found", "no such job")
        job = {"id": "j1", "state": "running", "progress": None, "message": None, "problem": None}
        begun = {("POST", "/storage/actions"): [{"job": job, "result": None}]}
        rc, out, err, _ = self.run_with({**begun, ("GET", "/jobs/j1"): [away, away, dict(job, progress="half"), dict(job, state="done", message="freed")]}, "storage", "clean", "caches")
        self.assertEqual((rc, out["message"], err), (0, "freed", "half\n"))
        rc, out, _, asked = self.run_with({**begun, ("GET", "/jobs/j1"): [refused]}, "storage", "clean", "caches")
        self.assertEqual((rc, out["error"]["code"], len(asked)), (1, "not_found", 2))


class Hook(unittest.TestCase):
    def test_an_agent_s_event_goes_to_the_core_in_its_words(self):
        self.assertEqual(power.said({"session": "s1", "monitor": ("m1", 600.0), "wakeup": 1796800000.5}), {"own": "s1", "monitor": {"id": "m1", "lasts_ms": 600000}, "wakeup": 1796800000500})
        self.assertEqual(power.said({"session": "s1", "cron": ("c1", {"schedule": "*/5 * * * *", "recurring": True, "next": 2.0}), "monitors": []}),
                         {"own": "s1", "cron": {"schedule": "*/5 * * * *", "recurring": True, "next": 2000, "id": "c1"}, "monitors": []})
        self.assertEqual(power.said({"session": "s1", "end": True, "uncron": "c1", "monitor": ("m", None)}), {"own": "s1", "end": True, "uncron": "c1", "monitor": {"id": "m", "lasts_ms": None}})

    def test_it_is_told_for_the_session_of_the_hook_and_never_fails_the_agent(self):
        env = {"HC_TERMINAL_ID": "t7", "SB_RUN_DIR": "/nowhere", "HOME": "/nowhere"}
        event = json.dumps({"hook_event_name": "SessionEnd", "session_id": "s1"})
        with mock.patch.object(power, "act") as act:
            self.assertEqual(cli("power", "hook", "claude", env=env, stdin=event)[0], 0)
            self.assertEqual([act.call_args.args[1:], act.call_args.kwargs["end"]], [("power", "agent", "t7"), True])
            act.reset_mock()
            for e, given in ((dict(env, HC_TERMINAL_ID=""), event), (env, "{}"), (env, "not json")):
                self.assertEqual(cli("power", "hook", "claude", env=e, stdin=given)[0], 0)
            act.assert_not_called()
        rc, out, err = cli("power", "hook", "claude", env=env, stdin=event)     # no core
        self.assertEqual([rc, out, "does not answer" in err], [0, "", True])


class BoxWorld(unittest.TestCase):
    """The real core, of a box with no agent."""
    def setUp(self):
        d = tempfile.mkdtemp(prefix="swarmbox-test-command-")
        self.addCleanup(shutil.rmtree, d, True)
        bin_dir = os.path.join(d, "bin")
        os.mkdir(bin_dir)
        for name, does in (("swarmbox-tabs", 'echo \'{"at":1,"tabs":[]}\'; [ "$2" = --once ] || cat > /dev/null'), ("swarmbox-agents", "echo '{\"agents\":[]}'")):
            with open(os.path.join(bin_dir, name), "w") as f:
                f.write("#!/bin/sh\n%s\n" % does)
            os.chmod(f.name, 0o755)
        pts = os.path.join(d, "pts")
        os.mkdir(pts)
        self.env = {"PATH": bin_dir + ":" + os.environ["PATH"], "HOME": d, "SB_RUN_DIR": os.path.join(d, "run"), "SB_STATE_DIR": os.path.join(d, "state"), "SWARMBOX_TEST_RUN_DIR": os.path.join(d, "run"),
                    "SWARMBOX_TEST_LIB": os.path.join(ROOT, "container", "scripts"), "SWARMBOX_TEST_BLOCKS_DIR": os.path.join(ROOT, "container"),
                    "SWARMBOX_IMAGE_ADDONS_DIR": os.path.join(ROOT, "container", "addons"),  # not those of the box the tests run in
                    "SWARMBOX_POWER_PTS_DIR": pts, "SWARMBOX_POWER_PROC_DIR": pts, "SWARMBOX_POWER_GRACE_S": "0"}
        with open(os.path.join(d, "log"), "w") as log:
            p = subprocess.Popen(["bash", launcher(self, "core"), "run"], env=self.env, stdin=subprocess.DEVNULL, stdout=log, stderr=log)
        self.addCleanup(p.wait)
        self.addCleanup(p.terminate)
        self.assertTrue(wait_until(lambda: cli("power", env=self.env)[0] == 0, 10), "the core did not start")


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Box(OneBox, unittest.TestCase):
    """One core for all of them. Each looks for what it asked itself."""
    WORLD = BoxWorld

    def ok(self, *argv):
        rc, out, err = self.cli(*argv)
        self.assertEqual([rc, err], [0, ""], out)
        return json.loads(out) if "--json" in argv else out

    def test_sharing_a_port_gives_the_address_and_stopping_takes_it_back(self):
        server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), type("Quiet", (http.server.BaseHTTPRequestHandler,), {"log_message": lambda *_: None}))
        threading.Thread(target=server.serve_forever, daemon=True).start()
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        port = str(server.server_port)
        rc, out, err = self.cli("preview", "share", port, "--name", "Till")
        self.assertEqual([rc, out.split(), "remote setup" in err, "nobody listens" in err], [0, ["http://till.localhost:7681/", "http://%s.localhost:7681/" % port], True, False])
        self.assertEqual(self.ok("preview", "domain", "add", "example.com"), "example.com\n")
        self.assertEqual(self.ok("preview", "url", port), "https://till.example.com/\n")
        rc, out, err = self.cli("preview", "share", "9", "--json")
        self.assertEqual([rc, json.loads(out)["port"], "nobody listens on 127.0.0.1:9 yet" in err], [0, 9, True])
        self.assertEqual(contract.errors("group-state", {"group": "previews", "view": None, "state": self.ok("preview", "--json")}, "box-v1"), [])
        self.assertEqual([line.split()[:3] for line in self.ok("preview", "list").splitlines() if line.split()[0] in ("9", port)], sorted([["9", "down", "https://9.example.com/"], [port, "up", "till"]], key=lambda x: int(x[0])))
        self.assertEqual(self.ok("preview", "stop", "--down"), "no longer shared: 9\n")
        rc, out, err = self.cli("preview", "stop", port, "9")
        self.assertEqual([rc, out, "not shared: 9" in err], [1, "no longer shared: %s\n" % port, True])
        self.assertEqual([self.ok("preview", "stop", "--all", "--json"), self.ok("preview", "domain", "remove", "example.com").split(":")[0]], [[], "no public domain"])

    def test_t3_code_that_is_not_there_says_how_it_comes(self):
        self.assertIn("swarmbox addon install t3", self.ok("t3"))
        self.assertEqual(self.ok("t3", "status", "--json")["state"], "absent")
        for word in ("open", "pair", "restart", "connect"):
            self.no("page_not_installed", "t3", word)

    def test_a_refusal_is_the_core_s(self):
        for argv, code in ((("share", "7681"), "port_of_the_box"), (("share", "x"), "bad_port"), (("share", "3030", "--name", "www"), "bad_name"), (("url", "3030"), "not_shared"), (("domain", "add"), "bad_domain")):
            rc, out, _ = self.cli("preview", *argv, "--json")
            self.assertEqual([rc, json.loads(out)["error"]["code"]], [1, code])
        for argv in (("stop",), ("stop", "3030", "--all"), ("share",)):
            self.assertEqual(self.cli("preview", *argv)[0], 2, argv)

    def test_what_a_person_or_an_agent_asks(self):
        h = self.ok("power", "hold", "10m", "the", "demo", "--json")
        self.assertEqual(contract.errors("group-state", {"group": "power", "view": None, "state": self.ok("power", "--json")}, "box-v1"), [])
        w = self.ok("power", "wait", "--every", "1m", "the CI", "--json")
        said = self.ok("power")
        for part in ("stays awake", "hold", "the demo", "the CI", h["id"], w["id"]):
            self.assertIn(part, said)
        self.assertEqual(self.ok("power", "release", h["id"]), "released: %s\n" % h["id"])
        self.assertEqual(self.ok("power", "release", "--all", "--json"), [w["id"]])
        for argv, code in ((("release", "nothing"), "not_found"), (("wake", "--in", "5m", "--session", "t9", "go", "on"), "no_agent_here"), (("wait", "--pid", "999999999", "x"), "bad_request")):
            rc, out, _ = self.cli("power", *argv, "--json")
            self.assertEqual([rc, json.loads(out)["error"]["code"]], [1, code])
        self.assertEqual(self.cli("power", "wake", "--in", "5m", "x")[0], 2, "a wake is for a session")

    def test_the_machine_gets_its_contract_and_nothing_else(self):
        self.assertIn("asked nothing", self.ok("power", "log"))
        for argv, shape in ((("state", "--mode", "aggressive"), "state"), (("prepare", "--min-sleep", "20m"), "prepare"), (("abort",), "ack"), (("resumed",), "ack")):
            answer = self.ok("power", *argv, "--json")
            self.assertEqual(contract.errors(shape, answer, "power-v1"), [])
        self.assertEqual([a["call"] for a in self.ok("power", "log", "--json")], ["state", "prepare", "abort", "resumed"])
        rc, out, _ = self.cli("power", "state", "--min-sleep", "5s", "--json")
        self.assertEqual([rc, contract.errors("error", json.loads(out), "power-v1")], [1, []])
        for env, argv, err in ((self.env, ("--mode", "x"), "usage"), ({"SB_RUN_DIR": "/nowhere"}, (), "internal")):
            answer = json.loads(cli("power", "state", *argv, "--json", env=env)[1])
            self.assertEqual([contract.errors("error", answer, "power-v1"), answer["err"], "nowhere" in answer["msg"]], [[], err, False])


if __name__ == "__main__":
    unittest.main()
