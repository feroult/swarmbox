"""The box as the sysop uses it: its sessions, what they show and its worktrees, all asked of the core (box-v1, docs/core.md), as every client does.

  box_state(section)           -> {"schema": 2, "active", "folders": [...], "shells": [...], "parked": [...], ...}
  list_tabs()                  -> [{"tab": "t3", "session", "kind", "label": "1:api", "index", "name", "dir", "cmd", "active", ...}]
  screen(tab, lines=None)      -> {"tab", "text", "cursor", "size", "lines", ...}
  send(tab, run=T | input=T)   -> {"ok": true, "tab", "submitted"} (+ "verified": False when an agent did not show that it took it)
  open_tab(...) / focus_tab / rename_tab / close_tab / worktree
  parked()                     -> the parked sessions; resume(session) -> the tab it is again
  record_prompt(tab, text)     -> bool: tells the Web Studio a prompt was typed into an agent tab (its last-prompt bar), over loopback HTTP

The sysop says a tab as a person does (t3, c3); a session is found by it at each call. A failure is TabsError(code, msg), in the words of the core, but for
those the model is told about (WORDS).
"""
import json
import os
import urllib.parse
import urllib.request

from .agents import core

READ_TIMEOUT = 20.0        # list, screen, state
SEND_TIMEOUT = 120.0       # send: the wait for an earlier one (30 s), the pauses between keys and the check that the text left the input box
ENV_STUDIO_URL = "SWARMBOX_SYSOP_STUDIO_URL"     # the Web Studio's base URL (tests); else http://127.0.0.1:<SWARMBOX_WEB_PORT or 7681>
STUDIO_TIMEOUT = 2.0
WORDS = {"unavailable": "tabs_unavailable", "timeout": "tabs_timeout", "not_found": "no_such_tab", "busy": "busy_tab", "bad_request": "usage"}


class TabsError(Exception):
    def __init__(self, code, msg=""):
        Exception.__init__(self, "%s: %s" % (code, msg) if msg else code)
        self.code, self.msg = code, msg


def query(where, **given):
    given = {k: v for k, v in given.items() if v is not None}
    return where + ("?" + urllib.parse.urlencode(given) if given else "")


class Tabs:
    def __init__(self, env=None, read_timeout=READ_TIMEOUT, send_timeout=SEND_TIMEOUT):
        self.env = dict(os.environ if env is None else env)
        self.read_timeout, self.send_timeout = read_timeout, send_timeout

    # ---- the core
    def ask(self, method, where, body=None, timeout=None):
        try:
            return core.Core(self.env, client="sysop", timeout=timeout or self.read_timeout).call(method, where, body)
        except core.CoreError as e:
            raise TabsError(WORDS.get(e.code, e.code), e.message)

    def read(self, where, **given):
        return self.ask("GET", query("/" + where, **given))["state"]

    def act(self, group, action, target=None, timeout=None, **args):
        return self.ask("POST", "/%s/actions" % group, {"action": action, "target": target, "args": args}, timeout)["result"] or {}

    def _row(self, tab):
        for r in self.list_tabs():
            if r["tab"] == tab and r.get("session"):
                return r
        raise TabsError("no_such_tab", "no tab %s" % tab)

    def _session(self, tab):
        return "/sessions/%s" % self._row(tab)["session"]

    # ---- what there is
    def box_state(self, section="workspace"):
        sec = str(section or "workspace").strip().lower()
        if sec not in ("workspace", "system", "all"):
            raise TabsError("usage", "section must be workspace, system, or all")
        out = self.read("overview/system" if sec == "system" else "overview")
        if sec == "all":
            out["system"] = {k: v for k, v in self.read("overview/system").items() if k != "schema"}
        return out

    def list_tabs(self):
        """What there is, without the words of the person and of the agent: those are read by `requests`, which takes the secrets out."""
        rows = [{k: v for k, v in r.items() if v not in (None, "", []) and k not in ("asked", "replied", "loading", "size", "repository")} for r in self.read("screens")["screens"]]
        for r in rows:
            r["created_ms"] = int(core.seconds_of(r["opened_at"]) * 1000)
        return rows

    def screen(self, tab, lines=None):
        return dict(self.read("screens/text", session=tab, lines=int(lines) if lines else None), tab=tab)

    def requests(self, tab):
        """The last messages to the agent of a tab, oldest first."""
        return [r["text"] for r in self.read("screens/asked", session=tab)["requests"]]

    def redact(self, text):
        """The text with the secrets removed, by the one filter of the box, the one every screen passes."""
        return self.act("screens", "redact", text=text)["text"]

    # ---- a tab
    def send(self, tab, run=None, input=None):
        """Give `run` as a message (typed, then Enter), or type `input` as it is ({Esc} {C-c} {Enter} ... are keys)."""
        if (run is None) == (input is None):
            raise TabsError("usage", "send takes run or input")
        if input is not None:
            self.act("screens", "keys", tab, timeout=self.send_timeout, text=input)
            return {"ok": True, "tab": tab, "submitted": False}
        row = self._row(tab)
        if row.get("agent") and run.lstrip()[:1] in ("/", "!"):
            raise TabsError("slash_refused", "a message that starts with %s is a command of the agent, not a prompt" % run.lstrip()[0])
        if row.get("agent") and str((row.get("status") or {}).get("state") or "").startswith("blocked"):
            raise TabsError("dialog_open", "it waits for an answer")
        try:
            self.ask("POST", "/sessions/%s/messages" % row["session"], {"content": {"text": run, "images": []}, "when": "now"}, self.send_timeout)
        except TabsError as e:
            if e.code != "outcome_unknown":
                raise
            return {"ok": True, "tab": tab, "submitted": True, "verified": False}
        return {"ok": True, "tab": tab, "submitted": True}

    def open_tab(self, name=None, cwd=None, agent=None, worktree=False, title=None):
        o = self.ask("POST", "/sessions", {
            "agent": None if agent in (None, "", "shell") else str(agent), "view": "terminal",
            "folder": core.place_of(cwd or "~", self.env.get("HOME") or "/"),
            "worktree": {"base": None} if worktree else None, "mode": None, "model": None, "title": str(title or name)[:120] if title or name else None,
            "resume": None, "context": True, "keep": True, "message": None}, self.send_timeout)["session"]
        row = next((r for r in self.list_tabs() if r.get("session") == o["id"]), {})
        return dict(row, ok=True, agent=o["agent"] or "shell")

    def rename_tab(self, tab, title, source="auto"):
        row = self._row(tab)
        self.ask("PATCH", "/sessions/" + row["session"], {"title": str(title), "title_by": "person" if source == "user" else "program"})
        return {"ok": True, "tab": tab, "title": str(title), "old_title": str(row.get("title") or row.get("name") or tab), "source": source}

    def focus_tab(self, tab):
        self.act("screens", "focus", tab)
        return {"ok": True, "tab": tab}

    def close_tab(self, tab):
        self.ask("POST", self._session(tab) + "/actions", {"action": "close"})
        return {"ok": True, "tab": tab}

    def parked(self):
        try:
            return [s for s in core.Core(self.env, client="sysop", timeout=self.read_timeout).sessions() if s["state"] == "parked"]
        except core.CoreError as e:
            raise TabsError(WORDS.get(e.code, e.code), e.message)

    def resume(self, session):
        """A parked session at work again: the row of its tab, or {}."""
        self.ask("POST", "/sessions/%s/actions" % session, {"action": "resume"})
        return next((r for r in self.list_tabs() if r.get("session") == session), {})

    def worktree(self, action, path=None, clean=False, force=False):
        if action == "list":
            return self.read("worktrees")["worktrees"]
        if action == "status":
            return self.read("worktrees/status", worktree=path)
        args = {"clean": True} if action == "merge" and clean else {"force": True} if action == "remove" and force else {}
        return self.act("worktrees", action, path, timeout=self.send_timeout, **args)

    # ---- the Web Studio
    def studio_url(self):
        base = self.env.get(ENV_STUDIO_URL)
        if base:
            return base.rstrip("/")
        port = self.env.get("SWARMBOX_WEB_PORT") or "7681"
        return "http://127.0.0.1:%s" % (port if port.isdigit() else "7681")

    def record_prompt(self, tab, text):
        """Tell the Web Studio that `text` was submitted to the agent of `tab` (POST /api/tabs/<tab>/prompts), so its last-prompt bar
        shows it: the Studio sees no key of it. Best effort: False when the Studio does not answer."""
        url = "%s/api/tabs/%s/prompts" % (self.studio_url(), urllib.parse.quote(str(tab), safe=""))
        data = json.dumps({"text": text, "src": "sysop"}).encode("utf-8")
        req = urllib.request.Request(url, data=data, headers={"Content-Type": "application/json"}, method="POST")
        try:
            # no proxy: an http_proxy of the environment must not carry a loopback call away
            with urllib.request.build_opener(urllib.request.ProxyHandler({})).open(req, timeout=STUDIO_TIMEOUT) as resp:
                return bool(json.loads(resp.read().decode("utf-8", "replace") or "{}").get("recorded"))
        except (OSError, ValueError):
            return False
