"""How the bots service asks something of the sysop (docs/bots.md): <SB_RUN_DIR>/sysop/control.sock, one JSON line in, one JSON line out, one
request per connection. What the sysop is doing is read from its files; what changes something comes by here.

  {"op": "goal", "text": ..., "source": "web", "session": "default", "client_id": "req_..."}   ->  {"ok": true, "goal": "<id>"}
  a refusal                                                                                 ->  {"ok": false, "code": "...", "message": "..."}

`again`: it may have been asked before (the one who asks fell meanwhile); the goal that has its client_id already is the answer.
"""
import errno
import json
import os
import socket
import threading
import time

from . import actions, connect, digest, ipc, notes, sessions, summary

MAX_LINE = 1 << 20
CODES = {8: "already_answered"}


class Refused(Exception):
    def __init__(self, code, message):
        super().__init__(message)
        self.code = code


def socket_path(paths):
    return os.path.join(paths.run, ipc.CONTROL)


def _done(res, code="refused"):
    if not res.ok:
        raise Refused(CODES.get(res.rc, code), res.message)
    return {}


class Control:
    def __init__(self, service, summarizer=lambda: None, context=lambda: None, log=None):
        self.svc, self.paths, self.summarizer, self.context = service, service.paths, summarizer, context
        self.log = log or service.log
        self.sock = None

    def start(self):
        path = socket_path(self.paths)
        ipc.remove(path)
        s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM | socket.SOCK_CLOEXEC)
        old = os.umask(0o177)
        try:
            s.bind(path)
        finally:
            os.umask(old)
        s.listen(16)
        self.sock = s
        threading.Thread(target=self._accept, name="sysop-control", daemon=True).start()

    def stop(self):
        s, self.sock = self.sock, None
        if s is not None:
            ipc.remove(socket_path(self.paths))
            try:
                s.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass
            s.close()

    def _accept(self):
        while True:
            s = self.sock
            if s is None:
                return
            try:
                conn, _ = s.accept()
            except OSError:
                if self.sock is None:
                    return
                time.sleep(0.05)
                continue
            threading.Thread(target=self._one, args=(conn,), name="sysop-control-one", daemon=True).start()

    def _one(self, conn):
        with conn:
            conn.settimeout(10)
            try:
                with conn.makefile("rb") as f:
                    line = f.readline(MAX_LINE)
                conn.settimeout(None)
                conn.sendall(json.dumps(self.answer(line)).encode() + b"\n")
            except OSError:
                pass

    def answer(self, line):
        try:
            req = json.loads(line)
            fn = getattr(self, "do_" + str(req.get("op")), None) if isinstance(req, dict) else None
            if fn is None:
                raise Refused("bad_request", "no such request")
            return dict({"ok": True}, **(fn(req) or {}))
        except Refused as e:
            return {"ok": False, "code": e.code, "message": str(e)}
        except (sessions.SessionError, notes.NoteError, ValueError) as e:
            return {"ok": False, "code": "bad_request", "message": str(e) or "it is not taken"}
        except Exception as e:
            self.log("control: %r" % e)
            if getattr(e, "errno", None) in (errno.ENOSPC, errno.EDQUOT):
                return {"ok": False, "code": "disk_full", "message": "the disk of the box is full: free some space and try again"}
            return {"ok": False, "code": "internal", "message": "the sysop could not do it (serve.log says why)"}

    # ---- what can be asked

    def do_goal(self, r):
        cid = r.get("client_id")
        was = self.svc.goal_of(cid) if cid and r.get("again") is True else None
        if was:
            return {"goal": was}
        goal = self.svc.accept(r.get("text"), r.get("source"), client_id=cid, session=r.get("session"))
        if goal.state == "failed":
            raise Refused(goal.error_code or "bad_request", goal.error)
        return {"goal": goal.id}

    def do_decide(self, r):
        fn = actions.approve if r.get("allow") is True else actions.veto
        return _done(fn(self.paths, by=str(r.get("by") or "web"), approval_id=r.get("id"), session=r.get("session")))

    def do_answer(self, r):
        return _done(actions.answer(self.paths, r.get("text"), qid=r.get("id"), by=str(r.get("by") or "web"), session=r.get("session")), "already_answered")

    def do_stop(self, r):
        return _done(actions.stop(self.paths, goal_id=r.get("goal"), session=r.get("session"), all=r.get("all") is True))

    def do_session_new(self, r):
        return {"session": sessions.create(self.paths, r.get("name"), scope=r.get("scope") or "all", autonomy=r.get("autonomy"))["id"]}

    def do_session_set(self, r):
        kw = {k: r[k] for k in ("name", "scope", "autonomy") if k in r}
        if "scope" in kw:
            kw["scope"] = kw["scope"] or "all"
        sessions.update(self.paths, r.get("session"), **kw)

    def do_session_archive(self, r):
        sessions.archive(self.paths, r.get("session"), archived=r.get("archived") is not False)

    def do_session_clear(self, r):
        sessions.clear_conversation(self.paths, r.get("session") or sessions.DEFAULT_SESSION)

    def do_automation(self, r):
        return _done(actions.automation(self.paths, r.get("id"), r.get("action")))

    def do_note_remove(self, r):
        notes.delete(self.paths, r.get("name"))

    def do_connect(self, r):
        what = r.get("action")
        if what == "start":
            connect.start(self.paths, env=self.paths.env)
        elif what == "code":
            if not connect.give_code(self.paths, r.get("code")):
                raise Refused("not_waiting", "no login waits for a code")
        elif what == "cancel":
            connect.cancel(self.paths)
        elif what == "forget":
            connect.forget(self.paths.env)
        else:
            raise Refused("bad_request", "start, code, cancel or forget")
        self.svc.status()

    def _contexts(self):
        ac = self.context()
        if ac is None:
            raise Refused("off", "sysop.autocontext is off")
        return ac

    def do_context_ask(self, r):
        return self._contexts().ask(r.get("dir"), r.get("agent"), r.get("tab"))

    def do_context_now(self, r):
        return self._contexts().now(r.get("commit"))

    def do_context_began(self, r):
        self._contexts().began(r.get("dir"), r.get("agent"), r.get("tab"), str(r.get("commit") or ""), r.get("given") is True, r.get("outcome"))

    def do_context_check(self, r):
        repo = digest.repo_of(str(r.get("dir")))
        if repo is None:
            return {"need": None, "wait": False, "changes": None, "at": None}
        a = digest.assess(repo, digest.Store(digest.digests_dir(self.paths)))
        return {"need": a["need"], "wait": a["need"] in ("new", "behind"), "at": a["at"],
                "changes": len(a["changes"]) if a["changes"] is not None else None}

    def do_context_write(self, r):
        if not self.svc.cfg.autocontext:
            raise Refused("off", "sysop.autocontext is off")
        repo = digest.repo_of(str(r.get("dir")))
        if repo is None:
            raise Refused("not_found", "not a repository with a commit")
        tab = str(r.get("tab") or "")
        ac = digest.AutoContext(None, self.paths)
        threading.Thread(target=ac.run_one, args=(repo["top"],), kwargs={"tab": tab if digest.TAB_RE.match(tab) else "", "reason": "manual"},
                         name="sysop-context-write", daemon=True).start()

    def do_summarize(self, r):
        s = self.summarizer()
        if s is None:
            raise Refused("off", "sysop.summaries is off")
        if not summary.TAB_RE.match(str(r.get("tab") or "")):
            raise Refused("bad_request", "a tab address such as t3")
        s.ask(r["tab"])
