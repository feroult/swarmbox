"""The main page's title (public/app/doc-title.js): "<active tab> · SwarmBox", led by "(n)" while n agents are blocked or in error,
never a path, and written at most once a second.

Real program: the ES module run directly under Node, with the real catalog (app/i18n.js, en-US off a page).
Run with: python3 -W error tests/fast/test_doc_title.py
"""
import json
import os
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

APP = os.path.join(ROOT, "container", "web", "herdr", "public", "app")

JS = r"""
import { docTitle, createDocTitle } from './doc-title.js';
import { t } from './i18n.js';
const readers = { tabState: (x) => x.state, tabName: (x) => x.name, isAgent: (x) => x.agent, tr: t };
const tab = (address, name, state, agent = true) => ({ address, name, state, agent });
const out = {};
const tabs = [tab('a', 'api-server', 'idle'), tab('b', 'web', 'blocked'), tab('c', 'db', 'error'), tab('d', 'sh', 'blocked', false)];
out.titles = [
  docTitle({ terminals: [tab('a', 'api-server', 'working')], activeId: 'a' }, readers),
  docTitle({ terminals: tabs, activeId: 'a' }, readers),
  docTitle({ terminals: [tab('a', '/home/agent/work/api/', 'idle')], activeId: 'a' }, readers),
  docTitle({ terminals: tabs, activeId: null }, readers),
  docTitle({ terminals: [], activeId: null }, readers),
];
// the throttle: a burst writes once at once and once at the end of the second, the latest state each time
let clock = 0;
const timers = [];
const doc = { title: '' };
const writes = [];
let cur = { terminals: [tab('a', 'one', 'idle')], activeId: 'a' };
const schedule = createDocTitle(() => cur, readers, { doc: new Proxy(doc, { set: (o, k, v) => { writes.push(v); o[k] = v; return true; } }),
  now: () => clock, setTimer: (fn, ms) => timers.push([fn, ms]) });
schedule();
clock = 200; cur = { terminals: [tab('a', 'two', 'idle')], activeId: 'a' }; schedule();
clock = 400; cur = { terminals: [tab('a', 'three', 'idle')], activeId: 'a' }; schedule();
out.waits = timers.map(([, ms]) => ms);
clock = 1000; timers.shift()[0]();
clock = 2500; schedule(); // nothing changed: nothing written
out.writes = writes;
console.log(JSON.stringify(out));
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class DocTitle(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        r = subprocess.run(["node", "--input-type=module", "-e", JS], cwd=APP, capture_output=True, text=True, timeout=30)
        if r.returncode != 0:
            raise AssertionError(r.stderr)
        cls.got = json.loads(r.stdout)

    def test_title_names_the_active_tab_and_counts_the_agents_that_need_you(self):
        # a shell that is blocked is not an agent waiting for you; a title that holds a path shows its last part
        self.assertEqual(self.got["titles"], ["api-server · SwarmBox", "(2) api-server · SwarmBox", "api · SwarmBox", "(2) SwarmBox",
                                              "SwarmBox"])

    def test_title_is_written_at_most_once_a_second(self):
        self.assertEqual(self.got["waits"], [800])
        self.assertEqual(self.got["writes"], ["one · SwarmBox", "three · SwarmBox"])


if __name__ == "__main__":
    unittest.main()
