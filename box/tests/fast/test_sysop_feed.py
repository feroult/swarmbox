"""What the Sysop hears of the sessions of the box (feed.py), from a core that answers as box-v1 does, and what it does with it: the triggers and the
follow-ups.

Run: python3 tests/fast/test_sysop_feed.py
"""
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import sysop_support as ss  # noqa: E402

from swarmbox_sysop import automations, config, feed, service, tabsclient  # noqa: E402
from swarmbox_sysop.agents import core as box  # noqa: E402


class Clock:
    def __init__(self, start=1733071200.0):
        self.t = float(start)

    def __call__(self):
        return self.t

    def advance(self, seconds):
        self.t += float(seconds)


class Tabs:
    def __init__(self, rows=None, screens=None):
        self.rows, self.screens = list(rows or []), dict(screens or {})
        self.list_calls, self.screen_calls = 0, []

    def list_tabs(self):
        self.list_calls += 1
        return [dict(r) for r in self.rows]

    def screen(self, tab, lines=None):
        self.screen_calls.append(tab)
        if tab not in self.screens:
            raise tabsclient.TabsError("no_such_tab", "no tab %s" % tab)
        return {"tab": tab, "text": self.screens[tab]}


def session(sid, state="idle", agent="claude", path="work", **more):
    return dict({"id": sid, "agent": agent, "state": state, "title": "api", "folder": {"root": "home", "path": path}, "stuck_since": None}, **more)


class Core:
    """The journal of a core: `say` writes an event, a page gives what came after a cursor."""

    def __init__(self, *sessions):
        self.id, self.log, self.live, self.asked = "j1", [], {s["id"]: s for s in sessions}, []

    def say(self, kind, s, **data):
        self.live[s["id"]] = s
        self.log.append({"type": "session." + kind, "session_id": s["id"], "data": dict({"session": s}, **data)})

    def snapshot(self):
        return list(self.live.values()), "%s:%d" % (self.id, len(self.log))

    def call(self, method, where, body=None, timeout=None):
        self.asked.append(where)
        after = where.split("after=")[1].split("&")[0].replace("%3A", ":")
        jid, n = after.split(":")
        here = "%s:%d" % (self.id, len(self.log))
        if jid != self.id:
            return {"events": [], "cursor": here, "more": False, "reset": "other_journal"}
        return {"events": self.log[int(n):], "cursor": here, "more": False, "reset": None}


class Base(unittest.TestCase):
    def setUp(self):
        self.e = ss.Env()
        self.addCleanup(self.e.cleanup)
        self.pth = self.e.paths.make()
        self.home = self.e.env["HOME"]


class FeedTests(Base):
    def setUp(self):
        super().setUp()
        self.core = Core(session("ses_a"), session("ses_sh", agent=None))
        self.tabs = Tabs([{"tab": "t1", "session": "ses_a", "title_source": "auto"}, {"tab": "t2", "session": "ses_sh"}])
        self.heard, self.all = [], []
        self.feed = self.made()

    def made(self):
        f = feed.Feed(self.pth, core=self.core, tabs=self.tabs)
        f.load()
        f.follow(lambda b: self.heard.append((b["event"], b["tab"], b["state"])))
        f.follow(self.all.append, shells=True)
        return f

    def told(self):
        self.feed.step()
        out, self.heard[:] = list(self.heard), []
        return out

    def test_a_turn_a_question_and_the_end_of_the_tab_are_told_in_order(self):
        self.assertEqual(self.told(), [], "what is there at the first look is not news")
        self.core.say("turn_started", session("ses_a", "working"), message=None)
        self.core.say("waiting", session("ses_a", "waiting"), ask={"id": "i", "kind": "permission", "title": "Push?"})
        self.core.say("answered", session("ses_a", "working"), ask_id="i", by=None)
        self.core.say("stuck", session("ses_a", "working", stuck_since="2026-12-29T00:00:00.000Z"), since="2026-12-29T00:00:00.000Z")
        self.core.say("turn_ended", session("ses_a", "idle"), outcome="done")
        self.core.say("turn_started", session("ses_a", "working"), message=None)
        self.core.say("turn_ended", session("ses_a", "failed"), outcome="failed")
        self.core.say("closed", session("ses_a", "closed"))
        self.assertEqual(self.told(), [("start", "t1", "working"), ("blocked", "t1", "blocked"), ("resumed", "t1", "working"), ("stalled", "t1", "stalled"),
                                       ("status", "t1", "done"), ("start", "t1", "working"), ("status", "t1", "error"), ("gone", "t1", "")])
        self.assertEqual({(b["cwd"], b["title"], b["title_source"], b["agent"]) for b in self.all}, {(self.home + "/work", "api", "auto", "claude")},
                         "the folder is the full path: the stores of the agents have it so")

    def test_a_parked_session_has_no_tab_any_more(self):
        self.told()
        self.core.say("changed", session("ses_a", "parked"))
        self.assertEqual(self.told(), [("gone", "t1", "")])

    def test_another_folder_is_told_once(self):
        self.told()
        self.core.say("changed", session("ses_a", path="other"))
        self.core.say("changed", session("ses_a", path="other", title="new"))
        self.assertEqual(self.told(), [("cwd", "t1", "idle")])

    def test_a_shell_is_told_only_to_who_asks_for_shells(self):
        self.told()
        self.core.say("turn_started", session("ses_sh", "working", agent=None), message=None)
        self.core.say("turn_ended", session("ses_sh", agent=None), outcome="done")
        self.assertEqual(self.told(), [], "the names, the summaries and the digests never spend on a shell")
        self.assertEqual([(b["event"], b["agent"]) for b in self.all], [("start", "shell"), ("status", "shell")])

    def test_a_service_that_starts_again_hears_what_happened_meanwhile(self):
        self.told()
        self.core.say("turn_started", session("ses_a", "working"), message=None)
        self.assertEqual(self.told(), [("start", "t1", "working")])
        self.core.say("turn_ended", session("ses_a"), outcome="done")
        self.feed = self.made()
        self.assertEqual(self.told(), [("status", "t1", "done")])

    def test_a_journal_that_begins_again_tells_what_changed_once(self):
        self.core.live["ses_b"] = session("ses_b", "waiting")
        self.tabs.rows.append({"tab": "t3", "session": "ses_b"})
        self.told()
        self.core.id, self.core.log = "j2", []
        self.core.live = {"ses_a": session("ses_a", "working"), "ses_b": session("ses_b"), "ses_sh": session("ses_sh", agent=None)}
        self.assertEqual(self.told(), [("start", "t1", "working"), ("status", "t3", "done")])
        self.core.id = "j3"
        del self.core.live["ses_a"]
        self.assertEqual(self.told(), [("gone", "t1", "")])
        self.assertEqual(self.told(), [])

    def test_a_terminal_named_a_moment_later_is_waited_for(self):
        self.told()
        late = self.tabs.rows + [{"tab": "t9", "session": "ses_n"}]

        def pause(_s):
            self.tabs.rows = late
            return False
        self.feed._stop.wait = pause
        self.core.say("opened", session("ses_n", "starting"))
        self.core.say("turn_started", session("ses_n", "working"), message=None)
        self.assertEqual(self.told(), [("start", "t9", "working")])

    def test_a_part_that_fails_costs_the_others_nothing(self):
        self.told()

        def bad(_body):
            raise ValueError("no")
        self.feed.parts.insert(0, (bad, True))
        self.core.say("turn_started", session("ses_a", "working"), message=None)
        self.assertEqual(self.told(), [("start", "t1", "working")])

    def test_it_is_here_only_while_the_core_answers(self):
        self.told()
        self.assertTrue(self.feed.here)

        def away(*_a, **_k):
            self.feed.stop()
            raise box.CoreError("unavailable", "away")
        self.core.call = away
        self.feed._run()
        self.assertFalse(self.feed.here)


class Here:
    """A feed whose core answers, for what looks at the tabs only when it does not."""
    here = True

    def follow(self, part, shells=False):
        return lambda: None


def said(event, tab, state):
    return {"event": event, "tab": tab, "state": state, "agent": "claude", "cwd": "/w", "title": "", "title_source": ""}


class TriggerTests(Base):
    def setUp(self):
        super().setUp()
        self.clock = Clock()
        self.svc = service.Service(config.load(self.e.env), self.pth, bus=ss.FakeBus.__new__(ss.FakeBus), clock=self.clock, feed=Here())

    def trigger(self, tab, when, **more):
        automations.update(self.pth, lambda d: automations.new_trigger(d, self.clock(), "look", tab, "1:api", when, **more))

    def test_the_triggers_run_on_what_is_told_and_nobody_lists_the_tabs(self):
        self.trigger("t2", "blocked")
        self.trigger("t3", "stalled")
        tabs = Tabs([{"tab": "t2"}, {"tab": "t3"}], {"t2": "ok", "t3": "ok"})
        self.svc.look_triggers(tabs)
        self.assertEqual((tabs.list_calls, tabs.screen_calls), (0, []))
        self.svc.handle_event(said("blocked", "t2", "blocked"))
        self.svc.handle_event(said("stalled", "t3", "stalled"))
        self.assertEqual([("became blocked" in g.text, "became stalled" in g.text) for g in self.svc.queue], [(True, False), (False, True)])
        # a text is on the screen of its tab, which is all that is read
        self.trigger("t2", "text", text=r"limit reached")
        self.svc.look_triggers(tabs)
        tabs.screens["t2"] = "Error: usage limit reached"
        self.clock.advance(5)
        self.svc.look_triggers(tabs)
        self.assertEqual((tabs.list_calls, tabs.screen_calls), (0, ["t2", "t2"]))
        self.assertIn("appeared on the screen", self.svc.queue[2].text)

    def test_the_end_of_a_command_or_a_turn_is_done_and_idle(self):
        self.trigger("t4", "done", max_runs=1)
        self.trigger("t4", "idle", max_runs=1)
        self.svc.handle_event(said("start", "t4", "working"))
        self.assertEqual(len(self.svc.queue), 0)
        self.svc.handle_event(said("status", "t4", "done"))
        self.assertEqual(sorted(next(w for w in ("done", "idle") if "the tab became %s" % w in g.text) for g in self.svc.queue), ["done", "idle"])

    def test_a_tab_that_goes_away_ends_the_triggers_on_it(self):
        self.trigger("t5", "done")
        self.svc.handle_event(said("cwd", "t5", "done"))
        self.svc.handle_event(said("gone", "t5", ""))
        self.assertEqual((automations.load(self.pth)["items"][0]["state"], len(self.svc.queue)), ("ended", 0), "and another folder is no change of state")


class FollowUpTests(Base):
    """automations.FollowWatch through the service: a follow-up runs once its tab is at rest, whatever was seen or missed of it"""

    def setUp(self):
        super().setUp()
        self.clock = Clock()
        self.tabs = Tabs([{"tab": "t2", "cmd": "claude", "agent": "claude", "status": {"state": "working"}}], {"t2": "x"})
        self.svc = self.service()
        self.keep()

    def service(self):
        return service.Service(config.load(self.e.env), self.pth, bus=ss.FakeBus.__new__(ss.FakeBus), clock=self.clock, feed=Here())

    def keep(self):
        automations.update(self.pth, lambda d: automations.new_follow(d, self.clock(), "Tell the user", "t2", "1:claude", "api", "why?"))

    def item(self):
        return automations.load(self.pth)["items"][0]

    def turn_started(self):
        self.tabs.rows[0]["status"] = {"state": "working"}
        self.svc.handle_event(said("start", "t2", "working"))

    def turn_ended(self):
        self.tabs.rows[0]["status"] = {"state": "done"}
        self.svc.handle_event(said("status", "t2", "done"))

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
        self.svc.handle_event(said("blocked", "t2", "blocked"))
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
