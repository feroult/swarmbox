"""Canonical internal event bus helpers (`box.events`) and `tab.events` compatibility.

Published directly over a persistent `busclient.Bus` client (Unix domain socket, zero subprocesses per event) so
`AutoNamer`, `Summarizer`, `AutoContext`, and `TriggerWatch` run headless without Web Studio (`session-hub.mjs`).

The 6 canonical agent turn events (docs/sysop-framework-and-event-design.md §4):
  - agent.turn.started
  - agent.activity       (throttled <= 1/s; ephemeral, never journalled)
  - agent.dialog.opened
  - agent.dialog.resolved
  - agent.stalled
  - agent.turn.ended
"""
import threading
import time

from . import busclient

TOPIC = "box.events"
TAB_TOPIC = "tab.events"

TURN_STARTED = "agent.turn.started"
ACTIVITY = "agent.activity"
DIALOG_OPENED = "agent.dialog.opened"
DIALOG_RESOLVED = "agent.dialog.resolved"
STALLED = "agent.stalled"
TURN_ENDED = "agent.turn.ended"
TAB_GONE = "tab.gone"

CANONICAL_EVENTS = (
    TURN_STARTED,
    ACTIVITY,
    DIALOG_OPENED,
    DIALOG_RESOLVED,
    STALLED,
    TURN_ENDED,
)
TAB_EVENTS = ("start", "turn", "status", "blocked", "cwd")
ACTIVITY_KINDS = ("edit", "shell", "test", "search", "think", "other")
OUTCOMES = ("done", "error", "interrupted")
DIALOG_KINDS = ("permission", "question", "auth", "other")
DIALOG_RISKS = ("low", "medium", "high")
OPTION_STYLES = ("primary", "secondary", "danger")


def normalize_dialog(raw):
    """Normalize a DialogDescriptor dict for `box.events` and `sentinel.json` projection.

    Accepts `option_id` (from observer_adapter) or `id` (from /m/v1 v1.6 contract) and emits
    the contract shape `{id, label, style}` on each option.
    """
    if not isinstance(raw, dict) or not raw.get("dialog_id"):
        return None
    kind = str(raw.get("kind") or "permission").strip().lower()
    if kind not in DIALOG_KINDS:
        kind = "other"
    risk = str(raw.get("risk") or "medium").strip().lower()
    if risk not in DIALOG_RISKS:
        risk = "medium"
    opts = []
    for o in raw.get("options") or ():
        if not isinstance(o, dict):
            continue
        oid = str(o.get("id") or o.get("option_id") or "").strip()
        label = str(o.get("label") or "").strip()
        if not oid or not label:
            continue
        style = str(o.get("style") or "secondary").strip().lower()
        if style not in OPTION_STYLES:
            style = "secondary"
        opts.append({"id": oid[:64], "label": label[:120], "style": style})
    fallback = raw.get("fallback")
    if fallback not in (None, "raw_lens"):
        fallback = "raw_lens" if not opts else None
    if not opts and fallback is None:
        fallback = "raw_lens"
    detail_raw = str(raw.get("detail") or "").strip()
    return {
        "dialog_id": str(raw["dialog_id"])[:128],
        "kind": kind,
        "title": str(raw.get("title") or "Action required").strip()[:160] or "Action required",
        "detail": detail_raw[:400] if detail_raw else None,
        "risk": risk,
        "options": opts,
        "fallback": fallback,
    }


def turn_started(tab, turn_id, prompt_preview="", cwd="", branch="", agent="shell", ts=None):
    return {
        "event": TURN_STARTED,
        "tab": str(tab),
        "turn_id": str(turn_id),
        "prompt_preview": str(prompt_preview or "")[:240],
        "cwd": str(cwd or ""),
        "branch": str(branch or ""),
        "agent": str(agent or "shell"),
        "ts": float(time.time() if ts is None else ts),
    }


def activity(tab, kind, label, progress=None, ts=None):
    k = str(kind or "think").strip().lower()
    if k not in ACTIVITY_KINDS:
        k = "other"
    rec = {
        "event": ACTIVITY,
        "tab": str(tab),
        "kind": k,
        "label": (str(label or "").strip()[:160] or "Working"),
        "ts": float(time.time() if ts is None else ts),
    }
    if isinstance(progress, (int, float)) and not isinstance(progress, bool):
        p = float(progress)
        if isinstance(progress, float) and 0.0 < p <= 1.0:
            p = p * 100.0
        rec["progress"] = max(0, min(100, int(round(p))))
    return rec


def dialog_opened(tab, dialog, ts=None):
    norm = normalize_dialog(dialog)
    if norm is None:
        raise ValueError("dialog must be a valid DialogDescriptor with dialog_id")
    return {
        "event": DIALOG_OPENED,
        "tab": str(tab),
        "dialog": norm,
        "ts": float(time.time() if ts is None else ts),
    }


def dialog_resolved(tab, dialog_id, option_id=None, by=None, ts=None):
    oid = str(option_id).strip() if option_id else None
    actor = str(by).strip() if by else None
    return {
        "event": DIALOG_RESOLVED,
        "tab": str(tab),
        "dialog_id": str(dialog_id),
        "option_id": oid or None,
        "by": actor or None,
        "ts": float(time.time() if ts is None else ts),
    }


def stalled(tab, silent_for_s, last_activity=None, probe_signals=None, ts=None):
    la = str(last_activity).strip()[:200] if last_activity else None
    return {
        "event": STALLED,
        "tab": str(tab),
        "silent_for_s": int(max(1, round(float(silent_for_s)))),
        "last_activity": la or None,
        "probe_signals": dict(probe_signals or {}),
        "ts": float(time.time() if ts is None else ts),
    }


def turn_ended(tab, turn_id, outcome="done", duration_s=0.0, files_changed=None, exit_preview="", agent="shell", cwd="", ts=None):
    out = str(outcome or "done").strip().lower()
    if out not in OUTCOMES:
        out = "done"
    return {
        "event": TURN_ENDED,
        "tab": str(tab),
        "turn_id": str(turn_id),
        "outcome": out,
        "duration_s": round(max(0.0, float(duration_s)), 2),
        "files_changed": [str(f) for f in (files_changed or ())][:50],
        "exit_preview": str(exit_preview or "")[:300],
        "agent": str(agent or "shell"),
        "cwd": str(cwd or ""),
        "ts": float(time.time() if ts is None else ts),
    }


def tab_gone(tab, ts=None):
    return {
        "event": TAB_GONE,
        "tab": str(tab),
        "ts": float(time.time() if ts is None else ts),
    }


def tab_event(event, tab, cwd="", agent="shell", state="idle", title="", title_source="", labels=None):
    """Build a `tab.events` payload compatible with AutoNamer, Summarizer, and AutoContext."""
    rec = {
        "event": str(event),
        "tab": str(tab),
        "cwd": str(cwd or ""),
        "agent": str(agent or "shell"),
        "state": str(state or "idle"),
        "title": str(title or ""),
        "title_source": str(title_source or ""),
    }
    if isinstance(labels, dict) and labels:
        rec["labels"] = dict(labels)
    return rec


class BusPublisher:
    """Thread-safe publisher over a persistent `busclient.Bus` client (zero subprocesses per event)."""

    def __init__(self, bus=None, source="sentinel", log=None):
        self.bus = bus or busclient.Bus()
        self.source = source
        self.log = log or (lambda _m: None)
        self._lock = threading.Lock()
        self._last_err_at = 0.0

    def publish(self, topic, body, source=None):
        src = source or self.source
        with self._lock:
            try:
                if hasattr(self.bus, "request"):
                    return self.bus.request(
                        {"op": "pub", "topic": topic, "source": src, "body": body, "allow_none": True}
                    )
                return self.bus.pub(topic, body, source=src)
            except busclient.BusError as e:
                if e.code == "no_subscriber":
                    return {"ok": True, "delivered": 0}
                now = time.monotonic()
                if now - self._last_err_at >= 30.0:
                    self._last_err_at = now
                    self.log("box_events: publish to %s failed: %s" % (topic, e))
                return None
            except Exception as e:
                now = time.monotonic()
                if now - self._last_err_at >= 30.0:
                    self._last_err_at = now
                    self.log("box_events: unexpected publish error on %s: %r" % (topic, e))
                return None

    def emit_box(self, payload, source=None):
        return self.publish(TOPIC, payload, source=source)

    def emit_tab(self, payload, source=None):
        return self.publish(TAB_TOPIC, payload, source=source)
