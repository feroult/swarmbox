"""The subcommands of swarmbox-entrypoint: serve, attach, install, addon, host-helper and
"any other command, run as given". Everything runs against container/entrypoint.sh with FAKE programs first on PATH.

Test-only variable: SWARMBOX_TEST_HOST_DIR replaces /usr/local/share/swarmbox/host.
Run with: python3 tests/fast/test_entrypoint.py
"""
import io
import json
import os
import re
import shutil
import signal
import stat
import subprocess
import sys
import tarfile
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402
from serve_support import ServeCase, alive, read, wait_for  # noqa: E402

ENTRYPOINT = os.path.join(ROOT, "container", "entrypoint.sh")
ATTACH = os.path.join(ROOT, "container", "scripts", "swarmbox-attach.sh")

# a fake program that records its name and arguments and exits with $FAKE_RC
FAKE = '''#!/usr/bin/env python3
import json, os, sys
with open(os.path.join(os.environ["FAKE_DIR"], "calls.jsonl"), "a") as f:
    f.write(json.dumps([os.path.basename(sys.argv[0])] + sys.argv[1:]) + "\\n")
sys.exit(int(os.environ.get("FAKE_RC", "0")))
'''
AWKWARD = ["plain", "with space", "", "--flag=value", "*", "a'b", 'a"b', "$HOME", "-x", "--", "tab\there"]


def write_exec(path, text):
    with open(path, "w") as f:
        f.write(text)
    os.chmod(path, os.stat(path).st_mode | stat.S_IXUSR)


class Base(unittest.TestCase):
    def setUp(self):
        self.base = tempfile.mkdtemp(prefix="ep-test-")
        self.addCleanup(shutil.rmtree, self.base, ignore_errors=True)
        self.fake = os.path.join(self.base, "fake")
        os.mkdir(self.fake)
        for name in ("swarmbox-attach", "swarmbox-install", "swarmbox-addon"):
            write_exec(os.path.join(self.fake, name), FAKE)

    def env(self, path=None, **extra):
        env = {"PATH": (path or self.fake) + ":/usr/bin:/bin", "HOME": self.base, "FAKE_DIR": self.base}
        env.update(extra)
        return env

    def run_ep(self, *args, **kw):
        env = kw.pop("env", None) or self.env()
        return subprocess.run(["bash", ENTRYPOINT, *args], env=env, capture_output=True, stdin=subprocess.DEVNULL, timeout=30, **kw)

    def calls(self):
        p = os.path.join(self.base, "calls.jsonl")
        if not os.path.exists(p):
            return []
        with open(p) as f:
            return [json.loads(line) for line in f if line.strip()]


class Dispatch(Base):
    def test_each_subcommand_runs_its_program_with_every_argument_preserved(self):
        for sub, prog in (("attach", "swarmbox-attach"), ("install", "swarmbox-install"), ("addon", "swarmbox-addon")):
            with self.subTest(sub=sub):
                os.path.exists(os.path.join(self.base, "calls.jsonl")) and os.unlink(os.path.join(self.base, "calls.jsonl"))
                r = self.run_ep(sub, *AWKWARD)
                self.assertEqual(r.returncode, 0, r.stderr)
                self.assertEqual(self.calls(), [[prog] + AWKWARD])

    def test_exit_status_of_the_program_is_the_exit_status_of_the_entrypoint(self):
        # every subcommand goes through the same `forward` (an exec): each one is checked with one status, and the statuses together
        # cover 1, 42 and 130
        for sub, rc in (("attach", 1), ("install", 42), ("addon", 130)):
            with self.subTest(sub=sub, rc=rc):
                r = self.run_ep(sub, "x", env=self.env(FAKE_RC=str(rc)))
                self.assertEqual(r.returncode, rc)

    def test_a_missing_program_fails_with_127_and_names_it(self):
        empty = os.path.join(self.base, "empty")
        os.mkdir(empty)
        for sub, prog in (("attach", "swarmbox-attach"), ("install", "swarmbox-install"), ("addon", "swarmbox-addon")):
            with self.subTest(sub=sub):
                r = self.run_ep(sub, env=self.env(empty))
                self.assertEqual(r.returncode, 127)
                self.assertIn(prog.encode(), r.stderr)

    def test_no_command_is_64(self):
        r = self.run_ep()
        self.assertEqual(r.returncode, 64)
        self.assertTrue(r.stderr)

class AnyOtherCommand(Base):
    def test_unknown_commands_run_unchanged_and_the_exit_code_passes_through(self):
        for argv, rc in ((["true"], 0), (["false"], 1), (["sh", "-c", "exit 7"], 7), (["sh", "-c", "kill -TERM $$"], -15)):
            with self.subTest(argv=argv):
                self.assertEqual(self.run_ep(*argv).returncode, rc)

    def test_what_it_runs_for_another_does_not_get_the_programs_of_the_box(self):
        own = os.path.join(self.base, "own")
        os.mkdir(own)
        write_exec(os.path.join(own, "swarmbox-addon"), FAKE)
        env = dict(self.env("/usr/bin"), SWARMBOX_BIN_DIR=own)
        self.assertEqual(self.run_ep("addon", "list", env=env).returncode, 0, "the box finds its own programs")
        self.assertEqual(self.calls(), [["swarmbox-addon", "list"]])
        self.assertNotIn(own, self.run_ep("printenv", "PATH", env=env).stdout.decode())

    def test_a_command_that_does_not_exist_is_127(self):
        r = self.run_ep("swarmbox-no-such-program-xyz")
        self.assertEqual(r.returncode, 127)

class AttachForwarding(Base):
    """`attach false` fails and `attach true` succeeds with the real swarmbox-attach (no terminal: the command runs directly)."""

    def test_attach_false_fails_and_attach_true_succeeds(self):
        bindir = os.path.join(self.base, "bin")
        os.mkdir(bindir)
        os.symlink(ATTACH, os.path.join(bindir, "swarmbox-attach"))
        run = os.path.join(self.base, "run")
        os.mkdir(run)
        open(os.path.join(run, "ready"), "w").write("ok\n")
        env = self.env(bindir, SWARMBOX_TEST_LIB=os.path.join(ROOT, "container", "scripts"), SWARMBOX_TEST_RUN_DIR=run,
                       SWARMBOX_TEST_READY_TIMEOUT="3")
        for cmd, want in (("true", 0), ("false", 1)):
            r = self.run_ep("attach", cmd, env=env)
            self.assertEqual(r.returncode, want, r.stderr)


class HostHelper(Base):
    def make_dir(self):
        d = os.path.join(self.base, "host")
        os.makedirs(d)
        write_exec(os.path.join(d, "swarmbox-host"), "#!/bin/sh\necho 2.0.0\n")
        open(os.path.join(d, "cloudflare-setup.py"), "w").write("# cf\n")
        open(os.path.join(d, "addon-ports"), "w").close()
        return d

    def test_it_writes_the_helper_folder_as_a_tar_archive_on_stdout_and_nothing_else(self):
        d = self.make_dir()
        r = self.run_ep("host-helper", env=self.env(SWARMBOX_TEST_HOST_DIR=d))
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stderr, b"")
        tf = tarfile.open(fileobj=io.BytesIO(r.stdout))
        names = sorted(n[2:] if n.startswith("./") else n for n in tf.getnames())
        self.assertEqual(names, [".", "addon-ports", "cloudflare-setup.py", "swarmbox-host"])
        self.assertEqual(tf.getmember("./swarmbox-host").mode & 0o100, 0o100)   # the executable bit survives
        self.assertEqual(tf.extractfile("./addon-ports").read(), b"")
        for m in tf.getmembers():
            self.assertEqual((m.uid, m.gid), (0, 0))

    def test_the_archive_of_the_repository_folder_has_the_files_the_script_needs_and_its_script_is_the_command(self):
        # the image's folder as the Dockerfile builds it: container/host/ (swarmbox-host, VERSION, DEFAULTS), the cloudflare
        # script and an empty addon-ports
        d = os.path.join(self.base, "image-host")
        shutil.copytree(os.path.join(ROOT, "container", "host"), d)
        shutil.copy(os.path.join(ROOT, "cloudflare-setup.py"), d)
        open(os.path.join(d, "addon-ports"), "w").close()
        r = self.run_ep("host-helper", env=self.env(SWARMBOX_TEST_HOST_DIR=d))
        self.assertEqual(r.returncode, 0, r.stderr)
        tf = tarfile.open(fileobj=io.BytesIO(r.stdout))
        names = sorted(n[2:] if n.startswith("./") else n for n in tf.getnames())
        for want in ("swarmbox-host", "cloudflare-setup.py", "VERSION", "DEFAULTS", "addon-ports"):
            self.assertIn(want, names)
        self.assertNotIn("templates", names)
        self.assertEqual(tf.getmember("./swarmbox-host").mode & 0o111, 0o111)
        out = os.path.join(self.base, "unpacked")
        os.mkdir(out)
        t = subprocess.run(["tar", "-x", "-C", out, "-f", "-"], input=r.stdout, capture_output=True)
        self.assertEqual(t.returncode, 0, t.stderr)
        with open(os.path.join(ROOT, "container", "host", "VERSION")) as f:
            version = f.read().strip()
        v = subprocess.run([os.path.join(out, "swarmbox-host"), "version"], capture_output=True, text=True,
                           env={"PATH": "/usr/bin:/bin", "HOME": self.base})
        self.assertEqual((v.returncode, v.stdout.strip()), (0, version))

    def test_the_entrypoint_install_runs_the_real_program_and_prints_an_installer(self):
        inst = os.path.join(ROOT, "container", "scripts", "swarmbox-install.sh")
        bindir = os.path.join(self.base, "realbin")
        os.mkdir(bindir)
        os.symlink(inst, os.path.join(bindir, "swarmbox-install"))
        env = self.env(path=bindir, SWARMBOX_TEST_HOST_DIR=os.path.join(ROOT, "container", "host"),
                       SWARMBOX_TEST_CONTAINERENV=os.path.join(self.base, "none"))
        r = self.run_ep("install", "--with", "claude", "--image", "x/y:1", env=env)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue(r.stdout.startswith(b"#!/bin/sh\n"))
        self.assertIn(b"WITH='claude'", r.stdout)
        self.assertEqual(r.stderr, b"")

def shell_function(text, name):
    """the text of the shell function `name` of a script (from `name() {` to the `}` that starts a line)"""
    m = re.search(r"^%s\(\) \{\n.*?^\}\n" % re.escape(name), text, re.M | re.S)
    assert m, name
    return m.group(0)


@unittest.skipUnless(os.path.isdir("/proc/self"), "stop_pid looks at /proc (the box is Linux)")
class StopChildren(unittest.TestCase):
    """serve's stop_children: a child of serve that lost its first TERM (it reached the subshell between its fork and its own `trap`, and
    bash resets the traps it inherited) must not make serve wait for ever. A loaded machine stopped a box that had just started that way."""

    def test_a_child_that_lost_the_first_term_still_ends_and_serve_goes_on(self):
        with open(ENTRYPOINT) as f:
            text = f.read()
        tmp = tempfile.mkdtemp(prefix="ep-test-")
        self.addCleanup(shutil.rmtree, tmp, True)
        ready = os.path.join(tmp, "ready")
        script = "".join(shell_function(text, n) for n in ("poll_tick", "stop_pid", "stop_children")) + r"""
# the child takes the first TERM as if it were lost: it goes on; the next one ends it
( n=0; trap 'n=$((n + 1)); [ "$n" -ge 2 ] && exit 0' TERM; : > "$READY"; while :; do sleep 0.01; done ) &
JANITOR=$!
SUP=; BUSSUP=; INST=; SVC=
while [ ! -e "$READY" ]; do sleep 0.01; done
stop_children
echo "stopped $JANITOR"
"""
        p = subprocess.Popen(["bash", "-c", script], env={"PATH": "/usr/bin:/bin", "READY": ready, "SWARMBOX_TEST_POLL_HZ": "1000"},
                             stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, start_new_session=True)
        try:
            out, err = p.communicate(timeout=20)
        except subprocess.TimeoutExpired:
            os.killpg(p.pid, signal.SIGKILL)
            p.communicate()
            self.fail("stop_children waited for ever for a child that lost its first TERM")
        self.assertEqual((p.returncode, err), (0, ""))
        self.assertTrue(out.startswith("stopped "), out)


class ServeGpuAndWebSupervisor(ServeCase):
    """Two parts of serve: a GPU setup that fails without a word is still one W line, and the web supervisor owns its pid file."""

    def test_a_gpu_setup_that_fails_silently_is_one_warning_and_the_marker_counts_it(self):
        with open(os.path.join(self.fake, "swarmbox-gpu"), "w") as f:
            f.write("#!/bin/sh\nexit 1\n")
        os.chmod(os.path.join(self.fake, "swarmbox-gpu"), 0o755)
        p = self.run_ready()
        self.assertEqual(self.marker(), "warnings=1")
        self.assertEqual(self.health_lines(), ["setting up the GPU failed (swarmbox-gpu exit 1); see serve.log"])
        self.stop(p)

    def test_the_web_supervisor_writes_its_own_pid_file_and_removes_it_when_it_ends(self):
        p = self.run_ready()
        pidfile = os.path.join(self.run_dir, "web-supervisor.pid")
        sup = int(wait_for(lambda: read(pidfile).strip(), 10, 0.01))
        self.assertTrue(alive(sup))
        self.assertTrue(wait_for(lambda: self.settled(p), 5))
        os.kill(sup, signal.SIGTERM)
        # a pid file that outlives its supervisor would make `swarmbox-web restart` signal whatever process gets that pid later
        self.assertTrue(wait_for(lambda: not os.path.exists(pidfile), 5, 0.01), read(pidfile))
        self.stop(p)


class Header(unittest.TestCase):
    def test_the_header_lists_every_subcommand_the_dispatch_runs(self):
        with open(ENTRYPOINT) as f:
            text = f.read()
        header = text.split("\n\n", 1)[0]
        listed = set(re.findall(r"^#   ([a-z][a-z-]*)", header, re.M))
        dispatch = re.search(r'^case "\$\{1:-\}" in\n(.*)^esac', text, re.M | re.S).group(1)
        subs = set()
        for pattern in re.findall(r"^    ([a-z][a-z|-]*)\)", dispatch, re.M):
            subs.update(pattern.split("|"))
        self.assertGreaterEqual(len(subs), 5, subs)
        self.assertEqual(subs - listed, set())


# the Web Studio's CLI start (installLogLines of server.mjs, with ws stubbed), then an error nobody catches
WEB_CRASH = r"""
import { registerHooks } from 'node:module';
registerHooks({ resolve(s, c, next) {
  return s === 'ws' ? { shortCircuit: true, url: 'data:text/javascript,export class WebSocketServer {}' } : next(s, c);
} });
const { installLogLines } = await import('./server.mjs');
installLogLines('web');
console.log('listening on %s', 'http://127.0.0.1:1');
function boom() { throw new TypeError('bad state'); }
setTimeout(boom, 1);
"""
STAMP = r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d "


class LogLines(unittest.TestCase):
    """What the web supervisor appends to web-terminal.log: the Web Studio's and the voice front's lines start with the time and the
    component, as serve.log's; an uncaught error is one summary line before Node's stack, and that line is what the supervisor quotes."""

    @unittest.skipUnless(shutil.which("node"), "node is not installed")
    def test_web_lines_are_stamped_and_the_supervisor_quotes_the_summary_of_a_crash(self):
        tmp = tempfile.mkdtemp(prefix="ep-test-")
        self.addCleanup(shutil.rmtree, tmp, True)
        log = os.path.join(tmp, "web-terminal.log")
        with open(log, "w") as f:
            rc = subprocess.run(["node", "--input-type=module", "-e", WEB_CRASH], cwd=os.path.join(ROOT, "container", "web", "herdr"),
                                stdout=f, stderr=subprocess.STDOUT, timeout=60).returncode
        with open(log) as f:
            lines = f.read().splitlines()
        self.assertEqual(rc, 1, lines)
        self.assertRegex(lines[0], "^" + STAMP + r"web\[\d+\]: listening on http://127.0.0.1:1$")
        summary = r"web\[\d+\]: uncaught TypeError: bad state \(at .*boom.*\[eval1\]:\d+:\d+\)+$"
        self.assertRegex(lines[1], "^" + STAMP + summary, "the summary comes first, then Node's own stack")
        self.assertIn("TypeError: bad state", lines[2:])
        with open(ENTRYPOINT) as f:
            text = f.read()
        fns = "".join(shell_function(text, n) for n in ("sup_last_error", "sup_exit_desc"))
        out = subprocess.run(["bash", "-c", fns + 'sup_last_error "$1" 0; sup_exit_desc 1; echo; sup_exit_desc 137', "-", log],
                             capture_output=True, text=True, timeout=30).stdout.splitlines()
        self.assertEqual(out[1:], ["code 1, signal -", "code -, signal KILL"])
        # the supervisor quotes the summary cut to 200 characters (it goes into a health line), so the end of a long one is lost: the
        # summary names the stack frame by its full path, the folder the test runs in, so compare against the cut line, not the regex
        self.assertEqual(out[0], lines[1][:200])

    def test_voice_front_lines_are_stamped(self):
        lib = os.path.join(ROOT, "container", "addons", "voice", "lib")
        p = subprocess.run([sys.executable, "-B", "-c", "from swarmbox_voice import front; front.log('listening on x')"],
                           env={"PATH": "/usr/bin:/bin", "PYTHONPATH": lib}, capture_output=True, text=True, timeout=30)
        self.assertRegex(p.stderr, "^" + STAMP + r"voice-front\[\d+\]: listening on x\n$")


class Static(unittest.TestCase):
    def test_bash_syntax_and_shellcheck(self):
        with open(ENTRYPOINT) as f:
            self.assertEqual(f.readline(), "#!/bin/bash\n")
        r = subprocess.run(["bash", "-n", ENTRYPOINT], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        if shutil.which("shellcheck"):
            r = subprocess.run(["shellcheck", "-s", "bash", ENTRYPOINT], capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stdout)


if __name__ == "__main__":
    unittest.main(verbosity=2)
