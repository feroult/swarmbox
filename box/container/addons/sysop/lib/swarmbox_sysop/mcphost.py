"""The MCP server of a goal, as the service runs it, and how the model reaches it. The server is outside what shuts the model in: the model starts only a
proxy, which carries the protocol to the server's socket and comes back to it at each goal (mcpproxy.py)."""
import os
import signal
import subprocess
import sys
import threading

from . import events as eventsmod

BOX_ENV = ("HOME", "PATH", "SWARMBOX_TEST_CORE_SOCKET")
# what a program needs to run
BASE_ENV = ("PATH", "LANG", "LANGUAGE", "LC_ALL", "LC_CTYPE", "LC_MESSAGES", "TZ", "http_proxy", "https_proxy", "no_proxy", "all_proxy",
            "HTTP_PROXY", "HTTPS_PROXY", "NO_PROXY", "ALL_PROXY", "SSL_CERT_FILE", "SSL_CERT_DIR", "NODE_EXTRA_CA_CERTS", "REQUESTS_CA_BUNDLE")
SERVER = "sysop"
# what the model may call (mcpserver.Server.tools)
CALLS = ("box_state", "read_tab", "read_agent_activity", "read_file", "run", "input", "wait", "tab", "worktree", "say", "done",
         "answer", "schedule", "trigger", "note", "notify", "ask")


def proxy(socket_path, libdir):
    """The server as the profile of the model names it (box-v1, `profile`): the proxy, which gets nothing but the path of the library."""
    return {"name": SERVER, "command": sys.executable, "args": ["-B", "-m", "swarmbox_sysop", "mcp-proxy", socket_path],
            "env": {"PYTHONPATH": libdir, "PYTHONDONTWRITEBYTECODE": "1"}, "calls": list(CALLS)}


def server_env(ctx_path, paths, libdir, base=None):
    """The environment of the MCP server the service hosts: what it needs to ask the core as the service would, its context, the
    library. Not the brain's secrets: it never runs the brain's program."""
    base = os.environ if base is None else base
    env = {k: base[k] for k in BASE_ENV if base.get(k)}
    for k in BOX_ENV + ("SB_BUS_SOCKET", "XDG_RUNTIME_DIR", "XDG_STATE_HOME", "XDG_CONFIG_HOME", "XDG_DATA_HOME", "HC_SOCKET"):
        if base.get(k):
            env[k] = base[k]
    for k, v in base.items():
        if k.startswith(("SWARMBOX_", "SB_")):
            env[k] = v
    env.update({"PYTHONPATH": libdir, "PYTHONDONTWRITEBYTECODE": "1", "SWARMBOX_SYSOP_CONTEXT": ctx_path,
                "SB_RUN_DIR": os.path.dirname(paths.run), "SB_STATE_DIR": os.path.dirname(paths.state)})
    return env


class McpHost:
    """The goal's MCP server, run by the service: it listens on a private socket
    for the proxy of the model, and writes its events (events.py) on its standard output, which a thread here passes to the goal's EventLog.

    start() returns when the server listens (or raises McpHostError); stop() ends it (TERM, then KILL)."""

    def __init__(self, socket_path, env, events=None, log=None, popen=subprocess.Popen):
        self.socket_path, self.env, self.events = socket_path, env, events
        self.log = log or (lambda m: None)
        self.popen = popen
        self.proc = None
        self.thread = None
        self.ready = threading.Event()      # it listens, or it ended
        self.up = False

    def start(self, timeout=10.0):
        if len(self.socket_path.encode()) > 100:
            raise McpHostError("the socket path is too long for a unix socket (%d bytes): %s" % (len(self.socket_path.encode()), self.socket_path))
        self.proc = self.popen([sys.executable, "-B", "-m", "swarmbox_sysop", "mcp", "--socket", self.socket_path], stdin=subprocess.DEVNULL,
                               stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=self.env, close_fds=True, start_new_session=True,
                               preexec_fn=_deathsig_only)
        self.thread = threading.Thread(target=self._read, name="mcp-events", daemon=True)
        self.thread.start()
        said = self.ready.wait(timeout)
        if not self.up:
            self.stop()
            raise McpHostError("the MCP server ended before it listened" if said else "the MCP server did not start in %d s" % timeout)

    def _read(self):
        try:
            for raw in self.proc.stdout:
                line = raw.decode("utf-8", "replace").strip()
                if line == '{"type": "ready"}':
                    self.up = True
                    self.ready.set()
                    continue
                ev = eventsmod.mcp_event(line)
                if ev is not None and self.events is not None:
                    self.events.emit(ev[0], **ev[1])
        except (OSError, ValueError):
            pass
        self.ready.set()

    def stop(self):
        p = self.proc
        if p is None:
            return
        if p.poll() is None:
            try:
                os.killpg(p.pid, signal.SIGTERM)
            except (ProcessLookupError, PermissionError):
                pass
            try:
                p.wait(2)
            except subprocess.TimeoutExpired:
                try:
                    os.killpg(p.pid, signal.SIGKILL)
                except (ProcessLookupError, PermissionError):
                    pass
                p.wait(2)
        if self.thread is not None:
            self.thread.join(2)
        try:
            p.stdout.close()
        except (OSError, AttributeError):
            pass
        try:
            os.unlink(self.socket_path)
        except OSError:
            pass


class McpHostError(RuntimeError):
    pass


def _deathsig_only():
    try:
        import ctypes
        ctypes.CDLL(None, use_errno=True).prctl(1, signal.SIGTERM)
    except Exception:
        pass
