#!/usr/bin/env python3
"""Usage (docs/usage.md): swarmbox-usage reads the agents' transcripts (Claude Code's projects, Codex's rollouts) and reports their
tokens and estimated cost per worktree and agent, with an hourly timeline; GET /api/usage hands its JSON to the usage page (/usage,
the Studio's Usage panel), whose reshaping of it (public/usage.js) is tested here too.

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


def claude_line(msg_id, ts, cwd, model="claude-opus-5-5", usage=None, branch="sb/wt-aaaa", session="s1"):
    usage = usage or {"input_tokens": 1000, "output_tokens": 1000, "cache_read_input_tokens": 0, "cache_creation_input_tokens": 0}
    return json.dumps({"type": "assistant", "cwd": cwd, "gitBranch": branch, "sessionId": session, "timestamp": ts,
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

    def by_model(self, lines):
        self.write(".claude/projects/p/s1.jsonl", lines)
        return {r["model"]: r for r in self.run_cli("--json", "--by", "model")["rows"]}

    def test_a_model_id_is_priced_exactly_with_a_date_or_context_tag_but_never_as_an_older_model_it_starts_like(self):
        u = {"input_tokens": 1_000_000, "output_tokens": 0, "cache_read_input_tokens": 1_000_000, "cache_creation_input_tokens": 0}
        rows = self.by_model([claude_line("a", "2026-12-01T00:00:00Z", self.wt, model="claude-sonnet-4-5-20250929", usage=u),
                              claude_line("b", "2026-12-01T00:00:00Z", self.wt, model="claude-opus-4-6[1m]", usage=u),
                              claude_line("c", "2026-12-01T00:00:00Z", self.wt, model="claude-fable-5-1", usage=u),
                              claude_line("d", "2026-12-01T00:00:00Z", self.wt, model="claude-opus-5-6", usage=u)])
        self.assertAlmostEqual(rows["claude-sonnet-4-5-20250929"]["cost"], 3 + 0.30, places=6)
        self.assertAlmostEqual(rows["claude-opus-4-6[1m]"]["cost"], 5 + 0.50, places=6)
        self.assertAlmostEqual(rows["claude-fable-5-1"]["cost"], 10 + 0.25, places=6)       # cache reads at 0.025x
        self.assertEqual((rows["claude-opus-5-6"]["cost"], rows["claude-opus-5-6"]["unpriced_tokens"]), (0, 2_000_000))

    def test_fast_mode_us_inference_a_long_haiku_prompt_and_web_searches_change_the_price(self):
        def line(i, model="claude-opus-5-5", session="s1", **extra):
            u = {"input_tokens": 1_000_000, "output_tokens": 0, "cache_read_input_tokens": 0, "cache_creation_input_tokens": 0, **extra}
            return claude_line(i, "2026-12-01T00:00:00Z", self.wt, model=model, usage=u, session=session)
        self.write(".claude/projects/p/s1.jsonl", [line("fast", speed="fast"), line("geo", inference_geo="us"),
                                                   line("web", server_tool_use={"web_search_requests": 3})])
        self.write(".claude/projects/p/s2.jsonl", [line("long", model="claude-haiku-5-5", session="s2", cache_read_input_tokens=1)])
        self.write(".claude/projects/p/s3.jsonl", [claude_line("short", "2026-12-01T00:00:00Z", self.wt, model="claude-haiku-5-5", session="s3", usage={
            "input_tokens": 100_000, "output_tokens": 0, "cache_read_input_tokens": 0, "cache_creation_input_tokens": 0})])
        rows = {r["session"]: r for r in self.run_cli("--json", "--by", "session")["rows"]}
        self.assertAlmostEqual(rows["s1"]["cost"], 4 * 2 + 4 * 1.1 + 4 + 0.03, places=6)
        self.assertAlmostEqual(rows["s1"]["cost_kinds"]["web_search"], 0.03, places=6)
        self.assertEqual(rows["s1"]["web_searches"], 3)
        self.assertAlmostEqual(rows["s2"]["cost"], 0.50, places=6)                 # over 100k: the higher prices
        self.assertAlmostEqual(rows["s3"]["cost"], 0.01, places=6)                           # 100k exactly: the base ones

    def test_the_cost_splits_by_kind_and_the_report_says_what_the_cache_saved_and_its_hit_rate(self):
        u = {"input_tokens": 1_000_000, "output_tokens": 1_000_000, "cache_read_input_tokens": 8_000_000,
             "cache_creation_input_tokens": 1_000_000, "cache_creation": {"ephemeral_1h_input_tokens": 1_000_000}}
        total = self.by_model([claude_line("a", "2026-12-01T00:00:00Z", self.wt, usage=u)])["claude-opus-5-5"]
        self.assertEqual({k: round(v, 6) for k, v in total["cost_kinds"].items()},
                         {"input": 4.0, "output": 20.0, "cache_read": 1.6, "cache_write": 8.0, "web_search": 0.0})
        self.assertAlmostEqual(total["cost"], sum(total["cost_kinds"].values()), places=6)
        self.assertAlmostEqual(total["cache_saved"], 8 * (4 - 0.20) - 1 * 4 * (2 - 1), places=6)   # reads at input price, less the write premium
        self.assertEqual(total["cache_hit"], 0.8)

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

    def test_the_timeline_sums_each_utc_hour_per_group_and_leaves_out_what_has_no_time(self):
        self.write(".claude/projects/p/s1.jsonl", [
            claude_line("a", "2026-12-01T10:05:00Z", self.wt),
            claude_line("b", "2026-12-01T10:55:00+02:00", self.wt, model="claude-sonnet-5-5"),   # 08:55 UTC
            claude_line("c", "2026-12-01T10:59:59Z", self.wt),
            claude_line("d", "", self.wt),
        ])
        data = self.run_cli("--json", "--timeline", "--by", "model")
        self.assertEqual([(p["t"], p["tokens"]) for p in data["timeline"]],
                         [("2026-12-01T08:00:00Z", {"claude-sonnet-5-5": 2000}), ("2026-12-01T10:00:00Z", {"claude-opus-5-5": 4000})])
        self.assertAlmostEqual(data["timeline"][1]["cost"]["claude-opus-5-5"], 2 * (0.004 + 0.02), places=6)
        self.assertEqual(data["total"]["total_tokens"], 8000)
        self.assertEqual(data["timeline"][1]["kinds"]["tokens"], {"input": 2000, "output": 2000})
        self.assertAlmostEqual(data["timeline"][1]["kinds"]["cost"]["output"], 2 * 0.02, places=6)
        self.assertNotIn("timeline", self.run_cli("--json"))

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
    assert.ok(Array.isArray(r.data.timeline), 'the page gets the timeline');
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


PUBLIC = os.path.join(ROOT, "container", "web", "herdr", "public")


def page_js(test, body):
    p = subprocess.run(["node", "--input-type=module", "-e", "const m = await import('./usage.js');\n" + body], cwd=PUBLIC,
                       capture_output=True, text=True, timeout=30, env={"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "TZ": "UTC"})
    test.assertEqual(p.returncode, 0, p.stderr)
    return json.loads(p.stdout)


@unittest.skipUnless(shutil.which("node"), "node not installed")
class UsagePage(unittest.TestCase):
    """public/usage.js: the numbers it shows and how it reshapes the report for its charts (the page itself is not drawn)."""

    def test_tokens_and_dollars_read_short_and_a_cost_without_a_price_is_a_dash(self):
        got = page_js(self, "console.log(JSON.stringify([m.formatTokens(5.51e9), m.formatTokens(516679), m.formatTokens(312), "
                            "m.formatCost({ cost: 1637.87 }), m.formatCost({ cost: 0, unpriced_tokens: 9 }), m.formatCost({ cost: 31.75, unpriced_tokens: 5 }),"
                            "m.formatDollars(0.004)]))")
        self.assertEqual(got, ["5.5B", "517k", "312", "$1,638", "—", "$31.75+", "<$0.01"])

    def test_the_worktree_rows_of_each_agent_add_up_and_past_five_groups_the_rest_is_other(self):
        got = page_js(self, r"""
const rows = [{ worktree: 'a', agent: 'claude', total_tokens: 10, cost: 1 }, { worktree: 'a', agent: 'codex', total_tokens: 5, cost: 0, unpriced_tokens: 5 },
  ...['b', 'c', 'd', 'e', 'f'].map((w, i) => ({ worktree: w, agent: 'claude', total_tokens: 9 - i, cost: 9 - i }))];
const totals = m.groupTotals(rows, 'worktree', 'tokens');
console.log(JSON.stringify({ first: totals[0], keys: m.chartGroups(totals), byCost: m.groupTotals(rows, 'worktree', 'cost').map((g) => g.key) }));
""")
        self.assertEqual(got["first"], {"key": "a", "total_tokens": 15, "cost": 1, "unpriced_tokens": 5})
        self.assertEqual(got["keys"], ["a", "b", "c", "d", "e", m_other()])
        self.assertEqual(got["byCost"], ["b", "c", "d", "e", "f", "a"])

    def test_a_group_keeps_its_color_while_it_is_on_screen(self):
        got = page_js(self, r"""
const memo = {};
const first = m.assignColors(['a', 'b', 'c'], memo);
const later = m.assignColors(['c', 'd', 'a', m.OTHER], memo);   // b dropped out, c now leads, d is new
console.log(JSON.stringify({ first, later, slots: m.SLOTS }));
""")
        s = got["slots"]
        self.assertEqual(got["first"], {"a": s[0], "b": s[1], "c": s[2]})
        self.assertEqual((got["later"]["a"], got["later"]["c"], got["later"]["d"]), (s[0], s[2], s[1]))
        self.assertNotIn(got["later"][m_other()], s)

    def test_the_columns_cover_the_whole_period_in_local_buckets_with_the_rest_folded_into_other(self):
        got = page_js(self, r"""
const now = Date.parse('2026-12-04T15:30:00Z');
const timeline = [{ t: '2026-11-28T09:00:00Z', tokens: { a: 5, z: 1 }, cost: { a: 0.5 } }, { t: '2026-12-04T14:00:00Z', tokens: { a: 2, b: 3 }, cost: {} },
  { t: '2026-11-01T00:00:00Z', tokens: { a: 100 }, cost: {} }];
const week = m.buildColumns(timeline, { since: '7d', measure: 'tokens', groups: ['a', 'b', m.OTHER], nowMs: now });
const day = m.buildColumns(timeline, { since: '24h', measure: 'cost', groups: ['a'], nowMs: now });
const all = m.buildColumns(timeline, { since: '', measure: 'tokens', groups: ['a', 'b', m.OTHER], nowMs: now });
console.log(JSON.stringify({ bucket: week.bucket, n: week.cols.length, first: week.cols[1], last: week.cols.at(-1),
  hours: day.cols.length, dayBucket: day.bucket, allN: all.cols.length, allFirst: all.cols[0].total, ticks: m.niceTicks(8.4e9) }));
""")
        self.assertEqual((got["bucket"], got["n"]), ("day", 8))          # Nov 27 (from 15:30) to Dec 4
        self.assertEqual(got["first"], {"start": 1795824000000, "values": {"a": 5, "b": 0, m_other(): 1}, "total": 6})   # Nov 28
        self.assertEqual(got["last"]["values"], {"a": 2, "b": 3, m_other(): 0})
        self.assertEqual((got["dayBucket"], got["hours"]), ("hour", 25))  # 15:00 yesterday (from 15:30) to 15:00 today
        self.assertEqual((got["allN"], got["allFirst"]), (34, 100))      # Nov 1 to Dec 4, from the first usage
        self.assertEqual(got["ticks"], [0, 2.5e9, 5e9, 7.5e9, 1e10])

    def test_by_kind_the_groups_are_the_kinds_of_the_total_and_the_columns_and_the_hit_rate_come_from_the_hours_kinds(self):
        got = page_js(self, r"""
const total = { tokens: { input: 10, output: 20, cache_read: 900, cache_write: 90 }, cost_kinds: { input: 1, output: 4, cache_read: 2, cache_write: 3, web_search: 0 } };
const now = Date.parse('2026-12-04T15:30:00Z');
const timeline = [{ t: '2026-12-04T10:00:00Z', tokens: { m: 1020 }, cost: { m: 10 },
  kinds: { tokens: { input: 10, output: 20, cache_read: 900, cache_write: 90 }, cost: { output: 4, cache_read: 2 } } }];
const cols = m.buildColumns(timeline, { since: '24h', measure: 'cost', groups: m.KINDS, nowMs: now, kinds: true }).cols;
const hit = m.cacheHitPoints(timeline, { since: '24h', nowMs: now }).points;
console.log(JSON.stringify({ tokens: m.groupTotals([], 'kind', 'tokens', total).map((g) => [g.key, g.total_tokens]),
  cost: m.groupTotals([], 'kind', 'cost', total).map((g) => [g.key, g.cost]), report: m.reportBy('kind'),
  col: cols.find((c) => c.total).values, hit: hit.filter((p) => p.hit !== null).map((p) => [p.hit, p.prompt]), empty: hit[0].hit,
  pct: [m.formatPct(0.9824), m.formatPct(0.004), m.formatPct(1), m.formatPct(null)] }));
""")
        self.assertEqual(got["tokens"], [["input", 10], ["output", 20], ["cache_read", 900], ["cache_write", 90]])
        self.assertEqual(got["cost"], [["input", 1], ["output", 4], ["cache_read", 2], ["cache_write", 3]])
        self.assertEqual(got["report"], "model")
        self.assertEqual(got["col"], {"input": 0, "output": 4, "cache_read": 2, "cache_write": 0})
        self.assertEqual(got["hit"], [[0.9, 1000]])
        self.assertIsNone(got["empty"])
        self.assertEqual(got["pct"], ["98.2%", "<1%", "100%", "—"])


def m_other():
    return "__other__"


if __name__ == "__main__":
    unittest.main(verbosity=2)
