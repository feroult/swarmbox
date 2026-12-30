"""Where the model of the Sysop is asked (model.Model): the fake core (sysop_model.FakeModel), or the real core and the real Chat engine with the fake Claude
Code shut in for true. A test plays the same goals in both."""
import glob
import json
import os
import shutil
import signal
import subprocess
import sys
import time

import sysop_support as ss
from helpers import ROOT
from sysop_inproc import mcp_host
from sysop_model import InProcess
from waiting import alive

from swarmbox_sysop import events, ipc, mcphost, model

NODE = shutil.which("node")


def sooner(end):
    """The same code of model.py with shorter waits."""
    for name, value in (("POLL", 0.002), ("SETTLED", 0.02), ("STOP_WAIT", 0.08)):
        end(setattr, model, name, getattr(model, name))
        setattr(model, name, value)


class World:
    """One conversation and its goals, as the service has them. `end` is called with what must be undone."""

    def __init__(self, end):
        self.end = end
        self.e = ss.Env()
        end(self.e.cleanup)
        self.dir = self.e.dir
        saved = dict(os.environ)
        end(lambda: (os.environ.clear(), os.environ.update(saved)))
        self.tabs = ss.FakeTabs(os.path.join(self.dir, "tabs.sock"))
        end(self.tabs.stop)
        self.script_file, self.log, self.out = (os.path.join(self.dir, n) for n in ("script.json", "claude.log", "out.jsonl"))
        os.environ.update(self.e.env, **self.tabs.cmd_env)
        os.environ.update(SWARMBOX_TEST_FAKE_CLAUDE_SCRIPT=self.script_file, SWARMBOX_TEST_FAKE_CLAUDE_LOG=self.log, SWARMBOX_TEST_FAKE_CLAUDE_OUT=self.out)
        self.mode_file = os.path.join(self.dir, "mode")
        self.mode("script")
        os.environ["SWARMBOX_TEST_FAKE_CLAUDE_MODE"] = "@" + self.mode_file      # a process that runs already sees it change
        self.paths = self.e.paths.make()
        self.socket = self.paths.mcp_socket("session-default")
        self.agent = model.agent_of("claude")
        self.n, self.said = 0, []
        self.McpHost = mcp_host(self.tabs)
        sooner(end)
        self.core = self.open()
        self.model = model.Model(os.path.join(self.paths.state, "model.json"), "default", log=self.said.append, core=self.core)

    def open(self):
        return InProcess(self.tabs)

    def mode(self, name):
        with open(self.mode_file, "w") as f:
            f.write(name)

    def profile(self, **over):
        return model.profile(self.e.cfg(**over), self.agent, self.socket, ss.LIB)

    def goal(self, *steps, text="do it", since=None, stop=lambda: False, seconds=30, clock=time.time, meanwhile=lambda: None, profile=None):
        """(the Result, the events of the goal's log). `meanwhile` is called at each look of the loop."""
        with open(self.script_file + ".new", "w") as f:
            json.dump(list(steps), f)
        os.replace(self.script_file + ".new", self.script_file)
        self.n += 1
        gdir = os.path.join(self.paths.goals, "g%d" % self.n)
        os.mkdir(gdir, 0o700)
        ctx = os.path.join(gdir, "context.json")
        ipc.write_json(ctx, {"goal": "g%d" % self.n, "source": "cli", "goal_dir": gdir, "audit": self.paths.audit, "countdown": 0, "max_steps": 0, "deadline": time.time() + 60})
        log = events.EventLog(os.path.join(gdir, "events.jsonl"))
        host = self.McpHost(self.socket, mcphost.server_env(ctx, self.paths, ss.LIB), log)
        host.start()
        try:
            why = self.model.ensure(self.agent, "sonnet", profile or self.profile(), since)
            if why:
                raise AssertionError(why)
            res = self.model.run_goal(self.agent, text, gdir, stop, meanwhile, clock() + seconds, seconds, log, clock=clock)
        finally:
            host.stop()
            log.close()
        return res, events.read(os.path.join(gdir, "events.jsonl"))

    def heard(self):
        """What the agent was given last."""
        with open(self.log) as f:
            return json.load(f)

    def instructions(self):
        return self.heard()["instructions"]

    def sessions(self):
        return [s["id"] for s in self.core.sessions()]

    def forget(self, session):
        """The session goes, and nobody told the Sysop."""
        self.core.act(session, "close")

    def close(self):
        """Nothing of it runs any longer."""


class RealWorld(World):
    """The core of the box and the Chat engine as the box runs them, without its terminals. The command `claude` is the shim of an addon, as in a box."""

    def open(self):
        self.McpHost = mcphost.McpHost       # the server in a process of its own, outside the walls of the agent
        d = self.dir
        self.blocks = {}
        bin_dir = os.path.join(d, "bin")
        os.mkdir(bin_dir)
        self.addon_calls = calls = os.path.join(d, "addon-calls")
        home = self.e.env["HOME"]
        record = os.path.join(home, ".local", "share", "swarmbox", "addons", "claude", "self")
        os.makedirs(record)
        open(os.path.join(record, ".swarmbox-env"), "w").close()
        for name, body in (("swarmbox-shim", "echo 'the shim ran shut in' >&2\nexit 69"),
                           ("swarmbox-addon", 'echo "$*" >> %s\ncase $1 in\n  install) touch %s.installed ;;\n  where) [ -e %s.installed ] && echo %s && exit 0; exit 1 ;;\nesac'
                            % (calls, calls, calls, os.path.join(ss.FAKE_BIN, "claude"))),
                           ("tabs", '[ "$1 $2" = "watch --once" ] && echo \'{"at": 1, "tabs": []}\' && exit 0\n[ "$1" = watch ] && echo \'{"at": 1, "tabs": []}\' && cat > /dev/null'),
                           ("agents", 'exec %s -B %s/container/scripts/swarmbox-agents.py "$@"' % (sys.executable, ROOT))):
            with open(os.path.join(bin_dir, name), "w") as f:
                f.write("#!/bin/sh\n%s\n" % body)
            os.chmod(f.name, 0o755)
        os.symlink("swarmbox-shim", os.path.join(bin_dir, "claude"))
        os.environ.update(SWARMBOX_TEST_CHAT_FORCE_MS="200", SWARMBOX_TEST_CHAT_TERM_MS="50", SWARMBOX_TEST_CHAT_KILL_MS="300")       # the same waits, shorter
        os.environ.update(PATH=bin_dir + ":" + os.environ["PATH"], CLAUDE_CODE_OAUTH_TOKEN="tok", GH_TOKEN="another secret", XDG_STATE_HOME=os.path.join(d, "x"),
                          SWARMBOX_TEST_IMAGE_ADDONS=os.path.join(ROOT, "container", "addons"), SWARMBOX_CORE_TABS_CMD=os.path.join(bin_dir, "tabs"),
                          SWARMBOX_AGENTS_CMD=os.path.join(bin_dir, "agents"))
        self.end(self.close)
        self.start("chat", "core")
        run = {"SB_RUN_DIR": self.e.env["SB_RUN_DIR"]}
        return model.corelib.Core(env=run, client="bots")

    MAIN = {"chat": ("chat/main.mjs", "chat/engine.sock"), "core": ("core/main.mjs", "core/box.sock")}

    def start(self, *names):
        for n in names:
            with open(os.path.join(self.dir, n + ".log"), "ab") as f:
                self.blocks[n] = subprocess.Popen([NODE, os.path.join(ROOT, "container", self.MAIN[n][0])], stdin=subprocess.DEVNULL, stdout=f, stderr=f)
        for n in names:
            sock = os.path.join(self.e.env["SB_RUN_DIR"], self.MAIN[n][1])
            assert ss.wait_for(lambda: answers(sock), 15), self.logged(n)

    def crash(self, name):
        p = self.blocks.pop(name)
        p.kill()
        p.wait()

    def logged(self, name):
        with open(os.path.join(self.dir, name + ".log")) as f:
            return f.read()[-3000:]

    def instructions(self):
        argv = self.heard()["argv"]
        with open(argv[argv.index("--system-prompt-file") + 1]) as f:
            return f.read()

    def written(self):
        with open(self.out) as f:
            return [json.loads(x) for x in f]

    def held(self):
        """(holder, chat, agent) of each process that holds an agent (container/chat/holder.mjs), by what it wrote first in its log."""
        out = []
        for log in glob.glob(os.path.join(self.dir, "x", "swarmbox", "chat", "**", "log.jsonl"), recursive=True):
            with open(log) as f:
                began = [json.loads(x)["v"] for x in f if '"d":"start"' in x and '"holder"' in x]
            out += [(v["holder"], os.path.basename(os.path.dirname(log)), v["pid"]) for v in began]
        return out

    def holders(self):
        return [h for h, _, _ in self.held()]

    def kill_agent(self):
        """The agent that heard the last goal dies, and the engine has seen it: a message sent between the two is lost, which no test here is about."""
        pid = self.heard()["pid"]
        holder, chat = next((h, c) for h, c, agent in self.held() if agent == pid)
        os.kill(pid, signal.SIGKILL)
        assert ss.wait_for(lambda: not alive(holder), 30), "the holder outlived its agent"
        engine = model.corelib.Core(client="bots")
        engine.path = os.path.join(self.e.env["SB_RUN_DIR"], self.MAIN["chat"][1])
        assert ss.wait_for(lambda: engine.call("GET", "/chats/" + chat)["proc"] is False, 30), "the engine did not see the end of the agent"

    def close(self):
        pids = self.holders()      # before: a session that closes takes its log along
        try:
            for s in self.core.sessions():
                self.core.act(s["id"], "close")
            with open(self.log) as f:
                pids.append(json.load(f)["pid"])
        except (OSError, AttributeError, model.corelib.CoreError):
            pass
        assert ss.wait_for(lambda: not any(alive(p) for p in pids), 10), "an agent of the test still runs"
        for p in self.blocks.values():
            p.send_signal(signal.SIGTERM)
        for p in self.blocks.values():
            try:
                p.wait(10)
            except subprocess.TimeoutExpired:
                p.kill()
                p.wait()


def answers(sock):
    import socket
    s = socket.socket(socket.AF_UNIX)
    try:
        s.connect(sock)
        return True
    finally:
        s.close()
