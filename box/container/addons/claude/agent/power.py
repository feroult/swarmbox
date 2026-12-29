"""Claude Code's power adapter (docs/power.md, "What was measured"): one event of its hooks (agent/power-hooks.json, which the box passes with --settings)
as what the power of the box keeps of it. Measured with Claude Code 2.1.341:

- PostToolUse of Monitor answers {"taskId", "timeoutMs", "persistent"}; of CronCreate {"id", "recurring", "nextFireAt" (ms, with the
  delay Claude Code adds to a recurring cron), "maxAgeMs"}; of CronDelete {"id"}; of ScheduleWakeup {"scheduledFor" (ms)}.
- Stop gives "background_tasks" ({"id", "type": shell or monitor, "status"}) and "session_crons" ({"id", "schedule", "recurring", and
  "loop": true for a ScheduleWakeup, which Claude Code keeps as a one-shot cron}): every one that is left when a turn ends.
- SessionEnd: the session is over, and its crons and monitors with it (they live in its memory only, even with durable: true).

Only ids, kinds, cron expressions and times come out: no prompt, command or description. Loaded by the agent registry
(swarmbox_agents.hook); standard library only.
"""


def _ms(v):
    return v / 1000.0 if isinstance(v, (int, float)) and not isinstance(v, bool) and v > 0 else None


def _id(v):
    return v[:40] if isinstance(v, str) and v else None


def event(payload):
    """{"session", and what changed: "end"; "monitor" (id, end or None); "cron" (id, {"schedule", "recurring", "next"}); "uncron" (id);
    "wakeup" (time); "monitors" and "crons" (every one left, at the end of a turn)}; None for an event that says nothing of the kind."""
    if not isinstance(payload, dict):
        return None
    out = {"session": payload.get("session_id")}
    ev = payload.get("hook_event_name")
    name = payload.get("tool_name")
    given = payload.get("tool_input") if isinstance(payload.get("tool_input"), dict) else {}
    got = payload.get("tool_response") if isinstance(payload.get("tool_response"), dict) else {}
    if ev == "SessionEnd":
        out["end"] = True
    elif ev == "PostToolUse" and name == "Monitor" and _id(got.get("taskId")):
        tmo = _ms(got.get("timeoutMs"))
        out["monitor"] = (_id(got["taskId"]), None if got.get("persistent") else tmo)
    elif ev == "PostToolUse" and name == "CronCreate" and _id(got.get("id")):
        out["cron"] = (_id(got["id"]), {"schedule": str(given.get("cron") or ""), "recurring": bool(got.get("recurring", given.get("recurring"))),
                                        "next": _ms(got.get("nextFireAt"))})
    elif ev == "PostToolUse" and name == "CronDelete" and _id(given.get("id") or got.get("id")):
        out["uncron"] = _id(given.get("id") or got.get("id"))
    elif ev == "PostToolUse" and name == "ScheduleWakeup" and _ms(got.get("scheduledFor")):
        out["wakeup"] = _ms(got["scheduledFor"])
    elif ev == "Stop":
        tasks = payload.get("background_tasks") if isinstance(payload.get("background_tasks"), list) else []
        out["monitors"] = sorted({_id(t.get("id")) for t in tasks
                                  if isinstance(t, dict) and t.get("type") == "monitor" and t.get("status") == "running" and _id(t.get("id"))})
        crons = payload.get("session_crons") if isinstance(payload.get("session_crons"), list) else []
        out["crons"] = [{"id": _id(c.get("id")), "schedule": str(c.get("schedule") or ""), "recurring": bool(c.get("recurring")),
                         "loop": bool(c.get("loop"))} for c in crons if isinstance(c, dict) and _id(c.get("id"))]
    else:
        return None
    return out
