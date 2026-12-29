"""The model of a conversation of the Sysop: a session of the core with a closed agent (docs/sysop-design.md, "The model"). It is asked as any client asks
(box-v1), so nothing here knows one agent from another: which of them can be closed is the core's to say, how each one is started and read is its adapter's.

A conversation keeps the name of its session and what it was opened with in `model.json` in its folder. A setting that changed (the instructions, the login, the
model) is told to the same session, which goes on; another agent, or a conversation begun again, is another session, and the one before is closed.

A goal is one message of the session (Model.run_goal). What its agent writes comes back as the changes of the conversation and is told to the EventLog of the
goal, in the words the Studio always had (events.py)."""
import hashlib
import json
import os
import re
import threading
import time
import urllib.parse

from . import connect, ipc, mcphost, prompt
from . import events as eventsmod
from .agents import core as corelib
from .agents import pick, registry
from .clocks import steady

AUTO = "auto"              # the setting: the agent agents.pick chooses
SERVICE, OWNER = "bots", "sysop-"      # who the sessions belong to, for the core: the service, and OWNER + the name of the conversation
POLL = 0.05                # seconds between two looks at the stop request and the deadline (the tests make it shorter)
WAIT_S = 5                 # seconds a request for changes is held
AFTER_DONE = 0.25          # seconds between `done` and the stop of a turn that goes on: time for its answer to reach the model
STOP_WAIT = 3.5            # seconds a stopped turn has to end before it is stopped again, which ends its process
GIVE_UP = 60.0             # seconds the core may be away during a goal
START_MAX = 1000.0         # seconds the first message may wait: the agent's program may have to be installed
SETTLED = 0.15             # seconds without news before a turn that was never seen to go on is asked about

# the words of a model out of quota (a usage, rate or credit limit), in the error of its goal: the brain breaker (service.py) counts them
QUOTA_FAILURE = re.compile(r"usage limit|limit reached|hit your [\w' -]*limit|rate.?limit|quota|credit balance|out of (?:credits|usage)|\b429\b", re.I)
LOGIN_FAILURE = re.compile(r"Not logged in|Please run /login|Invalid API key|OAuth token has expired|authentication_error|Credit balance is too low")
OVERLOADED = re.compile(r"overloaded|\b529\b|capacity", re.I)
QUOTA_UNTIL = re.compile(r"\|(\d{9,11})\b")       # "usage limit reached|<epoch>": when the quota comes back
EXIT_STATUS = re.compile(r"^the brain (?:exited with status (-?\d+)|was killed \(signal (\d+))")
NO_SUCH_CALL = re.compile(r"No such tool available", re.I)
LOST_SESSION = re.compile(r"session|resume|conversation", re.I)
# a turn that ended without an accepted `done` (the reply never came, or every call failed): the goal is not done (error_fields: incomplete)
INCOMPLETE = "the brain ended its turn without calling done"
PREFIX = "mcp__%s__" % mcphost.SERVER
LIVE = {"say": ("say.delta", "text"), "done": ("reply.delta", "summary")}


class Result:
    def __init__(self, outcome, error="", summary="", cost=None, after_done=0, refused=()):
        self.outcome, self.error, self.summary, self.cost = outcome, error, summary, cost
        self.after_done = after_done     # characters written after `done` (dropped): for diagnosis
        self.refused = list(refused)     # the calls made by their bare names, which the agent refused


# ---- what went wrong, as the Studio words it

def error_class(error):
    """The class of a failed goal's error when it will fail the next goal too: "login" (not logged in), "quota" (out of quota), or ""."""
    e = str(error or "")
    if e.startswith("the brain is not logged in"):
        return "login"
    return "quota" if e.startswith("the brain") and QUOTA_FAILURE.search(e) else ""


def error_fields(error):
    """A failure of the model as data the Studio words in the box language (sysop.goal_err_<code>), from goal.error (the English sentence, kept for the log
    and the CLI): {"code"} plus "until" (epoch seconds, quota), "status" (exit). code is brain_login, brain_quota, brain_overloaded, brain_timeout,
    brain_exit, brain_error (any other failure of the model), incomplete, or "" (not the model's)."""
    e = str(error or "")
    cls = error_class(e)
    if cls:
        m = QUOTA_UNTIL.search(e) if cls == "quota" else None
        return dict({"code": "brain_" + cls}, **({"until": int(m.group(1))} if m else {}))
    if e.startswith("the time budget of"):
        return {"code": "brain_timeout"}
    if e.startswith(INCOMPLETE):
        return {"code": "incomplete"}
    if not e.startswith("the brain"):
        return {"code": ""}
    if OVERLOADED.search(e):
        return {"code": "brain_overloaded"}
    m = EXIT_STATUS.search(e)
    if m:
        return {"code": "brain_exit", "status": int(m.group(1)) if m.group(1) else 128 + int(m.group(2))}
    return {"code": "brain_error"}


def died_words(args):
    """How the agent's process ended, for a person: `args` of the notice `died` (a signal's name or the exit code, and its last words)."""
    why, said = str(args.get("why") or ""), str(args.get("said") or "").strip()
    if why.lstrip("-").isdigit():
        how = "exited with status %s" % why
    else:
        import signal
        number = getattr(signal, why, None)
        how = "was killed (signal %s%s%s)" % (int(number) if number else "?", (", " + why[3:]) if why.startswith("SIG") else "",
                                              "; the box may be out of memory" if why in ("SIGKILL", "SIGABRT") else "")
    return "the brain " + how + ((": " + said[:300]) if said else "")


# ---- which agent, and what it is given

class NoAgent(ValueError):
    pass


def agent_of(setting):
    """The agent a setting names (`auto`: the one agents.pick chooses), or NoAgent with what to do about it."""
    t = setting.strip()
    a = pick("brain") if t == AUTO else registry.get(registry.resolve(t))
    if a and a.get("brain_models"):
        return a
    if a:
        raise NoAgent("the brain cannot be %s: it cannot be closed to what the sysop gives it (these can: %s)" % (a["label"], ", ".join(able()) or "none"))
    raise NoAgent("the brain has no agent: install one that can be it (%s)" % ", ".join(able()) if t == AUTO else
                  "the brain %r is no agent of the box (these can be it: %s)" % (t[:80], ", ".join(able()) or "none"))


def able():
    return [a["id"] for a in registry.agents() if a.get("brain_models")]


def options(setting):
    """What a login needs to know of the agent of a setting (connect.py)."""
    try:
        a = agent_of(setting)
    except NoAgent:
        a = {}
    return {"agent": a.get("id") or "", "addon": a.get("addon") or "", "secrets": list((a.get("secrets") or {}).get("env") or []),
            "connect": dict(a.get("brain_connect") or {}), "sign_in": a.get("brain_sign_in") or ""}


def can_enclose():
    """Whether the kernel can shut a closed agent in (swarmbox_enclose.py)."""
    import swarmbox_enclose
    return swarmbox_enclose.abi() > 0


def model_of(setting, agent):
    return setting if setting != AUTO else agent.get("model") or None


def login_hint(agent, base=None):
    """What to do when the agent is not logged in. It is given the agent's variables, the login a connect saved, or a copy of its sign-in (BRAIN_SIGN_IN)."""
    base = os.environ if base is None else base
    secret = list((agent.get("secrets") or {}).get("env") or [])
    if any(base.get(k) for k in secret):
        return "The box gives it %s, which was refused: give it another one." % next(k for k in secret if base.get(k))
    if connect.login_env({"agent": agent["id"], "secrets": secret}, base):
        return "The login saved by a connect was refused (revoked, or expired): connect the sysop again (Sysop > Connect in the Web Studio)."
    return agent.get("login_hint") or "log in to %s" % agent["label"]


def profile(cfg, agent, socket_path, libdir, base=None):
    """What closes the agent (box-v1, `profile`): the instructions, the one server it reaches, the login a connect saved. The login of the host's own
    variables is the engine's to give. SWARMBOX_SYSOP_SANDBOX=0 is a person's choice to do without the wall around its writes."""
    base = os.environ if base is None else base
    return {"kind": "closed", "instructions": prompt.system_prompt(cfg.max_steps, cfg.max_seconds, cfg.autonomy),
            "servers": [mcphost.proxy(socket_path, libdir)],
            "env": connect.login_env({"agent": agent["id"], "secrets": list((agent.get("secrets") or {}).get("env") or [])}, base),
            "disk": "open" if base.get("SWARMBOX_SYSOP_SANDBOX", "1") == "0" else "own"}


def _key(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True).encode("utf-8", "surrogatepass")).hexdigest()[:24]


# ---- one goal

class _Turn:
    """What came of one message so far. Fed with the pages of changes; it tells the EventLog, and knows when the turn is over."""

    def __init__(self, events, done_path):
        self.events, self.done_path = events, done_path
        self.lock = threading.Condition()
        self.sent = False
        self.before = None             # the items that were there
        self.order, self.seen = [], {}       # our items, in the order they came; what was told of each
        self.live, self.began, self.taken = {}, False, False
        self.cost_before = None
        self.error, self.notice = "", None
        self.refused = []
        self.last_text = ""
        self.done_at = None            # when `done` was accepted
        self.chars = 0
        self.lost = None               # why it can no longer be followed
        self.news = time.monotonic()

    # the MCP server tells `done` as soon as it took it
    def listener(self, ev):
        if ev.get("type") == "done" or (ev.get("type") == "call.end" and ev.get("fn") == "done" and ev.get("ok")):
            self.mark_done()

    def mark_done(self):
        if self.done_at is None:
            self.done_at = time.monotonic()

    def done(self):
        if self.done_at is None and os.path.exists(self.done_path):
            self.mark_done()
        return self.done_at

    # ---- the pages
    def page(self, page):
        with self.lock:
            whole = page.get("conversation")
            if whole is not None:
                if self.before is None:
                    self.before = {i["id"] for i in whole["items"]}
                    self.cost_before = whole["live"].get("cost_usd")
                for i in whole["items"]:
                    self.item(i)
                self.lives(whole["live"])
            for c in page.get("changes") or ():
                op = c["op"]
                if op == "item":
                    self.item(c["item"])
                elif op == "append":
                    i = (self.seen.get(c["item_id"]) or {}).get("item")
                    if i is not None:
                        self.item(dict(i, **{c["field"]: (i.get(c["field"]) or "") + c["text"]}))
                elif op == "live":
                    self.lives(c["live"])
            self.news = time.monotonic()
            self.lock.notify_all()

    def lives(self, live):
        self.live = live
        if self.taken and live["turn"]:
            self.began = True

    def item(self, i):
        if i["id"] in self.before:
            return
        if i["type"] == "user":
            self.taken = self.taken or self.sent      # nobody else writes in this session
            return
        if i["type"] == "notice":
            if i["level"] == "error":
                self.notice, self.error = i, i["text"]
            return
        s = self.seen.get(i["id"])
        if s is None:
            s = self.seen[i["id"]] = {"sent": "", "started": False, "whole": False, "late": self.is_late(i)}
            self.order.append(i["id"])
        was, s["item"] = s.get("item"), i
        if s["late"]:                  # `done` is the last word of a goal: what comes after it is counted, never told
            if i["type"] == "text":
                self.chars += len(i["text"]) - len((was or {}).get("text") or "")
            return
        for typ, fields in getattr(self, "_" + i["type"], lambda *_: ())(i, s):
            self.events.emit(typ, **fields)

    def is_late(self, i):
        """Begun after the accepted `done`: that call is among our items already."""
        return self.done() is not None and any(self.seen[k]["item"].get("name") == PREFIX + "done" for k in self.order)

    def _text(self, i, s):
        out, new = [], i["text"][len(s["sent"]):] if i["text"].startswith(s["sent"]) else ""
        if new:
            s["sent"] = i["text"]
            out.append(("text.delta", {"block": i["id"], "text": new}))
        if i["text"].strip():
            self.last_text = i["text"].strip()[-eventsmod.MAX_TEXT:]
        if not i["live"] and not s["whole"]:
            s["whole"] = True
            out.append(("text", {"block": i["id"], "text": eventsmod.cut(i["text"])}))
        return out

    def _thought(self, i, s):
        out = []
        if not s["started"]:
            s["started"] = True
            out.append(("thinking", {"block": i["id"], "state": "started"}))
        if not i["live"] and not s["whole"]:
            s["whole"] = True
            out.append(("thinking", {"block": i["id"], "state": "ended"}))
        return out

    def _tool(self, i, s):
        if not i["name"].startswith(PREFIX):
            if i["status"] in ("failed", "denied") and not s["whole"]:
                s["whole"] = True
                if i["name"] in mcphost.CALLS and NO_SUCH_CALL.search(i["output"] or ""):
                    if i["name"] not in self.refused:
                        self.refused.append(i["name"])
                else:
                    return [("denied", {"fn": i["name"][:80]})]
            return []
        fn, out, given = i["name"][len(PREFIX):], [], i["input"] or ""
        if not s["started"]:
            s["started"] = True
            out.append(("action.start", {"block": i["id"], "fn": fn}))
        if fn in LIVE:
            typ, field = LIVE[fn]
            now = eventsmod.partial_json_string(given, field)
            if now.startswith(s["sent"]) and len(now) > len(s["sent"]):
                new, s["sent"] = now[len(s["sent"]):], now
                out.append((typ, {"block": i["id"], "text": new}))
        if i["status"] != "writing" and not s["whole"]:
            s["whole"] = True
            try:
                args = json.loads(given or "{}")
            except ValueError:
                args = {}
            out.append(("action.args", {"block": i["id"], "fn": fn, "args": eventsmod.small(args)}))
        return out

    # ---- its end
    def cost(self):
        now = self.live.get("cost_usd")
        return None if now is None else round(max(0.0, now - (self.cost_before or 0.0)), 6)


class Model:
    """The session of one conversation. `kept`: the file that keeps its name."""

    def __init__(self, kept, name, log=None, core=None, clock=time.time):
        self.kept, self.name, self.log, self.clock = kept, name, log or (lambda m: None), clock
        self.core = core or corelib.Core(client="bots")
        self.fresh = True              # the session of ensure() has no goal behind it

    # ---- the session
    def state(self):
        d = ipc.read_json(self.kept)
        return d if isinstance(d, dict) and isinstance(d.get("session"), str) else {}

    @property
    def session(self):
        return self.state().get("session")

    def ensure(self, agent, model, given, since=None):
        """Have the session there, of this agent and with this profile. `since`: when the conversation began. None, or why it cannot be had."""
        st, key = self.state(), _key(given)
        if st and (st.get("agent") != agent["id"] or st.get("since") != since):
            self.close()
            st = {}
        try:
            if st:
                changed = dict({"profile": given} if st.get("profile") != key else {}, **({"model": model} if st.get("model") != model and model else {}))
                try:
                    if self.settled(st["session"]) and changed:
                        self.core.call("PATCH", "/sessions/" + st["session"], changed)
                    self.keep(dict(st, profile=key, model=model))
                    self.fresh = False
                    return None
                except corelib.CoreError as e:
                    if e.code != "not_found":
                        raise
                    self.log("the session of the conversation is gone: another one is opened")
            o = self.core.call("POST", "/sessions", {
                "agent": agent["id"], "view": "chat", "folder": {"root": "session", "path": ""}, "worktree": None, "mode": None, "model": model, "title": None,
                "resume": None, "context": False, "keep": True, "message": None, "owner": {"service": SERVICE, "id": OWNER + self.name}, "listed": False, "profile": given})
            self.fresh = True
            self.keep({"session": o["session"]["id"], "agent": agent["id"], "model": model, "profile": key, "since": since})
        except corelib.CoreError as e:
            return "the brain cannot start: %s" % e.message
        return None

    def keep(self, st):
        ipc.write_json(self.kept, st)

    def settled(self, session, seconds=STOP_WAIT * 3):
        """True once nothing of it runs: a goal cut short by the end of the service may still be going."""
        end, stopped = time.monotonic() + seconds, 0.0
        while True:
            state = self.core.call("GET", "/sessions/" + session)["state"]
            if state not in ("working", "waiting"):
                return True
            if time.monotonic() >= end:
                raise corelib.CoreError("busy", "its last turn does not end")
            if time.monotonic() - stopped >= STOP_WAIT:
                stopped = time.monotonic()
                self.act("stop", session)
            time.sleep(POLL)

    def act(self, action, session=None):
        session = session or self.session
        if session:
            try:
                self.core.act(session, action)
                return True
            except corelib.CoreError as e:
                if e.code != "not_found":
                    self.log("%s of the session %s: %s" % (action, session, e))
        return False

    def close(self, session=None):
        """The conversation is over: its session (or the one given) goes with all it kept."""
        session = session or self.session
        if session:
            self.act("close", session)
            if self.session == session:
                self.forget()

    def forget(self):
        ipc.remove(self.kept)

    # ---- one goal
    def run_goal(self, agent, text, goal_dir, stop_check, tick, deadline, max_seconds, events, clock=None):
        """Send one goal and follow its turn to the end."""
        session, clock = self.session, steady(clock or self.clock)
        turn = _Turn(events, os.path.join(goal_dir, "done.json"))
        over = threading.Event()
        events.listeners.append(turn.listener)
        body = {"request": self.core.request(), "content": {"text": text, "images": []}, "when": "now"}
        follower = threading.Thread(target=self._follow, args=(session, turn, body, over), name="sysop-model", daemon=True)
        follower.start()
        outcome, stopped, first_stop = None, None, None
        mono_end = time.monotonic() + (deadline - clock()) if deadline is not None else None
        state = None
        try:
            while True:
                if stopped is None:
                    if stop_check():
                        outcome = "stopped"
                    elif deadline is not None and (clock() >= deadline + 1 or time.monotonic() >= mono_end + 1):
                        outcome = "timeout"
                    elif turn.done() is not None and time.monotonic() - turn.done() >= AFTER_DONE:
                        outcome = "after_done"
                    if outcome:
                        stopped = first_stop = time.monotonic()
                        self.act("stop", session)
                elif time.monotonic() - stopped >= STOP_WAIT:
                    self.log("the brain did not end its turn %.0f s after it was stopped: its process is ended (the next goal goes on in the session)" % (time.monotonic() - first_stop))
                    stopped = time.monotonic()
                    self.act("stop", session)
                tick()
                state = self._over(session, turn, outcome)
                if state is not None:
                    break
                with turn.lock:
                    turn.lock.wait(POLL)
        except BaseException:
            self.act("stop", session)
            raise
        finally:
            over.set()
            try:
                events.listeners.remove(turn.listener)
            except ValueError:
                pass
        with turn.lock:
            cost = turn.cost()
            if cost is not None:
                events.emit("usage", cost=cost)
            tick()
            return self._result(agent, turn, state, outcome, cost, max_seconds)

    def _over(self, session, turn, outcome):
        """The session as it stands when the turn is over, else None."""
        with turn.lock:
            if turn.lost is not None:
                return {"state": "gone", "problem": {"message": turn.lost}}
            if not turn.sent and outcome is None:
                return None
            going = bool(turn.live.get("turn"))
            seen = turn.taken and turn.began and not going
            quiet = not going and time.monotonic() - turn.news >= SETTLED and (turn.taken or turn.error or outcome)
        if not (seen or quiet):
            return None
        try:
            s = self.core.call("GET", "/sessions/" + session)
        except corelib.CoreError as e:
            return {"state": "gone", "problem": {"message": "its session is gone"}} if e.code == "not_found" else None
        if s["state"] in ("working", "waiting") or (s["state"] == "starting" and outcome is None):
            return None
        return s

    def _follow(self, session, turn, body, over):
        """Reads the conversation until the goal is over; sends the message once it knows what was there before."""
        cursor, away, tries = "", None, 0
        while not over.is_set():
            try:
                q = "?after=%s&wait_s=%d" % (urllib.parse.quote(cursor, safe=""), WAIT_S) if cursor else ""
                page = self.core.call("GET", "/sessions/%s/changes%s" % (session, q), timeout=WAIT_S + 20)
            except corelib.CoreError as e:
                if e.code == "not_found":
                    return turn_lost(turn, "its session is gone")
                away = away or time.monotonic()
                if time.monotonic() - away >= GIVE_UP:
                    return turn_lost(turn, e.message)
                tries += 1
                over.wait(min(2.0, 0.05 * 2 ** tries))
                continue
            away, tries = None, 0
            turn.page(page)
            if not cursor:
                turn.sent = True
                threading.Thread(target=self._send, args=(session, turn, body, over), name="sysop-send", daemon=True).start()
            cursor = page["cursor"]

    def _send(self, session, turn, body, over):
        """The message is asked again under the same name while the core is away: it goes to the agent once."""
        end = time.monotonic() + GIVE_UP
        while not over.is_set():
            try:
                self.core.call("POST", "/sessions/%s/messages" % session, body, timeout=START_MAX)
                if over.is_set() and not turn.taken:
                    self.act("stop", session)      # it was stopped while the message was on its way
                return
            except corelib.CoreError as e:
                if e.code == "unavailable" and time.monotonic() < end:
                    over.wait(0.2)
                    continue
                with turn.lock:
                    turn.error = turn.error or e.message
                    turn.news = 0.0
                    turn.lock.notify_all()
                return

    def _result(self, agent, turn, state, outcome, cost, max_seconds):
        d = ipc.read_json(turn.done_path)
        summary = str(d.get("summary", "")) if isinstance(d, dict) else ""
        said = turn.last_text
        problem = ((state.get("problem") or {}).get("message") or turn.error or "").strip()

        def failed(why, words=""):
            return Result("failed", why, words, cost, refused=turn.refused)
        if outcome == "stopped":
            return Result("stopped", "stopped by the user", summary or said, cost)
        if summary:
            return Result("done", "", summary, cost, after_done=turn.chars)
        if outcome == "timeout":
            return failed("the time budget of %d s is spent: the brain was stopped" % max_seconds, said)
        login = re.compile(agent["brain_login_failure"]) if agent.get("brain_login_failure") else LOGIN_FAILURE
        if state["state"] == "login_needed" or login.search(problem) or login.search(said):
            return failed("the brain is not logged in (%s). %s" % (agent["cmd"], login_hint(agent)))
        notice = turn.notice or {}
        if notice.get("code") == "died":
            return failed(died_words(notice["args"]))
        if state["state"] == "gone":
            self.forget()
            return failed("the brain cannot be reached: %s" % problem)
        if problem:
            if not turn.taken or LOST_SESSION.search(problem):
                self.close()           # an agent that cannot go on with its conversation: the next goal begins another
            return failed("the brain reported an error: %s" % problem[:300])
        bare = turn.refused
        why = INCOMPLETE + (" (it called %s by the bare name%s, which was refused)" % (", ".join(bare), "" if len(bare) == 1 else "s") if bare else "")
        return failed(why, said)


def turn_lost(turn, why):
    with turn.lock:
        turn.lost = why
        turn.lock.notify_all()


def retry_note(names):
    """The host's note of the one retry of a goal whose calls to `names` were refused for their bare names (service.py)."""
    return ("[note from the host: your calls to %s failed and did nothing, because you called them by their bare names. Call each one by its full name, as your "
            "instructions list it (here %s). Your other calls of this goal stand. Finish the goal now, and end with %sdone.]"
            % (", ".join(names), ", ".join(PREFIX + n for n in names), PREFIX))


def ours(core):
    """The sessions the Sysop opened, those of conversations that ended among them."""
    return [s["id"] for s in core.sessions() if (s.get("owner") or {}).get("service") == SERVICE and s["owner"]["id"].startswith(OWNER)]
