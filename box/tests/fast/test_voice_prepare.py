"""Where an addon's program is, and how the voice addon follows `swarmbox update`.

Real programs: the real swarmbox-addon.sh (its `where` command and `prepare`) over the real manifests of container/addons, and the real voice
prepare.sh, with a fake `swarmbox-speech` that records its arguments. Everything lives in a mktemp tree; nothing is served.
Run with: python3 -W error tests/fast/test_voice_prepare.py
"""
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import voice_support  # noqa: E402
from helpers import ROOT  # noqa: E402

ADDON_SH = os.path.join(ROOT, "container", "scripts", "swarmbox-addon.sh")
DIRS_SH = os.path.join(ROOT, "container", "scripts", "dirs.sh")
MUX_DIR = os.path.join(ROOT, "container", "scripts", "mux")
ADDONS = os.path.join(ROOT, "container", "addons")
VOICE = voice_support.VOICE
FAKE_VOICE = '#!/bin/sh\nprintf "%s\\n" "$@" > "$FAKE_DIR/voice.argv"\n'


def read(path):
    with open(path) as f:
        return f.read()


def write_exec(path, text):
    with open(path, "w") as f:
        f.write(text)
    os.chmod(path, 0o755)


# a herdr-core that is up with one live terminal
FAKE_HC = '#!/bin/sh\ncase "$1" in server) exit 0 ;; ls) echo \'[{"address":"t1","state":"live"}]\' ;; *) echo \'{"address":"t1"}\' ;; esac\n'


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="voice-web-")
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)
        j = lambda *p: os.path.join(self.tmp, *p)  # noqa: E731
        self.home, self.fake, self.lib, self.run_dir = j("home"), j("fake"), j("lib"), j("run")
        for d in (self.home, self.fake, self.lib, self.run_dir):
            os.makedirs(d)
        os.symlink(DIRS_SH, os.path.join(self.lib, "dirs.sh"))
        os.symlink(MUX_DIR, os.path.join(self.lib, "mux"))
        write_exec(os.path.join(self.fake, "hc"), FAKE_HC)
        write_exec(os.path.join(self.fake, "swarmbox-addon"), '#!/bin/sh\nexec bash "%s" "$@"\n' % ADDON_SH)
        self.addons = os.path.join(self.home, ".local", "share", "swarmbox", "addons")
        self.prefix = os.path.join(self.addons, "voice", "1.9.5")

    def env(self, **extra):
        e = {"PATH": self.fake + ":/usr/bin:/bin", "HOME": self.home, "FAKE_DIR": self.tmp, "SWARMBOX_BIN_DIR": "/nonexistent", "SWARMBOX_TEST_LIB": self.lib,
             "SWARMBOX_TEST_RUN_DIR": self.run_dir, "LANG": "C.UTF-8", "SWARMBOX_TEST_IMAGE_ADDONS": ADDONS,
             "SWARMBOX_TEST_HC_BIN": os.path.join(self.fake, "hc"),
             "SWARMBOX_TEST_IMAGE_STATE": os.path.join(self.tmp, "image-state"), "SWARMBOX_TEST_HOST_DIR": os.path.join(self.tmp, "host"),
             "SWARMBOX_TEST_USER_ADDONS": os.path.join(self.tmp, "user-addons"), "SWARMBOX_TEST_LOCK": os.path.join(self.tmp, "addons.lock"),
             "SWARMBOX_TEST_ARCH": "amd64", "TMPDIR": self.tmp, **voice_support.NO_DOWNLOADS}
        e.update(extra)
        return e

    def addon(self, *args, **extra):
        return subprocess.run(["bash", ADDON_SH, *args], env=self.env(**extra), capture_output=True, text=True, timeout=60, cwd=self.tmp)

    def install_fake(self, root=None):
        """A complete install of voice (.swarmbox-env, current link, launcher)."""
        prefix = self.prefix if root is None else os.path.join(root, "voice", "1.9.5")
        shutil.copytree(VOICE, prefix, ignore=shutil.ignore_patterns("__pycache__", "install.sh", "prepare.sh", "addon.conf"))
        os.makedirs(os.path.join(prefix, "bin"))
        write_exec(os.path.join(prefix, "bin", "swarmbox-voice"), FAKE_VOICE)
        with open(os.path.join(prefix, ".swarmbox-env"), "w") as f:
            f.write("ARCH=amd64\nVERSION=1.9.5\n")
        os.symlink("1.9.5", os.path.join(os.path.dirname(prefix), "current"))
        return prefix


class WhereTests(Base):
    def test_not_installed_is_exit_1_and_prints_nothing(self):
        r = self.addon("where", "voice", "swarmbox-voice")
        self.assertEqual((r.returncode, r.stdout), (1, ""))

    def test_installed_prints_the_real_program(self):
        self.install_fake()
        r = self.addon("where", "voice", "swarmbox-voice")
        self.assertEqual((r.returncode, r.stdout), (0, os.path.join(self.addons, "voice", "current", "bin", "swarmbox-voice") + "\n"), r.stderr)

    def test_the_image_level_install_counts_too(self):
        self.install_fake(root=os.path.join(self.tmp, "image-state"))
        self.assertEqual(self.addon("where", "voice", "swarmbox-voice").returncode, 0)

    def test_an_incomplete_install_and_bad_arguments_are_exit_1_or_64(self):
        os.makedirs(os.path.join(self.prefix, "bin"))
        os.symlink("1.9.5", os.path.join(self.addons, "voice", "current"))   # no .swarmbox-env: not complete
        self.assertEqual(self.addon("where", "voice", "swarmbox-voice").returncode, 1)
        self.assertEqual(self.addon("where", "voice", "other").returncode, 1)
        self.assertEqual(self.addon("where", "nosuch", "x").returncode, 1)
        self.assertEqual(self.addon("where", "voice").returncode, 64)
        self.assertEqual(self.addon("where", "../x", "y").returncode, 64)

    def test_where_never_installs_anything(self):
        self.addon("where", "voice", "swarmbox-voice")
        self.assertFalse(os.path.exists(self.addons))


class PrepareCase(Base):
    """`swarmbox update` brings a new image with the same whisper.cpp version: the install keeps its files, prepare refreshes them."""

    def setUp(self):
        super().setUp()
        self.install_fake()
        self.old_lib = os.path.join(self.prefix, "lib", "swarmbox_voice")

    def staleness(self):
        # an old service: an old server and a module that is no more
        with open(os.path.join(self.old_lib, "gone.py"), "w") as f:
            f.write("# old\n")
        with open(os.path.join(self.old_lib, "server.py"), "a") as f:
            f.write("# old\n")


class PrepareTests(PrepareCase):
    """The refresh of the files of the install."""

    def test_prepare_refreshes_lib_from_the_image_copy(self):
        self.staleness()
        r = self.addon("prepare")
        self.assertEqual(r.returncode, 0, r.stderr)
        same = subprocess.run(["diff", "-rq", "-x", "__pycache__", os.path.join(VOICE, "lib"), os.path.join(self.prefix, "lib")], capture_output=True, text=True)
        self.assertEqual(same.stdout, "")
        self.assertEqual(sorted(f for f in os.listdir(self.prefix) if f.startswith(".")), [".swarmbox-env"], "no scratch folder is left")

    def test_it_leaves_whisper_the_models_and_the_launcher_alone(self):
        for rel in ("libexec/whisper-cli", "models/ggml-tiny.bin"):
            os.makedirs(os.path.dirname(os.path.join(self.prefix, rel)), exist_ok=True)
            with open(os.path.join(self.prefix, rel), "w") as f:
                f.write("keep " + rel)
        launcher = read(os.path.join(self.prefix, "bin", "swarmbox-voice"))
        self.staleness()
        self.assertEqual(self.addon("prepare").returncode, 0)
        self.assertEqual(read(os.path.join(self.prefix, "libexec/whisper-cli")), "keep libexec/whisper-cli")
        self.assertEqual(read(os.path.join(self.prefix, "models/ggml-tiny.bin")), "keep models/ggml-tiny.bin")
        self.assertEqual(read(os.path.join(self.prefix, "bin", "swarmbox-voice")), launcher)

    def test_it_is_idempotent_and_writes_nothing_when_the_install_is_current(self):
        self.staleness()
        self.assertEqual(self.addon("prepare").returncode, 0)
        marker = os.path.join(self.old_lib, "server.py")
        before = os.stat(marker).st_ino
        r = self.addon("prepare")
        self.assertEqual((r.returncode, "refreshed" in r.stderr), (0, False), r.stderr)
        self.assertEqual(os.stat(marker).st_ino, before)

    def test_a_pycache_in_the_image_copy_or_the_install_is_no_difference(self):
        os.makedirs(os.path.join(self.old_lib, "__pycache__"))
        with open(os.path.join(self.old_lib, "__pycache__", "x.pyc"), "w") as f:
            f.write("x")
        r = self.addon("prepare")
        self.assertEqual((r.returncode, "refreshed" in r.stderr), (0, False), r.stderr)

    def test_not_installed_means_nothing_happens(self):
        os.remove(os.path.join(self.addons, "voice", "current"))
        r = self.addon("prepare")
        self.assertEqual((r.returncode, r.stderr), (0, ""))
        self.assertFalse(os.path.exists(os.path.join(self.prefix, "lib", "swarmbox_voice", "server.py.new")))


class PrepareAndTheService(PrepareCase):
    """The start of the speech service that prepare asks for, and a refresh that fails."""

    def prepare(self, listening=True, **extra):
        write_exec(os.path.join(self.fake, "swarmbox-speech"), '#!/bin/sh\nprintf "%s\\n" "$@" >> "$FAKE_DIR/speech.calls"\n')
        run = os.path.join(self.tmp, "r")
        os.makedirs(os.path.join(run, "voice"), exist_ok=True)
        s = socket.socket(socket.AF_UNIX)
        self.addCleanup(s.close)
        if listening:
            s.bind(os.path.join(run, "voice", "voice.sock"))
        r = self.addon("prepare", SB_RUN_DIR=run, **extra)
        calls = os.path.join(self.tmp, "speech.calls")
        return r, read(calls).split() if os.path.exists(calls) else []

    def test_just_installed_or_with_new_files_the_service_starts_again(self):
        r, calls = self.prepare(listening=False)
        self.assertEqual((r.returncode, calls), (0, ["restart"]), r.stderr)
        self.assertIn("speech to text starts", r.stderr)
        os.remove(os.path.join(self.tmp, "speech.calls"))
        self.staleness()
        self.assertEqual(self.prepare()[1], ["restart"])

    def test_a_service_that_runs_the_files_of_the_image_is_left_alone(self):
        self.assertEqual(self.prepare()[1], [])

    def test_an_unwritable_install_is_one_prepare_failed_line_and_the_old_files_stay(self):
        if os.geteuid() == 0:
            self.skipTest("root ignores permissions")
        self.staleness()
        os.chmod(self.prefix, 0o555)
        self.addCleanup(os.chmod, self.prefix, 0o755)
        r = self.addon("prepare")
        self.assertEqual(r.returncode, 1)
        self.assertEqual([l for l in r.stderr.splitlines() if l.startswith("prepare-failed: ")], ["prepare-failed: voice: prepare.sh failed (exit 1)"])
        self.assertIn("# old", read(os.path.join(self.old_lib, "server.py")))


if __name__ == "__main__":
    unittest.main()
