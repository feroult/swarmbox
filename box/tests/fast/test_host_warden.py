"""`swarmbox restart` and `swarmbox warden on|off|status|serve` (docs/warden-design.md).

The helper runs as the installed program would: alone in a bin folder (no VERSION next to it), its support files in
SWARMBOX_TEST_SUPPORT_DIR, against the shared FakePodman and a fake `systemctl` that records its calls. `warden serve` is what the
socket unit runs for one connection (Accept=yes), so a test gives it the request on standard input and reads the reply on
standard output: no socket and no systemd are needed. HOME, the workspace and the state are mktemp folders.
Run: python3 tests/fast/test_host_warden.py
"""
import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import DEFAULT_IMAGE_REPO, FakePodman, make_archive  # noqa: E402
from host_support import DEFAULTS_SRC, HELPER_SRC, IMAGE, NAME, NOSUCH, VERSION, VERSION_SRC, line  # noqa: E402

NEW_ID = "sha256:" + "b" * 64
OLD_ID = "sha256:" + "a" * 64
PROBE_CID = "c" * 64
BOX_TAG = "localhost/swarmbox:box-" + NAME

FAKE_SYSTEMCTL = r'''#!/bin/sh
printf '%s\n' "$*" >> "$FAKE_SYSTEMCTL_LOG"
case "$*" in
    "--user show-environment") [ -z "${FAKE_SYSTEMCTL_DOWN:-}" ] || exit 1 ;;
    "--user is-active "*) [ -n "${FAKE_SYSTEMCTL_ACTIVE:-}" ] || exit 3 ;;
esac
exit 0
'''

# The gateway of the box as the host sees it: each call takes the next line of FAKE_CURL_SEQ (ok or down); ok when none is left.
FAKE_CURL = r'''#!/bin/sh
printf '%s\n' "$*" >> "$FAKE_CURL_LOG"
a=ok
if [ -s "${FAKE_CURL_SEQ:-/nonexistent}" ]; then
    a=$(head -n 1 "$FAKE_CURL_SEQ")
    sed -i 1d "$FAKE_CURL_SEQ"
fi
[ "$a" = ok ] || exit 7
printf '{"api":"gateway-v1","blocks":{"box":true,"bots":true}}\n'
'''


class Base(unittest.TestCase):
    DEV = False   # the dev verbs (load) are on, as `warden on --dev` leaves them

    def setUp(self):
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="swarmbox-test-warden."))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.home = os.path.join(self.tmp, "home")
        self.ws = os.path.join(self.tmp, "ws")
        self.bin = os.path.join(self.home, ".local", "bin")
        self.support = os.path.join(self.tmp, "support")
        self.fakebin = os.path.join(self.tmp, "fakebin")
        for d in (self.home, self.ws, self.bin, self.support, self.fakebin):
            os.makedirs(d, exist_ok=True)
        self.helper = os.path.join(self.bin, "swarmbox")
        shutil.copy(HELPER_SRC, self.helper)
        os.chmod(self.helper, 0o755)
        shutil.copy(VERSION_SRC, os.path.join(self.support, "VERSION"))
        shutil.copy(DEFAULTS_SRC, os.path.join(self.support, "DEFAULTS"))
        open(os.path.join(self.support, "addon-ports"), "w").close()
        for n, c in (("localtime", ""), ("tun", ""), ("proc-version", "Linux version 6.1.0 (debian)\n")):
            with open(os.path.join(self.tmp, n), "w") as f:
                f.write(c)
        sc = os.path.join(self.fakebin, "systemctl")
        with open(sc, "w") as f:
            f.write(FAKE_SYSTEMCTL)
        os.chmod(sc, 0o755)
        with open(os.path.join(self.fakebin, "curl"), "w") as f:
            f.write(FAKE_CURL)
        os.chmod(os.path.join(self.fakebin, "curl"), 0o755)
        self.curl_log = os.path.join(self.tmp, "curl.log")
        self.curl_seq = os.path.join(self.tmp, "curl.seq")
        open(self.curl_log, "w").close()
        self.sc_log = os.path.join(self.tmp, "systemctl.log")
        open(self.sc_log, "w").close()
        self.state = os.path.join(self.home, ".local", "state", "swarmbox")
        self.wdir = os.path.join(self.state, "warden", NAME)
        self.units = os.path.join(self.home, ".config", "systemd", "user")
        self.cfg = os.path.join(self.home, ".config", "swarmbox", "config")
        self.dev_file = os.path.join(self.state, "warden-%s.dev" % NAME)
        self.fp = None
        if self.DEV:
            os.makedirs(self.state, exist_ok=True)
            open(self.dev_file, "w").close()

    # ------------------------------------------------------------------ the fake Podman

    def podman(self, state="running", image=IMAGE, mounts="/home/agent\n/run/swarmbox-host\n", env_lines="", **over):
        lookup = {"stdout": self.box_line(state=state, image=image)}
        conf = {
            "container": {"rules": [
                {"match": ["inspect", ".Mounts"], "stdout": mounts},
                {"match": ["inspect", ".Config.Env"], "stdout": env_lines},
                {"match": ["inspect", "swarmbox.fingerprint"], **lookup},
                {"match": ["inspect", "State.Status"], "stdout": state + "\n"},
            ]},
            "image": {"rules": [{"match": ["exists"]}, {"match": ["inspect", BOX_TAG], "stdout": OLD_ID + "\n"},
                                {"match": ["inspect"], "stdout": "sha256:aaa\n"}]},
            "version": {"stdout": "4.3.1\n"},
            "exec": {"stdout": "ok\n"},
            "images": {"stdout": NEW_ID + "\n"},
            "create": {"stdout": PROBE_CID + "\n"},
        }
        conf.update(over)
        if self.fp is None:
            self.fp = FakePodman(conf)
            self.fp.__enter__()
            self.addCleanup(self.fp.__exit__)
        else:
            self.fp.configure(conf)
        return self.fp

    def box_line(self, state="running", image=IMAGE):
        # labels that match the configuration, so pending.reset is false unless a test changes the config
        flags = self.flags(image)
        labels = dict(flags[i + 1].split("=", 1) for i, a in enumerate(flags) if a == "--label")
        return line(state=state, ports=labels["swarmbox.ports"], env_hash=labels["swarmbox.env-hash"],
                    fp=labels["swarmbox.fingerprint"], ws=labels["swarmbox.workspace"], image=labels["swarmbox.image"])

    def flags(self, image=IMAGE):
        e = self.env()
        if image != IMAGE:
            e["SWARMBOX_IMAGE"] = image
        p = subprocess.run([self.helper, "create-flags"], env=e, capture_output=True, text=True, input="", cwd=self.tmp)
        self.assertEqual(p.returncode, 0, p.stderr)
        return p.stdout.split("\n")[:-1]

    def calls(self):
        return self.fp.calls()

    def subs(self, name):
        return [c for c in self.calls() if c and c[0] == name]

    def sc_calls(self):
        with open(self.sc_log) as f:
            return [ln.rstrip("\n") for ln in f if ln.strip()]

    # ------------------------------------------------------------------ running the helper

    def env(self, **extra):
        e = self.fp.env() if self.fp else dict(os.environ)
        for k in list(e):
            if k.startswith(("SWARMBOX_", "XDG_")):
                del e[k]
        e.update({
            "HOME": self.home, "PATH": self.fakebin + os.pathsep + e["PATH"],
            "SWARMBOX_WORKSPACE": self.ws, "SWARMBOX_INIT": "0", "SWARMBOX_TEST_SUPPORT_DIR": self.support,
            "SWARMBOX_LOCALTIME_FILE": os.path.join(self.tmp, "localtime"),
            "SWARMBOX_TEST_PROC_VERSION": os.path.join(self.tmp, "proc-version"),
            "SWARMBOX_TEST_OS": "Linux", "SWARMBOX_TEST_TUN": os.path.join(self.tmp, "tun"),
            "SWARMBOX_TEST_GPU_ROOT": os.path.join(self.tmp, "gpu-root"),
            "SWARMBOX_TEST_KVM_ROOT": os.path.join(self.tmp, "kvm-root"),
            "SWARMBOX_TEST_NAP": "0.01", "SWARMBOX_TEST_READY_TRIES": "5",
            "SWARMBOX_TEST_WARDEN_RATE": "0", "SWARMBOX_TEST_WARDEN_READ_SECONDS": "2",
            "FAKE_SYSTEMCTL_LOG": self.sc_log,
            "FAKE_CURL_LOG": self.curl_log, "FAKE_CURL_SEQ": self.curl_seq,
            "SWARMBOX_TEST_WARDEN_WEB_TRIES": "3", "SWARMBOX_TEST_WARDEN_SOAK": "0",
        })
        e.update(extra)
        return e

    def run_h(self, *args, stdin="", env=None):
        return subprocess.run([self.helper, *args], env=env or self.env(), capture_output=True, input=stdin,
                              cwd=self.tmp, timeout=60, **({"text": True} if isinstance(stdin, str) else {}))

    def serve(self, request, **env):
        r = self.run_h("warden", "serve", NAME, stdin=request, env=self.env(**env))
        out = r.stdout if isinstance(r.stdout, str) else r.stdout.decode()
        replies = [json.loads(ln) for ln in out.splitlines() if ln.strip()]
        return r, replies

    def status(self):
        with open(os.path.join(self.wdir, "status.json")) as f:
            return json.load(f)

    def keep_a_previous(self, image):
        """The info file as a past switch left it: the image the box ran before."""
        os.makedirs(self.state, exist_ok=True)
        with open(os.path.join(self.state, "warden-%s.info" % NAME), "w") as f:
            f.write("verb=update\nphase=done\nprevious=%s\n" % image)

    def set_config(self, text):
        os.makedirs(os.path.dirname(self.cfg), exist_ok=True)
        with open(self.cfg, "w") as f:
            f.write(text)
        os.chmod(self.cfg, 0o600)

    def config_image(self):
        if not os.path.exists(self.cfg):
            return None
        with open(self.cfg) as f:
            for ln in f:
                if ln.startswith("IMAGE="):
                    return ln.rstrip("\n").split("=", 1)[1]
        return None


# ============================================================================ the box's mount and label

class CreationTest(Base):
    def test_the_box_gets_the_warden_folder_read_only_and_an_origin_label(self):
        self.podman()
        flags = self.flags()
        self.assertIn(self.wdir + ":/run/swarmbox-host:ro", flags)
        self.assertIn("swarmbox.origin=release", flags)

    def test_a_box_built_image_is_labelled_box_build(self):
        self.podman()
        self.assertIn("swarmbox.origin=box-build", self.flags(BOX_TAG))

    def test_macos_gets_no_warden_mount(self):
        self.podman()
        p = subprocess.run([self.helper, "create-flags"], env=self.env(SWARMBOX_TEST_OS="Darwin"), capture_output=True,
                           text=True, input="", cwd=self.tmp)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertNotIn("/run/swarmbox-host", p.stdout)

    def test_up_creates_the_warden_folder_before_the_box_starts(self):
        self.podman(state="exited")
        r = self.run_h("up")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue(os.path.isdir(self.wdir))
        self.assertEqual(stat.S_IMODE(os.stat(self.wdir).st_mode) & 0o077, 0)


# ============================================================================ restart

class RestartTest(Base):
    def test_a_running_box_is_stopped_then_started_and_waited_for(self):
        self.podman()
        r = self.run_h("restart")
        self.assertEqual(r.returncode, 0, r.stderr)
        verbs = [c[0] for c in self.calls() if c and c[0] in ("stop", "start", "rm", "run")]
        self.assertEqual(verbs, ["stop", "start"])
        self.assertTrue(self.subs("exec"), "the readiness marker was polled")

    def test_a_stopped_box_is_only_started(self):
        self.podman(state="exited")
        r = self.run_h("restart")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.subs("stop"), [])
        self.assertEqual(len(self.subs("start")), 1)

    def test_no_box_is_exit_5(self):
        self.podman()
        self.fp.configure(dict(self.fp.subcommands, container={"rules": [{"match": ["inspect"], **NOSUCH}]}))
        r = self.run_h("restart")
        self.assertEqual(r.returncode, 5, r.stderr)
        self.assertIn("no box named", r.stderr)


# ============================================================================ warden on, off, status

class OnOffTest(Base):
    def test_on_writes_both_units_and_enables_the_socket(self):
        self.podman()
        r = self.run_h("warden", "on")
        self.assertEqual(r.returncode, 0, r.stderr)
        with open(os.path.join(self.units, "swarmbox-warden-%s.socket" % NAME)) as f:
            sock = f.read()
        with open(os.path.join(self.units, "swarmbox-warden-%s@.service" % NAME)) as f:
            svc = f.read()
        self.assertIn("ListenStream=%s/warden.sock\n" % self.wdir, sock)
        self.assertIn("Accept=yes\n", sock)
        self.assertIn("SocketMode=0600\n", sock)
        self.assertIn("ExecStart=%s warden serve %s\n" % (self.helper, NAME), svc)
        self.assertIn("StandardInput=socket\n", svc)
        self.assertIn("KillMode=process\n", svc, "the box a job starts must outlive the request's unit")
        self.assertIn("SWARMBOX_NAME=%s " % NAME, svc)
        self.assertIn("--user enable --now swarmbox-warden-%s.socket" % NAME, self.sc_calls())
        self.assertEqual(self.status()["warden"], "on")

    def test_on_twice_reloads_systemd_only_the_first_time(self):
        self.podman()
        self.assertEqual(self.run_h("warden", "on").returncode, 0)
        self.assertEqual(self.run_h("warden", "on").returncode, 0)
        self.assertEqual(self.sc_calls().count("--user daemon-reload"), 1)

    def test_on_says_when_the_box_predates_the_mount(self):
        self.podman(mounts="/home/agent\n")
        r = self.run_h("warden", "on")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("run `swarmbox reset` once", r.stderr)

    def test_off_disables_and_removes_the_units(self):
        self.podman()
        self.run_h("warden", "on")
        r = self.run_h("warden", "off")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(os.listdir(self.units), [])
        self.assertIn("--user disable --now swarmbox-warden-%s.socket" % NAME, self.sc_calls())
        self.assertEqual(self.status()["warden"], "off")

    def test_status_reads_the_socket_unit(self):
        self.podman()
        self.assertEqual(self.run_h("warden", "status").stdout, "off\n")
        self.run_h("warden", "on")
        r = self.run_h("warden", "status", env=self.env(FAKE_SYSTEMCTL_ACTIVE="1"))
        self.assertEqual(r.stdout, "on\n")
        self.run_h("warden", "on", "--dev")
        r = self.run_h("warden", "status", env=self.env(FAKE_SYSTEMCTL_ACTIVE="1"))
        self.assertEqual(r.stdout, "on (dev)\n")

    def test_on_leaves_dev_off_by_default(self):
        self.podman()
        r = self.run_h("warden", "on")
        self.assertIn("dev: off", r.stdout)
        self.assertFalse(os.path.exists(self.dev_file))
        self.assertIs(self.status()["dev"], False)

    def test_dev_is_kept_by_a_plain_on_and_taken_back_by_no_dev(self):
        self.podman()
        self.run_h("warden", "on", "--dev")
        self.assertIs(self.status()["dev"], True)
        self.run_h("warden", "on")
        self.assertTrue(os.path.exists(self.dev_file))
        self.run_h("warden", "on", "--no-dev")
        self.assertFalse(os.path.exists(self.dev_file))
        self.assertIs(self.status()["dev"], False)

    def test_off_turns_dev_off_too(self):
        self.podman()
        self.run_h("warden", "on", "--dev")
        self.run_h("warden", "off")
        self.assertFalse(os.path.exists(self.dev_file))

    def test_on_refuses_an_unknown_option(self):
        self.podman()
        r = self.run_h("warden", "on", "--devv")
        self.assertEqual(r.returncode, 2, r.stderr)
        self.assertEqual(self.sc_calls(), [])


class SupportTest(Base):
    def assert_unsupported(self, words, **env):
        r = self.run_h("warden", "on", env=self.env(**env))
        self.assertEqual(r.returncode, 3, r.stderr)
        self.assertIn(words, r.stderr)
        self.assertFalse(os.path.exists(self.units), "no unit is written")
        return r

    def test_without_systemd_user_services_it_is_unsupported_and_says_how_on_wsl(self):
        self.podman()
        with open(os.path.join(self.tmp, "proc-version"), "w") as f:
            f.write("Linux version 5.15.153.1-microsoft-standard-WSL2 (x)\n")
        self.assert_unsupported("systemd=true", FAKE_SYSTEMCTL_DOWN="1")
        self.assertEqual(self.status()["warden"], "unsupported")

    def test_a_script_next_to_a_version_file_is_refused(self):
        self.podman()
        for n in ("VERSION", "DEFAULTS", "addon-ports"):   # a checkout: the support files next to the script
            shutil.copy(os.path.join(self.support, n), os.path.join(self.bin, n))
        self.assert_unsupported("VERSION file")

    def test_a_workspace_that_holds_the_host_config_is_refused(self):
        self.podman()
        self.assert_unsupported("holds the host's own files", SWARMBOX_WORKSPACE=self.home)

    def test_macos_is_not_supported_yet(self):
        self.podman()
        self.assert_unsupported("macOS", SWARMBOX_TEST_OS="Darwin")


# ============================================================================ warden serve: the request

class RequestTest(Base):
    def setUp(self):
        super().setUp()
        self.podman()

    def test_an_unknown_or_long_or_empty_request_is_refused_and_runs_nothing(self):
        for req in ("rm -rf /\n", "restartrestartrestart\n", "\n", ""):
            with self.subTest(req=req):
                r, rep = self.serve(req)
                self.assertEqual(r.returncode, 0, r.stderr)
                self.assertEqual([x.get("error") for x in rep], ["unknown-verb"])
        self.assertEqual([c for c in self.calls() if c and c[0] in ("stop", "start", "rm", "run")], [])

    def test_the_refusal_log_never_repeats_what_was_sent(self):
        r, _ = self.serve("$(touch /tmp/x)\n")
        self.assertNotIn("touch", r.stderr)

    def test_status_writes_the_status_file_and_runs_no_job(self):
        r, rep = self.serve("status\n")
        self.assertEqual(rep[-1]["phase"], "done", r.stderr)
        st = self.status()
        self.assertEqual((st["warden"], st["box"], st["image"]["origin"], st["pending"]["reset"]), ("on", NAME, "release", False))
        self.assertEqual(self.subs("stop") + self.subs("start"), [])

    def test_pending_reset_follows_the_fingerprint(self):
        self.set_config("PORTS=3000\n")
        self.serve("status\n")
        self.assertTrue(self.status()["pending"]["reset"])

    def test_a_live_job_makes_the_next_request_busy(self):
        os.makedirs(self.state, exist_ok=True)
        os.mkdir(os.path.join(self.state, "warden-%s.job" % NAME))
        with open(os.path.join(self.state, "warden-%s.job" % NAME, "pid"), "w") as f:
            f.write("%d\n" % os.getpid())
        _, rep = self.serve("restart\n")
        self.assertEqual(rep[0]["error"], "busy")

    def test_a_dead_jobs_lock_is_taken_over(self):
        os.makedirs(os.path.join(self.state, "warden-%s.job" % NAME))
        with open(os.path.join(self.state, "warden-%s.job" % NAME, "pid"), "w") as f:
            f.write("999999\n")
        _, rep = self.serve("restart\n")
        self.assertEqual(rep[-1]["phase"], "done")

    def test_a_second_job_within_the_minute_is_rate_limited(self):
        _, rep = self.serve("restart\n", SWARMBOX_TEST_WARDEN_RATE="60")
        self.assertEqual(rep[-1]["phase"], "done")
        _, rep = self.serve("restart\n", SWARMBOX_TEST_WARDEN_RATE="60")
        self.assertEqual(rep[0]["error"], "rate-limited")

    def test_a_job_left_in_progress_without_a_live_holder_shows_as_interrupted(self):
        os.makedirs(self.state, exist_ok=True)
        with open(os.path.join(self.state, "warden-%s.info" % NAME), "w") as f:
            f.write("verb=load\nphase=switch\nstarted=2026-12-03T10:00:00Z\n")
        self.serve("status\n")
        self.assertEqual(self.status()["job"]["phase"], "interrupted")

    def test_load_without_dev_is_refused_before_reading_the_image(self):
        r, rep = self.serve(b"load\nx")
        self.assertEqual(rep[0]["error"], "dev-off", r.stderr)
        self.assertIn("swarmbox warden on --dev", rep[0]["message"])
        self.assertEqual([c for c in self.calls() if "load" in c or (c and c[0] in ("stop", "rm"))], [])

    def test_an_unsupported_host_answers_unsupported(self):
        _, rep = self.serve("restart\n", SWARMBOX_WORKSPACE=self.home)
        self.assertEqual(rep[0]["error"], "unsupported")


# ============================================================================ warden serve: the jobs

class JobTest(Base):
    DEV = True

    def test_restart_is_accepted_then_done_and_recorded(self):
        self.podman()
        r, rep = self.serve("restart\n")
        self.assertEqual([x["phase"] for x in rep], ["accepted", "done"], r.stderr)
        self.assertEqual([c[0] for c in self.calls() if c and c[0] in ("stop", "start")], ["stop", "start"])
        job = self.status()["job"]
        self.assertEqual((job["verb"], job["phase"], job["exit"]), ("restart", "done", 0))

    def test_a_failed_reset_is_failed_with_the_log_tail(self):
        self.podman(run={"exit": 125, "stderr": "Error: boom\n"})
        r, rep = self.serve("reset\n")
        self.assertEqual(rep[-1]["phase"], "failed", r.stderr)
        job = self.status()["job"]
        self.assertEqual(job["exit"], 1)
        self.assertTrue(any("boom" in ln for ln in job["log_tail"]), job)

    def test_a_reset_keeps_the_env_keys_values_the_box_has(self):
        # a systemd service has none of the user's exported variables: the values come from the box's configuration
        self.set_config("ENV_KEYS=ALPHA_KEY\n")
        self.podman(env_lines="PATH=/usr/bin\nALPHA_KEY=from-the-box\n")
        self.podman(env_lines="PATH=/usr/bin\nALPHA_KEY=from-the-box\n")   # the lookup line now matches ENV_KEYS
        r, rep = self.serve("reset\n")
        self.assertEqual(rep[-1]["phase"], "done", r.stderr)
        run = [c for c in self.subs("run") if "--cidfile" in c][0]
        self.assertIn("ALPHA_KEY", run)
        self.assertNotIn("from-the-box", " ".join(run), "the value goes by name, never in argv")

    def test_release_of_a_box_on_the_release_changes_nothing(self):
        self.podman()
        self.keep_a_previous(BOX_TAG)
        _, rep = self.serve("release\n")
        self.assertEqual(rep[-1]["phase"], "done")
        self.assertIn("already runs the release", rep[-1]["message"])
        self.assertEqual(self.subs("rm"), [])
        self.assertEqual(self.status()["image"]["previous"], BOX_TAG, "a job that switched nothing keeps the previous image")

    def test_release_removes_the_image_key_and_resets(self):
        self.set_config("IMAGE=%s\n" % BOX_TAG)
        self.podman(image=BOX_TAG)
        r, rep = self.serve("release\n")
        self.assertEqual(rep[-1]["phase"], "done", r.stderr)
        self.assertIsNone(self.config_image())
        self.assertTrue(self.subs("rm"), "the box was recreated")
        self.assertEqual(self.status()["image"]["previous"], BOX_TAG)

    def test_load_launders_the_image_through_a_throwaway_store(self):
        self.podman()
        r, rep = self.serve(b"load\nNOT-REALLY-AN-ARCHIVE")
        self.assertEqual(rep[-1]["phase"], "done", r.stderr)
        loads = self.subs("load")
        throwaway = [c for c in self.calls() if "--root" in c and "load" in c]
        self.assertEqual(len(throwaway), 1, self.calls())
        root = throwaway[0][throwaway[0].index("--root") + 1]
        self.assertTrue(root.startswith(os.path.join(self.home, ".local", "share", "swarmbox", "warden", "load.")), root)
        self.assertEqual(len(loads), 1, "the main store loads only what the throwaway store saved by ID")
        saves = [c for c in self.calls() if "--root" in c and "save" in c]
        self.assertEqual(saves[0][-1], NEW_ID)
        self.assertIn(["tag", NEW_ID, BOX_TAG], self.calls())
        self.assertIn(["untag", NEW_ID, "localhost/sha256:" + "b" * 64], self.calls())
        self.assertEqual(self.config_image(), BOX_TAG)
        self.assertFalse(os.path.exists(root), "the throwaway store is removed")
        runroot = throwaway[0][throwaway[0].index("--runroot") + 1]
        self.assertLessEqual(len(runroot.encode()), 50, "Podman refuses a longer runroot: " + runroot)
        self.assertFalse(os.path.exists(runroot), "its runroot is removed too")

    def test_the_runroot_goes_to_the_runtime_folder(self):
        self.podman()
        rt = tempfile.mkdtemp(prefix="sbt-rt.", dir="/tmp")
        self.addCleanup(shutil.rmtree, rt, True)
        self.serve(b"load\nx", XDG_RUNTIME_DIR=rt)
        throwaway = [c for c in self.calls() if "--root" in c and "load" in c]
        self.assertTrue(throwaway[0][throwaway[0].index("--runroot") + 1].startswith(rt + "/swarmbox-load."))

    def test_load_never_runs_the_new_image_and_never_untags_with_one_argument(self):
        self.podman()
        self.serve(b"load\nx")
        self.assertEqual([c for c in self.subs("run") if NEW_ID in c], [])
        self.assertEqual([c for c in self.subs("untag") if len(c) < 3], [])
        self.assertEqual([c for c in self.calls() if c and c[0] in ("rmi", "prune")], [])
        self.assertTrue(any(c[:1] == ["create"] and NEW_ID in c for c in self.calls()), "a container is only created")

    def test_an_archive_with_two_images_is_refused_and_nothing_changes(self):
        self.podman(images={"stdout": NEW_ID + "\n" + OLD_ID + "\n"})
        _, rep = self.serve(b"load\nx")
        self.assertEqual(rep[-1]["phase"], "failed")
        self.assertIn("exactly one image", rep[-1]["message"])
        self.assertEqual(self.subs("tag"), [])
        self.assertIsNone(self.config_image())

    def test_a_box_that_does_not_come_up_on_the_new_image_runs_the_previous_one_again(self):
        # the first readiness poll fails and the box has exited (the new image); after the rollback it comes up
        self.podman(exec={"seq": [{"exit": 1}, {"stdout": "ok\n"}]}, container={"rules": [
            {"match": ["inspect", ".Config.Env"], "stdout": ""},
            {"match": ["inspect", "swarmbox.fingerprint"], "stdout": self.box_line()},
            {"match": ["inspect", "State.Status"], "stdout": "exited\n"},
        ]})
        r, rep = self.serve(b"load\nx")
        self.assertEqual(rep[-1]["phase"], "rolled-back", r.stderr)
        self.assertIn(["tag", OLD_ID, BOX_TAG], self.calls())
        self.assertIsNone(self.config_image())
        job = self.status()["job"]
        self.assertEqual((job["phase"], job["exit"]), ("rolled-back", 1))

    def curl_answers(self, *answers):
        with open(self.curl_seq, "w") as f:
            f.write("".join(a + "\n" for a in answers))

    def test_the_switch_checks_the_web_studio_on_the_published_port(self):
        self.podman()
        r, rep = self.serve(b"load\nx")
        self.assertEqual(rep[-1]["phase"], "done", r.stderr)
        with open(self.curl_log) as f:
            urls = [ln.split()[-1] for ln in f if ln.strip()]
        self.assertEqual(urls, ["http://127.0.0.1:7681/gateway/v1"] * 2, "once when it is up, once after the soak")

    def test_a_box_whose_web_studio_never_answers_runs_the_previous_one_again(self):
        self.podman()
        self.curl_answers("down", "down", "down")   # the new image: three tries; the old one then answers
        r, rep = self.serve(b"load\nx")
        self.assertEqual(rep[-1]["phase"], "rolled-back", r.stderr)
        self.assertIn("without a working Web Studio", rep[-1]["message"])
        self.assertIn(["tag", OLD_ID, BOX_TAG], self.calls())
        self.assertIsNone(self.config_image())

    def test_a_web_studio_that_stops_answering_after_the_soak_is_rolled_back(self):
        self.podman()
        self.curl_answers("ok", "down", "down", "down", "down", "down")
        r, rep = self.serve(b"load\nx")
        self.assertEqual(rep[-1]["phase"], "rolled-back", r.stderr)

    def test_with_web_off_nothing_is_checked(self):
        self.set_config("WEB=0\n")
        self.podman()
        self.curl_answers("down", "down", "down")
        r, rep = self.serve(b"load\nx")
        self.assertEqual(rep[-1]["phase"], "done", r.stderr)
        self.assertEqual(os.path.getsize(self.curl_log), 0)

    def test_a_box_that_comes_up_on_neither_image_is_failed(self):
        self.podman(exec={"exit": 1}, container={"rules": [
            {"match": ["inspect", ".Config.Env"], "stdout": ""},
            {"match": ["inspect", "swarmbox.fingerprint"], "stdout": self.box_line()},
            {"match": ["inspect", "State.Status"], "seq": [{"stdout": "exited\n"}, {"stdout": "exited\n"}]},
        ]})
        r, rep = self.serve(b"load\nx")
        self.assertEqual(rep[-1]["phase"], "failed", r.stderr)   # the fake box never comes up, not on the old image either
        self.assertIn(["tag", OLD_ID, BOX_TAG], self.calls(), "the previous image is put back under the tag")
        self.assertIsNone(self.config_image(), "the previous IMAGE (unset) is back")
        self.assertEqual(len([c for c in self.subs("run") if "--cidfile" in c]), 2, "one reset forward, one back")

    def test_load_tags_previous_before_pruning_dangling_images_and_rollback_never_prunes(self):
        self.podman()
        r, rep = self.serve(b"load\nx")
        self.assertEqual(rep[-1]["phase"], "done", r.stderr)
        calls = self.calls()
        prev_tag = ["tag", OLD_ID, BOX_TAG + "-previous"]
        prune = ["image", "prune", "--force"]
        self.assertIn(prev_tag, calls)
        self.assertIn(prune, calls)
        self.assertLess(calls.index(prev_tag), calls.index(prune), "previous must be tagged before pruning dangling images")
        for c in calls:
            if c[:2] == ["image", "prune"]:
                self.assertNotIn("--all", c)
                self.assertNotIn("-a", c)

    def test_prune_verb_prunes_only_dangling_images(self):
        self.podman()
        r, rep = self.serve("prune\n")
        self.assertEqual([x["phase"] for x in rep], ["accepted", "done"], r.stderr)
        self.assertIn(["image", "prune", "--force"], self.calls())
        for c in self.calls():
            if c[:2] == ["image", "prune"]:
                self.assertEqual(c, ["image", "prune", "--force"])
        job = self.status()["job"]
        self.assertEqual((job["verb"], job["phase"], job["exit"]), ("prune", "done", 0))


class UpdateVerbTest(Base):
    """`update`: `swarmbox update --latest` (the official repository's `latest`, whatever IMAGE names), then the switch with its
    rollback. The pulled image holds this very version, so the installed script is kept and the switch runs the real one."""
    DIGEST = DEFAULT_IMAGE_REPO + "@sha256:" + "d" * 64
    NEWEST = DEFAULT_IMAGE_REPO + ":" + VERSION

    def podman_update(self, newest_id=NEW_ID, pull=None, **over):
        arc = os.path.join(self.tmp, "image.tar")
        make_archive(arc, version=VERSION, extra={"from-the-newest": b"1\n"})   # tells the support folder of the newest apart
        image_rules = [{"match": ["exists"]}, {"match": ["inspect", self.NEWEST], "stdout": newest_id + "\n"},
                       {"match": ["inspect"], "stdout": "sha256:aaa\n"}]
        fp = self.podman(image=self.DIGEST, run={"rules": [{"match": ["host-helper"], "stdout_file": arc}]}, pull=pull or {}, **over)
        fp.configure(dict(fp.subcommands, image={"rules": image_rules}))   # `image` is also podman()'s own argument
        return fp

    def test_a_box_pinned_by_a_digest_pulls_the_official_latest_and_switches(self):
        self.set_config("IMAGE=%s\n" % self.DIGEST)
        self.podman_update()
        r, rep = self.serve("update\n")
        self.assertEqual(rep[-1]["phase"], "done", r.stderr)
        self.assertIn(["pull", "-q", DEFAULT_IMAGE_REPO + ":latest"], self.calls())
        self.assertIn("switch", [x["phase"] for x in rep], "the box was recreated")
        self.assertEqual(self.config_image(), self.NEWEST)
        self.assertEqual(self.status()["image"]["previous"], self.DIGEST)
        self.assertEqual(self.status()["job"]["target"], VERSION, "the release it went for")
        self.assertEqual(len([c for c in self.subs("run") if "--cidfile" in c]), 1)
        self.assertTrue(os.path.exists(os.path.join(self.support, "from-the-newest")), "the newest's host files stay")
        self.assertFalse(os.path.exists(os.path.join(self.state, "warden-%s.hostprev" % NAME)), "the copy of the old ones is gone")
        self.assertIn(["image", "prune", "--force"], self.calls(), "dangling host images are pruned after a good update")

    def test_when_the_newest_is_the_image_the_box_runs_nothing_is_reset_and_image_stays(self):
        self.set_config("IMAGE=%s\n" % self.DIGEST)
        self.podman_update(newest_id="sha256:aaa")   # the id the box runs (host_support.line)
        self.keep_a_previous(BOX_TAG)
        r, rep = self.serve("update\n")
        self.assertEqual(rep[-1]["phase"], "done", r.stderr)
        self.assertIn("already runs the newest release", rep[-1]["message"])
        self.assertNotIn("switch", [x["phase"] for x in rep])
        self.assertEqual(self.subs("rm"), [])
        self.assertEqual(self.config_image(), self.DIGEST, "IMAGE is as it was")
        self.assertEqual(self.status()["image"]["previous"], BOX_TAG, "and so is the previous image")
        self.assertNotIn(["image", "prune", "--force"], self.calls(), "no prune when nothing switched")

    def test_a_pull_that_fails_changes_nothing(self):
        self.set_config("IMAGE=%s\n" % self.DIGEST)
        self.podman_update(pull={"exit": 125, "stderr": "Error: no network\n"})
        r, rep = self.serve("update\n")
        self.assertEqual(rep[-1]["phase"], "failed", r.stderr)
        self.assertIn("cannot update", rep[-1]["message"])
        self.assertEqual(self.config_image(), self.DIGEST)
        self.assertEqual(self.subs("rm"), [])

    def test_a_box_that_does_not_come_up_on_the_newest_runs_the_pinned_image_again(self):
        self.set_config("IMAGE=%s\n" % self.DIGEST)
        self.podman_update()
        self.podman_update(exec={"seq": [{"exit": 1}, {"stdout": "ok\n"}]}, container={"rules": [
            {"match": ["inspect", ".Config.Env"], "stdout": ""},
            {"match": ["inspect", "swarmbox.fingerprint"], "stdout": self.box_line(image=self.DIGEST)},
            {"match": ["inspect", "State.Status"], "stdout": "exited\n"},
        ]})
        with open(self.helper, "rb") as f:
            script = f.read()
        r, rep = self.serve("update\n")
        self.assertEqual(rep[-1]["phase"], "rolled-back", r.stderr)
        self.assertEqual(self.config_image(), self.DIGEST)
        self.assertEqual(self.status()["job"]["target"], VERSION, "the page names the release that did not come up")
        self.assertFalse(os.path.exists(os.path.join(self.support, "from-the-newest")), "the support folder of before is back")
        self.assertEqual(sorted(os.listdir(self.support)), ["DEFAULTS", "VERSION", "addon-ports"])
        with open(self.helper, "rb") as f:
            self.assertEqual(f.read(), script, "and so is the script")
        self.assertFalse(os.path.exists(os.path.join(self.state, "warden-%s.hostprev" % NAME)))
        self.assertNotIn(["image", "prune", "--force"], self.calls(), "no prune on rollback")


# ============================================================================ the host files of the image: compared, and update --local

class HelperFilesBase(Base):
    """`podman cp` out of the probe container gives the folder self.image_helper (a wrapper in front of the FakePodman)."""
    def setUp(self):
        super().setUp()
        self.podman()
        self.image_helper = os.path.join(self.tmp, "image-helper")
        os.mkdir(self.image_helper)
        for n in ("VERSION", "DEFAULTS", "addon-ports"):
            shutil.copy(os.path.join(self.support, n), os.path.join(self.image_helper, n))
        shutil.copy(self.helper, os.path.join(self.image_helper, "swarmbox-host"))
        wrapper = os.path.join(self.fakebin, "podman")
        with open(wrapper, "w") as f:
            f.write('#!/bin/sh\nif [ "$1" = cp ]; then printf "%%s\\n" "cp $*" >> %s/cp.log; cp -R "$FAKE_IMAGE_HELPER/." "$3"; exit 0; fi\n'
                    'exec %s "$@"\n' % (self.tmp, os.path.join(self.fp.dir, "podman")))
        os.chmod(wrapper, 0o755)

    def env(self, **extra):
        e = super().env(**extra)
        e["FAKE_IMAGE_HELPER"] = getattr(self, "image_helper", "")
        return e

    def change_script(self):
        with open(os.path.join(self.image_helper, "swarmbox-host"), "a") as f:
            f.write("# a change made in the box\n")


class HostScriptTest(HelperFilesBase):
    DEV = True

    def test_a_loaded_image_with_the_installed_host_files_is_same(self):
        _, rep = self.serve(b"load\nx")
        self.assertEqual(rep[-1]["phase"], "done")
        self.assertEqual(self.status()["image"]["host_script"], "same")

    def test_a_loaded_image_with_another_host_script_is_differs_and_nothing_is_installed(self):
        self.change_script()
        with open(self.helper) as f:
            before = f.read()
        self.serve(b"load\nx")
        self.assertEqual(self.status()["image"]["host_script"], "differs")
        with open(self.helper) as f:
            self.assertEqual(f.read(), before)

    def cp_calls(self):
        p = os.path.join(self.tmp, "cp.log")
        if not os.path.exists(p):
            return 0
        with open(p) as f:
            return f.read().count("\n")

    def test_status_compares_again_once_the_installed_files_changed(self):
        self.change_script()
        self.serve(b"load\nx")
        self.assertEqual(self.status()["image"]["host_script"], "differs")
        r = self.run_h("update", "--local", env=self.env(SWARMBOX_TEST_UPDATE_LOCAL_ANSWER="y"))
        self.assertEqual(r.returncode, 0, r.stderr)
        self.serve("status\n")
        self.assertEqual(self.status()["image"]["host_script"], "same", "the answer is not the one kept from the load")

    def test_status_does_not_probe_the_image_again_when_nothing_changed(self):
        self.serve(b"load\nx")
        n = self.cp_calls()
        self.serve("status\n")
        self.serve("status\n")
        self.assertEqual(self.cp_calls(), n)
        self.assertEqual(self.status()["image"]["host_script"], "same")


class UpdateLocalTest(HelperFilesBase):
    def update(self, answer=None):
        extra = {} if answer is None else {"SWARMBOX_TEST_UPDATE_LOCAL_ANSWER": answer}
        return self.run_h("update", "--local", env=self.env(**extra))

    def test_without_a_terminal_it_is_refused(self):
        r = self.update()
        self.assertEqual(r.returncode, 2, r.stderr)
        self.assertIn("run it on a terminal", r.stderr)
        self.assertEqual(self.subs("create"), [])

    def test_the_diff_is_shown_and_no_keeps_everything(self):
        self.change_script()
        with open(self.helper) as f:
            before = f.read()
        r = self.update("n")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("+# a change made in the box", r.stderr)
        self.assertIn("nothing was changed", r.stderr)
        with open(self.helper) as f:
            self.assertEqual(f.read(), before)

    def test_yes_installs_the_script_and_the_support_files(self):
        self.change_script()
        with open(os.path.join(self.image_helper, "DEFAULTS"), "a") as f:
            f.write("# changed too\n")
        r = self.update("y")
        self.assertEqual(r.returncode, 0, r.stderr)
        with open(self.helper) as f:
            self.assertTrue(f.read().endswith("# a change made in the box\n"))
        with open(os.path.join(self.support, "DEFAULTS")) as f:
            self.assertTrue(f.read().endswith("# changed too\n"))
        self.assertTrue(os.access(self.helper, os.X_OK))

    def test_the_same_files_need_nothing(self):
        r = self.update("y")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("nothing to do", r.stderr)

    def test_a_link_in_the_helper_folder_is_refused(self):
        os.symlink("/etc/passwd", os.path.join(self.image_helper, "evil"))
        r = self.update("y")
        self.assertEqual(r.returncode, 3, r.stderr)
        self.assertIn("other than plain files", r.stderr)

    def test_nothing_from_the_image_runs(self):
        self.change_script()
        self.update("y")
        self.assertEqual([c for c in self.subs("run")], [])
        self.assertTrue(self.subs("create"))

# ============================================================================ through a real socket, as the unit runs it

@unittest.skipUnless(shutil.which("systemd-socket-activate"), "systemd-socket-activate is not installed")
class SocketTest(Base):
    """systemd-socket-activate --inetd hands each connection to the helper as standard input and output, as Accept=yes does."""
    DEV = True

    def setUp(self):
        super().setUp()
        self.podman()
        self.got = os.path.join(self.tmp, "throwaway-load.bytes")
        wrapper = os.path.join(self.fakebin, "podman")
        # the throwaway store's load keeps what it was given, to show the archive arrives whole after the verb line
        with open(wrapper, "w") as f:
            f.write('#!/bin/sh\ncase "$*" in --root*" load"*) cat > %s ;; esac\nexec %s "$@"\n'
                    % (self.got, os.path.join(self.fp.dir, "podman")))
        os.chmod(wrapper, 0o755)
        os.makedirs(self.wdir, mode=0o700)
        self.sock = os.path.join(self.wdir, "warden.sock")   # where the unit listens, in the folder the box sees
        e = self.env()
        args = ["systemd-socket-activate", "--inetd", "-a", "-l", self.sock]   # -a: one accepted connection per run, as Accept=yes
        for k, v in e.items():
            if k.startswith(("SWARMBOX_", "FAKE_")) or k in ("HOME", "PATH"):
                args += ["-E", "%s=%s" % (k, v)]
        self.errlog = open(os.path.join(self.tmp, "serve.err"), "w")
        self.addCleanup(self.errlog.close)
        self.sa = subprocess.Popen(args + [self.helper, "warden", "serve", NAME], stdout=subprocess.DEVNULL,
                                   stderr=self.errlog)
        self.addCleanup(self.sa.wait, 10)
        self.addCleanup(self.sa.terminate)
        import waiting
        self.assertTrue(waiting.wait_until(lambda: os.path.exists(self.sock)))

    def request(self, data, hang_up=False):
        import socket
        c = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        c.settimeout(30)
        c.connect(self.sock)
        c.sendall(data)
        c.shutdown(socket.SHUT_WR)
        if hang_up:
            c.recv(200)
            c.close()
            return None
        buf = b""
        while True:
            chunk = c.recv(65536)
            if not chunk:
                break
            buf += chunk
        c.close()
        return [json.loads(ln) for ln in buf.decode().splitlines() if ln.strip()]

    def test_the_archive_after_the_load_line_reaches_the_throwaway_store_byte_for_byte(self):
        payload = bytes(range(256)) * 4096 + b"\nload\nrestart\n"   # binary, with newlines and verbs inside
        rep = self.request(b"load\n" + payload)
        self.assertEqual(rep[-1]["phase"], "done", rep)
        with open(self.got, "rb") as f:
            self.assertEqual(f.read(), payload)

    def test_a_client_that_hangs_up_after_accepted_does_not_stop_the_job(self):
        self.request(b"restart\n", hang_up=True)
        import waiting
        self.assertTrue(waiting.wait_until(lambda: os.path.exists(os.path.join(self.wdir, "status.json"))
                         and (self.status().get("job") or {}).get("phase") == "done", seconds=20))
        self.assertEqual([c[0] for c in self.calls() if c and c[0] in ("stop", "start")], ["stop", "start"])

    # ---------------------------------------------------------------- the box's own command against this warden

    def box(self, *args):
        prog = os.path.join(os.path.dirname(HELPER_SRC), "..", "scripts", "swarmbox-box.py")
        e = dict(os.environ, SWARMBOX_HOST_DIR=self.wdir, SWARMBOX_ORIGIN_FILE=os.path.join(self.tmp, "no-origin"))
        return subprocess.run([sys.executable, prog, *args], env=e, capture_output=True, text=True, timeout=60)

    def test_swarmbox_box_restart_through_the_socket(self):
        r = self.box("restart")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual([c[0] for c in self.calls() if c and c[0] in ("stop", "start")], ["stop", "start"])

    def test_swarmbox_box_status_reads_what_the_warden_wrote(self):
        r = self.box("status", "--json")
        self.assertEqual(r.returncode, 0, r.stderr)
        g = json.loads(r.stdout)
        self.assertTrue(g["reachable"], g)
        self.assertEqual((g["status"]["warden"], g["status"]["box"]), ("on", NAME))

    def test_swarmbox_box_rebuild_hands_its_archive_to_the_warden(self):
        fake = os.path.join(self.tmp, "box-podman")
        archive = b"OCI-ARCHIVE-BYTES" * 1000
        with open(os.path.join(self.tmp, "archive"), "wb") as f:
            f.write(archive)
        with open(fake, "w") as f:   # the box's own podman: the build succeeds, the save prints the archive
            f.write('#!/bin/sh\ncase "$1" in save) cat %s ;; esac\nexit 0\n' % os.path.join(self.tmp, "archive"))
        os.chmod(fake, 0o755)
        ck = os.path.join(self.tmp, "checkout")
        shutil.copytree(os.path.dirname(os.path.dirname(os.path.dirname(HELPER_SRC))), ck,
                        ignore=shutil.ignore_patterns(".git", "node_modules", "tests", "docs", "site", "mobile", "*.pyc"))
        prog = os.path.join(os.path.dirname(HELPER_SRC), "..", "scripts", "swarmbox-box.py")
        e = dict(os.environ, SWARMBOX_HOST_DIR=self.wdir, SWARMBOX_ORIGIN_FILE=os.path.join(self.tmp, "no-origin"),
                 SWARMBOX_BOX_PODMAN=fake, SWARMBOX_BOX_GIT="true")
        r = subprocess.run([sys.executable, prog, "rebuild", "--from", ck], env=e, capture_output=True, text=True, timeout=60)
        self.assertEqual(r.returncode, 0, r.stderr)
        with open(self.got, "rb") as f:
            self.assertEqual(f.read(), archive)
        self.assertIn(["tag", NEW_ID, BOX_TAG], self.calls())

if __name__ == "__main__":
    unittest.main()
