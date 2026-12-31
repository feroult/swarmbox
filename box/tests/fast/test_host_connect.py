"""`swarmbox connect`: the host's side, against a service of this test on 127.0.0.1 and the shared FakePodman.

The credential, the code's secret and the tunnel's token must never be an argument of a program nor be printed; the connector gets the folder of the door and
nothing else of the box.
Run: python3 tests/fast/test_host_connect.py
"""
import http.server
import json
import os
import re
import socket
import stat
import subprocess
import sys
import threading
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402
from host_support import NAME, UpBase, line  # noqa: E402

CN = NAME + "-connect"
SECRET, CREDENTIAL, TOKEN = "code-secret-1", "credential_1", "dHVubmVsLXRva2Vu="
KEYS = '{"keys":[{"kty":"OKP","crv":"Ed25519","x":"AAAA_-","kid":"k1"}]}'
PINNED = "docker.io/cloudflare/cloudflared:2026.10.7"
CONFIRMED = dict(state="confirmed", box="b7f3a9c2k", host="b7f3a9c2k.example.app", credential=CREDENTIAL, tunnel_token=TOKEN, keys=KEYS, account="ana@example.com")


class Service:
    """Answers each call with the next of its list; the last one stays."""

    def __init__(self, test):
        self.asked, self.says = [], {}
        me = self

        class H(http.server.BaseHTTPRequestHandler):
            def answer(self):
                n = int(self.headers.get("content-length") or 0)
                what = "%s %s" % (self.command, self.path[len("/connect/v1/"):])
                me.asked.append((what, self.headers.get("authorization"), self.rfile.read(n).decode()))
                all_ = me.says.get(what) or [(500, {})]
                status, o = all_.pop(0) if len(all_) > 1 else all_[0]
                b = "".join("%s=%s\n" % kv for kv in o.items()).encode()
                self.send_response(status)
                self.send_header("content-length", str(len(b)))
                self.end_headers()
                self.wfile.write(b)

            do_GET = do_POST = do_DELETE = answer

            def log_message(self, *a):
                pass

        self.server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        test.addCleanup(self.server.server_close)
        test.addCleanup(self.server.shutdown)
        self.url = "http://127.0.0.1:%d" % self.server.server_address[1]

    def calls(self):
        return [a[0] for a in self.asked]


class ConnectTest(UpBase):
    def setUp(self):
        super().setUp()
        self.podman()
        self.service = Service(self)
        self.service.says = {
            "POST codes": [(200, dict(code="ABCD-2345", secret=SECRET, url="https://example.app/connect?code=ABCD-2345"))],
            "POST codes/poll": [(200, dict(state="waiting")), (200, CONFIRMED)],
            "GET box": [(200, dict(state="starting")), (200, dict(state="online"))],
            "DELETE box": [(200, dict(state="removed"))],
        }
        self.door = os.path.join(self.state, "connect", NAME)
        os.makedirs(self.door)
        self.sock = socket.socket(socket.AF_UNIX)
        self.addCleanup(self.sock.close)
        self.sock.bind(os.path.join(self.door, "door.sock"))
        self.file = os.path.join(self.home, ".config", "swarmbox", ".connect")
        self.script()

    def script(self, connector=None, state="running", box=True, code=0):
        """`connector`: what its inspect prints (None: there is none)."""
        c = self.conf(lookup={"stdout": self.box(state)} if box else None)
        none = {"exit": 125, "stderr": "Error: no such container %s\n" % CN}
        c["container"]["rules"].insert(0, {"match": ["inspect", CN], **({"stdout": connector + "\n"} if connector else none)})
        c["exec"] = {"rules": [{"match": ["test -f"], "exit": code}, {"match": ["box.json"]}], "default": {"stdout": "ok\n"}}
        self.fp.configure(c)

    def box(self, state="running"):
        if not hasattr(self, "_line"):
            self._line = self.matching_line()
        return self._line.replace("running", state, 1)

    def connect(self, *args, **env):
        yes = env.pop("answer", "y\n")
        return subprocess.run([self.helper, "connect", *args], capture_output=True, text=True, input=yes, cwd=self.tmp, timeout=60, env=self.env(SWARMBOX_CONNECT_SERVICE=self.service.url, SWARMBOX_TEST_NAP="0.001", **env))

    def runs(self):
        return [c for c in self.subs("run") if CN in c]

    def clean(self, *results):
        for secret in (SECRET, CREDENTIAL, TOKEN):
            for c in self.calls():
                self.assertFalse(any(secret in a for a in c), c)
            for r in results:
                self.assertNotIn(secret, r.stdout + r.stderr)

    def test_from_the_code_to_the_box_online(self):
        r = self.connect()
        self.assertEqual((r.returncode, r.stderr), (0, ""), r.stdout)
        self.assertIn("https://example.app/connect?code=ABCD-2345", r.stdout)
        self.assertIn("Confirmed by  ana@example.com", r.stdout)
        self.assertIn("Open it at", r.stdout)
        self.assertEqual(self.service.calls(), ["POST codes", "POST codes/poll", "POST codes/poll", "GET box", "GET box"])
        auth = [a[1] for a in self.service.asked]
        self.assertEqual(auth, [None, "Bearer " + SECRET, "Bearer " + SECRET, "Bearer " + CREDENTIAL, "Bearer " + CREDENTIAL])
        self.assertEqual(list(json.loads(self.service.asked[0][2])), ["name"])
        self.assertEqual(len(self.runs()), 1)
        run = self.runs()[0]
        label = run[run.index("--label") + 1]
        self.assertRegex(label, r"^swarmbox\.connect=[0-9a-f]{64}$")
        self.assertEqual(run, ["run", "-d", "--name", CN, "--label", label, "--restart=always", "--cap-drop=all", "--cap-add=NET_ADMIN", "--cap-add=SETPCAP", "--user=root",
                               "-v", self.door + ":/run/connect", "--mount", "type=image,source=%s,destination=/cloudflared" % PINNED, "-e", "TUNNEL_TOKEN",
                               "--entrypoint", "/usr/local/lib/swarmbox/bin/swarmbox-connector", "sha256:aaa",
                               "/cloudflared/usr/local/bin/cloudflared", "tunnel", "--no-autoupdate", "run"])
        self.assertEqual(self.fp.envs()[self.calls().index(run)].get("TUNNEL_TOKEN"), TOKEN)
        self.assertEqual(stat.S_IMODE(os.stat(self.file).st_mode), 0o600)
        self.clean(r)

        # the second time: no code, the same connector, and the setting told to the box again
        self.script(connector="%s|%s|true" % (CN, label.split("=")[1]))
        r = self.connect()
        self.assertEqual((r.returncode, r.stderr), (0, ""))
        self.assertEqual(self.service.calls()[5:], ["GET box", "GET box"])
        self.assertEqual(len(self.runs()), 1)

        # `up` starts it with the box, and makes it again when it was made otherwise
        self.script(connector="%s|%s|false" % (CN, label.split("=")[1]))
        n = len(self.calls())
        self.assertEqual(self.run_h("up").returncode, 0)
        self.assertIn(["start", CN], self.calls()[n:])
        self.script(connector="%s|%s|true" % (CN, "0" * 64))
        self.assertEqual(self.run_h("up").returncode, 0)
        self.assertIn(["rm", "-f", CN], self.calls())
        self.assertEqual(len(self.runs()), 2)
        self.clean()

    def test_what_the_box_is_told_has_no_token(self):
        """The line that goes to the box's shell, with a podman that keeps it."""
        told = os.path.join(self.tmp, "told")
        exe = os.path.join(self.fp.dir, "podman")
        with open(exe) as f:
            text = f.read()
        with open(exe, "w") as f:
            f.write(text.replace("#!/bin/sh\n", '#!/bin/sh\ncase "$1 $2" in "exec -i") cat > "%s" ;; esac\n' % told, 1))
        self.assertEqual(self.connect().returncode, 0)
        with open(told) as f:
            text = f.read()
        self.assertEqual(json.loads(text), {"v": 1, "service": self.service.url, "box": "b7f3a9c2k", "host": "b7f3a9c2k.example.app", "credential": CREDENTIAL, "keys": json.loads(KEYS)})
        self.assertNotIn(TOKEN, text)

    def test_nothing_happens_before_the_command(self):
        r = self.run_h("up")
        self.assertEqual((r.returncode, r.stderr), (0, ""))
        self.assertEqual([c for c in self.calls() if CN in c], [])
        self.assertEqual(self.service.asked, [])

    def test_what_stops_it_comes_before_a_code(self):
        cases = [(dict(box=False), {}, 5, "swarmbox up"), (dict(state="exited"), {}, 5, "not running"), (dict(code=1), {}, 5, "swarmbox update"),
                 ({}, {"SWARMBOX_WEB": "0"}, 4, "WEB is 0"), ({}, {"SWARMBOX_TEST_OS": "Darwin"}, 4, "macOS")]
        for script, env, rc, words in cases:
            with self.subTest(words):
                self.script(**script)
                r = self.connect(**env)
                self.assertEqual(r.returncode, rc, r.stderr)
                self.assertIn(words, r.stderr)
        for bad in ("http://example.app", "https://", "https://a b", 'https://a"b', "https://a/b", "ftp://a"):
            with self.subTest(bad):
                self.assertEqual(self.run_h("connect", env=self.env(SWARMBOX_CONNECT_SERVICE=bad)).returncode, 2)
        self.assertEqual(self.service.asked, [])
        self.assertFalse(os.path.exists(self.file))

    def test_a_no_of_the_service_is_said_and_nothing_is_left(self):
        self.service.says["POST codes"] = [(503, dict(error="paused", message="No new box\x1b[31m now."))]
        r = self.connect()
        self.assertEqual((r.returncode, r.stderr), (1, "swarmbox: No new box[31m now.\n"))
        self.service.says["POST codes"] = [(200, dict(code="A", secret=SECRET, url="u"))]
        self.service.says["POST codes/poll"] = [(410, dict(error="expired", message="The code is over."))]
        r = self.connect()
        self.assertEqual((r.returncode, "The code is over." in r.stderr), (1, True))
        self.assertFalse(os.path.exists(self.file))
        self.assertEqual(self.runs(), [])

    def test_an_answer_that_could_be_more_than_a_value_is_refused(self):
        for key, bad in (("box", "../x"), ("host", "evil.org"), ("host", 'b7f3a9c2k.a"b'), ("credential", "a b"), ("tunnel_token", "$(x)"), ("tunnel_token", ""), ("keys", "x"), ("keys", '{"a":"$(x)"}')):
            with self.subTest(key=key, bad=bad):
                self.service.says["POST codes/poll"] = [(200, dict(CONFIRMED, **{key: bad}))]
                r = self.connect()
                self.assertEqual((r.returncode, "not one" in r.stderr), (1, True), r.stderr)
                self.assertFalse(os.path.exists(self.file))
        self.assertEqual(self.runs(), [])

    def test_an_account_that_is_not_the_persons_gets_nothing(self):
        for answer in ("n\n", "\n", "", "yep\n"):
            with self.subTest(answer):
                self.service.says["POST codes/poll"] = [(200, CONFIRMED)]
                r = self.connect(answer=answer)
                self.assertEqual((r.returncode, "nothing was opened" in r.stderr), (1, True), r.stderr)
                self.assertEqual(self.service.asked[-1][:2], ("DELETE box", "Bearer " + CREDENTIAL))
        self.assertEqual((self.runs(), [c for c in self.calls() if c[:2] == ["exec", "-i"]], os.path.exists(self.file)), ([], [], False))

    def test_the_folder_of_the_door_is_the_hosts_and_the_box_is_made_with_it(self):
        flags = self.creation_flags()
        self.assertEqual(flags[flags.index(self.door + ":/run/swarmbox-connect") - 1], "-v")
        self.assertFalse(self.door.startswith(self.ws))

    def test_a_file_that_was_changed_to_name_another_service_is_not_followed(self):
        self.assertEqual(self.connect().returncode, 0)
        with open(self.file) as f:
            text = f.read()
        with open(self.file, "w") as f:
            f.write(re.sub("SERVICE=.*", "SERVICE=http://evil.example", text))
        n = len(self.runs())
        self.assertEqual(self.run_h("up").returncode, 0)
        self.assertEqual(len(self.runs()), n)

    def test_a_container_of_somebody_else_with_the_name_is_left_alone(self):
        for label in ("", "<no value>"):
            self.script(connector="%s|%s|true" % (CN, label))
            r = self.connect()
            self.assertEqual((r.returncode, "did not make" in r.stderr), (1, True), r.stderr)
        self.assertEqual(self.subs("rm"), [])

    def test_status(self):
        r = self.connect("--status")
        self.assertEqual((r.returncode, "not connected" in r.stdout), (1, True))
        self.assertEqual(self.connect().returncode, 0)
        r = self.connect("--status")
        self.assertEqual((r.returncode, r.stdout), (0, "connected to %s: online\n  address: https://b7f3a9c2k.example.app\n" % self.service.url))
        for status, o, words in ((200, dict(state="offline"), "offline"), (401, {}, "removed from the account"), (500, {}, "answered 500")):
            self.service.says["GET box"] = [(status, o)]
            r = self.connect("--status")
            self.assertEqual((r.returncode, words in r.stdout + r.stderr), (1, True), r.stdout + r.stderr)
        self.clean(r)

    def test_off(self):
        self.assertEqual(self.connect().returncode, 0)
        self.script(connector="%s|%s|true" % (CN, "a" * 64))
        r = self.connect("--off")
        self.assertEqual((r.returncode, r.stderr), (0, ""))
        self.assertEqual(self.service.asked[-1][:2], ("DELETE box", "Bearer " + CREDENTIAL))
        self.assertIn(["rm", "-f", CN], self.calls())
        self.assertTrue(any(c[0] == "exec" and "rm -f" in c[-1] and "box.json" in c[-1] for c in self.calls()))
        self.assertFalse(os.path.exists(self.file))
        r = self.connect("--off")
        self.assertEqual((r.returncode, "not connected" in r.stdout), (0, True))

    def test_off_with_the_service_away_shuts_the_box_now_and_tells_the_account_later(self):
        self.assertEqual(self.connect().returncode, 0)
        self.script(connector="%s|%s|true" % (CN, "a" * 64))
        self.service.says["DELETE box"] = [(500, {})]
        r = self.connect("--off")
        self.assertEqual((r.returncode, "still lists it" in r.stderr), (1, True), r.stderr)
        self.assertIn(["rm", "-f", CN], self.calls())
        self.assertTrue(os.path.exists(self.file))
        self.script()
        n = len(self.runs())
        self.assertEqual(self.run_h("up").returncode, 0)
        self.assertEqual(len(self.runs()), n, "`up` does not bring it back")
        self.service.says["DELETE box"] = [(200, {})]
        self.assertEqual(self.connect("--off").returncode, 0)
        self.assertFalse(os.path.exists(self.file))

    def test_a_box_removed_at_the_site_can_be_connected_again(self):
        self.assertEqual(self.connect().returncode, 0)
        self.service.says["GET box"] = [(401, {}), (200, dict(state="online"))]
        self.service.says["POST codes/poll"] = [(200, CONFIRMED)]
        self.script(connector="%s|%s|true" % (CN, "a" * 64))
        r = self.connect()
        self.assertEqual((r.returncode, r.stderr), (0, ""))
        self.assertEqual(self.service.calls().count("POST codes"), 2)

    def test_the_connector_starts_only_behind_its_firewall(self):
        """The entry with fakes that say what they were asked: no program runs when a step before it fails."""
        entry = os.path.join(ROOT, "container", "scripts", "swarmbox-connector.sh")
        fakes = os.path.join(self.tmp, "fakes")
        os.mkdir(fakes)
        for name, body in (("nft", 'cat > "%s/rules"; exit ${NFT_RC:-0}' % self.tmp), ("setpriv", 'echo "$@" >> "%s/ran"' % self.tmp), ("awk", "[ -n \"$NO_NS\" ] || echo 10.0.2.3")):
            p = os.path.join(fakes, name)
            with open(p, "w") as f:
                f.write("#!/bin/sh\n%s\n" % body)
            os.chmod(p, 0o755)
        ran = os.path.join(self.tmp, "ran")
        env = {"PATH": fakes + ":/usr/bin:/bin"}
        for bad in ({"NFT_RC": "1"}, {"NO_NS": "1"}):
            self.assertNotEqual(subprocess.run(["sh", entry, "program"], env=dict(env, **bad), capture_output=True).returncode, 0)
            self.assertFalse(os.path.exists(ran))
        self.assertEqual(subprocess.run(["sh", entry, "program"], env=env, capture_output=True).returncode, 0)
        with open(ran) as f:
            self.assertEqual(f.read(), "--bounding-set=-all --inh-caps=-all --ambient-caps=-all --no-new-privs program\n")
        with open(os.path.join(self.tmp, "rules")) as f:
            rules = f.read()
        self.assertIn("policy drop", rules)
        self.assertTrue(re.search(r"ip daddr \{ 10\.0\.2\.3 \}.*dport 53 accept", rules))
        self.assertEqual(re.findall(r"dport (\S+)", rules), ["53", "7844", "7844"])
        self.assertEqual(re.findall(r"ip6? daddr \{ (.*?) \}", rules)[1:], ["198.41.192.0/24, 198.41.200.0/24", "2606:4700:a0::/48, 2606:4700:a8::/48"])


if __name__ == "__main__":
    unittest.main()
