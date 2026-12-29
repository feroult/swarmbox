"""The agents a restart stopped (G33): saved while they work, said once after the restart, in the chat, Events and the next goal."""
import os
import sys
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import sysop_support as ss  # noqa: E402

from swarmbox_sysop import agentwatch, ipc, service  # noqa: E402


def row(tab, name, state, session=""):
    r = {"tab": tab, "name": name, "agent": "claude", "status": {"state": state, "app": "claude-code"}}
    if session:
        r["session"] = session
    return r


BEFORE = [row("t1", "g02", "working", session="p_a"), row("t2", "g03", "working"), row("t3", "g14", "blocked", session="p_c"),
          row("t4", "docs", "idle", session="p_d"), {"tab": "t5", "name": "shell", "cmd": "bash"}]


class FakeTabs:
    def __init__(self, rows):
        self.rows = rows

    def list_tabs(self):
        return list(self.rows)


class AgentWatchTest(unittest.TestCase):
    def setUp(self):
        self.e = ss.Env()
        self.addCleanup(self.e.cleanup)
        self.pth = self.e.paths.make()
        self.svc = service.Service(self.e.cfg(countdown=0), self.pth, log=lambda m: None)

    def events(self):
        return [x for x in ipc.read_jsonl(os.path.join(self.pth.state, "system_events.jsonl")) if x.get("kind") == "interrupted"]

    def start(self, rows):
        """One start of the sysop: the watch settles (no wait here), compares once, saves; then it stops."""
        w = agentwatch.AgentWatch(self.pth, self.svc.agents_interrupted, tabs=FakeTabs(rows), settle=0, every=60)
        before = (ipc.read_json(agentwatch.last_path(self.pth)) or {}).get("updated")
        w.start()
        self.addCleanup(w.stop)
        end = time.time() + 5
        while (ipc.read_json(agentwatch.last_path(self.pth)) or {}).get("updated") in (None, before) and time.time() < end:
            time.sleep(0.01)
        w.stop()
        return w

    def restart_box(self):
        os.remove(os.path.join(self.pth.run, "box.id"))     # the run folder is a tmpfs: a new box starts without it

    def test_a_box_restart_names_the_agents_it_stopped_once(self):
        self.start(BEFORE)
        self.restart_box()
        # g02 came back in another tab, fresh (idle), g03 is gone, g14 came back and works again, docs was idle before
        after = [row("t9", "g02", "idle", session="p_a"), row("t8", "g14", "working", session="p_c"), row("t7", "docs", "idle", session="p_d")]
        self.start(after)
        self.start(after)                                    # a second start says nothing again
        evs = self.events()
        self.assertEqual(len(evs), 1)
        self.assertEqual([(a["name"], a["tab"], a["gone"]) for a in evs[0]["agents"]], [("g02", "t9", False), ("g03", "t2", True)])
        self.assertTrue(evs[0]["box"])
        at = time.strftime("%H:%M", time.localtime(evs[0]["at"]))
        self.assertEqual(evs[0]["text"], "The box restarted at %s. g02 and g03 were working and stopped." % at)

    def test_a_tab_that_lived_through_a_sysop_restart_is_not_named(self):
        self.start(BEFORE)
        # the box ran on: g02 ended its turn by itself, g14 still waits, g03's tab closed
        self.start([row("t1", "g02", "done", session="p_a"), row("t3", "g14", "blocked", session="p_c")])
        evs = self.events()
        self.assertEqual([a["name"] for a in evs[0]["agents"]], ["g03"])
        self.assertFalse(evs[0]["box"])

    def test_nothing_is_said_when_no_agent_was_working(self):
        self.start([row("t1", "g02", "idle"), row("t2", "g03", "done")])
        self.restart_box()
        self.start([])
        self.assertEqual(self.events(), [])
        self.assertEqual(self.svc.memory_block().count("stopped"), 0)

    def test_the_next_goal_hears_the_list_once(self):
        self.svc.agents_interrupted([{"tab": "t9", "name": "g02", "agent": "claude", "gone": False},
                                     {"tab": "t2", "name": "g03", "agent": "claude", "gone": True}], True, time.time())
        first = self.svc.memory_block()
        self.assertIn("- g02 (tab t9, now idle)", first)
        self.assertIn("- g03 (its tab is gone)", first)
        self.assertNotIn("g02", self.svc.memory_block())

    def test_the_saved_list_keeps_the_working_agents_and_the_box(self):
        w = self.start(BEFORE)
        saved = ipc.read_json(agentwatch.last_path(self.pth))
        self.assertEqual(saved["box"], w.box)
        self.assertEqual([(a["name"], a["state"]) for a in saved["agents"]],
                         [("g02", "working"), ("g03", "working"), ("g14", "blocked"), ("docs", "idle")])


if __name__ == "__main__":
    unittest.main()
