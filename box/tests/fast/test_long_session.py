"""A box that runs for weeks: what the Studio and the sysop keep for each tab and each goal follows what is live (100 come and go, the size is the live
count). What a block keeps of a program is in test_api_run.mjs, and a multiplexer that stays down in test_core_wire.mjs.

The Sysop panel (web/app/sysop-chat.js) over the small fake document of test_sysop_labels.py; the sysop's autoname.py and summary.py with fake
tabs, in a temporary folder.
Run with: python3 -W error tests/fast/test_long_session.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT, WEB  # noqa: E402
sys.path.append(os.path.join(WEB, "tests", "fast"))   # test_sysop_labels: the small page of the panel

STUDIO = WEB
SYSOP_LIB = os.path.join(ROOT, "container", "addons", "sysop", "lib")
if SYSOP_LIB not in sys.path:
    sys.path.insert(0, SYSOP_LIB)

from swarmbox_sysop import autoname, summary  # noqa: E402
from swarmbox_sysop import audit as auditmod  # noqa: E402
from swarmbox_sysop import paths as sysop_paths  # noqa: E402


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Panel(unittest.TestCase):
    def run_panel(self, script):
        r = subprocess.run(["node", "--input-type=module", "-e", script], cwd=os.path.join(STUDIO, "app"), capture_output=True,
                           text=True, timeout=60)
        self.assertEqual(r.returncode, 0, r.stderr)
        return json.loads(r.stdout.strip().splitlines()[-1])

    def test_live_goals_follow_the_running_ones(self):
        import test_sysop_labels as labels
        script = labels.DOM.replace("const chat = await import('./sysop-chat.js');",
                                    "await import('../sysoplive.js');\nconst chat = await import('./sysop-chat.js');")
        got = self.run_panel(script + r"""
const ev = (gid) => ({ gid, events: [{ seq: 1, type: 'action.start', block: 0, fn: 'read_tab',
  act: { fn: 'read_tab', args: { tab: 't1' } } }] });
for (let i = 0; i < 100; i++) chat.onSysopEvents(ev(`g${i}`));
const before = chat.liveMemory();
// the turns list three goals: two running and one that ended; the other 97 are not listed any more (a new conversation)
const turn = (id, running) => ({ id, source: 'web', prompt: 'p', state: running ? 'running' : 'done', running, started: now - 1000,
  ended: running ? 0 : now, actions: [], notes: [], reply: '' });
const snap = { up: true, bus: 'connected', settings: {}, turns: [turn('g97', false), turn('g98', true), turn('g99', true)] };
state.sysopRunning = true;
chat.renderSysopFeed(snap);
const once = chat.liveMemory();
now += 600;
chat.renderSysopFeed(snap);
console.log(JSON.stringify({ before, once, after: chat.liveMemory() }));
process.exit(0);
""")
        self.assertEqual(got["before"], {"goals": 100, "acts": 100})
        self.assertEqual(got["once"]["goals"], 99, "an unlisted goal waits one snapshot (its turn may not be listed yet)")
        self.assertEqual(got["after"], {"goals": 2, "acts": 2})


class FakeTabs:
    def __init__(self, tabs):
        self.tabs = tabs

    def list_tabs(self):
        return [dict(t) for t in self.tabs]

    def screen(self, tab, lines=None):
        return {"tab": tab, "pane": tab, "text": "Ran pytest -q: 140 passed, 2 failed (test_retry_deadline) after 41s.\n"}


class Sysop(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-longsession.")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.env = {"HOME": self.tmp, "SB_RUN_DIR": os.path.join(self.tmp, "run"), "SB_STATE_DIR": os.path.join(self.tmp, "state")}
        self.paths = sysop_paths.Paths(self.env).make()
        self.now = 10000.0
        self.audit = auditmod.Audit(self.paths.audit, clock=lambda: self.now)
        self.live = [{"tab": "a%d" % i, "name": "api", "cmd": "claude"} for i in range(3)]
        self.tabs = FakeTabs(list(self.live))

    @staticmethod
    def turn(tab):
        return {"event": "status", "tab": tab, "cwd": "/w/" + tab, "agent": "claude", "state": "done"}

    def test_autoname_forgets_closed_tabs(self):
        namer = autoname.AutoNamer(None, self.paths, audit=self.audit, tabs=self.tabs, namer=lambda *a, **k: "KEEP",
                                   clock=lambda: self.now, log=lambda m: None, requests=lambda a, c: [])
        for i in range(100):
            self.tabs.tabs = self.live + [{"tab": "t%d" % i, "name": "x", "cmd": "claude"}]
            namer.handle_event(self.turn("t%d" % i))
            self.now += 1
        self.tabs.tabs = list(self.live)
        for t in self.live:
            namer.handle_event(self.turn(t["tab"]))
        self.assertEqual(sorted(namer._tab_state), ["a0", "a1", "a2"])

    def test_summary_forgets_closed_tabs_and_keeps_the_sysops_own(self):
        s = summary.Summarizer(None, self.paths, setting="auto", audit=self.audit, tabs=self.tabs,
                               reader=lambda inp: '{"text": "Ran the tests.", "attention": "none"}', clock=lambda: self.now,
                               log=lambda m: None, env=self.env, requests=lambda a, c: [])
        os.makedirs(os.path.dirname(self.paths.watching), exist_ok=True)
        with open(self.paths.watching, "w") as f:
            json.dump({"until": self.now + 10 ** 6}, f)
        self.tabs.tabs = self.live + [{"tab": "s1", "name": "sysop", "role": "sysop"}]
        for i in range(100):                       # each tab is gone by the time its summary is due
            s.handle_event(self.turn("t%d" % i))
            s.evaluate("t%d" % i, "done", self.turn("t%d" % i))
        s.evaluate("s1", "turn", {"tab": "s1"})
        for t in self.live:
            s.handle_event(self.turn(t["tab"]))
            self.now += 1000
            s.evaluate(t["tab"], "turn", self.turn(t["tab"]))
        self.assertEqual(sorted(s._tabs), ["a0", "a1", "a2", "s1"])
        self.assertEqual(s._unlisted, {"s1"})


if __name__ == "__main__":
    unittest.main()
