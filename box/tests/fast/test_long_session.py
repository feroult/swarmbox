"""A box that runs for weeks: what the Studio and the sysop keep per tab, per repository and per goal follows what is live (100 come and
go, the size is the live count), a command's output is kept to its last 256 KB, and a herdr-core that stays down writes a few log lines.

Real programs: the gateway's modules under Node (sysop-store.mjs runCommandEnv, worktree-ops.mjs, session-hub.mjs, hc-client.mjs) with
fakes for hc, the worktree script and the bus; the Sysop panel (public/app/sysop-chat.js) over the small fake document of
test_sysop_labels.py; the sysop's autoname.py and summary.py with fake tabs. HOME, XDG_*, SB_RUN_DIR and SB_BUS_SOCKET are a temporary
folder (helpers.isolated_child_env), so nothing reaches a live box.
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
from helpers import ROOT, isolated_child_env  # noqa: E402

WEB = os.path.join(ROOT, "container", "web", "herdr")
SYSOP_LIB = os.path.join(ROOT, "container", "addons", "sysop", "lib")
if SYSOP_LIB not in sys.path:
    sys.path.insert(0, SYSOP_LIB)

from swarmbox_sysop import autoname, summary  # noqa: E402
from swarmbox_sysop import audit as auditmod  # noqa: E402
from swarmbox_sysop import paths as sysop_paths  # noqa: E402


def mod(name):
    return json.dumps(os.path.join(WEB, name))


UNTIL = r"""
const until = async (ok, ms = 10000) => {
  const end = performance.now() + ms;
  while (!ok()) {
    if (performance.now() > end) throw new Error('timed out');
    await new Promise((r) => setTimeout(r, 5));
  }
};
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Gateway(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-longsession.")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.env = isolated_child_env(self.tmp)
        bus = os.path.join(self.tmp, "fake-bus")
        with open(bus, "w") as f:
            f.write("#!/bin/sh\ncat > /dev/null\n")
        os.chmod(bus, 0o755)
        self.env["SWARMBOX_TEST_BUS_BIN"] = bus

    def node(self, script, cwd=WEB):
        r = subprocess.run(["node", "--input-type=module", "-e", script], cwd=cwd, env=self.env, capture_output=True, text=True,
                           timeout=60)
        self.assertEqual(r.returncode, 0, r.stderr)
        return json.loads(r.stdout.strip().splitlines()[-1])

    def test_a_command_keeps_the_last_256_kb_of_50_mb_while_its_reader_sees_every_byte(self):
        noisy = os.path.join(self.tmp, "noisy")
        with open(noisy, "w") as f:
            f.write("#!/bin/sh\nhead -c 52428800 /dev/zero | tr '\\0' 'x' >&2\nprintf 'END' >&2\necho done\n")
        os.chmod(noisy, 0o755)
        got = self.node(r"""
import { getEventListeners } from 'node:events';
import { runCommandEnv, OUTPUT_TAIL } from %s;
let seen = 0;
const ac = new AbortController();
const r = await runCommandEnv(%s, [], process.env, 60000, null, (c) => { seen += c.length; }, ac.signal);
console.log(JSON.stringify({ ok: r.ok, cut: r.cut, stdout: r.stdout, len: r.stderr.length, end: r.stderr.endsWith('xEND'), seen,
  tail: OUTPUT_TAIL, listeners: getEventListeners(ac.signal, 'abort').length }));
""" % (mod("sysop-store.mjs"), json.dumps(noisy)))
        self.assertEqual((got["ok"], got["cut"], got["stdout"]), (True, True, "done"))
        self.assertLessEqual(got["len"], got["tail"])
        self.assertTrue(got["end"], "the end of the output is what is kept")
        self.assertEqual(got["seen"], 52428800 + 3)
        self.assertEqual(got["listeners"], 0, "the abort listener goes with the process")

    def test_repositories_no_longer_seen_leave_the_status_and_job_maps_unless_a_job_runs(self):
        got = self.node(UNTIL + r"""
import { createWorktreeHub } from %s;
const hub = createWorktreeHub({
  hc: { listSnapshot: () => [] }, runWt: async (args) => ({ repo_root: args[1], branch: 'main' }), eventClients: new Set(),
  broadcast() {}, buildSnapshot: () => ({}), typePrompt: async () => {},
});
const size = () => Object.keys(hub.buildRepoStatusesSnapshot([])).length;
const pins = (n) => Array.from({ length: n }, (_, i) => ({ worktree: { repo: `/r/${i}` } }));
hub.refreshAllRepoStatuses([], pins(100));
await until(() => size() === 100);
hub.verifyJobs.set('/r/50', { state: 'running' });     // a check still running for a repository that goes
hub.verifyJobs.set('/r/60', { state: 'passed' });      // a finished one
hub.refreshAllRepoStatuses([], pins(3));
await until(() => size() < 100);
const kept = Object.keys(hub.buildRepoStatusesSnapshot([])).sort();
console.log(JSON.stringify({ kept, jobs: [...hub.verifyJobs.keys()] }));
""" % mod("worktree-ops.mjs"))
        self.assertEqual(got["kept"], ["/r/0", "/r/1", "/r/2", "/r/50"])
        self.assertEqual(got["jobs"], ["/r/50"])

    def test_the_last_cwd_and_state_of_closed_tabs_are_dropped(self):
        got = self.node(r"""
import { EventEmitter } from 'node:events';
import { createSessionHub } from %s;
let terminals = Array.from({ length: 100 }, (_, i) => ({
  address: `t${i}`, name: `s${i}`, cwd: `/w/${i}`, state: 'live', argv: ['bash'], labels: {}, status: { state: 'working' },
}));
class FakeHc extends EventEmitter { listSnapshot() { return terminals; } async call() { return {}; } }
const hc = new FakeHc();
const worktreeHub = {
  pendingWorktreesFor: () => [], buildRepoStatusesSnapshot: () => ({}), refreshPendingWorktrees() {}, refreshAllRepoStatuses() {},
  onAgentTurnEnded: async () => {},
};
const hub = createSessionHub({ hc, worktreeHub, options: { sysopPollMs: 600000, liveFallbackMs: 600000 } });
hc.emit('snapshot');
for (const t of terminals) hc.emit('hc-event', { event: { type: 'status', terminal: t.address } });
const before = hub.tabMemory();
terminals = terminals.slice(0, 3);
hc.emit('snapshot');
const after = hub.tabMemory();
hub.stop();
console.log(JSON.stringify({ before, after }));
""" % mod("session-hub.mjs"), cwd=self.tmp)
        self.assertEqual((got["before"]["cwd"], got["before"]["state"]), (100, 100))
        self.assertEqual((got["after"]["cwd"], got["after"]["state"]), (3, 3))
        self.assertLessEqual(got["after"]["mtime"], 3)

    def test_a_core_that_stays_down_for_100_tries_writes_at_most_three_lines(self):
        down = os.path.join(self.tmp, "hc-down")
        with open(down, "w") as f:
            f.write("#!/bin/sh\nexit 1\n")
        os.chmod(down, 0o755)
        got = self.node(UNTIL + r"""
import { HerdrClient } from %s;
let now = Date.now();
const lines = [];
console.error = (...a) => lines.push(a.join(' '));
const c = new HerdrClient(%s, { reconnectMs: 1, helloTimeoutMs: 60000 });
// the next try comes at once; the fake clock moves a second per try (100 tries: a minute and 40 s)
const realSetTimeout = globalThis.setTimeout;
globalThis.setTimeout = (fn, ms, ...a) => (ms <= 3000 ? realSetTimeout(fn, 0, ...a) : realSetTimeout(fn, ms, ...a));
let tries = 0;
const lost = c._lost.bind(c);
c._lost = (p, e) => {
  if (!p.lost) { tries += 1; now += 1000; }
  lost(p, e);
  if (tries >= 100) c.close();
};
Date.now = () => now;
c.start().catch(() => {});
await until(() => tries >= 100, 30000);
console.log(JSON.stringify({ tries, lines }));
process.exit(0);
""" % (mod("hc-client.mjs"), json.dumps(down)))
        self.assertGreaterEqual(got["tries"], 100)
        self.assertLessEqual(len(got["lines"]), 3, got["lines"])
        self.assertIn("lost the link to herdr-core", got["lines"][0])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Panel(unittest.TestCase):
    def run_panel(self, script):
        r = subprocess.run(["node", "--input-type=module", "-e", script], cwd=os.path.join(WEB, "public", "app"), capture_output=True,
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
        return {"body": {"event": "turn", "tab": tab, "cwd": "/w/" + tab, "agent": "claude", "state": "done"}}

    def test_autoname_forgets_closed_tabs(self):
        namer = autoname.AutoNamer(bus=None, paths=self.paths, audit=self.audit, tabs=self.tabs, namer=lambda *a, **k: "KEEP",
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
            s.evaluate("t%d" % i, "turn", self.turn("t%d" % i)["body"])
        s.evaluate("s1", "turn", {"tab": "s1"})
        for t in self.live:
            s.handle_event(self.turn(t["tab"]))
            self.now += 1000
            s.evaluate(t["tab"], "turn", self.turn(t["tab"])["body"])
        self.assertEqual(sorted(s._tabs), ["a0", "a1", "a2", "s1"])
        self.assertEqual(s._unlisted, {"s1"})


if __name__ == "__main__":
    unittest.main()
