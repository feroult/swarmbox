"""An isolated Web Studio stack for browser tests: a private herdr-core, the worktree's services and pages, and a headless Chromium.

Nothing of it can reach the box it runs beside. Every process gets an environment built from nothing (never a copy of the caller's):
HOME, every XDG_* folder, SB_RUN_DIR and SB_STATE_DIR inside one short `mktemp -d` folder; no HC_* variable (with
HC_TERMINAL_SOCKET the core's `hc connect` would talk to the live core); a PATH of a private folder plus /usr/bin:/bin, where every
`swarmbox-*` program is a fake that exits 127, and every SWARMBOX_TEST_*_BIN the services read names that fake (or the worktree's own
stdlib script for the usage ledger). The trap this guards against: a stack that changes only XDG_* still reaches the LIVE sysop through
the default bus socket /tmp/swarmbox/bus.sock and the `swarmbox-sysop` shim on PATH.

    stack = StudioStack(tabs=("alpha", "beta"))
    stack.start()               # raises StackError when a step fails; stop() is safe at any point
    page = stack.browser.new_page(); page.navigate(stack.url + "/")
    stack.stop()                # kills by PID, `hc server stop`, then checks nothing with the folder in its environ survives

Chromium speaks CDP over --remote-debugging-pipe (fds 3 and 4): no debugging port, no websocket library. Standard library only.
`missing()` names what the machine lacks (hc, node, chromium, what the pages use that is not ours) for a skip message.
"""
import base64
import fcntl
import json
import os
import random
import shutil
import signal
import socket
import subprocess
import tempfile
import threading
import time
import urllib.error
import urllib.request

from helpers import reserve_port, WEB  # (a sibling module: the tests put this folder on sys.path)

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
PAGES = WEB
SCRIPTS = os.path.join(ROOT, "container", "scripts")
# xterm, Mermaid and the fonts, which the worktree does not have: the ones of a box, or of an image made from it
VENDOR = os.environ.get("SWARMBOX_TEST_STUDIO_VENDOR") or "/usr/local/share/swarmbox/studio/vendor"
LIVE_RUN_DIR = "/tmp/swarmbox"
CHROMIUM_NAMES = ("chromium", "chromium-browser", "google-chrome", "google-chrome-stable")
# The programs that the services run by name, first on PATH in the stack: the worktree's own, on the stack's folders, and the
# fake (exit 127, as in a box without them) for the others
OWN_PROGRAMS = ("swarmbox-usage", "swarmbox-box", "swarmbox-agent-auth", "swarmbox-mcp", "swarmbox-browser", "swarmbox-tabs", "swarmbox-agents", "swarmbox-state",
                "swarmbox-worktree")
FAKED_PROGRAMS = ("swarmbox-sysop", "swarmbox-addon", "swarmbox-stack", "swarmbox-previews",
                  "swarmbox-models", "swarmbox-voice", "swarmbox-podman", "swarmbox-chat")
FAKED_BIN_VARS = ("SWARMBOX_TEST_SYSOP_BIN", "SWARMBOX_TEST_ADDON_BIN", "SWARMBOX_TEST_TABS_BIN")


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


def missing():
    """What this machine lacks to run the stack, as one message, or None."""
    if not os.path.isdir("/proc/self"):
        return "needs Linux /proc (the stack is checked through /proc/<pid>/environ)"
    lacks = [n for n, ok in (("hc (herdr-core)", shutil.which("hc")), ("node", shutil.which("node")), ("chromium", chromium_path())) if not ok]
    if lacks:
        return "needs %s on PATH" % ", ".join(lacks)
    if not os.path.isfile(os.path.join(VENDOR, "xterm.js")):
        return "needs what the pages use that is not ours in %s (SWARMBOX_TEST_STUDIO_VENDOR names another folder)" % VENDOR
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


# How long an effect of a page may take before it is a failure. A runner of CI with three browsers is five times slower than a development
# box, and a wait ends with its effect: the seconds a test names are how long it usually takes, and only `strict` ones are a claim.
PATIENCE_S = 20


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
    def __init__(self, tabs=("alpha", "beta"), shared_browser=False, hover=False, browser_args=(), chat=False):
        """shared_browser: run the worktree's own swarmbox-browser.py, in shared mode on a free port of 127.0.0.1 (self.browser_port),
        with the real Chromium, for the Browser page's tests; stopped with the stack. Off by default: the same script in isolated mode,
        on a free port, with a fake Chromium.
        hover: the stack's Chromium has a mouse that hovers, so that the page's (hover: hover) rules apply (headless Chromium has
        none).
        chat: the engine of the Chat runs in the stack, with the fake agent `demo` of tests/support/chat (off by default, as in a box).
        The core and the bots service run in every stack, as in a box; start_sysop() starts the real engine of the Sysop beside them, with
        the scripted brain of tests/support/fixtures/sysop.
        browser_args: more flags for that Chromium (a fake microphone, for instance)."""
        self.tabs = tuple(tabs)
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
        # an agent that is there and says nothing: a terminal where none runs is a shell, whatever its label says
        with open(os.path.join(bindir, "claude"), "w") as f:
            f.write("#!/bin/sh\nstty -echo 2>/dev/null\nprintf '\\033]7501;state=idle:app=claude-code\\007'\nexec cat > /dev/null\n")
        os.chmod(os.path.join(bindir, "claude"), 0o755)
        with open(os.path.join(dirs["HOME"], ".bash_profile"), "w") as f:     # a login shell takes the PATH of the system
            f.write("export PATH=%s:/usr/bin:/bin\n" % bindir)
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
            "SB_STATE_DIR": os.path.join(dirs["XDG_STATE_HOME"], "swarmbox"),
            "SB_DATA_DIR": os.path.join(dirs["XDG_DATA_HOME"], "swarmbox"),   # with the worktrees
            "SWARMBOX_TEST_RUN_DIR": dirs["SB_RUN_DIR"],
            # the worktree's box status with no warden: the host folder and the image's ORIGIN are the stack's (and absent)
            "SWARMBOX_HOST_DIR": os.path.join(d, "host"),
            "SWARMBOX_ORIGIN_FILE": os.path.join(d, "ORIGIN"),
            "SWARMBOX_BOX_PODMAN": fake,
            "SWARMBOX_BOX_GIT": fake,
            "SWARMBOX_NAME": "swarmbox-test-studio",
            "SWARMBOX_CHAT_ENABLED": "1" if self.chat else "0",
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
        for k in ("HOME", "XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_STATE_HOME", "XDG_RUNTIME_DIR", "SB_RUN_DIR", 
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

    def _start_gateway(self):
        """The pages of the worktree, made as the image makes them but with their modules as they are, and the gateway that gives them."""
        pages = os.path.join(self.dir, "studio")
        r = subprocess.run(["node", os.path.join(PAGES, "build.mjs"), pages, "--plain", "--vendor", VENDOR], env=self.env, cwd=self.dir,
                           stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=60)
        if r.returncode != 0:
            raise StackError("the pages were not made: %s" % r.stdout.decode("utf-8", "replace")[-2000:])
        # held until the gateway listens (it binds it with SO_REUSEADDR, as Node does): a port picked and closed can be taken first
        port, hold = reserve_port()
        self.url = "http://127.0.0.1:%d" % port
        self.gateway_env = dict(self.env, SWARMBOX_TEST_WEB_PORT=str(port), SWARMBOX_TEST_WEB_IFACE="127.0.0.1", SWARMBOX_TEST_STUDIO=pages)
        try:
            self.start_gateway()
        finally:
            hold.close()

    def start_gateway(self):
        """The gateway, on the port the browser knows: again, after end("gateway")."""
        self._block("gateway", self.gateway_env, "gateway.sock")
        port = int(self.gateway_env["SWARMBOX_TEST_WEB_PORT"])

        def door():     # its port opens a moment after its socket
            with socket.socket() as s:
                return s.connect_ex(("127.0.0.1", port)) == 0
        if not wait_until(door, PATIENCE_S):
            raise StackError("the gateway does not listen on its port: %s" % self.health())
        self.check_isolated(read_environ(self.services["gateway"].pid) or {}, "the gateway")

    def health(self):
        """Which services are no longer there, with the end of their logs."""
        out = []
        for name, p in self.services.items():
            if p.poll() is not None:
                with open(os.path.join(self.dir, name + ".log"), errors="replace") as f:
                    out.append("%s ended with %s: %s" % (name, p.returncode, f.read()[-600:]))
        return "; ".join(out) or "all its services run"

    def freeze(self):
        """The box answers nothing, as one that is suspended: what it was asked waits until thaw()."""
        for name in ("gateway", "core"):
            os.kill(self.services[name].pid, signal.SIGSTOP)

    def thaw(self):
        for name in ("core", "gateway"):
            os.kill(self.services[name].pid, signal.SIGCONT)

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

    def screens(self):
        """What is open, as a list draws it: { tab, session, status, worktree... } of each."""
        return self.group("screens")["screens"]

    def session_at(self, tab):
        return next(s["session"] for s in self.screens() if s["tab"] == tab)

    def open(self, agent, cwd, apart=False, view="terminal", context=False, title=None, text=""):
        """A session of an agent, as a person begins one; `apart`: in a worktree of its own. What its screen says once it is there,
        in front of the person as the page puts it."""
        s = self.call("POST", "/box/v1/sessions", {
            "agent": agent, "view": view, "folder": {"root": "box", "path": cwd.lstrip("/")}, "worktree": {"base": None} if apart else None, "mode": None, "model": None,
            "title": title, "resume": None, "context": context, "keep": True, "message": {"text": text, "images": []} if text else None})["session"]["id"]
        at = self.there(s)
        self.act("screens", "focus", s, by="studio")
        return at

    def there(self, session):
        at = wait_until(lambda: next((s for s in self.screens() if s["session"] == session), None), 15)
        if not at:
            raise StackError("the session %s has no screen" % session)
        return at

    def do(self, tab, action, **more):
        """An action on the session at an address: close, park, resume..."""
        return self.call("POST", "/box/v1/sessions/%s/actions" % self.session_at(tab), dict(more, action=action))

    def say(self, tab, text):
        self.call("POST", "/box/v1/sessions/%s/messages" % self.session_at(tab), {"content": {"text": text, "images": []}, "when": "idle"})

    def layout(self):
        """The order of the agent list and its choices, as the box keeps them for every page."""
        return self.call("GET", "/box/v1/clients/kept?client=studio")["state"]["value"]

    def choose(self, collapsed=None, **prefs):
        """Another page of the person changes how the list behaves (and which projects are collapsed)."""
        for left in range(5, -1, -1):
            kept = self.call("GET", "/box/v1/clients/kept?client=studio")["state"]
            value = dict(kept["value"], prefs=dict(kept["value"]["prefs"], **prefs))
            if collapsed is not None:
                value["collapsed"] = collapsed
            try:
                return self.act("clients", "keep", "studio", revision=kept["revision"], value=value)
            except urllib.error.HTTPError as e:   # a page wrote it meanwhile
                if e.code != 409 or not left:
                    raise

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

    def start(self):
        """Start the terminals, the services, the pages and the browser; when a step raises, stop what the earlier ones started (the core,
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
            self._start_gateway()
            self.browser = Browser(self.env, os.path.join(self.dir, "chromium"), cwd=self.dir, hover=self.hover, extra_args=self.browser_args)
            self.browser.health = self.health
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

    @staticmethod
    def health():
        """The stack's word on its services, in the failures of a page (StudioStack.start)."""
        return "not known"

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
    KEYS = {"i": ("KeyI", 73), "k": ("KeyK", 75), "v": ("KeyV", 86), "u": ("KeyU", 85), "p": ("KeyP", 80), "Escape": ("Escape", 27), "Tab": ("Tab", 9), "Enter": ("Enter", 13),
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
            # two pages that write the order of the list at once: the one refused reads it and writes again (layout.js), but Chromium logs the 409
            again = "409 (Conflict)" in e.get("text", "") and e.get("url", "").endswith("/box/v1/clients/actions")
            if e.get("level") == "error" and not again:
                self.errors.append("log: %s %s" % (e.get("text"), e.get("url", "")))
        elif method == "Page.loadEventFired":
            self._loaded.set()

    def resize(self, width, height, mobile=False):
        self.send("Emulation.setDeviceMetricsOverride", {"width": width, "height": height, "deviceScaleFactor": 1, "mobile": mobile})
        self.send("Emulation.setTouchEmulationEnabled", {"enabled": bool(mobile), "maxTouchPoints": 5 if mobile else 1})

    def center(self, expr):
        """The middle of an element once it holds still: measured while its list slides, the pointer lands on what comes to be there."""
        return tuple(self.eval("""(async () => {
          const at = () => { const r = (%s).getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2]; };
          const frame = () => new Promise((ok) => { requestAnimationFrame(ok); setTimeout(ok, 200); });
          let was = at();
          for (let same = 0, n = 0; same < 2 && n < 120; n += 1) {
            await frame();
            const is = at();
            same = Math.hypot(is[0] - was[0], is[1] - was[1]) < 0.5 ? same + 1 : 0;
            was = is;
          }
          return was; })()""" % expr, timeout=40))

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

    # where the page is, for who reads a failure of a machine that is gone
    STORY = """(() => { const a = document.activeElement, c = document.getElementById('conn-card'), b = document.getElementById('b-stage');
      return { at: location.pathname, focus: a ? [a.tagName.toLowerCase(), a.id, String(a.className).slice(0, 60)].filter(Boolean).join('.') : null, seen: document.visibilityState,
        card: c?.dataset.state, browser: b?.dataset.view, panes: [...document.querySelectorAll('.term-pane')].map((p) => p.className),
        groups: document.querySelectorAll('.repo-group').length, rows: document.querySelectorAll('[data-row-for]').length, says: document.body.innerText.replace(/\\s+/g, ' ').slice(0, 300) }; })()"""

    def story(self):
        """What a failure says of the page and of the stack, with a picture in SWARMBOX_TEST_FAILED_SHOTS (the CI job keeps that folder)."""
        try:
            said = json.dumps(self.eval(self.STORY, timeout=5))
        except StackError as e:
            said = "the page does not answer: %s" % e
        folder = os.environ.get("SWARMBOX_TEST_FAILED_SHOTS")
        if folder:
            try:
                said += "; picture: " + self.screenshot(os.path.join(folder, "wait-%d-%d.png" % (os.getpid(), int(time.time() * 1000))))
            except (StackError, OSError) as e:
                said += "; no picture: %s" % e
        return "%s; errors of the page: %s; the stack: %s" % (said, self.errors[-3:], self.browser.health())

    def wait_for(self, expr, seconds=10, what=None, strict=False):
        """Poll a JS expression until it is truthy; its last value is returned, StackError when it never was. strict: `seconds` is what the
        test claims, and not only how long it waits (PATIENCE_S)."""
        last = [None]

        def probe():
            last[0] = self.eval(expr)
            return last[0]
        if not wait_until(probe, seconds if strict else max(seconds, PATIENCE_S), 0.1):
            raise StackError("timed out waiting for %s (last: %r)\n%s" % (what or expr, last[0], self.story()))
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
