"""swarmbox-sockact (container/scripts/swarmbox-sockact.py): socket activation of the nested Podman service. REAL processes: the activator
and, as its COMMAND, a small python service that speaks the LISTEN_FDS protocol on fd 3.
Run with: python3 tests/fast/test_sockact.py
"""
import os
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import clean_env  # noqa: E402,F401

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SOCKACT = os.path.join(ROOT, "container", "scripts", "swarmbox-sockact.py")

# accepts on fd 3, answers each client "<its pid> <LISTEN_PID> <LISTEN_FDS>", and ends after `idle` seconds without a client (--time);
# with MODE=fail it exits 3 at once without accepting
SERVICE = r"""
import os, socket, sys
if os.environ.get("MODE") == "fail":
    sys.exit(3)
with open(os.environ["STARTS"], "a") as f:
    f.write("%d\n" % os.getpid())
s = socket.socket(fileno=3)
s.settimeout(float(sys.argv[1]))
while True:
    try:
        c, _ = s.accept()
    except socket.timeout:
        sys.exit(0)
    c.sendall(("%d %s %s" % (os.getpid(), os.environ.get("LISTEN_PID"), os.environ.get("LISTEN_FDS"))).encode())
    c.close()
"""


def wait_for(fn, seconds=10.0):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        v = fn()
        if v:
            return v
        time.sleep(0.01)
    return fn()


class SockAct(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp(prefix="swarmbox-test-sockact-")
        self.addCleanup(shutil.rmtree, self.dir, True)
        self.sock = os.path.join(self.dir, "svc.sock")
        self.starts = os.path.join(self.dir, "starts")
        self.service = os.path.join(self.dir, "service.py")
        with open(self.service, "w") as f:
            f.write(SERVICE)

    def start(self, idle="0.3", **env):
        p = subprocess.Popen([sys.executable, "-S", SOCKACT, self.sock, sys.executable, "-S", self.service, idle],
                             env=dict(os.environ, STARTS=self.starts, **env), stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        self.addCleanup(self.end, p)
        self.assertTrue(wait_for(lambda: os.path.exists(self.sock)), "the activator listens")
        return p

    def end(self, p):
        if p.poll() is None:
            p.terminate()     # it ends its service; killed, it would leave it behind
            p.wait(5)
        p.stderr.close()

    def ask(self):
        c = socket.socket(socket.AF_UNIX)
        c.settimeout(10)
        c.connect(self.sock)
        try:
            return c.recv(100).decode()
        finally:
            c.close()

    def started(self):
        try:
            with open(self.starts) as f:
                return f.read().split()
        except OSError:
            return []

    def test_the_service_starts_at_the_first_client_with_the_socket_as_fd_3(self):
        self.start()
        time.sleep(0.2)
        self.assertEqual(self.started(), [], "nothing runs before a client comes")
        pid, listen_pid, fds = self.ask().split()
        self.assertEqual((listen_pid, fds), (pid, "1"))
        self.assertEqual(self.ask().split()[0], pid, "a running service answers the next client itself")

    def test_an_idle_service_ends_and_the_next_client_starts_it_again(self):
        self.start(idle="0.1")
        first = self.ask().split()[0]
        self.assertTrue(wait_for(lambda: not os.path.exists("/proc/%s" % first)), "the activator reaped it")
        second = self.ask().split()[0]
        self.assertNotEqual(first, second)
        self.assertEqual(len(self.started()), 2)

    def test_a_service_that_fails_at_once_refuses_the_waiting_client_and_the_activator_stays(self):
        p = self.start(MODE="fail")
        t0 = time.monotonic()
        self.assertEqual(self.ask(), "", "the client sees the connection closed")
        self.assertLess(time.monotonic() - t0, 5)
        self.assertIsNone(p.poll())
        self.assertTrue(os.path.exists(self.sock))

    def test_sigterm_ends_the_service_removes_the_socket_and_exits_0(self):
        p = self.start(idle="60")
        pid = int(self.ask().split()[0])
        p.send_signal(signal.SIGTERM)
        self.assertEqual(p.wait(10), 0)
        self.assertFalse(os.path.exists(self.sock))
        self.assertTrue(wait_for(lambda: not os.path.exists("/proc/%d" % pid)), "the service was ended with it")

    def test_a_socket_that_cannot_be_made_is_exit_1_with_the_reason(self):
        r = subprocess.run([sys.executable, "-S", SOCKACT, os.path.join(self.dir, "no", "such", "x.sock"), "true"], capture_output=True, text=True, timeout=10)
        self.assertEqual(r.returncode, 1)
        self.assertIn("cannot listen on", r.stderr)


if __name__ == "__main__":
    unittest.main()
