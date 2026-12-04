"""swarmbox-box (container/scripts/swarmbox-box.py) against a fake warden: a thread serving a unix socket in a mktemp folder, given to
the command as SWARMBOX_HOST_DIR, answering with the JSON lines a test chooses. The rebuild runs a fake podman (SWARMBOX_BOX_PODMAN)
that logs its arguments and prints an "archive" for save. No host, no real Podman, no network.

Run: python3 tests/fast/test_box_cli.py
"""
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
CLI = os.path.join(ROOT, "container", "scripts", "swarmbox-box.py")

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

    def run_cli(self, *args, env=None, cwd=None):
        home = os.path.join(self.dir, "home")   # no ~/swarmbox unless a test makes one
        os.makedirs(home, exist_ok=True)
        e = dict(os.environ, SWARMBOX_HOST_DIR=self.dir, SWARMBOX_ORIGIN_FILE=self.origin, HOME=home)
        e.update(env or {})
        return subprocess.run([sys.executable, CLI, *args], capture_output=True, text=True, env=e, timeout=60, cwd=cwd or home)


class Verbs(Base):
    def test_restart_done(self):
        w = self.warden([{"phase": "accepted"}, {"phase": "done", "message": "restarted"}])
        r = self.run_cli("restart")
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


class Rebuild(Base):
    def checkout(self):
        repo = os.path.join(self.dir, "ck")
        os.makedirs(os.path.join(repo, "box", "container", "host"))
        with open(os.path.join(repo, "box", "Dockerfile"), "w") as f:
            f.write("ARG NODE_VERSION=24\nFROM node:${NODE_VERSION}-slim\nRUN apt-get update\nUSER agent\nCMD [\"serve\"]\n")
        with open(os.path.join(repo, "box", "container", "host", "VERSION"), "w") as f:
            f.write("2.3.1\n")
        g = ["git", "-C", repo, "-c", "user.email=x@x", "-c", "user.name=x"]
        subprocess.run(["git", "init", "-q", repo], check=True)
        subprocess.run(["git", "-C", repo, "add", "."], check=True)
        subprocess.run(g + ["commit", "-q", "-m", "a"], check=True)
        return repo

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
        self.assertEqual(save, "save --format oci-archive localhost/swarmbox-box-build:latest")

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


if __name__ == "__main__":
    unittest.main()
