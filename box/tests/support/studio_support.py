"""An isolated Web Studio stack for browser tests: a private herdr-core, the worktree's services and server.mjs, and a headless Chromium.

Nothing of it can reach the box it runs beside. Every process gets an environment built from nothing (never a copy of the caller's):
HOME, every XDG_* folder, SB_RUN_DIR, SB_BUS_SOCKET and SB_STATE_DIR inside one short `mktemp -d` folder; no HC_* variable (with
HC_TERMINAL_SOCKET the server's `hc connect` would talk to the live core); a PATH of a private folder plus /usr/bin:/bin, where every
`swarmbox-*` program is a fake that exits 127, and every SWARMBOX_TEST_*_BIN the server reads names that fake (or the worktree's own
stdlib script for the usage ledger). The trap this guards against: a stack that changes only XDG_* still reaches the LIVE sysop through
the default bus socket /tmp/swarmbox/bus.sock and the `swarmbox-sysop` shim on PATH.

    stack = StudioStack(tabs=("alpha", "beta"))
    stack.start()               # raises StackError when a step fails; stop() is safe at any point
    page = stack.browser.new_page(); page.navigate(stack.url + "/")
    stack.stop()                # kills by PID, `hc server stop`, then checks nothing with the folder in its environ survives

Chromium speaks CDP over --remote-debugging-pipe (fds 3 and 4): no debugging port, no websocket library. Standard library only.
`missing()` names what the machine lacks (hc, node, chromium, the Studio's node_modules) for a skip message.
"""
import base64
import fcntl
import json
import os
import random
import shutil
import signal
import subprocess
import tempfile
import threading
import time
import urllib.request

from helpers import reserve_port  # (a sibling module: the tests put this folder on sys.path)

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
WEB_SRC = os.path.join(ROOT, "container", "web", "herdr")
SCRIPTS = os.path.join(ROOT, "container", "scripts")
# Where the image installs the Web Studio with its node_modules, fonts and vendor files (the worktree has only the sources)
INSTALLED_WEB = "/usr/local/share/swarmbox/herdr-web"
LIVE_RUN_DIR = "/tmp/swarmbox"
CHROMIUM_NAMES = ("chromium", "chromium-browser", "google-chrome", "google-chrome-stable")
# The programs that the core and the Studio run by name, first on PATH in the stack: the worktree's own, on the stack's folders, and the
# fake (exit 127, as in a box without them) for the others
OWN_PROGRAMS = ("swarmbox-usage", "swarmbox-box", "swarmbox-agent-auth", "swarmbox-mcp", "swarmbox-browser", "swarmbox-tabs")
FAKED_PROGRAMS = ("swarmbox-sysop", "swarmbox-bus", "swarmbox-addon", "swarmbox-stack", "swarmbox-previews",
                  "swarmbox-models", "swarmbox-worktree", "swarmbox-voice", "swarmbox-podman", "swarmbox-web", "swarmbox-chat")
FAKED_BIN_VARS = ("SWARMBOX_TEST_SYSOP_BIN", "SWARMBOX_TEST_ADDON_BIN", "SWARMBOX_TEST_STACK_BIN",
                  "SWARMBOX_TEST_PREVIEW_BIN", "SWARMBOX_TEST_TABS_BIN", "SWARMBOX_TEST_WORKTREE_BIN", "SWARMBOX_TEST_CONTAINERS_BIN")


# What would tie a process to the live core: the caller's terminal, scope and socket (`hc` follows HC_TERMINAL_SOCKET first)
INHERITED_HC = ("HC_TERMINAL_SOCKET", "HC_SCOPE", "HC_TERMINAL_ID")


class StackError(RuntimeError):
    pass


def chromium_path():
    for name in CHROMIUM_NAMES:
        p = shutil.which(name)
        if p:
            return p
    return None


def web_modules_dir():
    """The folder holding node_modules, fonts and vendor for the worktree's server: the worktree's own after `npm ci`, else the image's."""
    for d in (WEB_SRC, INSTALLED_WEB):
        if os.path.isdir(os.path.join(d, "node_modules", "ws")):
            return d
    return None


def missing():
    """What this machine lacks to run the stack, as one message, or None."""
    if not os.path.isdir("/proc/self"):
        return "needs Linux /proc (the stack is checked through /proc/<pid>/environ)"
    lacks = [n for n, ok in (("hc (herdr-core)", shutil.which("hc")), ("node", shutil.which("node")), ("chromium", chromium_path())) if not ok]
    if lacks:
        return "needs %s on PATH" % ", ".join(lacks)
    if not web_modules_dir():
        return "needs the Web Studio's node_modules (npm ci in container/web/herdr, or the image's %s)" % INSTALLED_WEB
    return None


def short_tmpdir():
    """A new folder with a short path: herdr-core's socket path ($XDG_RUNTIME_DIR/herdr-core/default.sock) must stay under 107 bytes."""
    base = tempfile.gettempdir()
    if len(base) > 40:
        base = "/tmp"
    return tempfile.mkdtemp(prefix="sb-st-", dir=base)


def read_environ(pid):
    """The environment of a process as a dict, or None once it is gone (or not ours to read)."""
    try:
        with open("/proc/%d/environ" % pid, "rb") as f:
            raw = f.read()
    except OSError:
        return None
    env = {}
    for item in raw.split(b"\0"):
        k, sep, v = item.partition(b"=")
        if sep:
            env[k.decode("utf-8", "replace")] = v.decode("utf-8", "replace")
    return env


def _alive(pid):
    try:
        with open("/proc/%d/stat" % pid) as f:
            return f.read().rsplit(")", 1)[1].split()[0] != "Z"   # a zombie is gone (the runner's units are subreapers)
    except (OSError, IndexError):
        return False


def pids_with(marker):
    """The live processes whose environment names `marker` (the stack folder): found by /proc, never by name."""
    marker_b = marker.encode()
    out = []
    for name in os.listdir("/proc"):
        if not name.isdigit() or int(name) == os.getpid():
            continue
        try:
            with open("/proc/%s/environ" % name, "rb") as f:
                if marker_b in f.read() and _alive(int(name)):
                    out.append(int(name))
        except OSError:
            continue
    return out


def wait_until(fn, seconds, step=0.05):
    end = time.monotonic() + seconds
    while True:
        v = fn()
        if v:
            return v
        if time.monotonic() >= end:
            return v
        time.sleep(step)


class StudioStack:
    def __init__(self, tabs=("alpha", "beta"), real_worktree=False, shared_browser=False, hover=False, browser_args=(), chat=False):
        """real_worktree: run the worktree's own swarmbox-worktree.py (by python3, on the stack's SB_DATA_DIR) in place of the fake, for
        tests that drive real git worktrees; off by default.
        shared_browser: run the worktree's own swarmbox-browser.py, in shared mode on a free port of 127.0.0.1 (self.browser_port),
        with the real Chromium, for the Browser page's tests; stopped with the stack. Off by default: the same script in isolated mode,
        on a free port, with a fake Chromium.
        hover: the stack's Chromium has a mouse that hovers, so that the page's (hover: hover) rules apply (headless Chromium has
        none).
        chat: the engine of the Chat runs in the stack, with the fake agent `demo` of tests/support/chat (off by default, as in a box).
        The core and the bots service run in every stack, as in a box; start_sysop() starts the real engine of the Sysop beside them, with
        the scripted brain of tests/support/fixtures/sysop.
        browser_args: more flags for that Chromium (a fake microphone, for instance)."""
        self.tabs = tuple(tabs)
        self.real_worktree = bool(real_worktree)
        self.shared_browser = bool(shared_browser)
        self.hover = bool(hover)
        self.browser_args = tuple(browser_args)
        self.chat = bool(chat)
        self.engine = None
        self.services = {}
        self.browser_port = None
        self.dir = None
        self.env = None
        self.url = None
        self.server = None
        self.browser = None
        self.core_pid = None
        self._hc_started = False

    # --- the environment -------------------------------------------------------------------------------------------------------

    def _make_env(self):
        d = self.dir
        dirs = {k: os.path.join(d, v) for k, v in (("HOME", "home"), ("XDG_CONFIG_HOME", "config"), ("XDG_DATA_HOME", "data"),
                                                   ("XDG_STATE_HOME", "state"), ("XDG_CACHE_HOME", "cache"),
                                                   ("XDG_RUNTIME_DIR", "rt"), ("SB_RUN_DIR", "run"))}
        for p in list(dirs.values()) + [os.path.join(d, "bin"), os.path.join(d, "work")]:
            os.makedirs(p, mode=0o700, exist_ok=True)
        bindir = os.path.join(d, "bin")
        fake = os.path.join(bindir, "sb-fake")
        with open(fake, "w") as f:
            f.write("#!/bin/sh\n# the stack's stand-in for every swarmbox-* program: it does nothing and says so\n"
                    "echo \"$(basename \"$0\"): not in this test stack\" >&2\nexit 127\n")
        os.chmod(fake, 0o755)
        for name in OWN_PROGRAMS:
            self._program(bindir, name)
        for name in FAKED_PROGRAMS:
            os.symlink(fake, os.path.join(bindir, name))
        for name in ("hc", "herdr-core", "node"):
            real = shutil.which(name)
            if real:
                os.symlink(os.path.realpath(real), os.path.join(bindir, name))
        env = dict(dirs)
        env.update({
            "PATH": bindir + ":/usr/bin:/bin",
            "LANG": "C.UTF-8",
            "TERM": "xterm-256color",
            "SHELL": "/bin/bash",
            "SB_BUS_SOCKET": os.path.join(dirs["SB_RUN_DIR"], "bus.sock"),
            "SB_STATE_DIR": os.path.join(dirs["XDG_STATE_HOME"], "swarmbox"),   # the Studio derives its state folder from XDG_STATE_HOME
            "SWARMBOX_TEST_RUN_DIR": dirs["SB_RUN_DIR"],
            # the worktree's box status with no warden: the host folder and the image's ORIGIN are the stack's (and absent)
            "SWARMBOX_HOST_DIR": os.path.join(d, "host"),
            "SWARMBOX_ORIGIN_FILE": os.path.join(d, "ORIGIN"),
            "SWARMBOX_BOX_PODMAN": fake,
            "SWARMBOX_BOX_GIT": fake,
            "SWARMBOX_NAME": "swarmbox-test-studio",
            "SWARMBOX_CHAT_ENABLED": "1" if self.chat else "0",
            # the worktree's addons: with --preserve-symlinks the server looks for them beside the stack's web folder
            "SWARMBOX_TEST_IMAGE_ADDONS": os.path.join(ROOT, "container", "addons"),
        })
        for var in FAKED_BIN_VARS:
            env[var] = fake
        # The worktree's swarmbox-browser, always on the stack's own settings and a free port (never 9222, where a box runs its
        # browser): isolated and not running unless shared_browser, so Settings > Browser has a state to show; Chromium is the
        # fake then, so nothing real can start.
        env["SWARMBOX_TEST_CHROMIUM"] = chromium_path() if self.shared_browser else fake
        port, hold = reserve_port()
        hold.close()
        if self.shared_browser:
            self.browser_port = port
        cfg = os.path.join(dirs["XDG_CONFIG_HOME"], "swarmbox")
        os.makedirs(cfg, exist_ok=True)
        with open(os.path.join(cfg, "browser.json"), "w") as f:
            json.dump({"mode": "shared" if self.shared_browser else "isolated", "idleMinutes": 10, "port": port}, f)
        if self.real_worktree:
            os.unlink(os.path.join(bindir, "swarmbox-worktree"))
            env["SWARMBOX_TEST_WORKTREE_BIN"] = self._program(bindir, "swarmbox-worktree")
            env["SB_DATA_DIR"] = os.path.join(dirs["XDG_DATA_HOME"], "swarmbox")   # where the script keeps its worktrees
        return env

    @staticmethod
    def _program(bindir, name):
        """The worktree's own program under its name in the box, by python3 (the repository does not keep its mode; the image sets it)."""
        w = os.path.join(bindir, name)
        with open(w, "w") as f:
            f.write("#!/bin/sh\nexec python3 %s \"$@\"\n" % os.path.join(SCRIPTS, name + ".py"))
        os.chmod(w, 0o755)
        return w

    def check_isolated(self, env, what):
        """Raise unless `env` (a process's environment) keeps the stack's folders and never names the live box's run folder."""
        d = self.dir + "/"
        problems = []
        for k in ("HOME", "XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_STATE_HOME", "XDG_RUNTIME_DIR", "SB_RUN_DIR", "SB_BUS_SOCKET",
                  "SB_STATE_DIR"):
            if not (env.get(k) or "").startswith(d):
                problems.append("%s=%r is outside the stack" % (k, env.get(k)))
        # the client's link to a core (herdr-core sets its own HC_RUNTIME in the core, inside the stack)
        problems += ["%s is set" % k for k in INHERITED_HC if k in env]
        problems += ["%s=%r is outside the stack" % (k, v) for k, v in env.items() if k.startswith("HC_") and v.startswith("/")
                     and not v.startswith(d)]
        problems += ["%s names %s" % (k, LIVE_RUN_DIR) for k, v in env.items() if LIVE_RUN_DIR in v]
        sysop = env.get("SWARMBOX_TEST_SYSOP_BIN", "")
        if not sysop.startswith(d):
            problems.append("SWARMBOX_TEST_SYSOP_BIN=%r is not the stack's fake" % sysop)
        if problems:
            raise StackError("%s is not isolated: %s" % (what, "; ".join(problems)))

    # --- start -----------------------------------------------------------------------------------------------------------------

    def _hc(self, *args, timeout=20):
        return subprocess.run(["hc"] + list(args), env=self.env, cwd=self.dir, stdin=subprocess.DEVNULL,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=timeout)

    def _start_core(self):
        r = self._hc("server", "start")
        self._hc_started = True
        if r.returncode != 0:
            raise StackError("hc server start failed: %s" % r.stderr.decode("utf-8", "replace").strip())
        r = self._hc("server", "status", "--json")
        try:
            self.core_pid = int(json.loads(r.stdout.decode())["pid"])
        except (ValueError, KeyError, TypeError):
            raise StackError("hc server status gave no pid: %r" % r.stdout[:200])
        env = read_environ(self.core_pid)
        if env is None or env.get("XDG_RUNTIME_DIR") != self.env["XDG_RUNTIME_DIR"]:
            raise StackError("herdr-core pid %d is not the stack's own core (its XDG_RUNTIME_DIR is %r)"
                             % (self.core_pid, (env or {}).get("XDG_RUNTIME_DIR")))
        self.check_isolated(env, "herdr-core")
        for name in self.tabs:
            r = self._hc("run", "--bg", "--no-parent", "--json", "--name", name, "--cwd", os.path.join(self.dir, "work"),
                         "--", "bash", "--noprofile", "--norc")
            if r.returncode != 0:
                raise StackError("hc run %s failed: %s" % (name, r.stderr.decode("utf-8", "replace").strip()))

    def _web_dir(self):
        """A folder of links: the worktree's .mjs and public, the installed node_modules, fonts and vendor (server.mjs resolves its
        files from its own folder, hence --preserve-symlinks-main)."""
        web = os.path.join(self.dir, "web")
        os.makedirs(web)
        for name in os.listdir(WEB_SRC):
            if name.endswith(".mjs") or name in ("public", "package.json", "chat"):
                os.symlink(os.path.join(WEB_SRC, name), os.path.join(web, name))
        mods = web_modules_dir()
        for name in ("node_modules", "fonts", "vendor"):
            src = os.path.join(mods, name)
            if os.path.exists(src) and not os.path.exists(os.path.join(web, name)):
                os.symlink(src, os.path.join(web, name))
        return web

    def _start_server(self):
        """The Studio on its socket, and the gateway on the port the browser opens, as in a box."""
        web = self._web_dir()
        self._server_log = open(os.path.join(self.dir, "server.log"), "wb")
        # --lite-mode as the box runs it (mux/herdr.sh): no WebAssembly, so a server-side fetch fails here as it does there
        self.server = subprocess.Popen(
            ["node", "--lite-mode", "--preserve-symlinks", "--preserve-symlinks-main", os.path.join(web, "server.mjs"), "--socket",
             os.path.join(self.env["SB_RUN_DIR"], "studio", "studio.sock")], env=self.env, cwd=web, stdin=subprocess.DEVNULL, stdout=self._server_log,
            stderr=subprocess.STDOUT)
        env = wait_until(lambda: read_environ(self.server.pid), 5)
        self.check_isolated(env or {}, "the Web Studio server")
        # held until the gateway listens (it binds it with SO_REUSEADDR, as Node does): a port picked and closed can be taken first
        port, hold = reserve_port()
        self.url = "http://127.0.0.1:%d" % port
        try:
            self._block("gateway", dict(self.env, SWARMBOX_TEST_WEB_PORT=str(port), SWARMBOX_TEST_WEB_IFACE="127.0.0.1"), "gateway.sock")
        finally:
            hold.close()

        def up():
            if self.server.poll() is not None:
                raise StackError("the Web Studio exited (%s): %s" % (self.server.returncode, self.server_log()[-2000:]))
            try:
                with urllib.request.urlopen(self.url + "/", timeout=2) as r:
                    return r.status == 200
            except OSError:
                return False
        if not wait_until(up, 20, 0.1):
            raise StackError("the Web Studio did not answer on %s: %s" % (self.url, self.server_log()[-2000:]))

    def freeze(self):
        """The box answers nothing, as one that is suspended: what it was asked waits until thaw()."""
        for p in (self.services["gateway"], self.server):
            os.kill(p.pid, signal.SIGSTOP)

    def thaw(self):
        for p in (self.server, self.services["gateway"]):
            os.kill(p.pid, signal.SIGCONT)

    def start_engine(self):
        """The worktree's chat engine on the stack's folders: `demo` beside the worktree's own addons, so the page knows it."""
        addons = os.path.join(self.dir, "addons")
        if not os.path.isdir(addons):
            os.makedirs(addons)
            for name in os.listdir(os.path.join(ROOT, "container", "addons")):
                os.symlink(os.path.join(ROOT, "container", "addons", name), os.path.join(addons, name))
        self.env.update(WORLD=self.dir, SWARMBOX_TEST_IMAGE_ADDONS=addons, SWARMBOX_TEST_IMAGE_STATE=os.path.join(self.dir, "opt"),
                        SWARMBOX_TEST_USER_ADDONS=os.path.join(self.dir, "none"), SWARMBOX_TEST_CHAT_TERM_MS="50", SWARMBOX_TEST_CHAT_KILL_MS="1000")
        self.engine = subprocess.Popen(["node", os.path.join(ROOT, "tests", "support", "chat", "serve.mjs")], env=self.env, cwd=self.dir,
                                       stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        if self.engine.stdout.readline().strip() != b"ready":
            raise StackError("the chat engine did not start: %s" % self.engine.stdout.read()[-2000:])

    def kill_engine(self):
        """The chat engine dies as in a crash; start_engine() is what the box's supervisor does next."""
        self.engine.kill()
        self.engine.wait(5)
        self.engine.stdin.close()
        self.engine.stdout.close()
        self.engine = None

    def _service(self, name, args, env):
        with open(os.path.join(self.dir, name + ".log"), "ab") as log:
            self.services[name] = subprocess.Popen(args, env=env, cwd=self.dir, stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT)

    def _block(self, name, env, sock):
        """A service of the box with an API of its own, as its launcher runs it."""
        self._service(name, ["node", "--lite-mode", os.path.join(ROOT, "container", name, "main.mjs")], env)
        sock = os.path.join(self.env["SB_RUN_DIR"], name, sock)
        if not wait_until(lambda: os.path.exists(sock) or self.services[name].poll() is not None, 15) or self.services[name].poll() is not None:
            with open(os.path.join(self.dir, name + ".log")) as f:
                raise StackError("the service %s did not start: %s" % (name, f.read()[-2000:]))

    def start_box(self):
        """The worktree's core of the box (`swarmbox-core`)."""
        self._block("core", self.env, "box.sock")

    def start_bots(self, definitions=None):
        """The worktree's bots service. definitions: a folder with one folder for each bot, in place of the ones of the box."""
        self._block("bots", dict(self.env, **({"SWARMBOX_TEST_BOTS_DEFINITIONS": definitions} if definitions else {})), "bots.sock")

    def call(self, method, where, body=None, timeout=30):
        """What a page asks at the Studio's address, with its origin: the JSON of the answer."""
        if body is not None and where.startswith(("/box/", "/bots/", "/gateway/")):
            body = {"request": {"id": "req_" + "".join(random.choices("0123456789ABCDEFGHJKMNPQRSTVWXYZ", k=16)),
                                "author": {"client": "studio", "device": None, "actor": None}}, **body}
        req = urllib.request.Request(self.url + where, method=method, data=None if body is None else json.dumps(body).encode(),
                                     headers={"Content-Type": "application/json", "Origin": self.url})
        with urllib.request.urlopen(req, timeout=timeout) as r:
            raw = r.read()
        return json.loads(raw) if raw else {}

    def group(self, name):
        """How a group of the administration is, from the core."""
        return self.call("GET", "/box/v1/" + name)["state"]

    def act(self, name, action, target=None, **args):
        return self.call("POST", "/box/v1/%s/actions" % name, {"action": action, "target": target, "args": args})

    def start_sysop(self, **env):
        """The worktree's engine of the Sysop, as installed, whose brain is the scripted `claude`: `script` says what it does."""
        lib = os.path.join(ROOT, "container", "addons", "sysop", "lib")
        fakes = os.path.join(ROOT, "tests", "support", "fixtures", "sysop", "bin")
        self.brain_script = os.path.join(self.dir, "brain.json")
        env = dict(self.env, PATH=fakes + ":" + self.env["PATH"], PYTHONPATH=lib + ":" + SCRIPTS, PYTHONDONTWRITEBYTECODE="1", SWARMBOX_AGENT="claude", CLAUDE_CODE_OAUTH_TOKEN="fake",
                   SWARMBOX_MUX="none", SWARMBOX_TEST_ENCLOSE_DIRS=self.dir, SWARMBOX_TEST_FAKE_CLAUDE_SCRIPT=self.brain_script,
                   SWARMBOX_SYSOP_PRESEED="0", SWARMBOX_SYSOP_COUNTDOWN="0", SWARMBOX_SYSOP_AUTOCONTEXT="0", SWARMBOX_SYSOP_AUTONAME="0", **env)
        record = os.path.join(self.env["XDG_DATA_HOME"], "swarmbox", "addons", "sysop", "current")
        os.makedirs(record, exist_ok=True)
        open(os.path.join(record, ".swarmbox-env"), "w").close()
        self._service("sysop", ["python3", "-m", "swarmbox_sysop", "serve", "--log"], env)
        sock = os.path.join(self.env["SB_RUN_DIR"], "sysop", "control.sock")
        if not wait_until(lambda: os.path.exists(sock) or self.services["sysop"].poll() is not None, 15) or self.services["sysop"].poll() is not None:
            with open(os.path.join(self.dir, "sysop.log")) as f:
                raise StackError("the engine of the Sysop did not start: %s" % f.read()[-2000:])

    def script(self, *steps):
        with open(self.brain_script, "w") as f:
            json.dump(list(steps), f)

    def end(self, name, kill=False):
        """One of the services ends: asked to, or as in a crash."""
        p = self.services.pop(name)
        if p.poll() is None:
            (p.kill if kill else p.terminate)()
            try:
                p.wait(10)
            except subprocess.TimeoutExpired:
                p.kill()
                p.wait(5)

    def server_log(self):
        try:
            with open(os.path.join(self.dir, "server.log"), "rb") as f:
                return f.read().decode("utf-8", "replace")
        except OSError:
            return ""

    def start(self):
        """Start the core, its tabs, the server and the browser; when a step raises, stop what the earlier ones started (the core,
        its holder, a tab's shell) before the error goes on, so a failed start leaves nothing behind for its caller to stop."""
        self.dir = short_tmpdir()
        try:
            self.env = self._make_env()
            self.check_isolated(self.env, "the stack environment")
            self._start_core()
            if self.chat:
                self.start_engine()
            self.start_box()
            self.start_bots()
            self._start_server()
            self.browser = Browser(self.env, os.path.join(self.dir, "chromium"), cwd=self.dir, hover=self.hover, extra_args=self.browser_args)
        except BaseException:
            try:
                self.stop()
            except StackError:   # the error of the step that failed is the one to report
                pass
            raise
        return self

    # --- stop ------------------------------------------------------------------------------------------------------------------

    def stop(self):
        """End everything by PID, stop the core, and raise StackError if a process of the stack survives (after killing it)."""
        if self.dir is None:
            return
        if self.browser is not None:
            self.browser.close()
            self.browser = None
        if self.shared_browser and self.env:
            try:
                subprocess.run([os.path.join(self.dir, "bin", "swarmbox-browser"), "stop"], env=self.env, cwd=self.dir, stdin=subprocess.DEVNULL,
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=20)
            except (OSError, subprocess.TimeoutExpired):
                pass   # whatever is left is the stack's by its environ, and ends below
        if self.server is not None:
            if self.server.poll() is None:
                self.server.terminate()
                try:
                    self.server.wait(5)
                except subprocess.TimeoutExpired:
                    self.server.kill()
                    self.server.wait(5)
            self._server_log.close()
            self.server = None
        for name in list(self.services)[::-1]:
            self.end(name)
        if self.engine is not None:
            self.engine.stdin.close()
            try:
                self.engine.wait(5)
            except subprocess.TimeoutExpired:
                self.engine.kill()
                self.engine.wait(5)
            self.engine.stdout.close()
            self.engine = None
        if self._hc_started:
            try:
                self._hc("server", "stop", timeout=15)
            except subprocess.TimeoutExpired:
                pass
        # `hc server stop` can leave the stack's core (serve, hold) behind: those are ours by their environ, never the live core
        if not wait_until(lambda: not pids_with(self.dir), 5):
            for pid in pids_with(self.dir):
                try:
                    os.kill(pid, signal.SIGKILL)
                except OSError:
                    pass
            wait_until(lambda: not pids_with(self.dir), 5)
        stuck = pids_with(self.dir)
        shutil.rmtree(self.dir, ignore_errors=True)
        self.dir = None
        if stuck:
            raise StackError("processes of the stack outlived it: %s" % stuck)


# --- CDP over a pipe -------------------------------------------------------------------------------------------------------------

class Browser:
    """One headless Chromium, driven over --remote-debugging-pipe. Pages share it; each has its own CDP session."""

    def __init__(self, env, profile, cwd=None, hover=False, extra_args=()):
        os.makedirs(profile, exist_ok=True)
        to_chrome_r, self._w = os.pipe()
        self._r, from_chrome_w = os.pipe()
        # Chromium reads commands from fd 3 and writes answers to fd 4. The child's ends go above fd 9 first, so that dup2 onto 3
        # and 4 never overwrites one of them; every other fd of Python is close-on-exec, so close_fds stays off (it would run
        # after preexec_fn and close 3 and 4).
        to_chrome_r, from_chrome_w = [self._high(fd) for fd in (to_chrome_r, from_chrome_w)]

        def wire():
            os.dup2(to_chrome_r, 3)
            os.dup2(from_chrome_w, 4)
        args = [chromium_path(), "--headless=new", "--remote-debugging-pipe", "--user-data-dir=" + profile, "--no-first-run",
                "--no-default-browser-check", "--no-sandbox", "--disable-gpu", "--disable-dev-shm-usage", "--disable-extensions",
                "--disable-background-networking", "--disable-component-update", "--disable-sync", "--mute-audio",
                "--host-resolver-rules=MAP * ~NOTFOUND , EXCLUDE 127.0.0.1", "about:blank"]
        args[-1:-1] = list(extra_args)
        if hover:
            # a fine pointer that hovers (Blink's settings: CDP cannot emulate the hover media feature)
            args.insert(-1, "--blink-settings=primaryHoverType=2,availableHoverTypes=2,primaryPointerType=4,availablePointerTypes=4")
        self._log = open(os.path.join(os.path.dirname(profile), "chromium.log"), "wb")
        self.proc = subprocess.Popen(args, env=env, cwd=cwd, stdin=subprocess.DEVNULL, stdout=self._log, stderr=subprocess.STDOUT,
                                     preexec_fn=wire, close_fds=False, start_new_session=True)
        os.close(to_chrome_r)
        os.close(from_chrome_w)
        self._next = 0
        self._lock = threading.Lock()
        self._cond = threading.Condition()
        self._answers = {}
        self._handlers = {}   # sessionId -> fn(method, params)
        self._closed = False
        self._reader = threading.Thread(target=self._read, daemon=True)
        self._reader.start()

    @staticmethod
    def _high(fd):
        new = fcntl.fcntl(fd, fcntl.F_DUPFD_CLOEXEC, 10)
        os.close(fd)
        return new

    def _read(self):
        buf = b""
        while True:
            try:
                chunk = os.read(self._r, 65536)
            except OSError:
                chunk = b""
            if not chunk:
                break
            buf += chunk
            while b"\0" in buf:
                raw, buf = buf.split(b"\0", 1)
                try:
                    msg = json.loads(raw.decode("utf-8"))
                except ValueError:
                    continue
                if "id" in msg:
                    with self._cond:
                        self._answers[msg["id"]] = msg
                        self._cond.notify_all()
                else:
                    fn = self._handlers.get(msg.get("sessionId"))
                    if fn:
                        fn(msg.get("method"), msg.get("params") or {})
        with self._cond:
            self._closed = True
            self._cond.notify_all()

    def send(self, method, params=None, session=None, timeout=15):
        with self._lock:
            self._next += 1
            mid = self._next
        msg = {"id": mid, "method": method, "params": params or {}}
        if session:
            msg["sessionId"] = session
        data = json.dumps(msg).encode() + b"\0"
        with self._lock:
            os.write(self._w, data)
        with self._cond:
            ok = self._cond.wait_for(lambda: mid in self._answers or self._closed, timeout)
            ans = self._answers.pop(mid, None)
        if not ok or ans is None:
            raise StackError("CDP %s: no answer from chromium in %ss" % (method, timeout))
        if "error" in ans:
            raise StackError("CDP %s: %s" % (method, ans["error"].get("message")))
        return ans.get("result") or {}

    def new_page(self, width=1280, height=860, mobile=False):
        target = self.send("Target.createTarget", {"url": "about:blank"})["targetId"]
        session = self.send("Target.attachToTarget", {"targetId": target, "flatten": True})["sessionId"]
        return Page(self, target, session, width, height, mobile)

    def close(self):
        if self.proc.poll() is None:
            try:
                self.send("Browser.close", timeout=3)
            except (StackError, OSError):
                pass
            try:
                self.proc.wait(5)
            except subprocess.TimeoutExpired:
                try:
                    os.killpg(self.proc.pid, signal.SIGKILL)   # its own session (start_new_session): the helpers go with it
                except OSError:
                    pass
                self.proc.wait(5)
        for fd in (self._w, self._r):
            try:
                os.close(fd)
            except OSError:
                pass
        self._reader.join(2)
        self._log.close()


# What a page counts as an error: an uncaught exception, console.error/assert, or an error entry of the browser's log
# (a request that failed, a CSP or mixed-content refusal).
class Page:
    KEYS = {"k": ("KeyK", 75), "v": ("KeyV", 86), "u": ("KeyU", 85), "p": ("KeyP", 80), "Escape": ("Escape", 27), "Tab": ("Tab", 9), "Enter": ("Enter", 13),
            "ArrowDown": ("ArrowDown", 40), "ArrowUp": ("ArrowUp", 38), "PageUp": ("PageUp", 33), "Home": ("Home", 36), "End": ("End", 35)}
    MODS = {"alt": 1, "ctrl": 2, "meta": 4, "shift": 8}

    def __init__(self, browser, target, session, width, height, mobile):
        self.browser = browser
        self.target = target
        self.session = session
        self.errors = []
        self._loaded = threading.Event()
        browser._handlers[session] = self._event
        for domain in ("Page", "Runtime", "Log"):
            self.send(domain + ".enable")
        self.resize(width, height, mobile)

    def send(self, method, params=None, timeout=15):
        return self.browser.send(method, params, session=self.session, timeout=timeout)

    def _event(self, method, params):
        if method == "Runtime.exceptionThrown":
            d = params.get("exceptionDetails") or {}
            exc = d.get("exception") or {}
            self.errors.append("uncaught: %s (%s:%s)" % (exc.get("description") or d.get("text"), d.get("url", ""), d.get("lineNumber")))
        elif method == "Runtime.consoleAPICalled" and params.get("type") in ("error", "assert"):
            text = " ".join(str(a.get("value", a.get("description", ""))) for a in params.get("args") or [])
            self.errors.append("console.%s: %s" % (params.get("type"), text))
        elif method == "Log.entryAdded":
            e = params.get("entry") or {}
            if e.get("level") == "error":
                self.errors.append("log: %s %s" % (e.get("text"), e.get("url", "")))
        elif method == "Page.loadEventFired":
            self._loaded.set()

    def resize(self, width, height, mobile=False):
        self.send("Emulation.setDeviceMetricsOverride", {"width": width, "height": height, "deviceScaleFactor": 1, "mobile": mobile})
        self.send("Emulation.setTouchEmulationEnabled", {"enabled": bool(mobile), "maxTouchPoints": 5 if mobile else 1})

    def add_init_script(self, source):
        self.send("Page.addScriptToEvaluateOnNewDocument", {"source": source})

    def navigate(self, url, timeout=20):
        self._loaded.clear()
        r = self.send("Page.navigate", {"url": url})
        if r.get("errorText"):
            raise StackError("navigate %s: %s" % (url, r["errorText"]))
        if not self._loaded.wait(timeout):
            raise StackError("navigate %s: no load event in %ss" % (url, timeout))

    def eval(self, expr, timeout=15):
        r = self.send("Runtime.evaluate", {"expression": expr, "returnByValue": True, "awaitPromise": True}, timeout=timeout)
        if r.get("exceptionDetails"):
            d = r["exceptionDetails"]
            raise StackError("eval %r: %s" % (expr[:80], (d.get("exception") or {}).get("description") or d.get("text")))
        return (r.get("result") or {}).get("value")

    def wait_for(self, expr, seconds=10, what=None):
        """Poll a JS expression until it is truthy; its last value is returned, StackError when it never was."""
        last = [None]

        def probe():
            last[0] = self.eval(expr)
            return last[0]
        if not wait_until(probe, seconds, 0.1):
            raise StackError("timed out waiting for %s (last: %r)" % (what or expr, last[0]))
        return last[0]

    def key(self, key, *mods):
        code, vk = self.KEYS[key]
        m = sum(self.MODS[x] for x in mods)
        base = {"key": key, "code": code, "windowsVirtualKeyCode": vk, "nativeVirtualKeyCode": vk, "modifiers": m}
        # Enter types its character, so it activates the focused button as a person's would
        down = dict(base, type="keyDown", text="\r") if key == "Enter" else dict(base, type="rawKeyDown")
        self.send("Input.dispatchKeyEvent", down)
        self.send("Input.dispatchKeyEvent", dict(base, type="keyUp"))

    def screenshot(self, path):
        data = self.send("Page.captureScreenshot", {"format": "png"})["data"]
        with open(path, "wb") as f:
            f.write(base64.b64decode(data))
        return path

    def close(self):
        self.browser._handlers.pop(self.session, None)
        try:
            self.browser.send("Target.closeTarget", {"targetId": self.target}, timeout=5)
        except StackError:
            pass
