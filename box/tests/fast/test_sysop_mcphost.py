"""The MCP server of a goal, which the service runs outside what shuts the model in, and the proxy the model starts, which goes from the server of one goal to
that of the next (mcphost.py, mcpproxy.py).
Run with: python3 -W error tests/fast/test_sysop_mcphost.py"""
import json
import os
import socket
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import sysop_support as ss  # noqa: E402
from swarmbox_sysop import ipc, mcphost, mcpproxy  # noqa: E402


class _Goals(unittest.TestCase):
    def setUp(self):
        self.e = ss.Env()
        self.addCleanup(self.e.cleanup)
        self.pth = self.e.paths.make()
        self.sock = self.pth.mcp_socket("session-default")

    def host(self, gid):
        gdir = os.path.join(self.pth.goals, gid)
        os.makedirs(gdir, 0o700)
        ctx = os.path.join(gdir, "context.json")
        ipc.write_json(ctx, {"goal": gid, "source": "cli", "goal_dir": gdir, "audit": self.pth.audit})
        h = mcphost.McpHost(self.sock, mcphost.server_env(ctx, self.pth, ss.LIB, base=dict(os.environ, **self.e.env)))
        h.start()
        self.addCleanup(h.stop)
        return h


class Host(_Goals):
    def test_one_connection_only_on_a_private_socket(self):
        self.host("g1")
        self.assertEqual(oct(os.stat(self.sock).st_mode & 0o777), "0o600")
        a = socket.socket(socket.AF_UNIX)
        a.connect(self.sock)
        self.addCleanup(a.close)
        a.sendall(b'{"jsonrpc":"2.0","id":1,"method":"ping"}\n')
        self.assertIn(b'"id": 1', a.recv(4096))
        self.assertTrue(ss.wait_for(lambda: not os.path.exists(self.sock), 3))
        b = socket.socket(socket.AF_UNIX)
        self.addCleanup(b.close)
        with self.assertRaises(OSError):
            b.connect(self.sock)

    def test_one_that_does_not_come_to_listen_is_an_error(self):
        with self.assertRaisesRegex(mcphost.McpHostError, "too long"):
            mcphost.McpHost("/tmp/" + "x" * 120 + ".sock", {}).start()
        with self.assertRaisesRegex(mcphost.McpHostError, "ended before it listened"):
            mcphost.McpHost(self.sock, {"PATH": "/usr/bin:/bin", "PYTHONPATH": "/nowhere"}).start()

    def test_its_environment_is_the_box_s_without_the_login_of_an_agent(self):
        base = {"PATH": "/a", "SWARMBOX_TEST_CORE_SOCKET": "/x/box.sock", "SB_BUS_SOCKET": "/x/bus.sock", "CLAUDE_CODE_OAUTH_TOKEN": "tok", "GH_TOKEN": "t"}
        env = mcphost.server_env("/c.json", self.pth, "/lib", base=base)
        self.assertEqual((env["SWARMBOX_TEST_CORE_SOCKET"], env["SWARMBOX_SYSOP_CONTEXT"]), ("/x/box.sock", "/c.json"))
        self.assertFalse({"CLAUDE_CODE_OAUTH_TOKEN", "GH_TOKEN"} & set(env))
        self.assertEqual(set(mcphost.proxy("/s", "/lib")["env"]), {"PYTHONPATH", "PYTHONDONTWRITEBYTECODE"}, "and the model's side gets none of it")


class Proxy(_Goals):
    @staticmethod
    def ask(p, rid, method="tools/list"):
        p.stdin.write(json.dumps({"jsonrpc": "2.0", "id": rid, "method": method}).encode() + b"\n")
        p.stdin.flush()
        return json.loads(p.stdout.readline())

    def test_it_follows_the_server_of_each_goal_and_answers_for_none(self):
        s = mcphost.proxy(self.sock, ss.LIB)
        p = subprocess.Popen([s["command"]] + s["args"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, env=dict(os.environ, **s["env"]))
        self.addCleanup(lambda: (p.kill(), p.wait(), p.stdin.close(), p.stdout.close()))
        self.assertEqual(self.ask(p, 1)["error"]["message"], mcpproxy.NO_GOAL, "no goal: the proxy answers, the model never hangs")
        a = self.host("g1")
        self.assertIn("tools", self.ask(p, 2)["result"])
        a.stop()
        b = self.host("g2")
        self.assertIn("tools", self.ask(p, 3)["result"], "the same proxy reaches the next goal's server, with no handshake of its own")
        self.assertTrue(ss.wait_for(lambda: not os.path.exists(self.sock), 3), "each server still takes one connection only")
        b.stop()
        self.assertEqual(self.ask(p, 4)["error"]["message"], mcpproxy.NO_GOAL)
        self.assertIsNone(p.poll(), "it outlives the servers")


if __name__ == "__main__":
    unittest.main()
