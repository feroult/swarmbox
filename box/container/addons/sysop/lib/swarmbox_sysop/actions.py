"""Mux-agnostic control actions of the sysop: reading a pending action, writing veto/approve decisions, requesting stop, and publishing goals.

Any front-end (terminal keybindings, panel, web gateway, mobile client, CLI) calls these directly without depending on the multiplexer.
"""
import os
import re
import time
from collections import namedtuple

from . import config, ipc, service, sessions

ActionResult = namedtuple("ActionResult", "ok rc message")
STOP_POLL = 0.05        # seconds between two looks of stop() at the stop request (the tests make it shorter)
EXIT_APPROVAL_EXPIRED = 8
CLIENT_ID_RE = re.compile(r"^[A-Za-z0-9._:-]{1,128}$")
ACTOR_RE = re.compile(r"^[A-Za-z0-9._:@-]{1,64}$")


def _current_gid(pth, session=None):
    st = ipc.read_json(pth.status) if service.running(pth) else None
    if not isinstance(st, dict):
        return ""
    if session:
        sid = str(session).strip().lower()
        smap = st.get("sessions") if isinstance(st.get("sessions"), dict) else {}
        entry = smap.get(sid) if isinstance(smap.get(sid), dict) else None
        if entry and entry.get("current"):
            return service.sanitize(entry.get("current"), "")
        if sid != sessions.DEFAULT_SESSION:
            return ""
    return service.sanitize(st.get("current"), "") if st.get("current") else ""


def pending_of(pth, session=None, approval_id=None):
    """(goal id, pending action) of the running goal in `session` (or matching `approval_id`), or (id or "", None)."""
    if approval_id and ":" in str(approval_id):
        cand = service.sanitize(str(approval_id).split(":", 1)[0], "")
        if cand:
            p = ipc.read_json(os.path.join(pth.goal_dir(cand), "pending_action.json"))
            if isinstance(p, dict) and p.get("id"):
                return cand, p
    gid = _current_gid(pth, session=session)
    if not gid:
        return "", None
    p = ipc.read_json(os.path.join(pth.goal_dir(gid), "pending_action.json"))
    return gid, (p if isinstance(p, dict) and p.get("id") else None)


def is_live(p, wall=None):
    try:
        return float(p.get("deadline")) > (time.time() if wall is None else wall)
    except (AttributeError, TypeError, ValueError):
        return False


def veto(pth, by="key", wall=None, approval_id=None, session=None):
    """Refuse what waits (a countdown is vetoed, an approval is denied). Returns ActionResult."""
    gid, p = pending_of(pth, session=session, approval_id=approval_id)
    if approval_id is not None:
        if not p or not is_live(p, wall) or str(p["id"]) != str(approval_id):
            return ActionResult(False, EXIT_APPROVAL_EXPIRED, "approval_expired: that action is no longer waiting")
        # Re-check pending_action.json immediately before writing to narrow any TOCTOU window
        cur = ipc.read_json(os.path.join(pth.goal_dir(gid), "pending_action.json"))
        if not isinstance(cur, dict) or str(cur.get("id")) != str(approval_id) or not is_live(cur, wall):
            return ActionResult(False, EXIT_APPROVAL_EXPIRED, "approval_expired: that action is no longer waiting")
        p = cur
    elif not p or not is_live(p, wall):
        return ActionResult(False, 1, "nothing is waiting for a veto")
    mode = "veto" if p.get("mode") == "veto" else "deny"
    target_id = str(approval_id) if approval_id is not None else str(p["id"])
    try:
        ipc.write_json(os.path.join(pth.goal_dir(gid), "decision.json"), {"id": target_id, "decision": mode, "by": by})
    except OSError as e:
        return ActionResult(False, 1, "could not write the decision: %s" % (e.strerror or e))
    return ActionResult(True, 0, "vetoed: it will not be sent" if mode == "veto" else "refused")


def approve(pth, by="key", wall=None, approval_id=None, session=None):
    """Allow what waits (a countdown is sent now; a high-risk action is approved). Returns ActionResult."""
    gid, p = pending_of(pth, session=session, approval_id=approval_id)
    if approval_id is not None:
        if not p or not is_live(p, wall) or str(p["id"]) != str(approval_id):
            return ActionResult(False, EXIT_APPROVAL_EXPIRED, "approval_expired: that action is no longer waiting")
        cur = ipc.read_json(os.path.join(pth.goal_dir(gid), "pending_action.json"))
        if not isinstance(cur, dict) or str(cur.get("id")) != str(approval_id) or not is_live(cur, wall):
            return ActionResult(False, EXIT_APPROVAL_EXPIRED, "approval_expired: that action is no longer waiting")
        p = cur
    elif not p or not is_live(p, wall):
        return ActionResult(False, 1, "nothing is waiting for you")
    target_id = str(approval_id) if approval_id is not None else str(p["id"])
    try:
        ipc.write_json(os.path.join(pth.goal_dir(gid), "decision.json"), {"id": target_id, "decision": "approve", "by": by, "word": "run"})
    except OSError as e:
        return ActionResult(False, 1, "could not write the decision: %s" % (e.strerror or e))
    return ActionResult(True, 0, "allowed")


def stop(pth, goal_id=None, wait=5.0, session=None, all=False):
    """Request stopping the running goal (the queue keeps its place), a single goal id, or with all=True the running goal and the queue;
    optionally scoped to one session. Returns ActionResult."""
    if not service.running(pth):
        return ActionResult(False, 1, "the sysop is not running: nothing to stop")
    ipc.request_stop(pth, goal_id, session=session, all=all)
    end = time.time() + wait
    while time.time() < end:
        if not os.path.exists(pth.stop_request):
            what = goal_id or ("the running goal and the queue" if all else "the running goal; the queue keeps its place")
            if session and not goal_id:
                what += ", session " + session
            return ActionResult(True, 0, "stop taken (%s)" % what)
        time.sleep(STOP_POLL)
    return ActionResult(False, 1, "stop requested, the service has not taken it yet")


def publish_goal(bus, text, source="cli", topic=None, client_id=None, session=None):
    """Publish a goal on the bus. Returns (goal_id, None) or raises BusError / ConfigError / ValueError."""
    text = text.strip()
    if not text:
        raise ValueError("no text")
    if len(text) > service.MAX_GOAL_TEXT:
        raise ValueError("%d characters, at most %d" % (len(text), service.MAX_GOAL_TEXT))
    body = {"text": text}
    if client_id is not None:
        cid = str(client_id).strip()
        if not CLIENT_ID_RE.fullmatch(cid):
            raise ValueError("invalid client_id")
        body["client_id"] = cid
    if session is not None and str(session).strip():
        body["session"] = sessions.normalize_id(session)
    rep = bus.pub(topic or config.goal_topic(), body, source)
    return service.sanitize(rep.get("id"), ""), rep


def question_of(pth, session=None):
    """(goal id, the question the running goal asks) or (id or "", None) (mcpserver.t_ask: pending_question.json)."""
    gid = _current_gid(pth, session=session)
    if not gid:
        return "", None
    q = ipc.read_json(os.path.join(pth.goal_dir(gid), "pending_question.json"))
    return gid, (q if isinstance(q, dict) and q.get("id") else None)


def answer(pth, text, qid=None, by="cli", wall=None, session=None):
    """Answer the question the running goal asks. Returns ActionResult."""
    text = str(text or "").strip()
    if not text:
        return ActionResult(False, 2, "the answer is empty")
    gid, q = question_of(pth, session=session)
    if not q or not is_live(q, wall) or (qid and str(q["id"]) != qid):
        return ActionResult(False, 1, "no question is waiting for an answer")
    try:
        ipc.write_json(os.path.join(pth.goal_dir(gid), "answer.json"), {"id": str(q["id"]), "answer": text[:1000], "by": by})
    except OSError as e:
        return ActionResult(False, 1, "could not write the answer: %s" % (e.strerror or e))
    return ActionResult(True, 0, "answered")


def automation(pth, aid, action, by="the user"):
    """Pause, resume, cancel or restore (a cancel undone within 10 minutes) an automation (automations.change: a cancel and a restore
    leave one line in Events). Returns ActionResult."""
    from . import automations
    if action not in ("pause", "resume", "cancel", "restore"):
        return ActionResult(False, 2, "the action is pause, resume, cancel or restore")
    try:
        x = automations.change(pth, aid, action, time.time(), who=by)
    except automations.AutomationError as e:
        return ActionResult(False, 1, str(e))
    return ActionResult(True, 0, automations.describe(x))
