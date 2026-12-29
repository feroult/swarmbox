"""The `sysop` addon as the box handles it: the manifest, install.sh and prepare.sh, run by the REAL swarmbox-addon.sh in a temporary tree (home,
image addons, lock): install, where, prepare, the detached service, idempotence, the refresh of the library. No network, no model, no herdr-core.
Run with: python3 -W error tests/fast/test_sysop_addon.py
"""
import ast
import concurrent.futures
import os
import re
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import sysop_support as ss  # noqa: E402
from helpers import ROOT  # noqa: E402

import swarmbox_sysop  # noqa: E402

ADDON = ss.SYSOP
ADDON_SH = os.path.join(ROOT, "container", "scripts", "swarmbox-addon.sh")


def rd(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


class Manifest(unittest.TestCase):
    def test_the_manifest_is_the_todays_format_pinned(self):
        text = rd(os.path.join(ADDON, "addon.conf"))
        lines = re.sub(r"(?m)^#.*$", "", text).splitlines()
        for line in ("SCHEMA=1", "NAME=sysop", 'DESCRIPTION="Agent that operates the box from a goal"', 'COMMANDS="swarmbox-sysop"'):
            self.assertIn(line, lines)
        version = re.search(r"^VERSION=(\S+)$", text, re.M).group(1)
        self.assertNotEqual(version, "latest")
        self.assertEqual(version, swarmbox_sysop.__version__, "addon.conf and swarmbox_sysop.__version__ are one number")
        for key in ("SHA256_", "PORTS=", "UPDATE"):
            self.assertNotIn(key, re.sub(r"(?m)^#.*$", "", text))

    def test_scripts_are_executable_and_pass_bash_n_and_shellcheck(self):
        paths = [os.path.join(ADDON, name) for name in ("install.sh", "prepare.sh")]
        for p in paths:
            self.assertTrue(os.stat(p).st_mode & stat.S_IXUSR, os.path.basename(p))
            self.assertEqual(subprocess.run(["bash", "-n", p]).returncode, 0)
        sc = shutil.which("shellcheck")
        if sc:
            r = subprocess.run([sc, "-s", "bash"] + paths, capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stdout)

    def test_nothing_is_built_at_image_build_and_no_network_word_is_in_the_scripts(self):
        self.assertNotRegex(rd(os.path.join(ROOT, "Dockerfile")), r"(?m)^[^#\n]*\bsysop\b")
        for name in ("install.sh", "prepare.sh"):
            self.assertNotRegex(re.sub(r"(?m)^\s*#.*$", "", rd(os.path.join(ADDON, name))), r"\b(curl|wget|pip|npm|git clone|apt)\b")

    def test_the_library_has_no_third_party_import(self):
        std = set(sys.stdlib_module_names)
        bad = []
        for name in os.listdir(os.path.join(ss.LIB, "swarmbox_sysop")):
            if name.endswith(".py"):
                for m in re.finditer(r"(?m)^\s*(?:from|import)\s+([A-Za-z_][A-Za-z0-9_]*)", rd(os.path.join(ss.LIB, "swarmbox_sysop", name))):
                    # the box's own agent registry, its client of the core and what shuts a program in (container/scripts), themselves stdlib only (checked below)
                    if m.group(1) not in std and m.group(1) not in ("swarmbox_sysop", "swarmbox_agents", "swarmbox_core", "swarmbox_enclose"):
                        bad.append((name, m.group(1)))
        for name in ("swarmbox_agents.py", "swarmbox_settings.py", "swarmbox_core.py", "swarmbox_enclose.py"):
            for node in ast.walk(ast.parse(rd(os.path.join(ROOT, "container", "scripts", name)))):
                names = [a.name for a in node.names] if isinstance(node, ast.Import) else [node.module or ""] if isinstance(node, ast.ImportFrom) else []
                bad += [(name, n) for n in names if n.split(".")[0] not in std | {"swarmbox_settings"}]
        self.assertEqual(bad, [])


class Tree(unittest.TestCase):
    """a tree for the real swarmbox-addon.sh: image addons (a copy of this addon), a home, a lock, and a swarmbox-addon command on PATH"""

    @classmethod
    def setUpClass(cls):
        super().setUpClass()
        cls._shared_image = ss.short_tmp("sbtl-img-")
        cls.addClassCleanup(shutil.rmtree, cls._shared_image, True)
        shutil.copytree(ADDON, os.path.join(cls._shared_image, "sysop"), ignore=shutil.ignore_patterns("__pycache__"))

    def setUp(self):
        self.base = ss.short_tmp("sbtl-")
        self.addCleanup(shutil.rmtree, self.base, True)
        j = lambda *p: os.path.join(self.base, *p)  # noqa: E731
        self.image = self._shared_image
        self.home, self.user, self.fbin = j("home"), j("user"), j("fbin")
        for d in (self.home, self.user, self.fbin):
            os.mkdir(d)
        self.env = {"PATH": self.fbin + ":/usr/bin:/bin", "HOME": self.home, "SB_RUN_DIR": j("run"), "SB_STATE_DIR": j("state"),
                    "SWARMBOX_TEST_LIB": os.path.join(ROOT, "container", "scripts"), "SWARMBOX_TEST_IMAGE_ADDONS": self.image,
                    "SWARMBOX_TEST_USER_ADDONS": self.user, "SWARMBOX_TEST_HOST_DIR": j("host"),
                    "SWARMBOX_TEST_IMAGE_SHIMS": j("out", "shims"), "SWARMBOX_TEST_USER_SHIMS": j("out", "ushims"), "SWARMBOX_TEST_LOCK": j("lock"),
                    # `serve --dock` would open the sysop's agent terminal in the herdr-core of whoever runs the suite: headless, and no hc
                    "SWARMBOX_MUX": "none", "SWARMBOX_TEST_HC_BIN": j("no-hc"), "TMPDIR": j("tmp"),
                    "SWARMBOX_TEST_BUS_BACKOFF": "0.02,0.05", "SWARMBOX_TEST_PREPARE_POLL": "0.02",
                    # the watcher starts a dead service again after 1 s by itself: on a loaded machine that would beat the prepare that a test runs
                    # to start it (and that prepare would then rightly say nothing); 60 s keeps the start the prepare's (it pokes the watcher)
                    "SWARMBOX_TEST_WATCH_BACKOFF": "60,60"}
        os.mkdir(j("tmp"))
        with open(os.path.join(self.fbin, "swarmbox-addon"), "w") as f:
            f.write('#!/bin/sh\nexec bash "%s" "$@"\n' % ADDON_SH)
        os.chmod(os.path.join(self.fbin, "swarmbox-addon"), 0o755)
        self.paths = ss.paths.Paths(self.env)
        self.addCleanup(self.kill_service)

    def kill_service(self):
        """the watcher first (it would start the service again), then the service"""
        pids = []
        for pidfile in (self.paths.watch_pidfile, self.paths.pidfile):
            try:
                with open(pidfile) as f:
                    pids.append(int(f.read()))
            except (OSError, ValueError):
                continue
        if not pids:
            return
        for sig in (signal.SIGTERM, signal.SIGKILL):
            live = []
            for pid in pids:
                try:
                    os.kill(pid, sig)
                    live.append(pid)
                except ProcessLookupError:
                    pass
            if not live:
                break
            if ss.wait_for(lambda: not any(self.alive(p) for p in live), 5, step=0.005):
                break

    @staticmethod
    def alive(pid):
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            return False
        try:
            return rd("/proc/%d/stat" % pid).rsplit(")", 1)[1].split()[0] != "Z"
        except OSError:
            return False

    def addon(self, *args, timeout=60):
        return subprocess.run(["bash", ADDON_SH] + list(args), env=self.env, capture_output=True, text=True, timeout=timeout, stdin=subprocess.DEVNULL, cwd=self.home)

    @property
    def prefix(self):
        return os.path.join(self.home, ".local", "share", "swarmbox", "addons", "sysop", "1.0.0")

    def command(self, *args):
        return subprocess.run([os.path.join(self.prefix, "bin", "swarmbox-sysop")] + list(args), env={"PATH": "/usr/bin:/bin", "HOME": self.home, **{k: v for k, v in self.env.items() if k.startswith("SB_")}},
                              capture_output=True, text=True, timeout=30)

    def install(self, keep_service=False):
        """swarmbox-addon install runs prepare.sh after the install, so the service is already up; most tests want it down first"""
        r = self.addon("install", "sysop")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        if not keep_service:
            self.assertTrue(ss.wait_for(lambda: os.path.exists(self.paths.pidfile), 10, step=0.005), r.stderr)
            self.kill_service()
            self.assertTrue(ss.wait_for(lambda: self.command("status", "-q").returncode == 1, 10, step=0.005))
        return r

    def prepare(self):
        return self.addon("prepare")

    def pid(self):
        return int(rd(self.paths.pidfile))


class Install(Tree):
    def test_validate_accepts_it(self):
        r = self.addon("validate")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("image/sysop  (VERSION=1.0.0", r.stdout)

    def test_install_copies_the_library_and_leaves_a_working_command(self):
        r = self.install(keep_service=True)
        self.assertIn("self-test ok", r.stderr)
        # prepare.sh says "started" only once this command's `status -q` said 0
        self.assertIn("started the goal subscriber", r.stderr, "the install runs prepare.sh, which starts the service")
        self.assertTrue(ss.wait_for(lambda: all(os.path.exists(f) for f in (self.paths.pidfile, self.paths.watch_pidfile)), 10, step=0.005))
        self.kill_service()           # it waits until both processes are gone: `status` below must say "not running" at once
        # the install writes only under the addon folder of the home (and uses no network: the scripts have no network word, Manifest)
        written = {os.path.relpath(os.path.join(d, n), self.home) for d, ds, fs in os.walk(self.home) for n in fs + ds}
        top = ".local/share/swarmbox/addons/sysop"
        self.assertTrue(all(x.startswith(top) or top.startswith(x) for x in written), sorted(written)[:10])
        for rel in ("bin/swarmbox-sysop", "lib/swarmbox_sysop/__init__.py", "lib/swarmbox_sysop/cli.py", "lib/swarmbox_sysop/mcpserver.py", "lib/swarmbox_sysop/model.py"):
            self.assertTrue(os.path.exists(os.path.join(self.prefix, rel)), rel)
        self.assertTrue(os.access(os.path.join(self.prefix, "bin", "swarmbox-sysop"), os.X_OK))
        self.assertEqual([p for d, ds, fs in os.walk(self.prefix) for p in ds if p == "__pycache__"], [], "no bytecode copied or written")
        w = self.addon("where", "sysop", "swarmbox-sysop")
        self.assertEqual(w.returncode, 0)
        self.assertTrue(w.stdout.strip().endswith("bin/swarmbox-sysop"))
        c = self.command("status")
        self.assertEqual(c.returncode, 1)
        self.assertIn("not running", c.stdout)          # (its --self-test ran in the install: "self-test ok" above)

    def test_the_installer_refuses_a_missing_or_floating_version(self):
        inst = os.path.join(ADDON, "install.sh")
        prefix = os.path.join(self.base, "p")
        bad_cases = [
            (version, {"PATH": "/usr/bin:/bin", "ADDON_PREFIX": os.path.join(self.base, "p-%d" % i), "ADDON_VERSION": version, "ADDON_ARCH": "amd64"})
            for i, version in enumerate(("latest", "", "1.0; rm -rf x", "../1"))
        ] + [("<no-prefix>", {"PATH": "/usr/bin:/bin", "ADDON_VERSION": "1.0.0"})]
        if os.environ.get("SWARMBOX_RUNNER_PARALLEL"):
            results = [(c[0], c[1], subprocess.run(["bash", inst], env=c[1], capture_output=True, text=True)) for c in bad_cases]
        else:
            with concurrent.futures.ThreadPoolExecutor(max_workers=5) as pool:
                results = list(pool.map(lambda c: (c[0], c[1], subprocess.run(["bash", inst], env=c[1], capture_output=True, text=True)), bad_cases))
        for version, env, r in results:
            self.assertNotEqual(r.returncode, 0, version)
            if "ADDON_PREFIX" in env:
                self.assertFalse(os.path.exists(env["ADDON_PREFIX"]), version)
        r = subprocess.run(["bash", inst], env={"PATH": "/usr/bin:/bin", "ADDON_PREFIX": prefix, "ADDON_VERSION": "1.0.0", "ADDON_ARCH": "amd64"}, capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stdout, "")


class PrepareTree(Tree):
    """a tree with the addon installed, copied from one install per class: the template is installed from a copy of the image addon without
    its prepare.sh, so its install starts no service (the install itself, prepare.sh included, is Install's subject). Its library is compiled
    once (the launcher runs python3 -B, which reads bytecode but never writes it): the many short swarmbox-sysop processes of these tests
    (prepare.sh polls `status -q`) then do not compile it each time; prepare.sh compares the folders without __pycache__. Two classes, so
    that the runner can run them side by side (in one process they share the template)."""

    _template = {}

    @classmethod
    def setUpClass(cls):
        super().setUpClass()
        if not PrepareTree._template:
            PrepareTree._template.update(cls.make_template())
        cls._installed_home, cls._installed_out = PrepareTree._template["home"], PrepareTree._template["out"]

    @classmethod
    def make_template(cls):
        tpl = Tree()
        tpl._shared_image = ss.short_tmp("sbtl-tpl-")
        unittest.addModuleCleanup(shutil.rmtree, tpl._shared_image, True)
        shutil.copytree(os.path.join(cls._shared_image, "sysop"), os.path.join(tpl._shared_image, "sysop"))
        os.remove(os.path.join(tpl._shared_image, "sysop", "prepare.sh"))
        tpl.setUp()
        unittest.addModuleCleanup(tpl.doCleanups)
        r = tpl.addon("install", "sysop")
        if r.returncode != 0 or os.path.exists(tpl.paths.pidfile):
            raise RuntimeError("the template install failed or started a service: " + r.stdout + r.stderr)
        py = "/usr/bin/python3" if os.access("/usr/bin/python3", os.X_OK) else sys.executable       # the launcher's python3
        subprocess.run([py, "-m", "compileall", "-q", os.path.join(tpl.prefix, "lib")], check=True, stdout=subprocess.DEVNULL)
        return {"home": os.path.join(tpl.home, ".local"), "out": os.path.join(tpl.base, "out")}

    def install(self, keep_service=False):
        if keep_service:
            return super().install(keep_service=True)
        shutil.copytree(self._installed_home, os.path.join(self.home, ".local"), symlinks=True)
        if os.path.exists(self._installed_out):
            shutil.copytree(self._installed_out, os.path.join(self.base, "out"), symlinks=True)


class PrepareRestart(PrepareTree):
    def test_prepare_is_idempotent_and_starts_a_service_that_died_again(self):
        self.install()
        self.assertEqual(self.prepare().returncode, 0)
        self.assertTrue(ss.wait_for(lambda: os.path.exists(self.paths.pidfile), 10, step=0.005))
        pid = self.pid()
        for _ in range(2):
            r = self.prepare()
            self.assertEqual(r.returncode, 0)
            self.assertNotIn("started", r.stderr)
        self.assertEqual(self.pid(), pid, "one service however often it runs")
        os.kill(pid, signal.SIGKILL)
        self.assertTrue(ss.wait_for(lambda: not self.alive(pid), 5, step=0.005))
        self.assertIn("started", self.prepare().stderr)
        self.assertTrue(ss.wait_for(lambda: os.path.exists(self.paths.pidfile) and self.pid() != pid and self.alive(self.pid()), 10, step=0.005))
        bus = ss.FakeBus(os.path.join(self.base, "run", "bus.sock"))          # a bus that was not there when it started
        self.addCleanup(bus.stop)
        self.assertTrue(bus.wait_subscriber(1, 15), "the service reconnects by itself")

    def test_prepare_of_an_addon_that_is_not_installed_does_nothing(self):
        r = self.prepare()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertFalse(os.path.exists(self.paths.pidfile))
        r = subprocess.run(["bash", os.path.join(ADDON, "prepare.sh")], env=self.env, capture_output=True, text=True, timeout=30)
        self.assertEqual(r.returncode, 0)
        self.assertFalse(os.path.exists(self.paths.pidfile))


class PrepareDetached(PrepareTree):
    def test_prepare_refreshes_the_library_and_starts_the_subscriber_detached_and_returns_at_once(self):
        """one prepare of an install whose library is older than the image's: it refreshes the library, then starts the service"""
        self.install()
        cli = os.path.join(self.prefix, "lib", "swarmbox_sysop", "cli.py")
        with open(cli, "a") as f:
            f.write("\n# an old version\n")
        extra = os.path.join(self.prefix, "lib", "swarmbox_sysop", "stale_module.py")
        with open(extra, "w") as f:
            f.write("x = 1\n")
        t0 = time.time()
        r = self.prepare()               # capture_output waits for EOF on the pipes: a service that kept them would hang this until the timeout
        self.assertLess(time.time() - t0, 10)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("refreshed lib from the image", r.stderr)
        self.assertEqual(rd(cli), rd(os.path.join(ADDON, "lib", "swarmbox_sysop", "cli.py")))
        self.assertFalse(os.path.exists(extra))
        self.assertEqual([n for n in os.listdir(self.prefix) if n.startswith(".")][:1], [".swarmbox-env"] if os.path.exists(os.path.join(self.prefix, ".swarmbox-env")) else [])
        self.assertIn("started the goal subscriber", r.stderr)
        self.assertTrue(ss.wait_for(lambda: self.command("status", "-q").returncode == 0, 10, step=0.005))
        pid = self.pid()
        self.assertTrue(self.alive(pid))
        stat_ = rd("/proc/%d/stat" % pid).rsplit(")", 1)[1].split()
        watcher = int(rd(self.paths.watch_pidfile))
        self.assertNotEqual(watcher, pid, "the service runs under a watcher that starts it again when it dies")
        self.assertEqual(int(rd("/proc/%d/stat" % watcher).rsplit(")", 1)[1].split()[3]), watcher, "the watcher is the leader of a session of its own (setsid)")
        self.assertEqual((int(stat_[2]), int(stat_[3])), (watcher, watcher), "the service is in that session and group: the timeout of prepare cannot reach it")
        self.assertEqual(os.readlink("/proc/%d/fd/0" % pid), "/dev/null")
        self.assertEqual(os.readlink("/proc/%d/fd/1" % pid), self.paths.log)
        self.assertEqual(stat.S_IMODE(os.stat(self.paths.log).st_mode), 0o600)
        self.assertEqual(stat.S_IMODE(os.stat(self.paths.run).st_mode), 0o700)
        self.assertTrue(ss.wait_for(lambda: "serving" in (rd(self.paths.log) if os.path.exists(self.paths.log) else ""), 10, step=0.005))
        r = self.prepare()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertNotIn("refreshed", r.stderr, "equal folders: nothing is written")

    def test_two_prepares_at_once_end_with_one_service(self):
        self.install()
        procs = [subprocess.Popen(["bash", ADDON_SH, "prepare"], env=self.env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL, cwd=self.home) for _ in range(4)]
        for p in procs:
            self.assertEqual(p.wait(30), 0)
        self.assertTrue(ss.wait_for(lambda: os.path.exists(self.paths.pidfile), 10, step=0.005))
        pid = self.pid()
        count = lambda: [x for x in os.listdir("/proc") if x.isdigit() and self.is_service(int(x))]  # noqa: E731
        # the ones that lose the lock wait for it for Service.LOCK_WAIT (1 s) before they give up, so the count settles a moment later
        self.assertTrue(ss.wait_for(lambda: count() == [str(pid)], 6, step=0.01), "exactly one service: %s" % count())

    def is_service(self, pid):
        try:
            cmd = rd("/proc/%d/cmdline" % pid).split("\0")
            env = rd("/proc/%d/environ" % pid)
        except OSError:
            return False
        return "swarmbox_sysop" in cmd and "serve" in cmd and "--watch" not in cmd and ("SB_RUN_DIR=" + self.env["SB_RUN_DIR"]) in env       # the watcher is not a service


POKED_AT_ONCE = r"""
import os, signal, sys
sys.path.insert(0, %(lib)r)
from swarmbox_sysop import paths, watch
w = watch.Watcher(paths.Paths(), [sys.executable, "-c", "pass"])
real = w.acquire

def acquire():
    got = real()
    os.kill(os.getpid(), signal.SIGUSR1)       # a second watcher that read the pid file at once: start the service now
    return got
w.acquire = acquire
sys.exit(w.run())
"""


class PrepareRace(unittest.TestCase):
    def test_a_watcher_poked_the_moment_it_takes_its_lock_lives_and_starts_the_service(self):
        """Two prepares at once start two watchers; the second reads the pid file of the first and sends SIGUSR1. The first installed its
        handler only after it had written that file, so a poke in between ended it (the default action of SIGUSR1) and no service came up:
        "sysop prepare: the goal subscriber did not come up"."""
        e = ss.Env()
        self.addCleanup(e.cleanup)
        r = subprocess.run([sys.executable, "-B", "-c", POKED_AT_ONCE % {"lib": ss.LIB}], env=dict(os.environ, **e.env), capture_output=True,
                           text=True, timeout=30, stdin=subprocess.DEVNULL)
        self.assertEqual(r.returncode, 0, "the watcher was killed by the poke (%s): %s" % (r.returncode, r.stderr))
        self.assertIn("the service ended by itself (status 0)", r.stderr, "it started the service")


class PrepareRefused(unittest.TestCase):
    def test_a_refused_setting_is_written_to_serve_log_and_prepare_does_not_say_started(self):
        e = ss.Env(SWARMBOX_SYSOP_BRAIN="foo bar")
        self.addCleanup(e.cleanup)
        env = dict(e.env, PYTHONPATH=ss.LIB, PYTHONDONTWRITEBYTECODE="1")
        r = subprocess.run([sys.executable, "-m", "swarmbox_sysop", "serve", "--log"], env=env, capture_output=True, text=True, timeout=30, stdin=subprocess.DEVNULL)
        self.assertEqual(r.returncode, 2)
        log = os.path.join(e.dir, "state", "sysop", "serve.log")
        self.assertTrue(os.path.exists(log), "no serve.log: nobody can read why the service is not there")
        with open(log) as f:
            self.assertIn("auto or the name of an agent", f.read())

    def test_prepare_fails_when_the_service_does_not_come_up(self):
        with open(os.path.join(ss.SYSOP, "prepare.sh")) as f:
            script = f.read()
        self.assertIn('"$bin" status -q', script.split("setsid nohup", 1)[1], "prepare.sh checks that the service came up after starting it")
        self.assertLess(script.index("did not come up"), script.index("started the goal subscriber"))


if __name__ == "__main__":
    unittest.main()
