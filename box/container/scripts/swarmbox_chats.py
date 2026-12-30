"""The conversations of the Chat (docs/chat-mode.md) as tabs: a TabsBackend that asks the chat engine, and `beside`, which puts it next to
the terminals' own. Standard library only; swarmbox-tabs.py is the one that uses it."""
import http.client
import json
import os
import re
import socket

import swarmbox_agents
from swarmbox_tabs_base import ScreenCapture, Tab, TabsBackend, TabsError


class _ChatConnection(http.client.HTTPConnection):
    """HTTP on the unix socket of the chat engine (container/chat/api.mjs)."""

    def __init__(self, path, timeout):
        http.client.HTTPConnection.__init__(self, "chat", timeout=timeout)
        self.path = path

    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.settimeout(self.timeout)
        self.sock.connect(self.path)


ADDRESS = re.compile(r"c[0-9]+")
START_TIMEOUT = 60.0  # a message may have to start the agent, and the first context of a repository takes some seconds
# the engine's one word for a chat -> the state a terminal reports (OSC 7501), which every reader of the tabs knows
STATES = {"needs": "blocked", "login": "blocked", "working": "working", "error": "error", "idle": "done"}
# the engine's refusals in the words of this command
ERRORS = {"no_such_chat": "no_such_tab", "busy": "busy_tab", "bad_option": "bad_body", "empty": "bad_body", "no_folder": "bad_body", "no_chat": "bad_body"}


class ChatBackend(TabsBackend):
    """The conversations of the Chat, as tabs. No engine (the Chat is off): no chats, and nothing else changes."""

    name = "chat"

    def __init__(self, run_dir, timeout, redact):
        self.path = os.path.join(run_dir, "chat", "engine.sock")
        self.timeout, self.redact = timeout, redact
        self.rows, self.failed = {}, None

    def call(self, method, path, body=None, timeout=None):
        conn = _ChatConnection(self.path, timeout or self.timeout)
        try:
            data = None if body is None else json.dumps(body).encode("utf-8")
            conn.request(method, "/v1/" + path, body=data, headers={"Content-Type": "application/json"} if data else {})
            res = conn.getresponse()
            obj = json.loads(res.read().decode("utf-8", "replace"))
        except socket.timeout:
            raise TabsError("timeout", "the chat engine did not answer in %g s" % (timeout or self.timeout))
        except (OSError, http.client.HTTPException, ValueError) as e:
            raise TabsError("backend_error", "the chat engine does not answer: %s" % e)
        finally:
            conn.close()
        if res.status >= 300:
            code = str(obj.get("error") or "backend_error")
            raise TabsError(ERRORS.get(code, code), str(obj.get("message") or code))
        return obj

    def load(self):
        """Every chat by its address; {} without an engine. One that does not answer hides its chats, never the terminals: `failed` says why."""
        self.rows, self.failed = {}, None
        if os.path.exists(self.path):
            try:
                self.rows = {str(c["id"]): c for c in self.call("GET", "chats")["chats"]}
            except TabsError as e:
                self.failed = e
        return self.rows

    def list_tabs_raw(self, first=1):
        """The chats as rows of the tab list, numbered from `first`; one that is open in a terminal is its tab's, and one that is parked is in no tab."""
        home, out = os.path.expanduser("~"), []
        for c in self.load().values():
            if c.get("place") == "terminal" or ((c.get("labels") or {}).get("swarmbox.parked") and c.get("status") not in ("working", "needs")):
                continue
            cwd = str(c.get("cwd") or "")
            if home != "/" and (cwd == home or cwd.startswith(home + "/")):
                cwd = "~" + cwd[len(home):]
            n = first + len(out)
            a = swarmbox_agents.get(str(c.get("agent") or "")) or {}
            out.append(Tab(c["id"], n, c["id"], cwd, a.get("cmd") or str(c.get("agent") or ""), c["id"], [c["id"]], False, "%d:%s" % (n, c["id"])))
        return out

    def kind(self, tab):
        return "chat"

    def resolve_id(self, name):
        if self.failed:
            raise self.failed
        c = self.rows.get(name) or {}
        return str(c.get("tab") or "") if c.get("place") == "terminal" and c.get("tab") else name

    def post(self, cid, what, body=None, timeout=None):
        return self.call("POST", "chats/%s/%s" % (cid, what), body or {}, timeout=timeout)

    def tab_status(self, tab):
        c = self.rows.get(tab.id)
        if not c:
            return None
        ask = (c.get("asks") or [None])[0]
        said = "sign in needed: open it in the terminal" if c.get("status") == "login" else str(c.get("error") or "")
        if ask:
            said = str(ask.get("title") or "") if ask.get("kind") != "question" else str(((ask.get("questions") or [{}])[0]).get("text") or "")
        elif c.get("status") == "working":
            said = str(c.get("activity") or "")
        out = {"state": STATES.get(c.get("status"), "idle"), "app": str(c.get("agent") or "")[:32]}
        if out["state"] == "done" and not c.get("prompt"):
            out["state"] = "idle"
        if said:
            out["msg"] = self.redact(said)[:160]
        if c.get("tasks"):
            out["background"] = int(c["tasks"])
        return out

    def tab_labels(self, tab):
        c = self.rows.get(tab.id) or {}
        out = dict(c.get("labels") or {})
        out["swarmbox.agent"] = str(c.get("agent") or "")
        if c.get("title") and not out.get("swarmbox.title"):
            out["swarmbox.title"] = str(c["title"])[:60]
        return out

    def tab_requests(self, tab):
        return [str(r) for r in self.call("GET", "chats/%s/requests" % tab.id)["requests"]]

    def tab_status_ms(self, tab):
        return (self.rows.get(tab.id) or {}).get("last_ms") or None

    def tab_app(self, tab):
        return (self.rows.get(tab.id) or {}).get("agent")

    def tab_state(self, tab):
        self.load()
        return True, {"blocked": "dialog", "working": "busy"}.get((self.tab_status(tab) or {}).get("state"), "idle")

    def _text(self, tab, lines):
        return self.call("GET", "chats/%s/text?lines=%d" % (tab.id, lines))["text"]

    def capture_plain_rows(self, tab):
        return self._text(tab, 200).split("\n")

    def capture_screen(self, tab, lines):
        n = int(lines) if lines else 200
        text = self._text(tab, n)
        # a conversation has no colours: an ESC in it is text a program wrote
        return ScreenCapture(text.replace("\x1b", ""), [0, 0], False, False, "", [100, min(n, text.count("\n") + 1)], n)

    def set_labels(self, tab, labels):
        self.post(tab.id, "labels", {"labels": labels})

    def rename_tab(self, tab, title, source="user"):
        self.set_labels(tab, {"swarmbox.title": title, "swarmbox.title_source": source})

    def close_tab(self, tab):
        self.post(tab.id, "close", timeout=START_TIMEOUT)

    def open_chat(self, agent, cwd, labels):
        if not os.path.exists(self.path):
            return TabsBackend.open_chat(self, agent, cwd, labels)
        return str(self.call("POST", "chats", {"agent": agent, "cwd": cwd, "labels": labels}, timeout=START_TIMEOUT)["id"])

    def answer(self, tab, text):
        """Answer the oldest open request."""
        cid = tab.id
        c = self.load().get(cid) or {}
        ask = (c.get("asks") or [None])[0]
        if not ask:
            raise TabsError("bad_body", "no request is open in %s" % cid)

        def pick(options, said):
            low = said.strip().lower()
            if low.isdigit() and 1 <= int(low) <= len(options):
                return options[int(low) - 1]
            return next((o for o in options if low and low in (str(o.get("label") or "").lower(), str(o.get("id") or "").lower(), str(o.get("role") or "").lower())), None)

        if ask.get("kind") != "question":
            options = ask.get("options") or []
            hit = pick(options, {"yes": "allow", "y": "allow", "no": "deny", "n": "deny"}.get(text.strip().lower(), text))
            if not hit:
                raise TabsError("bad_body", "not one of the options: %s" % ", ".join("%d. %s" % (i + 1, o.get("label")) for i, o in enumerate(options)))
            self.post(cid, "answer", {"ask": ask["id"], "option": hit["id"]})
            return
        questions = ask.get("questions") or []
        said = [x for x in text.split("\n") if x.strip()] if len(questions) > 1 else [text.strip()]
        if len(said) != len(questions):
            raise TabsError("bad_body", "%d questions are open: give one line for each" % len(questions))
        answers = {}
        for q, line in zip(questions, said):
            options = q.get("options") or []
            parts = [p.strip() for p in line.split(",")] if q.get("multi") else [line]
            got = [pick(options, p) for p in parts]
            if all(got):
                answers[q["id"]] = [o["id"] for o in got]
            elif q.get("free"):
                answers[q["id"]] = line.strip()
            else:
                raise TabsError("bad_body", "not one of the options: %s" % ", ".join("%d. %s" % (i + 1, o.get("label")) for i, o in enumerate(options)))
        self.post(cid, "answer", {"ask": ask["id"], "answers": answers})

    def deliver(self, tab, steps, submit=False, queue=False, slash=False, typed=False):
        """A message under the guards of an agent's tab, {Esc}, or an answer to its open request."""
        texts = [v for k, v in steps if k == "text"]
        keys = [v for k, v in steps if k == "key" and v != "Enter"]
        state = self.tab_state(tab)[1]
        out = {"ok": True, "tab": tab.id, "pane": tab.pane, "submitted": False}
        if not texts:
            if keys and all(k in ("Escape", "C-c") for k in keys):
                self.post(tab.id, "stop")
                return out
            raise TabsError("unsupported", "a chat takes no keys but {Esc}: send it a message, or answer its open request with the number of an option")
        if len(texts) > 1 or keys:
            raise TabsError("bad_body", "one text per message for a chat, without keys")
        text = texts[0]
        if state == "dialog":
            if not typed:
                raise TabsError("dialog_open", "a request is open in the chat; answer it with input or `answer` (the number of an option), nothing was sent")
            self.answer(tab, text)
            return dict(out, submitted=True, verified=True)
        if not submit:
            raise TabsError("unsupported", "a chat has no input box to type into: send the text with --run")
        if state == "busy" and not queue:
            raise TabsError("busy_tab", "the agent in the chat is busy; nothing was sent (use --queue to queue the message, or stop it with --input {Esc})")
        a = swarmbox_agents.get(self.tab_app(tab) or "") or {}
        reserved = tuple(p for p in a.get("reserved_prefixes") or ["/", "!"] if p)
        if not slash and text.startswith(reserved):
            raise TabsError("slash_refused", "text that starts with %s is a command for the agent, not a prompt; nothing was sent (--slash allows it)"
                            % " or ".join('"%s"' % p for p in reserved))
        self.post(tab.id, "prompt", {"text": text}, timeout=START_TIMEOUT)
        return dict(out, submitted=True, verified=True)


class Beside:
    """Two backends as one: a call about a tab goes to the one that holds it, and everything else to the terminals'."""

    def __init__(self, terminals, chats):
        self.terminals, self.chats = terminals, chats

    def __getattr__(self, name):
        return getattr(self.terminals, name)

    def _of(self, address):
        return self.chats if ADDRESS.fullmatch(address) else self.terminals

    def list_tabs_raw(self):
        tabs = self.terminals.list_tabs_raw()
        return tabs + self.chats.list_tabs_raw(len(tabs) + 1)

    def live_tab_ids(self):
        return self.terminals.live_tab_ids() | self.chats.live_tab_ids()

    def resolve_id(self, name):
        return self._of(name).resolve_id(name)

    def open_chat(self, agent, cwd, labels):
        return self.chats.open_chat(agent, cwd, labels)


def _by_tab(name):
    def call(self, tab, *args, **kw):
        return getattr(self._of(tab.id), name)(tab, *args, **kw)
    call.__name__ = name
    return call


# focus_tab is not here: the box has one active tab, of either kind, and the terminals' backend keeps it
for _name in ("kind", "capture_screen", "capture_plain_rows", "tab_app", "tab_state", "tab_status", "tab_status_ms", "tab_labels", "tab_requests", "tab_foreground", "tab_agent", "tab_more",
              "set_labels", "rename_tab", "close_tab", "deliver", "answer"):
    setattr(Beside, _name, _by_tab(_name))


def beside(terminals, run_dir, timeout, redact):
    return Beside(terminals, ChatBackend(run_dir, timeout, redact))
