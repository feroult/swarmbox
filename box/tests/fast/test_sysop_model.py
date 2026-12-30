"""The model of the Sysop (model.py, docs/sysop-design.md, "The model"): a session of the core with a closed agent, and one goal as one message of it. The
same goals are played on the fake core that every other test of the Sysop stands on (here) and on the real core and Chat engine (test_sysop_model_engine.py):
what one says, the other says.
Run with: python3 -W error tests/fast/test_sysop_model.py"""
import json
import os
import shutil
import sys
import tempfile
import time
import unittest
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import sysop_support as ss  # noqa: E402
from sysop_world import World  # noqa: E402
from swarmbox_sysop import mcphost, model  # noqa: E402
from swarmbox_sysop.model import corelib  # noqa: E402

DONE = {"tool": "done", "args": {"summary": "ready"}}
SAY = {"tool": "say", "args": {"text": "looking at the tabs"}}


def of(evs, kind):
    return [e for e in evs if e["type"] == kind]


class Scenarios:
    make = World

    def setUp(self):
        self.w = self.make(self.addCleanup)

    def test_a_goal_is_told_as_it_happens_and_the_next_one_goes_on_in_the_session(self):
        w = self.w
        res, evs = w.goal(SAY, {"tool": "box_state"}, DONE, text="how is it?")
        self.assertEqual((res.outcome, res.summary, res.cost), ("done", "ready", 0.0012), res.error)
        self.assertEqual([e["seq"] for e in evs], list(range(1, len(evs) + 1)))
        blocks = [(e["block"], e["fn"]) for e in of(evs, "action.start")]
        self.assertEqual([b[1] for b in blocks], ["say", "box_state", "done"])
        self.assertEqual([(e["id"], e["fn"]) for e in of(evs, "call")], blocks, "the server's call and the block of the conversation are joined by the agent's own id")
        for piece, whole, field, text in (("say.delta", "say", "text", "looking at the tabs"), ("reply.delta", "done", "summary", "ready")):
            self.assertEqual([e[field] for e in of(evs, whole)], [text])
            pieces = of(evs, piece)     # none when the call was faster than its writing, and none after the whole
            self.assertTrue(text.startswith("".join(e["text"] for e in pieces)), pieces)
            self.assertTrue(all(e["seq"] < of(evs, whole)[0]["seq"] for e in pieces), pieces)
        self.assertEqual([e["args"] for e in of(evs, "action.args")][0], {"text": "looking at the tabs"})
        self.assertEqual([e["cost"] for e in of(evs, "usage")], [0.0012])
        self.assertTrue(w.model.fresh)
        self.assertTrue(w.heard()["stdin"].endswith("how is it?"))
        res, evs = w.goal(DONE)
        self.assertEqual((res.outcome, res.cost, w.model.fresh, w.heard()["goals"]), ("done", 0.0012, False, 2), "its own cost, not the session's")
        self.assertEqual([e["fn"] for e in of(evs, "action.start")], ["done"], "what the goal before said is not told again")
        self.assertEqual(w.sessions(), [w.model.session])

    def test_done_ends_the_turn_at_once_and_what_follows_it_is_counted_and_not_told(self):
        w, turns = self.w, []
        self.assertLess(model.AFTER_DONE, 1, "the time its answer has to reach the model")
        self.addCleanup(setattr, model, "AFTER_DONE", model.AFTER_DONE)
        model.AFTER_DONE = 20           # over as soon as what follows was read: the test waits for that, not for a time

        class Turn(model._Turn):
            def __init__(self, *a):
                super().__init__(*a)
                turns.append(self)
        self.addCleanup(setattr, model, "_Turn", model._Turn)
        model._Turn = Turn

        def meanwhile():
            if turns[0].chars > 10:
                model.AFTER_DONE = 0
        res, evs = w.goal({"text": "I look first."}, DONE, {"text": "To sum up: all is well"}, {"sleep": 30}, meanwhile=meanwhile)
        self.assertEqual((res.outcome, res.summary), ("done", "ready"), res.error)
        self.assertEqual([e["text"] for e in of(evs, "text")], ["I look first."])
        self.assertGreater(res.after_done, 10)
        self.assertLess(evs[-1]["t"] - of(evs, "done")[0]["t"], 5, "it is not waited for")

    def test_a_stop_ends_the_turn_and_one_that_goes_on_is_stopped_again(self):
        w = self.w
        started = os.path.join(w.dir, "started")
        res, _ = w.goal(SAY, {"touch": started}, {"sleep": 60}, stop=lambda: os.path.exists(started))
        self.assertEqual((res.outcome, res.error), ("stopped", "stopped by the user"))
        w.mode("hang")
        os.unlink(w.log)
        res, _ = w.goal(DONE, stop=lambda: os.path.exists(w.log))
        self.assertEqual(res.outcome, "stopped")
        self.assertTrue(any("did not end its turn" in m for m in w.said), w.said)
        w.mode("script")
        session = w.model.session
        self.assertEqual(w.goal(DONE)[0].outcome, "done")
        self.assertEqual((w.model.session, w.sessions()), (session, [session]))

    def test_each_way_to_fail_has_its_words_and_the_goal_after_it_runs(self):
        w = self.w
        said = {}
        for mode in ("notloggedin", "quota", "quiet", "crash"):
            w.mode(mode)
            res, _ = w.goal(DONE)
            self.assertEqual(res.outcome, "failed", mode)
            said[mode] = res
            w.mode("script")
            self.assertEqual(w.goal(DONE)[0].outcome, "done", "after " + mode)
        self.assertEqual({k: model.error_fields(r.error) for k, r in said.items()},
                         {"notloggedin": {"code": "brain_login"}, "quota": {"code": "brain_quota", "until": 1796700000}, "quiet": {"code": "incomplete"},
                          "crash": {"code": "brain_exit", "status": 3}})
        self.assertIn("boom: the brain crashed", said["crash"].error)
        self.assertEqual(said["quiet"].summary, "nothing to do")
        self.assertIn("(claude)", said["notloggedin"].error)

    def test_a_call_by_its_bare_name_is_refused_and_kept(self):
        res, evs = self.w.goal({"bare": "schedule", "args": {"every": "10m"}}, {"bare": "Bash"}, {"text": "I could not."})
        self.assertEqual((res.outcome, res.refused, res.summary), ("failed", ["schedule"], "I could not."))
        self.assertEqual([e["fn"] for e in of(evs, "denied")], ["Bash"], "one of the Sysop's is given again; another is a refusal to be seen")

    def test_what_changed_is_told_to_the_same_session_and_a_conversation_begun_again_is_another(self):
        w = self.w
        w.goal(DONE, since=1)
        first = w.model.session
        self.assertIn("autonomy full-auto", w.instructions())
        res, _ = w.goal(DONE, since=1, profile=w.profile(autonomy="confirm-all"))
        self.assertEqual((res.outcome, w.model.session), ("done", first), res.error)
        self.assertIn("autonomy confirm-all", w.instructions())
        w.goal(DONE, since=2)
        self.assertNotEqual(w.model.session, first)
        self.assertTrue(w.model.fresh)
        self.assertEqual(w.sessions(), [w.model.session], "the one before is closed")

    def test_a_session_that_is_gone_is_opened_again(self):
        w = self.w
        w.goal(DONE)
        first = w.model.session
        w.forget(first)
        res, _ = w.goal(DONE)
        self.assertEqual((res.outcome, w.model.fresh), ("done", True), res.error)
        self.assertNotEqual(w.model.session, first)

    def test_a_turn_a_dead_service_left_going_is_stopped_before_the_next_goal(self):
        w = self.w
        w.goal(DONE)
        with open(w.script_file, "w") as f:
            json.dump([{"sleep": 60}], f)
        w.core.call("POST", "/sessions/%s/messages" % w.model.session, {"content": {"text": "left behind", "images": []}, "when": "now"})
        self.assertTrue(ss.wait_for(lambda: "left behind" in w.heard()["stdin"], 5))
        res, evs = w.goal(DONE)
        self.assertEqual((res.outcome, len(of(evs, "action.start"))), ("done", 1), res.error)


class OnTheFake(Scenarios, unittest.TestCase):
    def test_the_time_of_a_goal_is_up(self):
        # on the fake alone: the engine is asked to stop the turn as in the scenario of a stop
        late = [0.0]
        started = os.path.join(self.w.dir, "started")

        def meanwhile():
            late[0] = 100.0 if os.path.exists(started) else 0.0
        res, _ = self.w.goal({"text": "I begin."}, {"touch": started}, {"sleep": 60}, clock=lambda: time.time() + late[0], meanwhile=meanwhile)
        self.assertEqual((res.outcome, model.error_fields(res.error)), ("failed", {"code": "brain_timeout"}))
        self.assertEqual(res.summary, "I begin.")


class WhenTheCoreIsAway(unittest.TestCase):
    """What a goal does with each answer of the core, one step at a time: no process, no wait."""

    def setUp(self):
        self.asked = []
        self.m = model.Model(os.path.join(tempfile.mkdtemp(), "kept.json"), "main", core=self)
        self.addCleanup(shutil.rmtree, os.path.dirname(self.m.kept))
        self.turn = model._Turn(mock.Mock(), os.path.join(os.path.dirname(self.m.kept), "done.json"))
        self.over = mock.Mock(is_set=lambda: False)

    def call(self, method, where, body=None, timeout=None):
        self.asked.append((method, where))
        self.assertLess(len(self.asked), 100, "it asks for ever")
        o = self.answers.pop(0) if len(self.answers) > 1 else self.answers[0]
        if isinstance(o, Exception):
            raise o
        return o

    def test_a_message_is_sent_again_while_the_core_is_away_and_not_for_ever(self):
        away = corelib.CoreError("unavailable", "away")
        self.answers = [away, away, {}]
        self.m._send("s1", self.turn, {}, self.over)
        self.assertEqual((len(self.asked), self.turn.error), (3, ""))
        self.answers, self.asked = [away], []
        with mock.patch.object(model, "GIVE_UP", 0):
            self.m._send("s1", self.turn, {}, self.over)
        self.assertEqual((len(self.asked), self.turn.error), (1, "away"))

    def test_a_turn_is_not_over_before_its_message_is_sent(self):
        self.answers, self.turn.news, self.turn.error = [{"state": "idle"}], 0.0, "an old one"
        self.assertIsNone(self.m._over("s1", self.turn, None))
        self.assertEqual(self.asked, [])
        self.assertEqual(self.m._over("s1", self.turn, "stopped"), {"state": "idle"}, "one that was stopped is")
        self.turn.sent = True
        self.assertEqual(self.m._over("s1", self.turn, None), {"state": "idle"})

    def test_only_a_conversation_that_cannot_go_on_is_closed_by_an_error(self):
        self.turn.taken = True
        for words, kept in (("API Error: 500", True), ("No conversation found with session ID x", False)):
            self.m.keep({"session": "s1"})
            self.m.core = mock.Mock()
            r = self.m._result({"cmd": "claude"}, self.turn, {"state": "idle", "problem": {"message": words}}, None, None, 60)
            self.assertEqual((r.outcome, self.m.session is not None), ("failed", kept), words)


class Words(unittest.TestCase):
    def test_which_agent_and_what_to_say_when_there_is_none(self):
        self.assertEqual(model.agent_of("claude")["id"], "claude")
        self.assertEqual(model.agent_of("antigravity")["id"], "agy", "by its other name too")
        with self.assertRaisesRegex(model.NoAgent, "cannot be closed"):
            model.agent_of("codex")
        with self.assertRaisesRegex(model.NoAgent, "'nobody' is no agent of the box .*claude"):
            model.agent_of("nobody")
        self.assertEqual(model.options("nobody")["secrets"], [])

    def test_the_words_of_a_limit_of_today_and_of_a_login_that_ended(self):
        for words in ("You've hit your session limit \u00b7 resets 3pm", "You've hit your usage limit", "You've hit your monthly spend limit", "API Error: 429"):
            self.assertEqual(model.error_class("the brain reported an error: " + words), "quota", words)
        self.assertEqual(model.error_class("the tab reported: usage limit"), "", "only the brain's own")
        self.assertEqual(model.died_words({"why": "SIGKILL"}), "the brain was killed (signal 9, KILL; the box may be out of memory)")
        self.assertEqual(model.died_words({"why": "3", "said": "boom"}), "the brain exited with status 3: boom")

    def test_the_profile_has_the_wall_unless_a_person_did_without(self):
        e = ss.Env()
        self.addCleanup(e.cleanup)
        a = model.agent_of("claude")
        p = model.profile(e.cfg(), a, "/x.sock", "/lib", base=e.env)
        self.assertEqual((p["kind"], p["disk"], p["env"], p["servers"][0]["args"][-1]), ("closed", "own", {}, "/x.sock"))
        self.assertEqual(p["servers"][0]["calls"], list(mcphost.CALLS))
        self.assertEqual(model.profile(e.cfg(), a, "/x.sock", "/lib", base=dict(e.env, SWARMBOX_SYSOP_SANDBOX="0"))["disk"], "open")


if __name__ == "__main__":
    unittest.main()
