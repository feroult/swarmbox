"""The MCP server of a goal and the client of its tabs in this process: the real mcpserver.Server with no python process of its own at each goal (70 ms).
That the service starts it as a process, and what of the environment it gets, is in test_sysop_mcphost.py and test_sysop_mcp.py (StdioProcess)."""
import os
import socket
import threading
import time

import sysop_support  # noqa: F401  (the path of the library)
from swarmbox_sysop import mcphost, mcpserver, tabsclient
from swarmbox_sysop.agents import registry

_SLEEP = time.sleep


class InProcessTabs:
    """Fast in-process Tabs client backed directly by FakeTabs (no swarmbox-tabs/swarmbox-state subprocesses)."""

    def __init__(self, fake):
        self.fake = fake

    def _call(self, argv, stdin=""):
        out, rc = self.fake.call(argv, stdin)
        if isinstance(out, dict) and "err" in out:
            raise tabsclient.TabsError(str(out["err"]), str(out.get("msg", "")))
        if rc != 0:
            raise tabsclient.TabsError("tabs_protocol", "fake tabs exited %d" % rc)
        return out

    def box_state(self, section="workspace"):
        tabs = self.list_tabs()
        active = next((t["tab"] for t in tabs if t.get("active")), tabs[0]["tab"] if tabs else None)
        return {"schema": 2, "active": active, "folders": [], "shells": tabs, "parked": [], "installed_agents": []}

    def list_tabs(self):
        return self._call(["list"])

    def screen(self, tab, lines=None):
        args = ["screen", tab] + (["--lines", str(int(lines))] if lines else [])
        return self._call(args)

    def send(self, tab, run=None, input=None):
        text = run if run is not None else input
        args = ["send", tab, "--run" if run is not None else "--input", "-"] + (["--queue"] if run is not None else [])
        return self._call(args, stdin=text + "\n")

    def open_tab(self, name=None, cwd=None, agent=None, worktree=False, title=None):
        args = ["open"]
        if name:
            args += ["--name", str(name)]
        if cwd:
            args += ["--cwd", str(cwd)]
        if agent:
            args += ["--agent", str(agent)]
        if title:
            args += ["--title", str(title)]
        if worktree:
            args += ["--worktree"]
        return self._call(args)

    def focus_tab(self, tab):
        return self._call(["focus", str(tab)])

    def close_tab(self, tab):
        return self._call(["close", str(tab)])


def mcp_host(fake_tabs):
    class InProcessMcpHost:
        """Runs the real mcpserver.Server over its real Unix socket in a thread (no Python subprocess spawn, fast settle)."""

        def __init__(self, socket_path, env, ev_log=None, log=None, popen=None):
            self.socket_path, self.env, self.events = socket_path, env, ev_log
            self.log = log or (lambda m: None)
            self.srv = None
            self.conn = None
            self.thread = None

        def start(self, timeout=10.0):
            if len(self.socket_path.encode()) > 100:
                raise mcphost.McpHostError("the socket path is too long for a unix socket")
            # not mcpserver.listen: it sets the umask of the process (0177) around its bind, which is right in the mcp process of its own but
            # here a thread of the test process; a folder made at that instant by another thread (mkdtemp in the setUp of a test, a goal
            # folder) would come out 0600, with no x, and nothing could be made inside it. The same socket, private by a chmod
            try:
                os.unlink(self.socket_path)
            except OSError:
                pass
            self.srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            self.srv.bind(self.socket_path)
            os.chmod(self.socket_path, 0o600)
            self.srv.listen(1)
            self.thread = threading.Thread(target=self._serve, name="mcp-inproc", daemon=True)
            self.thread.start()

        def _serve(self):
            cpath = self.env.get("SWARMBOX_SYSOP_CONTEXT")
            try:
                conn, _ = self.srv.accept()
            except OSError:
                return
            finally:
                try:
                    self.srv.close()
                except OSError:
                    pass
                try:
                    os.unlink(self.socket_path)
                except OSError:
                    pass
            self.conn = conn
            ctx = mcpserver.Context.load(cpath)
            logf = open(os.path.join(ctx.goal_dir, "mcp.log"), "a", encoding="utf-8")
            os.chmod(os.path.join(ctx.goal_dir, "mcp.log"), 0o600)

            def emit(type_, **fields):
                if self.events is not None:
                    self.events.emit(type_, **fields)

            rf = conn.makefile("r", encoding="utf-8", errors="replace")
            wf = conn.makefile("w", encoding="utf-8")
            try:
                server = mcpserver.Server(
                    ctx,
                    tabs=InProcessTabs(fake_tabs),
                    clock=mcpserver.steady_clock(),
                    sleep=lambda dt: _SLEEP(min(dt, 0.005)),
                    log=lambda m: (logf.write(m + "\n"), logf.flush()),
                    emit=emit,
                )
                server.settle_args = {"quiet": 0.005, "cap": 0.1, "step": 0.002}
                server.serve(rf, wf)
            except (OSError, ValueError):
                pass
            finally:
                for f in (rf, wf, logf):
                    try:
                        f.close()
                    except OSError:
                        pass
                try:
                    conn.close()
                except OSError:
                    pass

        def stop(self):
            for s in (self.srv, self.conn):
                if s is not None:
                    try:
                        s.shutdown(socket.SHUT_RDWR)
                    except OSError:
                        pass
                    try:
                        s.close()
                    except OSError:
                        pass
            if self.thread is not None:
                self.thread.join(2)
            try:
                os.unlink(self.socket_path)
            except OSError:
                pass

    return InProcessMcpHost


_AGENTS = {}


def known_agents(end):
    """The agents of the image are read once for a whole file, and not looked at again at each write of the status (40 files, and all of them parsed for each
    new HOME): for a test that installs none."""
    real = registry.load

    def load(env=None):
        env = os.environ if env is None else env
        key = tuple(env.get(k) for k in ("SWARMBOX_TEST_IMAGE_ADDONS", "SWARMBOX_TEST_USER_ADDONS", "PATH"))
        if key not in _AGENTS:
            _AGENTS[key] = real(env)
        return _AGENTS[key]
    end(setattr, registry, "load", real)
    registry.load = load
