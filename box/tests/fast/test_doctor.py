"""`swarmbox doctor`: the box's report (container/scripts/swarmbox-doctor.py) and the host's part (cmd_doctor of swarmbox-host).

The box's checks call podman, swarmbox-addon, swarmbox-agents, swarmbox-stack and swarmbox-worktree: fakes on PATH stand for
them (shell scripts in a temporary folder that print canned answers). The host's part runs with FakePodman. HOME and XDG_* are
temporary folders; the previews' ports are random ports of 127.0.0.1. Nothing here reaches a live box.
Run: python3 tests/fast/test_doctor.py
"""
import importlib.util
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import unittest
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT, FakePodman, reserve_port  # noqa: E402
from run_program import run_program  # noqa: E402

DOCTOR = os.path.join(ROOT, "container", "scripts", "swarmbox-doctor.py")
HOST = os.path.join(ROOT, "container", "host", "swarmbox-host")

_spec = importlib.util.spec_from_file_location("swarmbox_doctor", DOCTOR)
doctor = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(doctor)

GB = 1 << 30
HEALTHY = {
    "podman": 'case "$1" in --version) echo "podman version 5.4.2" ;; info) echo "crun overlay" ;; esac',
    "swarmbox-addon": 'printf "NAME STATE DETAIL\\nclaude           ok\\ncodex            missing\\n"',
    "swarmbox-agents": 'case "$1" in list) echo \'[{"id": "claude", "installed": true}, {"id": "codex", "installed": false}]\' ;; '
                       'default) echo claude ;; esac',
    "swarmbox-stack": 'echo \'{"ok": true, "state": "ready", "checks": [{"check": "disk", "status": "ok"}]}\'',
    "swarmbox-worktree": 'echo \'{"worktrees": ["/w/a"], "orphans": []}\'',
    "swarmbox-usage": 'echo \'{"agents": [{"agent": "claude", "label": "Claude Code", "records": 9, "ok": true}]}\'',
}


def dead_port(case):
    """A port nothing answers on for the whole test: held bound and never listened on (reserve_port), so no other test can take it."""
    port, hold = reserve_port()
    case.addCleanup(hold.close)
    return port


class Graders(unittest.TestCase):
    def test_disk_and_memory_thresholds(self):
        self.assertEqual([doctor.grade_disk(n * GB) for n in (1, 5, 50)], ["fail", "warn", "pass"])
        self.assertEqual([doctor.grade_memory(n) for n in (100 << 20, 512 << 20, 4 * GB)], ["fail", "warn", "pass"])

    def test_parsers(self):
        self.assertEqual(doctor.parse_podman_version("podman version 4.10.1"), (4, 10))
        self.assertIsNone(doctor.parse_podman_version("nope"))
        self.assertEqual(doctor.parse_meminfo("MemTotal:  2048 kB\nMemAvailable: 1024 kB\n"), {"MemTotal": 2 << 20, "MemAvailable": 1 << 20})
        table = doctor.parse_addon_table("NAME STATE DETAIL\nclaude  needs reinstall  arch differs\nvoice  ok\n")
        self.assertEqual(table, {"claude": ("needs reinstall", "arch differs"), "voice": ("ok", "")})

    def test_a_crashing_check_is_a_warning_not_a_crash(self):
        def check_boom():
            raise RuntimeError("kaput")
        (r,) = doctor.run_checks((check_boom,))
        self.assertEqual((r["check"], r["status"]), ("boom", "warn"))
        self.assertIn("kaput", r["detail"])

    def test_render_shows_fixes_and_counts(self):
        out = doctor.render([doctor.check("disk", "pass", "lots"), doctor.check("memory", "fail", "none", "buy more")])
        self.assertIn("PASS  disk", out)
        self.assertIn("fix: buy more", out)
        self.assertTrue(out.endswith("1 pass, 0 warn, 1 fail\n"))


class BoxReport(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-doctor.")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.bin = os.path.join(self.tmp, "bin")
        os.makedirs(self.bin)
        self.state = os.path.join(self.tmp, "state", "swarmbox")
        os.makedirs(self.state)
        self.meminfo = os.path.join(self.tmp, "meminfo")
        with open(self.meminfo, "w") as f:
            f.write("MemTotal: 8388608 kB\nMemAvailable: 4194304 kB\n")
        self.fakes(HEALTHY)
        self.web = socket.socket()      # what the gateway check looks for: not the port of the box that runs the suite
        self.addCleanup(self.web.close)
        self.web.bind(("127.0.0.1", 0))
        self.web.listen(8)

    def fakes(self, scripts):
        for name, body in scripts.items():
            p = os.path.join(self.bin, name)
            with open(p, "w") as f:
                f.write("#!/bin/sh\n%s\n" % body)
            os.chmod(p, 0o755)

    def run_doctor(self, *args):
        env = {"PATH": self.bin + os.pathsep + "/usr/bin:/bin", "HOME": self.tmp, "XDG_STATE_HOME": os.path.dirname(self.state),
               "SWARMBOX_TEST_MEMINFO": self.meminfo, "SWARMBOX_TEST_DISK_PATH": "/", "SWARMBOX_WEB": "0",      # /tmp may be a small file system in memory
               "SWARMBOX_WEB_PORT": str(self.web.getsockname()[1])}
        p = run_program(DOCTOR, "--json", *args, env=env)
        return p.returncode, {c["check"]: c for c in json.loads(p.stdout)["checks"]} if p.stdout.startswith("{") else p.stderr

    def statuses(self, checks):
        return {k: v["status"] for k, v in checks.items()}

    def test_a_healthy_box_passes_everything(self):
        rc, checks = self.run_doctor()
        self.assertEqual(rc, 0)
        st = self.statuses(checks)
        st.pop("disk")   # the free space of the machine running the suite
        self.assertEqual(set(st.values()), {"pass"}, checks)
        self.assertIn("claude", checks["agents"]["detail"])

    def test_problems_give_warnings_with_fixes(self):
        listener = socket.socket()
        listener.bind(("127.0.0.1", 0))
        listener.listen(1)
        self.addCleanup(listener.close)
        up, down = listener.getsockname()[1], dead_port(self)
        os.makedirs(os.path.join(self.state, "core"), exist_ok=True)
        with open(os.path.join(self.state, "core", "previews.json"), "w") as f:
            json.dump({"domains": [], "ports": {str(up): {}, str(down): {"name": "gone"}}}, f)
        with open(os.path.join(self.state, "health"), "w") as f:
            f.write("updating an addon failed\n")
        self.fakes({"swarmbox-addon": 'printf "NAME STATE DETAIL\\nclaude           needs reinstall  arch\\n"',
                    "swarmbox-worktree": 'echo \'{"worktrees": [], "orphans": ["/w/old"]}\'',
                    "swarmbox-agents": 'case "$1" in list) echo \'[{"id": "codex", "installed": true}]\' ;; default) echo claude ;; esac',
                    "swarmbox-usage": 'echo \'{"agents": [{"agent": "agy", "label": "Antigravity", "ok": false, "recent_sources": 2}]}\'; exit 1'})
        rc, checks = self.run_doctor()
        self.assertEqual(rc, 0, "warnings alone do not fail")
        for name, fix in (("previews", "swarmbox preview stop %d" % down), ("box health", "serve.log"),
                          ("addons", "swarmbox addon repair"), ("worktrees", "remove-orphan /w/old"), ("agents", "addon install claude"), ("usage", "update the box")):
            self.assertEqual(checks[name]["status"], "warn", name)
            self.assertIn(fix, checks[name]["fix"], name)
        self.assertNotIn(str(up), checks["previews"]["detail"])
        self.assertIn("1 of 2 shared ports has nothing listening", checks["previews"]["detail"])
        self.assertIn("1 stale folder git no longer knows", checks["worktrees"]["detail"])
        self.assertIn("2 transcripts changed", checks["usage"]["detail"])

    def test_broken_nested_podman_and_low_memory_fail(self):
        self.fakes({"podman": 'case "$1" in --version) echo "podman version 5.4.2" ;; info) echo "cannot open /dev/net/tun" >&2; exit 125 ;; esac'})
        with open(self.meminfo, "w") as f:
            f.write("MemTotal: 8388608 kB\nMemAvailable: 102400 kB\n")
        rc, checks = self.run_doctor()
        self.assertEqual(rc, 1)
        self.assertEqual((checks["nested podman"]["status"], checks["memory"]["status"]), ("fail", "fail"))
        self.assertIn("/dev/net/tun", checks["nested podman"]["detail"])

    def test_missing_commands_are_reported_not_crashed_on(self):
        for name in HEALTHY:
            os.unlink(os.path.join(self.bin, name))
        self.fakes({"podman": "exit 127"})   # never the podman of the machine that runs the suite
        with open(self.meminfo, "w") as f:
            f.write("MemTotal: 8388608 kB\n")
        rc, checks = self.run_doctor()
        self.assertEqual(rc, 1)   # no podman in the box is a failure
        self.assertEqual(checks["nested podman"]["status"], "fail")
        for name in ("addons", "agents", "stacks", "worktrees", "memory"):
            self.assertEqual(checks[name]["status"], "warn", name)
        self.assertEqual([k for k, c in checks.items() if c["status"] != "pass" and not c["fix"]], [], "each problem has a fix")

    def test_usage_error_and_help(self):
        p = run_program(DOCTOR, "--bogus")
        self.assertEqual(p.returncode, 2)
        p = subprocess.run([DOCTOR, "--help"], capture_output=True, text=True, timeout=30)
        self.assertEqual((p.returncode, p.stdout.split("\n")[2]), (0, "usage: swarmbox-doctor [--json] [--no-color]"))


class RestartMarkers(unittest.TestCase):
    """The gateway and bus checks read the markers the supervisor (supervise_one in entrypoint.sh) leaves in their logs."""

    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-doctor.")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.state = os.path.join(self.tmp, "swarmbox")
        os.makedirs(self.state)
        listener = socket.socket()
        listener.bind(("127.0.0.1", 0))
        listener.listen(1)
        self.addCleanup(listener.close)
        env = mock.patch.dict(os.environ, {"XDG_STATE_HOME": self.tmp, "SWARMBOX_WEB": "1", "SWARMBOX_WEB_PORT": str(listener.getsockname()[1])})
        env.start()
        self.addCleanup(env.stop)

    def log(self, file, *minutes_ago, name="gateway"):
        """A log with the service's own lines and one marker per age (minutes); the newest names the last error."""
        lines = []
        for i, ago in enumerate(sorted(minutes_ago, reverse=True)):
            stamp = time.strftime("%Y-%m-%dT%H:%M:%S", time.localtime(time.time() - ago * 60))
            lines += ["%s gateway[%d]: uncaught TypeError: boom %d (at /w/main.mjs:9:3)" % (stamp, 10 + i, i), "    at x (/w/main.mjs:9:3)",
                      "%s supervisor[7]: %s exited (code 1, signal -) after 3 s; restart %d in the last hour; last error: "
                      "%s gateway[%d]: uncaught TypeError: boom %d (at /w/main.mjs:9:3)" % (stamp, name, i + 1, stamp, 10 + i, i)]
        with open(os.path.join(self.state, file), "w") as f:
            f.write("\n".join(lines) + "\n")

    def test_three_restarts_in_the_last_hour_warn_with_the_last_error_and_the_log(self):
        self.assertEqual(doctor.check_gateway()["status"], "pass")
        self.log("gateway.log", 90, 50, 20, 1)
        r = doctor.check_gateway()
        self.assertEqual(r["status"], "warn")
        self.assertRegex(r["detail"], r"^listening on port \d+, but restarted 3 times in the last hour; last error: .* boom 3 ")
        self.assertIn(os.path.join(self.state, "gateway.log"), r["fix"])
        self.assertEqual(doctor.of_block("core")()["status"], "pass", "no core.log: nothing to say")

    def test_a_stable_service_passes(self):
        self.log("gateway.log", 90, 70, 5, 1)    # two in the last hour
        self.log("core.log", 3, 2, 1)                 # markers of another service do not count for the core
        self.assertEqual((doctor.check_gateway()["status"], doctor.of_block("core")()["status"]), ("pass", "pass"))


class HostReport(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-doctor-host.")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.tun = os.path.join(self.tmp, "tun")
        open(self.tun, "w").close()

    def run_host(self, conf, *args):
        with FakePodman(conf) as fp:
            env = fp.env(HOME=self.tmp, XDG_CONFIG_HOME=os.path.join(self.tmp, "c"), XDG_STATE_HOME=os.path.join(self.tmp, "s"),
                         SWARMBOX_NAME="swarmbox-test-doctor", SWARMBOX_TEST_OS="Linux", SWARMBOX_TEST_TUN=self.tun)
            env.pop("NO_COLOR", None)
            p = subprocess.run(["sh", HOST, "doctor", *args], env=env, capture_output=True, text=True, timeout=60, stdin=subprocess.DEVNULL)
            return p, fp.calls()

    def conf(self, version="5.4.2", state="running", exec_=None):
        return {"version": {"stdout": version + "\n"},
                "container": {"stdout": state + "\n"} if state else {"exit": 125, "stderr": "no such container"},
                "exec": exec_ or {"stdout": "SwarmBox doctor: box\n  PASS  disk  plenty\n1 pass, 0 warn, 0 fail\n"}}

    def test_running_box_shows_host_then_box(self):
        p, calls = self.run_host(self.conf())
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertIn("PASS  podman         Podman 5.4.2", p.stdout)
        self.assertIn("PASS  /dev/net/tun", p.stdout)
        self.assertLess(p.stdout.index("3 pass, 0 warn, 0 fail"), p.stdout.index("SwarmBox doctor: box"))
        execs = [c for c in calls if c[0] == "exec"]
        self.assertEqual(execs[0][-2:], ["swarmbox", "doctor"])
        self.assertIn("swarmbox-test-doctor", execs[0])

    def test_a_failing_box_check_fails_the_command(self):
        p, _ = self.run_host(self.conf(exec_={"exit": 1, "stdout": "  FAIL  memory  none\n"}))
        self.assertEqual(p.returncode, 1)
        self.assertIn("FAIL  memory", p.stdout)

    def test_no_box_is_a_warning_and_nothing_is_started(self):
        p, calls = self.run_host(self.conf(state=None))
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertIn("WARN  box", p.stdout)
        self.assertIn("run `swarmbox` to create", p.stdout)
        self.assertEqual([c[0] for c in calls if c[0] not in ("version", "container")], [])

    def test_old_podman_and_missing_tun_fail(self):
        os.unlink(self.tun)
        p, _ = self.run_host(self.conf(version="4.2.0", state="exited"))
        self.assertEqual(p.returncode, 1)
        self.assertIn("FAIL  podman         Podman 4.2.0, 4.3 or newer is required", p.stdout)
        self.assertIn("sudo modprobe tun", p.stdout)
        self.assertIn("is exited", p.stdout)

    def test_an_older_image_without_doctor_is_a_warning(self):
        p, _ = self.run_host(self.conf(exec_={"exit": 127, "stderr": "doctor: not found"}))
        self.assertEqual(p.returncode, 0, p.stdout)
        self.assertIn("WARN  box doctor", p.stdout)
        self.assertIn("swarmbox update", p.stdout)


if __name__ == "__main__":
    unittest.main()
