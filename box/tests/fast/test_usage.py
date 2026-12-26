#!/usr/bin/env python3
"""Usage (docs/usage.md): swarmbox-usage copies what the agents' usage adapters read from their transcripts (Claude Code's projects,
Codex's rollouts, agy's conversations, OpenCode's database) into its ledger and reports their tokens and estimated cost per worktree
and agent, with an hourly timeline; GET /api/usage hands its JSON to the usage page (/usage, the Studio's Usage panel), whose
reshaping of it (public/usage.js) is tested here too.

The transcripts are fixtures written into a temporary HOME; the gateway test runs the real createGateway() on 127.0.0.1:0 with a
fake HerdrClient and SWARMBOX_TEST_USAGE_BIN pointing at the real script. Nothing here reads the user's own transcripts.

Run: python3 tests/fast/test_usage.py
"""
import http.server
import json
import os
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import threading
import unittest
import urllib.parse
from datetime import datetime, timedelta, timezone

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


def varint(n):
    out = bytearray()
    while True:
        b, n = n & 0x7F, n >> 7
        out.append(b | (0x80 if n else 0))
        if not n:
            return bytes(out)


def pb(*fields):
    """A protobuf message of (field number, value) pairs: an int is a varint, bytes or str a length-delimited field."""
    out = b""
    for num, v in fields:
        if isinstance(v, int):
            out += varint(num << 3) + varint(v)
        else:
            v = v.encode() if isinstance(v, str) else v
            out += varint(num << 3 | 2) + varint(len(v)) + v
    return out


def agy_conversation(path, workspaces, model, responses):
    """An agy conversation database (the tables and fields swarmbox reads): workspaces [(folder, branch, in a repository)], the
    generator's model name, responses [(seconds, input, output, cache read, thinking)] as steps of type 15 among others."""
    con = sqlite3.connect(path)
    con.executescript("CREATE TABLE steps (idx INTEGER, step_type INTEGER, metadata BLOB);"
                      "CREATE TABLE gen_metadata (idx INTEGER, data BLOB); CREATE TABLE trajectory_metadata_blob (id TEXT, data BLOB);")
    con.execute("INSERT INTO trajectory_metadata_blob VALUES ('main', ?)", (b"".join(
        pb((1, pb((1, "file://" + folder), (2, "file://" + folder), (3, pb((1, "o/r")) if repo else b""), (4, branch))))
        for folder, branch, repo in workspaces),))
    con.execute("INSERT INTO gen_metadata VALUES (0, ?)", (pb((1, pb((4, pb((1, 1533), (2, 1))), (19, model)))),))
    idx = 0
    for sec, inp, out, cache, think in responses:
        con.execute("INSERT INTO steps VALUES (?, 132, ?)", (idx, pb((1, pb((1, sec))))))   # a step of another kind: no usage
        idx += 1
        usage = pb((1, 1533), (2, inp), (3, out), *([(5, cache)] if cache else []), (7, "resp%d" % idx), (9, think))
        con.execute("INSERT INTO steps VALUES (?, 15, ?)", (idx, pb((1, pb((1, sec), (2, 5))), (3, 2), (9, usage))))
        idx += 1
    con.commit()
    con.close()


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

    def run_cli(self, *args, code=0, env=None):
        env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": self.home, "SWARMBOX_USAGE_CATALOG": "off", **(env or {})}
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

    def test_a_model_id_is_priced_exactly_with_a_date_or_context_tag_and_a_newer_version_is_an_estimate(self):
        u = {"input_tokens": 1_000_000, "output_tokens": 0, "cache_read_input_tokens": 1_000_000, "cache_creation_input_tokens": 0}
        rows = self.by_model([claude_line("a", "2026-12-01T00:00:00Z", self.wt, model="claude-sonnet-4-5-20250929", usage=u),
                              claude_line("b", "2026-12-01T00:00:00Z", self.wt, model="claude-opus-4-6[1m]", usage=u),
                              claude_line("c", "2026-12-01T00:00:00Z", self.wt, model="claude-fable-5-1", usage=u),
                              claude_line("d", "2026-12-01T00:00:00Z", self.wt, model="claude-opus-5-6", usage=u),
                              claude_line("e", "2026-12-01T00:00:00Z", self.wt, model="claude-opus-5-9[1m]", usage=u),
                              claude_line("f", "2026-12-01T00:00:00Z", self.wt, model="claude-novel-1", usage=u)])
        self.assertAlmostEqual(rows["claude-sonnet-4-5-20250929"]["cost"], 3 + 0.30, places=6)
        self.assertAlmostEqual(rows["claude-opus-4-6[1m]"]["cost"], 5 + 0.50, places=6)
        self.assertAlmostEqual(rows["claude-fable-5-1"]["cost"], 10 + 0.25, places=6)       # cache reads at 0.025x
        self.assertAlmostEqual(rows["claude-opus-5-6"]["cost"], 4 + 0.20, places=6)
        self.assertAlmostEqual(rows["claude-opus-5-9[1m]"]["cost"], 4 + 0.20, places=6)     # the nearest version of its family
        self.assertEqual((rows["claude-novel-1"]["cost"], rows["claude-novel-1"]["unpriced_tokens"]), (0, 2_000_000))   # no family
        self.assertEqual({m["model"]: m["price_like"] for m in self.run_cli("--json")["models"] if m["price_like"]},
                         {"claude-opus-5-9[1m]": "claude-opus-5-6"})
        self.assertIn("claude-opus-5-9[1m] as claude-opus-5-6", self.run_cli().stdout)

    def catalog(self, body):
        """A catalog server on 127.0.0.1: (its address, the list of the requests it got)."""
        seen = []

        class Handler(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                seen.append(self.path)
                self.send_response(200)
                self.end_headers()
                self.wfile.write(body[0].encode())

            def log_message(self, *_a):
                pass
        srv = http.server.HTTPServer(("127.0.0.1", 0), Handler)
        t = threading.Thread(target=srv.serve_forever, daemon=True)
        t.start()
        self.addCleanup(t.join, 5)
        self.addCleanup(srv.server_close)
        self.addCleanup(srv.shutdown)
        return "http://127.0.0.1:%d/api.json" % srv.server_address[1], seen

    def test_an_ingest_asks_the_catalog_only_for_a_model_in_use_without_a_price_and_its_price_replaces_the_estimate(self):
        cost = {"input": 7, "output": 30, "cache_read": 0.5,
                "tiers": [{"input": 14, "output": 60, "cache_read": 1, "tier": {"type": "context", "size": 500_000}}]}
        good = json.dumps({"anthropic": {"models": {"claude-opus-5-9": {"cost": cost}, "claude-novel-1": {"cost": {"input": 0, "output": 0}},
                                                    "claude-opus-5-5": {"cost": {"input": 99, "output": 99}}}},
                           "reseller": {"models": {"claude-novel-1": {"cost": {"input": 1, "output": 1}}}}})
        body = ["not json"]
        url, seen = self.catalog(body)
        env = {"SWARMBOX_USAGE_CATALOG": url}
        now = datetime.now(timezone.utc).isoformat()
        priced, new = (claude_line(i, now, self.wt, model=m) for i, m in (("a", "claude-opus-5-5"), ("b", "claude-opus-5-9")))
        long = claude_line("c", now, self.wt, model="claude-opus-5-9", usage={"input_tokens": 1_000_000, "output_tokens": 0})
        cost_now = lambda: {r["model"]: r["cost"] for r in self.run_cli("--json", "--by", "model", env=env)["rows"]}  # noqa: E731

        self.write(".claude/projects/p/s1.jsonl", [priced])
        self.run_cli("--ingest", env=env)
        self.assertEqual(seen, [])                                       # every model has its price: nothing is asked
        self.write(".claude/projects/p/s1.jsonl", [priced, new])
        self.assertAlmostEqual(cost_now()["claude-opus-5-9"], 0.004 + 0.02, places=6)
        self.assertEqual(seen, [])                                       # a report never asks
        self.run_cli("--ingest", env={"SWARMBOX_USAGE_CATALOG": "off"})
        self.assertEqual(seen, [])
        self.assertIn("catalog", self.run_cli("--ingest", env=env).stderr)   # a broken one: the estimate stays, and it is asked again
        self.assertAlmostEqual(cost_now()["claude-opus-5-9"], 0.004 + 0.02, places=6)
        body[0] = good
        self.run_cli("--ingest", env=env)
        self.assertAlmostEqual(cost_now()["claude-opus-5-9"], 0.007 + 0.03, places=6)
        self.assertAlmostEqual(cost_now()["claude-opus-5-5"], 0.004 + 0.02, places=6)      # a built-in price stays
        self.write(".claude/projects/p/s1.jsonl", [priced, long, claude_line("d", now, self.wt, model="claude-novel-1")])
        self.run_cli("--ingest", env=env)
        self.assertEqual(len(seen), 2)                                   # still one without a price: not asked twice in a day
        self.assertEqual(cost_now()["claude-novel-1"], 0)                # neither free nor at a reseller's price
        self.assertAlmostEqual(cost_now()["claude-opus-5-9"], 0.037 + 14, places=6)        # over the threshold: the long prompt's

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

    def test_grok_counts_each_models_part_of_each_turn(self):
        def part(inp, cached, out):
            return {"inputTokens": inp, "cachedReadTokens": cached, "outputTokens": out, "reasoningTokens": out // 2, "modelCalls": 1}
        usage = {"sessionId": "gk1", "updatedAt": "2026-12-01T00:05:00Z", "session": {"primaryModelId": "grok-x"}, "turns": [
            {"turnNumber": 1, "endedAt": "2026-12-01T00:01:00Z", **part(1000, 400, 50), "modelUsage": {"grok-x": part(1000, 400, 50)}},
            {"turnNumber": 2, "endedAt": "2026-12-01T00:02:00Z", **part(3000, 1000, 150),
             "modelUsage": {"grok-x": part(2000, 1000, 100), "grok-4.7": part(1_000_000, 0, 1_000_000)}},
        ]}
        folder = urllib.parse.quote(self.wt, safe="")
        self.write(".grok/sessions/%s/gk1/usage.json" % folder, [json.dumps(usage)])
        # a long folder is a short name, with the folder in its .cwd file
        self.write(".grok/sessions/sb-wt-aaaa-0123456789abcdef/.cwd", [os.path.join(self.wt, "box")])
        self.write(".grok/sessions/sb-wt-aaaa-0123456789abcdef/gk2/usage.json", [json.dumps(dict(usage, sessionId="gk2", turns=usage["turns"][:1]))])
        row = self.run_cli("--json")["rows"][0]
        self.assertEqual((row["worktree"], row["agent"], row["messages"]), ("shop/sb-wt-aaaa", "grok", 4))
        rows = self.run_cli("--json", "--by", "model")["rows"]
        self.assertEqual({r["model"]: r["tokens"] for r in rows}, {
            "grok-x": {"input": 2200, "output": 200, "cache_read": 1800, "cache_write": 0},
            "grok-4.7": {"input": 1_000_000, "output": 1_000_000, "cache_read": 0, "cache_write": 0}})
        self.assertAlmostEqual({r["model"]: r["cost"] for r in rows}["grok-4.7"], 2 + 6, places=6)

    def test_copilot_counts_each_model_call_on_the_vendors_model_name(self):
        def call(eid, model, inp, read, write, out):
            return json.dumps({"type": "session.usage_record", "id": eid, "timestamp": "2026-12-01T00:01:00Z", "data": {"usage": {
                "model": model, "inputTokens": inp, "outputTokens": out, "cacheReadTokens": read, "cacheWriteTokens": write,
                "reasoningTokens": out // 2, "cost": 1.0}}})
        self.write(".copilot/session-state/cp1/workspace.yaml", ["id: cp1", "cwd: " + self.wt, "branch: sb/wt-aaaa"])
        self.write(".copilot/session-state/cp1/events.jsonl", [
            json.dumps({"type": "session.start", "id": "e0", "data": {"context": {"cwd": "/elsewhere"}}}),
            call("e1", "mai-code-x", 20981, 6656, 0, 63),
            "not json",
            call("e2", "claude-sonnet-5.5", 1_000_000, 0, 0, 1_000_000),
            call("e3", "claude-opus-5.5-fast", 2_000_000, 500_000, 500_000, 0),
        ])
        # no workspace.yaml: the folder of session.start
        self.write(".copilot/session-state/cp2/events.jsonl", [
            json.dumps({"type": "session.start", "id": "f0", "data": {"context": {"cwd": os.path.join(self.wt, "box")}}}),
            call("f1", "mai-code-x", 100, 0, 0, 10)])
        row = self.run_cli("--json")["rows"][0]
        self.assertEqual((row["worktree"], row["agent"], row["branch"], row["messages"]), ("shop/sb-wt-aaaa", "copilot", "sb/wt-aaaa", 4))
        rows = {r["model"]: r for r in self.run_cli("--json", "--by", "model")["rows"]}
        self.assertEqual({m: r["tokens"] for m, r in rows.items()}, {
            "mai-code-x": {"input": 14325 + 100, "output": 73, "cache_read": 6656, "cache_write": 0},
            "claude-sonnet-5-5": {"input": 1_000_000, "output": 1_000_000, "cache_read": 0, "cache_write": 0},
            "claude-opus-5-5": {"input": 1_000_000, "output": 0, "cache_read": 500_000, "cache_write": 500_000}})
        self.assertAlmostEqual(rows["claude-sonnet-5-5"]["cost"], 2 + 10, places=6)
        self.assertAlmostEqual(rows["claude-opus-5-5"]["cost"], 2 * (4 + 0.5 * 0.20 + 0.5 * 4 * 1.25), places=6)   # fast: twice
        self.assertEqual((rows["mai-code-x"]["cost"], rows["mai-code-x"]["unpriced_tokens"]), (0, 14425 + 73 + 6656))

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

    def test_the_ledger_keeps_what_an_agent_deleted_and_reads_a_transcript_again_only_when_it_changed(self):
        self.write(".claude/projects/p/s1.jsonl", [claude_line("m1", "2026-12-01T00:00:00Z", self.wt)])
        self.assertEqual(self.run_cli("--ingest", "--json")["agents"]["claude"], {"sources": 1, "read": 1, "records": 1})
        self.assertEqual(self.run_cli("--ingest", "--json")["agents"]["claude"]["read"], 0)        # unchanged: not read again
        self.write(".claude/projects/p/s1.jsonl", [claude_line("m1", "2026-12-01T00:00:00Z", self.wt),
                                                   claude_line("m2", "2026-12-01T00:01:00Z", self.wt)])
        self.assertEqual(self.run_cli("--json")["total"]["messages"], 2)
        os.remove(os.path.join(self.home, ".claude/projects/p/s1.jsonl"))                         # Claude Code's 30-day cleanup
        data = self.run_cli("--json")
        self.assertEqual((data["total"]["messages"], data["rows"][0]["worktree"]), (2, "shop/sb-wt-aaaa"))
        self.assertTrue(os.path.isfile(data["ledger"]["path"]))
        self.assertEqual(data["ledger"]["first"], "2026-12-01T00:00:00+00:00")

    def test_a_record_without_a_branch_takes_the_one_checked_out_in_its_folder(self):
        gitdir = os.path.join(self.home, "repo", ".git", "worktrees", "sb-wt-aaaa")
        os.makedirs(gitdir)
        with open(os.path.join(gitdir, "HEAD"), "w") as f:
            f.write("ref: refs/heads/sb/wt-aaaa\n")
        os.makedirs(self.wt)
        with open(os.path.join(self.wt, ".git"), "w") as f:
            f.write("gitdir: %s\n" % gitdir)
        self.write(".codex/sessions/2026/12/01/rollout-x.jsonl", codex_lines(os.path.join(self.wt, "src"), [("2026-12-01T00:00:02Z", (10, 0, 1))]))
        self.assertEqual(self.run_cli("--json")["rows"][0]["branch"], "sb/wt-aaaa")

    def test_agy_counts_each_model_response_in_the_folder_of_its_repository(self):
        os.makedirs(os.path.join(self.home, ".gemini/antigravity-cli/conversations"))
        agy_conversation(os.path.join(self.home, ".gemini/antigravity-cli/conversations/c1.db"),
                         [(self.home + "/.local/state/swarmbox/sysop/digests/dirs/abc", "", False), (self.wt, "sb/wt-aaaa", True)],
                         "gemini-4-neon-medium", [(1796394999, 1_000_000, 1000, 0, 500), (1796395006, 3000, 200, 1_000_000, 100)])
        data = self.run_cli("--json", "--by", "session")
        row = data["rows"][0]
        self.assertEqual((row["agent"], row["session"], row["worktree"], row["branch"], row["messages"]), ("agy", "c1", "shop/sb-wt-aaaa", "sb/wt-aaaa", 2))
        self.assertEqual(row["tokens"], {"input": 1_003_000, "output": 1800, "cache_read": 1_000_000, "cache_write": 0})  # thinking is output
        self.assertEqual(row["models"], ["gemini-4-neon"])                                        # the effort level dropped
        self.assertAlmostEqual(row["cost"], 1.003 * 3 + 0.0018 * 15 + 1 * 0.15, places=6)
        self.assertEqual(row["last"], "2026-12-04T14:36:46+00:00")

    def test_opencode_counts_its_assistant_messages_and_a_finished_one_replaces_what_was_read_before(self):
        path = os.path.join(self.home, ".local/share/opencode/opencode.db")
        os.makedirs(os.path.dirname(path))
        con = sqlite3.connect(path)
        con.executescript("CREATE TABLE session_v2 (id TEXT, directory TEXT); CREATE TABLE session_message (id TEXT, session_id TEXT, "
                          "type TEXT, time_created INTEGER, data TEXT); INSERT INTO session_v2 VALUES ('s1', '%s');" % self.wt)
        msg = lambda out: json.dumps({"model": {"id": "gpt-6-luna"}, "time": {"created": 1796267152878},  # noqa: E731
                                      "tokens": {"input": 1000, "output": out, "reasoning": 10, "cache": {"read": 50, "write": 0}}})
        con.execute("INSERT INTO session_message VALUES ('m1', 's1', 'assistant', 0, ?)", (msg(0),))
        con.execute("INSERT INTO session_message VALUES ('u1', 's1', 'user', 0, '{}')")
        con.commit()
        self.run_cli("--ingest")
        con.execute("UPDATE session_message SET data = ? WHERE id = 'm1'", (msg(90),))
        con.commit()
        con.close()
        row = self.run_cli("--json")["rows"][0]
        self.assertEqual((row["agent"], row["worktree"], row["messages"]), ("opencode", "shop/sb-wt-aaaa", 1))
        self.assertEqual(row["tokens"], {"input": 1000, "output": 100, "cache_read": 50, "cache_write": 0})
        self.assertEqual(row["cost"], round((1000 * 0.10 + 100 * 0.50 + 50 * 0.01) / 1e6, 6))         # the report rounds to 6 places

    def test_check_fails_an_agent_whose_recent_transcripts_give_no_request(self):
        self.write(".claude/projects/p/s1.jsonl", [claude_line("m1", "2026-12-01T00:00:00Z", self.wt)])
        self.write(".codex/sessions/2026/12/01/rollout-x.jsonl", ['{"a newer format": true}'])
        p = self.run_cli("--check", code=1)
        self.assertRegex(p.stdout, r"claude +ok")
        self.assertRegex(p.stdout, r"codex +FAIL")

    def test_the_period_before_and_each_agent_s_label_and_color(self):
        now = datetime.now(timezone.utc)
        ago = lambda days: (now - timedelta(days=days)).isoformat()  # noqa: E731
        self.write(".claude/projects/p/s1.jsonl", [claude_line("now", ago(1), self.wt), claude_line("before", ago(10), self.wt),
                                                   claude_line("before2", ago(12), self.wt), claude_line("long-ago", ago(30), self.wt)])
        data = self.run_cli("--json", "--since", "7d")
        self.assertEqual(data["total"]["total_tokens"], 2000)
        self.assertEqual(data["previous"]["total_tokens"], 4000)                                  # days 7 to 14 ago
        self.assertAlmostEqual(data["previous"]["cost"], 2 * 0.024, places=6)
        self.assertEqual(data["agent_info"]["claude"]["label"], "Claude Code")
        self.assertRegex(data["agent_info"]["claude"]["color"], r"^#[0-9a-f]{6}$")
        self.assertIsNone(self.run_cli("--json")["previous"])

    def test_the_same_days_before_one_folder_and_the_models_with_their_price(self):
        now = datetime.now(timezone.utc)
        ago = lambda days: (now - timedelta(days=days)).isoformat()  # noqa: E731
        other = os.path.join(self.home, "elsewhere")
        self.write(".claude/projects/p/s1.jsonl", [claude_line("now", ago(1), self.wt), claude_line("week-ago", ago(8), self.wt),
                                                   claude_line("older", ago(9.9), self.wt)])
        self.write(".claude/projects/p/s2.jsonl", [claude_line("there", ago(1), other, model="local-x", session="s2")])
        since = (now - timedelta(days=2)).isoformat()
        data = self.run_cli("--json", "--timeline", "--timeline-by", "agent", "--since", since, "--compare-days", "7")
        self.assertEqual(data["previous"]["total_tokens"], 2000)        # days 9 to 7 ago: "older" is before them
        self.assertEqual(data["previous"]["tokens"]["output"], 1000)
        self.assertEqual(sum(sum(p["tokens"].values()) for p in data["previous_timeline"]), 2000)
        self.assertEqual({m["model"]: m["price"] for m in data["models"]},
                         {"claude-opus-5-5": {"input": 4.0, "output": 20.0, "cache_read": 0.2}, "local-x": None})
        self.assertEqual(list(data["timeline"][0]["group_kinds"]), ["claude"])
        self.assertEqual(sorted(data["timeline"][0]["worktrees"]), ["shop/sb-wt-aaaa", "~/elsewhere"])
        one = self.run_cli("--json", "--by", "session", "--worktree", "~/elsewhere")
        self.assertEqual([(r["session"], r["first"] is not None) for r in one["rows"]], [("s2", True)])
        self.assertIn("--compare-days", self.run_cli("--compare-days", "7", code=2).stderr)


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
  } else if (process.env.MODE === 'long') {
    const r = await get('/api/usage');
    assert.equal(r.status, 200, JSON.stringify(r.data).slice(0, 300));
    assert.equal(r.data.timeline.length, 20000, 'a report past the 256 KiB tail of a command arrives whole');
  } else {
    let r = await get('/api/usage?by=worktree');
    assert.equal(r.status, 200, JSON.stringify(r.data));
    assert.equal(r.data.available, true);
    assert.equal(r.data.by, 'worktree');
    assert.deepEqual(r.data.rows.map((x) => [x.worktree, x.agent]), [['shop/sb-wt-aaaa', 'claude']]);
    assert.deepEqual(r.data.timeline.map((h) => Object.keys(h.tokens)), [['claude']], 'the page gets the timeline per agent');
    r = await get('/api/usage?by=model&since=7d');
    assert.equal(r.status, 200);
    assert.deepEqual(r.data.rows, []);
    assert.ok(r.data.since);
    r = await get('/api/usage?by=session&since=2019-12-31T00:00:00-03:00&days=7&worktree=' + encodeURIComponent(process.env.WT));
    assert.equal(r.status, 200, JSON.stringify(r.data));
    assert.deepEqual(r.data.rows.map((x) => x.session), ['s1'], 'the sessions of one folder');
    for (const q of ['since=1y', 'by=nope', 'since=7d;rm', 'by=--prices', 'days=7', 'since=7d&days=0', 'since=2026-12-01', 'worktree=-x'])
      assert.equal((await get('/api/usage?' + q)).status, 400, q);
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
               "SB_RUN_DIR": os.path.join(self.tmp, "run"), "SWARMBOX_TEST_USAGE_BIN": usage_bin, "MODE": mode,
               "WT": "~/.local/share/swarmbox/worktrees/shop/sb-wt-aaaa"}
        p = subprocess.run(["node", self.run_mjs], env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout, p.stderr))
        self.assertIn("USAGE_WEB_OK", p.stdout)

    def test_the_report_and_only_known_queries(self):
        self.gateway(CLI, "present")

    def test_a_report_longer_than_a_command_tail_arrives_whole(self):
        fake = os.path.join(self.tmp, "fake-usage")
        with open(fake, "w") as f:
            f.write("#!/usr/bin/env python3\nimport json, sys\n"
                    "json.dump({'rows': [], 'timeline': [{'hour': i, 'tokens': {'claude': i}} for i in range(20000)]}, sys.stdout)\n")
        os.chmod(fake, 0o755)
        self.gateway(fake, "long")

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
    """public/usage.js: the numbers it shows and how it reshapes the report (the page itself is not drawn here)."""

    def test_tokens_dollars_and_changes_read_short_and_a_cost_without_a_price_is_a_dash(self):
        got = page_js(self, "console.log(JSON.stringify([m.formatTokens(5.51e9), m.formatTokens(516679), m.formatTokens(312), "
                            "m.formatCost({ cost: 1637.87 }), m.formatCost({ cost: 0, unpriced_tokens: 9 }), m.formatCost({ cost: 31.75, unpriced_tokens: 5 }),"
                            "m.formatDollars(0.004), m.formatChange(m.change(161, 100)), m.formatChange(m.change(50, 100)), m.change(5, 0),"
                            "m.measureFor('', { cost: 0 }), m.measureFor('', { cost: 2 }), m.measureFor('tokens', { cost: 2 })]))")
        self.assertEqual(got, ["5.51B", "517k", "312", "$1,638", "—", "$31.75+", "<$0.01", "▲ 61%", "▼ 50%", None, "tokens", "cost", "tokens"])

    def test_a_chart_reads_whole_dollars_and_tokens_without_trailing_zeros_and_the_cache_hit_moves_in_points(self):
        got = page_js(self, "console.log(JSON.stringify([m.formatShort('cost', 15), m.formatShort('cost', 5), m.formatShort('cost', 3.98),"
                            "m.formatShort('tokens', 1.5e9), m.formatShort('tokens', 3e6), m.formatShort('tokens', 2.42e9),"
                            "m.formatPoints(0.983, 0.971), m.formatPoints(0.9, 0.9), m.cacheHit({ input: 10, cache_read: 980, cache_write: 10 })]))")
        self.assertEqual(got, ["$15", "$5", "$3.98", "1.5B", "3M", "2.42B", "▲ 1.2 pp", "=", 0.98])

    def test_the_rows_add_up_per_agent_and_per_worktree_and_an_agent_filters_the_worktrees(self):
        got = page_js(self, r"""
const rows = [{ worktree: 'a', agent: 'claude', total_tokens: 10, cost: 1, branch: 'sb/a', last: '2026-12-01T00:00:00Z' },
  { worktree: 'a', agent: 'codex', total_tokens: 50, cost: 0, unpriced_tokens: 50, last: '2026-12-02T00:00:00Z' },
  { worktree: 'b', agent: 'claude', total_tokens: 5, cost: 3, tokens: { input: 5 } }];
console.log(JSON.stringify({ agents: m.agentTotals(rows, 'cost').map((a) => [a.agent, a.cost, a.total_tokens]),
  cost: m.worktreeTotals(rows, 'cost').map((w) => [w.worktree, w.agents, w.branch, w.last]),
  tokens: m.worktreeTotals(rows, 'tokens').map((w) => w.worktree), codex: m.worktreeTotals(rows, 'cost', 'codex').map((w) => [w.worktree, w.cost]),
  total: m.totalOf(rows, 'claude') }));
""")
        self.assertEqual(got["agents"], [["claude", 4, 15], ["codex", 0, 50]])
        self.assertEqual(got["cost"], [["b", ["claude"], "", None], ["a", ["claude", "codex"], "sb/a", "2026-12-02T00:00:00Z"]])
        self.assertEqual(got["tokens"], ["a", "b"])
        self.assertEqual(got["codex"], [["a", 0]])
        self.assertEqual((got["total"]["cost"], got["total"]["total_tokens"], got["total"]["tokens"]["input"]), (4, 15, 5))

    def test_an_agent_keeps_the_color_of_its_place_in_the_registry(self):
        got = page_js(self, r"""
const info = { agy: {}, claude: {}, codex: {} };
console.log(JSON.stringify({ all: m.agentColors(info, ['claude']), gone: m.agentColors({ claude: {} }, ['old', 'claude']), slots: m.SLOTS,
  label: [m.agentLabel({ claude: { label: 'Claude Code' } }, 'claude'), m.agentLabel({}, 'old')] }));
""")
        s = got["slots"]
        self.assertEqual(got["all"], {"agy": s[0], "claude": s[1], "codex": s[2]})
        self.assertEqual(got["gone"], {"claude": s[0], "old": s[1]})          # one the registry no longer has, after its agents
        self.assertEqual(got["label"], ["Claude Code", "old"])

    def test_a_period_is_whole_local_days_and_its_columns_cover_it_for_the_keys_drawn(self):
        got = page_js(self, r"""
const now = Date.parse('2026-12-04T15:30:00Z');
const timeline = [{ t: '2026-11-28T09:00:00Z', tokens: { a: 5, z: 1 }, cost: { a: 0.5 }, group_kinds: { a: { output: 4 } } },
  { t: '2026-12-04T14:00:00Z', tokens: { a: 2, b: 3 }, cost: {}, group_kinds: { b: { output: 1 } } }, { t: '2026-11-01T00:00:00Z', tokens: { a: 100 }, cost: {} }];
const q = m.periodQuery('7d', now);
const week = m.buildColumns(timeline, { startMs: Date.parse(q.since), nowMs: now, bucket: m.bucketFor('7d', 0, now), keys: ['a', 'b'], valuesOf: m.agentValues('tokens') });
const out = m.buildColumns(timeline, { startMs: Date.parse(q.since), nowMs: now, bucket: 'day', keys: ['a', 'b'], valuesOf: m.agentValues('tokens', 'output') });
const day = m.buildColumns(timeline, { startMs: now - 864e5, nowMs: now, bucket: m.bucketFor('24h', 0, now), keys: ['a'], valuesOf: m.agentValues('cost') });
console.log(JSON.stringify({ q, q24: m.periodQuery('24h', now), all: m.periodQuery('', now), n: week.length, first: { ...week[0], points: week[0].points.length },
  last: week.at(-1).values, out: [out[0].total, out.at(-1).total], hours: day.length, ticks: m.niceTicks(8.4e9) }));
""")
        self.assertEqual(got["q"], {"since": "2026-11-28T00:00:00+00:00", "days": "7"})   # today and the 6 days before it
        self.assertEqual((got["q24"], got["all"]), ({"since": "24h"}, {}))
        self.assertEqual(got["n"], 7)
        self.assertEqual(got["first"], {"start": 1795824000000, "values": {"a": 5, "b": 0}, "total": 5, "points": 1})   # z is not drawn
        self.assertEqual(got["last"], {"a": 2, "b": 3})
        self.assertEqual(got["out"], [4, 1])
        self.assertEqual(got["hours"], 25)                                # 15:00 yesterday (from 15:30) to 15:00 today
        self.assertEqual(got["ticks"], [0, 2.5e9, 5e9, 7.5e9, 1e10])

    def test_the_period_before_of_one_agent_comes_from_the_previous_timeline_and_the_busiest_hours_wrap_midnight(self):
        got = page_js(self, r"""
const data = { previous: { cost: 9, total_tokens: 90, tokens: { input: 90 } },
  previous_timeline: [{ t: '2026-11-20T23:00:00Z', tokens: { a: 30, b: 60 }, cost: { a: 3, b: 6 }, group_kinds: { a: { output: 10, cache_read: 20 } } }] };
const hours = m.hoursOfDay([{ t: '2026-12-01T23:00:00Z', tokens: { a: 5 }, cost: {} }, { t: '2026-12-02T00:00:00Z', tokens: { a: 4, b: 2 }, cost: {} },
  { t: '2026-12-02T12:00:00Z', tokens: { b: 8 }, cost: {} }], 'tokens');
console.log(JSON.stringify({ all: m.previousOf(data).cost, a: m.previousOf(data, 'a'), none: m.previousOf({ previous: null }),
  hours: [hours[23], hours[0], hours[12]], best: m.busiestHours(hours) }));
""")
        self.assertEqual(got["all"], 9)
        self.assertEqual((got["a"]["cost"], got["a"]["total_tokens"], got["a"]["tokens"]["output"], got["a"]["tokens"]["cache_read"]), (3, 30, 10, 20))
        self.assertIsNone(got["none"])
        self.assertEqual(got["hours"], [5, 6, 8])
        self.assertEqual(got["best"], [23, 11])                          # 23:00 and 00:00

    def test_the_arrows_home_and_end_move_the_period_round_its_ends_and_other_keys_do_not(self):
        got = page_js(self, "const p = m.PERIODS; console.log(JSON.stringify(['ArrowRight', 'ArrowDown', 'ArrowLeft', 'Home', 'End', 'Tab', 'Enter']"
                            ".map((k) => m.stepChoice(p, '7d', k)).concat([m.stepChoice(p, '', 'ArrowRight'), m.stepChoice(p, '24h', 'ArrowUp')])))")
        self.assertEqual(got, ["30d", "30d", "24h", "24h", "", None, None, "24h", ""])

    def test_an_empty_period_names_the_agents_read_a_wider_period_and_the_command(self):
        got = page_js(self, r"""
const data = { agents: ['claude', 'codex'], agent_info: { claude: { label: 'Claude Code' } } };
console.log(JSON.stringify(['24h', '7d', '30d', ''].map((s) => m.emptyHint(data, s))));
""")
        self.assertEqual(got[0], {"agents": ["Claude Code", "codex"], "wider": "30d", "cli": "swarmbox-usage --since 24h"})
        self.assertEqual([(h["wider"], h["cli"]) for h in got[1:]],
                         [("30d", "swarmbox-usage --since 7d"), ("", "swarmbox-usage --since 30d"), (None, "swarmbox-usage")])

    def test_the_page_takes_the_studio_s_theme_and_an_unknown_one_is_the_default(self):
        got = page_js(self, "const th = await import('./app/themes.js'); console.log(JSON.stringify([m.themeOf('nord').css['--bg'] === th.THEMES.nord.css['--bg'],"
                            " m.themeOf('nord').key, m.themeOf('nope').key]))")
        self.assertEqual(got, [True, "nord", "catppuccin"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
