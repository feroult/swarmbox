"""Fast tests for Wave 2 BrainAdapter, unified run_fast, ObserverAdapter (L1-L3), and statusline session binding.

Run: python3 tests/fast/test_sysop_adapters.py
"""
import json
import os
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

SYSOP_LIB = os.path.join(ROOT, "container", "addons", "sysop", "lib")
if SYSOP_LIB not in sys.path:
    sys.path.insert(0, SYSOP_LIB)

from swarmbox_sysop import brain_adapter, landlock, observer_adapter  # noqa: E402

STATUSLINE = os.path.join(ROOT, "container", "scripts", "swarmbox-statusline.sh")


class TestBrainAdapter(unittest.TestCase):
    def test_claude_adapter_protocol_methods(self):
        self.assertFalse(hasattr(brain_adapter, "ClaudeBrainAdapter"), "Claude adapter must live in addons/claude/agent/brain.py")
        ad = brain_adapter.adapter_for("claude-stream-json")
        self.assertEqual(ad.name, "claude-stream-json")
        self.assertTrue(ad.supports_resident)
        self.assertTrue(ad.supports_live_steer)
        self.assertTrue(ad.supports_tool_use_id)
        self.assertTrue(ad.requires_done)
        self.assertEqual(ad.mcp_prefix, "mcp__sysop__")

        msg = ad.format_goal("check tabs", context="[box state]")
        self.assertEqual(msg["type"], "user")
        self.assertIn("[box state]\n\ncheck tabs", msg["message"]["content"][0]["text"])

        intr = ad.format_interrupt()
        self.assertEqual(intr["type"], "control_request")
        self.assertEqual(intr["request"]["subtype"], "interrupt")

        self.assertTrue(ad.is_turn_end({"type": "result", "num_turns": 1}))
        self.assertFalse(ad.is_turn_end({"type": "assistant"}))

        self.assertEqual(ad.extract_session_id({"type": "system", "subtype": "init", "session_id": "s-42"}), "s-42")
        self.assertIsNone(ad.extract_session_id({"type": "result", "session_id": "refused"}))

        res = ad.extract_result({"type": "result", "num_turns": 2, "total_cost_usd": 0.03, "result": "ok", "is_error": False})
        self.assertEqual((res["turns"], res["cost"], res["text"], res["is_error"]), (2, 0.03, "ok", False))

        self.assertEqual(ad.extract_tool_use_id({"claudecode/toolUseId": "tu_1"}), "tu_1")
        self.assertEqual(brain_adapter.extract_tool_use_id({"claudecode/toolUseId": "tu_2"}), "tu_2")

    def test_session_id_is_scoped_by_brain(self):
        from swarmbox_sysop import history, paths
        tmp = tempfile.mkdtemp(prefix="swarmbox-test-sid.")
        self.addCleanup(shutil.rmtree, tmp, True)
        p = paths.Paths({"SB_STATE_DIR": tmp, "SB_RUN_DIR": tmp}).make()
        history.save_session_id(p, "claude-sess-1", brain="claude")
        self.assertEqual(history.session_id(p, brain="claude"), "claude-sess-1")
        self.assertEqual(history.session_id(p, brain="agy"), "", "another brain must never resume Claude's session")
        self.assertEqual(history.session_id(p), "claude-sess-1")

    def test_agy_adapter_protocol_home_and_stream(self):
        from swarmbox_sysop import brain, config, events, paths
        cfg = config.load({"SWARMBOX_SYSOP_BRAIN": "agy", "SWARMBOX_SYSOP_MODEL": "gemini-4-hydrogen-low"})
        opts = brain.options(cfg.brain)
        self.assertEqual(opts["agent"], "agy")
        self.assertEqual(opts["format"], "agy-stream-json")
        self.assertTrue(brain.is_resident("agy"))

        ad = brain_adapter.adapter_for(opts)
        self.assertEqual(type(ad).__module__, "swarmbox_agent_agy_brain")
        self.assertTrue(ad.supports_resident)
        self.assertTrue(ad.requires_done)
        self.assertEqual(ad.mcp_prefix, "")
        self.assertIn("call_mcp_tool", ad.tool_instructions(("box_state", "done")))
        self.assertNotIn("mcp__sysop__", ad.tool_instructions(("box_state", "done")))

        msg = ad.format_goal("check tabs", context="[box state]")
        self.assertEqual(msg, {"event": "user", "message": {"content": "[box state]\n\ncheck tabs"}})
        self.assertTrue(ad.is_turn_end({"event": "result", "result": {"status": "SUCCESS"}}))
        self.assertFalse(ad.is_turn_end({"event": "step_update"}))
        self.assertEqual(ad.extract_session_id({"event": "init", "conversation_id": "conv-9"}), "conv-9")
        self.assertEqual(ad.extract_session_id({"event": "result", "result": {"status": "ERROR", "conversation_id": "bad"}}), None)

        res_ok = ad.extract_result({"event": "result", "result": {"status": "SUCCESS", "num_turns": 2, "response": "done"}})
        self.assertEqual((res_ok["turns"], res_ok["is_error"], res_ok["text"]), (2, False, "done"))
        res_err = ad.extract_result({"event": "result", "result": {"status": "ERROR", "error": "authentication required"}})
        self.assertTrue(res_err["is_error"])
        self.assertIn("authentication required", res_err["error_text"])

        tmp = tempfile.mkdtemp(prefix="swarmbox-test-agy-brain.")
        self.addCleanup(shutil.rmtree, tmp, True)
        home = brain.prepare_home(os.path.join(tmp, "home"))
        pth = paths.Paths({"SB_RUN_DIR": tmp, "SB_STATE_DIR": tmp}).make()
        mcp_path = ad.prepare_mcp_config(os.path.join(tmp, "mcp.json"), None, pth, "/lib", socket_path="/tmp/s.sock", reconnect=True, home=home)
        self.assertTrue(mcp_path.endswith(".gemini/config/mcp_config.json"))
        with open(mcp_path, encoding="utf-8") as f:
            mcp_doc = json.load(f)
        self.assertIn("sysop", mcp_doc["mcpServers"])

        extra = ad.prepare_home(home, "SYSOP PROMPT", {"socket": "/tmp/s.sock"}, cfg=cfg)
        with open(os.path.join(extra["rules_dir"], "AGENTS.md"), encoding="utf-8") as f:
            self.assertEqual(f.read().strip(), "SYSOP PROMPT")
        with open(extra["settings_file"], encoding="utf-8") as f:
            settings_doc = json.load(f)
        self.assertEqual(settings_doc["permissions"]["allow"], ["mcp(sysop/*)"])
        self.assertIn("command(*)", settings_doc["permissions"]["deny"])

        argv, env_extra = brain.build(cfg, home["work"], mcp_path, None, session_id="conv-9", adapter=ad, extra_values=extra)
        self.assertEqual(argv[0], "agy")
        self.assertIn("--settings", argv)
        self.assertIn("--add-dir", argv)
        self.assertIn("--resume", argv)
        self.assertIn("conv-9", argv)
        self.assertEqual(env_extra, {})

        sa = events.adapter("agy-stream-json")
        out = []
        for line in (
            json.dumps({"event": "init", "conversation_id": "conv-9"}),
            json.dumps({"event": "step_update", "step_update": {
                "step_index": 2, "state": "ACTIVE", "step_type": "tool", "tool_name": "call_mcp_tool",
                "tool_info": {"parameters": {"ServerName": "sysop", "ToolName": "done", "Arguments": {"summary": "Tudo certo"}}},
            }}),
            json.dumps({"event": "step_update", "step_update": {
                "step_index": 3, "state": "ERROR", "step_type": "tool", "tool_name": "run_command",
                "tool_info": {"error": {"message": "Permission denied for command(ls). Matches user-configured deny rule."}},
            }}),
            json.dumps({"event": "step_update", "step_update": {
                "step_index": 4, "state": "ACTIVE", "step_type": "agent_response", "text_delta": "Ok",
            }}),
            json.dumps({"event": "step_update", "step_update": {
                "step_index": 4, "state": "DONE", "step_type": "agent_response", "text_delta": "!",
            }}),
            json.dumps({"event": "result", "result": {"conversation_id": "conv-9", "status": "SUCCESS", "num_turns": 1, "response": "Ok!"}}),
        ):
            out.extend(sa.feed(line))
        self.assertEqual(out, [
            ("session", {"id": "conv-9"}),
            ("action.start", {"block": "s2", "fn": "done"}),
            ("reply.delta", {"block": "s2", "text": "Tudo certo"}),
            ("action.args", {"block": "s2", "fn": "done", "args": {"summary": "Tudo certo"}}),
            ("denied", {"fn": "run_command"}),
            ("text.delta", {"block": "s4", "text": "Ok"}),
            ("text.delta", {"block": "s4", "text": "!"}),
            ("text", {"block": "s4", "text": "Ok!"}),
            ("usage", {"turns": 1, "cost": None}),
        ])
        self.assertEqual(sa.session_id, "conv-9")
        self.assertEqual(sa.assistant_text, "Ok!")

    def test_pick_brain_follows_with_order(self):
        from swarmbox_sysop import agents as sysop_agents
        tmp = tempfile.mkdtemp(prefix="swarmbox-test-pick.")
        self.addCleanup(shutil.rmtree, tmp, True)
        base_env = {"HOME": tmp, "PATH": "/usr/bin:/bin", "SWARMBOX_TEST_IMAGE_ADDONS": os.path.join(ROOT, "container", "addons")}
        # First WITH agent with a brain wins when default_agent has no brain (codex -> agy)
        env1 = dict(base_env, SWARMBOX_WITH="codex,agy,claude")
        self.assertEqual(sysop_agents.pick("brain", env1)["id"], "agy")
        # Order reversed: claude first -> claude wins
        env2 = dict(base_env, SWARMBOX_WITH="claude,agy")
        self.assertEqual(sysop_agents.pick("brain", env2)["id"], "claude")

    def test_generic_base_adapter_defaults(self):
        ad = brain_adapter.adapter_for("text")
        self.assertFalse(ad.supports_resident)
        self.assertFalse(ad.supports_live_steer)
        self.assertFalse(ad.supports_tool_use_id)
        self.assertEqual(ad.format_goal("hello"), "hello")
        self.assertIsNone(ad.format_interrupt())
        self.assertFalse(ad.is_turn_end({"type": "result"}))
        self.assertIsNone(ad.extract_session_id({"type": "system", "subtype": "init", "session_id": "s"}))


class TestRunFastIsolation(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-runfast.")
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def test_run_fast_enforces_landlock_writes_outside_brain_home(self):
        if landlock.abi() == 0:
            self.skipTest("Landlock not available in this kernel")
        bhome = os.path.join(self.tmp, "brain")
        outside = os.path.join(self.tmp, "outside.txt")
        script = (
            "import sys\n"
            "try:\n"
            "    open(%r, 'w').write('nope')\n"
            "    print('WROTE_OUTSIDE')\n"
            "except PermissionError:\n"
            "    print('BLOCKED_OK')\n"
        ) % outside
        out = brain_adapter.run_fast(
            [sys.executable, "-c", script],
            "",
            task="test-landlock",
            brain_home=bhome,
            sandbox=True,
        )
        self.assertEqual(out, "BLOCKED_OK")
        self.assertFalse(os.path.exists(outside))

    def test_run_fast_fails_open_with_warning_when_landlock_unavailable(self):
        bhome = os.path.join(self.tmp, "brain-noll")
        logs = []
        with mock.patch.object(landlock, "abi", return_value=0):
            out = brain_adapter.run_fast(
                [sys.executable, "-c", "import sys; print('ok:' + sys.stdin.read().strip())"],
                "hi",
                task="autoname",
                brain_home=bhome,
                sandbox=True,
                log=logs.append,
            )
        self.assertEqual(out, "ok:hi")
        self.assertTrue(any("Landlock is not available" in m for m in logs), logs)


class TestObserverAdapter(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-observer.")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.home = os.path.join(self.tmp, "home")
        self.run_dir = os.path.join(self.tmp, "run")
        os.makedirs(self.home)
        os.makedirs(self.run_dir)

    @unittest.skipUnless(shutil.which("jq"), "needs jq")
    def test_statusline_writes_session_binding_only_on_change(self):
        doc = {
            "session_id": "sess-111",
            "transcript_path": os.path.join(self.home, ".claude", "projects", "-work", "sess-111.jsonl"),
            "workspace": {"current_dir": self.home},
            "model": {"display_name": "Sonnet"},
        }
        env = {"PATH": os.environ["PATH"], "HOME": self.home, "LANG": "C.UTF-8",
               "SB_RUN_DIR": self.run_dir, "HC_TERMINAL_ID": "t7"}
        r1 = subprocess.run(["bash", STATUSLINE], input=json.dumps(doc), env=env, capture_output=True, text=True, timeout=15)
        self.assertEqual(r1.returncode, 0, r1.stderr)
        self.assertEqual(r1.stderr, "")
        binding = observer_adapter.read_session_binding("t7", run_dir=self.run_dir)
        self.assertIsNotNone(binding)
        self.assertEqual(binding["session_id"], "sess-111")
        self.assertEqual(binding["transcript_path"], doc["transcript_path"])

        sfile = observer_adapter.session_file_path("t7", run_dir=self.run_dir)
        mtime1 = os.stat(sfile).st_mtime_ns
        # Same session_id should not rewrite the file
        r2 = subprocess.run(["bash", STATUSLINE], input=json.dumps(doc), env=env, capture_output=True, text=True, timeout=15)
        self.assertEqual(r2.returncode, 0, r2.stderr)
        self.assertEqual(os.stat(sfile).st_mtime_ns, mtime1)

        # New session_id updates the file
        doc["session_id"] = "sess-222"
        r3 = subprocess.run(["bash", STATUSLINE], input=json.dumps(doc), env=env, capture_output=True, text=True, timeout=15)
        self.assertEqual(r3.returncode, 0, r3.stderr)
        self.assertEqual(observer_adapter.read_session_binding("t7", run_dir=self.run_dir)["session_id"], "sess-222")

    def test_codex_proc_fd_discovery_and_read_activity(self):
        sdir = os.path.join(self.home, ".codex", "sessions", "2026", "12", "01")
        os.makedirs(sdir)
        rollout = os.path.join(sdir, "rollout-abc.jsonl")
        with open(rollout, "w", encoding="utf-8") as f:
            f.write(json.dumps({"type": "response_item", "payload": {"type": "message", "role": "user",
                                "content": [{"type": "input_text", "text": "add tests for parser"}]}}) + "\n")
            f.write(json.dumps({"type": "response_item", "payload": {"type": "function_call", "name": "apply_patch",
                                "arguments": "*** Update File: src/parser.py\n@@\n"}}) + "\n")
            f.write(json.dumps({"type": "response_item", "payload": {"type": "message", "role": "assistant",
                                "content": [{"type": "output_text", "text": "Added parser tests."}]}}) + "\n")
        fake_proc = os.path.join(self.tmp, "proc")
        fd_dir = os.path.join(fake_proc, "4242", "fd")
        os.makedirs(fd_dir)
        os.symlink(rollout, os.path.join(fd_dir, "7"))

        found = observer_adapter.find_codex_transcript(4242, home=self.home, proc_root=fake_proc)
        self.assertEqual(found, os.path.realpath(rollout))

        act = observer_adapter.read_activity("t2", turns=3, agent_kind="codex", pid=4242, home=self.home, proc_root=fake_proc)
        self.assertEqual(act["source"], "transcript")
        self.assertEqual(act["files_changed"], ["src/parser.py"])
        self.assertEqual(len(act["turns"]), 3)
        self.assertEqual(act["turns"][0]["role"], "user")
        self.assertIn("Added parser tests", act["turns"][-1]["text"])

    def test_opencode_time_created_filtering_and_ambiguity(self):
        db_dir = os.path.join(self.home, ".local", "share", "opencode")
        os.makedirs(db_dir)
        db = os.path.join(db_dir, "opencode.db")
        con = sqlite3.connect(db)
        con.execute("CREATE TABLE session_v2 (id TEXT, directory TEXT, parent_id TEXT, time_archived INT, time_created INT, time_updated INT)")
        con.execute("CREATE TABLE session_message (session_id TEXT, seq INT, type TEXT, data TEXT)")
        con.execute("INSERT INTO session_v2 VALUES ('old-s', '/repo/x', NULL, NULL, 1000000, 1000500)")
        con.execute("INSERT INTO session_v2 VALUES ('new-s', '/repo/x', NULL, NULL, 2000000, 2000500)")
        con.execute("INSERT INTO session_message VALUES ('new-s', 1, 'user', ?)", (json.dumps({"text": "fix sqlite query"}),))
        con.execute("INSERT INTO session_message VALUES ('new-s', 2, 'assistant', ?)", (json.dumps({"text": "Done fixing query."}),))
        con.commit()
        con.close()

        env = {"HOME": self.home}
        sid, path = observer_adapter.find_opencode_session("/repo/x", created_ms=1500000, home=self.home, now=2001.0, env=env)
        self.assertEqual(sid, "new-s")
        self.assertEqual(path, os.path.realpath(db))

        act = observer_adapter.read_activity("t3", turns=3, agent_kind="opencode", cwd="/repo/x", created_ms=1500000, home=self.home, now=2001.0, env=env)
        self.assertEqual(act["source"], "transcript")
        self.assertEqual(act["session_id"], "new-s")
        self.assertEqual(len(act["turns"]), 2)

        # Two sessions created after created_ms -> ambiguous -> None
        sid2, _ = observer_adapter.find_opencode_session("/repo/x", created_ms=500000, home=self.home, now=2001.0, env=env)
        self.assertIsNone(sid2)

    def test_validate_transcript_path_rejects_symlinks_and_secrets(self):
        proj = os.path.join(self.home, ".claude", "projects", "-repo")
        os.makedirs(proj)
        outside = os.path.join(self.tmp, "outside.jsonl")
        with open(outside, "w") as f:
            f.write("{}\n")
        sym = os.path.join(proj, "sym.jsonl")
        os.symlink(outside, sym)
        self.assertIsNone(observer_adapter.validate_transcript_path(sym, "claude", home=self.home))

        secret = os.path.join(proj, "auth.json")
        with open(secret, "w") as f:
            f.write("{}\n")
        self.assertIsNone(observer_adapter.validate_transcript_path(secret, "claude", home=self.home))

        good = os.path.join(proj, "real.jsonl")
        with open(good, "w") as f:
            f.write("{}\n")
        self.assertEqual(observer_adapter.validate_transcript_path(good, "claude", home=self.home), os.path.realpath(good))

    def test_parse_dialog_claude_codex_opencode_agy_and_raw_lens_fallback(self):
        # Claude permission dialog
        claude_scr = (
            "────────────────────\n"
            "Bash command\n"
            "  git push origin feat/v1-6\n"
            "Do you want to proceed?\n"
            "❯ 1. Yes\n"
            "  2. Yes, allow all bash commands for this session\n"
            "  3. No\n"
            "Enter to confirm · Esc to cancel\n"
        )
        d = observer_adapter.parse_dialog("claude", claude_scr, {"state": "blocked", "kind": "permission"}, tab="t1", clock=lambda: 1700000000)
        self.assertIsNotNone(d)
        self.assertEqual(d["kind"], "permission")
        self.assertEqual(d["risk"], "medium")
        self.assertIsNone(d["fallback"])
        self.assertEqual([o["id"] for o in d["options"]], ["allow_once", "allow_session", "deny"])
        self.assertEqual([o["key"] for o in d["options"]], ["1", "2", "3"])

        # Codex dialog without OSC status (STATUS=none) + high risk command
        codex_scr = (
            "Would you like to run the following command?\n"
            "  rm -rf build/cache\n"
            "1. Yes, proceed\n"
            "2. Yes, and don't ask again\n"
            "3. No\n"
            "Press enter to confirm\n"
        )
        dc = observer_adapter.parse_dialog("codex", codex_scr, status=None, tab="t2", clock=lambda: 1700000001)
        self.assertIsNotNone(dc)
        self.assertEqual(dc["risk"], "high")
        self.assertIsNone(dc["fallback"])
        self.assertEqual(len(dc["options"]), 3)

        # OpenCode bracketed options
        oc_scr = "Permission required: edit src/main.py\n[a] Allow once  [s] Allow always  [d] Deny\n"
        do = observer_adapter.parse_dialog("opencode", oc_scr, status=None, tab="t3", clock=lambda: 1700000002)
        self.assertIsNotNone(do)
        self.assertIsNone(do["fallback"])
        self.assertEqual(len(do["options"]), 3)

        # Agy dialog
        agy_scr = "Do you want to run tests?\n1. Allow once\n2. Allow for session\n3. Deny\nEnter to confirm\n"
        da = observer_adapter.parse_dialog("agy", agy_scr, status={"state": "blocked"}, tab="t4", clock=lambda: 1700000003)
        self.assertIsNotNone(da)
        self.assertIsNone(da["fallback"])
        self.assertEqual([o["id"] for o in da["options"]], ["allow_once", "allow_session", "deny"])

        # Safe fallback: blocked status with unparseable screen -> options=[] + fallback="raw_lens"
        df = observer_adapter.parse_dialog("claude", "Custom unknown prompt...", status={"state": "blocked", "kind": "permission"}, tab="t5")
        self.assertIsNotNone(df)
        self.assertEqual(df["options"], [])
        self.assertEqual(df["fallback"], "raw_lens")

        # Idle screen with no dialog -> None
        self.assertIsNone(observer_adapter.parse_dialog("claude", "❯ ready\n", status={"state": "idle"}, tab="t1"))


if __name__ == "__main__":
    unittest.main()
