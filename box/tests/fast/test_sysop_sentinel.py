"""Headless Sentinel, decoupled `box.events` / `tab.events`, 3-signal `agent.stalled` probe,
and event-driven state triggers (docs/sysop-design.md, "Events and stalls").
Run with: python3 -W error tests/fast/test_sysop_sentinel.py
"""
import os
import stat
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import sysop_support as ss  # noqa: E402

from swarmbox_sysop import (  # noqa: E402
    autoname,
    automations,
    box_events,
    config,
    ipc,
    sentinel,
    service,
    summary,
    tabsclient,
)


class _Clock:
    def __init__(self, start=1733071200.0):
        self.t = float(start)

    def __call__(self):
        return self.t

    def advance(self, seconds):
        self.t += float(seconds)
        return self.t


class _RecordingBus:
    """In-memory Bus stand-in that records every published envelope without spawning subprocesses."""

    def __init__(self):
        self.published = []

    def request(self, req, timeout=None):
        self.published.append((req["topic"], req["body"], req.get("source")))
        return {"ok": True, "id": "m%d" % len(self.published), "delivered": 1}

    def events_on(self, topic):
        return [body for t, body, _s in self.published if t == topic]


class _FakeTabs:
    def __init__(self, rows=None, screens=None):
        self.rows = list(rows or [])
        self.screens = dict(screens or {})
        self.list_calls = 0
        self.screen_calls = []

    def list_tabs(self):
        self.list_calls += 1
        return [dict(r) for r in self.rows]

    def screen(self, tab, lines=None):
        self.screen_calls.append(tab)
        if tab not in self.screens:
            raise tabsclient.TabsError("no_such_tab", "no tab %s" % tab)
        return {"tab": tab, "text": self.screens[tab]}

    def rename_tab(self, tab, title, source="auto"):
        return {"ok": True, "tab": tab, "title": title}


class _StubObserver:
    def __init__(self, dialogs=None, files_changed=None):
        self.dialogs = dict(dialogs or {})
        self.files_changed = list(files_changed or [])

    def parse_dialog(self, agent_kind, screen_text, status=None, tab="", clock=None):
        if tab in self.dialogs:
            return self.dialogs[tab]
        if "Allow once" in (screen_text or ""):
            return {
                "dialog_id": "dlg_%s_1" % tab,
                "kind": "permission",
                "title": "Run shell command",
                "detail": "git push origin main",
                "risk": "medium",
                "options": [
                    {"option_id": "allow_once", "label": "Allow once", "key": "1", "style": "primary"},
                    {"option_id": "deny", "label": "Deny", "key": "2", "style": "danger"},
                ],
                "fallback": None,
            }
        return None

    def read_activity(self, tab, turns=1, **kwargs):
        return {"tab": tab, "files_changed": list(self.files_changed)}

    def resolve_transcript(self, agent_kind, **kwargs):
        return {"agent": agent_kind, "path": None, "kind": "none"}


class HeadlessSentinelTests(unittest.TestCase):
    def setUp(self):
        self.e = ss.Env()
        self.addCleanup(self.e.cleanup)
        self.pth = self.e.paths.make()
        self.clock = _Clock()

    def test_headless_turn_lifecycle_feeds_autonamer_summarizer_and_sentinel_json(self):
        bus = _RecordingBus()
        tabs = _FakeTabs(
            rows=[{"tab": "t1", "name": "claude", "dir": "/work/repo", "cmd": "claude", "status": {"state": "idle"}}],
            screens={"t1": "Run shell command?\n1. Allow once\n2. Deny\n"},
        )
        obs = _StubObserver(files_changed=["app.py"])
        sent = sentinel.Sentinel(
            bus, self.pth, tabs=tabs, clock=self.clock, observer=obs, use_hc_events=False
        )

        # Initial seed (idle)
        sent.poll_once()
        self.assertEqual(bus.published, [])

        # Enter working -> agent.turn.started + agent.activity + tab.events start
        tabs.rows[0]["status"] = {"state": "working", "msg": "Running pytest", "progress": 0.5}
        self.clock.advance(2)
        sent.poll_once()

        box_evs = bus.events_on(box_events.TOPIC)
        tab_evs = bus.events_on(box_events.TAB_TOPIC)
        self.assertEqual([e["event"] for e in box_evs], [box_events.TURN_STARTED, box_events.ACTIVITY])
        self.assertEqual(box_evs[1]["kind"], "test")
        self.assertEqual(box_evs[1]["progress"], 50)
        self.assertEqual([e["event"] for e in tab_evs], ["start"])

        # Verify sentinel.json persisted atomically with 0600 permissions
        spath = sentinel.sentinel_path(self.pth)
        self.assertEqual(stat.S_IMODE(os.stat(spath).st_mode), 0o600)
        snap = ipc.read_json(spath)
        self.assertEqual(snap["schema"], 1)
        self.assertEqual(snap["pulses"]["t1"]["label"], "Running pytest")
        self.assertEqual(snap["pulses"]["t1"]["progress"], 50)

        # Enter blocked -> agent.dialog.opened + tab.events blocked (options normalized to {id, label, style})
        tabs.rows[0]["status"] = {"state": "blocked:permission", "kind": "permission", "msg": "Run shell command"}
        self.clock.advance(2)
        sent.poll_once()
        snap = ipc.read_json(spath)
        self.assertIn("t1", snap["dialogs"])
        self.assertEqual(snap["dialogs"]["t1"]["options"][0]["id"], "allow_once")
        self.assertNotIn("key", snap["dialogs"]["t1"]["options"][0])
        self.assertNotIn("t1", snap["pulses"])

        # Resolve dialog -> working -> done
        tabs.rows[0]["status"] = {"state": "working", "msg": "Finishing"}
        self.clock.advance(2)
        sent.poll_once()
        tabs.rows[0]["status"] = {"state": "done", "msg": "All tests passed"}
        self.clock.advance(5)
        sent.poll_once()

        # CWD change -> tab.events cwd
        tabs.rows[0]["dir"] = "/work/other"
        self.clock.advance(2)
        sent.poll_once()

        # Close tab -> tab.gone
        tabs.rows = []
        self.clock.advance(2)
        sent.poll_once()

        all_box = [e["event"] for e in bus.events_on(box_events.TOPIC)]
        self.assertIn(box_events.TURN_STARTED, all_box)
        self.assertIn(box_events.ACTIVITY, all_box)
        self.assertIn(box_events.DIALOG_OPENED, all_box)
        self.assertIn(box_events.DIALOG_RESOLVED, all_box)
        self.assertIn(box_events.TURN_ENDED, all_box)
        self.assertIn(box_events.TAB_GONE, all_box)
        ended = [e for e in bus.events_on(box_events.TOPIC) if e["event"] == box_events.TURN_ENDED][0]
        self.assertEqual(ended["files_changed"], ["app.py"])

        # Prove AutoNamer and Summarizer consume the headless tab.events directly without Web Studio
        namer = autoname.AutoNamer(
            bus, self.pth, tabs=tabs, namer=lambda *a, **kw: "OAuth Fix",
            clock=self.clock, requests=lambda a, c: ["fix oauth"], grace=0.0,
        )
        summarizer = summary.Summarizer(
            bus, self.pth, setting="on", tabs=tabs,
            reader=lambda inp: '{"text":"Tests passed.","attention":"review"}',
            clock=self.clock, requests=lambda a, c: ["fix oauth"],
        )
        tab_envelopes = [{"body": b} for b in bus.events_on(box_events.TAB_TOPIC)]
        queued_triggers = []
        for env in tab_envelopes:
            namer.handle_event(env)
            trig = summarizer.handle_event(env)
            if trig:
                queued_triggers.append(trig)
        self.assertIn("blocked", queued_triggers)
        self.assertIn("done", queued_triggers)
        self.assertIn("cwd", queued_triggers)

    def test_the_folder_of_an_event_is_the_full_path(self):
        # swarmbox-tabs says "~/repo": no prompt history has that folder, and next to the Web Studio's full path it read as a new project
        bus = _RecordingBus()
        tabs = _FakeTabs(rows=[{"tab": "t1", "name": "claude", "dir": "~/repo", "cmd": "claude", "status": {"state": "idle"}}])
        sent = sentinel.Sentinel(bus, self.pth, tabs=tabs, clock=self.clock, use_hc_events=False)
        sent.poll_once()
        tabs.rows[0]["status"] = {"state": "working"}
        self.clock.advance(2)
        sent.poll_once()
        self.assertEqual([(e["event"], e["cwd"]) for e in bus.events_on(box_events.TAB_TOPIC)],
                         [("start", os.path.join(os.path.expanduser("~"), "repo"))])

    def test_activity_pulse_throttled_and_omits_null_progress(self):
        bus = _RecordingBus()
        tabs = _FakeTabs(
            rows=[{"tab": "t1", "name": "claude", "dir": "/work", "cmd": "claude", "status": {"state": "idle"}}],
        )
        sent = sentinel.Sentinel(bus, self.pth, tabs=tabs, clock=self.clock, use_hc_events=False, pulse_interval=1.0)
        sent.poll_once()

        tabs.rows[0]["status"] = {"state": "working", "msg": "Step 1"}
        self.clock.advance(1.0)
        sent.poll_once()

        # Rapid updates within 0.5s must be throttled
        tabs.rows[0]["status"] = {"state": "working", "msg": "Step 2"}
        self.clock.advance(0.4)
        sent.poll_once()

        # After >= 1.0s, next pulse is emitted
        tabs.rows[0]["status"] = {"state": "working", "msg": "Step 3"}
        self.clock.advance(0.7)
        sent.poll_once()

        pulses = [e for e in bus.events_on(box_events.TOPIC) if e["event"] == box_events.ACTIVITY]
        self.assertEqual([p["label"] for p in pulses], ["Step 1", "Step 3"])
        self.assertNotIn("progress", pulses[0], "progress must be omitted (never null) when unavailable")
        snap = ipc.read_json(sentinel.sentinel_path(self.pth))
        self.assertNotIn("progress", snap["pulses"]["t1"])

    def test_stalled_fires_on_silent_stuck_process_and_clears_on_resume(self):
        bus = _RecordingBus()
        tabs = _FakeTabs(
            rows=[{
                "tab": "t3", "name": "claude", "dir": "/work", "cmd": "claude",
                "foreground": {"pid": 4242, "name": "pytest", "argv": ["pytest", "tests/"]},
                "status": {"state": "working", "msg": "pytest tests/"},
            }],
            screens={"t3": "collecting ..."},
        )
        cpu = {"ticks": 100}
        tstat = {"sig": ("/tmp/t.jsonl", 1000, 500)}
        sent = sentinel.Sentinel(
            bus, self.pth, tabs=tabs, clock=self.clock,
            probe_interval=30.0, stall_threshold=600.0,
            proc_cpu_reader=lambda pid: cpu["ticks"],
            transcript_stat_reader=lambda tab, row: tstat["sig"],
            use_hc_events=False,
        )
        # Seed working state
        sent.poll_once()
        # First probe sets baseline at t+30
        self.clock.advance(30)
        sent.poll_once()
        # Silent for 300s -> not yet stalled
        self.clock.advance(300)
        sent.poll_once()
        self.assertEqual([e for e in bus.events_on(box_events.TOPIC) if e["event"] == box_events.STALLED], [])

        # Silent for 600s total -> emits agent.stalled once and persists to sentinel.json
        self.clock.advance(300)
        sent.poll_once()
        stalled_evs = [e for e in bus.events_on(box_events.TOPIC) if e["event"] == box_events.STALLED]
        self.assertEqual(len(stalled_evs), 1)
        self.assertEqual(stalled_evs[0]["tab"], "t3")
        self.assertGreaterEqual(stalled_evs[0]["silent_for_s"], 600)
        self.assertEqual(stalled_evs[0]["last_activity"], "pytest tests/")
        snap = ipc.read_json(sentinel.sentinel_path(self.pth))
        self.assertIn("t3", snap["stalled"])

        # Next probe while still silent does not duplicate agent.stalled
        self.clock.advance(30)
        sent.poll_once()
        self.assertEqual(len([e for e in bus.events_on(box_events.TOPIC) if e["event"] == box_events.STALLED]), 1)

        # Progress resumes (CPU ticks advance) -> clears stalled
        cpu["ticks"] = 140
        self.clock.advance(30)
        sent.poll_once()
        snap = ipc.read_json(sentinel.sentinel_path(self.pth))
        self.assertNotIn("t3", snap["stalled"])

    def test_activity_json_says_when_each_tab_last_moved(self):
        bus = _RecordingBus()
        tabs = _FakeTabs(rows=[{"tab": "t1", "name": "claude", "dir": "/w", "cmd": "claude", "status": {"state": "working", "msg": "a"}}],
                         screens={"t1": "x"})
        sent = sentinel.Sentinel(bus, self.pth, tabs=tabs, clock=self.clock, transcript_stat_reader=lambda tab, row: None, use_hc_events=False)
        sent.poll_once()          # first sight: nothing is known to have moved yet
        self.assertFalse(os.path.exists(sentinel.activity_path(self.pth)))
        tabs.rows[0]["status"] = {"state": "working", "msg": "b"}
        moved = self.clock.advance(40)
        sent.poll_once()
        self.assertEqual(ipc.read_json(sentinel.activity_path(self.pth))["activity"], {"t1": int(moved)})

    def test_stalled_no_false_positive_on_active_long_build(self):
        bus = _RecordingBus()
        tabs = _FakeTabs(
            rows=[{
                "tab": "t4", "name": "claude", "dir": "/work", "cmd": "claude",
                "foreground": {"pid": 5555, "name": "cargo", "argv": ["cargo", "build"]},
                "status": {"state": "working", "msg": "cargo build"},
            }],
            screens={"t4": "Compiling crate 1/40"},
        )
        cpu = {"ticks": 10}
        sent = sentinel.Sentinel(
            bus, self.pth, tabs=tabs, clock=self.clock,
            probe_interval=30.0, stall_threshold=600.0,
            proc_cpu_reader=lambda pid: cpu["ticks"],
            transcript_stat_reader=lambda tab, row: ("/tmp/t.jsonl", 1000, 100),
            use_hc_events=False,
        )
        sent.poll_once()
        # Run for 20 minutes (1200s > 600s threshold) with steady output/CPU progress
        for i in range(1, 41):
            self.clock.advance(30)
            tabs.screens["t4"] = "Compiling crate %d/40" % i
            cpu["ticks"] += 25
            sent.poll_once()
        stalled_evs = [e for e in bus.events_on(box_events.TOPIC) if e["event"] == box_events.STALLED]
        self.assertEqual(stalled_evs, [])

    def test_stalled_suppressed_for_interactive_tuis_and_bare_repl_only(self):
        bus = _RecordingBus()
        tabs = _FakeTabs(
            rows=[
                {"tab": "t_vim", "dir": "/work", "cmd": "vim", "foreground": {"pid": 11, "name": "vim", "argv": ["vim", "a.py"]}, "status": {"state": "working"}},
                {"tab": "t_less", "dir": "/work", "cmd": "less", "foreground": {"pid": 12, "name": "less", "argv": ["less", "log"]}, "status": {"state": "working"}},
                {"tab": "t_repl", "dir": "/work", "cmd": "python3", "foreground": {"pid": 13, "name": "python3", "argv": ["python3"]}, "status": {"state": "working"}},
                {"tab": "t_script", "dir": "/work", "cmd": "python3", "foreground": {"pid": 14, "name": "python3", "argv": ["python3", "stuck.py"]}, "status": {"state": "working"}},
            ],
            screens={"t_vim": "~", "t_less": "END", "t_repl": ">>> ", "t_script": "running..."},
        )
        sent = sentinel.Sentinel(
            bus, self.pth, tabs=tabs, clock=self.clock,
            probe_interval=30.0, stall_threshold=600.0,
            proc_cpu_reader=lambda pid: 100,
            transcript_stat_reader=lambda tab, row: None,
            use_hc_events=False,
        )
        sent.poll_once()
        self.clock.advance(30)
        sent.poll_once()
        self.clock.advance(650)
        sent.poll_once()

        stalled_tabs = [e["tab"] for e in bus.events_on(box_events.TOPIC) if e["event"] == box_events.STALLED]
        self.assertEqual(stalled_tabs, ["t_script"])

    def test_codex_status_none_detects_dialog_without_false_stall(self):
        bus = _RecordingBus()
        tabs = _FakeTabs(
            rows=[{
                "tab": "t2", "name": "codex", "dir": "/work", "cmd": "codex",
                "foreground": {"pid": 77, "name": "codex", "argv": ["codex"]},
                "status": {},
            }],
            screens={"t2": "Run shell command?\n1. Allow once\n2. Deny\n"},
        )
        sent = sentinel.Sentinel(
            bus, self.pth, tabs=tabs, clock=self.clock, observer=_StubObserver(),
            probe_interval=30.0, stall_threshold=60.0,
            proc_cpu_reader=lambda pid: 10,
            transcript_stat_reader=lambda tab, row: None,
            use_hc_events=False,
        )
        sent.poll_once()
        self.clock.advance(30)
        sent.poll_once()
        self.clock.advance(120)
        sent.poll_once()

        box_evs = [e["event"] for e in bus.events_on(box_events.TOPIC)]
        self.assertIn(box_events.DIALOG_OPENED, box_evs)
        self.assertNotIn(box_events.STALLED, box_evs)
        self.assertEqual([e["event"] for e in bus.events_on(box_events.TAB_TOPIC)], ["blocked"])


class EventDrivenTriggerTests(unittest.TestCase):
    def setUp(self):
        self.e = ss.Env()
        self.addCleanup(self.e.cleanup)
        self.pth = self.e.paths.make()
        self.clock = _Clock()
        self.cfg = config.load(self.e.env)

    def test_state_triggers_consume_box_events_with_zero_polling(self):
        svc = service.Service(self.cfg, self.pth, bus=_RecordingBus(), clock=self.clock, event_driven=True)
        # Create blocked + stalled triggers
        automations.update(
            self.pth,
            lambda d: (
                automations.new_trigger(d, self.clock(), "handle block", "t2", "1:codex", "blocked"),
                automations.new_trigger(d, self.clock(), "investigate stall", "t3", "2:claude", "stalled"),
            ),
        )
        tabs = _FakeTabs(
            rows=[{"tab": "t2", "status": {"state": "working"}}, {"tab": "t3", "status": {"state": "working"}}],
            screens={"t2": "ok", "t3": "ok"},
        )

        # With event_driven/Sentinel active, look_triggers makes ZERO tabs.list_tabs() and ZERO tabs.screen() calls
        svc.look_triggers(tabs)
        self.assertEqual(tabs.list_calls, 0)
        self.assertEqual(tabs.screen_calls, [])

        # Deliver canonical box.events -> triggers fire immediately
        svc.handle_box_event({
            "body": box_events.dialog_opened(
                "t2",
                {"dialog_id": "dlg_1", "kind": "permission", "title": "Push", "risk": "medium", "options": [], "fallback": "raw_lens"},
                ts=self.clock(),
            )
        })
        svc.handle_box_event({
            "body": box_events.stalled("t3", silent_for_s=600, last_activity="pytest", ts=self.clock())
        })
        self.assertEqual(len(svc.queue), 2)
        self.assertIn("the tab became blocked", svc.queue[0].text)
        self.assertIn("the tab became stalled", svc.queue[1].text)

        # Adding a `when="text"` trigger polls ONLY tabs.screen() for that tab (still 0 list_tabs() calls!)
        automations.update(
            self.pth,
            lambda d: automations.new_trigger(d, self.clock(), "quota hit", "t2", "1:codex", "text", text=r"limit reached"),
        )
        svc.look_triggers(tabs)
        self.assertEqual(tabs.list_calls, 0)
        self.assertEqual(tabs.screen_calls, ["t2"])
        tabs.screens["t2"] = "Error: usage limit reached"
        self.clock.advance(5)
        svc.look_triggers(tabs)
        self.assertEqual(len(svc.queue), 3)
        self.assertIn("appeared on the screen", svc.queue[2].text)

    def test_a_shell_command_starts_and_ends_on_box_events_only_and_fires_a_done_trigger(self):
        bus = _RecordingBus()
        tabs = _FakeTabs(rows=[{"tab": "t4", "name": "shell", "dir": "/work", "cmd": "bash"}], screens={"t4": "$ "})
        sent = sentinel.Sentinel(bus, self.pth, tabs=tabs, clock=self.clock, use_hc_events=False, probe_interval=0.0)
        sent.poll_once()
        tabs.rows[0]["cmd"] = "swarmbox-models"          # the foreground program: a command runs in the shell
        self.clock.advance(2)
        sent.poll_once()
        self.clock.advance(1200)                          # a long, silent command: never a stall
        sent.poll_once()
        tabs.rows[0]["cmd"] = "bash"
        self.clock.advance(2)
        sent.poll_once()
        evs = bus.events_on(box_events.TOPIC)
        self.assertEqual([e["event"] for e in evs], [box_events.TURN_STARTED, box_events.TURN_ENDED])
        self.assertEqual((evs[1]["agent"], evs[1]["outcome"], round(evs[1]["duration_s"])), ("shell", "done", 1202))
        self.assertEqual(bus.events_on(box_events.TAB_TOPIC), [], "the namer, summaries and digests never spend on a shell")
        self.assertEqual(tabs.screen_calls, [], "no stall probe on a shell")

        svc = service.Service(self.cfg, self.pth, bus=_RecordingBus(), clock=self.clock, event_driven=True)
        automations.update(self.pth, lambda d: automations.new_trigger(d, self.clock(), "report the tune", "t4", "3:shell", "done", max_runs=1))
        for body in evs:
            svc.handle_box_event({"body": body})
        self.assertEqual(len(svc.queue), 1)
        self.assertIn("the tab became done", svc.queue[0].text)


class FollowUpTests(unittest.TestCase):
    """automations.FollowWatch through the service: a follow-up runs once its tab is at rest, whatever was seen or missed of it"""

    def setUp(self):
        self.e = ss.Env()
        self.addCleanup(self.e.cleanup)
        self.pth = self.e.paths.make()
        self.clock = _Clock()
        self.tabs = _FakeTabs(rows=[{"tab": "t2", "cmd": "claude", "agent": "claude", "status": {"state": "working"}}], screens={"t2": "x"})
        self.svc = self.service()
        self.keep()

    def service(self):
        return service.Service(config.load(self.e.env), self.pth, bus=_RecordingBus(), clock=self.clock, event_driven=True)

    def keep(self):
        automations.update(self.pth, lambda d: automations.new_follow(d, self.clock(), "Tell the user", "t2", "1:claude", "api", "why?"))

    def item(self):
        return automations.load(self.pth)["items"][0]

    def event(self, body):
        self.svc.handle_box_event({"body": body})

    def turn_started(self):
        self.tabs.rows[0]["status"] = {"state": "working"}
        self.event(box_events.turn_started("t2", "turn_2", ts=self.clock()))

    def turn_ended(self):
        self.tabs.rows[0]["status"] = {"state": "done"}
        self.event(box_events.turn_ended("t2", "turn_1", ts=self.clock()))

    def look(self, seconds=0.0):
        self.clock.advance(seconds)
        self.svc.look_follows(self.tabs)
        return len(self.svc.queue)

    def finish(self, **entry):
        """the run in the queue ends"""
        goal = self.svc.queue.popleft()
        goal.state, goal.ended = entry.pop("state", "done"), self.clock()
        for k, v in entry.items():
            setattr(goal, k, v)
        self.svc.record_run(goal)
        automations.update(self.pth, lambda d: automations.expire(d, self.clock()))
        return goal

    def test_it_runs_once_after_the_turn_ended_and_stayed_ended(self):
        self.turn_ended()
        self.assertEqual(self.look(1), 0)
        self.assertEqual(self.look(4), 1)
        self.assertEqual(self.look(60), 1, "once")
        goal = self.finish()
        self.assertIn("then: Tell the user", goal.text)
        self.assertIs(goal.as_dict()["follow"], True)
        self.assertEqual(self.item()["state"], "ended")

    def test_the_end_of_the_turn_before_a_queued_message_is_not_its_answer(self):
        self.turn_ended()
        self.clock.advance(1)
        self.turn_started()
        self.assertEqual(self.look(10), 0)
        self.turn_ended()
        self.assertEqual(self.look(5), 1)

    def test_an_end_nobody_saw_is_found_by_a_look_also_after_a_restart(self):
        self.look(6)
        self.svc = self.service()
        self.tabs.rows[0]["status"] = {"state": "done"}
        self.look(15)
        self.assertEqual(self.look(5), 1)

    def test_the_tabs_are_listed_only_while_one_is_pending_and_not_at_every_turn(self):
        for _ in range(10):
            self.look(3)
        self.assertLessEqual(self.tabs.list_calls, 3)
        self.turn_ended()
        self.look(5)
        calls = self.tabs.list_calls
        self.look(60)
        self.assertEqual(self.tabs.list_calls, calls)

    def test_a_dialog_is_told_once_and_the_end_still_comes(self):
        self.event(box_events.dialog_opened("t2", {"dialog_id": "d", "kind": "permission", "title": "Push", "risk": "medium", "options": [],
                                                   "fallback": "raw_lens"}, ts=self.clock()))
        self.tabs.rows[0]["status"] = {"state": "blocked"}
        self.assertEqual(self.look(5), 1)
        self.assertEqual(self.look(20), 1, "one run for one dialog")
        self.assertIn("waits on a dialog", self.finish().text)
        self.assertEqual(self.item()["state"], "active")
        self.turn_started()
        self.turn_ended()
        self.assertEqual(self.look(5), 1)
        self.finish()
        self.assertEqual(self.item()["state"], "ended")

    def test_a_full_queue_delays_it_and_a_run_the_brain_failed_is_made_again_a_few_times(self):
        self.turn_ended()
        real, self.svc.enqueue_auto = self.svc.enqueue_auto, lambda x, reason: False
        self.assertEqual(self.look(5), 0)
        self.svc.enqueue_auto = real
        self.assertEqual(self.look(3), 1)
        for n in range(automations.FOLLOW_TRIES):
            self.assertEqual(self.item()["state"], "active")
            self.finish(state="failed", error_code="brain_overloaded")
            self.assertEqual(self.look(3), 0, "not at once")
            self.look(automations.FOLLOW_RETRY)
        self.assertEqual((self.item()["state"], len(self.svc.queue)), ("ended", 0))

    def test_a_tab_that_closed_is_told_and_a_core_that_is_away_is_not_a_closed_tab(self):
        def away():
            raise tabsclient.TabsError("no_session", "herdr-core is away")
        rows, self.tabs.list_tabs = self.tabs.list_tabs, away
        self.look(6)
        self.assertEqual(self.look(20), 0)
        self.tabs.list_tabs = rows
        self.tabs.rows = []
        self.assertEqual(self.look(20), 1)
        self.assertIn("the tab went away", self.svc.queue[0].text)

    def test_an_agent_that_reports_no_state_is_at_rest_when_its_screen_stands_still(self):
        self.tabs.rows[0]["status"] = None
        self.look(6)
        self.tabs.screens["t2"] = "y"
        self.look(15)
        self.assertEqual(self.look(5), 0)
        self.look(15)
        self.assertEqual(self.look(5), 1)


if __name__ == "__main__":
    unittest.main()
