#!/usr/bin/env python3
"""Usage (docs/usage.md): swarmbox-usage reads the agents' transcripts (Claude Code's projects, Codex's rollouts) and reports their
tokens and estimated cost per worktree and agent; GET /api/usage hands its JSON to Settings > Usage.

The transcripts are fixtures written into a temporary HOME; the gateway test runs the real createGateway() on 127.0.0.1:0 with a
fake HerdrClient and SWARMBOX_TEST_USAGE_BIN pointing at the real script. Nothing here reads the user's own transcripts.

Run: python3 tests/fast/test_usage.py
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

CLI = os.path.join(ROOT, "container", "scripts", "swarmbox-usage.py")


def claude_line(msg_id, ts, cwd, model="claude-opus-5-5", usage=None, branch="sb/wt-aaaa"):
    usage = usage or {"input_tokens": 1000, "output_tokens": 1000, "cache_read_input_tokens": 0, "cache_creation_input_tokens": 0}
    return json.dumps({"type": "assistant", "cwd": cwd, "gitBranch": branch, "sessionId": "s1", "timestamp": ts,
                       "message": {"id": msg_id, "model": model, "role": "assistant", "usage": usage}})


def codex_lines(cwd, totals):
    out = [json.dumps({"timestamp": "2026-12-01T00:00:00Z", "type": "session_meta", "payload": {"id": "cx1", "cwd": cwd}}),
           json.dumps({"timestamp": "2026-12-01T00:00:01Z", "type": "turn_context", "payload": {"cwd": cwd, "model": "gpt-x"}})]
    for ts, (inp, cached, out_) in totals:
        out.append(json.dumps({"timestamp": ts, "type": "event_msg", "payload": {"type": "token_count", "info": {
            "total_token_usage": {"input_tokens": inp, "cached_input_tokens": cached, "output_tokens": out_}}}}))
    return out


class UsageCli(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.mkdtemp(prefix="swarmbox-test-usage.")
        self.addCleanup(shutil.rmtree, self.home, True)
        self.wt = os.path.join(self.home, ".local", "share", "swarmbox", "worktrees", "shop", "sb-wt-aaaa")

    def write(self, rel, lines):
        path = os.path.join(self.home, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as f:
            f.write("\n".join(lines) + "\n")

    def run_cli(self, *args, code=0):
        env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": self.home}
        p = subprocess.run([sys.executable, CLI, *args], env=env, capture_output=True, text=True, timeout=30)
        self.assertEqual(p.returncode, code, p.stderr)
        return json.loads(p.stdout) if "--json" in args else p

    def test_claude_messages_count_once_and_cost_at_list_prices(self):
        cache = {"input_tokens": 0, "output_tokens": 0, "cache_read_input_tokens": 1_000_000,
                 "cache_creation_input_tokens": 1_000_000, "cache_creation": {"ephemeral_1h_input_tokens": 1_000_000}}
        self.write(".claude/projects/p/s1.jsonl", [
            claude_line("m1", "2026-12-01T00:00:00Z", self.wt),
            claude_line("m1", "2026-12-01T00:00:00Z", self.wt),                       # the same message, a second content block
            claude_line("m2", "2026-12-01T00:01:00Z", os.path.join(self.wt, "box"), usage=cache),
            claude_line("m3", "2026-12-01T00:02:00Z", self.wt, model="<synthetic>"),
        ])
        self.write(".claude/projects/p/s2.jsonl", [claude_line("m1", "2026-12-01T00:00:00Z", self.wt)])   # copied on resume
        data = self.run_cli("--json")
        self.assertEqual(len(data["rows"]), 1)
        row = data["rows"][0]
        self.assertEqual((row["worktree"], row["agent"], row["branch"]), ("shop/sb-wt-aaaa", "claude", "sb/wt-aaaa"))
        self.assertEqual(row["messages"], 2)
        self.assertEqual(row["tokens"], {"input": 1000, "output": 1000, "cache_read": 1_000_000, "cache_write": 1_000_000})
        # 1k in at $4 + 1k out at $20 + 1M cache read at $0.20 + 1M one-hour cache write at 2 x $4
        self.assertAlmostEqual(row["cost"], 0.004 + 0.02 + 0.2 + 8.0, places=4)

    def test_codex_counts_the_growth_of_its_total_and_has_no_price_unless_given(self):
        self.write(".codex/sessions/2026/12/01/rollout-x.jsonl", codex_lines(self.wt, [
            ("2026-12-01T00:00:02Z", (1000, 400, 50)),
            ("2026-12-01T00:00:03Z", (1000, 400, 50)),          # the same total again: nothing new
            ("2026-12-01T00:00:04Z", (3000, 1400, 150)),
        ]))
        row = self.run_cli("--json")["rows"][0]
        self.assertEqual(row["agent"], "codex")
        self.assertEqual(row["tokens"], {"input": 1600, "output": 150, "cache_read": 1400, "cache_write": 0})
        self.assertEqual((row["cost"], row["unpriced_tokens"]), (0, 3150))
        prices = os.path.join(self.home, "prices.json")
        with open(prices, "w") as f:
            json.dump({"gpt-x": {"input": 1, "output": 10, "cache_read": 0.1}}, f)
        row = self.run_cli("--json", "--prices", prices)["rows"][0]
        self.assertAlmostEqual(row["cost"], (1600 * 1 + 150 * 10 + 1400 * 0.1) / 1e6, places=6)
        self.assertEqual(row["unpriced_tokens"], 0)

    def test_since_and_grouping(self):
        self.write(".claude/projects/p/s1.jsonl", [claude_line("old", "2020-01-01T00:00:00Z", "/elsewhere", model="claude-sonnet-5-5")])
        # a session started in a folder inside a worktree counts for the worktree
        self.write(".claude/projects/q/s2.jsonl", [claude_line("new", "2999-01-01T00:00:00Z", os.path.join(self.wt, "box", "src"))])
        by_model = {r["model"]: r for r in self.run_cli("--json", "--by", "model")["rows"]}
        self.assertEqual(set(by_model), {"claude-opus-5-5", "claude-sonnet-5-5"})
        recent = self.run_cli("--json", "--since", "7d")["rows"]
        self.assertEqual([r["worktree"] for r in recent], ["shop/sb-wt-aaaa"])
        self.assertIn("TOTAL", self.run_cli("--since", "2019-06-01").stdout)
        self.assertIn("--since", self.run_cli("--since", "yesterday", code=2).stderr)

    def test_nothing_to_read(self):
        self.assertIn("No agent usage found", self.run_cli().stdout)
        self.assertEqual(self.run_cli("--json")["rows"], [])


HARNESS = r"""
import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import { createGateway } from SERVER_PATH;

class FakeHc extends EventEmitter {
  constructor() { super(); this.proc = {}; }
  listSnapshot() { return []; }
  async call() { return { terminals: [] }; }
  close() {}
}
const gw = createGateway({ hc: new FakeHc() });
await new Promise((resolve) => gw.server.listen(0, '127.0.0.1', resolve));
const base = `http://127.0.0.1:${gw.server.address().port}`;
const get = async (p) => { const r = await fetch(base + p); return { status: r.status, data: await r.json() }; };
try {
  if (process.env.MODE === 'absent') {
    assert.deepEqual((await get('/api/usage')).data, { available: false });
  } else {
    let r = await get('/api/usage?by=worktree');
    assert.equal(r.status, 200, JSON.stringify(r.data));
    assert.equal(r.data.available, true);
    assert.equal(r.data.by, 'worktree');
    assert.deepEqual(r.data.rows.map((x) => [x.worktree, x.agent]), [['shop/sb-wt-aaaa', 'claude']]);
    r = await get('/api/usage?by=model&since=7d');
    assert.equal(r.status, 200);
    assert.deepEqual(r.data.rows, []);
    assert.ok(r.data.since);
    for (const q of ['since=1y', 'by=session', 'since=7d;rm', 'by=--prices']) assert.equal((await get('/api/usage?' + q)).status, 400, q);
  }
  console.log('USAGE_WEB_OK');
} finally {
  gw.server.close();
  process.exit(0);
}
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class UsageGateway(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-usageweb.")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        web = os.path.join(self.tmp, "web")
        ws = os.path.join(web, "node_modules", "ws")
        os.makedirs(ws)
        stage_herdr_web(web)
        with open(os.path.join(ws, "package.json"), "w") as f:
            json.dump({"name": "ws", "type": "module", "main": "index.js"}, f)
        with open(os.path.join(ws, "index.js"), "w") as f:
            f.write("import { EventEmitter } from 'node:events';\n"
                    "export class WebSocketServer extends EventEmitter { constructor() { super(); this.clients = new Set(); } close() {} }\n")
        self.run_mjs = os.path.join(web, "run.mjs")
        with open(self.run_mjs, "w") as f:
            f.write(HARNESS.replace("SERVER_PATH", json.dumps(os.path.join(web, "server.mjs"))))
        self.home = os.path.join(self.tmp, "home")
        wt = os.path.join(self.home, ".local", "share", "swarmbox", "worktrees", "shop", "sb-wt-aaaa")
        path = os.path.join(self.home, ".claude", "projects", "p", "s1.jsonl")
        os.makedirs(os.path.dirname(path))
        with open(path, "w") as f:
            f.write(claude_line("m1", "2020-01-01T00:00:00Z", wt) + "\n")

    def gateway(self, usage_bin, mode):
        h = self.home
        env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": h, "XDG_CONFIG_HOME": os.path.join(h, ".config"),
               "XDG_DATA_HOME": os.path.join(h, ".local", "share"), "XDG_STATE_HOME": os.path.join(h, ".local", "state"),
               "SB_RUN_DIR": os.path.join(self.tmp, "run"), "SWARMBOX_TEST_USAGE_BIN": usage_bin, "MODE": mode}
        p = subprocess.run(["node", self.run_mjs], env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout, p.stderr))
        self.assertIn("USAGE_WEB_OK", p.stdout)

    def test_the_report_and_only_known_queries(self):
        self.gateway(CLI, "present")

    def test_an_image_without_the_command_says_so(self):
        self.gateway(os.path.join(self.tmp, "no-such-program"), "absent")


@unittest.skipUnless(shutil.which("node"), "node not installed")
class SettingsAmount(unittest.TestCase):
    """Settings > Usage leads with the tokens; the dollars follow as what they would cost at API prices, and only when priced."""

    def test_tokens_lead_and_the_dollars_are_an_equivalent_only_when_something_has_a_price(self):
        app = os.path.join(ROOT, "container", "web", "herdr", "public", "app")
        js = ("const m = await import('./settings-usage.js'); console.log(JSON.stringify(["
              "m.usageAmount({ total_tokens: 2.4e9, cost: 845.2 }),"
              "m.usageAmount({ total_tokens: 516000, cost: 0, unpriced_tokens: 516000 }),"
              "m.usageAmount({ total_tokens: 3e6, cost: 31.75, unpriced_tokens: 5 })]))")
        p = subprocess.run(["node", "--input-type=module", "-e", js], cwd=app, capture_output=True, text=True, timeout=30)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertEqual(json.loads(p.stdout), [{"tokens": "2.4B", "cost": "$845"}, {"tokens": "516.0k", "cost": ""},
                                                {"tokens": "3.0M", "cost": "$31.75+"}])

    def test_the_rows_go_by_tokens_most_first_keeping_the_reports_order_among_equals(self):
        app = os.path.join(ROOT, "container", "web", "herdr", "public", "app")
        js = ("const m = await import('./settings-usage.js'); console.log(JSON.stringify(m.byTokens(["
              "{ id: 'a', total_tokens: 10, cost: 9 }, { id: 'b', total_tokens: 30, cost: 1 }, { id: 'c', total_tokens: 10, cost: 5 }, { id: 'd' }"
              "]).map((r) => r.id)))")
        p = subprocess.run(["node", "--input-type=module", "-e", js], cwd=app, capture_output=True, text=True, timeout=30)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertEqual(json.loads(p.stdout), ["b", "a", "c", "d"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
