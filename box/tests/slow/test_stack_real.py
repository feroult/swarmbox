"""Stacks with real Nix in a throwaway box from the image (docs/stacks-design.md): setup downloads the pinned Nix and checks it, init
writes a project, add puts a real nixpkgs package in it, and an agent's command (a non-interactive bash in the project, as the shell
fragment starts it) finds that package, while the same command elsewhere does not.

It downloads Nix, devenv and a nixpkgs revision (a few hundred MB), so it is skipped unless SWARMBOX_IMAGE_BUILD=1, podman works and
SWARMBOX_STACK_REAL=1. The /nix volume is created for the test and removed by its exact name. The container runs with a process cap
(`--ulimit nproc`: the nested Podman ignores --pids-limit), so a runaway cannot reach the host.
SWARMBOX_IMAGE_TAG=<swarmbox-test-...> reuses an image.
Run: SWARMBOX_IMAGE_BUILD=1 SWARMBOX_STACK_REAL=1 python3 tests/slow/test_stack_real.py
"""
import json
import os
import shutil
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from image_support import ENABLED, rnd, podman, setUpModule as _setup, tearDownModule as _teardown  # noqa: E402
import image_support as base  # noqa: E402
from waiting import wait_until  # noqa: E402

REAL = ENABLED and os.environ.get("SWARMBOX_STACK_REAL") == "1"


def setUpModule():
    if REAL:
        _setup()


def tearDownModule():
    if REAL:
        _teardown()


@unittest.skipUnless(REAL, "real stacks need SWARMBOX_IMAGE_BUILD=1, podman and SWARMBOX_STACK_REAL=1 (network, a few hundred MB)")
class RealStack(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        suffix = rnd()
        cls.name = "swarmbox-test-stack-" + suffix
        cls.volume = "swarmbox-test-stack-nix-" + suffix
        cls.ws = tempfile.mkdtemp(prefix="stack-ws-")
        cls.addClassCleanup(shutil.rmtree, cls.ws, ignore_errors=True)
        cls.addClassCleanup(cls._remove)
        r = podman("volume", "create", cls.volume)
        if r.returncode != 0:
            raise AssertionError(r.stderr)
        r = podman("run", "-d", "--name", cls.name, "--userns=keep-id:uid=1000,gid=1000", "--ulimit", "nproc=4096:4096",
                   "-v", cls.ws + ":/home/agent", "-v", cls.volume + ":/nix", "--tmpfs", "/tmp/swarmbox",
                   "-e", "SWARMBOX_TEST_NO_NESTED=1", "-e", "SWARMBOX_WEB=0", base.TAG)
        if r.returncode != 0:
            raise AssertionError(r.stderr)
        if not wait_until(lambda: cls.sh("test -f /tmp/swarmbox/ready && echo y").stdout.strip() == "y", 60, 0.3):
            raise AssertionError(podman("logs", cls.name).stdout)
        setup = cls.sh("swarmbox-stack setup", timeout=1800)
        if setup.returncode != 0:
            raise AssertionError(setup.stdout + setup.stderr)

    @classmethod
    def _remove(cls):
        assert cls.name.startswith("swarmbox-test-stack-") and cls.volume.startswith("swarmbox-test-stack-nix-")
        podman("rm", "-f", "-t", "0", cls.name)
        podman("volume", "rm", "-f", cls.volume)

    @classmethod
    def sh(cls, command, cwd="/home/agent", timeout=600):
        # a command shell of the box: the fragment as `swarmbox-attach` sources it (SWARMBOX_CMD=1), then the command
        return podman("exec", "-w", cwd, "-e", "SWARMBOX_CMD=1", cls.name, "bash", "-c", '. /etc/swarmbox/bashrc.sh; export PATH=$PATH:/usr/local/lib/swarmbox/bin; ' + command,
                      timeout=timeout, text=True)

    def test_a_project_package_reaches_an_agent_command_only_inside_the_project(self):
        r = self.sh("mkdir -p p elsewhere && cd p && swarmbox-stack init --no-build && swarmbox-stack add hello", timeout=1800)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        inside = self.sh('SHLVL=1 bash -c "hello" </dev/null', cwd="/home/agent/p", timeout=900)
        self.assertEqual(inside.stdout.strip(), "Hello, world!", inside.stderr)
        outside = self.sh('SHLVL=1 bash -c "command -v hello || echo none" </dev/null', cwd="/home/agent/elsewhere")
        self.assertEqual(outside.stdout.strip(), "none")

    def test_gc_removes_what_no_project_uses_and_keeps_every_project(self):
        r = self.sh("mkdir -p a b && (cd a && swarmbox-stack init --no-build && swarmbox-stack add hello cowsay) && "
                    "(cd b && swarmbox-stack init --no-build && swarmbox-stack add hello)", timeout=1800)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        cow = self.sh('SHLVL=1 bash -c "readlink -f \\$(command -v cowsay)" </dev/null', cwd="/home/agent/a").stdout.strip()
        self.assertTrue(cow.startswith("/nix/store/"), cow)
        r = self.sh("cd a && swarmbox-stack remove cowsay && swarmbox-stack gc --no-optimise", timeout=1800)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(self.sh("test -e %s && echo kept || echo gone" % cow).stdout.strip(), "gone", "no project uses cowsay any more")
        for d in ("a", "b"):
            hi = self.sh('SHLVL=1 bash -c "hello" </dev/null', cwd="/home/agent/" + d, timeout=900)
            self.assertEqual(hi.stdout.strip(), "Hello, world!", "project %s lost its environment: %s" % (d, hi.stderr))

    def test_doctor_passes_in_a_set_up_box(self):
        r = self.sh("swarmbox-stack doctor --json")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        doc = json.loads(r.stdout)
        self.assertEqual(doc["state"], "ready", r.stdout)
        self.assertIs(doc["ok"], True, r.stdout)
        self.assertEqual([c["check"] for c in doc["checks"] if c["status"] == "fail"], [], r.stdout)


if __name__ == "__main__":
    unittest.main()
