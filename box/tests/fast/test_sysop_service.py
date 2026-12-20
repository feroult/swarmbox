"""The resident subscriber of the sysop and the CLI around it: goals from the bus, the queue and its limit, the states, the stop, a brain that
crashes, a bus that restarts, a service that is killed and started again, the private folders, swarmbox-sysop goal | status | stop.
A fake bus and the fake claude (tests/support/fixtures/sysop); no model, no multiplexer.
Run with: python3 -W error tests/fast/test_sysop_service.py
"""
import contextlib
import io
import json
import os
import re
import shutil
import signal
import socket
import stat
import subprocess
import sys
import threading
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import sysop_support as ss  # noqa: E402

from swarmbox_sysop import audit, automations, brain, cli, events, ipc, mcpserver, paths, service, tabsclient  # noqa: E402

DONE = [{"tool": "say", "args": {"text": "working"}}, {"tool": "done", "args": {"summary": "finished it"}}]
# for a goal of the real fake claude (resident_claude.py waits 0.05 s before each tool call) when the test only needs a goal that ends well
DONE_ONLY = DONE[1:]
TERMINAL = ("done", "stopped", "failed")
_REAL_SLEEP = time.sleep
_FAKE_PID_SEQ = 2_000_000_000


def _wait_for(fn, seconds=10.0, step=0.002):
    return ss.wait_for(fn, seconds, step)


class _InProcessTabs:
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

    def open_tab(self, name=None, cwd=None, agent=None, worktree=False, title=None, pin_id=None):
        args = ["open"]
        if name:
            args += ["--name", str(name)]
        if cwd:
            args += ["--cwd", str(cwd)]
        if agent:
            args += ["--agent", str(agent)]
        if title:
            args += ["--title", str(title)]
        if pin_id:
            args += ["--pin-id", str(pin_id)]
        if worktree:
            args += ["--worktree"]
        return self._call(args)

    def focus_tab(self, tab):
        return self._call(["focus", str(tab)])

    def close_tab(self, tab):
        return self._call(["close", str(tab)])


def _make_inprocess_mcphost(fake_tabs):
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
                raise brain.McpHostError("the socket path is too long for a unix socket")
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
                    tabs=_InProcessTabs(fake_tabs),
                    clock=mcpserver.steady_clock(),
                    sleep=lambda dt: _REAL_SLEEP(min(dt, 0.005)),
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


def _peer_open(sock):
    """True while the other end of a connection has not closed it (the goal's MCP server is still there)."""
    try:
        return sock.recv(1, socket.MSG_PEEK | socket.MSG_DONTWAIT) != b""
    except BlockingIOError:
        return True
    except OSError:
        return False


class _FakeBrainProc:
    """In-process equivalent of tests/support/fixtures/sysop/bin/claude: speaks real JSON-RPC to McpHost and writes real stream-json to stdout pipe."""

    def __init__(self, argv, env, stderr_file, cwd):
        global _FAKE_PID_SEQ
        _FAKE_PID_SEQ += 1
        self.pid = _FAKE_PID_SEQ
        self.returncode = None
        self._done = threading.Event()
        self._stop = threading.Event()
        self._sock = None
        in_r, in_w = os.pipe()
        out_r, out_w = os.pipe()
        self.stdin = open(in_w, "wb", buffering=0)
        self.stdout = open(out_r, "rb", buffering=0)
        self._in_r = open(in_r, "rb")
        self._out_w = open(out_w, "w", encoding="utf-8", buffering=1)
        self.stderr = None
        if stderr_file == subprocess.PIPE:          # a resident brain: its error output is read by the service
            err_r, err_w = os.pipe()
            self.stderr = open(err_r, "rb", buffering=0)
            self._err_fd = err_w
        else:
            self._err_fd = os.dup(stderr_file.fileno()) if stderr_file is not None else None
        # strip optional `timeout -k 5 N` wrapper
        if len(argv) >= 4 and argv[0] == "timeout":
            argv = argv[4:]
        self._argv = argv[1:]
        self._env = dict(env or {})
        self._cwd = cwd or os.getcwd()
        self._thread = threading.Thread(target=self._run, name="fake-brain", daemon=True)
        self._thread.start()

    def poll(self):
        return self.returncode

    def wait(self, timeout=None):
        if self._done.is_set():
            return self.returncode
        if timeout is None:
            self._done.wait()
            return self.returncode
        if self._done.wait(min(timeout, 0.005)):
            return self.returncode
        raise subprocess.TimeoutExpired(self._argv, timeout)

    def terminate(self):
        self._stop.set()
        try:
            self.stdin.close()
        except OSError:
            pass
        s = self._sock
        if s is not None:
            try:
                s.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass
            try:
                s.close()
            except OSError:
                pass
        self._done.wait(2.0)

    def _emit(self, obj):
        try:
            self._out_w.write(json.dumps(obj) + "\n")
            self._out_w.flush()
        except (OSError, ValueError):
            pass

    def _run(self):
        if "--input-format" in self._argv:
            return self._run_resident()
        rc = 0
        sock = None
        try:
            stdin_text = self._in_r.read().decode("utf-8", "replace")
            self._in_r.close()
            env = self._env
            log = env.get("SWARMBOX_TEST_FAKE_CLAUDE_LOG")
            if log:
                with open(log + ".tmp", "w") as f:
                    json.dump({"argv": self._argv, "stdin": stdin_text, "cwd": self._cwd, "pid": self.pid, "pgid": self.pid,
                               "env": {k: v for k, v in env.items() if k.startswith(("SWARMBOX_", "FOO", "SB_", "PATH"))},
                               "env_names": sorted(env), "home": env.get("HOME", ""), "tmpdir": env.get("TMPDIR", ""),
                               "claude_config_dir": env.get("CLAUDE_CONFIG_DIR", "")}, f)
                os.replace(log + ".tmp", log)
            mode = env.get("SWARMBOX_TEST_FAKE_CLAUDE_MODE") or "script"
            session = {"session_id": env["SWARMBOX_TEST_FAKE_CLAUDE_SESSION"]} if env.get("SWARMBOX_TEST_FAKE_CLAUDE_SESSION") else {}

            def result(sub="success", err=False, text="", turns=1):
                self._emit({"type": "result", "subtype": sub, "is_error": err, "num_turns": turns, "total_cost_usd": 0.0012, "result": text, **session})

            if mode == "notloggedin":
                self._out_w.write("Not logged in \u00b7 Please run /login\n")
                self._out_w.flush()
                rc = 1
                return
            if mode == "quota":                 # the CLI at its usage limit: its error result, exit 1
                self._emit({"type": "result", "subtype": "success", "is_error": True, "result": "Claude AI usage limit reached|1796700000", "num_turns": 1})
                rc = 1
                return
            if mode == "notloggedin-json":
                self._emit({"type": "result", "subtype": "success", "is_error": True, "result": "Not logged in \u00b7 Please run /login", "num_turns": 1})
                rc = 1
                return
            if mode == "crash":
                if self._err_fd is not None:
                    os.write(self._err_fd, b"boom: the brain crashed\n")
                rc = 3
                return
            if mode == "badjson":
                self._out_w.write("{not json\ngarbage\n")
                self._out_w.flush()
                return
            if mode in ("hang", "hang-ignore-term"):
                self._stop.wait(600)
                rc = -signal.SIGTERM
                return
            if mode == "quiet":
                result(text="nothing to do")
                return
            if mode == "maxturns":
                result(sub="error_max_turns", err=True)
                rc = 1
                return

            with open(self._argv[self._argv.index("--mcp-config") + 1]) as f:
                cfg = json.load(f)
            srv = cfg["mcpServers"]["sysop"]
            sock_path = srv["args"][-1]
            sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            sock.connect(sock_path)
            self._sock = sock
            rf = sock.makefile("r", encoding="utf-8", errors="replace")
            wf = sock.makefile("w", encoding="utf-8")
            mid = [0]

            def rpc(method, params=None, notify=False):
                msg = {"jsonrpc": "2.0", "method": method}
                if params is not None:
                    msg["params"] = params
                if not notify:
                    mid[0] += 1
                    msg["id"] = mid[0]
                wf.write(json.dumps(msg) + "\n")
                wf.flush()
                if notify:
                    return None
                line = rf.readline()
                if not line:
                    raise EOFError("the MCP server went away")
                return json.loads(line)

            rpc("initialize", {"protocolVersion": "2025-11-25", "capabilities": {}, "clientInfo": {"name": "claude-code", "version": "0"}})
            rpc("notifications/initialized", notify=True)
            tools = rpc("tools/list")["result"]["tools"]
            self._emit({"type": "system", "subtype": "init", **session, "tools": ["mcp__sysop__" + t["name"] for t in tools],
                        "mcp_servers": [{"name": "sysop", "status": "connected"}]})
            steps = []
            if env.get("SWARMBOX_TEST_FAKE_CLAUDE_SCRIPT"):
                with open(env["SWARMBOX_TEST_FAKE_CLAUDE_SCRIPT"]) as f:
                    steps = json.load(f)
            out = env.get("SWARMBOX_TEST_FAKE_CLAUDE_OUT")
            n = 0
            for st in steps:
                if self._stop.is_set():
                    rc = -signal.SIGTERM
                    return
                if "sleep" in st:
                    if self._stop.wait(st["sleep"]):
                        rc = -signal.SIGTERM
                        return
                    continue
                if "touch" in st:
                    open(st["touch"], "w").close()
                    continue
                if "waitfile" in st:
                    end = time.monotonic() + 60
                    while not os.path.exists(st["waitfile"]) and time.monotonic() < end:
                        if self._stop.wait(0.005):
                            rc = -signal.SIGTERM
                            return
                    continue
                if ("if_goal" in st and st["if_goal"] not in stdin_text) or ("unless_goal" in st and st["unless_goal"] in stdin_text):
                    continue
                if "bare" in st:        # a call by a bare name: refused by the CLI itself (the fake claude's step)
                    n += 1
                    tid = "toolu_bare%d" % n
                    self._emit({"type": "assistant", "message": {"content": [{"type": "tool_use", "id": tid, "name": st["bare"], "input": st.get("args", {})}]}})
                    self._emit({"type": "user", "message": {"content": [{"type": "tool_result", "tool_use_id": tid, "is_error": True,
                                                                         "content": "<tool_use_error>Error: No such tool available: %s</tool_use_error>" % st["bare"]}]}})
                    continue
                if "text" in st:
                    self._emit({"type": "assistant", "message": {"content": [{"type": "text", "text": st["text"]}]}})
                    continue
                n += 1
                tid = "toolu_fake%d" % n
                body = json.dumps(st.get("args", {}))
                self._emit({"type": "stream_event", "event": {"type": "message_start", "message": {}}})
                self._emit({"type": "stream_event", "event": {"type": "content_block_start", "index": 0,
                                                              "content_block": {"type": "tool_use", "id": tid, "name": "mcp__sysop__" + st["tool"], "input": {}}}})
                for part in (body[:len(body) // 2], body[len(body) // 2:]):
                    self._emit({"type": "stream_event", "event": {"type": "content_block_delta", "index": 0,
                                                                  "delta": {"type": "input_json_delta", "partial_json": part}}})
                self._emit({"type": "stream_event", "event": {"type": "content_block_stop", "index": 0}})
                self._emit({"type": "assistant", "message": {"content": [{"type": "tool_use", "id": tid, "name": "mcp__sysop__" + st["tool"], "input": st.get("args", {})}]}})
                rep = rpc("tools/call", {"name": st["tool"], "arguments": st.get("args", {}), "_meta": {"claudecode/toolUseId": tid, "progressToken": n}})
                r = rep.get("result") or {}
                text = "".join(c.get("text", "") for c in r.get("content", [])) if r else json.dumps(rep.get("error"))
                self._emit({"type": "user", "message": {"content": [{"type": "tool_result", "tool_use_id": tid, "is_error": bool(r.get("isError")),
                                                                     "content": [{"type": "text", "text": text}]}]}})
                if out:
                    with open(out, "a") as f:
                        f.write(json.dumps({"tool": st["tool"], "args": st.get("args", {}), "is_error": bool(r.get("isError")), "text": text}) + "\n")
            result(text="finished", turns=n + 1)
            try:
                rf.close()
                wf.close()
            except OSError:
                pass
        except (OSError, EOFError, ValueError):
            rc = -signal.SIGTERM if self._stop.is_set() else 1
        finally:
            if sock is not None:
                try:
                    sock.close()
                except OSError:
                    pass
            try:
                self._out_w.close()
            except OSError:
                pass
            if self._err_fd is not None:
                try:
                    os.close(self._err_fd)
                except OSError:
                    pass
            self.returncode = rc
            self._done.set()


    def _run_resident(self):
        """--input-format stream-json: one turn per user message (tests/support/fixtures/sysop/bin/resident_claude.py says what the real CLI does)."""
        rc = 0
        env = self._env
        mode = env.get("SWARMBOX_TEST_FAKE_CLAUDE_MODE") or "script"
        session = {"session_id": env["SWARMBOX_TEST_FAKE_CLAUDE_SESSION"]} if env.get("SWARMBOX_TEST_FAKE_CLAUDE_SESSION") else {}
        if "--resume" in self._argv:
            session = {"session_id": self._argv[self._argv.index("--resume") + 1]}
        sock_path = None
        kept = None
        with open(self._argv[self._argv.index("--mcp-config") + 1]) as f:
            sock_path = json.load(f)["mcpServers"]["sysop"]["args"][-1]
        interrupted = threading.Event()
        msgs = []
        msg_ready = threading.Condition()
        total = [0.0]
        goals = [0]

        def reader():
            for line in self._in_r:
                try:
                    m = json.loads(line)
                except ValueError:
                    continue
                if m.get("type") == "control_request":
                    if mode in ("hang", "hang-ignore-term"):
                        continue
                    interrupted.set()
                    self._emit({"type": "control_response", "response": {"subtype": "success", "request_id": m.get("request_id"), "response": {}}})
                elif m.get("type") == "user":
                    with msg_ready:
                        msgs.append("".join(c.get("text", "") for c in (m.get("message") or {}).get("content") or []))
                        msg_ready.notify_all()
            self._in_r.close()          # the end of its input, as a process's own exit closes it
            with msg_ready:
                msgs.append(None)
                msg_ready.notify_all()
        threading.Thread(target=reader, daemon=True).start()

        def result(sub="success", err=False, text="", turns=1):
            total[0] += 0.0012
            self._emit({"duration_api_ms": 1, "type": "result", "subtype": sub, "is_error": err, "num_turns": turns, "total_cost_usd": round(total[0], 6),
                        "result": text, **session})

        def interrupted_or_stopped(seconds):
            end = time.monotonic() + seconds
            while time.monotonic() < end:
                if interrupted.is_set() or self._stop.is_set():
                    return True
                _REAL_SLEEP(0.002)
            return interrupted.is_set() or self._stop.is_set()

        try:
            if mode == "badresume":         # resident_claude.py: the line on stderr, a result that carries the refused id, exit 1
                with msg_ready:             # (that process starts slower than the goal is sent: the line belongs to the goal)
                    msg_ready.wait_for(lambda: msgs or self._stop.is_set(), 10)
                if self._err_fd is not None:
                    os.write(self._err_fd, ("No conversation found with session ID: %s\n" % session.get("session_id", "")).encode())
                self._emit({"type": "result", "subtype": "error_during_execution", "duration_ms": 0, "is_error": True, "num_turns": 0,
                            "stop_reason": None, **session, "total_cost_usd": 0})
                rc = 1
                return
            while not self._stop.is_set():
                with msg_ready:
                    while not msgs and not self._stop.is_set():
                        msg_ready.wait(0.01)
                    if self._stop.is_set():
                        break
                    text = msgs.pop(0)
                if text is None:
                    break
                goals[0] += 1
                interrupted.clear()
                log = env.get("SWARMBOX_TEST_FAKE_CLAUDE_LOG")
                if log:
                    with open(log + ".tmp", "w") as f:
                        json.dump({"argv": self._argv, "stdin": text, "cwd": self._cwd, "pid": self.pid, "pgid": self.pid, "goals": goals[0],
                                   "env": {k: v for k, v in env.items() if k.startswith(("SWARMBOX_", "FOO", "SB_", "PATH"))},
                                   "env_names": sorted(env), "home": env.get("HOME", ""), "tmpdir": env.get("TMPDIR", ""),
                                   "claude_config_dir": env.get("CLAUDE_CONFIG_DIR", "")}, f)
                    os.replace(log + ".tmp", log)
                if mode == "notloggedin":
                    self._out_w.write("Not logged in \u00b7 Please run /login\n")
                    self._out_w.flush()
                    rc = 1
                    return
                if mode == "quota":
                    self._emit({"type": "result", "subtype": "success", "is_error": True, "result": "Claude AI usage limit reached|1796700000", "num_turns": 1})
                    rc = 1
                    return
                if mode == "crash" or (mode == "crash-after" and goals[0] >= 2):
                    if self._err_fd is not None:
                        os.write(self._err_fd, b"boom: the brain crashed\n")
                    rc = 3
                    return
                if mode in ("hang", "hang-ignore-term"):
                    self._stop.wait(600)
                    rc = -signal.SIGTERM
                    return
                # the MCP server of this goal (the real CLI keeps one connection through the sysop's reconnecting proxy): a second turn
                # of one goal (the retry of G73) goes on on the same connection, the next goal's server gets a new one
                if kept is not None and _peer_open(kept[0]):
                    sock, rf, wf = kept
                else:
                    if kept is not None:
                        kept[0].close()
                    sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
                    sock.connect(sock_path)
                    rf = sock.makefile("r", encoding="utf-8", errors="replace")
                    wf = sock.makefile("w", encoding="utf-8")
                kept = (sock, rf, wf)
                self._sock = sock
                mid = [0]

                def rpc(method, params=None, notify=False):
                    msg = {"jsonrpc": "2.0", "method": method}
                    if params is not None:
                        msg["params"] = params
                    if not notify:
                        mid[0] += 1
                        msg["id"] = mid[0]
                    wf.write(json.dumps(msg) + "\n")
                    wf.flush()
                    if notify:
                        return None
                    line = rf.readline()
                    if not line:
                        raise EOFError("the MCP server went away")
                    return json.loads(line)
                tools = rpc("tools/list")["result"]["tools"]
                self._emit({"type": "system", "subtype": "init", **session, "tools": ["mcp__sysop__" + t["name"] for t in tools],
                            "mcp_servers": [{"name": "sysop", "status": "connected"}]})
                if mode == "quiet":
                    result(text="nothing to do")
                    continue
                steps = []
                if env.get("SWARMBOX_TEST_FAKE_CLAUDE_SCRIPT"):
                    with open(env["SWARMBOX_TEST_FAKE_CLAUDE_SCRIPT"]) as f:
                        steps = json.load(f)
                out = env.get("SWARMBOX_TEST_FAKE_CLAUDE_OUT")
                n, cut = 0, False
                for st in steps:
                    if interrupted.is_set() or self._stop.is_set():
                        cut = True
                        break
                    if "sleep" in st:
                        if interrupted_or_stopped(st["sleep"]):
                            cut = True
                            break
                        continue
                    if "touch" in st:
                        open(st["touch"], "w").close()
                        continue
                    if "waitfile" in st:
                        end = time.monotonic() + 60
                        while not os.path.exists(st["waitfile"]) and time.monotonic() < end:
                            if interrupted_or_stopped(0.005):
                                cut = True
                                break
                        if cut:
                            break
                        continue
                    if ("if_goal" in st and st["if_goal"] not in text) or ("unless_goal" in st and st["unless_goal"] in text):
                        continue
                    if "bare" in st:        # a call by a bare name: refused by the CLI itself (the fake claude's step)
                        n += 1
                        tid = "toolu_bare%d_%d" % (goals[0], n)
                        self._emit({"type": "assistant", "message": {"content": [{"type": "tool_use", "id": tid, "name": st["bare"], "input": st.get("args", {})}]}})
                        self._emit({"type": "user", "message": {"content": [{"type": "tool_result", "tool_use_id": tid, "is_error": True,
                                                                             "content": "<tool_use_error>Error: No such tool available: %s</tool_use_error>" % st["bare"]}]}})
                        continue
                    if "text" in st:
                        self._emit({"type": "assistant", "message": {"content": [{"type": "text", "text": st["text"]}]}})
                        continue
                    n += 1
                    tid = "toolu_fake%d_%d" % (goals[0], n)
                    body = json.dumps(st.get("args", {}))
                    self._emit({"type": "stream_event", "event": {"type": "message_start", "message": {}}})
                    self._emit({"type": "stream_event", "event": {"type": "content_block_start", "index": 0,
                                                                  "content_block": {"type": "tool_use", "id": tid, "name": "mcp__sysop__" + st["tool"], "input": {}}}})
                    for part in (body[:len(body) // 2], body[len(body) // 2:]):
                        self._emit({"type": "stream_event", "event": {"type": "content_block_delta", "index": 0,
                                                                      "delta": {"type": "input_json_delta", "partial_json": part}}})
                    self._emit({"type": "stream_event", "event": {"type": "content_block_stop", "index": 0}})
                    self._emit({"type": "assistant", "message": {"content": [{"type": "tool_use", "id": tid, "name": "mcp__sysop__" + st["tool"], "input": st.get("args", {})}]}})
                    rep = rpc("tools/call", {"name": st["tool"], "arguments": st.get("args", {}), "_meta": {"claudecode/toolUseId": tid, "progressToken": n}})
                    r = rep.get("result") or {}
                    text_out = "".join(c.get("text", "") for c in r.get("content", [])) if r else json.dumps(rep.get("error"))
                    self._emit({"type": "user", "message": {"content": [{"type": "tool_result", "tool_use_id": tid, "is_error": bool(r.get("isError")),
                                                                         "content": [{"type": "text", "text": text_out}]}]}})
                    if out:
                        with open(out, "a") as f:
                            f.write(json.dumps({"tool": st["tool"], "args": st.get("args", {}), "is_error": bool(r.get("isError")), "text": text_out}) + "\n")
                if cut or interrupted.is_set():
                    result(sub="error_during_execution", err=True, turns=n + 1)
                else:
                    result(text="finished", turns=n + 1)
            if self._stop.is_set():
                rc = -signal.SIGTERM
        except (OSError, EOFError, ValueError):
            rc = -signal.SIGTERM if self._stop.is_set() else 1
        finally:
            s = self._sock
            if s is not None:
                try:
                    s.close()
                except OSError:
                    pass
            try:
                self._out_w.close()
            except OSError:
                pass
            if self._err_fd is not None:
                try:
                    os.close(self._err_fd)
                except OSError:
                    pass
            self.returncode = rc
            self._done.set()


def _fake_popen(argv, stdin=None, stdout=None, stderr=None, cwd=None, env=None, **_kw):
    return _FakeBrainProc(argv, env, stderr, cwd)


def alive(pid):
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    try:
        with open("/proc/%d/stat" % pid) as f:
            return f.read().rsplit(")", 1)[1].split()[0] != "Z"
    except OSError:
        return False


def read(path):
    try:
        with open(path) as f:
            return f.read()
    except OSError:
        return ""


class Base(unittest.TestCase):
    cfg_over = {}
    fast_loop = True           # cut main loop waits (ss.fast_cond) so tests don't sit idle in next_goal(0.2)
    real_brain = False         # True: spawn the real fake_claude subprocess (e.g. when testing alive(brain_pid) / real killpg)
    read = staticmethod(read)

    def setUp(self):
        self.e = ss.Env()
        self.addCleanup(self.e.cleanup)
        self.saved = dict(os.environ)
        self.addCleanup(self.restore_env)
        self.bus = ss.FakeBus(self.e.env["SB_BUS_SOCKET"])
        self.bus.wait_subscriber = lambda n=1, seconds=10: _wait_for(lambda: len(self.bus.subs) >= n, seconds)
        self.addCleanup(self.bus.stop)
        self.tabs = ss.FakeTabs(os.path.join(self.e.dir, "tabs.sock"))
        self.addCleanup(self.tabs.stop)
        self.out = os.path.join(self.e.dir, "out.jsonl")
        self.logf = os.path.join(self.e.dir, "claude.log")
        os.environ.update(self.e.env)
        os.environ.update(self.tabs.cmd_env)
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_OUT"] = self.out
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_LOG"] = self.logf
        os.environ.pop("SWARMBOX_TEST_FAKE_CLAUDE_MODE", None)
        self.script(DONE)
        self.svc = None
        self.thread = None
        orig_host = brain.McpHost
        orig_kill = brain.kill_group
        orig_box = tabsclient.Tabs.box_state
        fake_tabs = self.tabs
        self._fake_procs = []

        def fast_kill(pgid, grace=brain.KILL_GRACE, proc=None, first_sig=signal.SIGTERM):
            if isinstance(proc, _FakeBrainProc):
                proc.terminate()
                return
            return orig_kill(pgid, grace=grace, proc=proc, first_sig=first_sig)

        def close_fake_procs():
            for p in self._fake_procs:
                for f in (p.stdin, p.stdout, p._in_r):
                    try:
                        f.close()
                    except OSError:
                        pass

        brain.McpHost = _make_inprocess_mcphost(fake_tabs)
        brain.kill_group = fast_kill
        orig_poll = brain.TURN_POLL
        brain.TURN_POLL = 0.005        # run_goal looks at the brain, the stop and the deadline every 0.05 s: the same code, sooner
        self.addCleanup(setattr, brain, "TURN_POLL", orig_poll)
        tabsclient.Tabs.box_state = lambda _self, section="workspace": _InProcessTabs(fake_tabs).box_state(section)
        self.addCleanup(close_fake_procs)
        self.addCleanup(setattr, brain, "McpHost", orig_host)
        self.addCleanup(setattr, brain, "kill_group", orig_kill)
        self.addCleanup(setattr, tabsclient.Tabs, "box_state", orig_box)

    def restore_env(self):
        os.environ.clear()
        os.environ.update(self.saved)

    def script(self, steps):
        p = os.path.join(self.e.dir, "script.json")
        with open(p, "w") as f:
            json.dump(steps, f)
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_SCRIPT"] = p

    def gate(self):
        """(a script step, open): the brain waits at the step until open() is called. A goal that stays running without a sleep"""
        path = os.path.join(self.e.dir, "gate-%d" % len(os.listdir(self.e.dir)))
        return {"waitfile": path}, lambda: open(path, "w").close()

    def _tracked_popen(self, argv, **kw):
        p = _fake_popen(argv, **kw)
        self._fake_procs.append(p)
        return p

    def start(self, clock=time.time, popen=None, **over):
        replace = {k: over.pop(k) for k in ("max_seconds", "approval_timeout") if isinstance(over.get(k), float) and over[k] < 5}   # below what a setting may be
        kw = dict(dict(self.cfg_over, countdown=0), **over)
        use_popen = popen if popen is not None else (None if self.real_brain else self._tracked_popen)
        self.svc = service.Service(self.e.cfg(**kw)._replace(**replace), self.e.paths, clock=clock, backoff=(0.01, 0.05),
                                   log=(lambda m: print("sysop:", m, file=sys.stderr)) if os.environ.get("SBDBG") else (lambda m: None), popen=use_popen)
        if self.fast_loop:
            ss.fast_cond(self.svc, cap=0.005)
        self.thread = threading.Thread(target=self.svc.run, daemon=True)
        self.thread.start()
        self.assertTrue(self.svc.wait_ready(10))
        # to its goal topic: a sentinel automation also subscribes it to box.events, sometimes first
        self.assertTrue(_wait_for(lambda: (self.svc.cfg.topic, self.svc.cfg.group) in self.bus.sub_info, 10), "the service did not subscribe")
        self.addCleanup(self.end)
        return self.svc

    def end(self):
        if self.svc:
            self.svc.shutdown()
        if self.thread:
            self.thread.join(15)

    def goal(self, text="do it", source="cli", **kw):
        r = self.bus.publish_goal(text, source, **kw)
        self.assertTrue(r.get("ok"), r)
        return r["id"]

    def state(self, gid):
        return ipc.read_json(os.path.join(self.e.paths.goals, gid, "state.json"))

    def wait_state(self, gid, states=TERMINAL, seconds=30):
        got = _wait_for(lambda: (self.state(gid) or {}).get("state") in states, seconds)
        self.assertTrue(got, "goal %s: %s" % (gid, self.state(gid)))
        return self.state(gid)

    def status(self):
        return ipc.read_json(self.e.paths.status)

    def events(self, kind=None, goal=None):
        return [x for x in audit.read(self.e.paths.audit) if (kind is None or x["event"] == kind) and (goal is None or x["goal"] == goal)]


class Automations(Base):
    """docs/sysop-design.md, "Automations": schedules and triggers become goals of the queue, one goal of an automation at a time; a message
    typed while a goal runs reaches that goal; the notes and the automations come with each goal."""

    def setUp(self):
        super().setUp()
        from swarmbox_sysop import automations
        self.A = automations
        self.e.paths.make()
        orig = service.TRIGGER_EVERY
        service.TRIGGER_EVERY = 0.02
        self.addCleanup(setattr, service, "TRIGGER_EVERY", orig)
        from unittest import mock
        grace = mock.patch.dict(os.environ, {"SWARMBOX_SYSOP_START_GRACE": "0"})     # the start grace has its own test
        grace.start()
        self.addCleanup(grace.stop)

    def add(self, fn):
        return self.A.update(self.e.paths, fn)

    def sysevents(self, kind="automation"):
        return [e for e in ipc.read_jsonl(os.path.join(self.e.paths.state, "system_events.jsonl")) if e.get("kind") == kind]

    def auto_goals(self, source):
        out = []
        for gid in sorted(os.listdir(self.e.paths.goals)):
            st = self.state(gid)
            if st and st.get("source") == source:
                out.append(st)
        return out

    def down_for(self, seconds):
        """The sysop's last sign of life `seconds` ago (alive.json): the start that follows was down that long."""
        ipc.write_json(os.path.join(self.e.paths.state, "alive.json"), {"at": time.time() - seconds})

    def test_after_3_h_of_downtime_an_overdue_schedule_runs_once_and_says_it_is_late(self):
        self.down_for(3 * 3600)

        def make(d):
            x = self.A.new_schedule(d, time.time(), "look at the tabs", every="10m")
            x["next"] = time.time() - 3 * 3600 + 60      # 18 times due while the sysop was down
            return x
        x = self.add(make)
        self.start()
        self.assertTrue(_wait_for(lambda: self.auto_goals("schedule") and self.auto_goals("schedule")[0]["state"] in TERMINAL, 10))
        time.sleep(0.3)                                  # many turns of the automations' thread
        runs = self.auto_goals("schedule")
        self.assertEqual(len(runs), 1, "one late run, not one per missed time")
        self.assertRegex(runs[0]["reason"], r"^late: due (\d\d:\d\d|\d{4}-\d\d-\d\d \d\d:\d\d), the sysop was down 3 h$")
        self.assertTrue(runs[0]["late"])
        self.assertIn(": " + runs[0]["reason"] + "]", runs[0]["text"].split("\n", 1)[0], "the frame says it to the brain")
        rec = [y for y in self.A.load(self.e.paths)["items"] if y["id"] == x["id"]][0]
        self.assertGreater(rec["next"], time.time(), "the next time is in the future")

    def test_an_at_5_h_past_its_time_is_missed_with_one_event_and_never_runs(self):
        self.down_for(6 * 3600)

        def make(d):
            x = self.A.new_schedule(d, time.time(), "tell me the build is done", at="in 10m")
            x["at"] = x["next"] = time.time() - 5 * 3600
            return x
        x = self.add(make)
        self.start()
        self.assertTrue(_wait_for(lambda: [e for e in self.sysevents() if e.get("phase") == "ended"], 10))
        time.sleep(0.3)
        ended = [e for e in self.sysevents() if e.get("phase") == "ended"]
        self.assertEqual([(e["auto"], e["why_code"]) for e in ended], [(x["id"], "missed")])
        self.assertEqual(self.auto_goals("schedule"), [])
        rec = [y for y in self.A.load(self.e.paths)["items"] if y["id"] == x["id"]][0]
        self.assertEqual(rec["state"], "ended")
        self.assertRegex(rec["why"], r"^missed: due .+, the sysop was down 6 h$")

    def test_nothing_fires_in_the_start_grace(self):
        os.environ["SWARMBOX_SYSOP_START_GRACE"] = "30"       # undone by the patch of setUp

        def make(d):
            x = self.A.new_schedule(d, time.time(), "look at the tabs", every="10m")
            x["next"] = time.time() - 120
            return x
        x = self.add(make)
        self.start()
        time.sleep(0.5)                                   # many turns of the automations' thread
        self.assertEqual(self.auto_goals("schedule"), [])
        rec = [y for y in self.A.load(self.e.paths)["items"] if y["id"] == x["id"]][0]
        self.assertEqual((rec.get("runs", 0), rec["state"]), (0, "active"))

    def test_a_due_schedule_becomes_a_framed_goal_of_its_own_source(self):
        self.start()

        def make(d):
            x = self.A.new_schedule(d, time.time(), "look at the agent and tell me", every="10m")
            x["next"] = time.time() - 1
            return x
        x = self.add(make)
        self.assertTrue(_wait_for(lambda: self.auto_goals("schedule") and self.auto_goals("schedule")[0]["state"] in TERMINAL, 10))
        g = self.auto_goals("schedule")[0]
        self.assertEqual((g["state"], g["automation"]), ("done", x["id"]))
        self.assertTrue(g["text"].startswith("[automation %s (every 10 min, run 1" % x["id"]), g["text"])
        self.assertIn("look at the agent and tell me", g["text"])
        ctx = ipc.read_json(os.path.join(self.e.paths.goal_dir(g["id"]), "context.json"))
        self.assertEqual(ctx["automation"], x["id"], "the MCP server finds the run's prompt and tabs by it (G26)")
        self.assertEqual(ctx["asked"], "", "a run's frame is not the user's words (G50)")
        with open(self.logf) as f:
            heard = json.load(f)["stdin"]
        self.assertIn("one of YOUR schedules", heard, "the source note of an automation")
        self.assertIn("[your automations", heard)
        self.assertIn('for the user: until_text "until ', heard, "the times as a reply says them (G76)")
        rec = self.A.find(self.A.load(self.e.paths), x["id"])
        self.assertEqual(rec["runs"], 1)
        self.assertGreater(rec["next"], time.time() + 500)
        self.assertEqual(self.sysevents(), [], "a run is in the automation's history, not one Events row each (G13)")

    def test_the_box_s_language_comes_with_a_schedule_run_and_with_the_first_goal_of_a_restarted_brain(self):
        """the language line is on every goal (G09): a run nobody typed, and a resident brain started again (the closest stand-in for a
        compaction) both hear it"""
        from swarmbox_sysop import language
        lp = language.path(self.e.paths.env)
        os.makedirs(os.path.dirname(lp), exist_ok=True)
        with open(lp, "w") as f:
            json.dump({"ui": "pt-BR", "agent": "pt-BR"}, f)
        line = "[language of this box: Brazilian Portuguese (pt-BR)."
        self.start()

        def make(d):
            x = self.A.new_schedule(d, time.time(), "look at the tabs", every="10m", about="Checks the tabs")
            x["next"], x["about_lang"] = time.time() - 1, "en-US"
            return x
        x = self.add(make)
        self.assertTrue(_wait_for(lambda: self.auto_goals("schedule") and self.auto_goals("schedule")[0]["state"] in TERMINAL, 10))
        with open(self.logf) as f:
            first = json.load(f)
        self.assertIn(line, first["stdin"])
        # G62: the run asks for its English `about` again in the box language, and its MCP server knows that language
        g = self.auto_goals("schedule")[0]
        self.assertIn("schedule action=reword id=%s" % x["id"], g["text"])
        self.assertEqual(ipc.read_json(os.path.join(self.e.paths.goal_dir(g["id"]), "context.json"))["lang"], "pt-BR")
        self.svc.runtime.proc.terminate()
        os.unlink(self.logf)
        self.assertEqual(self.wait_state(self.goal("how is it going?", "web"))["state"], "done")
        with open(self.logf) as f:
            second = json.load(f)
        self.assertNotEqual(second["pid"], first["pid"], "a new brain process")
        self.assertIn(line, second["stdin"])

    def test_a_quiet_run_is_stored_evented_and_kept_in_the_automations_history(self):
        self.script([{"tool": "done", "args": {"summary": "Nothing changed.", "quiet": True}}])
        self.start()

        def make(d):
            x = self.A.new_schedule(d, time.time(), "look at the tabs", every="10m")
            x["next"] = time.time() - 1
            return x
        x = self.add(make)
        self.assertTrue(_wait_for(lambda: self.auto_goals("schedule") and self.auto_goals("schedule")[0]["state"] in TERMINAL, 10))
        g = self.auto_goals("schedule")[0]
        self.assertEqual((g["state"], g["quiet"]), ("done", True))
        last = [e for e in ipc.read_jsonl(os.path.join(self.e.paths.goals, g["id"], "events.jsonl")) if e.get("type") == "state"][-1]
        self.assertIs(last.get("quiet"), True)
        self.assertTrue(_wait_for(lambda: self.A.find(self.A.load(self.e.paths), x["id"]).get("history"), 10))
        h = self.A.find(self.A.load(self.e.paths), x["id"])["history"]
        self.assertEqual([(e["run"], e["state"], e["quiet"], e["summary"]) for e in h], [(1, "done", True, "Nothing changed.")])

    def test_a_run_that_said_something_is_not_quiet_in_the_goal_its_event_and_the_history(self):
        q = {"tool": "done", "args": {"summary": "alpha finished.", "quiet": True}}
        self.script([{"tool": "say", "args": {"text": "alpha finished"}}, q, q])      # quiet refused once, then insisted on
        self.start()

        def make(d):
            x = self.A.new_schedule(d, time.time(), "report alpha", every="10m")
            x["next"] = time.time() - 1
            return x
        x = self.add(make)
        self.assertTrue(_wait_for(lambda: self.auto_goals("schedule") and self.auto_goals("schedule")[0]["state"] in TERMINAL, 10))
        g = self.auto_goals("schedule")[0]
        self.assertEqual((g["state"], g["quiet"]), ("done", False))
        last = [e for e in ipc.read_jsonl(os.path.join(self.e.paths.goals, g["id"], "events.jsonl")) if e.get("type") == "state"][-1]
        self.assertNotIn("quiet", last)
        self.assertTrue(_wait_for(lambda: self.A.find(self.A.load(self.e.paths), x["id"]).get("history"), 10))
        self.assertIs(self.A.find(self.A.load(self.e.paths), x["id"])["history"][0]["quiet"], False)

    def test_a_timer_run_lost_in_a_restart_is_in_its_automation_s_history(self):
        """G32: the run number was counted when it fired; the history says what became of it instead of skipping it"""
        def make(d):
            x = self.A.new_schedule(d, time.time(), "look at the tabs", every="10m")
            x["runs"] = 3
            return x
        x = self.add(make)
        gid = "%s-s-1" % x["id"]
        os.makedirs(self.e.paths.goal_dir(gid), mode=0o700)
        ipc.write_json(os.path.join(self.e.paths.goal_dir(gid), "state.json"),
                       dict(id=gid, source="schedule", session="default", text="[automation]\nlook at the tabs", state="running", created=time.time() - 9,
                            started=time.time() - 8, automation=x["id"], **self.A.run_fields(dict(x, runs=2), "", time.time())))
        self.start()
        self.assertEqual(self.state(gid)["error_code"], "lost")
        h = self.A.find(self.A.load(self.e.paths), x["id"])["history"]
        self.assertEqual([(e["run"], e["goal"], e["state"], e["summary"], e["error_code"]) for e in h],
                         [(3, gid, "lost", "cut short by a restart", "lost_run")], "the Studio words the reason from its code")

    def test_a_schedule_run_queued_when_the_sysop_died_is_replaced_by_one_late_run_and_the_next_is_a_minute_on(self):
        """G77: killed while a goal ran and a 1-minute schedule's run waited behind it, the sysop came back and ran that schedule twice, 19 s
        apart. The waiting run is now lost to the history and the schedule fires once after the grace, said late, its next time a period on."""
        os.environ["SWARMBOX_SYSOP_START_GRACE"] = "0.5"      # undone by the patch of setUp

        def make(d):
            x = self.A.new_schedule(d, time.time(), "look at the tabs", every="10m")
            x["every"], x["runs"], x["next"] = 60.0, 3, time.time() + 40     # its run 3 fired 20 s ago and waited
            return x
        x = self.add(make)
        user, gid = "u-1", "%s-s-1" % x["id"]
        for g, st in ((user, dict(source="web", text="wait 30 s and tell me the time", state="running", created=time.time() - 25,
                                  started=time.time() - 24)),
                      (gid, dict(source="schedule", text="[automation]\nlook at the tabs", state="queued", created=time.time() - 20,
                                 automation=x["id"], **self.A.run_fields(dict(x, runs=2), "", time.time())))):
            os.makedirs(self.e.paths.goal_dir(g), mode=0o700)
            ipc.write_json(os.path.join(self.e.paths.goal_dir(g), "state.json"), dict(st, id=g, session="default"))
        self.start()
        self.assertEqual((self.state(gid)["state"], self.state(gid)["error_code"]), ("failed", "lost"), "not queued again")
        self.assertTrue(_wait_for(lambda: [g for g in self.auto_goals("schedule") if g["id"] != gid and g["state"] in TERMINAL], 10))
        time.sleep(1.5)                                  # many turns of the automations' thread, well past the grace
        runs = [g for g in self.auto_goals("schedule") if g["id"] != gid]
        self.assertEqual(len(runs), 1, "one run of the schedule, not the waiting one and the late one")
        self.assertEqual(runs[0]["run"], 4)
        self.assertRegex(runs[0]["reason"], r"^late: due ")
        rec = self.A.find(self.A.load(self.e.paths), x["id"])
        self.assertGreaterEqual(rec["next"], runs[0]["started"] + 59, "the next run is a minute on, not on the old grid")
        self.assertTrue(_wait_for(lambda: len(self.A.find(self.A.load(self.e.paths), x["id"]).get("history") or []) == 2, 10))
        h = self.A.find(self.A.load(self.e.paths), x["id"])["history"]
        self.assertEqual([(e["run"], e["state"]) for e in h], [(3, "lost"), (4, "done")])
        self.assertEqual([e["goal"] for e in self.events("requeued")], [], "nothing was queued again")

    def test_a_schedule_whose_last_goal_still_runs_is_skipped(self):
        step, release = self.gate()
        self.script([step, {"tool": "done", "args": {"summary": "ok"}}])
        self.start()

        def make(d):
            x = self.A.new_schedule(d, time.time(), "p", every="1m")
            x["next"] = time.time() - 1
            return x
        x = self.add(make)
        self.assertTrue(_wait_for(lambda: any(g["state"] == "running" for g in self.auto_goals("schedule")), 10))

        def due_again(d):
            self.A.find(d, x["id"])["next"] = time.time() - 1
        self.add(due_again)
        ok = _wait_for(lambda: [e["phase"] for e in self.sysevents()] == ["skipped"], 10)
        self.assertTrue(ok, [(e["phase"], e.get("why")) for e in self.sysevents()])
        ev = self.sysevents()[0]          # by name, with its cadence and why as data for the page to word (G15)
        self.assertEqual((ev["name"], ev["of"], ev["every"], ev["why_code"]), ("Schedule every 1 min", "schedule", 60.0, "still_running"))
        release()
        self.assertTrue(_wait_for(lambda: self.auto_goals("schedule")[0]["state"] == "done", 10))
        self.assertEqual(len(self.auto_goals("schedule")), 1, "no goal piled up")

    def test_a_brain_that_is_not_logged_in_pauses_the_automations_once_and_a_goal_that_works_resumes_them(self):
        """G37: 3 runs in a row fail on login, then every active automation pauses with the reason, told once (a notify, a system event,
        the reply of the 3rd run); no run follows; a typed goal that succeeds resumes them"""
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_MODE"] = "notloggedin"
        self.start()
        x = self.add(lambda d: self.A.new_schedule(d, time.time(), "look at the tabs", every="1m"))
        mine = self.add(lambda d: self.A.new_schedule(d, time.time(), "a paused one", every="1m"))
        self.add(lambda d: self.A.set_state(d, mine["id"], "pause", time.time()))

        def due(d):
            self.A.find(d, x["id"])["next"] = time.time() - 1
        for n in (1, 2, 3):
            self.add(due)
            ok = _wait_for(lambda: len(self.auto_goals("schedule")) == n and self.auto_goals("schedule")[-1]["state"] in TERMINAL, 10)
            self.assertTrue(ok, self.auto_goals("schedule"))
        runs = self.auto_goals("schedule")
        self.assertEqual([g["state"] for g in runs], ["failed"] * 3)
        self.assertEqual([g.get("error_code") for g in runs], ["brain_login", "brain_login", "brain_paused_login"])
        rec = self.A.find(self.A.load(self.e.paths), x["id"])
        self.assertEqual((rec["state"], rec.get("why")), ("paused", "brain: not logged in"))
        self.assertEqual([e["phase"] for e in self.sysevents()], ["paused"])
        self.assertEqual(self.sysevents()[-1]["ids"], [x["id"]], "the one a person paused is not the breaker's")
        self.assertEqual(len(self.sysevents("notify")), 1)
        self.add(due)
        time.sleep(0.3)
        self.assertEqual(len(self.auto_goals("schedule")), 3, "no run while paused")

        os.environ.pop("SWARMBOX_TEST_FAKE_CLAUDE_MODE")
        self.assertEqual(self.wait_state(self.goal("hello", "web"))["state"], "done")
        d = self.A.load(self.e.paths)
        self.assertEqual((self.A.find(d, x["id"])["state"], self.A.find(d, mine["id"])["state"]), ("active", "paused"))
        self.assertNotIn("why", self.A.find(d, x["id"]))
        self.assertEqual([e["phase"] for e in self.sysevents()][-1], "resumed")
        self.assertEqual(len(self.sysevents("notify")), 1)

    def test_a_run_seen_over_is_already_in_its_history_and_the_next_due_time_fires_at_once(self):
        """A run's goal is over in its state.json only once its run is in the automation's history: a schedule due again in that moment
        fires, instead of being skipped as still running until its next period (which made the G37 test fail on a busy box)"""
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_MODE"] = "notloggedin"     # fails at once, 2 in a row stay under the breaker
        self.start()
        x = self.add(lambda d: self.A.new_schedule(d, time.time(), "look at the tabs", every="1m"))

        def due(d):
            self.A.find(d, x["id"])["next"] = time.time() - 1
        for n in (1, 2):
            self.add(due)
            ok = _wait_for(lambda: len(self.auto_goals("schedule")) == n and self.auto_goals("schedule")[-1]["state"] in TERMINAL, 10, 0.002)
            self.assertTrue(ok, self.auto_goals("schedule"))
            rec = self.A.find(self.A.load(self.e.paths), x["id"])
            self.assertEqual([h["run"] for h in rec.get("history") or []], list(range(1, n + 1)), "the run is recorded before it is seen over")
        self.assertEqual([e["phase"] for e in self.sysevents()], [], "no run was skipped as still running")

    @unittest.skipUnless(shutil.which("node"), "needs node")
    def test_a_brain_out_of_quota_pauses_the_automations_and_the_studio_s_snapshot_says_why(self):
        """G37, G61: 3 runs that fail on the CLI's usage limit trip the breaker as quota (brain.error_class), and the snapshot the Studio
        reads (sysop-store.mjs) has the schedule paused with the reason, the 3rd run's code and one notify"""
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_MODE"] = "quota"
        self.start()
        x = self.add(lambda d: self.A.new_schedule(d, time.time(), "look at the tabs", every="1m"))

        def due(d):
            self.A.find(d, x["id"])["next"] = time.time() - 1
        for n in (1, 2, 3):
            self.add(due)
            ok = _wait_for(lambda: len(self.auto_goals("schedule")) == n and self.auto_goals("schedule")[-1]["state"] in TERMINAL, 10)
            self.assertTrue(ok, self.auto_goals("schedule"))
        self.assertIn("usage limit", self.auto_goals("schedule")[0]["error"])
        store = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "container", "web", "herdr", "sysop-store.mjs")
        js = ("import { readSysopSnapshot } from %s; const s = readSysopSnapshot([]); console.log(JSON.stringify({"
              "autos: s.automations.map((a) => [a.state, a.why]), codes: s.turns.map((t) => t.error_code),"
              "until: s.turns.map((t) => t.error_until),"
              "notify: s.events.filter((e) => e.kind === 'notify').map((e) => [e.code, e.auto, e.until, e.id]),"
              "pause: s.events.filter((e) => e.phase === 'paused').map((e) => [e.notify, e.until]),"
              "by: s.automations.map((a) => [a.paused_by, a.paused_until]) }))" % json.dumps(os.path.abspath(store)))
        r = subprocess.run(["node", "--input-type=module", "-e", js], capture_output=True, text=True, timeout=30,
                           env=dict(os.environ, HOME=self.e.env["HOME"]))
        self.assertEqual(r.returncode, 0, r.stderr)
        got = json.loads(r.stdout)
        self.assertEqual(got["autos"], [["paused", "brain: out of quota"]])
        self.assertEqual(got["codes"], ["brain_quota", "brain_quota", "brain_paused_quota"])     # G64: the code and when it comes back
        self.assertEqual(got["until"], [1796700000000] * 3)
        self.assertEqual(self.auto_goals("schedule")[0]["error_until"], 1796700000)
        # G65: one notify, with a code, the names and until for the page to word; the pause event links to it; the row knows its pauser
        [(code, names, until, nid)] = got["notify"]
        self.assertEqual((code, names, until), ("brain_paused_quota", self.A.name_of(x), 1796700000000))
        self.assertEqual(got["pause"], [[nid, 1796700000000]])
        self.assertEqual(got["by"], [["brain", 1796700000000]])

    def test_a_run_out_of_quota_does_not_use_up_a_run_limit(self):
        """G82: "stop after 1 run" whose run fails on the brain's quota is still active, the failure in its count, so it runs again"""
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_MODE"] = "quota"
        self.start()

        def make(d):
            x = self.A.new_schedule(d, time.time(), "reply pulse ok", every="1m", max_runs=1)
            x["next"] = time.time() - 1
            return x
        x = self.add(make)
        self.assertTrue(_wait_for(lambda: self.A.find(self.A.load(self.e.paths), x["id"]).get("history"), 10))
        time.sleep(0.3)                                   # a turn of the automations' thread, which ends what made its runs
        rec = self.A.find(self.A.load(self.e.paths), x["id"])
        self.assertEqual((rec["state"], rec["runs"], rec["counted"], rec["ok_runs"], rec["failed_runs"]), ("active", 1, 0, 0, 1))

    def test_a_trigger_fires_when_its_tab_becomes_blocked(self):
        self.tabs.tabs["@2"]["status"] = {"state": "working"}
        self.start()
        x = self.add(lambda d: self.A.new_trigger(d, time.time(), "answer what it asks", "@2", "1:agent", "blocked"))
        self.assertTrue(_wait_for(lambda: x["id"] in self.svc.watch.seen, 10))      # the first look
        self.assertEqual(self.auto_goals("trigger"), [])
        self.tabs.tabs["@2"]["status"] = {"state": "blocked"}
        self.assertTrue(_wait_for(lambda: self.auto_goals("trigger") and self.auto_goals("trigger")[0]["state"] in TERMINAL, 10))
        g = self.auto_goals("trigger")[0]
        self.assertIn("the tab became blocked (it was working)", g["text"])
        self.assertEqual(self.A.find(self.A.load(self.e.paths), x["id"])["runs"], 1)

    def test_a_trigger_whose_tab_is_gone_ends(self):
        self.start()
        x = self.add(lambda d: self.A.new_trigger(d, time.time(), "p", "@2", "1:agent", "idle"))
        self.assertTrue(_wait_for(lambda: x["id"] in self.svc.watch.seen, 10))      # the first look saw the tab
        del self.tabs.tabs["@2"]
        self.assertTrue(_wait_for(lambda: self.A.find(self.A.load(self.e.paths), x["id"])["state"] == "ended", 10))
        self.assertEqual(self.A.find(self.A.load(self.e.paths), x["id"])["why"], "its tab is gone")

    def test_a_message_typed_while_a_goal_runs_reaches_it_at_its_next_tool_call(self):
        step, release = self.gate()
        self.script([{"tool": "box_state"}, step, {"tool": "box_state"}, {"tool": "done", "args": {"summary": "ok"}}])
        self.start()
        a = self.goal("look at the tabs", "web")
        self.assertTrue(_wait_for(lambda: os.path.exists(self.out) and "box_state" in read(self.out), 10))
        b = self.goal("no, only the agent", "web")
        # `queued` is written before the message is given to the running goal (its steer.jsonl): released at `queued`, the goal could make
        # its next tool call before the message was there, end without it, and the message then ran as a goal of its own (right, but not this case)
        steer = os.path.join(self.e.paths.goals, a, "steer.jsonl")
        self.assertTrue(_wait_for(lambda: os.path.exists(steer) and b in read(steer), 10), "the message was not given to the running goal")
        release()
        self.assertEqual(self.wait_state(a)["state"], "done")
        self.assertEqual(self.wait_state(b)["state"], "done")
        self.assertEqual(self.state(b)["summary"], "Passed to the goal that was running.")
        results = [json.loads(x) for x in read(self.out).splitlines()]
        self.assertIn('"no, only the agent" (web)', results[1]["text"], "the next tool result carried it")
        self.assertEqual(sum(1 for r in results if r["tool"] == "done"), 1, "it was not run again as a goal of its own")

    def test_a_message_the_goal_never_took_runs_after_it(self):
        step, release = self.gate()
        self.script([{"tool": "box_state"}, step, {"tool": "done", "args": {"summary": "ok"}}])
        self.start()
        a = self.goal("first", "web")
        self.assertTrue(_wait_for(lambda: os.path.exists(self.out) and "box_state" in read(self.out), 10))
        b = self.goal("second", "panel")
        release()
        self.assertEqual(self.wait_state(a)["state"], "done")
        self.assertEqual(self.wait_state(b)["state"], "done")
        self.assertNotEqual(self.state(b)["summary"], "Passed to the goal that was running.", "it ran as a goal of its own")
        with open(self.logf) as f:
            self.assertIn("The goal now (panel):\nsecond", json.load(f)["stdin"])

    def due_schedule(self, prompt="the slow run"):
        def make(d):
            x = self.A.new_schedule(d, time.time(), prompt, every="10m")
            x["next"] = time.time() - 1
            return x
        return self.add(make)

    def test_a_message_typed_during_a_timer_run_is_answered_in_its_own_turn_while_the_run_goes_on(self):
        mine = "fb-%d" % (self.bus.counter + 1)       # the id the user's goal will get (the fake bus numbers them)
        step, release = self.gate()
        open(step["waitfile"] + ".x", "w").close()       # the next gate gets another name (gate() names one by the files of the folder)
        step2, release2 = self.gate()
        self.script([{"tool": "box_state"}, step, {"tool": "box_state"}, {"tool": "answer", "args": {"goal": mine, "text": "3 tabs are open."}},
                     step2, {"tool": "done", "args": {"summary": "run over"}}])
        self.start()
        self.due_schedule()
        self.assertTrue(_wait_for(lambda: os.path.exists(self.out) and "box_state" in read(self.out), 10))
        run = self.auto_goals("schedule")[0]["id"]
        b = self.goal("how many tabs are open?", "web")
        self.assertEqual(b, mine)
        steer = os.path.join(self.e.paths.goals, run, "steer.jsonl")
        self.assertTrue(_wait_for(lambda: os.path.exists(steer) and b in read(steer), 10), "it was given to the run, not queued")
        release()
        st = self.wait_state(b)
        self.assertEqual((st["state"], st["summary"]), ("done", "3 tabs are open."))
        self.assertEqual(self.state(run)["state"], "running", "the run goes on")
        release2()
        self.assertEqual(self.wait_state(run)["summary"], "run over")
        results = [json.loads(x) for x in read(self.out).splitlines()]
        self.assertEqual(sum(1 for r in results if r["tool"] == "done"), 1, "it was not run again as a goal of its own")

    def test_a_message_a_timer_run_did_not_answer_runs_first_after_it(self):
        step, release = self.gate()
        self.script([{"tool": "box_state"}, step, {"tool": "box_state"}, {"tool": "done", "args": {"summary": "ok"}}])
        self.start()
        self.due_schedule()
        self.assertTrue(_wait_for(lambda: os.path.exists(self.out) and "box_state" in read(self.out), 10))
        run = self.auto_goals("schedule")[0]["id"]
        b = self.goal("how many tabs are open?", "web")
        self.assertTrue(_wait_for(lambda: b in read(os.path.join(self.e.paths.goals, run, "steer.jsonl")), 10))
        c = self.goal("from a script", "cli")
        self.assertTrue(_wait_for(lambda: [q["id"] for q in self.status()["queue"]] == [c], 10))
        release()       # the run takes the message (its next tool result) and ends without an answer
        self.assertEqual(self.wait_state(run)["state"], "done")
        self.assertEqual(self.wait_state(b)["state"], "done")
        self.assertEqual(self.wait_state(c)["state"], "done")
        self.assertNotEqual(self.state(b)["summary"], "Passed to the goal that was running.", "it ran as a goal of its own")
        self.assertLess(self.state(b)["started"], self.state(c)["started"], "first in the queue")

    def test_a_typed_message_goes_ahead_of_queued_timer_runs_and_behind_the_users_own_goals(self):
        step, release = self.gate()
        self.script([{"tool": "box_state"}, step, {"tool": "done", "args": {"summary": "ok"}}])
        self.start()
        a = self.goal("from a script", "cli")       # not a goal a message is given to: what comes next waits in the queue
        self.assertTrue(_wait_for(lambda: os.path.exists(self.out) and "box_state" in read(self.out), 10))
        self.due_schedule()
        self.assertTrue(_wait_for(lambda: len(self.status()["queue"]) == 1, 10))
        run = self.status()["queue"][0]["id"]
        b = self.goal("first question", "web")
        c = self.goal("second question", "panel")
        self.assertTrue(_wait_for(lambda: [q["id"] for q in self.status()["queue"]] == [b, c, run], 10), self.status()["queue"])
        release()
        for g in (a, b, c, run):
            self.assertEqual(self.wait_state(g)["state"], "done")
        self.assertLess(self.state(b)["started"], self.state(c)["started"])
        self.assertLess(self.state(c)["started"], self.state(run)["started"])

    def test_a_timer_run_queued_behind_the_running_one_does_not_hold_a_message_back(self):
        step, release = self.gate()
        self.script([{"tool": "box_state"}, step, {"tool": "box_state"}, {"tool": "done", "args": {"summary": "ok"}}])
        self.start()
        self.due_schedule("the slow run")
        self.assertTrue(_wait_for(lambda: os.path.exists(self.out) and "box_state" in read(self.out), 10))
        run = self.auto_goals("schedule")[0]["id"]
        self.due_schedule("the next run")
        self.assertTrue(_wait_for(lambda: len(self.status()["queue"]) == 1, 10))
        b = self.goal("how many tabs are open?", "web")
        steer = os.path.join(self.e.paths.goals, run, "steer.jsonl")
        self.assertTrue(_wait_for(lambda: os.path.exists(steer) and b in read(steer), 10), "given to the running run, not queued behind the next")
        release()
        self.assertEqual(self.wait_state(b)["state"], "done")

    def test_a_goal_from_a_script_still_waits_in_the_queue(self):
        step, release = self.gate()
        self.script([{"tool": "box_state"}, step, {"tool": "done", "args": {"summary": "ok"}}])
        self.start()
        a = self.goal("first", "web")
        self.assertTrue(_wait_for(lambda: os.path.exists(self.out) and "box_state" in read(self.out), 10))
        b = self.goal("from a script", "cli")
        self.assertTrue(_wait_for(lambda: [q["id"] for q in self.status()["queue"]] == [b], 10))
        release()
        self.assertEqual(self.wait_state(b)["state"], "done")
        self.assertFalse(os.path.exists(os.path.join(self.e.paths.goals, a, "steer.jsonl")))

    def test_the_notes_of_the_sysop_come_with_each_goal(self):
        from swarmbox_sysop import notes
        notes.write(self.e.paths, "agy-quota", "the quota of agy resets at 14:00")
        self.start()
        self.wait_state(self.goal("hi", "web"))
        with open(self.logf) as f:
            heard = json.load(f)["stdin"]
        self.assertIn("[your notes", heard)
        self.assertIn("agy-quota", heard)
        self.assertIn("the quota of agy resets at 14:00", heard)

    def test_a_bad_note_leaves_the_goals_running_and_is_named_once(self):
        from swarmbox_sysop import notes
        notes.write(self.e.paths, "agy-quota", "the quota of agy resets at 14:00")
        with open(os.path.join(notes.folder(self.e.paths), "latin.md"), "wb") as f:
            f.write(b"caf\xe9\n")
        os.mkdir(os.path.join(notes.folder(self.e.paths), "x.md"))
        self.start()
        logs = []
        self.svc.log = logs.append
        for text in ("hi", "again"):
            self.assertEqual(self.wait_state(self.goal(text, "web"))["state"], "done")
        with open(self.logf) as f:
            self.assertIn("agy-quota", json.load(f)["stdin"])
        self.assertEqual(len([m for m in logs if "x.md" in m]), 1, logs)


class QuietBackstop(unittest.TestCase):
    def test_finish_finds_an_effect_in_the_calls_even_when_done_json_says_quiet(self):
        g = service.Goal("g1", "schedule", "look", time.time)
        done = {"summary": "Nothing changed.", "quiet": True}
        reads = [{"tool": "read_tab", "args": {}, "is_error": False}, {"tool": "run", "args": {}, "is_error": True}]
        self.assertTrue(service.quiet_of(g, done, reads), "a read and a refused run are no effect")
        self.assertFalse(service.quiet_of(g, done, reads + [{"tool": "tab", "args": {"action": "open"}, "is_error": False}]))
        self.assertEqual(service.loud_because(done, reads + [{"tool": "tab", "args": {"action": "open"}, "is_error": False}]), ["tab open"])


class SingleInstance(Base):
    def test_a_probe_of_the_lock_at_the_moment_of_the_start_does_not_cost_the_service(self):
        """`running()` (the panel, status, prepare.sh) takes the lock for an instant when it is free. A start that met it said "already running" and left no
        service at all (seen once in the end-to-end test of version 1). The start tries again for a moment; a live service still refuses a second one."""
        svc = service.Service(self.e.cfg(countdown=0), self.e.paths, log=lambda m: None)
        svc.paths.make()
        probe = os.open(svc.paths.lock, os.O_RDWR | os.O_CREAT, 0o600)
        import fcntl
        fcntl.flock(probe, fcntl.LOCK_EX | fcntl.LOCK_NB)
        threading.Timer(0.04, lambda: os.close(probe)).start()
        t = time.time()
        self.assertTrue(svc.acquire(), "a lock held for 0.04 s by a probe is not a running service")
        self.assertGreaterEqual(time.time() - t, 0.03)
        os.close(svc.lock_fd)

    def test_a_live_service_still_refuses_a_second_one_after_the_wait(self):
        first = service.Service(self.e.cfg(countdown=0), self.e.paths, log=lambda m: None)
        self.assertTrue(first.acquire())
        self.addCleanup(os.close, first.lock_fd)
        second = service.Service(self.e.cfg(countdown=0), self.e.paths, log=lambda m: None)
        t = time.time()
        self.assertFalse(second.acquire(wait=0.04))
        self.assertGreaterEqual(time.time() - t, 0.03)
        self.assertTrue(service.running(self.e.paths))


class StatusFile(Base):
    def test_two_threads_writing_status_json_leave_the_newest_state(self):
        """Found by the end-to-end test of version 1: the reader thread writes status.json when a goal arrives, the main thread when it starts the goal. The state was read
        before the lock-less write, so a slow writer could land LAST with the OLD state (queue 1, no current goal) and the panel showed `1 queued, idle`
        for the whole goal: no countdown, no approval prompt, nothing for the veto key to act on."""
        svc = service.Service(self.e.cfg(countdown=0), self.e.paths, log=lambda m: None)
        svc.paths.make()
        g = service.Goal("g1", "cli", "do it")
        svc.queue.append(g)
        real, slow_first, entered = ipc.write_json, [True], threading.Event()

        def slow_write(path, obj):
            if path == svc.paths.status and slow_first[0]:
                slow_first[0] = False
                entered.set()
                time.sleep(0.02)         # the reader is still writing when the main thread has taken the goal
            real(path, obj)
        ipc.write_json = slow_write
        self.addCleanup(setattr, ipc, "write_json", real)
        reader = threading.Thread(target=svc.status)
        reader.start()
        self.assertTrue(entered.wait(5))
        svc.queue.clear()                # the main thread takes the goal ...
        svc.current = g
        svc.status()                     # ... and writes the new state
        reader.join(5)
        st = self.status()
        self.assertEqual(st["current"], "g1", "the file shows the goal that runs, not the queue of a moment ago: %s" % st)
        self.assertEqual(st["queue"], [])


class Flow(Base):
    def test_the_next_goal_starts_with_the_conversation_so_far_and_the_first_one_has_none(self):
        """a brain has no memory of its own: the goals before it (the words of the user and what the sysop said) go in front of the goal on its stdin"""
        self.start()
        first = self.goal("list the tabs", "voice")
        self.assertEqual(self.wait_state(first)["state"], "done")
        with open(self.logf) as f:
            first_in = json.load(f)["stdin"]
        self.assertIn("[box state (workspace)", first_in)
        self.assertNotIn("[conversation so far", first_in, "no conversation before the first goal")
        self.assertTrue(first_in.endswith("The goal now (voice):\nlist the tabs"), first_in)
        self.assertTrue(first_in.startswith("[The goal was SPOKEN"), "the source of the goal comes first: the system prompt of a resident brain is fixed")
        second = self.goal("and the other one?", "panel")
        self.assertEqual(self.wait_state(second)["state"], "done")
        with open(self.logf) as f:
            got = json.load(f)["stdin"]
        self.assertIn("[box state (workspace)", got)
        self.assertIn("[conversation so far", got)
        for must in ('The user said: "list the tabs"', "you said: finished it", "[end of the conversation so far]", "The goal now (panel):\nand the other one?"):
            self.assertIn(must, got)
        self.assertEqual(self.wait_state(second)["text"], "and the other one?", "the goal itself is kept as the user said it")

    def test_a_goal_runs_to_the_end(self):
        self.start()
        gid = self.goal("list the tabs", "voice")
        st = self.wait_state(gid)
        self.assertEqual(st["state"], "done", st)
        self.assertEqual((st["source"], st["text"], st["summary"], st["error"]), ("voice", "list the tabs", "finished it", ""))
        self.assertEqual([s["text"] for s in st["say"]], ["working"])
        self.assertEqual([c["tool"] for c in st["calls"]], ["say", "done"])
        self.assertEqual(st["steps"], 0)
        self.assertEqual((st["brain"]["exit"], st["brain"]["turns"]), (None, 3), "the resident brain does not exit at the end of a goal")
        self.assertTrue(st["created"] <= st["started"] <= st["ended"])
        with open(self.logf) as f:
            got_in = json.load(f)["stdin"]
        self.assertIn("[box state (workspace)", got_in)
        self.assertTrue(got_in.endswith("The goal now (voice):\nlist the tabs"), got_in)
        ctx = ipc.read_json(os.path.join(self.e.paths.goal_dir(gid), "context.json"))
        self.assertEqual(ctx["asked"], "list the tabs", "an automation this goal creates keeps the user's words (G50)")
        # the state file and the audit file are written one after the other: wait for the last line of the audit
        self.assertTrue(_wait_for(lambda: any(e.get("state") == "done" for e in self.events("state", gid)), 10))
        ev = self.events(goal=gid)             # the audit file has the goal, its states and the end
        self.assertTrue(all(e["source"] == "voice" for e in ev))
        kinds = [(e["event"], e.get("state")) for e in ev if e["event"] in ("goal", "state", "brain")]
        self.assertEqual(kinds, [("goal", None), ("state", "queued"), ("state", "running"), ("brain", None), ("state", "done")])
        self.assertEqual([e["text"] for e in ev if e["event"] == "goal"], ["list the tabs"])
        self.assertEqual([e["tool"] for e in ev if e["event"] == "call"], ["say", "done"])
        self.assertEqual([e["event"] for e in ev if e["event"] in ("say",)], ["say"])

    def test_status_json(self):
        self.start()
        self.assertTrue(_wait_for(lambda: self.status()["bus"] == "connected", 5))
        st = self.status()
        self.assertEqual(st["pid"], os.getpid())
        self.assertEqual((st["bus"], st["current"], st["queue"]), ("connected", None, []))
        self.assertEqual(st["settings"]["autonomy"], "full-auto")
        self.assertEqual(st["settings"]["max_goals"], 5)
        self.assertEqual(st["version"], "1.0.0")

    def test_goals_run_one_at_a_time_in_order_and_the_status_shows_the_queue(self):
        hold, release = self.gate()
        self.script([hold] + DONE)
        self.start()
        a, b, c = self.goal("first"), self.goal("second"), self.goal("third")
        # Service.execute writes status.json (a is current) on purpose a moment before a's state.json says running: wait for both
        self.assertTrue(_wait_for(lambda: (self.status() or {}).get("current") == a and [q["id"] for q in self.status()["queue"]] == [b, c]
                                  and (self.state(a) or {}).get("state") == "running", 10), (self.status(), self.state(a)))
        self.assertEqual((self.state(a)["state"], self.state(b)["state"]), ("running", "queued"))
        self.assertEqual(self.status()["queue"][0]["text"], "second")
        release()
        sts = [self.wait_state(i) for i in (a, b, c)]
        self.assertEqual([s["state"] for s in sts], ["done"] * 3)
        self.assertEqual([s["started"] for s in sts], sorted(s["started"] for s in sts), "in order")
        for i in range(2):
            self.assertLessEqual(sts[i]["ended"], sts[i + 1]["started"] + 0.001, "one at a time")
        self.assertTrue(_wait_for(lambda: self.status()["current"] is None and not self.status()["queue"], 5))

    def test_the_state_waiting_approval_with_the_pending_action(self):
        self.script([{"tool": "run", "args": {"tab": "@1", "command": "rm -rf build"}}, {"tool": "say", "args": {"text": "not allowed"}},
                     {"tool": "done", "args": {"summary": "refused"}}])
        # the approval waits until the test saw the state and refused it: a window of a fixed length could close before a loaded machine looked
        # (the approval that times out: test_sysop_mcp.py)
        self.start(approval_timeout=20, autonomy="auto")
        gid = self.goal("clean the build folder")
        st = self.wait_state(gid, ("waiting_approval",))
        self.assertEqual((st["pending"]["risk"], st["pending"]["mode"], st["pending"]["text"], st["pending"]["tab"]), ("high", "approve", "rm -rf build", "@1"))
        ipc.write_json(os.path.join(self.e.paths.goals, gid, "decision.json"), {"id": st["pending"]["id"], "decision": "deny", "by": "panel"})
        end = self.wait_state(gid)
        self.assertEqual(end["state"], "done")
        self.assertIsNone(end["pending"])
        self.assertEqual(self.tabs.sent, [], "never approved, never typed")
        self.assertEqual([c["is_error"] for c in end["calls"]], [True, False, False])

    def test_by_default_a_high_risk_action_is_sent_without_asking(self):
        """full-auto, the default: what the user asks, the sysop does; the risk is still in the call log"""
        self.script([{"tool": "run", "args": {"tab": "@1", "command": "rm -rf build"}}, {"tool": "done", "args": {"summary": "removed"}}])
        self.start(approval_timeout=20)
        gid = self.goal("clean")
        end = self.wait_state(gid)
        self.assertEqual(end["state"], "done")
        self.assertIsNone(end["pending"])
        self.assertEqual(end["calls"][0]["verdict"]["level"], "high")
        self.assertFalse(end["calls"][0]["is_error"])
        self.assertTrue(self.tabs.sent, "typed without an approval")
        with open(os.path.join(self.e.paths.brain_home, "system-prompt.txt"), encoding="utf-8") as f:
            self.assertIn("autonomy full-auto", f.read())

    def test_a_high_risk_goal_with_a_panel_that_approves(self):
        self.script([{"tool": "run", "args": {"tab": "@1", "command": "rm -rf build"}}, {"tool": "done", "args": {"summary": "removed"}}])
        self.start(approval_timeout=20, autonomy="auto")
        gid = self.goal("clean")
        st = self.wait_state(gid, ("waiting_approval",))
        gdir = os.path.join(self.e.paths.goals, gid)
        ipc.write_json(os.path.join(gdir, "decision.json"), {"id": st["pending"]["id"], "decision": "approve", "by": "panel", "word": "run"})
        self.assertEqual(self.wait_state(gid)["state"], "done")
        self.assertEqual(self.tabs.sent, [("@1", {"run": "rm -rf build"})])

    def test_atomic_approve_and_veto_with_id_and_by(self):
        from swarmbox_sysop import actions
        env = dict(self.e.env, PYTHONPATH=os.path.dirname(os.path.dirname(cli.__file__)))
        self.script([{"tool": "run", "args": {"tab": "@1", "command": "rm -rf build"}}, {"tool": "done", "args": {"summary": "done"}}])
        self.start(approval_timeout=20, autonomy="auto")
        gid = self.goal("clean")
        st = self.wait_state(gid, ("waiting_approval",))
        aid = st["pending"]["id"]
        self.assertEqual(aid, "%s:p1" % gid)
        gdir = os.path.join(self.e.paths.goals, gid)
        dec = os.path.join(gdir, "decision.json")
        # Mismatched --id on approve & veto: exit 8, approval_expired, no decision.json, running goal not stopped
        for cmd in ("approve", "veto"):
            p = subprocess.run([sys.executable, "-m", "swarmbox_sysop", cmd, "--id", "wrong:p9", "--by", "web"],
                               env=env, capture_output=True, text=True, timeout=10)
            self.assertEqual(p.returncode, actions.EXIT_APPROVAL_EXPIRED, p.stderr)
            self.assertIn("approval_expired", p.stderr)
            self.assertFalse(os.path.exists(dec))
        # Goal is still waiting for the real approval
        self.assertEqual(ipc.read_json(os.path.join(gdir, "pending_action.json"))["id"], aid)
        # Matching --id and --by approves cleanly and records decided_by + outcome
        p = subprocess.run([sys.executable, "-m", "swarmbox_sysop", "approve", "--id", aid, "--by", "d_12345678"],
                           env=env, capture_output=True, text=True, timeout=10)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertEqual(self.wait_state(gid)["state"], "done")
        recs = ipc.read_jsonl(os.path.join(gdir, "approvals.jsonl"))
        self.assertEqual([(r["approval_id"], r["outcome"], r["decided_by"]) for r in recs], [(aid, "allowed", "d_12345678")])

    def test_agent_source_steers_running_interactive_goal(self):
        self.assertIn("agent", service.INTERACTIVE)
        step, release = self.gate()
        self.script([{"tool": "box_state"}, step, {"tool": "done", "args": {"summary": "ok"}}])
        self.start()
        a = self.goal("first", "web")
        self.assertTrue(_wait_for(lambda: os.path.exists(self.out) and "box_state" in read(self.out), 10))
        b = self.goal("steer from agent", "agent")
        steer = os.path.join(self.e.paths.goals, a, "steer.jsonl")
        self.assertTrue(_wait_for(lambda: os.path.exists(steer) and b in read(steer), 10))
        release()
        self.assertEqual(self.wait_state(a)["state"], "done")

    def test_goal_client_id_persisted_in_state_json(self):
        env = dict(self.e.env, PYTHONPATH=os.path.dirname(os.path.dirname(cli.__file__)))
        self.script([{"tool": "done", "args": {"summary": "ok"}}])
        self.start()
        cid = "01941234-5678-7abc-8def-0123456789ab"
        p = subprocess.run([sys.executable, "-m", "swarmbox_sysop", "goal", "--source", "app", "--client-id", cid, "hi"],
                           env=env, capture_output=True, text=True, timeout=10)
        self.assertEqual(p.returncode, 0, p.stderr)
        gid = p.stdout.strip().splitlines()[-1]
        st = self.wait_state(gid)
        self.assertEqual(st["client_id"], cid)
        # Invalid --client-id rejected with exit 2
        bad = subprocess.run([sys.executable, "-m", "swarmbox_sysop", "goal", "--client-id", "bad id!", "hi"],
                             env=env, capture_output=True, text=True, timeout=10)
        self.assertEqual(bad.returncode, 2)


class BareToolNames(Base):
    """G73: a call the brain made by a bare name is refused by the CLI and did nothing: the goal is given once more with the full
    names; a turn that never calls done ends incomplete, not done."""
    NOTE = "No such tool available"

    def bare_then_full(self):
        make = {"action": "create", "every": "10m", "prompt": "look at the tabs", "about": "Looks at the tabs", "name": "Watch"}
        self.script([{"bare": "schedule", "args": make, "unless_goal": self.NOTE}, {"bare": "done", "args": {"summary": "x"}, "unless_goal": self.NOTE},
                     {"text": "The scheduling tool isn't available in this session.", "unless_goal": self.NOTE},
                     {"tool": "schedule", "args": make, "if_goal": self.NOTE}, {"tool": "done", "args": {"summary": "Watch runs every 10 min"}, "if_goal": self.NOTE}])

    def test_a_bare_tool_name_is_retried_once_with_the_full_names_and_ends_done(self):
        self.bare_then_full()
        self.start()
        gid = self.goal("watch my tabs every 10 minutes", "web")
        st = self.wait_state(gid)
        self.assertEqual((st["state"], st["summary"], st["error_code"]), ("done", "Watch runs every 10 min", ""), st)
        self.assertEqual(st["brain"]["retried"], ["schedule", "done"])
        with open(self.logf) as f:
            log = json.load(f)
        self.assertEqual(log["goals"], 2, "one goal, one retry: the resident brain got a second message")
        self.assertIn("mcp__sysop__schedule", log["stdin"])
        self.assertEqual(len(automations.load(self.e.paths)["items"]), 1, "the refused call did nothing: one schedule, made by the retry")
        gdir = os.path.join(self.e.paths.goals, gid)
        self.assertTrue(os.path.exists(os.path.join(gdir, "stream.1.jsonl")), "the refused attempt's stream stays on disk")
        audit = self.read(self.e.paths.audit)
        self.assertEqual(audit.count('"retry"'), 1, audit)

    def test_a_bare_tool_name_refused_again_is_not_retried_twice_and_ends_incomplete(self):
        self.script([{"bare": "done", "args": {"summary": "x"}}])
        self.start()
        st = self.wait_state(self.goal("hello", "web"))
        self.assertEqual((st["state"], st["error_code"]), ("failed", "incomplete"), st)
        self.assertEqual(st["brain"]["retried"], ["done"])
        self.assertEqual(st["brain"]["refused_tools"], ["done"])
        with open(self.logf) as f:
            self.assertEqual(json.load(f)["goals"], 2)

    def test_a_turn_without_done_ends_incomplete_with_its_words_as_the_reply(self):
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_MODE"] = "quiet"
        self.start()
        gid = self.goal("hello", "web")
        st = self.wait_state(gid)
        self.assertEqual((st["state"], st["error_code"], st["summary"]), ("failed", "incomplete", "nothing to do"), st)
        self.assertNotIn("retried", st["brain"], "nothing was refused: no retry")
        ev = [e for e in events.read(os.path.join(self.e.paths.goals, gid, "events.jsonl")) if e["type"] == "state"]
        self.assertEqual((ev[-1]["state"], ev[-1]["error_code"]), ("failed", "incomplete"), "the live stream says it too")


class Accept(Base):
    """What the reader does with an envelope (Service.accept): the label of the source, the goals that are refused, the queue limit. No brain runs."""

    def setUp(self):
        super().setUp()
        self.svc = service.Service(self.e.cfg(max_goals=2), self.e.paths, log=lambda m: None)
        self.e.paths.make()
        self.n = 0

    def accept(self, body="x", source="cli", **env):
        self.n += 1
        self.svc.accept(dict({"v": 1, "id": "e%d" % self.n, "topic": "goal", "source": source, "body": body}, **env))
        return self.state("e%d" % self.n)

    def test_the_source_is_a_clean_label(self):
        for src, want in (("VOICE", "voice"), ("evil\nsource", "evil_source"), ("", "unknown"), ("x" * 100, "x" * 32)):
            self.assertEqual(self.accept(source=src)["source"], want)

    def test_a_plain_text_body_is_a_goal_and_the_text_is_stripped(self):
        self.assertEqual(self.accept("  run the tests ")["text"], "run the tests")
        self.assertEqual(self.accept({"text": "from a map"})["text"], "from a map")

    def test_bad_goals_fail_with_their_reason_and_keep_no_big_text(self):
        cases = [({"text": ""}, "no text"), ({"text": "   "}, "no text"), ({"nope": 1}, "no text"), (5, "no text"), (None, "no text"), (["a"], "no text"),
                 ({"text": 5}, "no text"), ({"text": "x" * 5000}, "5000 characters")]
        for body, why in cases:
            st = self.accept(body)
            self.assertEqual(st["state"], "failed", body)
            self.assertIn(why, st["error"])
            self.assertLessEqual(len(st["text"]), 200)
        self.assertEqual(len(self.svc.queue), 0)

    def test_the_queue_limit_drops_the_goals_over_it_and_counts_them(self):
        got = [self.accept("g%d" % i)["state"] for i in range(5)]
        self.assertEqual(got, ["queued", "queued", "failed", "failed", "failed"])
        self.assertIn("queue is full", self.state("e3")["error"])
        self.assertEqual(self.svc.rejected, 3)
        self.assertEqual(len(self.events("rejected")), 3)

    def test_a_newer_envelope_version_and_garbage_are_ignored(self):
        for env in ({"v": 2, "id": "x", "topic": "goal", "body": {"text": "hi"}}, {"_bad": True}, [1, 2], "text", {"v": "1", "body": "x"}):
            self.svc.accept(env)
        self.assertEqual(len(self.events("rejected")), 5)
        self.assertEqual(len(self.svc.queue), 0)


class TopicAndGroup(Base):
    def test_the_defaults_are_the_topic_goal_and_the_group_sysop(self):
        self.start()
        self.assertEqual(self.bus.sub_reqs, [("goal", "sysop")])
        self.assertEqual(self.status()["settings"]["topic"], "goal")
        self.assertEqual(self.status()["settings"]["group"], "sysop")

    def test_the_service_listens_where_its_settings_say(self):
        self.start(topic="ops.goals", group="night")
        self.assertEqual(self.bus.sub_reqs, [("ops.goals", "night")])
        r = self.bus.publish_goal("on the default topic", topic="goal")
        self.assertEqual(r.get("err"), "no_subscriber", "nobody listens on `goal` now")
        gid = self.goal("on the topic of the setting", topic="ops.goals")
        self.assertEqual(self.wait_state(gid)["state"], "done")

    def test_a_reconnect_asks_for_the_same_topic_and_group(self):
        self.start(topic="ops", group="g")
        self.bus.stop()
        self.assertTrue(_wait_for(lambda: self.status()["bus"] == "down", 10))
        self.bus.start()
        self.assertTrue(self.bus.wait_subscriber(1, 10))
        self.assertEqual(set(self.bus.sub_reqs), {("ops", "g")})
        self.assertEqual(self.wait_state(self.goal("again", topic="ops"))["state"], "done")

    def test_two_sysops_of_a_group_share_the_goals_one_each(self):
        self.start()
        e2 = ss.Env()
        self.addCleanup(e2.cleanup)
        e2.env["SB_BUS_SOCKET"] = self.e.env["SB_BUS_SOCKET"]
        svc2 = service.Service(e2.cfg(countdown=0), e2.paths, backoff=(0.01, 0.05), log=lambda m: None, popen=_fake_popen)
        ss.fast_cond(svc2, cap=0.01)
        t2 = threading.Thread(target=svc2.run, daemon=True)
        t2.start()
        self.addCleanup(lambda: (svc2.shutdown(), t2.join(15)))
        self.assertTrue(svc2.wait_ready(10))
        self.assertTrue(self.bus.wait_subscriber(2, 10))
        ids = [self.goal("goal %d" % i) for i in range(4)]
        self.assertTrue(_wait_for(lambda: all((self.state(i) or {}).get("state") in TERMINAL for i in ids) or
                                    len([1 for x in audit.read(self.e.paths.audit) if x["event"] == "goal"]) +
                                    len([1 for x in audit.read(e2.paths.audit) if x["event"] == "goal"]) == 4, 20))
        mine = len([1 for x in audit.read(self.e.paths.audit) if x["event"] == "goal"])
        theirs = len([1 for x in audit.read(e2.paths.audit) if x["event"] == "goal"])
        self.assertEqual((mine, theirs), (2, 2), "round robin inside the group: each goal went to ONE sysop")


class Survival(Base):
    def test_a_crashing_brain_fails_its_goal_and_the_next_one_runs(self):
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_MODE"] = "crash"
        self.start()
        a = self.goal("first")
        st = self.wait_state(a)
        self.assertEqual(st["state"], "failed")
        self.assertIn("boom", st["error"])
        os.environ.pop("SWARMBOX_TEST_FAKE_CLAUDE_MODE")
        b = self.goal("second")
        self.assertEqual(self.wait_state(b)["state"], "done")
        self.assertTrue(self.thread.is_alive())

    def test_not_logged_in(self):
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_MODE"] = "notloggedin"
        self.start()
        st = self.wait_state(self.goal("x"))
        self.assertEqual(st["state"], "failed")
        self.assertIn("not logged in", st["error"])
        self.assertIn("/login", st["error"])

    def test_a_missing_brain(self):
        self.start(brain="no-such-brain-q --c {mcp_config}")
        st = self.wait_state(self.goal("x"))
        self.assertEqual(st["state"], "failed")
        self.assertIn("'no-such-brain-q' was not found", st["error"])

    def test_a_bug_inside_a_goal_fails_that_goal_only(self):
        self.start()
        orig = service.brain.build

        def boom(*a, **k):
            service.brain.build = orig
            raise RuntimeError("bug")
        service.brain.build = boom
        self.addCleanup(setattr, service.brain, "build", orig)
        a = self.goal("a")
        st = self.wait_state(a)
        self.assertEqual(st["state"], "failed")
        self.assertEqual((st["error"], st["error_code"]), (service.INTERNAL, "internal"))
        self.assertNotIn("Error:", read(os.path.join(self.e.paths.goals, a, "state.json")))       # the exception's name is in serve.log only
        last = [x for x in ipc.read_jsonl(os.path.join(self.e.paths.goals, a, "events.jsonl")) if x.get("type") == "state"][-1]
        self.assertEqual(last["error_code"], "internal")
        self.assertEqual(self.wait_state(self.goal("b"))["state"], "done")

    def test_the_bus_goes_away_and_comes_back(self):
        self.start()
        self.bus.stop()
        self.assertTrue(_wait_for(lambda: self.status()["bus"] == "down", 10), self.status())
        self.bus.start()
        self.assertTrue(self.bus.wait_subscriber(1, 10), "the service must reconnect by itself")
        self.assertTrue(_wait_for(lambda: self.status()["bus"] == "connected", 5))
        self.assertEqual(self.wait_state(self.goal("after the restart"))["state"], "done")

    def test_the_bus_is_not_there_at_the_start(self):
        self.bus.stop()
        self.svc = service.Service(self.e.cfg(countdown=0), self.e.paths, backoff=(0.01, 0.05), log=lambda m: None, popen=_fake_popen)
        ss.fast_cond(self.svc, cap=0.01)
        self.thread = threading.Thread(target=self.svc.run, daemon=True)
        self.thread.start()
        self.addCleanup(self.end)
        self.assertTrue(self.svc.wait_ready(10))
        self.assertEqual(self.status()["bus"], "down")
        self.bus.start()
        self.assertTrue(self.bus.wait_subscriber(1, 10))
        self.assertEqual(self.wait_state(self.goal("late"))["state"], "done")

    def test_the_bus_dies_in_the_middle_of_a_goal(self):
        hold, release = self.gate()
        self.script([hold, {"tool": "box_state"}, {"tool": "say", "args": {"text": "x"}}] + DONE)
        self.start()
        gid = self.goal("long")
        self.wait_state(gid, ("running",))
        self.bus.stop()
        self.assertTrue(_wait_for(lambda: self.status()["bus"] == "down", 10))
        self.bus.start()
        release()
        st = self.wait_state(gid)
        self.assertEqual(st["state"], "done", st)
        self.assertTrue(_wait_for(lambda: self.bus.wait_subscriber(1, 1), 10))

    def test_the_audit_survives_the_service_and_is_appended_to(self):
        self.start()
        self.wait_state(self.goal("one"))
        n = len(self.events())
        self.end()
        self.start()
        self.wait_state(self.goal("two"))
        self.assertGreater(len(self.events()), n)
        self.assertEqual([e["text"] for e in self.events("goal")], ["one", "two"])

    def test_old_goal_folders_are_pruned(self):
        pth = self.e.paths.make()
        for i in range(60):
            d = os.path.join(pth.goals, "old%02d" % i)
            os.mkdir(d, 0o700)
            os.utime(d, (1000 + i, 1000 + i))
        self.start()
        names = os.listdir(pth.goals)
        self.assertEqual(len(names), service.KEEP_GOALS)
        self.assertIn("old59", names)
        self.assertNotIn("old00", names)


class Stopping(Base):
    def test_stop_interrupts_the_running_goal_keeps_the_brain_and_the_queue(self):
        """G28: Stop (Esc) ends the goal that runs now; the two queued behind it keep their place and run after it"""
        hold, release = self.gate()
        self.script([{"tool": "box_state"}, hold] + DONE)
        # the in-process brain: alive while its process object has not ended (a real process killed for good is
        # test_a_brain_that_ignores_the_interrupt_is_killed_and_the_next_goal_resumes_its_session's subject)
        alive = lambda pid: any(p.pid == pid and p.poll() is None for p in self._fake_procs)  # noqa: E731
        self.start()
        a, b, c = self.goal("a"), self.goal("b"), self.goal("c")
        self.wait_state(a, ("running",))
        _wait_for(lambda: os.path.exists(self.logf), 10)
        with open(self.logf) as f:
            brain_pid = json.load(f)["pid"]
        t0 = time.time()
        ipc.request_stop(self.e.paths)
        self.assertEqual(self.wait_state(a)["state"], "stopped")
        self.assertLess(time.time() - t0, 8)
        self.assertTrue(alive(brain_pid), "an interrupt ends the turn, not the brain")
        self.assertFalse(os.path.exists(self.e.paths.stop_request), "the request was taken")
        self.assertTrue(os.path.exists(os.path.join(self.e.paths.goals, a, "stopped")))
        self.assertEqual(self.state(c)["state"], "queued", "the queue keeps its place")
        release()
        for g in (b, c):
            self.assertEqual(self.wait_state(g)["state"], "done")
        with open(self.logf) as f:
            self.assertEqual(json.load(f)["pid"], brain_pid, "the same brain takes the next goal")
        self.assertIn("stop", [e.get("decision") for e in self.events("decision", a)])

    def test_stop_all_also_drops_the_queue(self):
        hold, release = self.gate()
        self.script([hold] + DONE)
        self.start()
        a, b = self.goal("a"), self.goal("b")
        self.wait_state(a, ("running",))
        _wait_for(lambda: len(self.status()["queue"]) == 1, 5)
        ipc.request_stop(self.e.paths, all=True)
        self.assertEqual(self.wait_state(a)["state"], "stopped")
        st = self.wait_state(b)
        self.assertEqual(st["state"], "stopped")
        self.assertIn("before it started", st["error"])
        self.addCleanup(release)

    def test_a_session_the_brain_cannot_resume_is_cleared_and_the_next_goal_starts_a_new_one(self):
        from swarmbox_sysop import history
        self.e.paths.make()
        history.save_session_id(self.e.paths, "gone-1")
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_MODE"] = "badresume"
        self.start()
        st = self.wait_state(self.goal("a"))
        self.assertEqual(st["state"], "failed")
        self.assertIn("No conversation found", st["error"])
        self.assertEqual(history.session_id(self.e.paths), "", "cleared: it would fail every goal")
        os.environ.pop("SWARMBOX_TEST_FAKE_CLAUDE_MODE")
        self.assertEqual(self.wait_state(self.goal("b"))["state"], "done")
        with open(self.logf) as f:
            self.assertNotIn("--resume", json.load(f)["argv"])

    def short_interrupt_wait(self):
        """a brain that ignores the interrupt is killed INTERRUPT_WAIT (3 s) later: the same code with a shorter wait"""
        orig = brain.INTERRUPT_WAIT
        brain.INTERRUPT_WAIT = 0.05
        self.addCleanup(setattr, brain, "INTERRUPT_WAIT", orig)

    def test_a_brain_that_ignores_the_interrupt_is_killed_and_the_next_goal_resumes_its_session(self):
        self.short_interrupt_wait()
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_MODE"] = "hang"
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_SESSION"] = "sess-h"
        self.start(popen=subprocess.Popen)
        a = self.goal("a")
        self.wait_state(a, ("running",))
        self.assertTrue(_wait_for(lambda: os.path.exists(self.logf), 10))
        with open(self.logf) as f:
            first = json.load(f)
        history_sid = lambda: ipc.read_json(os.path.join(self.e.paths.state, "conversation.json"))  # noqa: E731
        ipc.request_stop(self.e.paths)
        t0 = time.time()
        self.assertEqual(self.wait_state(a)["state"], "stopped")
        self.assertLess(time.time() - t0, brain.INTERRUPT_WAIT + 5)
        self.assertTrue(_wait_for(lambda: not alive(first["pid"]), 5), "killed after INTERRUPT_WAIT")
        self.assertIsNotNone(history_sid())
        os.environ.pop("SWARMBOX_TEST_FAKE_CLAUDE_MODE")
        os.unlink(self.logf)
        self.svc.runtime.popen = self._tracked_popen        # the next brain needs no real process: the in-process one logs its argv the same way
        self.assertEqual(self.wait_state(self.goal("b"))["state"], "done")
        with open(self.logf) as f:
            second = json.load(f)
        self.assertNotEqual(second["pid"], first["pid"])
        self.assertEqual(second["argv"][second["argv"].index("--resume") + 1], "sess-h", "a new brain on the same session")

    def test_an_idle_brain_hibernates_and_the_next_goal_resumes_its_session(self):
        """the resident brain of the default session ends after SWARMBOX_SYSOP_SESSION_TTL seconds without a goal (an idle Claude Code
        holds ~150 MB); the next goal starts a new one on the same session"""
        os.environ["SWARMBOX_SYSOP_SESSION_TTL"] = "0.2"
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_SESSION"] = "sess-idle"
        self.start()
        self.assertEqual(self.wait_state(self.goal("a"))["state"], "done")
        with open(self.logf) as f:
            first = json.load(f)
        self.assertTrue(_wait_for(lambda: not self.svc.runtime.alive(), 10), "the idle brain hibernates")
        os.unlink(self.logf)
        self.assertEqual(self.wait_state(self.goal("b"))["state"], "done")
        with open(self.logf) as f:
            second = json.load(f)
        self.assertNotEqual(second["pid"], first["pid"], "a new brain process")
        self.assertEqual(second["argv"][second["argv"].index("--resume") + 1], "sess-idle", "the conversation goes on")

    def test_a_brain_is_kept_while_it_has_goals_and_with_a_ttl_of_zero(self):
        os.environ["SWARMBOX_SYSOP_SESSION_TTL"] = "0"
        self.start()
        self.assertEqual(self.wait_state(self.goal("a"))["state"], "done")
        time.sleep(0.3)
        self.assertTrue(self.svc.runtime.alive(), "a TTL of 0 keeps the brain")

    def test_after_a_stop_the_resumed_session_hears_from_the_host_what_ran(self):
        """docs/sysop-design.md, "Streaming": a stopped CLI can record a call that ran as refused; the next goal of the session starts with the
        host's list of the calls that did run, once"""
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_SESSION"] = "sess-1"
        step, _release = self.gate()
        self.script([{"tool": "box_state", "args": {"section": "workspace"}}, step])
        self.start()
        a = self.goal("look around")
        calls = os.path.join(self.e.paths.goals, a, "calls.jsonl")
        self.assertTrue(_wait_for(lambda: os.path.exists(calls) and "box_state" in self.read(calls), 10))
        _wait_for(lambda: os.path.exists(self.logf), 10)
        ipc.request_stop(self.e.paths)
        self.assertEqual(self.wait_state(a)["state"], "stopped")
        live_path = os.path.join(self.e.paths.goals, a, "events.jsonl")
        # state.json is written before the last events of the goal (the stopped state comes after what the brain said last): wait for the last one
        _wait_for(lambda: (events.read(live_path) or [{}])[-1].get("state") == "stopped", 5)
        live = events.read(live_path)
        self.assertEqual((live[0]["type"], live[0]["state"]), ("state", "running"))
        self.assertEqual((live[-1]["type"], live[-1]["state"]), ("state", "stopped"))
        self.assertIn(("call", "box_state"), [(e["type"], e.get("fn")) for e in live])
        os.unlink(self.logf)
        self.script(DONE)
        b = self.goal("and now?")
        self.assertEqual(self.wait_state(b)["state"], "done")
        with open(self.logf) as f:
            got = json.load(f)
        self.assertEqual(got["goals"], 2, "the same process: a stop interrupts the turn, the brain stays")
        self.assertIn("[note from the host: the previous goal was stopped", got["stdin"])
        self.assertIn("`box_state`: workspace (ran)", got["stdin"])
        os.unlink(self.logf)
        c = self.goal("again")
        self.assertEqual(self.wait_state(c)["state"], "done")
        with open(self.logf) as f:
            self.assertNotIn("note from the host", json.load(f)["stdin"], "the note is said once")

    def test_stop_of_one_queued_goal_leaves_the_rest(self):
        hold, release = self.gate()
        self.script([hold] + DONE)
        self.start()
        a, b, c = self.goal("a"), self.goal("b"), self.goal("c")
        self.wait_state(a, ("running",))
        _wait_for(lambda: len(self.status()["queue"]) == 2, 5)
        ipc.request_stop(self.e.paths, b)
        self.assertEqual(self.wait_state(b)["state"], "stopped")
        release()
        self.assertEqual(self.wait_state(a)["state"], "done")
        self.assertEqual(self.wait_state(c)["state"], "done")

    def test_stop_of_a_goal_that_is_not_running_does_not_hurt_the_current_one(self):
        hold, release = self.gate()
        self.script([hold] + DONE)
        self.start()
        a = self.goal("a")
        self.wait_state(a, ("running",))
        ipc.request_stop(self.e.paths, "no-such-goal")
        self.assertTrue(_wait_for(lambda: not os.path.exists(self.e.paths.stop_request), 5), "the request was taken")
        release()
        self.assertEqual(self.wait_state(a)["state"], "done")

    def test_stop_while_idle_is_taken_and_harmless(self):
        self.start()
        ipc.request_stop(self.e.paths)
        self.assertTrue(_wait_for(lambda: not os.path.exists(self.e.paths.stop_request), 5))
        self.assertEqual(self.wait_state(self.goal("x"))["state"], "done")

    def test_a_goal_sent_once_the_stop_was_taken_is_not_dropped_by_it(self):
        """`swarmbox-sysop stop` says "taken" when the request file is gone; the service removed it before it emptied the queue, so a goal
        sent in between was dropped as "stopped before it started". This sends one right when the file is removed."""
        self.start()
        real = ipc.take_stop
        sent = []
        real_accept = self.svc.accept
        reached = threading.Event()

        def accept(env):
            reached.set()                   # the reader has the goal and begins its admission
            return real_accept(env)
        self.svc.accept = accept

        def take_stop(pth):
            req = real(pth)
            if req is not None and not sent:
                t = threading.Thread(target=lambda: sent.append(self.goal("sent after the stop was taken")))
                t.start()
                # the old code: the goal reaches the queue now, and this stop drops it; the fixed one holds the queue until the stop is applied.
                # Wait for the reader to have the goal (not a fixed time a loaded machine may not deliver it in), then give its admission a moment.
                reached.wait(10)
                _wait_for(lambda: self.svc.queue, 0.05)
            return req
        self.addCleanup(setattr, ipc, "take_stop", real)
        ipc.take_stop = take_stop
        ipc.request_stop(self.e.paths)
        self.assertTrue(_wait_for(lambda: sent, 10))
        self.assertEqual(self.wait_state(sent[0])["state"], "done")

    def test_a_damaged_stop_request_still_stops(self):
        self.script([{"sleep": 60}])
        self.start()
        a = self.goal("a")
        self.wait_state(a, ("running",))
        with open(self.e.paths.stop_request, "w") as f:
            f.write("{garbage")
        self.assertEqual(self.wait_state(a)["state"], "stopped")

    def test_stop_while_a_countdown_is_running(self):
        self.script([{"tool": "run", "args": {"tab": "@1", "command": "ls"}}] + DONE)
        self.start(countdown=30, autonomy="confirm-risky")
        a = self.goal("a")
        self.wait_state(a, ("waiting_approval",))
        ipc.request_stop(self.e.paths)
        self.assertEqual(self.wait_state(a)["state"], "stopped")
        self.assertEqual(self.tabs.sent, [])

    def test_the_deadline_ends_a_goal(self):
        self.short_interrupt_wait()      # the sleeping brain ignores the interrupt of the deadline: killed after INTERRUPT_WAIT
        self.script([{"sleep": 60}])
        offset = [0.0]
        self.start(max_seconds=0.3, clock=lambda: time.time() + offset[0])  # below what the setting allows (5): the budget is the same code
        a = self.goal("a")
        self.wait_state(a, ("running",))
        offset[0] = 2.0
        st = self.wait_state(a, seconds=30)
        self.assertEqual(st["state"], "failed")
        self.assertIn("time budget", st["error"])


class Folders(Base):
    def test_folders_and_files_are_private(self):
        self.start()
        gid = self.goal("x")
        self.wait_state(gid)
        pth = self.e.paths
        for d in (pth.run, pth.state, pth.goals, os.path.join(pth.goals, gid)):
            self.assertEqual(stat.S_IMODE(os.stat(d).st_mode), 0o700, d)
        for f in (pth.audit, pth.status, pth.pidfile, pth.lock, os.path.join(pth.goals, gid, "state.json"), os.path.join(pth.goals, gid, "context.json"),
                  os.path.join(pth.brain_home, "mcp.json"), os.path.join(pth.brain_home, "system-prompt.txt"),
                  os.path.join(pth.goals, gid, "stream.jsonl"), os.path.join(pth.goals, gid, "brain.err"), os.path.join(pth.goals, gid, "calls.jsonl"),
                  os.path.join(pth.goals, gid, "say.jsonl"), os.path.join(pth.goals, gid, "done.json")):
            self.assertEqual(stat.S_IMODE(os.stat(f).st_mode), 0o600, f)

    def test_a_loose_folder_is_tightened(self):
        pth = self.e.paths
        os.makedirs(pth.state, mode=0o755)
        os.chmod(pth.state, 0o755)
        pth.make()
        self.assertEqual(stat.S_IMODE(os.stat(pth.state).st_mode), 0o700)

    def test_a_link_in_the_way_is_refused(self):
        pth = self.e.paths
        os.makedirs(os.path.dirname(pth.state))
        os.symlink("/tmp", pth.state)
        with self.assertRaises(paths.SysopPathError):
            pth.make()

    def test_a_file_in_the_way_is_refused(self):
        pth = self.e.paths
        os.makedirs(os.path.dirname(pth.run))
        with open(pth.run, "w") as f:
            f.write("x")
        with self.assertRaises(paths.SysopPathError):
            pth.make()

    def test_the_folders_follow_the_rules_of_dirs_sh(self):
        self.assertEqual(paths.state_root({"HOME": "/h"}), "/h/.local/state/swarmbox")
        self.assertEqual(paths.state_root({"HOME": "/h", "XDG_STATE_HOME": "/x"}), "/x/swarmbox")
        self.assertEqual(paths.state_root({"HOME": "/h", "XDG_STATE_HOME": "rel"}), "/h/.local/state/swarmbox")
        self.assertEqual(paths.state_root({"HOME": "/h", "XDG_STATE_HOME": "/x/"}), "/x/swarmbox")
        self.assertEqual(paths.state_root({"SB_STATE_DIR": "/s"}), "/s")
        self.assertEqual(paths.run_root({}), "/tmp/swarmbox")
        self.assertEqual(paths.bus_socket({}), "/tmp/swarmbox/bus.sock")
        self.assertEqual(paths.bus_socket({"SB_RUN_DIR": "/r"}), "/r/bus.sock")
        self.assertEqual(paths.bus_socket({"SB_BUS_SOCKET": "/z.sock", "SB_RUN_DIR": "/r"}), "/z.sock")

    def test_a_goal_id_cannot_leave_the_folder(self):
        for bad, ok in (("../../etc", "etc"), ("a/b", "a_b"), ("..", "g"), ("", "g"), ("a b\n", "a_b_")):
            got = service.sanitize(bad, "g")
            self.assertNotIn("/", got)
            self.assertFalse(got.startswith("."))
            self.assertTrue(got)


class _ServiceProcess(Base):
    """the service as a real process (OwnProcess, OwnProcessEnd: two classes, so that the runner can run them side by side)"""

    def spawn(self, extra_env=None, log=True, lock_wait=None, interrupt_wait=None):
        env = dict(dict(os.environ, PYTHONPATH=ss.LIB, SWARMBOX_SYSOP_COUNTDOWN="0", SWARMBOX_SYSOP_PRESEED="0"), **(extra_env or {}))
        # `swarmbox-sysop serve` (cli.main), with the waits of the service shorter: the same code, sooner
        code = "import swarmbox_sysop.service as s, swarmbox_sysop.brain as b, swarmbox_sysop.cli as c; b.TURN_POLL = 0.005; "
        if lock_wait is not None:
            code += "s.Service.LOCK_WAIT = %r; " % lock_wait
        if interrupt_wait is not None:
            code += "b.INTERRUPT_WAIT = %r; " % interrupt_wait
        code += "raise SystemExit(c.main(%r))" % (["serve"] + (["--log"] if log else []))
        args = [sys.executable, "-B", "-c", code]
        p = subprocess.Popen(args, env=env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE if not log else subprocess.DEVNULL,
                             stderr=subprocess.PIPE if not log else subprocess.DEVNULL, start_new_session=True)
        self.addCleanup(self.reap, p)
        return p

    @staticmethod
    def tree(pid):
        """pid and the processes it started, and theirs (by /proc)"""
        kids = {}
        for name in os.listdir("/proc"):
            if name.isdigit():
                try:
                    with open("/proc/%s/stat" % name) as f:
                        kids.setdefault(int(f.read().rsplit(")", 1)[1].split()[1]), []).append(int(name))
                except (OSError, IndexError, ValueError):
                    pass
        out, todo = [], [pid]
        while todo:
            p = todo.pop()
            out.append(p)
            todo.extend(kids.get(p, ()))
        return out

    @classmethod
    def reap(cls, p):
        """the service and everything it started (a brain, its mcp-proxy): stopped first, so that nothing new starts while the tree is read,
        then killed, and awaited until gone; a killed service's brain and proxy otherwise die on their own a moment after the test ended"""
        family = []
        if p.poll() is None:
            seen = set()
            while True:        # SIGSTOP from the top: a process that is stopped forks no more
                new = [x for x in cls.tree(p.pid) if x not in seen]
                if not new:
                    break
                for x in new:
                    seen.add(x)
                    with contextlib.suppress(OSError):
                        os.kill(x, signal.SIGSTOP)
            family = sorted(seen)
            for x in family:
                with contextlib.suppress(OSError):
                    os.kill(x, signal.SIGKILL)
        p.wait()
        _wait_for(lambda: not any(alive(x) for x in family), 10)
        for s in (p.stdout, p.stderr):
            if s:
                s.close()

    def up(self, p):
        # the goal topic, not any subscription: the service also subscribes to box.events (its sentinel), sometimes first
        self.assertTrue(_wait_for(lambda: service.running(self.e.paths) and ("goal", "sysop") in self.bus.sub_info, 15), "the service did not start")


class OwnProcess(_ServiceProcess):
    """the service as a real process: kill it, start it again, two at once"""

    def test_kill_and_restart_loses_the_goal_in_flight_runs_the_queued_ones_and_tells_the_next_goal(self):
        """G32: a goal that never started runs after the restart, in its order; the one in flight is lost, and the next goal of its session
        hears from the host what it did run"""
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_MODE"] = "hang"
        p = self.spawn()
        self.up(p)
        gid = self.goal("this one will be lost", "voice")
        self.wait_state(gid, ("running",))
        _wait_for(lambda: os.path.exists(self.logf), 10)
        with open(self.logf) as f:
            brain_pid = json.load(f)["pid"]
        queued = [self.goal("this one waits"), self.goal("and this one after it")]
        _wait_for(lambda: all(self.state(g) for g in queued), 5)
        family = self.tree(p.pid)
        os.kill(p.pid, signal.SIGKILL)
        p.wait()
        self.assertTrue(_wait_for(lambda: not alive(brain_pid), 10), "the brain of a dead service gets a signal from the kernel and goes")
        self.assertTrue(_wait_for(lambda: not any(alive(x) for x in family), 10), "what the dead service started goes too")
        self.assertEqual(self.state(gid)["state"], "running", "nobody ended it yet")
        self.assertFalse(service.running(self.e.paths), "the lock of a dead service is gone")
        ipc.append_jsonl(os.path.join(self.e.paths.goals, gid, "calls.jsonl"), {"tool": "run", "args": {"tab": "t1", "command": "pytest -q"}})
        os.environ.pop("SWARMBOX_TEST_FAKE_CLAUDE_MODE")
        os.unlink(self.logf)
        step, release = self.gate()
        self.script([step] + DONE_ONLY)
        self.bus.stop()
        self.bus.start()
        p2 = self.spawn()
        self.up(p2)
        st = self.state(gid)
        self.assertEqual((st["state"], st["error_code"]), ("failed", "lost"), st)
        self.assertTrue(_wait_for(lambda: os.path.exists(self.logf) and "this one waits" in self.read(self.logf), 10))
        heard = json.loads(self.read(self.logf))["stdin"]
        self.assertIn('the sysop restarted at', heard)
        self.assertIn('while the goal "this one will be lost" ran', heard)
        self.assertIn("`run` in t1: pytest -q (ran)", heard)
        release()
        done = [self.wait_state(g) for g in queued]
        self.assertEqual([x["state"] for x in done], ["done", "done"], done)
        self.assertLess(done[0]["started"], done[1]["started"], "in their order")
        self.assertEqual([(e["event"], e["goal"]) for e in self.events() if e["event"] in ("lost", "requeued")],
                         [("lost", gid)] + [("requeued", g) for g in queued])
        self.assertNotIn("the sysop restarted at", self.read(self.logf), "the note is said once")

    def test_a_second_service_does_not_start_and_does_not_disturb_the_first(self):
        p = self.spawn()
        self.up(p)
        self.assertTrue(_wait_for(lambda: self.status(), 10))
        pid = ipc.read_json(self.e.paths.status)["pid"]
        p2 = self.spawn(log=False, lock_wait=0.01)
        out, err = p2.communicate(timeout=20)
        self.assertEqual(p2.returncode, 0)
        self.assertIn(b"already running", err)
        self.assertEqual(ipc.read_json(self.e.paths.status)["pid"], pid)
        self.assertIsNone(p.poll())
        with open(self.e.paths.pidfile) as f:
            self.assertEqual(int(f.read()), pid)
        self.script(DONE_ONLY)
        self.assertEqual(self.wait_state(self.goal("still serving"))["state"], "done")


class OwnProcessEnd(_ServiceProcess):
    """the service as a real process: SIGTERM, the detached mode, settings it refuses"""

    def test_sigterm_ends_the_goal_in_flight_and_the_service_cleanly(self):
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_MODE"] = "hang"
        p = self.spawn(interrupt_wait=0.05)      # the hanging brain ignores the interrupt: killed after INTERRUPT_WAIT (3 s), the same code shorter
        self.up(p)
        gid = self.goal("x")
        self.wait_state(gid, ("running",))
        _wait_for(lambda: os.path.exists(self.logf), 10)
        with open(self.logf) as f:
            brain_pid = json.load(f)["pid"]
        p.send_signal(signal.SIGTERM)
        self.assertEqual(p.wait(20), 0)
        st = self.state(gid)
        self.assertEqual(st["state"], "stopped")
        self.assertIn("service was stopped", st["error"])
        self.assertFalse(alive(brain_pid))
        self.assertFalse(os.path.exists(self.e.paths.pidfile))
        self.assertFalse(service.running(self.e.paths))
        self.assertEqual(ipc.read_json(self.e.paths.status)["bus"], "stopped")

    def test_detached_mode_writes_its_log_and_holds_no_inherited_descriptor(self):
        r, w = os.pipe()
        env = dict(os.environ, PYTHONPATH=ss.LIB)
        p = subprocess.Popen([sys.executable, "-B", "-m", "swarmbox_sysop", "serve", "--log"], env=env, stdin=subprocess.DEVNULL, stdout=w, stderr=w,
                             pass_fds=(w,), start_new_session=True)
        os.close(w)
        self.addCleanup(self.reap, p)
        self.up(p)
        self.assertTrue(_wait_for(lambda: "serving" in self.read(self.e.paths.log), 10))
        self.assertEqual(stat.S_IMODE(os.stat(self.e.paths.log).st_mode), 0o600)
        os.set_blocking(r, False)
        got = None
        end = time.time() + 5
        while time.time() < end:
            try:
                got = os.read(r, 100)
                break
            except BlockingIOError:
                time.sleep(0.005)
        self.assertEqual(got, b"", "the pipe must be at EOF: the service must not hold it (a caller that waits for EOF would hang)")
        os.close(r)

    def test_bad_settings_stop_it_with_a_clear_line(self):
        cases = (("SWARMBOX_SYSOP_AUTONOMY", "yolo"), ("SWARMBOX_SYSOP_COUNTDOWN", "x"), ("SWARMBOX_SYSOP_MAX_STEPS", "-1"),
                 ("SWARMBOX_SYSOP_BRAIN", "b {nope}"), ("SWARMBOX_SYSOP_MODEL", "a b"),
                 ("SWARMBOX_SYSOP_TOPIC", "Goal"), ("SWARMBOX_SYSOP_TOPIC", "a/b"), ("SWARMBOX_SYSOP_GROUP", "x" * 64), ("SWARMBOX_SYSOP_GROUP", "-g"))
        # the first as a real process (its exit status and standard error); the others run the same `serve` (cli.main) in this process: it
        # reads its settings before anything else, and the exit status and the line are the same
        var, val = cases[0]
        p = self.spawn({var: val}, log=False)
        out, err = p.communicate(timeout=20)
        self.assertEqual(p.returncode, 2)
        self.assertIn(var.encode(), err)
        self.assertFalse(service.running(self.e.paths))
        for var, val in cases:
            with self.subTest(var=var):
                os.environ.update(SWARMBOX_SYSOP_COUNTDOWN="0", SWARMBOX_SYSOP_PRESEED="0")
                os.environ[var] = val
                err = io.StringIO()
                with contextlib.redirect_stderr(err), self.assertRaises(SystemExit) as cm:
                    cli.main(["serve"])
                del os.environ[var]
                self.assertEqual(cm.exception.code, 2)
                self.assertIn(var, err.getvalue())
                self.assertFalse(service.running(self.e.paths))


class Settings(unittest.TestCase):
    def test_topic_and_group_defaults_and_values(self):
        from swarmbox_sysop import config
        c = config.load({})
        self.assertEqual((c.topic, c.group), ("goal", "sysop"))
        c = config.load({"SWARMBOX_SYSOP_TOPIC": "ops.night-1", "SWARMBOX_SYSOP_GROUP": "g_2"})
        self.assertEqual((c.topic, c.group), ("ops.night-1", "g_2"))
        self.assertEqual(config.load({"SWARMBOX_SYSOP_TOPIC": "  "}).topic, "goal", "empty means the default")
        self.assertEqual(config.goal_topic({}), "goal")
        self.assertEqual(config.goal_topic({"SWARMBOX_SYSOP_TOPIC": "ops"}), "ops")
        for bad in ("Goal", "a b", "a/b", ".x", "-x", "x" * 64, "a\nb"):
            for fn in (lambda: config.load({"SWARMBOX_SYSOP_TOPIC": bad}), lambda: config.load({"SWARMBOX_SYSOP_GROUP": bad}),
                       lambda: config.goal_topic({"SWARMBOX_SYSOP_TOPIC": bad})):
                with self.assertRaises(config.ConfigError, msg=bad):
                    fn()

    def test_a_line_break_or_a_nul_in_any_setting_is_refused_by_name(self):
        from swarmbox_sysop import config
        for key, bad in (("model", "haiku\nx"), ("model", "haiku\rx"), ("model", "a\0b"), ("autonomy", "auto\n"), ("brain", "a\0b {mcp_config}")):
            with self.subTest(key=key, bad=bad), self.assertRaises(config.ConfigError) as cm:
                config.load({config.ENV[key]: bad})
            self.assertIn("%s: no line breaks" % config.ENV[key], str(cm.exception))


class Cli(Base):
    def setUp(self):
        super().setUp()
        from swarmbox_sysop import actions
        for mod, name, short in ((actions, "STOP_POLL", 0.005), (cli, "GOAL_WAIT_POLL", 0.005)):      # the same loops, sooner
            self.addCleanup(setattr, mod, name, getattr(mod, name))
            setattr(mod, name, short)

    def run_cli(self, *args, env=None, stdin=None):
        out, err = io.StringIO(), io.StringIO()
        old_in = sys.stdin
        old_env = None
        if env:
            old_env = {k: os.environ.get(k) for k in env}
            os.environ.update(env)
        # no input means no terminal either: `goal` with no text asks isatty(0), and on a developer's terminal it would wait for a line
        sys.stdin = io.StringIO(stdin if stdin is not None else "")
        rc = 0
        try:
            with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                try:
                    rc = cli.main(list(args))
                except SystemExit as e:
                    rc = e.code if isinstance(e.code, int) else (0 if e.code is None else 1)
        finally:
            sys.stdin = old_in
            if old_env is not None:
                for k, v in old_env.items():
                    if v is None:
                        os.environ.pop(k, None)
                    else:
                        os.environ[k] = v
        return subprocess.CompletedProcess(list(args), rc, out.getvalue(), err.getvalue())

    def test_automations_list_pause_and_cancel(self):
        from swarmbox_sysop import automations
        self.e.paths.make()
        automations.update(self.e.paths, lambda d: automations.new_schedule(d, time.time(), "look at agy", every="10m"))
        p = self.run_cli("automations")
        self.assertIn('a1 [active] "Schedule every 10 min", every 10 min', p.stdout)
        self.assertEqual(self.run_cli("automation", "pause", "a1").returncode, 0)
        self.assertIn("a1 [paused]", self.run_cli("automations").stdout)
        p = self.run_cli("automation", "cancel", "a1")
        self.assertIn("cancelled by the user", p.stdout)
        self.assertIn("no active automations", self.run_cli("automations").stdout)
        self.assertIn("a1 [ended]", self.run_cli("automations", "--all").stdout)
        p = self.run_cli("automation", "resume", "a1")
        self.assertEqual(p.returncode, 1)
        self.assertIn("has ended", p.stderr)

    def test_answer_reaches_the_question_of_the_running_goal(self):
        step, release = self.gate()
        self.script([{"tool": "ask", "args": {"question": "which tab?", "options": ["one", "two"]}}, {"tool": "done", "args": {"summary": "ok"}}])
        self.start()
        self.assertEqual(self.run_cli("answer", "two").returncode, 1, "nothing asks yet")
        gid = self.goal("go")
        q = os.path.join(self.e.paths.goals, gid, "pending_question.json")
        self.assertTrue(_wait_for(lambda: os.path.exists(q), 10))
        p = self.run_cli("answer", "two")
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertEqual(self.wait_state(gid)["state"], "done")
        with open(self.out) as f:
            first = json.loads(f.readline())
        self.assertEqual(first["text"], "the user answered: two")
        release()

    def test_notes_list_show_and_remove(self):
        from swarmbox_sysop import notes
        self.e.paths.make()
        notes.write(self.e.paths, "agy-quota", "resets at 14:00")
        self.assertIn("agy-quota", self.run_cli("notes").stdout)
        self.assertEqual(self.run_cli("notes", "show", "agy-quota").stdout, "resets at 14:00\n")
        self.assertEqual(self.run_cli("notes", "rm", "agy-quota").returncode, 0)
        self.assertEqual(self.run_cli("notes").stdout, "no notes\n")

    def test_status_when_not_running(self):
        p = self.run_cli("status")
        self.assertEqual(p.returncode, 1)
        self.assertIn("not running", p.stdout)
        self.assertEqual(self.run_cli("status", "-q").stdout, "")
        j = json.loads(self.run_cli("status", "--json").stdout)
        self.assertEqual((j["running"], j["status"]), (False, None))

    def test_goal_without_a_service_exits_3_and_without_a_bus_4(self):
        p = self.run_cli("goal", "hello")
        self.assertEqual(p.returncode, 3, p.stderr)
        self.assertIn("the sysop is not running", p.stderr)
        self.bus.stop()
        p = self.run_cli("goal", "hello")
        self.assertEqual(p.returncode, 4)
        self.assertIn("the bus is not answering", p.stderr)

    def test_goal_status_stop(self):
        self.script([{"sleep": 30}])
        self.start()
        p = self.run_cli("goal", "do", "something", "hard")
        self.assertEqual(p.returncode, 0, p.stderr)
        gid = p.stdout.strip()
        self.assertEqual(self.wait_state(gid, ("running",))["text"], "do something hard")
        self.assertEqual(self.state(gid)["source"], "cli")
        s = self.run_cli("status")
        self.assertEqual(s.returncode, 0)
        self.assertIn("running (pid %d)" % os.getpid(), s.stdout)
        self.assertIn("current: %s" % gid, s.stdout)
        self.assertIn("autonomy full-auto", s.stdout)
        self.assertRegex(s.stdout, r"sandbox: (landlock|unavailable)\n", "whether the brain runs in its Landlock domain")
        j = json.loads(self.run_cli("status", "--json").stdout)
        self.assertTrue(j["running"])
        self.assertEqual(j["recent"][0]["id"], gid)
        st = self.run_cli("stop")
        self.assertEqual(st.returncode, 0, st.stderr)
        self.assertIn("stop taken", st.stdout)
        self.assertEqual(self.wait_state(gid)["state"], "stopped")

    def test_goal_source_and_stdin(self):
        self.start()
        p = self.run_cli("goal", "--source", "panel", "-", stdin="text from stdin\nline 2\n")
        gid = p.stdout.strip()
        st = self.wait_state(gid)
        self.assertEqual((st["source"], st["text"]), ("panel", "text from stdin\nline 2"))
        for bad in ("Evil", "a b", "x" * 40, "1x"):
            self.assertEqual(self.run_cli("goal", "--source", bad, "x").returncode, 2)
        self.assertEqual(self.run_cli("goal", "-", stdin="  \n").returncode, 2)
        p = self.run_cli("goal", "-", stdin="x" * 4001)
        self.assertEqual(p.returncode, 2)
        self.assertIn("at most 4000", p.stderr)

    def test_goal_wait_follows_it_to_the_end(self):
        orig_sleep = cli.time.sleep
        cli.time.sleep = lambda s: orig_sleep(min(s, 0.005))
        self.addCleanup(setattr, cli.time, "sleep", orig_sleep)
        self.start()
        p = self.run_cli("goal", "--wait", "go")
        self.assertEqual(p.returncode, 0, p.stderr)
        lines = p.stdout.splitlines()
        self.assertEqual(lines[1:], ["say: working", "done: finished it"])
        self.svc.runtime.close()                    # the next goal starts a brain that crashes
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_MODE"] = "crash"
        p = self.run_cli("goal", "--wait", "go", env={"SWARMBOX_TEST_FAKE_CLAUDE_MODE": "crash"})
        self.assertEqual(p.returncode, 1)
        self.assertIn("failed", p.stdout)

    def test_stop_without_a_service(self):
        p = self.run_cli("stop")
        self.assertEqual(p.returncode, 1)
        self.assertIn("not running", p.stderr)

    def test_the_tmux_panel_and_dock_are_gone(self):
        """herdr is the only multiplexer: the panel is the web studio's and the cockpit's, and the key commands take no tmux socket, window or client"""
        for argv in (("panel",), ("dock", "open"), ("approve", "--window", "@3"), ("veto", "--socket", "/x"), ("stop", "--client", "c")):
            p = self.run_cli(*argv)
            self.assertEqual(p.returncode, 2, argv)
            self.assertIn("try: swarmbox-sysop", p.stderr)

    def test_the_command_shape_and_self_test(self):
        h = self.run_cli("--help")
        for word in ("serve", "goal", "status", "stop", "mcp", "agent", "veto", "approve"):
            self.assertIn(word, h.stdout)
        commands = re.search(r"\{([a-z,-]+)\}", h.stdout).group(1).split(",")
        self.assertNotIn("panel", commands)
        self.assertNotIn("dock", commands)
        p = self.run_cli("--self-test")
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertIn("self-test ok", p.stderr)
        self.assertEqual(self.run_cli().returncode, 2)


class InterimTexts(unittest.TestCase):
    def test_the_free_text_before_done_is_kept_in_order_and_the_text_after_it_is_not(self):
        ev = [{"seq": 1, "t": 1.0, "type": "text.delta", "block": "m1", "text": "Now"},
              {"seq": 2, "t": 1.1, "type": "text", "block": "m1", "text": " Now the tests of g09. "},
              {"seq": 3, "t": 2.0, "type": "call", "id": "r", "fn": "read_tab"},
              {"seq": 4, "t": 2.5, "type": "text", "block": "m2", "text": "  "},
              {"seq": 5, "t": 3.0, "type": "call", "id": "d", "fn": "done"},
              {"seq": 6, "t": 3.1, "type": "done", "summary": "Merged g07."},
              {"seq": 7, "t": 4.0, "type": "text", "block": "m9", "text": "Merged g07, as I said."}]
        self.assertEqual(service.interim_texts(ev), [{"t": 1.1, "text": "Now the tests of g09."}])


class CliText(unittest.TestCase):
    def test_status_prints_no_escape_sequence_from_a_goal_text(self):
        e = ss.Env()
        self.addCleanup(e.cleanup)
        saved = dict(os.environ)
        self.addCleanup(lambda: (os.environ.clear(), os.environ.update(saved)))
        os.environ.update(e.env)
        pth = e.paths.make()
        gdir = paths.private_dir(pth.goal_dir("g1"))
        ipc.write_json(os.path.join(gdir, "state.json"), {"id": "g1", "state": "queued", "source": "cli", "text": "hello \x1b]0;PWNED-TITLE\x07 \x1b[2J\x1b[31m red"})
        out = io.StringIO()
        ns = type("A", (), {"json": False, "quiet": False})()
        with contextlib.redirect_stdout(out):
            cli.cmd_status(ns)
        self.assertIn("hello", out.getvalue())
        self.assertNotIn("\x1b", out.getvalue())
        self.assertNotIn("\x07", out.getvalue())


class Flood(Base):
    def accept(self, svc, i, text):
        svc.accept({"v": 1, "id": "f%d" % i, "topic": "goal", "source": "cli", "peer": {}, "body": {"text": text}})

    def test_rejected_goals_keep_little_and_the_folders_are_pruned_while_it_runs(self):
        svc = service.Service(self.e.cfg(), self.e.paths, log=lambda m: None)
        self.e.paths.make()
        self.accept(svc, 0, "keep me")                 # queued: its folder must survive the pruning
        for i in range(1, 80):
            self.accept(svc, i, "x" * (service.MAX_GOAL_TEXT + 5000))
        names = os.listdir(self.e.paths.goals)
        self.assertLessEqual(len(names), service.KEEP_GOALS + 1)
        self.assertIn("f0", names, "a queued goal is never pruned")
        sizes = [os.path.getsize(os.path.join(self.e.paths.goals, n, "state.json")) for n in names]
        self.assertLess(max(sizes), 2000, "a rejected goal does not keep its text")
        self.assertLess(os.path.getsize(self.e.paths.audit), 80 * 3000)
        self.assertEqual(len(svc.queue), 1)

    def test_the_audit_file_rotates_instead_of_growing_without_bound(self):
        old = audit.MAX_FILE
        audit.MAX_FILE = 2000
        self.addCleanup(setattr, audit, "MAX_FILE", old)
        a = audit.Audit(os.path.join(self.e.dir, "events.jsonl"))
        for i in range(100):
            a.append("say", text="x" * 100)
        self.assertTrue(os.path.exists(a.path + ".1"))
        self.assertLess(os.path.getsize(a.path), 2000 + 400)


class QueueOrder(Base):
    def test_a_goal_the_main_loop_takes_at_once_is_not_written_back_to_queued(self):
        """The reader put a goal in the queue before it wrote the goal's files (the goal line, state.json `queued`, the queued line): the main
        loop could take it in between: the audit then said queued after running, and state.json was written by two threads at once. This forces that
        interleaving: when the reader writes the queued state of a goal that is ALREADY in the queue, it waits until the main loop has started it."""
        self.start()
        started = threading.Event()
        real = self.svc.write_goal
        main = self.thread
        written, lock = [], threading.Lock()

        def write_goal(goal):
            if threading.current_thread() is not main and goal.state == "queued":
                with self.svc.cond:
                    taken_early = goal in self.svc.queue
                if taken_early:
                    started.wait(5)          # the old order: the main loop takes the goal now, before its files say queued
            with lock:                       # the states state.json held, in the order they were written
                real(goal)
                written.append(goal.state)
            if threading.current_thread() is main and goal.state == "running":
                started.set()
        self.svc.write_goal = write_goal
        gid = self.goal("one goal")
        self.assertTrue(_wait_for(lambda: any(e.get("state") == "done" for e in self.events("state", gid)), 10), self.events(goal=gid))
        _wait_for(lambda: self.svc.current is None, 5)
        self.assertEqual(self.state(gid)["state"], "done")
        self.assertEqual(written[:2], ["queued", "running"], "the queued state.json must be written before the main loop can take the goal: %s" % written)
        self.assertEqual([e["state"] for e in self.events("state", gid)], ["queued", "running", "done"])


class StopDuringAdmission(Base):
    """A stop-all that the main loop takes while the reader admits a goal (between its check of the queue and the moment the goal is in the
    queue or given to the running goal). The stop and the admission are one after the other: the goal is admitted, then dropped."""

    def stop_in_the_middle(self):
        """while the reader writes the queued state.json of the next goal, a stop-all is requested and the main loop reaches poll_stop"""
        main, real_write, real_poll = self.thread, self.svc.write_goal, self.svc.poll_stop
        polled = threading.Event()
        armed = []

        def poll_stop():
            if os.path.exists(self.e.paths.stop_request):
                polled.set()
            return real_poll()

        def write_goal(goal):
            if armed == ["on"] and threading.current_thread() is not main and goal.state == "queued":
                armed.append(goal.id)            # once
                ipc.request_stop(self.e.paths, all=True)
                self.assertTrue(polled.wait(10), "the main loop did not look at the stop")
                # the old code: the stop is taken now, with this goal not yet in the queue (nor given to the running goal)
                _wait_for(lambda: not os.path.exists(self.e.paths.stop_request), 0.05)
            real_write(goal)
        self.svc.poll_stop, self.svc.write_goal = poll_stop, write_goal
        return armed

    def test_a_queued_goal_whose_admission_a_stop_all_meets_is_stopped_and_never_runs(self):
        self.start()
        armed = self.stop_in_the_middle()
        armed.append("on")
        gid = self.goal("admitted while the stop is taken")
        st = self.wait_state(gid, ("done", "stopped", "failed"))
        self.assertEqual(st["state"], "stopped", "the stop said it dropped the queue: %s" % st)
        self.assertIn("before it started", st["error"])
        self.assertFalse(os.path.exists(self.logf), "no brain ran it")
        _wait_for(lambda: self.svc.current is None and not self.svc.queue, 5)
        self.assertEqual(self.state(gid)["state"], "stopped", "nothing wrote over the stop")
        # the state.json of the stop is written before its audit line: wait for the last one
        _wait_for(lambda: len(self.events("state", gid)) >= 2, 5)
        self.assertEqual([e["state"] for e in self.events("state", gid)], ["queued", "stopped"])

    def test_a_goal_for_the_running_goal_that_a_stop_all_meets_stays_stopped(self):
        """steering: the goal typed while a goal runs, given to it; a stop-all drops it, and the reader must not write `queued` over that"""
        step, release = self.gate()
        self.addCleanup(release)
        self.script([{"tool": "box_state"}, step, {"tool": "done", "args": {"summary": "ok"}}])
        self.start()
        a = self.goal("look at the tabs", "web")
        self.assertTrue(_wait_for(lambda: os.path.exists(self.out) and "box_state" in read(self.out), 10))
        armed = self.stop_in_the_middle()
        armed.append("on")
        b = self.goal("no, only the agent", "web")
        self.assertEqual(self.wait_state(a)["state"], "stopped")
        st = self.wait_state(b, ("done", "stopped", "failed"))
        self.assertEqual(st["state"], "stopped", st)
        _wait_for(lambda: self.svc.current is None and not self.svc.queue and not self.svc.steering, 5)
        self.assertEqual(self.state(b)["state"], "stopped", "nothing wrote `queued` over the stop")
        _wait_for(lambda: len(self.events("state", b)) >= 2, 5)       # the audit line comes after the state.json
        self.assertEqual([e["state"] for e in self.events("state", b)], ["queued", "stopped"], "the audit says queued, then stopped")


class ShutdownRace(Base):
    def test_a_shutdown_between_the_ack_and_the_assignment_does_not_leave_the_stream_open(self):
        svc = service.Service(self.e.cfg(), self.e.paths, backoff=(0.05, 0.3), log=lambda m: None)
        real = svc.bus.subscribe
        subs = []

        def subscribe(topic, group=None):
            sub = real(topic, group)
            subs.append(sub)
            svc.shutdown()                  # the stop arrives when the broker has acknowledged and svc.sub is not set yet,
            t.join(10)                      # and the service has ended its main loop (its own shutdown found no stream to close)
            return sub
        svc.bus.subscribe = subscribe
        t = threading.Thread(target=svc.run, daemon=True)
        t.start()
        t.join(15)
        self.assertFalse(t.is_alive())
        self.assertTrue(subs)
        self.assertTrue(_wait_for(lambda: subs[0].sock.fileno() == -1, 5), "the goal stream was left open")


class Surrogates(Base):
    def test_a_goal_with_a_byte_that_is_not_utf8_does_not_kill_the_service(self):
        self.start()
        first = self.goal("caf\udce9 list tabs")
        st = self.wait_state(first)
        self.assertIn(st["state"], ("done", "failed"))
        self.assertTrue(self.thread.is_alive(), "the service is still running")
        self.assertTrue(self.svc.reader.is_alive(), "and still reads goals")
        self.assertEqual(self.wait_state(self.goal("second goal"))["state"], "done")

    def test_whatever_accept_or_the_end_of_a_goal_raises_the_service_goes_on(self):
        self.start()
        real_accept, real_final = self.svc.accept, self.svc.refresh_final
        calls = []

        def accept(env):
            calls.append(1)
            if len(calls) == 1:
                raise RuntimeError("bug in accept")
            return real_accept(env)

        def final(goal):
            if len(calls) == 2:
                raise RuntimeError("bug at the end")
            return real_final(goal)
        self.svc.accept, self.svc.refresh_final = accept, final
        self.goal("lost goal")                                # accept raises: the reader must live on
        self.assertTrue(_wait_for(lambda: len(calls) >= 1, 5))
        self.assertTrue(self.svc.reader.is_alive())
        second = self.goal("second")                          # the end of this goal raises: the loop must live on
        self.assertTrue(_wait_for(lambda: self.events("brain", second), 30))
        third = self.goal("third")
        self.assertEqual(self.wait_state(third)["state"], "done")
        self.assertTrue(self.thread.is_alive())

    def test_json_files_and_the_audit_take_a_lone_surrogate(self):
        p = os.path.join(self.e.dir, "x.json")
        ipc.write_json(p, {"t": "a\udce9b"})
        self.assertEqual(ipc.read_json(p), {"t": "a\udce9b"})
        audit.Audit(os.path.join(self.e.dir, "ev.jsonl")).append("goal", text="a\udce9b")
        self.assertEqual(audit.read(os.path.join(self.e.dir, "ev.jsonl"))[0]["text"], "a\udce9b")
        ipc.append_jsonl(os.path.join(self.e.dir, "c.jsonl"), {"t": "a\udce9b"})
        self.assertEqual(len(ipc.read_jsonl(os.path.join(self.e.dir, "c.jsonl"))), 1)


if __name__ == "__main__":
    unittest.main()
