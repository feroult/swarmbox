"""swarmbox-mcp (container/scripts/swarmbox-mcp.py): the user's servers, secrets, per-agent lists, the launcher and `test` (docs/mcp.md).
The generator's compatibility with the image registry is tests/fast/test_mcp_registry.py; OAuth and the HTTP bridge are test_mcp_remote.py.

Everything runs in a mktemp HOME with a copy of the image registry; sync uses a fake swarmbox-addon that records its arguments.
Run with: python3 -W error tests/fast/test_mcp_cli.py
"""
import contextlib
import io
import json
import os
import shutil
import socket
import stat
import subprocess
import sys
import tempfile
import threading
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402
from mcp_fake import FakeRemote  # noqa: E402

sys.path.insert(0, os.path.join(ROOT, "container", "scripts"))
import swarmbox_mcp  # noqa: E402

MCP = os.path.join(ROOT, "container", "scripts", "swarmbox-mcp.py")
IMAGE_REG = os.path.join(ROOT, "container", "mcp")
_ORIG_SERVE_FOREVER = ThreadingHTTPServer.serve_forever


def _fast_serve_forever(server, poll_interval=0.005):
    return _ORIG_SERVE_FOREVER(server, poll_interval=min(poll_interval, 0.005))

# a stdio MCP server: its one tool's description is the FAKE_TOKEN it was started with
FAKE_STDIO = r'''import json, os, sys
for line in sys.stdin:
    m = json.loads(line)
    if "id" not in m:
        continue
    if m["method"] == "initialize":
        r = {"protocolVersion": "2025-06-18", "capabilities": {"tools": {}}, "serverInfo": {"name": "fake-stdio", "version": "0.1"}}
    elif m["method"] == "tools/list":
        r = {"tools": [{"name": "whoami", "description": os.environ.get("FAKE_TOKEN", "none")}]}
    else:
        r = {}
    sys.stdout.write(json.dumps({"jsonrpc": "2.0", "id": m["id"], "result": r}) + "\n")
    sys.stdout.flush()
'''


class Base(unittest.TestCase):
    def setUp(self):
        patcher = mock.patch.object(ThreadingHTTPServer, "serve_forever", _fast_serve_forever)
        patcher.start()
        self.addCleanup(patcher.stop)
        self.base = tempfile.mkdtemp(prefix="mcp-cli-")
        self.addCleanup(shutil.rmtree, self.base, ignore_errors=True)
        self.home = os.path.join(self.base, "home")
        self.reg = os.path.join(self.base, "registry")
        os.makedirs(self.home)
        shutil.copytree(IMAGE_REG, self.reg)
        self.data = os.path.join(self.home, ".local", "share", "swarmbox")
        self.user = os.path.join(self.home, ".config", "swarmbox", "mcp")
        self.calls = os.path.join(self.base, "addon-calls")
        self.addon = os.path.join(self.base, "swarmbox-addon")
        with open(self.addon, "w") as f:
            f.write('#!/bin/sh\necho "$*" >> "%s"\n' % self.calls)
        os.chmod(self.addon, 0o755)
        self.server = os.path.join(self.base, "fake_stdio.py")
        with open(self.server, "w") as f:
            f.write(FAKE_STDIO)

    def env(self, **extra):
        e = {"PATH": os.environ["PATH"], "HOME": self.home, "SWARMBOX_TEST_MCP_DIR": self.reg, "LANG": "C.UTF-8",
             "SWARMBOX_TEST_ADDON_BIN": self.addon}
        e.update(extra)
        return e

    def mcp(self, *args, stdin="", subprocess_mode=False, **extra):
        env = self.env(**extra)
        if subprocess_mode or args[:1] == ("run",):
            return subprocess.run([sys.executable, MCP, *args], env=env, input=stdin, capture_output=True, text=True,
                                  timeout=60)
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

    def listing(self):
        return {s["name"]: s for s in json.loads(self.ok("list", "--json").stdout)["servers"]}

    def servers(self, path=None):
        with open(path or os.path.join(self.data, "mcp-servers.json")) as f:
            return json.load(f)["mcpServers"]

    def add_json(self, name, config, secrets=None, replace=False):
        return self.mcp("add", name, "--json", stdin=json.dumps({"config": config, "secrets": secrets, "replace": replace}))


class UserServers(Base):
    def test_add_a_stdio_server_writes_the_user_config_and_syncs_the_agents(self):
        self.ok("add", "mine", "--command", sys.executable, "--arg", self.server, "--description", "a test server")
        with open(os.path.join(self.user, "mine", "config.json")) as f:
            self.assertEqual(json.load(f), {"command": sys.executable, "args": [self.server], "description": "a test server"})
        self.assertEqual(self.servers()["mine"], {"command": sys.executable, "args": [self.server]})   # box fields stay in the box
        with open(self.calls) as f:
            self.assertEqual(f.read().split("\n")[0], "prepare --mcp")

    def test_a_second_add_of_the_same_name_is_refused_unless_replace(self):
        self.ok("add", "mine", "--command", "a")
        r = self.mcp("add", "mine", "--command", "b")
        self.assertEqual(r.returncode, 1)
        self.ok("add", "mine", "--command", "b", "--replace")
        self.assertEqual(self.listing()["mine"]["command"], "b")


class CatalogAdd(Base):
    # `swarmbox-mcp add <catalog id>` with no --url or --command adds the catalog's server, as the Web Studio does
    def test_a_catalog_id_alone_adds_the_catalogs_server(self):
        self.ok("add", "linear")
        with open(os.path.join(self.user, "linear", "config.json")) as f:
            self.assertEqual(json.load(f), {"url": "https://mcp.linear.app/mcp", "description": "Issues, projects and cycles",
                                            "auth": {"type": "oauth"}})

    def test_a_catalog_token_server_asks_for_its_secret_and_an_optional_one_may_be_skipped(self):
        self.ok("add", "github", stdin="ghp_x\n")
        s = self.listing()["github"]
        self.assertEqual((s["state"], s["config"]["headers"]), ("ready", {"Authorization": "Bearer ${secret:GITHUB_TOKEN}"}))
        self.ok("add", "context7", stdin="\n")
        s = self.listing()["context7"]
        self.assertEqual((s["state"], s["config"].get("headers")), ("ready", None))

    def test_an_image_server_cannot_be_added_over_nor_removed_but_can_be_switched_off(self):
        self.assertEqual(self.mcp("add", "chrome-devtools", "--command", "x").returncode, 1)
        self.assertEqual(self.mcp("remove", "chrome-devtools").returncode, 1)
        self.ok("disable", "chrome-devtools")
        self.assertEqual(self.listing()["chrome-devtools"]["state"], "disabled")
        self.assertNotIn("chrome-devtools", self.servers())
        self.ok("enable", "chrome-devtools")
        self.assertIn("chrome-devtools", self.servers())
        self.assertFalse(os.path.exists(os.path.join(self.user, "chrome-devtools", "config.json")))   # nothing of the user is left

    def test_edit_of_an_image_server_keeps_only_what_differs(self):
        r = self.mcp("edit", "chrome-devtools", "--json", stdin=json.dumps({"config": {"agents": ["claude"], "lazy": True}}))
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        with open(os.path.join(self.user, "chrome-devtools", "config.json")) as f:
            self.assertEqual(json.load(f), {"agents": ["claude"]})

    def test_bad_configs_are_refused_with_a_reason(self):
        cases = [({"command": "x", "url": "https://a.example/mcp"}, "not both"),
                 ({}, "neither"),
                 ({"url": "ftp://a.example"}, "http"),
                 ({"url": "http://a.example/mcp", "auth": {"type": "oauth"}}, "https"),
                 ({"command": "x", "headers": {"A": "b"}}, "remote"),
                 ({"url": "https://a.example/mcp", "headers": {"Bad Header": "x"}}, "header"),
                 ({"command": "x", "agents": ["Not An Id"]}, "agent"),
                 ({"command": "x", "surprise": 1}, "unknown field")]
        for cfg, why in cases:
            with self.subTest(cfg=cfg):
                r = self.add_json("bad", cfg)
                self.assertEqual(r.returncode, 2, r.stdout)
                out = json.loads(r.stdout)
                self.assertFalse(out["ok"])
                self.assertIn(why, out["message"])
        self.assertFalse(os.path.exists(os.path.join(self.user, "bad")))

    def test_a_bad_name_is_a_usage_error(self):
        self.assertEqual(self.mcp("add", "../x", "--command", "a").returncode, 2)
        self.assertEqual(self.mcp("add", "Upper", "--command", "a").returncode, 2)

    def test_remove_deletes_config_secrets_and_test_result(self):
        r = self.add_json("mine", {"command": sys.executable, "args": [self.server], "env": {"FAKE_TOKEN": "${secret:TOKEN}"}},
                          {"TOKEN": "s3cret"})
        self.assertEqual(r.returncode, 0, r.stdout)
        self.ok("test", "mine")
        self.ok("remove", "mine")
        self.assertEqual(self.listing().get("mine"), None)
        for p in (os.path.join(self.user, "mine"), os.path.join(self.data, "mcp", "secrets", "mine.json"),
                  os.path.join(self.home, ".local", "state", "swarmbox", "mcp", "tests", "mine.json")):
            self.assertFalse(os.path.exists(p), p)


class Secrets(Base):
    def test_a_secret_never_reaches_the_agents_list_and_runs_through_the_launcher(self):
        cfg = {"command": sys.executable, "args": [self.server], "env": {"FAKE_TOKEN": "${secret:TOKEN}"}}
        self.assertEqual(self.add_json("mine", cfg, {"TOKEN": "s3cret"}).returncode, 0)
        self.assertEqual(self.servers()["mine"], {"command": "/usr/local/lib/swarmbox/bin/swarmbox-mcp", "args": ["run", "mine"]})
        with open(os.path.join(self.data, "mcp-servers.json")) as f:
            self.assertNotIn("s3cret", f.read())
        p = os.path.join(self.data, "mcp", "secrets", "mine.json")
        self.assertEqual(stat.S_IMODE(os.stat(p).st_mode), 0o600)
        self.assertEqual(stat.S_IMODE(os.stat(os.path.dirname(p)).st_mode), 0o700)
        r = self.ok("test", "mine", "--json")
        res = json.loads(r.stdout)
        self.assertTrue(res["ok"], res)
        self.assertEqual(res["tools"], [{"name": "whoami", "description": "s3cret"}])   # the server got it in its environment
        self.assertEqual(res["server"], {"name": "fake-stdio", "version": "0.1"})

    def test_a_lazy_server_with_secrets_is_a_new_cache_entry_when_its_config_changes(self):
        cfg = {"command": sys.executable, "args": [self.server], "env": {"FAKE_TOKEN": "${secret:TOKEN}"}, "lazy": True}
        self.add_json("mine", cfg, {"TOKEN": "x"})
        first = self.servers()["mine"]
        self.assertEqual((first["command"], first["args"][:3]), ("/usr/local/lib/swarmbox/bin/swarmbox-mcp-lazy", ["/usr/local/lib/swarmbox/bin/swarmbox-mcp", "run", "mine"]))
        self.ok("edit", "mine", "--json", stdin=json.dumps({"config": {"args": [self.server, "--other"]}}))
        self.assertNotEqual(self.servers()["mine"]["args"], first["args"])

    def test_a_server_waiting_for_its_secret_is_left_out_until_it_is_set(self):
        cfg = {"command": sys.executable, "args": [self.server], "env": {"FAKE_TOKEN": "${secret:TOKEN}"}}
        self.assertEqual(self.add_json("mine", cfg).returncode, 0)
        s = self.listing()["mine"]
        self.assertEqual((s["state"], s["secrets"]), ("needs_secret", [{"key": "TOKEN", "set": False}]))
        self.assertNotIn("mine", self.servers())
        self.ok("secret", "mine", "TOKEN", stdin="value\n")
        self.assertEqual(self.listing()["mine"]["state"], "ready")
        self.assertIn("mine", self.servers())
        self.ok("secret", "mine", "TOKEN", "--unset")
        self.assertNotIn("mine", self.servers())

    def test_add_without_its_secret_prints_the_command_that_sets_it(self):
        r = self.ok("add", "mine", "--command", sys.executable, "--arg", self.server, "--env", "FAKE_TOKEN=${secret:TOKEN}")
        cmd = r.stdout.strip().rsplit("set it: ", 1)[-1].split()
        self.assertEqual(cmd, ["swarmbox", "mcp", "secret", "mine", "TOKEN"], r.stdout)
        self.ok(*cmd[2:], stdin="value\n")
        self.assertEqual(self.listing()["mine"]["state"], "ready")

    def test_list_shows_which_secrets_are_set_never_their_values(self):
        self.add_json("api", {"url": "https://api.example/mcp", "headers": {"Authorization": "Bearer ${secret:TOKEN}"}}, {"TOKEN": "zzz"})
        r = self.ok("list", "--json")
        self.assertNotIn("zzz", r.stdout)
        s = self.listing()["api"]
        self.assertEqual((s["kind"], s["auth"], s["state"]), ("http", "headers", "ready"))
        self.assertEqual(s["config"]["headers"], {"Authorization": "Bearer ${secret:TOKEN}"})


class AgentScopes(Base):
    def test_a_scoped_server_goes_only_to_its_agents_lists(self):
        self.ok("add", "only-claude", "--command", "x", "--agents", "claude")
        self.ok("add", "everyone", "--command", "y")
        common = self.servers()
        self.assertIn("everyone", common)
        self.assertNotIn("only-claude", common)
        claude = self.servers(os.path.join(self.data, "mcp-agents", "claude.json"))
        self.assertEqual(sorted(claude), ["chrome-devtools", "everyone", "only-claude"])
        self.assertEqual(os.listdir(os.path.join(self.data, "mcp-agents")), ["claude.json"])

    def test_a_scope_removed_removes_the_agents_list(self):
        self.ok("add", "only-claude", "--command", "x", "--agents", "claude")
        self.ok("edit", "only-claude", "--json", stdin=json.dumps({"config": {"agents": None}}))
        self.assertEqual(os.listdir(os.path.join(self.data, "mcp-agents")), [])
        self.assertIn("only-claude", self.servers())


class Run(Base):
    def test_run_starts_a_stdio_server_with_its_secrets_in_the_environment(self):
        cfg = {"command": sys.executable, "args": [self.server], "env": {"FAKE_TOKEN": "pre-${secret:TOKEN}"}}
        self.add_json("mine", cfg, {"TOKEN": "abc"})
        msgs = [{"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {}}, {"jsonrpc": "2.0", "id": 2, "method": "tools/list"}]
        r = self.mcp("run", "mine", stdin="".join(json.dumps(m) + "\n" for m in msgs))
        lines = [json.loads(x) for x in r.stdout.splitlines()]
        self.assertEqual(lines[1]["result"]["tools"][0]["description"], "pre-abc")

    def test_run_of_a_switched_off_server_says_so(self):
        self.ok("add", "mine", "--command", "x")
        self.ok("disable", "mine")
        r = self.mcp("run", "mine")
        self.assertEqual(r.returncode, 1)
        self.assertIn("switched off", r.stderr)

    def test_test_of_a_server_that_fails_keeps_the_error(self):
        self.ok("add", "broken", "--command", "/nonexistent/mcp-server")
        r = self.mcp("test", "broken", "--json")
        self.assertEqual(r.returncode, 1)
        res = json.loads(r.stdout)
        self.assertFalse(res["ok"])
        self.assertIn("ended", res["error"])
        self.assertEqual(self.listing()["broken"]["test"]["error"], res["error"])


def closed_port():
    """a port of 127.0.0.1 that nothing listens on (bound, then let go)"""
    with socket.socket() as sk:
        sk.bind(("127.0.0.1", 0))
        return sk.getsockname()[1]


class KeyOnly(BaseHTTPRequestHandler):
    """a server that wants an API key: a 401 that says nothing of OAuth, and no metadata anywhere"""
    def log_message(self, *a):
        pass

    def do_POST(self):
        self.rfile.read(int(self.headers.get("Content-Length") or 0))
        self.send_response(401)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def do_GET(self):
        self.send_response(404)
        self.send_header("Content-Length", "0")
        self.end_headers()


class Reach(Base):
    def probe(self, url):
        r = self.ok("probe", "--url", url, "--json")
        return json.loads(r.stdout)

    def test_list_says_whether_the_box_has_a_name_for_the_computer_that_runs_it(self):
        hosts = os.path.join(self.base, "hosts")
        for text, want in (("127.0.0.1 localhost\n# 10.0.2.2 host.containers.internal\n", False),
                           ("127.0.0.1 localhost\n10.0.2.2\thost.containers.internal host.docker.internal\n", True)):
            with open(hosts, "w") as f:
                f.write(text)
            r = self.mcp("list", "--json", SWARMBOX_TEST_HOSTS=hosts)
            self.assertIs(json.loads(r.stdout)["hostAccess"], want, text)

    def test_probe_tells_how_a_remote_server_signs_in(self):
        for kw, want in (({"oauth": True}, "oauth"), ({"oauth": True, "discovery": "well-known"}, "oauth"), ({"oauth": False}, "none")):
            with FakeRemote(**kw) as f:
                res = self.probe(f.url)
            self.assertEqual((res["reach"], res["auth"]), ("open", want), kw)
        httpd = ThreadingHTTPServer(("127.0.0.1", 0), KeyOnly)
        threading.Thread(target=httpd.serve_forever, daemon=True).start()
        self.addCleanup(httpd.server_close)
        self.addCleanup(httpd.shutdown)
        res = self.probe("http://127.0.0.1:%d/mcp" % httpd.server_address[1])
        self.assertEqual((res["reach"], res["auth"], res["status"]), ("open", "token", 401))

    def test_probe_of_a_server_nothing_answers_for_says_so_and_nothing_else(self):
        res = self.probe("http://127.0.0.1:%d/mcp" % closed_port())
        self.assertEqual((res["reach"], res["auth"], res["status"]), ("refused", "unknown", None))
        r = self.mcp("probe", "--url", "ftp://x.example/mcp", "--json")
        self.assertEqual(r.returncode, 2)
        self.assertEqual(json.loads(r.stdout)["error"], "bad_url")

    def test_a_failed_test_of_a_remote_server_keeps_why_it_could_not_reach_it(self):
        self.ok("add", "here", "--url", "http://127.0.0.1:%d/mcp" % closed_port())
        r = self.mcp("test", "here", "--json")
        self.assertEqual(r.returncode, 1)
        self.assertEqual(json.loads(r.stdout)["reach"], "refused")
        self.assertEqual(self.listing()["here"]["test"]["reach"], "refused")
        with FakeRemote(oauth=False) as f:
            self.ok("add", "there", "--url", f.url)
            self.assertNotIn("reach", json.loads(self.ok("test", "there", "--json").stdout), "a test that passed needs no reason")


if __name__ == "__main__":
    unittest.main()
