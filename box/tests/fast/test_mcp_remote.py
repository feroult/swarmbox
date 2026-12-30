"""The remote side of swarmbox-mcp (swarmbox_mcp_remote.py, docs/mcp.md): OAuth 2.1 against a fake authorization server and the stdio
bridge to Streamable HTTP and legacy SSE servers. The fake (tests/support/mcp_fake.py) listens on 127.0.0.1, a random port.

Run with: python3 -W error tests/fast/test_mcp_remote.py
"""
import contextlib
import io
import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import threading
import unittest
from http.server import ThreadingHTTPServer
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402
from mcp_fake import FakeRemote  # noqa: E402

sys.path.insert(0, os.path.join(ROOT, "container", "scripts"))
import swarmbox_mcp  # noqa: E402
import swarmbox_mcp_remote as remote  # noqa: E402

MCP = os.path.join(ROOT, "container", "scripts", "swarmbox-mcp.py")
STUDIO = "https://studio.example/mcp-login"
_ORIG_SERVE_FOREVER = ThreadingHTTPServer.serve_forever


def _fast_serve_forever(server, poll_interval=0.005):
    return _ORIG_SERVE_FOREVER(server, poll_interval=min(poll_interval, 0.005))


class Base(unittest.TestCase):
    def setUp(self):
        patcher = mock.patch.object(ThreadingHTTPServer, "serve_forever", _fast_serve_forever)
        patcher.start()
        self.addCleanup(patcher.stop)
        self.base = tempfile.mkdtemp(prefix="mcp-remote-")
        self.addCleanup(shutil.rmtree, self.base, ignore_errors=True)
        self.home = os.path.join(self.base, "home")
        os.makedirs(self.home)
        self.reg = os.path.join(self.base, "registry")
        os.makedirs(self.reg)
        self.data = os.path.join(self.home, ".local", "share", "swarmbox")
        self.addon = os.path.join(self.base, "swarmbox-addon")
        with open(self.addon, "w") as f:
            f.write("#!/bin/sh\nexit 0\n")
        os.chmod(self.addon, 0o755)

    def fake(self, **kw):
        f = FakeRemote(**kw).__enter__()
        self.addCleanup(f.__exit__, None, None, None)
        return f

    def mcp(self, *args, stdin="", subprocess_mode=False):
        env = {"PATH": os.environ["PATH"], "HOME": self.home, "SWARMBOX_TEST_MCP_DIR": self.reg, "LANG": "C.UTF-8",
               "SWARMBOX_TEST_ADDON_BIN": self.addon, "NO_PROXY": "127.0.0.1", "no_proxy": "127.0.0.1"}
        if subprocess_mode or args[:1] == ("run",):
            return subprocess.run([sys.executable, MCP, *args], env=env, input=stdin, capture_output=True, text=True, timeout=60)
        out, err = io.StringIO(), io.StringIO()
        with mock.patch.dict(os.environ, env, clear=True), mock.patch.object(sys, "stdin", io.StringIO(stdin)), \
                contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            try:
                rc = swarmbox_mcp.main(list(args), self_path=MCP)
            except SystemExit as e:
                rc = e.code if isinstance(e.code, int) else (0 if e.code is None else 1)
        return subprocess.CompletedProcess([sys.executable, MCP, *args], rc, out.getvalue(), err.getvalue())

    def ok(self, *args, stdin=""):
        r = self.mcp(*args, stdin=stdin)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        return r

    def server(self, name):
        return {s["name"]: s for s in json.loads(self.ok("list", "--json").stdout)["servers"]}[name]

    def agents_list(self):
        with open(os.path.join(self.data, "mcp-servers.json")) as f:
            return json.load(f)["mcpServers"]

    def connect(self, fake, name="remote"):
        self.ok("add", name, "--url", fake.url, "--oauth")
        start = json.loads(self.ok("login", name, "--redirect-uri", STUDIO, "--json").stdout)
        redirect = fake.approve(start["url"])
        return start, redirect

    def tokens(self, name="remote"):
        with open(os.path.join(self.data, "mcp", "auth", name + ".json")) as f:
            return json.load(f)["tokens"]


class OAuthFlow(Base):
    def test_connect_registers_a_client_exchanges_the_code_and_the_server_reaches_the_agents(self):
        fake = self.fake()
        self.ok("add", "remote", "--url", fake.url, "--oauth")
        self.assertEqual(self.server("remote")["state"], "needs_login")
        self.assertNotIn("remote", self.agents_list())
        start, redirect = None, None
        start = json.loads(self.ok("login", "remote", "--redirect-uri", STUDIO, "--json").stdout)
        redirect = fake.approve(start["url"])   # checks PKCE S256, the registered redirect and the resource
        self.assertEqual(list(fake.clients.values())[0]["redirect_uris"], [STUDIO])
        out = json.loads(self.ok("login-finish", "--url", redirect, "--json").stdout)
        self.assertEqual((out["name"], out["server"]["state"]), ("remote", "ready"))
        self.assertEqual(self.agents_list()["remote"], {"command": "/usr/local/lib/swarmbox/bin/swarmbox-mcp", "args": ["run", "remote"]})
        p = os.path.join(self.data, "mcp", "auth", "remote.json")
        self.assertEqual(stat.S_IMODE(os.stat(p).st_mode), 0o600)
        res = json.loads(self.ok("test", "remote", "--json").stdout)
        self.assertEqual(([t["name"] for t in res["tools"]], res["server"]["name"]), (["echo", "add"], "fake-remote"))
        # Subprocess smoke check for the real CLI entrypoint
        sub = self.mcp("list", "--json", subprocess_mode=True)
        self.assertEqual(sub.returncode, 0, sub.stderr)
        self.assertEqual({s["name"]: s["state"] for s in json.loads(sub.stdout)["servers"]}["remote"], "ready")

    def test_an_authorization_answer_serves_once(self):
        fake = self.fake()
        _, redirect = self.connect(fake)
        self.ok("login-finish", "--url", redirect)
        r = self.mcp("login-finish", "--url", redirect, "--json")
        self.assertEqual((r.returncode, json.loads(r.stdout)["error"]), (1, "unknown_state"))

    def test_an_answer_from_another_issuer_is_refused(self):
        fake = self.fake()
        _, redirect = self.connect(fake)
        r = self.mcp("login-finish", "--url", redirect.replace("iss=", "iss=https%3A%2F%2Fevil.example&x="), "--json")
        self.assertEqual(r.returncode, 1)
        self.assertIn("not from the server", json.loads(r.stdout)["message"])
        self.assertEqual(self.server("remote")["state"], "needs_login")

    def test_a_refused_authorization_says_so(self):
        fake = self.fake()
        start, _ = self.connect(fake)
        # --state=VALUE, as the Studio's callback passes it: a random state may start with "-" (one in 64), which argparse would read as
        # an option when given as a separate argument (this test failed at random in CI)
        r = self.mcp("login-finish", "--state=" + start["state"], "--error", "access_denied", "--json")
        self.assertEqual((r.returncode, json.loads(r.stdout)["error"]), (1, "denied"))

    def test_discovery_finds_the_metadata_at_the_well_known_uri_without_a_challenge(self):
        fake = self.fake(discovery="well-known")
        _, redirect = self.connect(fake)
        self.ok("login-finish", "--url", redirect)
        self.assertEqual(self.server("remote")["state"], "ready")

    def test_a_server_without_pkce_s256_is_refused(self):
        fake = self.fake()
        meta = fake.metadata()
        fake.metadata = lambda: dict(meta, code_challenge_methods_supported=["plain"])
        self.ok("add", "remote", "--url", fake.url, "--oauth")
        r = self.mcp("login", "remote", "--redirect-uri", STUDIO, "--json")
        self.assertEqual(r.returncode, 1)
        self.assertIn("S256", json.loads(r.stdout)["message"])

    def test_a_server_without_registration_needs_a_client_id(self):
        fake = self.fake(dcr=False)
        self.ok("add", "remote", "--url", fake.url, "--oauth")
        r = self.mcp("login", "remote", "--redirect-uri", STUDIO, "--json")
        self.assertIn("client ID", json.loads(r.stdout)["message"])

    def test_logout_revokes_and_takes_the_server_from_the_agents(self):
        fake = self.fake()
        _, redirect = self.connect(fake)
        self.ok("login-finish", "--url", redirect)
        refresh = self.tokens()["refresh_token"]
        out = json.loads(self.ok("logout", "remote", "--json").stdout)
        self.assertTrue(out["revoked"])
        self.assertIn(refresh, fake.revoked)
        self.assertEqual(self.server("remote")["state"], "needs_login")
        self.assertNotIn("remote", self.agents_list())

    def test_a_changed_url_forgets_the_tokens(self):
        fake = self.fake()
        _, redirect = self.connect(fake)
        self.ok("login-finish", "--url", redirect)
        self.ok("edit", "remote", "--json", stdin=json.dumps({"config": {"url": fake.base + "/other"}}))
        self.assertEqual(self.server("remote")["state"], "needs_login")


class Refresh(Base):
    def connected(self, **kw):
        fake = self.fake(**kw)
        _, redirect = self.connect(fake)
        self.ok("login-finish", "--url", redirect)
        return fake

    def test_a_refused_access_token_is_refreshed_and_the_request_goes_through(self):
        fake = self.connected()
        old = self.tokens()
        fake.revoke_access()
        res = json.loads(self.ok("test", "remote", "--json").stdout)
        self.assertTrue(res["ok"], res)
        new = self.tokens()
        self.assertNotEqual(new["access_token"], old["access_token"])
        self.assertNotEqual(new["refresh_token"], old["refresh_token"])   # rotated, and the new one kept

    def test_an_expiring_token_is_refreshed_before_it_is_used(self):
        self.connected(token_ttl=30)   # within the refresh margin
        old = self.tokens()["access_token"]
        self.ok("test", "remote")
        self.assertNotEqual(self.tokens()["access_token"], old)

    def test_sessions_that_refresh_together_spend_the_refresh_token_once(self):
        fake = self.connected()
        stale = self.tokens()["access_token"]
        fake.revoke_access()
        got = []
        clients = [remote.OAuth(os.path.join(self.data, "mcp", "auth"), "remote", fake.url) for _ in range(4)]
        threads = [threading.Thread(target=lambda c=c: got.append(c.access_token(force=True, stale=stale))) for c in clients]
        for t in threads:
            t.start()
        for t in threads:
            t.join(30)
        self.assertEqual(len(got), 4)
        self.assertEqual(len(set(got)), 1, got)
        self.assertIsNotNone(got[0])
        refreshes = [e for e in fake.log if e[1] == "/token" and b"refresh_token" in e[3].split(b"&")[0]]
        self.assertEqual(len(refreshes), 1)

    def test_a_refused_refresh_asks_for_a_new_login_with_a_clear_error(self):
        fake = self.connected()
        fake.revoke_access()
        fake.refresh.clear()
        r = self.mcp("test", "remote", "--json")
        self.assertEqual(r.returncode, 1)
        self.assertIn("swarmbox mcp login remote", json.loads(r.stdout)["error"])
        s = self.server("remote")
        self.assertEqual((s["state"], s["oauth"]["state"]), ("needs_login", "expired"))
        self.ok("sync")
        self.assertNotIn("remote", self.agents_list())


class BridgeTransport(Base):
    def run_bridge(self, url, msgs, transport="http", hook=None, headers=None):
        """the bridge on in-memory pipes; hook(i) runs before the i-th line goes in"""
        out = io.BytesIO()

        def lines():
            for i, m in enumerate(msgs):
                if hook:
                    hook(i)
                yield (json.dumps(m) + "\n").encode()
        b = remote.Bridge("fake", url, headers or {}, transport=transport, fin=lines(), fout=out)
        b.run()
        return [json.loads(x) for x in out.getvalue().decode().splitlines()]

    INIT = [{"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2025-06-18", "capabilities": {}}},
            {"jsonrpc": "2.0", "method": "notifications/initialized"}]

    def test_sse_answers_and_server_notifications_reach_the_client(self):
        fake = self.fake(oauth=False, sse=True)
        got = self.run_bridge(fake.url, self.INIT + [{"jsonrpc": "2.0", "id": 2, "method": "tools/list"}])
        self.assertEqual(got[0]["result"]["serverInfo"]["name"], "fake-remote")
        self.assertIn("notifications/message", [m.get("method") for m in got])
        self.assertEqual([t["name"] for t in [m for m in got if m.get("id") == 2][0]["result"]["tools"]], ["echo", "add"])
        posts = [{k.lower(): v for k, v in e[2].items()} for e in fake.log if e[0] == "POST" and e[1] == "/mcp"]
        self.assertNotIn("mcp-session-id", posts[0])                          # initialize opens the session
        self.assertTrue(all(h.get("mcp-session-id") for h in posts[1:]))
        self.assertEqual(posts[-1].get("mcp-protocol-version"), "2025-06-18")
        self.assertIn("DELETE", [e[0] for e in fake.log])                   # the session is ended at the end of input

    def test_a_forgotten_session_is_opened_again_without_the_client_knowing(self):
        fake = self.fake(oauth=False)
        msgs = self.INIT + [{"jsonrpc": "2.0", "id": 2, "method": "tools/call", "params": {"name": "echo", "arguments": {"a": 1}}}]
        got = self.run_bridge(fake.url, msgs, hook=lambda i: fake.expire_sessions() if i == 2 else None)
        call = [m for m in got if m.get("id") == 2][0]
        self.assertEqual(json.loads(call["result"]["content"][0]["text"]), {"a": 1})
        self.assertEqual(len([m for m in got if m.get("id") == 1]), 1)      # the replayed initialize's answer stays in the bridge

    def test_the_legacy_sse_transport_works_when_named_and_as_a_fallback(self):
        for transport in ("sse", "http"):
            with self.subTest(transport=transport):
                fake = self.fake(oauth=False, sse=None)   # POST /mcp refused: a server of 2024-11-05
                got = self.run_bridge(fake.url, self.INIT + [{"jsonrpc": "2.0", "id": 2, "method": "tools/list"}], transport=transport)
                ids = sorted(m.get("id") for m in got if "result" in m)
                self.assertEqual(ids, [1, 2], got)

    def test_a_key_server_gets_its_header_and_a_wrong_key_a_clear_error(self):
        fake = self.fake(oauth=False, header_required=("Authorization", "Bearer k1"))
        self.ok("add", "keyed", "--url", fake.url, "--bearer", "TOKEN", stdin="k1\n")
        self.assertTrue(json.loads(self.ok("test", "keyed", "--json").stdout)["ok"])
        self.ok("secret", "keyed", "TOKEN", stdin="wrong\n")
        r = self.mcp("test", "keyed", "--json")
        self.assertIn("refused its credentials", json.loads(r.stdout)["error"])


class Helpers(unittest.TestCase):
    def test_www_authenticate_parameters(self):
        h = 'Bearer error="invalid_token", resource_metadata="https://x.example/.well-known/oauth-protected-resource", scope="a b"'
        self.assertEqual(remote.parse_www_authenticate(h),
                         {"error": "invalid_token", "resource_metadata": "https://x.example/.well-known/oauth-protected-resource",
                          "scope": "a b"})

    def test_well_known_uris_insert_before_the_path(self):
        self.assertEqual(remote.well_known("https://as.example/tenant1", "oauth-authorization-server"),
                         ["https://as.example/.well-known/oauth-authorization-server/tenant1",
                          "https://as.example/tenant1/.well-known/oauth-authorization-server",
                          "https://as.example/.well-known/oauth-authorization-server"])


if __name__ == "__main__":
    unittest.main()
