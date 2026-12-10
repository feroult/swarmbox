"""container/addons/codex/agent/mcp.sh: the box's MCP servers as a managed block of ${CODEX_HOME:-~/.codex}/config.toml (docs/mcp.md).

Runs in a mktemp HOME; the TOML written is read back with tomllib. Run with: python3 -W error tests/fast/test_addon_codex.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import tomllib
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

MCP_SH = os.path.join(ROOT, "container", "addons", "codex", "agent", "mcp.sh")
USER_PART = '''model = "gpt-5"

[projects."/home/x"]
trust_level = "trusted"

[mcp_servers.mine]
command = "my-own"
'''


class CodexMcp(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.mkdtemp(prefix="codex-mcp-")
        self.addCleanup(shutil.rmtree, self.home, ignore_errors=True)
        self.src = os.path.join(self.home, "mcp-servers.json")
        self.conf = os.path.join(self.home, ".codex", "config.toml")

    def run_sh(self, servers=None, **env):
        if servers is not None:
            with open(self.src, "w") as f:
                json.dump({"mcpServers": servers}, f)
        e = {"PATH": os.environ["PATH"], "HOME": self.home, "SWARMBOX_MCP_FILE": self.src}
        e.update(env)
        return subprocess.run(["bash", MCP_SH], env=e, capture_output=True, text=True, timeout=30)

    def read(self):
        with open(self.conf) as f:
            return f.read()

    def test_servers_become_tables_and_the_users_part_stays(self):
        os.makedirs(os.path.dirname(self.conf))
        with open(self.conf, "w") as f:
            f.write(USER_PART)
        servers = {"cdp": {"command": "swarmbox-mcp-lazy", "args": ["chrome-devtools-mcp", "--headless"], "env": {"A": "x \"q\" é"}},
                   "remote": {"command": "swarmbox-mcp", "args": ["run", "remote"]},
                   "mine": {"command": "the-box-one"}}
        r = self.run_sh(servers)
        self.assertEqual(r.returncode, 0, r.stderr)
        doc = tomllib.loads(self.read())
        self.assertEqual(doc["model"], "gpt-5")
        self.assertEqual(doc["projects"]["/home/x"], {"trust_level": "trusted"})
        self.assertEqual(doc["mcp_servers"]["cdp"], servers["cdp"])
        self.assertEqual(doc["mcp_servers"]["remote"], servers["remote"])
        self.assertEqual(doc["mcp_servers"]["mine"], {"command": "my-own"})   # the user's table of the same name wins
        self.assertTrue(self.read().startswith(USER_PART.rstrip("\n")))

    def test_rewriting_moves_the_block_to_the_end_and_an_empty_list_removes_it(self):
        self.run_sh({"a": {"command": "x"}})
        with open(self.conf, "a") as f:
            f.write('approval_policy = "never"\n')   # a root key the user appended after the block
        self.run_sh({"a": {"command": "x"}, "b": {"command": "y"}})
        doc = tomllib.loads(self.read())
        self.assertEqual(doc["approval_policy"], "never")
        self.assertEqual(sorted(doc["mcp_servers"]), ["a", "b"])
        self.run_sh({})
        self.assertEqual(tomllib.loads(self.read()), {"approval_policy": "never"})

    def test_no_list_and_no_file_writes_nothing_and_a_bad_list_is_an_error(self):
        r = self.run_sh()
        self.assertEqual(r.returncode, 0)
        self.assertFalse(os.path.exists(self.conf))
        with open(self.src, "w") as f:
            f.write("[]")
        self.assertEqual(self.run_sh().returncode, 1)

    def test_codex_home_is_honoured(self):
        alt = os.path.join(self.home, "alt")
        self.run_sh({"a": {"command": "x"}}, CODEX_HOME=alt)
        self.assertTrue(os.path.exists(os.path.join(alt, "config.toml")))


if __name__ == "__main__":
    unittest.main()
