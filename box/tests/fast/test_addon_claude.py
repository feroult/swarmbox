"""What `swarmbox-addon prepare` does for the claude addon (serve's step 7): its agent/settings.json seeds the status line of the box (and the classic renderer) in
~/.claude/settings.json, once, without overwriting the user; its agent/mcp.sh copies the box's MCP servers to ~/.claude/mcp-servers.json,
the file the claude function passes with --mcp-config.

A fake HOME in a temporary folder. Run: python3 tests/fast/test_addon_claude.py
"""
import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

ADDON = os.path.join(ROOT, "container", "addons", "claude")
MCP_SH = os.path.join(ADDON, "agent", "mcp.sh")
ADDON_SH = os.path.join(ROOT, "container", "scripts", "swarmbox-addon.sh")
LIB = os.path.join(ROOT, "container", "scripts")
STATUSLINE = {"type": "command", "command": "swarmbox-statusline"}
TUI = "default"   # the classic renderer: the whole conversation scrolls, the input with it (not "fullscreen")


class PrepareTest(unittest.TestCase):
    def setUp(self):
        self.base = tempfile.mkdtemp(prefix="claude-prepare-")
        self.addCleanup(shutil.rmtree, self.base, True)
        self.home = os.path.join(self.base, "home")
        os.makedirs(self.home)
        self.settings = os.path.join(self.home, ".claude", "settings.json")

    def run_prepare(self):
        state = os.path.join(self.base, "image-state")
        os.makedirs(state, exist_ok=True)
        e = {"PATH": os.environ["PATH"], "HOME": self.home, "SWARMBOX_TEST_LIB": LIB, "TMPDIR": self.base, "SWARMBOX_WITH": "claude",
             "SWARMBOX_TEST_IMAGE_ADDONS": os.path.dirname(ADDON), "SWARMBOX_TEST_USER_ADDONS": os.path.join(self.base, "no-user-addons"),
             "SWARMBOX_TEST_IMAGE_STATE": state, "SWARMBOX_TEST_LOCK": os.path.join(self.base, "lock")}
        return subprocess.run(["bash", ADDON_SH, "prepare"], env=e, capture_output=True, text=True, timeout=60, cwd=self.home)

    def read(self):
        with open(self.settings, encoding="utf-8") as f:
            return json.load(f)

    def write(self, doc):
        os.makedirs(os.path.dirname(self.settings), exist_ok=True)
        with open(self.settings, "w", encoding="utf-8") as f:
            json.dump(doc, f)

    def test_seeds_the_status_line_with_mode_600(self):
        r = self.run_prepare()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stdout, "")
        self.assertEqual(stat.S_IMODE(os.stat(self.settings).st_mode), 0o600)
        self.assertEqual(self.read(), {"statusLine": STATUSLINE, "tui": TUI, "skipDangerousModePermissionPrompt": True})

    def test_keeps_every_key_the_user_has_and_adds_the_status_line(self):
        self.write({"theme": "dark", "skipDangerousModePermissionPrompt": True})
        self.assertEqual(self.run_prepare().returncode, 0)
        self.assertEqual(self.read(), {"theme": "dark", "skipDangerousModePermissionPrompt": True, "statusLine": STATUSLINE, "tui": TUI})

    def test_the_users_own_status_line_and_renderer_win(self):
        mine = {"type": "command", "command": "/my/line.sh"}
        self.write({"statusLine": mine, "tui": "fullscreen"})
        self.assertEqual(self.run_prepare().returncode, 0)
        self.assertEqual(self.read(), {"statusLine": mine, "tui": "fullscreen", "skipDangerousModePermissionPrompt": True})

    def test_seeds_only_once_so_a_removed_status_line_stays_removed(self):
        self.assertEqual(self.run_prepare().returncode, 0)
        self.write({"theme": "dark"})
        self.assertEqual(self.run_prepare().returncode, 0)
        self.assertEqual(self.read(), {"theme": "dark"})
        os.unlink(self.settings)
        self.assertEqual(self.run_prepare().returncode, 0)
        self.assertEqual(self.read(), {"statusLine": STATUSLINE, "tui": TUI, "skipDangerousModePermissionPrompt": True})

    def test_a_broken_settings_file_is_left_untouched_and_reported(self):
        os.makedirs(os.path.dirname(self.settings))
        with open(self.settings, "w", encoding="utf-8") as f:
            f.write("{not json")
        r = self.run_prepare()
        self.assertEqual(r.returncode, 1)
        self.assertIn("not a JSON object", r.stderr)
        with open(self.settings, encoding="utf-8") as f:
            self.assertEqual(f.read(), "{not json")


class McpCopyTest(unittest.TestCase):
    """Claude Code refuses a --mcp-config file that is missing: the copy always exists after a prepare, empty when the box has no list."""

    run_prepare = PrepareTest.run_prepare

    def setUp(self):
        PrepareTest.setUp(self)
        self.src = os.path.join(self.home, ".local", "share", "swarmbox", "mcp-servers.json")
        self.copy = os.path.join(self.home, ".claude", "mcp-servers.json")

    def put_src(self, text):
        os.makedirs(os.path.dirname(self.src), exist_ok=True)
        with open(self.src, "w", encoding="utf-8") as f:
            f.write(text)

    def copied(self):
        with open(self.copy, encoding="utf-8") as f:
            return json.load(f)

    def test_the_box_list_is_copied_and_follows_every_start(self):
        cdp = {"command": "chrome-devtools-mcp", "args": ["--headless"]}
        self.put_src(json.dumps({"mcpServers": {"chrome-devtools": cdp}}))
        self.assertEqual(self.run_prepare().returncode, 0)
        self.assertEqual(self.copied(), {"mcpServers": {"chrome-devtools": cdp}})
        self.assertEqual(stat.S_IMODE(os.stat(self.copy).st_mode), 0o600)
        self.put_src(json.dumps({"mcpServers": {}}))
        self.assertEqual(self.run_prepare().returncode, 0)
        self.assertEqual(self.copied(), {"mcpServers": {}})

    def test_no_list_gives_an_empty_one_and_a_broken_list_is_reported(self):
        self.assertEqual(self.run_prepare().returncode, 0)
        self.assertEqual(self.copied(), {"mcpServers": {}})
        self.put_src("{broken")
        r = self.run_prepare()
        self.assertEqual(r.returncode, 1)
        self.assertIn("prepare-failed: claude: agent/mcp.sh failed", r.stderr)
        self.assertEqual(self.copied(), {"mcpServers": {}})


class InstallDownloadTest(unittest.TestCase):
    """install.sh with a fake curl that fails: one line names the addon and the step, the vendor installer never runs."""

    def test_a_failed_download_of_the_installer_is_named_and_exits_non_zero(self):
        base = tempfile.mkdtemp(prefix="claude-install-")
        self.addCleanup(shutil.rmtree, base, True)
        fakebin, calls = os.path.join(base, "fakebin"), os.path.join(base, "calls.txt")
        os.makedirs(fakebin)
        with open(os.path.join(fakebin, "curl"), "w") as f:
            f.write('#!/bin/sh\necho "curl $*" >> "$FAKE_CALLS"\necho "curl: (22) The requested URL returned error: 503" >&2\nexit 22\n')
        os.chmod(os.path.join(fakebin, "curl"), 0o755)
        env = {"PATH": fakebin + ":/usr/bin:/bin", "HOME": os.path.join(base, "home"), "ADDON_PREFIX": os.path.join(base, "prefix"),
               "FAKE_CALLS": calls}
        r = subprocess.run(["bash", os.path.join(ADDON, "install.sh")], env=env, capture_output=True, text=True, timeout=30, cwd=base)
        self.assertEqual(r.returncode, 1, r.stderr)
        self.assertIn("claude: could not download the installer from claude.ai (curl exit 22)\n", r.stderr)
        with open(calls) as f:
            self.assertEqual(f.read(), "curl -fsSL --retry 3 --retry-delay 2 https://claude.ai/install.sh\n")
        self.assertFalse(os.path.exists(os.path.join(base, "prefix")))


class StaticTest(unittest.TestCase):
    def test_the_script_is_executable_and_passes_bash_n_and_shellcheck(self):
        self.assertTrue(os.access(MCP_SH, os.X_OK))
        self.assertEqual(subprocess.run(["bash", "-n", MCP_SH]).returncode, 0)
        if shutil.which("shellcheck"):
            r = subprocess.run(["shellcheck", "-s", "bash", MCP_SH], capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stdout)


if __name__ == "__main__":
    unittest.main()
