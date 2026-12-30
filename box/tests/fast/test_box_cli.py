"""swarmbox-box (container/scripts/swarmbox-box.py) against a fake warden: a thread serving a unix socket in a mktemp folder, given to
the command as SWARMBOX_HOST_DIR, answering with the JSON lines a test chooses. The rebuild runs a fake podman (SWARMBOX_BOX_PODMAN)
that logs its arguments and prints an "archive" for save. No host, no real Podman, no network.

Run: python3 tests/fast/test_box_cli.py
The check (a newer release?) asks a fake registry and changelog: an HTTP server on 127.0.0.1 that wants the anonymous token a 401
names, pages its tag list, and serves CHANGELOG.md; the time is SWARMBOX_BOX_NOW.
"""
import http.server
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import unittest
import urllib.parse

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import clean_env  # noqa: E402,F401
from run_program import run_program  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
CLI = os.path.join(ROOT, "container", "scripts", "swarmbox-box.py")
with open(os.path.join(ROOT, "container", "host", "DEFAULTS")) as _f:
    OFFICIAL = next(ln.split("=", 1)[1].strip().strip("'\"") for ln in _f if ln.startswith("SWARMBOX_DEFAULT_IMAGE_REPO="))
OWNER_REPO = OFFICIAL.split("/", 1)[1]   # the repository's path in its registry, and on GitHub (ghcr.io/<owner>/<name>)

FAKE_PODMAN = """#!/bin/sh
echo "$*" >> "$FAKE_PODMAN_LOG"
case $1 in
  build) for a in "$@"; do case $a in -f) next=1 ;; *) [ "${next:-}" = 1 ] && cp "$a" "$FAKE_CF_COPY"; next= ;; esac; done
         echo "STEP 1/2: FROM node"; [ -f "$FAKE_BUILD_FAIL" ] && exit 1; echo "COMMIT localhost/swarmbox-box-build:latest" ;;
  save) printf 'OCI-ARCHIVE-BYTES' ;;
esac
"""


def read(path):
    with open(path) as f:
        return f.read()


class FakeWarden:
    """Accepts connections on <dir>/warden.sock. For each: reads the verb line; for `load`, sends the first of `replies` (accepted or a
    refusal) before it reads the archive, as the host does, and closes at once after a refusal; then reads the rest to EOF, records the
    request, writes the remaining `replies` (dicts as JSON lines) and closes."""

    def __init__(self, path, replies):
        self.replies = replies
        self.requests = []
        self.s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.s.bind(path)
        self.s.listen(4)
        self.t = threading.Thread(target=self.run, daemon=True)
        self.t.start()

    def send(self, c, r):
        c.sendall((json.dumps(r) + "\n").encode())

    def run(self):
        while True:
            try:
                c, _ = self.s.accept()
            except OSError:
                return
            with c:
                c.settimeout(10)
                data, replies = b"", list(self.replies)
                try:
                    while b"\n" not in data:
                        d = c.recv(65536)
                        if not d:
                            break
                        data += d
                    if data.startswith(b"load\n") and replies:
                        first = replies.pop(0)
                        self.send(c, first)
                        if first.get("error"):
                            self.requests.append(data)
                            continue
                    while True:
                        d = c.recv(65536)
                        if not d:
                            break
                        data += d
                    self.requests.append(data)
                    for r in replies:
                        self.send(c, r)
                except OSError:
                    self.requests.append(data)

    def close(self):
        # wake the accept and wait for the thread before the fd is closed: a thread still about to accept on that fd number would
        # otherwise accept on the next test's socket (the number is reused) and answer it with these replies
        try:
            self.s.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass
        self.t.join(10)
        self.s.close()


class Base(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp(prefix="sbbox-")   # short: a unix socket path holds at most 107 bytes
        self.addCleanup(shutil.rmtree, self.dir, True)
        self.origin = os.path.join(self.dir, "ORIGIN")

    def warden(self, replies, **kw):
        w = FakeWarden(os.path.join(self.dir, "warden.sock"), replies, **kw)
        self.addCleanup(w.close)
        return w

    def status(self, data):
        with open(os.path.join(self.dir, "status.json"), "w") as f:
            json.dump(data, f)

    def run_cli(self, *args, env=None, cwd=None, real=False):
        home = os.path.join(self.dir, "home")   # no ~/swarmbox unless a test makes one
        os.makedirs(home, exist_ok=True)
        helper = os.path.join(self.dir, "helper")   # the image's VERSION and DEFAULTS (a test writes them)
        os.makedirs(helper, exist_ok=True)
        e = dict(os.environ, SWARMBOX_HOST_DIR=self.dir, SWARMBOX_ORIGIN_FILE=self.origin, HOME=home,
                 XDG_STATE_HOME=os.path.join(self.dir, "state"), SWARMBOX_BOX_HELPER_DIR=helper)
        e.update(env or {})
        if real:
            return subprocess.run([sys.executable, CLI, *args], capture_output=True, text=True, env=e, timeout=60, cwd=cwd or home)
        return run_program(CLI, *args, env=e, cwd=cwd or home)


class Verbs(Base):
    def test_restart_done(self):
        w = self.warden([{"phase": "accepted"}, {"phase": "done", "message": "restarted"}])
        r = self.run_cli("restart", real=True)   # the program itself, as the box runs it; the other tests run it in this process
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(w.requests, [b"restart\n"])
        self.assertIn("restarted", r.stderr)

    def test_reset_dropped_after_accepted_is_success(self):
        self.warden([{"phase": "accepted"}])
        r = self.run_cli("reset")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("going down", r.stderr)

    def test_release_rolled_back_fails(self):
        self.warden([{"phase": "accepted"}, {"phase": "switch"}, {"phase": "rolled-back", "message": "back on the old image"}])
        self.assertEqual(self.run_cli("release").returncode, 1)

    def test_job_failed(self):
        self.warden([{"phase": "accepted"}, {"phase": "failed", "message": "podman: no space"}])
        r = self.run_cli("reset")
        self.assertEqual(r.returncode, 1)
        self.assertIn("no space", r.stderr)

    def test_closed_without_answer_fails(self):
        self.warden([])
        self.assertEqual(self.run_cli("restart").returncode, 1)

    def test_busy_and_rate_limited_exit_4(self):
        for code in ("busy", "rate-limited"):
            with self.subTest(code=code):
                w = self.warden([{"error": code, "message": "a job runs"}])
                self.assertEqual(self.run_cli("restart").returncode, 4)
                w.close()
                os.unlink(os.path.join(self.dir, "warden.sock"))

    def test_unsupported_exit_3(self):
        self.warden([{"error": "unsupported", "message": "workspace contains host files"}])
        self.assertEqual(self.run_cli("reset").returncode, 3)

    def test_no_socket_exit_3_with_host_command(self):
        r = self.run_cli("restart")
        self.assertEqual(r.returncode, 3)
        self.assertIn("swarmbox restart", r.stderr)
        self.assertIn("swarmbox warden on", r.stderr)

    def test_refused_connection_exit_3(self):
        s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        s.bind(os.path.join(self.dir, "warden.sock"))   # bound, never listening: ECONNREFUSED, as a stopped socket unit
        self.addCleanup(s.close)
        self.assertEqual(self.run_cli("reset").returncode, 3)

    def test_usage(self):
        self.assertEqual(self.run_cli().returncode, 2)
        self.assertEqual(self.run_cli("restart", "now").returncode, 2)
        self.assertEqual(self.run_cli("explode").returncode, 2)


class Status(Base):
    def test_json_refreshes_and_reports(self):
        w = self.warden([{"phase": "done"}])
        self.status({"schema": 1, "warden": "on", "image": {"current": "ghcr.io/x/swarmbox:2.3.1", "origin": "release"},
                     "pending": {"reset": True}})
        r = self.run_cli("status", "--json")
        self.assertEqual(r.returncode, 0, r.stderr)
        out = json.loads(r.stdout)
        self.assertEqual(w.requests, [b"status\n"])
        self.assertTrue(out["reachable"])
        self.assertTrue(out["status"]["pending"]["reset"])
        self.assertIsNone(out["origin"])

    def test_cached_does_not_connect(self):
        w = self.warden([])
        r = self.run_cli("status", "--json", "--cached")
        self.assertEqual(r.returncode, 0)
        self.assertEqual(w.requests, [])
        out = json.loads(r.stdout)
        self.assertIsNone(out["reachable"])
        self.assertTrue(out["socket"])

    def test_no_warden_exit_3_still_prints(self):
        self.status({"warden": "off"})
        r = self.run_cli("status")
        self.assertEqual(r.returncode, 3)
        self.assertIn("warden:", r.stdout)

    def test_status_says_when_dev_is_on(self):
        self.status({"warden": "on", "dev": True})
        r = self.run_cli("status", "--cached")
        self.assertIn("warden:   on (dev)\n", r.stdout)

    def test_checkout_ahead_of_image(self):
        repo = os.path.join(self.dir, "ck")
        os.makedirs(repo)
        g = ["git", "-C", repo, "-c", "user.email=x@x", "-c", "user.name=x"]
        subprocess.run(["git", "init", "-q", repo], check=True)
        subprocess.run(g + ["commit", "-q", "--allow-empty", "-m", "a"], check=True)
        with open(self.origin, "w") as f:
            f.write("path=%s\ncommit=0000000000000000000000000000000000000000\n" % repo)
        r = self.run_cli("status", "--json", "--cached")
        c = json.loads(r.stdout)["checkout"]
        self.assertTrue(c["exists"])
        self.assertTrue(c["differs"])
        self.assertFalse(c["dirty"])
        # the commit of the image, with a change on top, differs too; without one it does not
        with open(self.origin, "w") as f:
            f.write("path=%s\ncommit=%s\n" % (repo, c["head"]))
        seen = []
        for _ in range(2):
            c = json.loads(self.run_cli("status", "--json", "--cached").stdout)["checkout"]
            seen.append((c["dirty"], c["differs"]))
            open(os.path.join(repo, "new"), "w").close()
        self.assertEqual(seen, [(False, False), (True, True)])


class Rebuild(Base):
    def checkout(self):
        repo = os.path.join(self.dir, "ck")
        shutil.copytree(self.made, repo)
        return repo

    @classmethod
    def setUpClass(cls):
        super().setUpClass()
        tmp = tempfile.mkdtemp(prefix="sbbox-")
        cls.addClassCleanup(shutil.rmtree, tmp, True)
        cls.made = repo = os.path.join(tmp, "ck")   # made once; each test gets a copy
        os.makedirs(os.path.join(repo, "box", "container", "host"))
        with open(os.path.join(repo, "box", "Dockerfile"), "w") as f:
            f.write("ARG NODE_VERSION=24\nFROM node:${NODE_VERSION}-slim\nRUN apt-get update\nUSER agent\nCMD [\"serve\"]\n")
        with open(os.path.join(repo, "box", "container", "host", "VERSION"), "w") as f:
            f.write("2.3.1\n")
        g = ["git", "-C", repo, "-c", "user.email=x@x", "-c", "user.name=x"]
        subprocess.run(["git", "init", "-q", "--template=", repo], check=True)
        subprocess.run(["git", "-C", repo, "add", "."], check=True)
        subprocess.run(g + ["commit", "-q", "-m", "a"], check=True)

    def fake_env(self):
        podman = os.path.join(self.dir, "podman")
        with open(podman, "w") as f:
            f.write(FAKE_PODMAN)
        os.chmod(podman, 0o755)
        self.log = os.path.join(self.dir, "podman.log")
        self.cf = os.path.join(self.dir, "cf.copy")
        return {"SWARMBOX_BOX_PODMAN": podman, "FAKE_PODMAN_LOG": self.log, "FAKE_CF_COPY": self.cf,
                "FAKE_BUILD_FAIL": os.path.join(self.dir, "fail")}

    def test_builds_then_streams_the_archive(self):
        repo = self.checkout()
        w = self.warden([{"phase": "accepted"}, {"phase": "load", "pct": 100}, {"phase": "switch"}])
        r = self.run_cli("rebuild", "--from", repo, env=self.fake_env())
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(w.requests, [b"load\nOCI-ARCHIVE-BYTES"])
        build, save = read(self.log).splitlines()
        self.assertTrue(build.startswith("build "))
        self.assertIn("SWARMBOX_ORIGIN_PATH=" + repo, build)
        self.assertTrue(build.endswith(os.path.join(repo, "box")))
        self.assertNotIn("--build-context", build, "a checkout from before web/ has the pages in the box")
        self.assertEqual(save, "save --format oci-archive localhost/swarmbox-box-build:latest")

    def test_the_pages_beside_the_box_are_a_context_of_the_build(self):
        repo = self.checkout()
        os.makedirs(os.path.join(repo, "web"))
        self.warden([{"phase": "accepted"}, {"phase": "done"}])
        self.assertEqual(self.run_cli("rebuild", "--from", repo, env=self.fake_env()).returncode, 0)
        self.assertIn("--build-context web=%s " % os.path.join(repo, "web"), read(self.log).splitlines()[0])

    def test_the_script_of_the_checkout_does_the_rebuild(self):
        repo = self.checkout()
        own = os.path.join(repo, "box", "container", "scripts", "swarmbox-box.py")
        os.makedirs(os.path.dirname(own))
        with open(own, "w") as f:
            f.write("import sys\nprint(sys.argv[1:])\nsys.exit(7)\n")
        r = self.run_cli("rebuild", "--no-cache", "--from", repo, env=self.fake_env(), real=True)
        self.assertEqual(r.returncode, 7, r.stderr)
        self.assertEqual(r.stdout.strip(), str(["rebuild", "--from", repo, "--no-cache"]))
        self.assertFalse(os.path.exists(self.log), "the script that runs builds nothing itself")

    def test_scratch_containerfile_drops_the_apt_line_and_writes_origin(self):
        repo = self.checkout()
        self.warden([{"phase": "accepted"}, {"phase": "done"}])
        self.run_cli("rebuild", "--from", repo, env=self.fake_env())
        lines = read(self.cf).splitlines()
        i_from = next(i for i, l in enumerate(lines) if l.startswith("FROM "))
        self.assertIn("99swarmbox-dev-sandbox", lines[i_from + 1])
        tail = lines[-3:]
        self.assertTrue(tail[1].startswith("RUN rm -f /etc/apt/apt.conf.d/99swarmbox-dev-sandbox"))
        self.assertIn("/usr/local/share/swarmbox/ORIGIN", tail[1])
        self.assertEqual(tail[2], "USER agent")

    def test_default_path_is_the_origin(self):
        repo = self.checkout()
        with open(self.origin, "w") as f:
            f.write("path=%s\ncommit=abc\n" % repo)
        self.warden([{"phase": "accepted"}, {"phase": "done"}])
        self.assertEqual(self.run_cli("rebuild", env=self.fake_env()).returncode, 0)

    def test_not_a_checkout(self):
        os.makedirs(os.path.join(self.dir, "plain"))
        self.warden([])
        self.assertEqual(self.run_cli("rebuild", "--from", os.path.join(self.dir, "plain"), env=self.fake_env()).returncode, 2)

    def test_default_path_is_the_checkout_around_the_current_folder(self):
        repo = self.checkout()
        self.warden([{"phase": "accepted"}, {"phase": "done"}])
        r = self.run_cli("rebuild", env=self.fake_env(), cwd=os.path.join(repo, "box", "container"))
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("building %s at" % repo, r.stderr)

    def test_default_path_is_home_swarmbox_last(self):
        repo = self.checkout()
        os.makedirs(os.path.join(self.dir, "home"), exist_ok=True)
        os.rename(repo, os.path.join(self.dir, "home", "swarmbox"))
        self.warden([{"phase": "accepted"}, {"phase": "done"}])
        r = self.run_cli("rebuild", env=self.fake_env())
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("building %s at" % os.path.join(self.dir, "home", "swarmbox"), r.stderr)

    def test_no_origin_no_path_is_usage(self):
        self.assertEqual(self.run_cli("rebuild", env=self.fake_env()).returncode, 2)

    def test_no_warden_before_building(self):
        repo = self.checkout()
        env = self.fake_env()
        self.assertEqual(self.run_cli("rebuild", "--from", repo, env=env).returncode, 3)
        self.assertFalse(os.path.exists(self.log), "nothing is built without a warden")

    def test_dev_off_before_building(self):
        repo = self.checkout()
        w = self.warden([])
        self.status({"warden": "on", "dev": False})
        r = self.run_cli("rebuild", "--from", repo, env=self.fake_env())
        self.assertEqual(r.returncode, 3, r.stderr)
        self.assertIn("swarmbox warden on --dev", r.stderr)
        self.assertFalse(os.path.exists(self.log), "nothing is built without the dev option")
        self.assertEqual(w.requests, [])

    def test_a_dev_off_refusal_of_the_load_exit_3(self):
        repo = self.checkout()
        self.warden([{"error": "dev-off", "message": "a dev option"}])
        r = self.run_cli("rebuild", "--from", repo, env=self.fake_env())
        self.assertEqual(r.returncode, 3, r.stderr)
        self.assertIn("swarmbox warden on --dev", r.stderr)

    def test_busy_warden_before_building(self):
        repo = self.checkout()
        self.warden([])
        self.status({"job": {"verb": "reset", "phase": "switch"}})
        env = self.fake_env()
        self.assertEqual(self.run_cli("rebuild", "--from", repo, env=env).returncode, 4)
        self.assertFalse(os.path.exists(self.log))

    def test_build_failure_sends_nothing(self):
        repo = self.checkout()
        w = self.warden([])
        env = self.fake_env()
        open(env["FAKE_BUILD_FAIL"], "w").close()
        self.assertEqual(self.run_cli("rebuild", "--from", repo, env=env).returncode, 1)
        self.assertEqual(w.requests, [])

    def test_refused_load_exit_4(self):
        repo = self.checkout()
        w = self.warden([{"error": "rate-limited", "message": "one job a minute"}])
        r = self.run_cli("rebuild", "--from", repo, env=self.fake_env())
        self.assertEqual(r.returncode, 4, r.stderr)
        self.assertTrue(w.requests[0].startswith(b"load\n"))


CHANGELOG = """# Changelog

<!-- fragments live in changelog.d/ -->

## [0.9.1] - 2026-12-20

- Fixed: the pill no longer
  wraps on a phone.
- Added: `swarmbox-box check` says when a newer release is out.

## [0.5.0] - 2026-12-12

- Changed: something else.
- A line without a kind.

## [0.4.8] - 2026-12-10

- Fixed: an older fix.
"""


class FakeRegistry:
    """GET /v2/<owner>/<name>/tags/list wants `Bearer tok` (a 401 names /token), in two pages; /token gives tok; the changelog of
    v<version> is CHANGELOG. `fail` makes every answer a 500. `hits` lists the paths asked, `pages_served` counts the pages of tags given."""

    def __init__(self, pages):
        reg = self
        self.pages = pages
        self.fail = False
        self.hits = []
        self.pages_served = 0

        class H(http.server.BaseHTTPRequestHandler):
            def log_message(self, *a):
                pass

            def send(self, code, body, ctype="application/json", headers=()):
                data = body.encode() if isinstance(body, str) else body
                self.send_response(code)
                self.send_header("Content-Type", ctype)
                self.send_header("Content-Length", str(len(data)))
                for k, v in headers:
                    self.send_header(k, v)
                self.end_headers()
                self.wfile.write(data)

            def do_GET(self):
                u = urllib.parse.urlparse(self.path)
                reg.hits.append(u.path)
                if reg.fail:
                    return self.send(500, "{}")
                if u.path == "/token":
                    q = urllib.parse.parse_qs(u.query)
                    ok = q.get("scope") == ["repository:%s:pull" % OWNER_REPO]
                    return self.send(200 if ok else 400, json.dumps({"token": "tok"}))
                if u.path == "/v2/%s/tags/list" % OWNER_REPO:
                    if self.headers.get("Authorization") != "Bearer tok":
                        realm = "http://127.0.0.1:%d/token" % reg.port
                        return self.send(401, "{}", headers=[("WWW-Authenticate", 'Bearer realm="%s",service="r",scope="repository:%s:pull"' % (realm, OWNER_REPO))])
                    reg.pages_served += 1
                    page = 1 if "last=" in u.query else 0
                    more = [("Link", '</v2/%s/tags/list?n=1000&last=x>; rel="next"' % OWNER_REPO)] if page == 0 else []
                    return self.send(200, json.dumps({"name": OWNER_REPO, "tags": reg.pages[page]}), headers=more)
                if u.path.startswith("/%s/v" % OWNER_REPO) and u.path.endswith("/box/CHANGELOG.md"):
                    return self.send(200, CHANGELOG, "text/plain")
                return self.send(404, "{}")

        self.srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
        self.port = self.srv.server_address[1]
        self.t = threading.Thread(target=self.srv.serve_forever, daemon=True)
        self.t.start()

    def close(self):
        self.srv.shutdown()
        self.srv.server_close()


NOW = 1800000000


class Check(Base):
    def setUp(self):
        super().setUp()
        self.reg = FakeRegistry([["0.4", "0.4.8", "latest", "0.5.0", "sha256-abc.sig"], ["0.9.1", "0.10.0-rc.1", "0.9"]])
        self.addCleanup(self.reg.close)
        self.version("0.4.8")

    def version(self, v):
        helper = os.path.join(self.dir, "helper")
        os.makedirs(helper, exist_ok=True)
        with open(os.path.join(helper, "VERSION"), "w") as f:
            f.write(v + "\n")
        shutil.copy(os.path.join(ROOT, "container", "host", "DEFAULTS"), os.path.join(helper, "DEFAULTS"))

    def check(self, *args, at=0):
        base = "http://127.0.0.1:%d" % self.reg.port
        env = {"SWARMBOX_BOX_REGISTRY": base, "SWARMBOX_BOX_NOTES": base, "SWARMBOX_BOX_NOW": str(NOW + at)}
        return self.run_cli("check", "--json", *args, env=env)

    def asks(self):
        return self.reg.pages_served

    def test_the_newest_release_and_what_changed_since_this_version(self):
        r = self.check()
        self.assertEqual(r.returncode, 0, r.stderr)
        got = json.loads(r.stdout)
        # the newest X.Y.Z of both pages (a prerelease, a moving tag and a signature are no release); the token a 401 named
        self.assertEqual((got["current"], got["latest"], got["newer"], got["error"]), ("0.4.8", "0.9.1", True, None))
        self.assertEqual(self.reg.hits.count("/token"), 1)
        self.assertEqual(got["notes_url"], "https://github.com/%s/releases/tag/v0.9.1" % OWNER_REPO)
        self.assertEqual([n["version"] for n in got["notes"]], ["0.9.1", "0.5.0"], "only the versions after the one the box runs")
        self.assertEqual(got["notes"][0]["date"], "2026-12-20")
        self.assertEqual(got["notes"][0]["items"], [
            {"kind": "fixed", "text": "the pill no longer wraps on a phone."},
            {"kind": "added", "text": "`swarmbox-box check` says when a newer release is out."},
        ])
        self.assertEqual(got["notes"][1]["items"][1], {"kind": "other", "text": "A line without a kind."})
        self.assertIn("/%s/v0.9.1/box/CHANGELOG.md" % OWNER_REPO, self.reg.hits)

    def test_a_check_is_reused_for_six_hours_and_force_asks_again(self):
        self.check()
        self.check(at=5 * 3600)
        self.assertEqual(self.asks(), 2, "one check: two pages")
        self.check(at=6 * 3600 + 1)
        self.assertEqual(self.asks(), 4)
        self.check("--force", at=6 * 3600 + 2)
        self.assertEqual(self.asks(), 6)
        self.check("--cached", at=99 * 3600)
        self.assertEqual(self.asks(), 6, "--cached never asks")

    def test_a_failed_check_keeps_the_last_good_one_and_is_tried_again_after_an_hour(self):
        self.check()
        self.reg.fail = True
        r = self.check("--force", at=10)
        self.assertEqual(r.returncode, 1)
        got = json.loads(r.stdout)
        self.assertEqual((got["latest"], got["newer"]), ("0.9.1", True))
        self.assertIn("cannot read " + OFFICIAL, got["error"])
        n = len(self.reg.hits)
        self.check(at=30 * 60)
        self.assertEqual(len(self.reg.hits), n, "not again within the hour")
        self.reg.fail = False
        self.assertEqual(json.loads(self.check(at=3600 + 11).stdout)["error"], None)

    def test_after_an_update_the_newest_release_is_no_longer_news(self):
        self.check()
        self.version("0.9.1")
        got = json.loads(self.check("--cached").stdout)
        self.assertEqual((got["current"], got["latest"], got["newer"], got["notes"], got["notes_url"]), ("0.9.1", "0.9.1", False, [], None))

    def test_the_release_that_did_not_come_up_here_is_named_as_failed(self):
        self.status({"warden": "on", "job": {"verb": "update", "phase": "rolled-back", "target": "0.9.1"}})
        self.assertEqual(json.loads(self.check().stdout)["failed"], "0.9.1")
        self.status({"warden": "on", "job": {"verb": "update", "phase": "done", "target": "0.9.1"}})
        self.assertIsNone(json.loads(self.check("--cached").stdout)["failed"], "only a rollback names it")

    def test_status_says_the_version_and_the_last_check_without_asking(self):
        self.check()
        n = self.asks()
        got = json.loads(self.run_cli("status", "--json", "--cached").stdout)
        self.assertEqual((got["version"], got["update"]["latest"], got["update"]["newer"]), ("0.4.8", "0.9.1", True))
        self.assertEqual(self.asks(), n)
        self.assertIn("0.9.1 is out", self.run_cli("status", "--cached").stdout)

    def test_no_check_yet_is_null_in_status(self):
        self.assertIsNone(json.loads(self.run_cli("status", "--json", "--cached").stdout)["update"])


class UpdateVerb(Base):
    def test_update_goes_to_the_warden_and_says_when_nothing_was_switched(self):
        w = self.warden([{"phase": "accepted"}, {"phase": "load", "message": "downloading"},
                         {"phase": "done", "message": "the box already runs the newest release (0.9.1)"}])
        r = self.run_cli("update")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(w.requests, [b"update\n"])
        self.assertIn("swarmbox-box: unchanged: the box already runs the newest release (0.9.1)", r.stderr)

    def test_a_done_update_after_a_switch_is_not_unchanged(self):
        self.warden([{"phase": "accepted"}, {"phase": "switch"}, {"phase": "done", "message": "update done"}])
        r = self.run_cli("update")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertNotIn("unchanged", r.stderr)

    def test_update_without_a_warden_prints_the_host_commands(self):
        r = self.run_cli("update")
        self.assertEqual(r.returncode, 3)
        self.assertIn("swarmbox update --latest && swarmbox reset", r.stderr)


if __name__ == "__main__":
    unittest.main()
