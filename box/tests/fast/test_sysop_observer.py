"""What an agent in a tab did, read from its own files (observer_adapter.py): which session a tab holds, what was said in it, and what is never read.
Run with: python3 -W error tests/fast/test_sysop_observer.py"""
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

from swarmbox_sysop import observer_adapter  # noqa: E402

STATUSLINE = os.path.join(ROOT, "container", "scripts", "swarmbox-statusline.sh")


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


if __name__ == "__main__":
    unittest.main()
