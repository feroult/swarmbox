"""The error paths of swarmbox-preview, swarmbox-open and swarmbox-usage (their normal output is in test_previews.py, test_open_url.py
and test_usage.py): a reader that leaves early (`| head`), Ctrl-C, and the messages that say what went wrong and what to try.
Each runs the real script under a mktemp HOME; nothing reaches the live box.

Run with: python3 tests/fast/test_cli_errors.py
"""
import json
import os
import pty
import select
import shutil
import signal
import subprocess
import sys
import tempfile
import socket
import threading
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SCRIPTS = os.path.join(ROOT, "container", "scripts")
PREVIEW = os.path.join(SCRIPTS, "swarmbox-preview.py")
OPEN = os.path.join(SCRIPTS, "swarmbox-open.py")
USAGE = os.path.join(SCRIPTS, "swarmbox-usage.py")


def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


class CliCase(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-cli-errors-")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.state = os.path.join(self.tmp, "state")
        self.env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": self.tmp, "XDG_STATE_HOME": self.state,
                    "XDG_CONFIG_HOME": os.path.join(self.tmp, ".config"), "XDG_DATA_HOME": os.path.join(self.tmp, ".local", "share"),
                    "SB_RUN_DIR": os.path.join(self.tmp, "run"), "SB_BUS_SOCKET": os.path.join(self.tmp, "bus.sock"),
                    "SWARMBOX_TEST_RUN_DIR": os.path.join(self.tmp, "run"), "SWARMBOX_TEST_WEB_HOST": "127.0.0.1",
                    "SWARMBOX_TEST_WEB_PORT": "1", "LANG": "C.UTF-8"}

    def run_cli(self, script, *args, **extra):
        return subprocess.run([sys.executable, script, *args], env=dict(self.env, **extra), capture_output=True, text=True,
                              timeout=30)

    def run_closed_reader(self, script, *args):
        """Run with stdout a pipe whose reader has already left: as `| head -1` once head has its line."""
        r, w = os.pipe()
        os.close(r)
        try:
            p = subprocess.run([sys.executable, script, *args], env=self.env, stdout=w, stderr=subprocess.PIPE, text=True,
                               timeout=30)
        finally:
            os.close(w)
        return p

    def run_tty_stderr(self, script, *args, **extra):
        """Run with stderr on a pseudo-terminal (someone is watching); returns (exit code, what the terminal showed)."""
        master, slave = pty.openpty()
        try:
            p = subprocess.Popen([sys.executable, script, *args], env=dict(self.env, **extra), stdin=subprocess.DEVNULL,
                                 stdout=subprocess.PIPE, stderr=slave)
        finally:
            os.close(slave)
        shown = b""
        while True:
            ready, _, _ = select.select([master], [], [], 10)
            if not ready:
                break
            try:
                chunk = os.read(master, 4096)
            except OSError:
                break
            if not chunk:
                break
            shown += chunk
        p.communicate(timeout=10)
        os.close(master)
        return p.returncode, shown.decode("utf-8", "replace")


class Preview(CliCase):
    def share(self, port):
        self.assertEqual(self.run_cli(PREVIEW, str(port)).returncode, 0)

    def test_ls_into_a_reader_that_left_exits_quietly(self):
        for port in range(3030, 3040):
            self.share(port)
        p = self.run_closed_reader(PREVIEW, "ls")
        self.assertEqual((p.returncode, p.stderr), (0, ""))

    def test_an_unwritable_state_folder_is_named_with_the_reason(self):
        os.makedirs(self.state, mode=0o500)
        self.addCleanup(os.chmod, self.state, 0o700)
        if os.access(self.state, os.W_OK):
            self.skipTest("root writes anywhere")
        p = self.run_cli(PREVIEW, "3030")
        self.assertEqual(p.returncode, 1)
        self.assertEqual(p.stderr, "swarmbox-preview: cannot save the shared ports in %s: Permission denied\n"
                         % os.path.join(self.state, "swarmbox"))

    def test_a_port_nothing_listens_on_is_said_under_the_command_s_name(self):
        port = free_port()
        p = self.run_cli(PREVIEW, str(port))
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertTrue(p.stderr.startswith("swarmbox-preview: nothing listens on 127.0.0.1:%d" % port), p.stderr)

    def test_rm_of_a_port_not_shared_names_it_and_points_to_ls(self):
        self.share(3030)
        p = self.run_cli(PREVIEW, "rm", "3030", "3031")
        self.assertEqual(p.returncode, 1)
        self.assertEqual(p.stdout, "Stopped sharing: 3030\n")
        self.assertEqual(p.stderr, "swarmbox-preview: port 3031 is not shared; the shared ports: swarmbox-preview ls\n")
        # the Web Studio's form keeps its answer: what was removed, even nothing
        p = self.run_cli(PREVIEW, "rm", "3031", "--json")
        self.assertEqual((p.returncode, json.loads(p.stdout)), (0, {"removed": []}))


class Open(CliCase):
    def test_with_nothing_connected_a_watching_terminal_is_told_and_the_exit_stays_1(self):
        clip = os.path.join(self.tmp, "tty")
        rc, shown = self.run_tty_stderr(OPEN, "https://example.com/", SWARMBOX_TEST_TTY=clip)
        self.assertEqual(rc, 1)
        self.assertIn("swarmbox-open: no Web Studio or cockpit is connected; the URL was copied to the clipboard", shown)
        # no clipboard written: the line does not claim it
        rc, shown = self.run_tty_stderr(OPEN, "https://example.com/", SWARMBOX_TEST_TTY=os.path.join(self.tmp, "no", "tty"))
        self.assertEqual(rc, 1)
        self.assertEqual(shown.strip(), "swarmbox-open: no Web Studio or cockpit is connected")
        # a program reading stderr gets nothing new
        p = self.run_cli(OPEN, "https://example.com/", SWARMBOX_TEST_TTY=clip)
        self.assertEqual((p.returncode, p.stderr), (1, ""))


class Usage(CliCase):
    def test_a_missing_prices_file_is_named(self):
        missing = os.path.join(self.tmp, "prices.json")
        p = self.run_cli(USAGE, "--prices", missing)
        self.assertEqual((p.returncode, p.stderr), (2, "swarmbox-usage: --prices %s: no such file\n" % missing))

    def test_a_wrong_compare_days_is_refused_before_the_ledger_is_made(self):
        p = self.run_cli(USAGE, "--compare-days", "7")
        self.assertEqual(p.returncode, 2)
        self.assertIn("--compare-days needs --since", p.stderr)
        self.assertFalse(os.path.exists(os.path.join(self.env["XDG_DATA_HOME"], "swarmbox", "usage.db")), "nothing ingested")

    def test_json_into_a_reader_that_left_exits_quietly(self):
        p = self.run_closed_reader(USAGE, "--json")
        self.assertEqual((p.returncode, p.stderr), (0, ""))

    def test_ctrl_c_exits_130_without_a_traceback(self):
        # a transcript folder that never ends: the ingest is busy when the interrupt comes
        fifo_dir = os.path.join(self.tmp, ".claude", "projects", "p")
        os.makedirs(fifo_dir)
        fifo = os.path.join(fifo_dir, "s.jsonl")
        os.mkfifo(fifo)
        p = subprocess.Popen([sys.executable, USAGE], env=self.env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        self.addCleanup(p.kill)
        opened = []
        t = threading.Thread(target=lambda: opened.append(os.open(fifo, os.O_WRONLY)), daemon=True)
        t.start()
        t.join(20)      # the writer's open returns once the ingest opened the transcript
        self.assertTrue(opened, "the ingest never read the transcript")
        self.addCleanup(os.close, opened[0])
        p.send_signal(signal.SIGINT)
        _out, err = p.communicate(timeout=20)
        self.assertEqual(p.returncode, 130, err)
        self.assertNotIn("Traceback", err)


if __name__ == "__main__":
    unittest.main(verbosity=2)
