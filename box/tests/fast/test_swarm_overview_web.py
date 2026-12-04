"""The swarm overview (container/web/herdr/swarm-overview.mjs, GET /api/swarm, the /swarm page): every agent's state, repository,
branch, last activity and time in state, and the attention queue of the ones that wait on a person.

One node run of buildSwarmOverview over a fixed snapshot (each test checks one rule of its answer), and one run of the real
createGateway() on 127.0.0.1:0 with a fake HerdrClient and a sentinel file, for the route and the page.

Run: python3 tests/fast/test_swarm_overview_web.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT, stage_herdr_web  # noqa: E402

WEB = os.path.join(ROOT, "container", "web", "herdr")
NODE = shutil.which("node")
NOW = 1_800_000_000_000  # ms

SNAPSHOT = {
    "active": "t2",
    "terminals": [
        {"address": "t1", "labels": {"swarmbox.title": "Fix login", "swarmbox.agent": "claude"},
         "status": {"state": "working", "msg": "Running tests"}, "status_ms": NOW - 90_000,
         "repo": {"name": "app", "branch": "sb/wt-1", "is_worktree": True}},
        # the tab says working, but the sentinel sees a dialog: blocked, with the dialog's question as the reason
        {"address": "t2", "labels": {"swarmbox.title": "Deploy", "swarmbox.agent": "codex"},
         "status": {"state": "working"}, "status_ms": NOW - 30_000, "repo": {"name": "infra", "branch": "main"}},
        {"address": "t3", "labels": {"swarmbox.title": "Old block", "swarmbox.agent": "claude"},
         "status": {"state": "blocked", "msg": "Allow rm?"}, "status_ms": NOW - 600_000},
        # no progress for a while: stalled, timed from the sentinel's `since`
        {"address": "t4", "labels": {"swarmbox.title": "Refactor"}, "status": {"state": "working"}, "status_ms": NOW - 900_000},
        {"address": "t5", "labels": {}, "status": None, "name": "shell-5"},
        # a finished turn is never raised to blocked by a stale dialog
        {"address": "t6", "labels": {"swarmbox.title": "Done one"}, "status": {"state": "done"}, "status_ms": NOW - 5_000},
        # the stuck detector flags it and the sysop does not: stalled too, timed from the detector's since_ms
        {"address": "t7", "labels": {"swarmbox.title": "Silent", "swarmbox.agent": "claude"}, "status": {"state": "working"},
         "status_ms": NOW - 1_200_000},
        "garbage",
    ],
    # t4: the sentinel's stall wins; t6: a finished tab is never raised
    "stuck": {"t7": {"since_ms": NOW - 1_200_000}, "t4": {"since_ms": NOW - 900_000}, "t6": {"since_ms": NOW - 5_000}},
    "sentinel": {
        "dialogs": {"t2": {"dialog_id": "d1", "title": "Run terraform apply?"}, "t6": {"dialog_id": "d2", "title": "stale"}},
        "stalled": {"t4": {"since": (NOW - 300_000) / 1000, "last_activity": "Reading files"}},
        "pulses": {"t1": {"label": "Editing auth.py", "at": (NOW - 2_000) / 1000}},
    },
    "summaries": {"t3": {"text": "Wants to delete build/"}},
}

UNIT = r"""
import { buildSwarmOverview } from %s;
process.stdout.write(JSON.stringify(buildSwarmOverview(%s, { now: %d })));
"""

GATEWAY = r"""
import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import { createGateway } from SERVER_PATH;

const terms = [{ address: 't1', state: 'live', labels: { 'swarmbox.title': 'Fix login' }, status: { state: 'working' }, status_ms: Date.now() }];
class FakeHc extends EventEmitter {
  constructor() { super(); this.proc = {}; this.terminals = new Map(); }
  listSnapshot() { return terms; }
  async call() { return { terminals: terms }; }
  close() {}
}
const gw = createGateway({ hc: new FakeHc() });
await new Promise((resolve) => gw.server.listen(0, '127.0.0.1', resolve));
const base = `http://127.0.0.1:${gw.server.address().port}`;
try {
  const r = await fetch(`${base}/api/swarm`);
  assert.equal(r.status, 200);
  const d = await r.json();
  assert.equal(d.total, 1);
  assert.equal(d.agents[0].state, 'blocked', 'the sentinel file is read');
  assert.deepEqual(d.attention.map((a) => a.reason), ['Allow it?']);
  const page = await fetch(`${base}/swarm`);
  assert.equal(page.status, 200);
  assert.match(await page.text(), /\/api\/swarm/);
  console.log('SWARM_WEB_OK');
} catch (e) {
  console.error(e);
  process.exitCode = 1;
} finally {
  gw.server.close();
  process.exit(process.exitCode || 0);
}
"""


@unittest.skipUnless(NODE, "node not installed")
class SwarmOverview(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        script = UNIT % (json.dumps("file://" + os.path.join(WEB, "swarm-overview.mjs")), json.dumps(SNAPSHOT), NOW)
        p = subprocess.run([NODE, "--input-type=module", "-e", script], capture_output=True, text=True, timeout=20,
                           env={"PATH": os.environ.get("PATH", "/usr/bin:/bin")})
        if p.returncode != 0:
            raise AssertionError(p.stderr)
        cls.out = json.loads(p.stdout)
        cls.by = {a["id"]: a for a in cls.out["agents"]}

    def test_each_live_tab_is_one_agent_and_garbage_is_skipped(self):
        self.assertEqual([a["id"] for a in self.out["agents"]], ["t1", "t2", "t3", "t4", "t5", "t6", "t7"])

    def test_an_agent_carries_its_repo_branch_and_time_in_state(self):
        a = self.by["t1"]
        self.assertEqual((a["agent"], a["repo"], a["branch"], a["worktree"]), ("claude", "app", "sb/wt-1", True))
        self.assertEqual(a["time_in_state_s"], 90)

    def test_the_last_activity_is_the_newest_pulse(self):
        self.assertEqual(self.by["t1"]["last_activity"], "Editing auth.py")
        self.assertEqual(self.by["t1"]["last_activity_ms"], NOW - 2_000)

    def test_a_dialog_raises_a_working_tab_to_blocked_but_not_a_finished_one(self):
        self.assertEqual(self.by["t2"]["state"], "blocked")
        self.assertEqual(self.by["t2"]["question"], "Run terraform apply?")
        self.assertEqual(self.by["t6"]["state"], "done")

    def test_a_stalled_tab_is_timed_from_the_sentinels_since(self):
        self.assertEqual(self.by["t4"]["state"], "stalled")
        self.assertEqual(self.by["t4"]["time_in_state_s"], 300)

    def test_a_working_tab_the_stuck_detector_flags_is_stalled_but_the_sentinel_and_a_final_state_win(self):
        self.assertEqual((self.by["t7"]["state"], self.by["t7"]["stuck"], self.by["t7"]["time_in_state_s"]), ("stalled", True, 1200))
        self.assertEqual((self.by["t4"]["stuck"], self.by["t4"]["time_in_state_s"]), (False, 300))
        self.assertEqual((self.by["t6"]["state"], self.by["t6"]["stuck"]), ("done", False))

    def test_a_tab_without_status_is_idle_with_no_time(self):
        self.assertEqual((self.by["t5"]["state"], self.by["t5"]["time_in_state_s"], self.by["t5"]["agent"]), ("idle", None, "shell"))

    def test_counts_add_up(self):
        self.assertEqual(self.out["counts"], {"working": 1, "blocked": 2, "stalled": 2, "idle": 1, "done": 1, "error": 0})

    def test_the_attention_queue_is_blocked_first_then_stalled_the_longest_waiting_first(self):
        q = self.out["attention"]
        self.assertEqual([a["id"] for a in q], ["t3", "t2", "t7", "t4"])
        self.assertEqual([a["reason"] for a in q], ["Allow rm?", "Run terraform apply?", None, "Reading files"])
        self.assertEqual([a["stuck"] for a in q], [False, False, True, False])


@unittest.skipUnless(NODE, "node not installed")
class SwarmGateway(unittest.TestCase):
    def test_the_route_reads_the_sentinel_and_the_page_is_served(self):
        tmp = tempfile.mkdtemp(prefix="swarmbox-test-swarm.")
        self.addCleanup(shutil.rmtree, tmp, True)
        web = os.path.join(tmp, "web")
        ws = os.path.join(web, "node_modules", "ws")
        os.makedirs(ws)
        stage_herdr_web(web)
        os.makedirs(os.path.join(web, "public"))
        shutil.copyfile(os.path.join(WEB, "public", "swarm.html"), os.path.join(web, "public", "swarm.html"))
        with open(os.path.join(ws, "package.json"), "w") as f:
            json.dump({"name": "ws", "type": "module", "main": "index.js"}, f)
        with open(os.path.join(ws, "index.js"), "w") as f:
            f.write("import { EventEmitter } from 'node:events';\n"
                    "export class WebSocketServer extends EventEmitter { constructor() { super(); this.clients = new Set(); } close() {} }\n")
        run_dir = os.path.join(tmp, "run")
        os.makedirs(os.path.join(run_dir, "sysop"))
        with open(os.path.join(run_dir, "sysop", "sentinel.json"), "w") as f:
            json.dump({"schema": 1, "dialogs": {"t1": {"dialog_id": "d", "title": "Allow it?"}}, "stalled": {}, "pulses": {}}, f)
        run = os.path.join(web, "run.mjs")
        with open(run, "w") as f:
            f.write(GATEWAY.replace("SERVER_PATH", json.dumps(os.path.join(web, "server.mjs"))))
        home = os.path.join(tmp, "home")
        env = {
            "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
            "HOME": home,
            "XDG_CONFIG_HOME": os.path.join(home, ".config"),
            "XDG_DATA_HOME": os.path.join(home, ".local", "share"),
            "XDG_STATE_HOME": os.path.join(home, ".local", "state"),
            "SB_RUN_DIR": run_dir,
        }
        p = subprocess.run([NODE, run], env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout, p.stderr))
        self.assertIn("SWARM_WEB_OK", p.stdout)


if __name__ == "__main__":
    unittest.main(verbosity=2)
