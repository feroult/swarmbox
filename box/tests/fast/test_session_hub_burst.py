"""The Studio's event hub (container/web/herdr/session-hub.mjs) under a burst of hc events: the pages get one snapshot per burst (a
trailing timer, with a maximum wait for a steady stream), never one that equals the last, while the bus still hears every event.

Real program: the hub's module under Node, with a fake hc (an EventEmitter), a fake page socket that counts what it is sent, and a
fake `swarmbox-bus` (SWARMBOX_TEST_BUS_BIN) that appends each published tab event to a file. HOME, XDG_*, SB_RUN_DIR and SB_BUS_SOCKET
are a temporary folder, so nothing reaches a live box.
Run with: python3 -W error tests/fast/test_session_hub_burst.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

HUB = os.path.join(ROOT, "container", "web", "herdr", "session-hub.mjs")

SETUP = r"""
import fs from 'node:fs';
import { EventEmitter } from 'node:events';
import { createSessionHub } from %s;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const cwd = process.env.HOME;
// five plain shells (no agent: nothing to pin), each with a status that the events change
const terminals = Array.from({ length: 5 }, (_, i) => ({
  address: `t${i + 1}`, name: `s${i + 1}`, cwd, state: 'live', argv: ['bash'], labels: {},
  status: { state: 'working', progress: 0, msg: 'start' },
}));
class FakeHc extends EventEmitter {
  listSnapshot() { return terminals; }
  async call() { return {}; }
}
const hc = new FakeHc();
const sent = [];
const page = { readyState: 1, send: (raw) => sent.push(JSON.parse(raw)) };
const worktreeHub = {
  pendingWorktreesFor: () => [], buildRepoStatusesSnapshot: () => ({}), refreshPendingWorktrees() {}, refreshAllRepoStatuses() {},
  onAgentTurnEnded: async () => {},
};
const hub = createSessionHub({ hc, eventClients: new Set([page]), worktreeHub, options: { sysopPollMs: 600000, liveFallbackMs: 600000 } });
// one hc event: tab addr's status moves to n, and its turn ends (a turn is always told to the bus)
const tick = (addr, n) => {
  const t = terminals.find((x) => x.address === addr);
  t.status = { ...t.status, progress: n %% 100, msg: `step ${n}` };
  hc.emit('hc-event', { event: { type: 'turn', terminal: addr } });
};
const busLines = () => {
  try { return fs.readFileSync(process.env.BUS_LOG, 'utf8').split('\n').filter(Boolean).map((l) => JSON.parse(l)); } catch (_) { return []; }
};
const strip = ({ type, event, ...rest }) => rest;
""" % json.dumps(HUB)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Burst(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="sb-hub-")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "LANG": "C.UTF-8"}
        for k, sub in (("HOME", "home"), ("XDG_CONFIG_HOME", "config"), ("XDG_DATA_HOME", "data"), ("XDG_STATE_HOME", "state"),
                       ("XDG_CACHE_HOME", "cache"), ("XDG_RUNTIME_DIR", "rt"), ("SB_RUN_DIR", "run")):
            env[k] = os.path.join(self.tmp, sub)
            os.makedirs(env[k])
        env["SB_BUS_SOCKET"] = os.path.join(env["SB_RUN_DIR"], "bus.sock")
        env["BUS_LOG"] = os.path.join(self.tmp, "bus.log")
        bus = os.path.join(self.tmp, "fake-bus")
        with open(bus, "w") as f:
            f.write('#!/bin/sh\n# swarmbox-bus pub ... -: one published event per line\ncat >> "$BUS_LOG"\n')
        os.chmod(bus, 0o755)
        env["SWARMBOX_TEST_BUS_BIN"] = bus
        self.env = env

    def node(self, body):
        script = SETUP + body + "\nhub.stop();\nprocess.exit(0);\n"
        r = subprocess.run(["node", "--input-type=module", "-e", script], cwd=self.tmp, env=self.env, capture_output=True, text=True,
                           timeout=30)
        self.assertEqual(r.returncode, 0, r.stderr)
        return json.loads(r.stdout.strip().splitlines()[-1])

    def test_fifty_events_in_20ms_are_one_snapshot_and_fifty_bus_events_and_an_unchanged_one_is_not_sent(self):
        got = self.node(r"""
const t0 = Date.now();
for (let n = 1; n <= 50; n += 1) {
  tick(`t${(n % 5) + 1}`, n);
  if (n % 10 === 0) await sleep(2);   // a burst over a few event-loop turns, as the hc socket delivers it
}
const spent = Date.now() - t0;
await sleep(400);
const afterBurst = sent.length;
const last = sent[sent.length - 1];
hc.emit('hc-event', { event: { type: 'turn', terminal: 't1' } });   // nothing changed
await sleep(400);
await until(() => busLines().length >= 51);
async function until(ok) { for (let i = 0; i < 100 && !ok(); i += 1) await sleep(20); }
const bus = busLines();
console.log(JSON.stringify({
  spent, afterBurst, afterSame: sent.length, same: JSON.stringify(strip(last)) === JSON.stringify(strip(hub.buildSnapshot())),
  bus: bus.length, firstBus: bus.find((e) => e.tab === 't2'),
  busTabs: bus.slice(0, 50).map((e) => e.tab).join(','),
}));
""")
        self.assertGreaterEqual(got["afterBurst"], 1)
        self.assertLessEqual(got["afterBurst"], 2, "50 events in %d ms" % got["spent"])
        self.assertTrue(got["same"], "the last snapshot sent is the final state")
        self.assertEqual(got["afterSame"], got["afterBurst"], "a snapshot equal to the last one is not sent")
        self.assertEqual(got["bus"], 51, "one bus event per hc event")
        # every event reaches the bus; each one is its own `swarmbox-bus pub` process, so their order is not promised
        self.assertEqual(sorted(got["busTabs"].split(",")), sorted("t%d" % ((n % 5) + 1) for n in range(1, 51)))
        self.assertEqual(got["firstBus"], {"event": "turn", "tab": "t2", "cwd": got["firstBus"]["cwd"], "agent": "shell",
                                           "state": "working", "title": "", "title_source": ""})

    def test_a_steady_stream_still_sends_a_snapshot_within_the_maximum_wait(self):
        got = self.node(r"""
const t0 = Date.now();
const at = [];
const seen = () => { while (at.length < sent.length) at.push(Date.now() - t0); };
for (let n = 1; Date.now() - t0 < 1300; n += 1) { tick('t1', n); await sleep(20); seen(); }
console.log(JSON.stringify({ at }));
""")
        at = got["at"]
        # the hub's maximum wait is 250 ms (BURST_MAX_MS): the bounds leave a slow machine its delay, and still fail a hub that sends
        # nothing until the stream (1300 ms here) stops
        self.assertGreaterEqual(len(at), 3, at)
        self.assertLessEqual(at[0], 600, at)
        self.assertLessEqual(max(b - a for a, b in zip(at, at[1:])), 600, at)


if __name__ == "__main__":
    unittest.main()
