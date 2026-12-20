"""swarmbox-power's waits (docs/power.md, "Waits: what an agent waits on"): what an agent waits on that a frozen VM would freeze. A wait keeps the box awake for as
long as the host's mode says, then wakes it now and then for the wait's poll, until it ends; an agent's scheduled prompt wakes it at its
time. The waits come from `swarmbox-power wait`, from the agents' hooks (`swarmbox-power hook claude`, fed the events Claude Code 2.1.341
gave, as measured) and from the tabs. Fakes in a temporary folder, the local time zone set to UTC; nothing reads the live box."""
import json
import os
import subprocess
import sys
import time
import unittest

os.environ["TZ"] = "UTC"
time.tzset()
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_power as tp  # noqa: E402

power, NOW, SCRIPT = tp.power, tp.NOW, tp.SCRIPT
MIN = NOW // 60 * 60                                # NOW is a whole minute plus 20 s
AWAITS = {"tab": "t4", "agent": "claude", "status": {"state": "working", "app": "claude-code", "msg": "1 shell still running"}}


class WaitCase(tp.PowerCase):
    def setUp(self):
        super().setUp()
        self.env["TZ"] = "UTC"
        self.tabs([{"tab": "t4"}, {"tab": "t7"}])

    def at(self, now, mode="balanced", min_sleep=None):
        ev, answer = power.call_state(self.env, now, self.sleep, mode, min_sleep)
        self.assertEqual(tp.contract.errors("state", answer, "power-v1"), [])
        return ev, answer

    def blocks(self, now, mode="balanced"):
        return "wait" in self.at(now, mode)[0]["blockers"]

    def wake_of(self, now, mode="balanced", min_sleep=None):
        w = self.at(now, mode, min_sleep)[1]["next_wake_at"]
        return None if w is None else power.stamp(w) if isinstance(w, float) else w

    def hook(self, payload, tab="t4", now=NOW):
        env = dict(self.env, HC_TERMINAL_ID=tab)
        return power.hook(env, "claude", dict({"session_id": "c0715c15-36c5"}, **payload), now)

    def agent_file(self, tab="t4"):
        return os.path.join(self.env["SB_RUN_DIR"], "power", "agents", "%s.c0715c15-36c5.json" % tab)


class InferredWaits(WaitCase):
    def test_balanced_stays_awake_30_minutes_then_wakes_every_15_and_stays_up_2(self):
        self.tabs([AWAITS])
        self.assertTrue(self.blocks(NOW))
        self.assertTrue(self.blocks(NOW + 1799))
        ev, answer = self.at(NOW + 1801)
        self.assertNotIn("wait", ev["blockers"])
        self.assertEqual(answer["next_wake_at"], power.stamp((NOW + 1800 + 900) // 60 * 60))
        self.assertTrue(self.blocks(NOW + 1800 + 900 + 60))
        self.assertFalse(self.blocks(NOW + 1800 + 900 + 121))

    def test_the_mode_sets_how_long_the_box_stays_awake_for_it(self):
        self.tabs([AWAITS])
        self.at(NOW, "conservative")
        self.assertTrue(self.blocks(NOW + 5 * 3600, "conservative"))
        self.assertFalse(self.blocks(NOW + 60, "aggressive"))
        self.assertEqual(self.wake_of(NOW + 60, "aggressive"), power.stamp((NOW + 900) // 60 * 60))

    def test_it_ends_after_six_hours_at_most(self):
        self.tabs([AWAITS])
        self.at(NOW)
        ev, answer = self.at(NOW + 6 * 3600 + 1)
        self.assertNotIn("wait", ev["blockers"])
        self.assertIsNone(answer["next_wake_at"])

    def test_it_ends_when_the_agent_stops_awaiting_and_starts_over_after(self):
        self.tabs([AWAITS])
        self.at(NOW)
        self.tabs([dict(AWAITS, status={"state": "done", "app": "claude-code"})])
        self.assertFalse(self.blocks(NOW + 60))
        self.tabs([AWAITS])
        self.assertTrue(self.blocks(NOW + 3 * 3600))

    def test_the_host_s_shortest_sleep_sets_how_often_it_wakes(self):
        self.tabs([AWAITS])
        self.at(NOW)
        self.assertEqual(self.wake_of(NOW + 1801, min_sleep=300), power.stamp((NOW + 1800 + 300) // 60 * 60))

    def test_the_risk_is_wait_only_while_a_guessed_wait_lasts_and_only_with_explain(self):
        self.tabs([AWAITS])
        self.assertNotIn("risk", self.at(NOW)[1])
        self.env["SWARMBOX_POWER_EXPLAIN"] = "1"
        _, answer = self.at(NOW + 1801)
        self.assertEqual((answer["risk"], answer["blockers"]), ("wait", []))
        self.assertNotIn("t4", json.dumps(answer))
        self.tabs([])
        self.assertEqual(self.at(NOW + 1802)[1]["risk"], "none")


class DeclaredWaits(WaitCase):
    def test_a_wait_polled_every_5_minutes_wakes_every_15_and_stays_up_for_one_poll(self):
        w = power.make_wait(self.env, "the CI of PR 12", every="5m", now=NOW)
        self.assertEqual(w["until"], NOW + 7200)
        self.assertFalse(self.blocks(NOW + 1801 + 900 + 330 + 1))
        self.assertTrue(self.blocks(NOW + 1800 + 900 + 329))

    def test_a_poll_slower_than_the_wakes_sets_their_cadence(self):
        power.make_wait(self.env, "a nightly build", every="1h", most="1d", now=NOW)
        self.assertEqual(self.wake_of(NOW + 1801), power.stamp((NOW + 1800 + 3600) // 60 * 60))

    def test_it_ends_at_its_max_or_with_its_process_or_when_released(self):
        a = power.make_wait(self.env, "a deploy", most="10m", now=NOW)
        self.assertTrue(self.blocks(NOW + 599))
        self.assertFalse(self.blocks(NOW + 601))
        power.make_wait(self.env, "a download", pid="42", now=NOW + 700)
        self.assertTrue(self.blocks(NOW + 701))
        os.unlink(os.path.join(self.proc, "42", "stat"))
        self.assertFalse(self.blocks(NOW + 702))
        b = power.make_wait(self.env, "a release", now=NOW + 800)
        self.assertEqual(power.release(self.env, b["id"]), [b["id"]])
        self.assertFalse(self.blocks(NOW + 801))
        self.assertNotEqual(a["id"], b["id"])

    def test_what_it_needs_is_checked(self):
        for kw in ({"reason": ""}, {"reason": "x", "pid": "99999"}, {"reason": "x", "every": "2d"}, {"reason": "x", "tab": "../t1"}):
            with self.assertRaises(power.PowerError, msg=kw):
                power.make_wait(self.env, now=NOW, **kw)


class ClaudeHooks(WaitCase):
    def test_a_monitor_is_a_wait_from_the_agent_until_a_stop_no_longer_lists_it(self):
        self.tabs([{"tab": "t4", "agent": "claude", "status": {"state": "done", "app": "claude-code"}}])
        self.hook({"hook_event_name": "PostToolUse", "tool_name": "Monitor", "tool_input": {"command": "until gh run view 1; do sleep 30; done"},
                   "tool_response": {"taskId": "b7a3w7qtv", "timeoutMs": 600000, "persistent": False}})
        ev = self.at(NOW + 5)[0]
        self.assertEqual([(w["source"], w["blocks"] is not None) for w in ev["waits"]], [("agent", True)])
        self.hook({"hook_event_name": "Stop", "background_tasks": [], "session_crons": []}, now=NOW + 30)
        self.assertEqual(self.at(NOW + 31)[0]["waits"], [])

    def test_a_cron_wakes_the_box_at_its_time_and_keeps_it_up_around_it(self):
        self.hook({"hook_event_name": "PostToolUse", "tool_name": "CronCreate", "tool_input": {"cron": "12 1 10 12 *", "prompt": "say: once"},
                   "tool_response": {"id": "93962ef1", "recurring": False, "durable": False, "nextFireAt": (MIN + 3600) * 1000}})
        self.assertEqual(self.wake_of(NOW), power.stamp(MIN + 3600))
        self.assertFalse(self.blocks(MIN + 3600 - 121))
        self.assertTrue(self.blocks(MIN + 3600 - 119))
        self.assertTrue(self.blocks(MIN + 3600 + 179))
        self.assertFalse(self.blocks(MIN + 3600 + 181))

    def test_a_deleted_cron_wakes_nothing(self):
        self.hook({"hook_event_name": "PostToolUse", "tool_name": "CronCreate", "tool_input": {"cron": "*/7 * * * *"},
                   "tool_response": {"id": "d0a0a649", "recurring": True, "nextFireAt": (MIN + 7 * 60) * 1000}})
        self.hook({"hook_event_name": "PostToolUse", "tool_name": "CronDelete", "tool_input": {"id": "d0a0a649"}, "tool_response": {"id": "d0a0a649"}})
        self.assertIsNone(self.wake_of(NOW))

    def test_a_recurring_cron_keeps_the_delay_the_agent_gave_it(self):
        base = power.cron_next("*/7 * * * *", NOW)
        self.hook({"hook_event_name": "PostToolUse", "tool_name": "CronCreate", "tool_input": {"cron": "*/7 * * * *", "recurring": True},
                   "tool_response": {"id": "d0a0a649", "recurring": True, "nextFireAt": (base + 171) * 1000}})
        self.assertEqual(self.wake_of(NOW), power.stamp((base + 171) // 60 * 60))
        after = power.cron_next("*/7 * * * *", base + 171)
        self.assertEqual(self.wake_of(base + 171 + 200), power.stamp((after + 171) // 60 * 60))

    def test_a_scheduled_wakeup_keeps_its_exact_time_under_the_id_the_stop_gives_it(self):
        self.hook({"hook_event_name": "PostToolUse", "tool_name": "ScheduleWakeup", "tool_input": {"delaySeconds": 120},
                   "tool_response": {"scheduledFor": (MIN + 180) * 1000, "clampedDelaySeconds": 120, "wasClamped": False}})
        self.hook({"hook_event_name": "Stop", "background_tasks": [],
                   "session_crons": [{"id": "548e8c52", "schedule": "%d %d * * *" % (time.gmtime(MIN + 180).tm_min, time.gmtime(MIN + 180).tm_hour),
                                      "recurring": False, "prompt": "/loop check the deploy", "loop": True}]})
        with open(self.agent_file()) as f:
            st = json.load(f)
        self.assertEqual(list(st["crons"]), ["548e8c52"])
        self.assertEqual(self.wake_of(NOW), power.stamp(MIN + 180))

    def test_the_end_of_the_session_or_of_its_tab_or_process_ends_its_waits(self):
        start = {"hook_event_name": "PostToolUse", "tool_name": "Monitor", "tool_response": {"taskId": "b1", "timeoutMs": 600000}}
        self.hook(start)
        self.hook({"hook_event_name": "SessionEnd"})
        self.assertFalse(os.path.exists(self.agent_file()))
        self.tabs([{"tab": "t9"}])
        self.hook(start)
        self.at(NOW)
        self.assertFalse(os.path.exists(self.agent_file()))
        self.tabs([{"tab": "t4"}])
        self.hook(start)
        with open(self.agent_file()) as f:
            st = json.load(f)
        with open(self.agent_file(), "w") as f:
            json.dump(dict(st, pid=42, pid_start="777"), f)
        self.assertTrue(self.blocks(NOW))
        os.unlink(os.path.join(self.proc, "42", "stat"))
        self.assertFalse(self.blocks(NOW + 1))

    def test_it_keeps_ids_kinds_and_times_and_no_content(self):
        self.hook({"hook_event_name": "PostToolUse", "tool_name": "CronCreate", "tool_input": {"cron": "0 9 * * *", "prompt": "secret plan"},
                   "tool_response": {"id": "c1", "recurring": True, "nextFireAt": (MIN + 600) * 1000}})
        self.hook({"hook_event_name": "Stop", "last_assistant_message": "secret answer",
                   "background_tasks": [{"id": "m1", "type": "monitor", "status": "running", "description": "secret watch", "command": "secret cmd"},
                                        {"id": "s1", "type": "shell", "status": "running", "command": "python3 -m http.server"}],
                   "session_crons": [{"id": "c1", "schedule": "0 9 * * *", "recurring": True, "prompt": "secret plan"}]})
        with open(self.agent_file()) as f:
            text = f.read()
        self.assertNotIn("secret", text)
        self.assertNotIn("http.server", text)
        self.assertEqual(sorted(json.loads(text)["monitors"]), ["m1"])

    def test_a_hook_never_fails_the_agent(self):
        for stdin in ("not json", "[]", json.dumps({"hook_event_name": "Stop", "session_id": "x/../y"})):
            r = subprocess.run([sys.executable, SCRIPT, "hook", "claude"], input=stdin, env=dict(self.env, HC_TERMINAL_ID="t4"),
                               capture_output=True, text=True, timeout=30)
            self.assertEqual((r.returncode, r.stdout), (0, ""), stdin)
        self.assertFalse(os.path.isdir(os.path.join(self.env["SB_RUN_DIR"], "power", "agents")))


class Cron(unittest.TestCase):
    def test_the_next_time_an_expression_names(self):
        t = 1796872800.0                                         # 2026-12-10T03:20:00Z, a Thursday
        for expr, want in (("*/7 * * * *", "2026-12-10T03:21:00Z"), ("12 1 10 12 *", "2027-12-10T01:12:00Z"),
                           ("0 9 * * 1-5", "2026-12-10T09:00:00Z"), ("0 9 * * 0,6", "2026-12-12T09:00:00Z"),
                           ("0 0 1 * 0", "2026-12-13T00:00:00Z"), ("30 4 5/10 * *", "2026-12-15T04:30:00Z"),
                           ("0 12 * * 7", "2026-12-13T12:00:00Z")):
            self.assertEqual(power.stamp(power.cron_next(expr, t)), want, expr)

    def test_what_is_not_an_expression_names_nothing(self):
        for expr in ("", "* * * *", "61 * * * *", "*/0 * * * *", "a b c d e", "0 0 31 2 *"):
            self.assertIsNone(power.cron_next(expr, 1796872800.0), expr)


class CommandLine(WaitCase):
    def run_cli(self, *args, env=None):
        return subprocess.run([sys.executable, SCRIPT] + list(args), env=env or self.env, capture_output=True, text=True,
                              stdin=subprocess.DEVNULL, timeout=30)

    def test_a_wait_from_the_command_line_and_the_list_of_waits(self):
        r = self.run_cli("wait", "--every", "1m", "--max", "1h", "the", "CI", "--json", env=dict(self.env, HC_TERMINAL_ID="t7"))
        self.assertEqual(r.returncode, 0, r.stderr)
        w = json.loads(r.stdout)
        self.assertEqual((w["tab"], w["every"], w["reason"]), ("t7", 60, "the CI"))
        self.tabs([{"tab": "t7"}, AWAITS])
        out = self.run_cli("waits").stdout
        self.assertIn("declared  wait %s (the CI)" % w["id"], out)
        self.assertIn("inferred  claude in tab t4 awaits 1 background task", out)

    def test_the_shortest_sleep_is_checked(self):
        for args in (("state", "--json", "--min-sleep", "30s"), ("hold", "1h", "--min-sleep", "15m", "--json")):
            r = self.run_cli(*args)
            self.assertEqual((r.returncode, json.loads(r.stdout)["err"]), (2, "usage"), args)


if __name__ == "__main__":
    unittest.main()
