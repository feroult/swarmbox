"""swarmbox-mcp generate (container/scripts/swarmbox_mcp.py), the generator of the box's list of MCP servers, <workspace>/.local/share/swarmbox/mcp-servers.json
(each agent addon gives it to its agent: Claude Code's copy is <workspace>/.claude/mcp-servers.json, see tests/fast/test_addon_claude.py).

Everything runs in mktemp directories: HOME (the workspace), the XDG folders and a copy of the registry. Nothing touches the
real configuration. Run with: python3 -W error tests/fast/test_mcp_registry.py
"""
import contextlib
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

sys.path.insert(0, os.path.join(ROOT, "container", "scripts"))
import swarmbox_mcp  # noqa: E402

GEN = os.path.join(ROOT, "container", "scripts", "swarmbox-mcp.py")
IMAGE_REG = os.path.join(ROOT, "container", "mcp")


def put(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(text)


def read(path):
    with open(path) as f:
        return f.read()


class McpCase(unittest.TestCase):
    def setUp(self):
        self.base = tempfile.mkdtemp(prefix="mcp-test-")
        self.addCleanup(shutil.rmtree, self.base, ignore_errors=True)
        self.home = os.path.join(self.base, "home")
        self.reg = os.path.join(self.base, "registry")
        os.makedirs(self.home)
        shutil.copytree(IMAGE_REG, self.reg)
        self.out = os.path.join(self.home, ".local", "share", "swarmbox", "mcp-servers.json")
        self.user = os.path.join(self.home, ".config", "swarmbox", "mcp")

    def run_gen(self, process=False, **extra):
        """`swarmbox-mcp` with no argument, as serve runs it: in this process, or as a process of its own"""
        env = {"PATH": os.environ["PATH"], "HOME": self.home, "SWARMBOX_TEST_MCP_DIR": self.reg, "LANG": "C.UTF-8", **extra}
        if process:
            return subprocess.run([sys.executable, GEN], env=env, capture_output=True, text=True, timeout=30)
        out, err = io.StringIO(), io.StringIO()
        with mock.patch.dict(os.environ, env, clear=True), contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            rc = swarmbox_mcp.main([], self_path=GEN)
        return subprocess.CompletedProcess([GEN], rc, out.getvalue(), err.getvalue())

    def data(self):
        return json.loads(read(self.out))

    def isolated(self):
        """the isolated browser mode: each server starts its own Chromium (the default is the shared one)"""
        put(os.path.join(self.home, ".config", "swarmbox", "browser.json"), '{"mode": "isolated"}')

    # -- the image file ------------------------------------------------------------------------------------------------
    def test_image_file_has_the_design_shape(self):
        c = json.loads(read(os.path.join(IMAGE_REG, "chrome-devtools", "config.json")))
        self.assertEqual(c["command"], "chrome-devtools-mcp")
        self.assertEqual(c["browserUrlArgs"], ["--browserUrl=${BROWSER_URL}"])
        self.assertEqual(c["env"], {"CHROME_DEVTOOLS_MCP_NO_USAGE_STATISTICS": "1"})   # no telemetry, no watchdog process
        self.assertIn("--executablePath=/usr/bin/chromium", c["args"])
        self.assertIn("--headless", c["args"])
        self.assertIs(c["lazy"], True)        # ~110 MB per agent session while idle: started at its first tool call

    # -- generation ------------------------------------------------------------------------------------------------------
    def test_default_output(self):
        r = self.run_gen()
        self.assertEqual(r.returncode, 0, r.stderr)
        d = self.data()
        self.assertEqual(list(d), ["mcpServers"])
        e = d["mcpServers"]["chrome-devtools"]
        self.assertNotIn("browserUrlArgs", e)
        self.assertNotIn("enabled", e)
        self.assertNotIn("lazy", e)
        # the shared browser is the default: the Web Studio's Browser page shows what the agents do
        self.assertEqual(e["command"], "/usr/local/lib/swarmbox/bin/swarmbox-mcp-lazy")
        self.assertEqual(e["args"], ["/usr/local/lib/swarmbox/bin/swarmbox-browser", "mcp", "--", "chrome-devtools-mcp", "--browserUrl=http://127.0.0.1:9222"])
        self.assertEqual(e["env"], {"CHROME_DEVTOOLS_MCP_NO_USAGE_STATISTICS": "1"})

    def test_isolated_mode_gives_each_session_its_own_chromium(self):
        self.isolated()
        r = self.run_gen()
        self.assertEqual(r.returncode, 0, r.stderr)
        d = self.data()
        self.assertEqual(list(d), ["mcpServers"])
        e = d["mcpServers"]["chrome-devtools"]
        self.assertEqual((e["command"], e["args"][0]), ("/usr/local/lib/swarmbox/bin/swarmbox-mcp-lazy", "chrome-devtools-mcp"))
        self.assertIn("--chromeArg=--no-sandbox", e["args"])
        self.assertEqual(e["env"], {"CHROME_DEVTOOLS_MCP_NO_USAGE_STATISTICS": "1"})

    def test_browser_url_replaces_args(self):
        r = self.run_gen(SWARMBOX_BROWSER_URL="http://host.example:9222")
        self.assertEqual(r.returncode, 0, r.stderr)
        e = self.data()["mcpServers"]["chrome-devtools"]
        self.assertEqual(e["args"], ["chrome-devtools-mcp", "--browserUrl=http://host.example:9222"])
        self.assertEqual(e["env"], {"CHROME_DEVTOOLS_MCP_NO_USAGE_STATISTICS": "1"})   # the env stays when the args are replaced

    def test_shared_browser_mode_runs_the_browser_client_through_swarmbox_browser(self):
        put(os.path.join(self.home, ".config", "swarmbox", "browser.json"), '{"mode": "shared", "port": 9333}')
        r = self.run_gen()
        self.assertEqual(r.returncode, 0, r.stderr)
        e = self.data()["mcpServers"]["chrome-devtools"]
        self.assertEqual(e["command"], "/usr/local/lib/swarmbox/bin/swarmbox-mcp-lazy")    # still started at the first tool call, and Chromium with it
        self.assertEqual(e["args"], ["/usr/local/lib/swarmbox/bin/swarmbox-browser", "mcp", "--", "chrome-devtools-mcp", "--browserUrl=http://127.0.0.1:9333"])
        self.assertEqual(e["env"], {"CHROME_DEVTOOLS_MCP_NO_USAGE_STATISTICS": "1"})

    def test_a_remote_browser_wins_over_the_shared_mode(self):
        put(os.path.join(self.home, ".config", "swarmbox", "browser.json"), '{"mode": "shared"}')
        self.run_gen(SWARMBOX_BROWSER_URL="http://host.example:9222")
        e = self.data()["mcpServers"]["chrome-devtools"]
        self.assertEqual(e["args"], ["chrome-devtools-mcp", "--browserUrl=http://host.example:9222"])

    def test_the_unprefixed_browser_url_is_not_read(self):
        self.isolated()
        r = self.run_gen(BROWSER_URL="http://host.example:9222")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("--headless", self.data()["mcpServers"]["chrome-devtools"]["args"])

    def test_off_switch_drops_the_entry(self):
        put(os.path.join(self.user, "chrome-devtools", "config.json"), '{"enabled": false}')
        r = self.run_gen()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.data(), {"mcpServers": {}})

    def test_user_fields_override_the_image(self):
        self.isolated()
        put(os.path.join(self.user, "chrome-devtools", "config.json"), '{"args": ["--foo"], "env": {"A": "1"}}')
        self.run_gen()
        e = self.data()["mcpServers"]["chrome-devtools"]
        self.assertEqual(e["args"], ["chrome-devtools-mcp", "--foo"])
        self.assertEqual(e["env"], {"A": "1"})
        self.assertEqual(e["command"], "/usr/local/lib/swarmbox/bin/swarmbox-mcp-lazy")

    def test_lazy_false_runs_the_server_itself_and_a_user_server_can_be_lazy(self):
        self.isolated()
        put(os.path.join(self.user, "chrome-devtools", "config.json"), '{"lazy": false}')
        put(os.path.join(self.user, "mine", "config.json"), '{"command": "my-mcp", "lazy": true}')
        self.run_gen()
        d = self.data()["mcpServers"]
        self.assertEqual(d["chrome-devtools"]["command"], "chrome-devtools-mcp")
        self.assertNotIn("lazy", d["chrome-devtools"])
        self.assertEqual(d["mine"], {"command": "/usr/local/lib/swarmbox/bin/swarmbox-mcp-lazy", "args": ["my-mcp"]})

    def test_user_only_server_is_added(self):
        put(os.path.join(self.user, "mine", "config.json"), '{"command": "my-mcp", "args": ["x"]}')
        r = self.run_gen()
        self.assertEqual(r.returncode, 0, r.stderr)
        d = self.data()["mcpServers"]
        self.assertEqual(d["mine"], {"command": "my-mcp", "args": ["x"]})
        self.assertIn("chrome-devtools", d)

    def test_malformed_user_json_gives_one_warning_and_the_others_still_generate(self):
        put(os.path.join(self.user, "broken", "config.json"), "{not json")
        put(os.path.join(self.user, "mine", "config.json"), '{"command": "my-mcp"}')
        r = self.run_gen(process=True)
        self.assertEqual(r.returncode, 1)  # the file is written, the exit status tells serve to log a health line
        self.assertEqual(len([l for l in r.stderr.splitlines() if "broken" in l]), 1, r.stderr)
        self.assertEqual(sorted(self.data()["mcpServers"]), ["chrome-devtools", "mine"])

    # -- writing -----------------------------------------------------------------------------------------------------------
    def test_failure_to_write_leaves_no_partial_file_and_keeps_the_old_one(self):
        put(self.out, '{"mcpServers": {"old": {"command": "x"}}}')
        os.chmod(os.path.dirname(self.out), 0o500)
        self.addCleanup(os.chmod, os.path.dirname(self.out), 0o700)
        if os.access(os.path.dirname(self.out), os.W_OK):
            self.skipTest("running as a user that ignores directory permissions")
        r = self.run_gen()
        self.assertNotEqual(r.returncode, 0)
        self.assertEqual(read(self.out), '{"mcpServers": {"old": {"command": "x"}}}')
        self.assertEqual(os.listdir(os.path.dirname(self.out)), ["mcp-servers.json"])


if __name__ == "__main__":
    unittest.main()
