"""swarmbox-power (docs/power.md): what keeps the box awake, the grace period, the next wake, the handshake, and that the host's
answers are exactly the power-v1 contract (contracts/power-v1) with no content in them. The tabs, terminals and CPU are fakes in a
temporary folder; nothing reads the live box."""
import importlib.machinery
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import contract  # noqa: E402
from helpers import ROOT  # noqa: E402

SCRIPT = os.path.join(ROOT, "container", "scripts", "swarmbox-power.py")
_loader = importlib.machinery.SourceFileLoader("swarmbox_power", SCRIPT)
_spec = importlib.util.spec_from_loader("swarmbox_power", _loader)
power = importlib.util.module_from_spec(_spec)
_loader.exec_module(power)

NOW = 1_796_800_000.0          # 2026-12-09, a whole minute plus 20 s
FAKE_TABS = """import json, os, sys
p = os.environ["FAKE_TABS"]
if not os.path.exists(p):
    sys.exit(4)
sys.stdout.write(open(p).read())
"""


class PowerCase(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-power-")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.pts = os.path.join(self.tmp, "pts")
        os.makedirs(self.pts)
        fake = os.path.join(self.tmp, "fake_tabs.py")
        with open(fake, "w") as f:
            f.write(FAKE_TABS)
        self.proc = os.path.join(self.tmp, "proc")
        self.env = {
            "PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": self.tmp,
            "SB_RUN_DIR": os.path.join(self.tmp, "run"), "SB_STATE_DIR": os.path.join(self.tmp, "state"),
            "SWARMBOX_POWER_TABS_CMD": "%s %s" % (sys.executable, fake), "FAKE_TABS": os.path.join(self.tmp, "tabs.json"),
            "SWARMBOX_POWER_PTS_DIR": self.pts, "SWARMBOX_POWER_PROC_DIR": self.proc, "SWARMBOX_POWER_TEST_SLEPT_S": "0",
        }
        self.tabs([])
        self.cpu_used(0)
        self.slept = []

    # the fakes
    def tabs(self, rows):
        with open(self.env["FAKE_TABS"], "w") as f:
            json.dump(rows, f)

    def cpu_used(self, usec, collected=0):
        """The box's processes: init, which collected `collected` µs of its ended children, and one that used `usec`."""
        hz = os.sysconf("SC_CLK_TCK")
        for pid, (name, own, kids) in {"1": ("init", 0, collected), "42": ("make (a build)", usec, 0)}.items():
            os.makedirs(os.path.join(self.proc, pid), exist_ok=True)
            with open(os.path.join(self.proc, pid, "stat"), "w") as f:
                f.write("%s (%s) S 0 1 1 0 -1 0 0 0 0 0 %d 0 %d 0 20 0 1 0 777\n" % (pid, name, own * hz // 1_000_000, kids * hz // 1_000_000))

    def typed(self):
        """Someone typed into a terminal made a moment before (its change time is the real clock's): the time of the input."""
        p = os.path.join(self.pts, "0")
        open(p, "a").close()
        at = os.stat(p).st_ctime + 10
        os.utime(p, (at, at))
        return os.stat(p).st_atime

    def run_file(self, name, obj):
        d = os.path.join(self.env["SB_RUN_DIR"], "power")
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, name), "w") as f:
            json.dump(obj, f)

    def automations(self, items):
        d = os.path.join(self.env["SB_STATE_DIR"], "sysop")
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, "automations.json"), "w") as f:
            json.dump({"seq": len(items), "items": items}, f)

    def sleep(self, s):
        self.slept.append(s)

    # the calls
    def state(self, now=NOW):
        ev, answer = power.call_state(self.env, now, self.sleep)
        self.assertEqual(contract.errors("state", answer, "power-v1"), [])
        return ev, answer

    def quiet_then(self, now=NOW):
        """The box quiet since `now` and asked again after the grace: the answer then."""
        self.state(now)
        return self.state(now + 121)


class Grace(PowerCase):
    def test_a_quiet_box_may_sleep_only_after_the_grace(self):
        ev, first = self.state()
        self.assertFalse(first["suspendable"])
        self.assertEqual(first["recheck_after_s"], 60)
        _, mid = self.state(NOW + 100)
        self.assertFalse(mid["suspendable"])
        self.assertEqual(mid["recheck_after_s"], 20)
        _, after = self.state(NOW + 120)
        self.assertTrue(after["suspendable"])

    def test_a_blocker_starts_the_grace_over(self):
        t = self.typed()
        self.state(t - 300)
        self.assertFalse(self.state(t + 10)[1]["suspendable"])
        self.state(t + 600)
        self.assertFalse(self.state(t + 600 + 119)[1]["suspendable"])
        self.assertTrue(self.state(t + 600 + 120)[1]["suspendable"])

    def test_the_grace_can_be_set(self):
        self.env["SWARMBOX_POWER_GRACE_S"] = "10"
        self.state()
        self.assertTrue(self.state(NOW + 10)[1]["suspendable"])


class Agents(PowerCase):
    def test_a_working_agent_keeps_it_awake(self):
        self.tabs([{"tab": "t3", "agent": "claude", "status": {"state": "working", "app": "claude"}}])
        ev, answer = self.quiet_then()
        self.assertFalse(answer["suspendable"])
        self.assertEqual(list(ev["blockers"]), ["agent"])

    def test_an_agent_that_waits_for_the_user_does_not(self):
        self.tabs([{"tab": "t3", "agent": "claude", "status": {"state": "idle", "app": "claude"}},
                   {"tab": "t4", "agent": "claude", "status": {"state": "done", "app": "claude"}}])
        self.assertTrue(self.quiet_then()[1]["suspendable"])

    def test_one_that_awaits_its_background_tasks_is_a_wait_not_a_working_agent(self):
        self.tabs([{"tab": "t4", "agent": "claude", "status": {"state": "working", "app": "claude", "msg": "1 shell, 1 monitor still running"}}])
        ev, answer = self.quiet_then()
        self.assertFalse(answer["suspendable"])
        self.assertEqual(list(ev["blockers"]), ["wait"])

    def test_a_possibly_stuck_agent_does_not(self):
        self.tabs([{"tab": "t3", "agent": "claude", "status": {"state": "working", "app": "claude"}, "stuck": {"silent_s": 900}}])
        self.assertTrue(self.quiet_then()[1]["suspendable"])

    def test_tabs_that_cannot_be_read_keep_it_awake(self):
        os.unlink(self.env["FAKE_TABS"])
        ev, answer = self.quiet_then()
        self.assertFalse(answer["suspendable"])
        self.assertIn("agent", ev["blockers"])


class Humans(PowerCase):
    def test_terminal_input_keeps_it_awake_for_a_while(self):
        t = self.typed()
        self.assertIn("human", self.state(t + 599)[0]["blockers"])
        self.assertNotIn("human", self.state(t + 601)[0]["blockers"])

    def test_a_terminal_read_as_it_starts_is_not_a_person(self):
        open(os.path.join(self.pts, "0"), "a").close()
        self.assertNotIn("human", self.state(os.stat(os.path.join(self.pts, "0")).st_ctime + 10)[0]["blockers"])

    def test_a_foreground_client_keeps_it_awake_while_active(self):
        self.run_file("presence.json", {"until": NOW + 30, "active_at": NOW - 1799})
        self.assertIn("human", self.state()[0]["blockers"])
        self.run_file("presence.json", {"until": NOW + 30, "active_at": NOW - 1801})
        self.assertNotIn("human", self.state()[0]["blockers"])

    def test_a_presence_the_gateway_stopped_renewing_does_not(self):
        self.run_file("presence.json", {"until": NOW - 1, "active_at": NOW - 5})
        self.assertNotIn("human", self.state()[0]["blockers"])

    def test_a_visited_preview_keeps_it_awake(self):
        self.run_file("traffic.json", {"at": NOW - 10})
        self.assertIn("human", self.state()[0]["blockers"])
        self.run_file("traffic.json", {"at": NOW - 601})
        self.assertNotIn("human", self.state()[0]["blockers"])


class Jobs(PowerCase):
    def test_a_busy_cpu_keeps_it_awake(self):
        self.state()
        self.cpu_used(60 * 1_000_000)                       # one core for the minute between the two answers
        ev, _ = self.state(NOW + 60)
        self.assertIn("job", ev["blockers"])
        self.cpu_used(61 * 1_000_000)                       # then almost nothing
        self.assertNotIn("job", self.state(NOW + 120)[0]["blockers"])

    def test_a_process_that_ended_still_counts_in_the_one_that_collected_it(self):
        self.cpu_used(10 * 1_000_000)
        self.state()
        self.cpu_used(0, collected=70 * 1_000_000)          # the build ended; init collected its 60 more seconds
        self.assertIn("job", self.state(NOW + 60)[0]["blockers"])

    def test_without_a_recent_mark_it_measures_for_a_second(self):
        self.state()
        self.assertEqual(self.slept, [1.0])
        self.state(NOW + 30)
        self.assertEqual(self.slept, [1.0])
        self.state(NOW + 30 + 901)
        self.assertEqual(self.slept, [1.0, 1.0])


class Holds(PowerCase):
    def test_a_hold_keeps_it_awake_until_it_ends(self):
        h = power.make_hold(self.env, "10m", "training a model", now=NOW)
        self.assertIn("hold", self.state()[0]["blockers"])
        self.assertNotIn("hold", self.state(NOW + 601)[0]["blockers"])
        self.assertFalse(os.path.exists(os.path.join(self.env["SB_RUN_DIR"], "power", "holds", h["id"] + ".json")))

    def test_release_ends_a_hold(self):
        h = power.make_hold(self.env, "1h", "", now=NOW)
        self.assertEqual(power.release(self.env, h["id"]), [h["id"]])
        self.assertNotIn("hold", self.state()[0]["blockers"])

    def test_a_duration_is_checked(self):
        self.assertEqual(power.parse_duration("90s"), 90)
        self.assertEqual(power.parse_duration("2h"), 7200)
        for bad in ("", "2w", "0m", "8d", "-1h"):
            with self.assertRaises(power.PowerError):
                power.parse_duration(bad)


class Wake(PowerCase):
    def test_the_earliest_active_schedule_rounded_down_to_the_minute(self):
        self.automations([
            {"id": "a1", "kind": "schedule", "state": "active", "next": NOW + 7200 + 45},
            {"id": "a2", "kind": "schedule", "state": "active", "next": NOW + 3600 + 30},
            {"id": "a3", "kind": "schedule", "state": "paused", "next": NOW + 60},
            {"id": "a4", "kind": "trigger", "state": "active"},
            {"id": "a5", "kind": "schedule", "state": "active", "next": NOW - 5},
        ])
        _, answer = self.state()
        self.assertEqual(answer["next_wake_at"], power.stamp((NOW + 3600 + 30) // 60 * 60))
        self.assertTrue(answer["next_wake_at"].endswith(":00Z"))

    def test_nothing_scheduled_is_null(self):
        self.assertIsNone(self.state()[1]["next_wake_at"])


class WhatTheHostLearns(PowerCase):
    def busy(self):
        self.tabs([{"tab": "t3", "agent": "claude", "status": {"state": "working", "app": "claude"},
                    "title": "fix the billing bug", "dir": "/home/agent/swarmbox/acme"}])
        t = self.typed()
        power.make_hold(self.env, "1h", "secret project", now=t)
        return t + 5

    def test_without_explain_only_the_contract_s_minimum(self):
        _, answer = self.state(self.busy())
        self.assertEqual(sorted(answer), ["next_wake_at", "now", "power_version", "recheck_after_s", "suspendable", "wake_tolerance_s"])

    def test_with_explain_the_kinds_and_nothing_else(self):
        self.env["SWARMBOX_POWER_EXPLAIN"] = "1"
        _, answer = self.state(self.busy())
        self.assertEqual(answer["blockers"], ["agent", "human", "hold"])
        wire = json.dumps(answer)
        for secret in ("t3", "claude", "billing", "acme", "secret", "/home"):
            self.assertNotIn(secret, wire)


class Handshake(PowerCase):
    def mark(self):
        return os.path.join(self.env["SB_RUN_DIR"], "power", "suspending.json")

    def test_prepare_vetoes_a_box_that_may_not_sleep(self):
        synced = []
        _, answer = power.call_prepare(self.env, NOW, self.sleep, sync=lambda: synced.append(1))
        self.assertEqual(contract.errors("prepare", answer, "power-v1"), [])
        self.assertEqual((answer["verdict"], answer["retry_after_s"]), ("veto", 60))
        self.assertEqual(synced, [])
        self.assertFalse(os.path.exists(self.mark()))

    def test_prepare_goes_writes_the_disks_out_and_marks_the_box(self):
        self.state()
        synced = []
        _, answer = power.call_prepare(self.env, NOW + 120, self.sleep, sync=lambda: synced.append(1))
        self.assertEqual(contract.errors("prepare", answer, "power-v1"), [])
        self.assertEqual((answer["verdict"], answer["retry_after_s"]), ("go", None))
        self.assertEqual(synced, [1])
        self.assertTrue(os.path.exists(self.mark()))

    def test_abort_takes_the_mark_away(self):
        self.state()
        power.call_prepare(self.env, NOW + 120, self.sleep, sync=lambda: None)
        self.assertEqual(contract.errors("ack", power.call_abort(self.env), "power-v1"), [])
        self.assertFalse(os.path.exists(self.mark()))

    def test_resumed_starts_the_grace_over(self):
        self.state()
        power.call_prepare(self.env, NOW + 120, self.sleep, sync=lambda: None)
        self.assertEqual(contract.errors("ack", power.call_resumed(self.env), "power-v1"), [])
        self.assertFalse(os.path.exists(self.mark()))
        self.assertFalse(self.state(NOW + 5000)[1]["suspendable"])
        self.assertTrue(self.state(NOW + 5120)[1]["suspendable"])

    def test_the_box_notices_a_sleep_by_itself(self):
        self.state()
        power.call_prepare(self.env, NOW + 120, self.sleep, sync=lambda: None)
        self.env["SWARMBOX_POWER_TEST_SLEPT_S"] = "10800"            # three hours suspended, and the host never said resumed
        ev, answer = self.state(NOW + 10920)
        self.assertFalse(answer["suspendable"], "a box that just woke must start its grace over")
        self.assertFalse(os.path.exists(self.mark()))
        self.assertEqual(ev["woke"]["slept_s"], 10800)
        self.assertTrue(self.state(NOW + 10920 + 120)[1]["suspendable"])

    def test_clock_noise_is_not_a_sleep(self):
        self.state()
        self.env["SWARMBOX_POWER_TEST_SLEPT_S"] = "1"
        self.assertTrue(self.state(NOW + 120)[1]["suspendable"])


class Modes(PowerCase):
    def quiet_for(self, secs, mode):
        power.call_state(self.env, NOW, self.sleep, mode)
        return power.call_state(self.env, NOW + secs, self.sleep, mode)[1]["suspendable"]

    def test_aggressive_sleeps_sooner_and_conservative_later(self):
        self.assertTrue(self.quiet_for(60, "aggressive"))
        self.setUp()
        self.assertFalse(self.quiet_for(120 + 479, "conservative"))
        self.assertTrue(power.call_state(self.env, NOW + 600, self.sleep, "conservative")[1]["suspendable"])

    def test_the_mode_sets_how_long_input_counts(self):
        t = self.typed()
        self.assertNotIn("human", power.call_state(self.env, t + 301, self.sleep, "aggressive")[0]["blockers"])
        self.assertIn("human", power.call_state(self.env, t + 301, self.sleep, "balanced")[0]["blockers"])

    def test_the_box_s_own_setting_wins_over_the_mode(self):
        self.env["SWARMBOX_POWER_GRACE_S"] = "300"
        self.assertFalse(self.quiet_for(60, "aggressive"))

    def test_the_mode_never_frees_a_working_agent(self):
        self.tabs([{"tab": "t3", "agent": "claude", "status": {"state": "working", "app": "claude"}}])
        self.assertFalse(self.quiet_for(3600, "aggressive"))


class Wakes(PowerCase):
    def setUp(self):
        super().setUp()
        self.env["HC_TERMINAL_ID"] = "t7"

    def test_a_wake_is_for_the_caller_s_own_tab(self):
        w = power.make_wake(self.env, "check the CI", within="20m", now=NOW)
        self.assertEqual((w["tab"], w["text"], w["at"]), ("t7", "check the CI", NOW + 1200))
        del self.env["HC_TERMINAL_ID"]
        with self.assertRaises(power.PowerError):
            power.make_wake(self.env, "check the CI", within="20m", now=NOW)
        self.assertEqual(power.make_wake(self.env, "x", within="1m", tab="t9", now=NOW)["tab"], "t9")

    def test_the_host_learns_the_minute_and_nothing_else(self):
        self.env["SWARMBOX_POWER_EXPLAIN"] = "1"
        w = power.make_wake(self.env, "check the CI of PR 42 for acme", within="20m", now=NOW)
        _, answer = self.state()
        self.assertEqual(answer["next_wake_at"], power.stamp((NOW + 1200) // 60 * 60))
        self.assertEqual(answer["blockers"], [])
        wire = json.dumps(answer)
        for secret in ("CI", "acme", "t7", w["id"]):
            self.assertNotIn(secret, wire)

    def test_a_wake_about_to_be_delivered_keeps_the_box_awake(self):
        power.make_wake(self.env, "go on", within="90s", now=NOW)
        self.assertIn("hold", self.state()[0]["blockers"])
        self.assertIn("hold", self.state(NOW + 200)[0]["blockers"])         # due and not delivered yet
        self.assertNotIn("hold", self.state(NOW + 90 + 3601)[0]["blockers"])  # past the hour: dropped
        self.assertEqual(power.wakes(self.env, NOW + 90 + 3601), [])

    def test_release_cancels_a_wake(self):
        w = power.make_wake(self.env, "go on", within="1h", now=NOW)
        self.assertEqual(power.release(self.env, w["id"]), [w["id"]])
        self.assertIsNone(self.state()[1]["next_wake_at"])

    def test_times_are_checked(self):
        self.assertEqual(power.parse_at("2026-12-10T12:00:00Z", NOW), 1796904000)
        at = power.parse_at("09:30", NOW)
        self.assertTrue(NOW < at <= NOW + 86400)
        for bad in (dict(within="31d"), dict(at="2020-01-01T00:00:00Z"), dict(at="soon"), dict(), dict(within="1m", at="09:30")):
            with self.assertRaises(power.PowerError, msg=bad):
                power.make_wake(self.env, "x", now=NOW, **bad)
        with self.assertRaises(power.PowerError):
            power.make_wake(self.env, "   ", within="1m", now=NOW)


class CommandLine(PowerCase):
    def run_cli(self, *args, env=None):
        return subprocess.run([sys.executable, SCRIPT] + list(args), env=env or self.env, capture_output=True, text=True,
                              stdin=subprocess.DEVNULL, timeout=30)

    def test_every_json_answer_is_the_contract_s_and_is_logged(self):
        r = self.run_cli("state", "--json")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(contract.errors("state", json.loads(r.stdout), "power-v1"), [])
        r = self.run_cli("resumed", "--json")
        self.assertEqual(contract.errors("ack", json.loads(r.stdout), "power-v1"), [])
        log = self.run_cli("log").stdout.splitlines()
        self.assertEqual([json.loads(line)["call"] for line in log], ["state", "resumed"])

    def test_a_failure_is_a_contract_error_that_names_nothing(self):
        env = dict(self.env, SB_RUN_DIR=os.path.join(self.env["FAKE_TABS"], "not-a-folder"))
        r = self.run_cli("state", "--json", env=env)
        self.assertEqual(r.returncode, 1)
        answer = json.loads(r.stdout)
        self.assertEqual(contract.errors("error", answer, "power-v1"), [])
        self.assertEqual(answer["err"], "internal")
        self.assertNotIn(self.tmp, r.stdout)

    def test_the_mode_is_checked_and_only_for_state_and_prepare(self):
        r = self.run_cli("state", "--json", "--mode", "aggressive")
        self.assertEqual(contract.errors("state", json.loads(r.stdout), "power-v1"), [])
        for args in (("state", "--json", "--mode", "turbo"), ("hold", "1h", "--mode", "aggressive", "--json")):
            r = self.run_cli(*args)
            self.assertEqual((r.returncode, json.loads(r.stdout)["err"]), (2, "usage"), args)

    def test_a_wake_from_the_command_line(self):
        r = self.run_cli("wake", "--in", "20m", "check", "the", "CI", "--json", env=dict(self.env, HC_TERMINAL_ID="t7"))
        self.assertEqual(r.returncode, 0, r.stderr)
        w = json.loads(r.stdout)
        self.assertEqual((w["tab"], w["text"]), ("t7", "check the CI"))
        self.assertIn(w["id"], self.run_cli("wakes").stdout)

    def test_a_person_sees_the_reasons(self):
        self.tabs([{"tab": "t3", "agent": "claude", "status": {"state": "working", "app": "claude"}}])
        r = self.run_cli("hold", "30m", "a", "long", "test")
        self.assertEqual(r.returncode, 0, r.stderr)
        out = self.run_cli().stdout
        self.assertIn("claude works in tab t3", out)
        self.assertIn("a long test", out)


if __name__ == "__main__":
    unittest.main()
