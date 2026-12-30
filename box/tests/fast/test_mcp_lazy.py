"""swarmbox-mcp-lazy (container/scripts/swarmbox-mcp-lazy.py): an MCP server that starts the real one at its first tool call. REAL processes:
the proxy and, behind it, a small MCP server in python that logs every line it gets and each of its starts.
Run with: python3 tests/fast/test_mcp_lazy.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import clean_env  # noqa: E402,F401

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
LAZY = os.path.join(ROOT, "container", "scripts", "swarmbox-mcp-lazy.py")

SERVER = r"""#!%(py)s -S
import json, os, sys
log = os.environ["SERVER_LOG"]
with open(log, "a") as f:
    f.write(json.dumps({"start": os.getpid()}) + "\n")
def send(o):
    sys.stdout.write(json.dumps(o) + "\n")
    sys.stdout.flush()
for line in sys.stdin:
    m = json.loads(line)
    with open(log, "a") as f:
        f.write(json.dumps(m) + "\n")
    meth, rid = m.get("method"), m.get("id")
    if meth == "server/discover":
        send({"jsonrpc": "2.0", "id": rid, "error": {"code": -32601, "message": "Method not found"}})
    elif meth == "initialize":
        send({"jsonrpc": "2.0", "id": rid, "result": {"protocolVersion": m["params"]["protocolVersion"], "capabilities": {"tools": {}},
                                                      "serverInfo": {"name": "fake", "version": "1"}}})
    elif meth == "notifications/initialized":
        send({"jsonrpc": "2.0", "id": "r1", "method": "roots/list"})
    elif meth == "tools/list":
        send({"jsonrpc": "2.0", "id": rid, "result": {"tools": [{"name": "echo", "inputSchema": {"type": "object"}}]}})
    elif meth == "tools/call":
        if m["params"]["name"] == "die":
            sys.exit(7)
        send({"jsonrpc": "2.0", "id": rid, "result": {"content": [{"type": "text", "text": "called " + m["params"]["name"]}]}})
"""

INIT = {"jsonrpc": "2.0", "id": 0, "method": "initialize",
        "params": {"protocolVersion": "2025-06-18", "capabilities": {"roots": {}}, "clientInfo": {"name": "test", "version": "1"}}}
INITIALIZED = {"jsonrpc": "2.0", "method": "notifications/initialized"}
LIST = {"jsonrpc": "2.0", "id": 1, "method": "tools/list", "params": {}}
# what Claude Code sends before initialize (a probe of a newer protocol, which this server does not know)
DISCOVER = {"jsonrpc": "2.0", "id": "probe-1", "method": "server/discover", "params": {"_meta": {"io.modelcontextprotocol/protocolVersion": "2026-07-28"}}}


def call(rid, name="echo"):
    return {"jsonrpc": "2.0", "id": rid, "method": "tools/call", "params": {"name": name, "arguments": {}}}


class Session:
    def __init__(self, case):
        self.p = subprocess.Popen([sys.executable, "-S", LAZY, case.server], env=case.env, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                  stderr=subprocess.DEVNULL)
        case.addCleanup(self.close)

    def send(self, obj):
        self.p.stdin.write((json.dumps(obj) + "\n").encode())
        self.p.stdin.flush()

    def recv(self):
        line = self.p.stdout.readline()
        return json.loads(line) if line else None

    def ask(self, obj):
        self.send(obj)
        return self.recv()

    def close(self):
        if self.p.poll() is None:
            self.p.kill()
        self.p.wait(5)
        for f in (self.p.stdin, self.p.stdout):
            try:
                f.close()
            except OSError:
                pass


class Lazy(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp(prefix="swarmbox-test-mcplazy-")
        self.addCleanup(shutil.rmtree, self.dir, True)
        self.server = os.path.join(self.dir, "fake-mcp")
        with open(self.server, "w") as f:
            f.write(SERVER % {"py": sys.executable})
        os.chmod(self.server, 0o755)
        self.log = os.path.join(self.dir, "server.log")
        self.cache = os.path.join(self.dir, "cache")
        self.env = dict(os.environ, SERVER_LOG=self.log, XDG_CACHE_HOME=self.cache)

    def logged(self):
        try:
            with open(self.log) as f:
                return [json.loads(x) for x in f]
        except OSError:
            return []

    def starts(self):
        return [x for x in self.logged() if "start" in x]

    def first_session(self, discover=False):
        s = Session(self)
        if discover:
            self.assertEqual(s.ask(DISCOVER)["error"]["code"], -32601)
        self.assertEqual(s.ask(INIT)["result"]["serverInfo"]["name"], "fake")
        s.send(INITIALIZED)
        self.assertEqual(s.recv()["method"], "roots/list", "the server's own requests reach the client")
        self.assertEqual(s.ask(LIST)["result"]["tools"][0]["name"], "echo")
        s.p.stdin.close()
        self.assertEqual(s.p.wait(10), 0)

    def test_the_first_session_runs_the_server_at_once_and_fills_the_cache(self):
        self.first_session()
        self.assertEqual(len(self.starts()), 1)
        files = os.listdir(os.path.join(self.cache, "swarmbox", "mcp-lazy"))
        self.assertEqual(len(files), 1)
        with open(os.path.join(self.cache, "swarmbox", "mcp-lazy", files[0])) as f:
            c = json.load(f)
        self.assertEqual(sorted(e["result"].get("serverInfo", {}).get("name", "tools") for e in c.values()), ["fake", "tools"])

    def test_a_later_session_is_answered_from_the_cache_and_ends_without_a_server(self):
        self.first_session()
        s = Session(self)
        self.assertEqual(s.ask(INIT)["result"]["serverInfo"]["name"], "fake")
        s.send(INITIALIZED)
        self.assertEqual(s.ask(LIST), {"jsonrpc": "2.0", "id": 1, "result": {"tools": [{"name": "echo", "inputSchema": {"type": "object"}}]}})
        self.assertEqual(s.ask({"jsonrpc": "2.0", "id": 2, "method": "ping"}), {"jsonrpc": "2.0", "id": 2, "result": {}})
        s.p.stdin.close()
        self.assertEqual(s.p.wait(10), 0)
        self.assertEqual(len(self.starts()), 1, "no server for a session that called no tool")

    def test_a_probe_before_initialize_is_learned_too_and_a_later_session_runs_no_server(self):
        self.first_session(discover=True)
        s = Session(self)
        self.assertEqual(s.ask(DISCOVER), {"jsonrpc": "2.0", "id": "probe-1", "error": {"code": -32601, "message": "Method not found"}})
        self.assertEqual(s.ask(INIT)["result"]["serverInfo"]["name"], "fake")
        s.send(INITIALIZED)
        self.assertEqual(s.ask(LIST)["id"], 1)
        s.p.stdin.close()
        self.assertEqual(s.p.wait(10), 0)
        self.assertEqual(len(self.starts()), 1)

    def test_a_request_the_cache_does_not_have_starts_the_server(self):
        self.first_session()
        s = Session(self)
        self.assertEqual(s.ask(DISCOVER)["error"]["code"], -32601, "the server answers what the cache does not know")
        self.assertEqual(len(self.starts()), 2)

    def test_a_tool_call_starts_the_server_with_the_session_initialize_first(self):
        self.first_session()
        s = Session(self)
        s.ask(INIT)
        s.send(INITIALIZED)
        s.ask(LIST)
        s.send(call(5))
        got = [s.recv(), s.recv()]
        self.assertIn({"jsonrpc": "2.0", "id": "r1", "method": "roots/list"}, got, "the server's request after initialized")
        self.assertIn({"jsonrpc": "2.0", "id": 5, "result": {"content": [{"type": "text", "text": "called echo"}]}}, got,
                      "the answer to the call, and not the one to the replayed initialize")
        self.assertEqual(s.ask(call(6))["id"], 6, "both ways from then on")
        second = self.logged()[self.logged().index(self.starts()[1]) + 1:]
        self.assertEqual([m.get("method") for m in second], ["initialize", "notifications/initialized", "tools/call", "tools/call"])
        self.assertEqual(second[0]["params"], INIT["params"])

    def test_a_new_version_of_the_server_is_a_new_first_session(self):
        self.first_session()
        later = time.time() + 5
        os.utime(self.server, (later, later))
        s = Session(self)
        s.ask(INIT)
        self.assertEqual(len(self.starts()), 2, "a changed server file: no cache, the server runs")

    def test_a_server_that_ends_ends_the_proxy_with_its_status(self):
        self.first_session()
        s = Session(self)
        s.ask(INIT)
        s.send(INITIALIZED)
        s.send(call(9, "die"))
        self.assertEqual(s.p.wait(10), 7)


if __name__ == "__main__":
    unittest.main()
