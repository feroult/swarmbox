"""`swarmbox-attach` over a FAKE multiplexer backend (tests/support/attach_support.py: the real mux.sh loads a recording fake.sh): the
readiness wait (exit 6), which backend function each entry calls (an interactive terminal, a command), the quoted command string,
and the paths that bypass the multiplexer (no terminal, --plain, a backend that is not installed). The herdr functions themselves are
tests/fast/test_herdr_backend.py; the entrypoint's `attach` forwarding is in test_entrypoint.py.

A terminal is a pty made by the test. Run with: python3 tests/fast/test_attach_command.py   (needs bash)
"""
import os
import pty
import select
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from attach_support import ATTACH, AWKWARD, FakeMuxCase, bash_words  # noqa: E402


class ReadinessTests(FakeMuxCase):
    def fake_sleep(self, do=""):
        """a `sleep` that takes no time: it records its argument, then runs `do` with $n, the number of the call"""
        path = os.path.join(self.fake, "sleep")
        with open(path, "w") as f:
            f.write('#!/bin/sh\necho "$1" >> "$FAKE_DIR/slept"\nn=$(wc -l < "$FAKE_DIR/slept")\n%s\n' % do)
        os.chmod(path, 0o755)

    def slept(self):
        with open(os.path.join(self.fake, "slept")) as f:
            return f.read().split()

    def test_not_ready_exits_6_and_never_calls_the_multiplexer(self):
        self.not_ready()
        r = self.run_noterm(self.fake, ["true"], SWARMBOX_TEST_READY_TIMEOUT="0")
        self.assertEqual(r.returncode, 6, r.stderr)
        self.assertIn(b"not ready", r.stderr)
        self.assertIn(b"podman logs", r.stderr)
        self.assertEqual(self.calls(), [])

    def test_a_watching_terminal_is_told_once_that_the_box_is_starting(self):
        self.not_ready()
        self.fake_sleep()
        master, slave = pty.openpty()
        try:
            r = subprocess.run(["bash", ATTACH, "true"], env=self.env(self.fake, SWARMBOX_TEST_READY_TIMEOUT="1"),
                               stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=slave, timeout=30, cwd=self.base)
            os.close(slave)
            shown = b""
            while select.select([master], [], [], 0.5)[0]:
                try:
                    chunk = os.read(master, 4096)
                except OSError:
                    break
                if not chunk:
                    break
                shown += chunk
        finally:
            os.close(master)
        self.assertEqual(r.returncode, 6)
        self.assertEqual(self.slept(), ["0.2"] * 5, "it looks for the whole of the second it was given")
        lines = shown.decode("utf-8").replace("\r", "").splitlines()
        self.assertEqual(lines[0], "swarmbox: waiting for the box to finish starting…")
        self.assertEqual(len(lines), 2, lines)
        self.assertTrue(lines[1].startswith("swarmbox: the box is not ready; run `podman logs "), lines)

    def test_a_box_that_becomes_ready_during_the_wait_is_attached_to(self):
        self.not_ready()
        self.fake_sleep('[ "$n" -lt 3 ] || echo ok > "$SWARMBOX_TEST_RUN_DIR/ready"')
        r = self.run_noterm(self.fake, ["true"], SWARMBOX_TEST_READY_TIMEOUT="10")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.slept(), ["0.2"] * 3, "the wait ends when the marker appears, not at the timeout")


class DispatchTests(FakeMuxCase):
    def test_a_terminal_without_a_command_is_an_interactive_tab(self):
        self.assertEqual(self.run_term(self.fake, []).wait(), 0)
        self.assertEqual(self.calls(), ["attach_interactive"])

    def test_a_command_reaches_the_backend_as_one_quoted_string_and_its_status_comes_back(self):
        args = ["printf", "%s\n"] + AWKWARD
        p = self.run_term(self.fake, args, FAKE_RC="5")
        self.assertEqual(p.wait(), 5, p.out)
        self.assertEqual(self.calls(), ["attach_command"])
        self.assertEqual(bash_words(self.command_q()), args)   # byte for byte after one level of shell parsing
        self.assertFalse(os.path.exists("/tmp/pwned"))

    def test_plain_bypasses_the_multiplexer(self):
        p = self.run_term(self.fake, ["--plain", "sh", "-c", "exit 4"])
        self.assertEqual(p.wait(), 4)
        self.assertEqual(self.calls(), [])

    def test_a_backend_that_is_not_installed_runs_the_command_directly(self):
        p = self.run_term(self.fake, ["sh", "-c", "exit 3"], FAKE_UNAVAILABLE="1")
        self.assertEqual(p.wait(), 3)
        self.assertEqual(self.calls(), [])

    def test_no_terminal_runs_the_command_directly_without_the_multiplexer(self):
        r = self.run_noterm(self.fake, ["sh", "-c", "exit 9"])
        self.assertEqual(r.returncode, 9)
        self.assertEqual(self.calls(), [])
        r = self.run_noterm(self.fake, ["sh", "-c", "kill -TERM $$"])
        self.assertEqual(r.returncode, 143)

    def test_no_terminal_keeps_the_aliases_of_the_shell_fragment(self):
        r = self.run_noterm(self.fake, ["greet", "hi"])
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.out("alias_out"), "--auto-approve hi\n")


if __name__ == "__main__":
    unittest.main()
