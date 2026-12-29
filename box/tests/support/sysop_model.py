"""The model of the Sysop with no model behind it: the sessions of the core that have a closed agent (box-v1, `profile`), whose agent plays a script over the
REAL MCP server of the goal. `FakeTabs` answers with it, so a Sysop in this process and one in a process of its own meet the same one; test_sysop_model.py runs
its scenarios on this and on the real engine with the fake `claude` (tests/support/fixtures/sysop/bin), which plays the same scripts.

It reads, at each message, from `env` (the environment of the test, by default):
SWARMBOX_TEST_FAKE_CLAUDE_SCRIPT  a JSON list of steps: {"tool", "args"} | {"sleep"} | {"touch"} | {"waitfile"} | {"text"} | {"bare", "args"} (a call by its bare
                                  name, which the agent refuses), each with "if_goal" / "unless_goal" when it is not for every goal
SWARMBOX_TEST_FAKE_CLAUDE_MODE    a word, or @FILE that has it: script | notloggedin | quota | crash | crash-after (its second turn) | hang (the first stop does nothing) | quiet | badresume
SWARMBOX_TEST_FAKE_CLAUDE_LOG     gets what the agent was given: {"stdin", "session", "goals", "model", "agent", "instructions", "env"}
SWARMBOX_TEST_FAKE_CLAUDE_OUT     gets one line for each call: {"tool", "args", "is_error", "text"}"""
import json
import os
import socket
import threading
import time

COST = 0.0012
PREFIX = "mcp__sysop__"


def _now():
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())


def _peer_open(sock):
    try:
        return sock.recv(1, socket.MSG_PEEK | socket.MSG_DONTWAIT) != b""
    except BlockingIOError:
        return True
    except OSError:
        return False


class _Cut(Exception):
    """The turn was stopped."""


class _Died(Exception):
    pass


class _Session:
    def __init__(self, model, sid, body):
        self.model, self.id, self.body = model, sid, dict(body)
        self.cond = model.cond
        self.items, self.told, self.live = [], [], {"turn": False, "cost_usd": 0.0}
        self.goals, self.stops, self.problem, self.closed = 0, 0, None, False
        self.state = "idle"
        self.link = None
        self.requests = set()

    # ---- what is told
    def tell(self, change):
        with self.cond:
            self.told.append(dict(change, n=len(self.told) + 1))
            self.cond.notify_all()

    def put(self, **item):
        old = next((i for i in self.items if i["id"] == item["id"]), None)
        with self.cond:
            if old is None:
                old = {"at": _now(), "parent": None}
                self.items.append(old)
            old.update(item)
            self.tell({"op": "item", "item": dict(old)})

    def append(self, iid, field, text):
        with self.cond:
            next(i for i in self.items if i["id"] == iid)[field] += text
            self.tell({"op": "append", "item_id": iid, "field": field, "text": text})

    def lives(self, **changed):
        with self.cond:
            self.live = dict(self.live, **changed)
            self.tell({"op": "live", "live": dict(self.live)})

    def page(self, after, wait_s):
        with self.cond:
            place = "%s:%d"
            try:
                name, n = after.rsplit(":", 1)
                n = int(n) if name == self.id else None
            except ValueError:
                n = None
            if n is None:
                return {"cursor": place % (self.id, len(self.told)), "changes": [],
                        "conversation": {"session_id": self.id, "cursor": place % (self.id, len(self.told)), "items": [dict(i) for i in self.items], "older": 0,
                                         "asks": [], "queue": [], "live": dict(self.live)}}
            self.cond.wait_for(lambda: len(self.told) > n or self.closed or not self.model.up, wait_s)
            return {"cursor": place % (self.id, len(self.told)), "changes": self.told[n:], "conversation": None}

    def shape(self):
        b = self.body
        return {"id": self.id, "agent": b["agent"], "view": "chat", "state": self.state, "problem": self.problem, "title": b["title"], "owner": b["owner"],
                "listed": b["listed"], "worktree": None, "folder": b["folder"], "kept": True, "asks": 0, "changed_at": "2026-12-29T00:00:00.000Z"}

    # ---- a turn
    def send(self, body):
        with self.cond:
            if body["request"]["id"] in self.requests:
                return
            self.requests.add(body["request"]["id"])
            self.goals += 1
            self.stops, self.state, self.problem = 0, "working", None
            self.put(id="u%d" % self.goals, type="user", text=body["content"]["text"], images=[], by=body["request"]["author"])
            self.lives(turn=True)
        threading.Thread(target=self.turn, args=(body["content"]["text"], self.goals), name="fake-model", daemon=True).start()

    def turn(self, text, n):
        env = self.model.env
        mode = env.get("SWARMBOX_TEST_FAKE_CLAUDE_MODE") or "script"
        if mode.startswith("@"):
            with open(mode[1:]) as f:
                mode = f.read()
        state, problem = "idle", None
        try:
            self.log(text)
            self.play(text, n, mode)
        except _Cut:
            pass
        except _Died as e:
            why, said = e.args
            self.put(id="n%d" % n, type="notice", level="error", code="died", args={"why": why, "said": said}, text="The agent's process ended in the middle of a turn.")
        except _Refused as e:
            state, problem = e.state, {"code": e.state, "message": str(e)}
            self.put(id="n%d" % n, type="notice", level="error", code="agent_error", args={}, text=str(e))
        except (OSError, EOFError, ValueError) as e:
            self.put(id="n%d" % n, type="notice", level="error", code="agent_error", args={}, text="the fake model: %r" % e)
        if mode != "quota":
            self.live = dict(self.live, cost_usd=round(self.live["cost_usd"] + COST, 6))
        with self.cond:
            if self.closed:
                return
            self.state, self.problem = state, problem
            self.lives(turn=False)

    def log(self, text):
        where = self.model.env.get("SWARMBOX_TEST_FAKE_CLAUDE_LOG")
        if not where:
            return
        p = self.body["profile"]
        with open(where + ".tmp", "w") as f:
            json.dump({"stdin": text, "session": self.id, "goals": self.goals, "model": self.body["model"], "agent": self.body["agent"],
                       "instructions": p["instructions"], "env": p["env"]}, f)
        os.replace(where + ".tmp", where)

    def rest(self, seconds):
        """Waits, and the turn ends here when it is stopped."""
        with self.cond:
            if self.cond.wait_for(lambda: self.stops or self.closed, seconds):
                raise _Cut()

    def play(self, text, n, mode):
        env = self.model.env
        if mode == "notloggedin":
            raise _Refused("login_needed", "Not logged in \u00b7 Please run /login")
        if mode == "quota":
            raise _Refused("idle", "Claude AI usage limit reached|1796700000")
        if mode == "badresume":
            raise _Refused("failed", "No conversation found with session ID: gone")
        if mode == "crash" or (mode == "crash-after" and n >= 2):
            raise _Died("3", "boom: the brain crashed")
        if mode == "hang":
            with self.cond:
                self.cond.wait_for(lambda: self.stops >= 2 or self.closed)
            raise _Died("SIGKILL", "")
        if mode == "quiet":
            self.put(id="q%d" % n, type="text", text="nothing to do", live=False)
            return
        steps = []
        if env.get("SWARMBOX_TEST_FAKE_CLAUDE_SCRIPT"):
            with open(env["SWARMBOX_TEST_FAKE_CLAUDE_SCRIPT"]) as f:
                steps = json.load(f)
        for k, st in enumerate(steps):
            self.rest(0)
            if ("if_goal" in st and st["if_goal"] not in text) or ("unless_goal" in st and st["unless_goal"] in text):
                continue
            iid = "t%d_%d" % (n, k)
            if "sleep" in st:
                self.rest(st["sleep"])
            elif "touch" in st:
                open(st["touch"], "w").close()
            elif "waitfile" in st:
                end = time.monotonic() + 60
                while not os.path.exists(st["waitfile"]) and time.monotonic() < end:
                    self.rest(0.005)
            elif "text" in st:
                self.put(id=iid, type="text", text="", live=True)
                for w in st["text"].split(" "):
                    self.append(iid, "text", w + " ")
                self.put(id=iid, text=st["text"], live=False)
            elif "bare" in st:
                self.put(id=iid, type="tool", kind="other", name=st["bare"], status="failed", input=json.dumps(st.get("args", {})), output="Error: No such tool available: %s" % st["bare"])
            else:
                self.call(iid, st["tool"], st.get("args", {}))

    def call(self, iid, name, args):
        given = json.dumps(args)
        self.put(id=iid, type="tool", kind="mcp", name=PREFIX + name, status="writing", input="", output=None)
        for part in (given[:len(given) // 2], given[len(given) // 2:]):
            self.append(iid, "input", part)
        self.put(id=iid, status="running", input=given)
        r = self.rpc("tools/call", {"name": name, "arguments": args, "_meta": {"claudecode/toolUseId": iid, "progressToken": 1}})
        res = r.get("result") or {}
        text = "".join(c.get("text", "") for c in res.get("content", [])) if res else json.dumps(r.get("error"))
        wrong = bool(res.get("isError")) or not res
        self.put(id=iid, status="failed" if wrong else "done", output=text)
        out = self.model.env.get("SWARMBOX_TEST_FAKE_CLAUDE_OUT")
        if out:
            with open(out, "a") as f:
                f.write(json.dumps({"tool": name, "args": args, "is_error": wrong, "text": text}) + "\n")

    def rpc(self, method, params):
        """One connection for each goal's server, as the proxy of a real agent has."""
        if self.link is None or not _peer_open(self.link[0]):
            self.hang_up()
            s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            s.connect(self.body["profile"]["servers"][0]["args"][-1])
            self.link = (s, s.makefile("r", encoding="utf-8", errors="replace"), s.makefile("w", encoding="utf-8"))
        _, rf, wf = self.link
        wf.write(json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params}) + "\n")
        wf.flush()
        line = rf.readline()
        if not line:
            raise EOFError("the MCP server went away")
        return json.loads(line)

    def hang_up(self):
        for x in reversed(self.link or ()):
            try:
                x.close()
            except OSError:
                pass
        self.link = None

    def stop(self):
        with self.cond:
            if self.state == "working":
                self.stops += 1
                self.cond.notify_all()

    def close(self):
        with self.cond:
            self.closed = True
            self.cond.notify_all()
        if self.link is not None:
            try:
                self.link[0].shutdown(socket.SHUT_RDWR)
            except OSError:
                pass
            self.hang_up()


class _Refused(Exception):
    def __init__(self, state, words):
        super().__init__(words)
        self.state = state


class FakeModel:
    """answer(method, path, query, body) -> (status, object), or None when what is asked is not a session of a model."""

    def __init__(self, env=None):
        self._env = env
        self.cond = threading.Condition(threading.RLock())
        self.sessions, self.count, self.up = {}, 0, True
        self.opened, self.changed = [], []         # the bodies of every POST /sessions and PATCH, for a test to read
        self.refuse = None                         # (code, message): what opening a session answers

    @property
    def env(self):
        return os.environ if self._env is None else self._env

    def answer(self, method, at, q, body):
        parts = at.split("/")
        if parts[0] != "sessions":
            return None
        if len(parts) == 1:
            if method != "POST" or not body.get("profile"):
                return None
            self.opened.append(body)
            if self.refuse:
                return 409, {"error": {"code": self.refuse[0], "message": self.refuse[1]}}
            with self.cond:
                self.count += 1
                s = self.sessions["ses_model%d" % self.count] = _Session(self, "ses_model%d" % self.count, body)
            return 200, {"session": s.shape(), "message_id": None}
        if not parts[1].startswith("ses_model"):
            return None
        s = self.sessions.get(parts[1])
        if s is None:
            return 404, {"error": {"code": "not_found", "message": "no such session"}}
        did = lambda: (200, {"session": s.shape(), "message_id": None})  # noqa: E731
        what = parts[2] if len(parts) > 2 else ""
        if what == "changes":
            return 200, s.page(q.get("after") or "", float(q.get("wait_s") or 0))
        if what == "messages":
            s.send(body)
        elif what == "actions" and body["action"] == "stop":
            s.stop()
        elif what == "actions" and body["action"] == "close":
            s.close()
            self.sessions.pop(s.id, None)
        elif method == "PATCH":
            self.changed.append(body)
            s.body.update({k: body[k] for k in ("model", "profile") if k in body})
        elif method == "GET":
            return 200, s.shape()
        return did()

    def shapes(self):
        return [s.shape() for s in list(self.sessions.values())]

    def stop(self):
        """Nobody waits any longer."""
        with self.cond:
            self.up = False
            self.cond.notify_all()
        for s in list(self.sessions.values()):
            s.close()


class InProcess:
    """A client of the core (swarmbox_core.Core) that asks a FakeTabs in this process."""

    def __new__(cls, tabs, client="bots"):
        from swarmbox_sysop.model import corelib

        class Core(corelib.Core):
            def call(self, method, where, body=None, timeout=None):
                if not tabs.up:
                    raise corelib.CoreError("unavailable", "the fake core does not answer")
                status, o = tabs.answer(method, "/v1" + where, None if body is None else dict({"request": self.request()}, **body))
                if status >= 300:
                    raise corelib.CoreError(o["error"]["code"], o["error"]["message"], status)
                return json.loads(json.dumps(o))
        return Core(client=client)
