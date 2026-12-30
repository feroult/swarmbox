"""The groups `session` and `event` of the command of the box, against the real core and Chat engine: what an agent does with another one.

Run: python3 tests/fast/test_command_session.py
"""
import json
import os
import shutil
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from command_support import OneBox  # noqa: E402
from core_support import CoreWorld  # noqa: E402
from waiting import wait_until  # noqa: E402


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Sessions(OneBox, unittest.TestCase):
    WORLD = CoreWorld

    def test_an_agent_opens_another_talks_to_it_answers_it_and_closes_it(self):
        work = self.world.dir + "/work"
        made = self.ok("session", "open", "--agent", "demo", "--chat", "--in", work, "--title", "The api", "--json")
        self.assertEqual([made["title"], made["view"], made["folder"]["path"]], ["The api", "chat", work[1:]])
        self.assertIn("again", self.ok("session", "send", "The api", "say", "again", "--wait"))
        self.assertIn("again", self.ok("session", "history", "The api"))
        self.assertEqual(self.ok("session", "asked", "The api"), "say again")
        # it asks: who waits is told, and an option is chosen by its number or its words
        self.assertIn("it asks", self.ok("session", "send", made["id"], "ask", "--wait"))
        self.assertIn("1. Allow", self.ok("session", "screen", "the api"))
        self.assertEqual(self.cli("session", "answer", "The api", "maybe")[0], 2)
        self.assertEqual(self.ok("session", "answer", "The api", "1"), "answered")
        # (the core may still give the session as it was before the answer: then `wait` ends at once with what it asked)
        self.assertTrue(wait_until(lambda: self.ok("session", "wait", "The api", "--max", "15") == "idle", 15))
        self.no("nothing_asked", "session", "answer", "The api", "1")
        # it is found by what is on the screen too, and by where the command runs
        tab = next(line.split()[0] for line in self.ok("session", "list").splitlines() if "The api" in line)
        self.assertEqual(self.ok("session", "show", "--json", HC_TERMINAL_ID=tab)["id"], made["id"])
        self.assertEqual(self.ok("session", "rename", tab, "The till"), "The till")
        self.no("named_by_a_person", "session", "rename", tab, "Other", "--by-program")
        self.assertEqual(self.ok("session", "close", "The till"), "closed")
        self.no("not_found", "session", "show", "The till")

    def test_a_shell_takes_a_command_and_keys_and_the_text_comes_from_standard_input(self):
        self.assertTrue(wait_until(lambda: self.ok("session", "list"), 10))
        self.assertEqual(self.ok("session", "send", "t1", "-", stdin="ls -la\n"), "sent")
        self.assertEqual(self.ok("session", "keys", "t1", "{C-c}"), "typed")
        self.world.ft.load()
        self.assertIn("ls -la", json.dumps(self.world.ft.state))
        self.assertEqual(self.cli("session", "send")[0], 2)
        self.assertEqual(self.cli("session", "show")[0], 2)

    def test_events_are_told_from_the_last_one_seen(self):
        made = self.ok("session", "open", "--in", self.world.dir + "/work", "--json")["id"]
        first = self.cli("event", "--json")[1].splitlines()
        self.assertIn(["session.opened", made], [[e["type"], e["session_id"]] for e in map(json.loads, first)])
        self.ok("session", "close", made)
        after = [json.loads(e) for e in self.cli("event", "list", "--after", json.loads(first[-1])["cursor"], "--type", "session", "--json")[1].splitlines()]
        self.assertTrue(all(e["type"].startswith("session.") for e in after))
        self.assertIn(["session.closed", made], [[e["type"], e["session_id"]] for e in after])
        self.assertNotIn(["session.opened", made], [[e["type"], e["session_id"]] for e in after])


if __name__ == "__main__":
    unittest.main(verbosity=2)
