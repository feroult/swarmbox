"""Unified per-agent authentication (swarmbox_agent_auth.py), Sysop unification, and shell env injection."""
import json
import os
import stat
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

SCRIPTS = os.path.join(ROOT, "container", "scripts")
SYSOP_LIB = os.path.join(ROOT, "container", "addons", "sysop", "lib")
for _p in (SCRIPTS, SYSOP_LIB):
    if _p not in sys.path:
        sys.path.insert(0, _p)

import swarmbox_agent_auth as auth  # noqa: E402
import swarmbox_agents  # noqa: E402
from swarmbox_sysop import connect as sysop_connect  # noqa: E402


class TestAgentAuth(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-auth-")
        self.addCleanup(lambda: subprocess.run(["rm", "-rf", self.tmp], check=False))
        self.home = os.path.join(self.tmp, "home")
        self.state = os.path.join(self.tmp, "state")
        self.run_dir = os.path.join(self.tmp, "run")
        os.makedirs(self.home, exist_ok=True)
        self.env = {
            "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
            "HOME": self.home,
            "SB_STATE_DIR": self.state,
            "SB_RUN_DIR": self.run_dir,
            "XDG_CONFIG_HOME": os.path.join(self.tmp, "config"),
            "XDG_DATA_HOME": os.path.join(self.tmp, "data"),
            "XDG_STATE_HOME": os.path.join(self.tmp, "xdg-state"),
            "SWARMBOX_TEST_IMAGE_ADDONS": os.path.join(ROOT, "container", "addons"),
            "SWARMBOX_TEST_USER_ADDONS": os.path.join(self.tmp, "user-addons"),
            "SWARMBOX_TEST_IMAGE_STATE": os.path.join(self.tmp, "image-state"),
        }

    def test_save_and_disconnect_syncs_sysop_for_brain_agents(self):
        auth.save("claude", "CLAUDE_CODE_OAUTH_TOKEN", "sk-ant-oat-test-1234567890", via="oauth", env=self.env)
        jp = auth.auth_json_path("claude", self.env)
        ep = auth.auth_env_path("claude", self.env)
        self.assertEqual(stat.S_IMODE(os.stat(jp).st_mode), 0o600)
        self.assertEqual(stat.S_IMODE(os.stat(ep).st_mode), 0o600)

        # Sysop brain immediately sees the unified login
        opts = {"agent": "claude", "secrets": ["ANTHROPIC_API_KEY", "CLAUDE_CODE_OAUTH_TOKEN"], "connect": {"cmd": "claude setup-token"}}
        self.assertEqual(sysop_connect.login_env(opts, self.env), {"CLAUDE_CODE_OAUTH_TOKEN": "sk-ant-oat-test-1234567890"})
        self.assertEqual(sysop_connect.login_state(opts, self.env)["via"], "saved")

        # Disconnecting removes both agent-auth and sysop login
        self.assertTrue(auth.disconnect("claude", self.env))
        self.assertFalse(os.path.exists(jp))
        self.assertFalse(os.path.exists(ep))
        self.assertEqual(sysop_connect.login_env(opts, self.env), {})

    def test_sysop_connect_save_populates_agent_auth_for_tabs(self):
        sysop_connect.save(self.env, "claude", "CLAUDE_CODE_OAUTH_TOKEN", "sk-ant-oat-from-sysop-999")
        rec = auth.saved("claude", self.env)
        self.assertIsNotNone(rec)
        self.assertEqual(rec["token"], "sk-ant-oat-from-sysop-999")
        self.assertTrue(os.path.isfile(auth.auth_env_path("claude", self.env)))

    def test_status_detects_env_saved_file_and_none(self):
        # Metadata-only .claude.json (written by install) is NOT a login
        with open(os.path.join(self.home, ".claude.json"), "w", encoding="utf-8") as f:
            f.write('{"installMethod":"native","firstStartTime":"2026-12-08T22:00:00Z"}')
        raw0 = auth.status_all(self.env)
        self.assertEqual([a["id"] for a in raw0["agents"]], ["claude", "codex", "agy", "opencode", "grok", "copilot"])
        st0 = {a["id"]: a for a in raw0["agents"]}
        self.assertEqual(st0["claude"]["via"], "none")
        self.assertFalse(st0["claude"]["connected"])
        self.assertEqual(st0["codex"]["via"], "none")

        # File-based login (e.g. ~/.codex/auth.json)
        os.makedirs(os.path.join(self.home, ".codex"), exist_ok=True)
        with open(os.path.join(self.home, ".codex", "auth.json"), "w", encoding="utf-8") as f:
            f.write('{"token":"ok"}')
        st1 = {a["id"]: a for a in auth.status_all(self.env)["agents"]}
        self.assertEqual(st1["codex"]["via"], "file")
        self.assertTrue(st1["codex"]["connected"])

        # Saved login
        auth.save("claude", "ANTHROPIC_API_KEY", "sk-ant-api-123", via="apikey", env=self.env)
        st2 = {a["id"]: a for a in auth.status_all(self.env)["agents"]}
        self.assertEqual(st2["claude"]["via"], "saved")

        # Host env wins over saved
        env_host = dict(self.env, ANTHROPIC_API_KEY="sk-host-wins")
        st3 = {a["id"]: a for a in auth.status_all(env_host)["agents"]}
        self.assertEqual(st3["claude"]["via"], "env")

    def test_a_login_kept_in_keys_of_the_agents_state_file(self):
        # SECRET_FILES=PATH:KEY,KEY: the file (JSON with // comment lines) is there before any login and holds the agent's other state
        d = os.path.join(self.env["SWARMBOX_TEST_USER_ADDONS"], "keyed", "agent")
        os.makedirs(d)
        with open(os.path.join(d, "..", "addon.conf"), "w") as f:
            f.write('SCHEMA=1\nNAME=keyed\nDESCRIPTION="test"\nVERSION=1.0\nCOMMANDS="keyed"\n')
        with open(os.path.join(d, "agent.conf"), "w") as f:
            f.write('ID=keyed\nAUTH_DEVICE_CMD="keyed login"\nSECRET_FILES=".keyed/state.json:tokens,user"\n')
        state = os.path.join(self.home, ".keyed", "state.json")
        os.makedirs(os.path.dirname(state))
        ag = swarmbox_agents.get("keyed", self.env)

        def write(text):
            with open(state, "w") as f:
                f.write(text)

        write('// managed by the agent\n{"trusted": ["/w"], "tokens": {}}\n')
        self.assertEqual(auth.status_of(ag, self.env)["via"], "none", "state without a login")
        write('// managed by the agent\n{"trusted": ["/w"], "tokens": {"h": {"token": "t"}}, "user": {"login": "u"}}\n')
        self.assertEqual(auth.status_of(ag, self.env)["via"], "file")
        self.assertTrue(auth.disconnect("keyed", self.env))
        self.assertEqual(auth.status_of(ag, self.env)["via"], "none")
        with open(state) as f:
            self.assertEqual(json.load(f), {"trusted": ["/w"]}, "a logout removes the login keys only")

    def test_shell_wrapper_injects_saved_auth_and_host_env_wins(self):
        auth.save("claude", "CLAUDE_CODE_OAUTH_TOKEN", "sk-saved-token", via="oauth", env=self.env)
        fake_bin = os.path.join(self.tmp, "bin")
        os.makedirs(fake_bin, exist_ok=True)
        claude_bin = os.path.join(fake_bin, "claude")
        with open(claude_bin, "w", encoding="utf-8") as f:
            f.write("#!/bin/sh\nprintf '%s' \"${CLAUDE_CODE_OAUTH_TOKEN:-UNSET}\"\n")
        os.chmod(claude_bin, 0o755)

        sh_code = swarmbox_agents.shell_functions(self.env)
        run_env = dict(self.env, PATH=fake_bin + ":" + self.env["PATH"], SWARMBOX_CONTEXT="0")

        r1 = subprocess.run(["bash", "-c", sh_code + "\nclaude -p hi"], env=run_env, capture_output=True, text=True, check=True)
        self.assertEqual(r1.stdout, "sk-saved-token")

        run_env_host = dict(run_env, CLAUDE_CODE_OAUTH_TOKEN="sk-host-override")
        r2 = subprocess.run(["bash", "-c", sh_code + "\nclaude -p hi"], env=run_env_host, capture_output=True, text=True, check=True)
        self.assertEqual(r2.stdout, "sk-host-override")

    def test_custom_openai_endpoint_writes_and_cleans_opencode_config(self):
        auth.save_custom_endpoint("opencode", "https://llm.example.com/v1", "qwen3-coder", "sk-custom-1", env=self.env)
        cfg = os.path.join(self.home, ".config", "opencode", "opencode.json")
        self.assertTrue(os.path.isfile(cfg))
        self.assertEqual(stat.S_IMODE(os.stat(cfg).st_mode), 0o600)
        import json
        with open(cfg, encoding="utf-8") as f:
            doc = json.load(f)
        self.assertEqual(doc["model"], "custom/qwen3-coder")
        self.assertEqual(doc["provider"]["custom"]["options"]["baseURL"], "https://llm.example.com/v1")
        st = {a["id"]: a for a in auth.status_all(self.env)["agents"]}
        self.assertEqual(st["opencode"]["via"], "saved")
        self.assertEqual(st["opencode"]["saved_via"], "custom")

        self.assertTrue(auth.disconnect("opencode", self.env))
        with open(cfg, encoding="utf-8") as f:
            doc2 = json.load(f)
        self.assertNotIn("provider", doc2)
        self.assertNotIn("model", doc2)


if __name__ == "__main__":
    unittest.main()
