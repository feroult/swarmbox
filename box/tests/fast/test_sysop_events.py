"""Fast tests of the live log of a goal: what of the pages of a conversation is told to it (model._Turn: the text of say and done decoded while it is typed,
actions, thinking, denials), the partial-JSON reader, the single writer (seq, order across threads, the cap on deltas) and the filter of the MCP server's
events (events.py). No model.

Run: python3 tests/fast/test_sysop_events.py
"""
import json
import os
import shutil
import sys
import tempfile
import threading
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import sysop_support as ss  # noqa: E402,F401  (puts the sysop library on the path)

from swarmbox_sysop import events, model  # noqa: E402


def item(iid, type_, **k):
    return {"op": "item", "item": dict({"id": iid, "type": type_}, **k)}


def call(iid, name, status, given, output=None):
    return item(iid, "tool", name=name, status=status, input=given, output=output)


def more(iid, field, text):
    return {"op": "append", "item_id": iid, "field": field, "text": text}


class Told:
    """What a goal's log gets of the pages of a conversation (model._Turn)."""

    def __init__(self, *before):
        self.out, self.listeners = [], []
        self.turn = model._Turn(self, "/nowhere/done.json")
        self.turn.page({"conversation": {"items": list(before), "live": {"turn": False, "cost_usd": 0.5}}, "changes": []})
        self.turn.sent = True
        self.feed(item("u", "user", text="go"), {"op": "live", "live": {"turn": True, "cost_usd": 0.5}})

    def emit(self, type_, **fields):
        self.out.append((type_, fields))

    def feed(self, *changes):
        self.turn.page({"conversation": None, "changes": list(changes)})
        return self.out


class PartialJson(unittest.TestCase):
    def test_reads_the_value_so_far_and_waits_for_a_cut_escape(self):
        p = events.partial_json_string
        self.assertEqual(p('{"te', "text"), "")
        self.assertEqual(p('{"text": "Abrin', "text"), "Abrin")
        self.assertEqual(p('{"text":"a\\nb \\"c\\""}', "text"), 'a\nb "c"')
        self.assertEqual(p('{"text":"linha\\', "text"), "linha")
        self.assertEqual(p('{"text":"a\\u00e', "text"), "a")
        self.assertEqual(p('{"text":"a\\u00e7\\u00e3o"}', "text"), "ação")
        self.assertEqual(p('{"text":"x \\ud83d', "text"), "x ")
        self.assertEqual(p('{"text":"x \\ud83d\\ude80"}', "text"), "x \U0001F680")
        self.assertEqual(p('{"summary":"fim","text":"n"}', "summary"), "fim")


class TheOrder(unittest.TestCase):
    def test_no_piece_of_a_text_comes_after_the_whole(self):
        """in T3 each reply of the Sysop was there twice: the last piece of its writing came after `done`, and was taken for another reply"""
        with tempfile.TemporaryDirectory() as d:
            log = events.EventLog(os.path.join(d, "events.jsonl"))
            log.emit("reply.delta", block="A", text="Par")
            log.emit("call", id="A", fn="done", args={})
            log.emit("done", summary="Paris")
            log.emit("reply.delta", block="A", text="is")
            log.emit("say.delta", block="B", text="more")
            log.close()
            self.assertEqual([(e["seq"], e["type"]) for e in events.read(log.path)], [(1, "reply.delta"), (2, "call"), (3, "done"), (4, "say.delta")])


class Turn(unittest.TestCase):
    def test_a_say_streams_its_text_and_an_action_its_choice_then_its_arguments(self):
        t = Told(call("old", "mcp__sysop__say", "done", "{}")["item"])
        out = t.feed(call("A", "mcp__sysop__say", "writing", ""), more("A", "input", '{"text": "Olhando'), more("A", "input", ' as abas\\'), more("A", "input", 'n- t2"}'),
                     call("A", "mcp__sysop__say", "running", '{"text": "Olhando as abas\\n- t2"}'), call("A", "mcp__sysop__say", "done", '{"text": "Olhando as abas\\n- t2"}', "ok"),
                     call("B", "mcp__sysop__run", "writing", ""), more("B", "input", '{"tab": "t1", "comm'), call("B", "mcp__sysop__run", "running", '{"tab": "t1", "command": "pytest -q"}'),
                     call("X", "Bash", "running", "{}"))
        self.assertEqual(out, [
            ("action.start", {"block": "A", "fn": "say"}), ("say.delta", {"block": "A", "text": "Olhando"}), ("say.delta", {"block": "A", "text": " as abas"}),
            ("say.delta", {"block": "A", "text": "\n- t2"}), ("action.args", {"block": "A", "fn": "say", "args": {"text": "Olhando as abas\n- t2"}}),
            ("action.start", {"block": "B", "fn": "run"}), ("action.args", {"block": "B", "fn": "run", "args": {"tab": "t1", "command": "pytest -q"}}),
        ], "a tool that is not the sysop's is not shown, nor what was there before")

    def test_free_text_thinking_and_a_done_summary(self):
        t = Told()
        out = t.feed(item("h", "thought", text="", live=True), item("h", "thought", text="x", live=False), item("v", "text", text="", live=True), more("v", "text", "Vou "),
                     more("v", "text", "ver."), item("v", "text", text="Vou ver.", live=False), call("D", "mcp__sysop__done", "writing", ""),
                     more("D", "input", '{"summary": "Pron'), more("D", "input", 'to"}'), call("D", "mcp__sysop__done", "running", '{"summary": "Pronto"}'))
        self.assertEqual(out, [
            ("thinking", {"block": "h", "state": "started"}), ("thinking", {"block": "h", "state": "ended"}), ("text.delta", {"block": "v", "text": "Vou "}),
            ("text.delta", {"block": "v", "text": "ver."}), ("text", {"block": "v", "text": "Vou ver."}), ("action.start", {"block": "D", "fn": "done"}),
            ("reply.delta", {"block": "D", "text": "Pron"}), ("reply.delta", {"block": "D", "text": "to"}), ("action.args", {"block": "D", "fn": "done", "args": {"summary": "Pronto"}}),
        ])
        self.assertEqual(t.turn.last_text, "Vou ver.")

    def test_a_whole_conversation_told_again_repeats_nothing(self):
        """the core was away and came back: its journal began again"""
        t = Told()
        t.feed(item("v", "text", text="Vou ", live=True))
        t.turn.page({"conversation": {"items": [item("u", "user", text="go")["item"], item("v", "text", text="Vou ver.", live=False)["item"]], "live": {"turn": True, "cost_usd": 0.5}}, "changes": []})
        self.assertEqual(t.out, [("text.delta", {"block": "v", "text": "Vou "}), ("text.delta", {"block": "v", "text": "ver."}), ("text", {"block": "v", "text": "Vou ver."})])

    def test_a_refusal_an_error_and_the_cost_of_the_goal_alone(self):
        t = Told()
        out = t.feed(call("X", "Bash", "denied", "{}", "no"), call("Y", "schedule", "failed", "{}", "Error: No such tool available: schedule"),
                     item("n", "notice", level="error", code="agent_error", text="boom", args={}), item("m", "notice", level="info", code="said", text="well", args={}),
                     {"op": "live", "live": {"turn": False, "cost_usd": 0.51}})
        self.assertEqual(out, [("denied", {"fn": "Bash"})])
        self.assertEqual((t.turn.refused, t.turn.error, t.turn.cost(), t.turn.taken, t.turn.began), (["schedule"], "boom", 0.01, True, True))


class Log(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp(prefix="swarmbox-test-events.")
        self.addCleanup(shutil.rmtree, self.dir, True)
        self.path = os.path.join(self.dir, "events.jsonl")

    def test_one_writer_gives_one_order_across_threads(self):
        log = events.EventLog(self.path, clock=lambda: 5.0)
        seen = []
        log.listeners.append(seen.append)

        def burst(n):
            for i in range(200):
                log.emit("text.delta", block=n, text="x")
        ts = [threading.Thread(target=burst, args=(n,)) for n in range(4)]
        for t in ts:
            t.start()
        for t in ts:
            t.join()
        log.close()
        got = events.read(self.path)
        self.assertEqual([e["seq"] for e in got], list(range(1, 801)))
        self.assertEqual(len(seen), 800)
        self.assertEqual(oct(os.stat(self.path).st_mode & 0o777), "0o600")
        self.assertEqual([e["seq"] for e in events.read(self.path, since=798)], [799, 800])

    def test_past_the_cap_deltas_are_dropped_and_the_rest_is_kept(self):
        log = events.EventLog(self.path)
        log.MAX_BYTES = 300
        for _ in range(10):
            log.emit("text.delta", block="b", text="y" * 50)
        log.emit("state", state="done")
        log.close()
        got = events.read(self.path)
        self.assertLess(len([e for e in got if e["type"] == "text.delta"]), 10)
        self.assertEqual(got[-1]["type"], "state")


class McpEvents(unittest.TestCase):
    def test_only_known_types_and_fields_pass(self):
        self.assertEqual(events.mcp_event(json.dumps({"type": "call", "id": "toolu_1", "fn": "run", "args": {"command": "ls"}, "evil": 1})),
                         ("call", {"id": "toolu_1", "fn": "run", "args": {"command": "ls"}}))
        self.assertIsNone(events.mcp_event(json.dumps({"type": "state", "state": "done"})), "only the service writes states")
        self.assertIsNone(events.mcp_event("not json"))


if __name__ == "__main__":
    unittest.main()
