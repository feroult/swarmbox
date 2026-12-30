#!/usr/bin/env python3
"""Tests for cloudflare-setup.py against an in-process fake of the Cloudflare API.

Run:  python3 tests/fast/test_cloudflare_setup.py

The fake implements the endpoints the script uses (with auth, pagination and the response
envelopes of the real API), records every mutating call, and a fake `podman` stands in for
the connector. Nothing here talks to Cloudflare. It does NOT prove the real API accepts the
payloads: it proves our logic (idempotency, ordering, drift repair, refusal to clobber).
"""
import contextlib
import http.server
import importlib.util
import io
import json
import os
import shutil
import stat
import sys
import tempfile
import threading
import unittest
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT, DEFAULT_CONNECTOR, DEFAULT_NAME  # noqa: E402
from cloudflare_support import FAKE, GOOD_TOKEN, Server, direct_urlopen  # noqa: E402

SCRIPT = os.path.join(ROOT, "cloudflare-setup.py")


_spec = importlib.util.spec_from_file_location("cloudflare_setup", SCRIPT)
cs = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(cs)

BASE = ["--domain", "talkr.run", "--email", "me@example.com", "--no-connector", "--no-verify"]


# the podman of the connector: it keeps the state and the token in $SHIM_DIR, and logs its calls
FAKE_PODMAN = '''#!/bin/sh
echo "$@" >> "$SHIM_DIR/calls"
case "$1" in
  inspect) [ -f "$SHIM_DIR/state" ] || exit 1
           read st tok < "$SHIM_DIR/state"
           if [ "$st" = running ]; then r=true; else r=false; fi
           printf '%s|TUNNEL_TOKEN=%s\\n' "$r" "$tok"; exit 0 ;;
  run) if [ -n "$SHIM_RUN_FAIL" ]; then
         printf 'Trying to pull x...\nCopying blob a\nCopying blob b\nCopying blob c\nError: potentially insufficient UIDs or GIDs available in user namespace (requested 65532:65532)\n' >&2
         exit 125
       fi
       echo "TUNNEL_TOKEN=$TUNNEL_TOKEN" >> "$SHIM_DIR/env"; echo "running $TUNNEL_TOKEN" > "$SHIM_DIR/state" ;;
  start) read st tok < "$SHIM_DIR/state"; echo "running $tok" > "$SHIM_DIR/state" ;;
  rm) rm -f "$SHIM_DIR/state" ;;
esac
'''


class T(unittest.TestCase):
    HTTP = False    # True: the API is asked over HTTP, as the script does; False: the same fake, called in this process

    def setUp(self):
        FAKE.reset()
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.env = {"CLOUDFLARE_API_TOKEN": GOOD_TOKEN, "XDG_CONFIG_HOME": self.tmp}
        for k in ("SWARMBOX_WEB_DOMAIN", "SWARMBOX_WEB_EMAIL"):
            os.environ.pop(k, None)
        self.shim = tempfile.mkdtemp()     # every test has the fake podman: a remove asks it for the connector
        self.addCleanup(shutil.rmtree, self.shim, True)
        path = os.path.join(self.shim, "podman")
        with open(path, "w") as f:
            f.write(FAKE_PODMAN)
        os.chmod(path, 0o755)
        self.env.update({"SHIM_DIR": self.shim, "PATH": self.shim + os.pathsep + os.environ["PATH"]})
        if not self.HTTP:
            direct = mock.patch.object(cs.urllib.request, "urlopen", direct_urlopen)
            direct.start()
            self.addCleanup(direct.stop)

    def run_cli(self, *argv, env=None):
        full = dict(self.env, **(env or {}))
        saved = {k: os.environ.get(k) for k in full}
        os.environ.update(full)
        out, err = io.StringIO(), io.StringIO()
        code = 0
        try:
            with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                try:
                    code = cs.main(list(argv))
                except SystemExit as e:
                    code = e.code
        finally:
            for k, v in saved.items():
                if v is None:
                    os.environ.pop(k, None)
                else:
                    os.environ[k] = v
        return code, out.getvalue(), err.getvalue()

    def apply(self, *extra, **kw):
        return self.run_cli(*(BASE + list(extra)), **kw)


# --------------------------------------------------------------------------- tests
class TestApply(T):
    def test_fresh_apply_creates_everything_in_a_safe_order(self):
        code, out, err = self.apply()
        self.assertEqual(code, 0, err)
        kinds = []
        for m, p in FAKE.mutations():
            for key, label in (("identity_providers", "idp"), ("access/policies", "policy"),
                               ("access/apps", "app"), ("configurations", "route"),
                               ("cfd_tunnel", "tunnel"), ("dns_records", "dns")):
                if key in p:
                    kinds.append(label)
                    break
        self.assertEqual(kinds, ["idp", "policy", "app", "tunnel", "route", "dns"])
        # the login is in place before anything can route to the hostname
        self.assertLess(kinds.index("app"), kinds.index("route"))
        self.assertLess(kinds.index("app"), kinds.index("dns"))

    def test_second_run_changes_nothing(self):
        self.apply()
        FAKE.log.clear()
        code, out, _ = self.apply()
        self.assertEqual(code, 0)
        self.assertEqual(FAKE.mutations(), [])
        self.assertNotIn("  + ", out)

    def test_session_saved_in_cloudflare_json_and_file_mode_is_600(self):
        path = os.path.join(self.tmp, "swarmbox", "cloudflare.json")
        self.apply("--session", "168h")
        with open(path) as f:
            saved = json.load(f)
        self.assertEqual(saved["session"], "168h")
        self.assertEqual({"domain", "emails", "tunnel", "session", "hostname", "name", "previews", "app"}, set(saved))
        self.apply()
        with open(path) as f:
            self.assertEqual(json.load(f)["session"], "168h")
        # security review SR-04: the file is private (mode 600) whatever the umask
        self.assertEqual(stat.S_IMODE(os.stat(path).st_mode), 0o600)

class TestSafetyAndErrors(T):
    HTTP = True     # the errors of the API are HTTP errors

    def test_dry_run_and_status_never_mutate(self):
        for argv in (BASE + ["--dry-run"], ["status", "--domain", "talkr.run", "--email", "me@example.com",
                                            "--no-connector", "--no-verify"]):
            FAKE.reset()
            code, out, err = self.run_cli(*argv)
            self.assertEqual(code, 0, err)
            self.assertEqual(FAKE.mutations(), [])
            self.assertIn("would be created", out)
            self.assertNotIn("  + ", out)

    def test_bad_token_explains_permissions_and_changes_nothing(self):
        code, _, err = self.apply(env={"CLOUDFLARE_API_TOKEN": "nope"})
        self.assertNotEqual(code, 0)
        self.assertIn("Cloudflare Tunnel", err)
        self.assertEqual(FAKE.mutations(), [])

    def test_token_is_never_printed_or_saved(self):
        _, out, err = self.apply()
        self.assertNotIn(GOOD_TOKEN, out + err)
        path = os.path.join(self.tmp, "swarmbox", "cloudflare.json")
        self.assertTrue(os.path.exists(path))
        with open(path) as f:
            self.assertNotIn(GOOD_TOKEN, f.read())


class TestOneName(T):
    """One name is enough: the zone of the address is found in the account."""
    TAIL = ["--email", "me@example.com", "--no-connector", "--no-verify"]

    def hosts(self):
        return [r.get("hostname") for r in FAKE.configs[FAKE.tunnels[0]["id"]]["ingress"]]

    def test_the_address_alone_finds_its_zone(self):
        for argv in (["tty.talkr.run"], ["apply", "tty.talkr.run"], ["--domain", "tty.talkr.run"]):
            with self.subTest(argv=argv):
                FAKE.reset()
                code, out, err = self.run_cli(*(argv + self.TAIL))
                self.assertEqual(code, 0, err)
                self.assertEqual(self.hosts(), ["tty.talkr.run", None])
                with open(os.path.join(self.tmp, "swarmbox", "cloudflare.json")) as f:
                    self.assertEqual(json.load(f)["domain"], "talkr.run")

    def test_an_address_outside_the_saved_domain_is_not_refused(self):
        FAKE.zones.append({"id": "z2", "name": "other.app", "account": {"id": "acc1", "name": "acc"}})
        self.run_cli("web.other.app", *self.TAIL)
        code, _, err = self.run_cli("tty.talkr.run", *self.TAIL)
        self.assertEqual(code, 0, err)
        self.assertIn("tty.talkr.run", self.hosts())

    def test_an_address_on_no_domain_of_the_account_says_so(self):
        code, _, err = self.run_cli("web.nowhere.org", *self.TAIL)
        self.assertNotEqual(code, 0)
        self.assertIn("no domain of this Cloudflare account", err)
        self.assertEqual(FAKE.mutations(), [])

    def test_remove_takes_the_address_alone_too(self):
        self.run_cli("tty.talkr.run", *self.TAIL)
        code, _, err = self.run_cli("remove", "tty.talkr.run", "--yes")
        self.assertEqual(code, 0, err)
        self.assertEqual(FAKE.apps, [])


class TestGuidance(T):
    def test_the_token_link_ticks_the_five_permissions_of_the_table(self):
        import urllib.parse
        q = urllib.parse.parse_qs(urllib.parse.urlsplit(cs.TOKEN_URL).query)
        keys = [k["key"] for k in json.loads(q["permissionGroupKeys"][0])]
        self.assertEqual(keys, [g[0] for g in cs.PERMISSION_GROUPS])
        self.assertIn(cs.TOKEN_URL, cs.TOKEN_HELP)

    def test_a_zone_only_token_is_told_which_account_permission_it_lacks(self):
        FAKE.zone_only = True
        code, _, err = self.apply()
        self.assertNotEqual(code, 0)
        self.assertIn("Access: Organizations, Identity Providers, and Groups | Edit", err)
        self.assertIn("ACCOUNT permission", err)
        self.assertEqual(FAKE.mutations(), [])


class TestTokenCommand(T):
    def test_prints_only_the_tunnel_token_on_stdout_and_never_writes(self):
        self.apply()
        tunnel_id = FAKE.tunnels[0]["id"]
        FAKE.log.clear()
        code, out, err = self.run_cli("token", "--domain", "talkr.run")
        self.assertEqual(code, 0, err)
        self.assertEqual(out, "tok." + tunnel_id + "\n", "stdout must be exactly the token, usable in $(...)")
        self.assertIn("can only connect a connector", err)  # the explanation goes to stderr
        self.assertEqual(FAKE.mutations(), [])

class TestRemove(T):
    def test_remove_undoes_one_hostname_route_first_and_keeps_others(self):
        self.apply()
        self.apply("--name", "second", "--port", "7682")
        FAKE.log.clear()
        code, _, err = self.run_cli("remove", "--domain", "talkr.run", "--name", "second", "--yes")
        self.assertEqual(code, 0, err)
        order = []
        for m, p in FAKE.mutations():
            order.append("dns" if "dns_records" in p else "route" if "configurations" in p
                         else "app" if "access/apps" in p else "policy" if "access/policies" in p else "?")
        self.assertEqual(order, ["dns", "route", "app", "policy"], "route is taken away before the login")
        hosts = [r.get("hostname") for r in FAKE.configs[FAKE.tunnels[0]["id"]]["ingress"]]
        self.assertEqual(hosts, [DEFAULT_NAME + ".talkr.run", None])
        self.assertEqual([a["domain"] for a in FAKE.apps], [DEFAULT_NAME + ".talkr.run"])
        self.assertEqual(len(FAKE.dns), 1)

class TestPreviews(T):
    def ingress(self):
        return [r.get("hostname") for r in FAKE.configs[FAKE.tunnels[0]["id"]]["ingress"]]

    def test_previews_add_the_wildcard_behind_its_own_login_and_rerun_keeps_them(self):
        code, out, err = self.apply("--previews")
        self.assertEqual(code, 0, err)
        self.assertEqual(self.ingress(), [DEFAULT_NAME + ".talkr.run", "*.talkr.run", None])
        wild = FAKE.configs[FAKE.tunnels[0]["id"]]["ingress"][1]
        app = next(a for a in FAKE.apps if a["domain"] == "*.talkr.run")
        self.assertEqual(wild["service"], "http://localhost:7681")
        self.assertEqual(wild["originRequest"]["access"]["audTag"], [app["aud"]])
        self.assertIn("*.talkr.run", [r["name"] for r in FAKE.dns])
        FAKE.log.clear()
        code, _, err = self.apply()           # no flag: remembered
        self.assertEqual(code, 0, err)
        self.assertEqual(FAKE.mutations(), [])

    def test_previews_are_off_without_a_terminal_and_the_answer_is_kept(self):
        self.apply()
        self.assertEqual(self.ingress(), [DEFAULT_NAME + ".talkr.run", None])
        self.apply("--previews")
        self.apply()
        self.assertIn("*.talkr.run", self.ingress(), "the saved answer is reused")
        self.apply("--no-previews")       # declines without removing: `remove --previews` does that
        with open(os.path.join(self.tmp, "swarmbox", "cloudflare.json")) as f:
            self.assertFalse(json.load(f)["previews"])

    def test_the_box_is_told_the_preview_domain_and_forgets_it_on_remove(self):
        box = os.path.join(self.tmp, "ws", ".local", "state", "swarmbox")
        told = os.path.join(box, "previews-host.json")
        os.makedirs(box)
        with open(told, "w") as f:
            json.dump({"domains": ["other.app"], "flat": ["mybox.other.app"]}, f)   # another setup's domain and the flat hosts stay
        self.apply("--previews", "--box-state", box)
        with open(told) as f:     # with the Studio's own name, which no preview name may take
            self.assertEqual(json.load(f), {"domains": ["other.app", "talkr.run"], "studio": [DEFAULT_NAME + ".talkr.run"],
                                            "flat": ["mybox.other.app"]})
        code, _, err = self.run_cli("remove", "--domain", "talkr.run", "--previews", "--yes", "--box-state", box)
        self.assertEqual(code, 0, err)
        with open(told) as f:
            self.assertEqual(json.load(f), {"domains": ["other.app"], "flat": ["mybox.other.app"]})

    def test_a_studio_name_that_is_a_preview_address_is_refused(self):
        for name in ("3030", "port3030"):
            code, _, err = self.apply("--previews", "--name", name)
            self.assertNotEqual(code, 0, name)
            self.assertIn("looks like a preview name", err)

    def test_a_name_added_after_the_wildcard_is_routed_before_it(self):
        self.apply("--previews")
        self.apply("--name", "second", "--port", "7682")
        self.assertEqual(self.ingress(), [DEFAULT_NAME + ".talkr.run", "second.talkr.run", "*.talkr.run", None])

    def test_the_wildcard_of_another_box_is_refused(self):
        self.apply("--previews")
        FAKE.log.clear()
        code, _, err = self.apply("--name", "second", "--port", "7682", "--previews")
        self.assertNotEqual(code, 0)
        self.assertIn("another box", err)

    def test_remove_previews_keeps_the_studio_and_plain_remove_takes_both(self):
        self.apply("--previews")
        code, _, err = self.run_cli("remove", "--domain", "talkr.run", "--previews", "--yes")
        self.assertEqual(code, 0, err)
        self.assertEqual(self.ingress(), [DEFAULT_NAME + ".talkr.run", None])
        self.assertEqual([a["domain"] for a in FAKE.apps], [DEFAULT_NAME + ".talkr.run"])
        self.apply("--previews")
        code, _, err = self.run_cli("remove", "--domain", "talkr.run", "--yes")
        self.assertEqual(code, 0, err)
        self.assertEqual(FAKE.apps, [])
        self.assertEqual(FAKE.dns, [])


class TestPhoneApp(T):
    HOST = DEFAULT_NAME + ".talkr.run"

    def app(self, domain):
        return next((a for a in FAKE.apps if a["domain"] == domain), None)

    def aud_tags(self):
        rule = next(r for r in FAKE.configs[FAKE.tunnels[0]["id"]]["ingress"] if r.get("hostname") == self.HOST)
        return rule["originRequest"]["access"]["audTag"]

    def test_app_adds_the_path_of_the_devices_behind_the_studio_login_with_managed_oauth(self):
        code, out, err = self.apply("--app")
        self.assertEqual(code, 0, err)
        studio, phone = self.app(self.HOST), self.app(self.HOST + "/device/*")
        self.assertIsNotNone(phone)
        self.assertEqual(phone["policies"], studio["policies"], "the same people as the Studio")
        self.assertEqual(phone["allowed_idps"], studio["allowed_idps"], "the same e-mail code")
        oauth = phone["oauth_configuration"]
        self.assertTrue(oauth["enabled"])
        self.assertTrue(oauth["dynamic_client_registration"]["enabled"])
        self.assertEqual(oauth["dynamic_client_registration"]["allowed_uris"], ["dev.swarmbox.app:/oauth/callback"])
        # the origin accepts the phone app's token as well as the Studio's
        self.assertEqual(self.aud_tags(), [studio["aud"], phone["aud"]])
        self.assertIn("phone", out)

    def test_the_phone_app_has_its_login_before_the_route_accepts_it(self):
        self.apply("--app")
        paths = [p for _, p in FAKE.mutations()]
        app_posts = [i for i, (m, p) in enumerate(FAKE.mutations()) if m == "POST" and p.endswith("/access/apps")]
        route = next(i for i, p in enumerate(paths) if p.endswith("/configurations"))
        self.assertEqual(len(app_posts), 2)
        self.assertLess(app_posts[1], route)

    def test_a_rerun_without_the_flag_keeps_it_even_when_cloudflare_json_is_lost(self):
        self.apply("--app")
        FAKE.log.clear()
        code, _, err = self.apply()
        self.assertEqual(code, 0, err)
        self.assertEqual(FAKE.mutations(), [])
        os.unlink(os.path.join(self.tmp, "swarmbox", "cloudflare.json"))
        code, _, err = self.apply()
        self.assertEqual(code, 0, err)
        self.assertEqual(FAKE.mutations(), [])

    def test_off_by_default(self):
        code, _, err = self.apply()
        self.assertEqual(code, 0, err)
        self.assertIsNone(self.app(self.HOST + "/device/*"))
        self.assertEqual(len(self.aud_tags()), 1)

    def test_drift_of_the_oauth_settings_is_repaired(self):
        self.apply("--app")
        phone = self.app(self.HOST + "/device/*")
        phone["oauth_configuration"] = {"enabled": False}
        FAKE.log.clear()
        code, _, err = self.apply()
        self.assertEqual(code, 0, err)
        self.assertEqual([m for m, _ in FAKE.mutations()], ["PUT"])
        self.assertTrue(self.app(self.HOST + "/device/*")["oauth_configuration"]["enabled"])

    def test_the_app_stays_signed_in_as_long_as_the_studio(self):
        self.apply("--app", "--session", "72h")
        self.assertEqual(self.app(self.HOST + "/device/*")["oauth_configuration"]["grant"]["session_duration"], "72h")
        FAKE.log.clear()
        code, _, err = self.apply("--session", "24h")
        self.assertEqual(code, 0, err)
        self.assertEqual(self.app(self.HOST + "/device/*")["oauth_configuration"]["grant"]["session_duration"], "24h")

    def test_the_consent_page_says_swarmbox_and_an_old_name_is_renamed(self):
        self.apply("--app")
        self.assertEqual(self.app(self.HOST + "/device/*")["name"], "SwarmBox")
        self.app(self.HOST + "/device/*")["name"] = "SwarmBox %s phone app" % DEFAULT_NAME
        FAKE.log.clear()
        self.apply()
        self.assertEqual([m for m, _ in FAKE.mutations()], ["PUT"])
        self.assertEqual(self.app(self.HOST + "/device/*")["name"], "SwarmBox")
        code, _, err = self.apply("--app", "--name", "second", "--port", "7682")
        self.assertEqual(code, 0, err)
        self.assertEqual(self.app("second.talkr.run/device/*")["name"], "SwarmBox second")

    def test_extra_fields_the_api_adds_are_not_drift(self):
        self.apply("--app")
        self.app(self.HOST + "/device/*")["oauth_configuration"]["dynamic_client_registration"]["client_ttl"] = "24h"
        FAKE.log.clear()
        self.apply()
        self.assertEqual(FAKE.mutations(), [])

    def test_no_app_takes_it_away_route_first_and_keeps_the_studio(self):
        self.apply("--app")
        studio = self.app(self.HOST)
        FAKE.log.clear()
        code, _, err = self.apply("--no-app")
        self.assertEqual(code, 0, err)
        muts = FAKE.mutations()
        route = next(i for i, (m, p) in enumerate(muts) if p.endswith("/configurations"))
        delete = next(i for i, (m, p) in enumerate(muts) if m == "DELETE")
        self.assertLess(route, delete)
        self.assertIsNone(self.app(self.HOST + "/device/*"))
        self.assertEqual(self.app(self.HOST), studio)
        self.assertEqual(self.aud_tags(), [studio["aud"]])
        FAKE.log.clear()
        self.apply()       # remembered off
        self.assertEqual(FAKE.mutations(), [])

    def test_remove_takes_the_phone_app_before_the_policy_it_shares(self):
        self.apply("--app")
        FAKE.log.clear()
        code, _, err = self.run_cli("remove", "--domain", "talkr.run", "--yes")
        self.assertEqual(code, 0, err)
        self.assertEqual(FAKE.apps, [])
        self.assertEqual(FAKE.policies, [])
        muts = FAKE.mutations()
        last_app = max(i for i, (m, p) in enumerate(muts) if m == "DELETE" and "/access/apps/" in p)
        policy = next(i for i, (m, p) in enumerate(muts) if m == "DELETE" and "/access/policies/" in p)
        self.assertLess(last_app, policy)

    def test_dry_run_and_status_change_nothing(self):
        for cmd in (["--dry-run"], ["status"]):
            FAKE.reset()
            code, _, err = self.run_cli(*(cmd + BASE + ["--app"]))
            self.assertEqual(code, 0, err)
            self.assertEqual(FAKE.mutations(), [])

    def test_both_flags_are_refused(self):
        code, _, _ = self.apply("--app", "--no-app")
        self.assertNotEqual(code, 0)
        self.assertEqual(FAKE.mutations(), [])


class TestConnector(T):
    HTTP = True

    def setUp(self):
        super().setUp()
        self.conn = ["--domain", "talkr.run", "--email", "me@example.com", "--no-verify"]

    def calls(self):
        p = os.path.join(self.shim, "calls")
        if not os.path.exists(p):
            return []
        with open(p) as f:
            return f.read().splitlines()

    def test_connector_runs_with_token_in_env_not_argv_and_is_idempotent(self):
        code, _, err = self.run_cli(*self.conn)
        self.assertEqual(code, 0, err)
        runs = [c for c in self.calls() if c.startswith("run ")]
        self.assertEqual(len(runs), 1)
        self.assertIn("--network=host", runs[0])
        self.assertIn("--restart=always", runs[0])
        self.assertIn("--user root", runs[0])
        self.assertNotIn("tok.", runs[0], "token must not be on the command line")
        with open(os.path.join(self.shim, "env")) as f:
            self.assertIn("TUNNEL_TOKEN=tok.tun", f.read())
        self.run_cli(*self.conn)
        self.assertEqual(len([c for c in self.calls() if c.startswith("run ")]), 1, "no second connector")
        with open(os.path.join(self.shim, "state"), "w") as f:
            f.write("running tok.another\n")
        self.run_cli(*self.conn)
        self.assertEqual([c.split()[0] for c in self.calls()][-3:], ["inspect", "rm", "run"], "a connector of another tunnel is replaced")

    def test_remove_stops_the_connector_only_with_the_last_name_of_the_tunnel(self):
        self.run_cli(*self.conn)
        self.run_cli(*self.conn, "--name", "second", "--port", "7682")
        self.assertEqual(self.remove("--name", "second")[0], 0)
        self.assertEqual([c for c in self.calls() if c.startswith("rm ")], [], "the first name still uses it")
        self.assertEqual(self.remove()[0], 0)
        self.assertEqual([c for c in self.calls() if c.startswith("rm ")], ["rm -f " + DEFAULT_CONNECTOR])

    def remove(self, *extra):
        return self.run_cli("remove", "--domain", "talkr.run", "--yes", *extra)

class TestVerify(unittest.TestCase):
    def serve(self, status, location=""):
        class H(http.server.BaseHTTPRequestHandler):
            def log_message(self, *a):
                pass

            def do_GET(self):
                self.send_response(status)
                if location:
                    self.send_header("Location", location)
                self.send_header("Content-Length", "0")
                self.end_headers()
        srv = Server(("127.0.0.1", 0), H)
        threading.Thread(target=srv.serve_forever, kwargs={"poll_interval": 0.01}, daemon=True).start()   # shutdown() waits for one poll
        self.addCleanup(srv.server_close)
        self.addCleanup(srv.shutdown)
        return "http://127.0.0.1:%d/" % srv.server_address[1]

    def serve_headers(self, status, headers):
        class H(http.server.BaseHTTPRequestHandler):
            def log_message(self, *a):
                pass

            def do_GET(self):
                self.send_response(status)
                for k, v in headers.items():
                    self.send_header(k, v)
                self.send_header("Content-Length", "0")
                self.end_headers()
        srv = Server(("127.0.0.1", 0), H)
        threading.Thread(target=srv.serve_forever, kwargs={"poll_interval": 0.01}, daemon=True).start()
        self.addCleanup(srv.server_close)
        self.addCleanup(srv.shutdown)
        return "http://127.0.0.1:%d/device/gateway/v1" % srv.server_address[1]

    def test_the_phone_gate_tells_managed_oauth_from_the_login_page_and_an_open_door(self):
        meta = 'Bearer realm="x", resource_metadata="https://w/.well-known/cloudflare-access-protected-resource/device/gateway/v1"'
        cases = [
            (401, {"WWW-Authenticate": meta}, "oauth"),
            (302, {"Location": "https://team.cloudflareaccess.com/cdn-cgi/access/login/w"}, "login-page"),
            (200, {}, "exposed"),
        ]
        for status, headers, want in cases:
            self.assertEqual(cs.check_phone_gate(self.serve_headers(status, headers), timeout=0)[0], want, status)

    def test_redirect_to_access_is_protected(self):
        url = self.serve(302, "https://team.cloudflareaccess.com/cdn-cgi/access/login/x?kid=1")
        self.assertEqual(cs.check_protected(url, timeout=5)[0], "protected")

class TestDefaultNames(unittest.TestCase):
    """The default name, the tunnel and the connector come from container/host/DEFAULTS, read next to the script."""

    def test_defaults_of_the_parser_and_the_connector(self):
        a = cs.build_parser().parse_args([])
        self.assertEqual((a.name, a.tunnel), (DEFAULT_NAME, DEFAULT_NAME))
        self.assertEqual(cs.CONNECTOR_NAME, DEFAULT_CONNECTOR)
        self.assertEqual(cs.DEFAULT_NAME, DEFAULT_NAME)

    def test_the_script_reads_the_defaults_file_next_to_it_and_refuses_without_one(self):
        import shutil
        import subprocess
        d = tempfile.mkdtemp(prefix="swarmbox-test-cfdefaults-")
        try:
            shutil.copy(SCRIPT, d)
            r = subprocess.run([sys.executable, "-I", os.path.join(d, "cloudflare-setup.py"), "--help"],
                               capture_output=True, text=True, cwd=d, env=dict(os.environ, COLUMNS="80"))
            self.assertNotEqual(r.returncode, 0)          # no DEFAULTS here, and no container/host/ below it
            self.assertIn("DEFAULTS", r.stderr)
            with open(os.path.join(d, "DEFAULTS"), "w") as f:
                f.write("SWARMBOX_DEFAULT_NAME=flipped\nSWARMBOX_DEFAULT_IMAGE_REPO='ghcr.io/<org>/flipped'\n")
            r = subprocess.run([sys.executable, "-I", os.path.join(d, "cloudflare-setup.py"), "--help"],
                               capture_output=True, text=True, cwd=d, env=dict(os.environ, COLUMNS="80"))
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertIn("(default:\n                        flipped)", r.stdout)   # argparse wraps the help text
            self.assertIn("remove --name flipped --yes", r.stdout)
        finally:
            shutil.rmtree(d)


if __name__ == "__main__":
    unittest.main(verbosity=2)
