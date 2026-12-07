"""The times of a schedule or trigger as a person says them, in the box language (G76): "until Dec 14", "até 14 dez.", "next at 09:26 AM".

The brain copied the raw stamps of describe() ("until 2026-12-14 09:21") into its replies; the tool results now carry these strings
beside them, and the system prompt says a reply uses only these. The words match what Now shows for the same schedule (sysop-mission.js
`ends` and `shortDay`, sysop-context.js `fmtClock`): a time when it is today, else a day.
"""
import time

MONTHS = {"en": ("Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"),
          "pt": ("jan.", "fev.", "mar.", "abr.", "mai.", "jun.", "jul.", "ago.", "set.", "out.", "nov.", "dez.")}

WORDS = {"en": {"until": "until %s", "next": "next %s", "at": "%s", "today": "at %s", "tomorrow": "tomorrow", "tomorrow_at": "tomorrow at %s",
                "day_at": "on %s at %s"},
         "pt": {"until": "até %s", "next": "próxima %s", "at": "%s", "today": "às %s", "tomorrow": "amanhã", "tomorrow_at": "amanhã às %s",
                "day_at": "em %s às %s"}}


def _lang(lang):
    return "pt" if str(lang or "").lower().startswith("pt") else "en"


def clock(t, lang):
    lt = time.localtime(t)
    if _lang(lang) == "pt":
        return "%02d:%02d" % (lt.tm_hour, lt.tm_min)
    return "%02d:%02d %s" % (lt.tm_hour % 12 or 12, lt.tm_min, "AM" if lt.tm_hour < 12 else "PM")


def day(t, lang, now):
    """Dec 14 / 14 dez.; "tomorrow" / "amanhã" for the next day."""
    lt, ln = time.localtime(t), time.localtime(now)
    if (lt.tm_year, lt.tm_yday) != (ln.tm_year, ln.tm_yday) and time.localtime(now + 86400)[:3] == lt[:3]:
        return WORDS[_lang(lang)]["tomorrow"]
    m = MONTHS[_lang(lang)][lt.tm_mon - 1]
    return "%s %d" % (m, lt.tm_mday) if _lang(lang) == "en" else "%d %s" % (lt.tm_mday, m)


def _today(t, now):
    return time.localtime(t)[:3] == time.localtime(now)[:3]


def when(t, lang, now):
    """A time in a phrase: at 09:26 AM (today), tomorrow at 09:26 AM, on Dec 14 at 09:26 AM; às 09:26, amanhã às 09:26, em 14 dez. às 09:26."""
    w = WORDS[_lang(lang)]
    if _today(t, now):
        return w["today"] % clock(t, lang)
    d = day(t, lang, now)
    return w["tomorrow_at"] % clock(t, lang) if d == w["tomorrow"] else w["day_at"] % (d, clock(t, lang))


def texts(x, lang, now=None):
    """{until_text, next_text, at_text} of an automation, each only when it applies: until while it has not ended, next while an active
    schedule has one, at for a schedule that runs once."""
    now = time.time() if now is None else now
    w = WORDS[_lang(lang)]
    out = {}
    if x.get("state") != "ended" and x.get("expires"):
        e = x["expires"]
        out["until_text"] = w["until"] % (clock(e, lang) if _today(e, now) else day(e, lang, now))
    if x.get("kind") == "schedule" and x.get("state") == "active" and x.get("next"):
        out["next_text"] = w["next"] % when(x["next"], lang, now)
    if x.get("kind") == "schedule" and x.get("at"):
        out["at_text"] = w["at"] % when(x["at"], lang, now)
    return out


def line(x, lang, now=None):
    """The line a tool result adds under describe(): the strings the reply may use, or "" when there are none."""
    t = texts(x, lang, now)
    if not t:
        return ""
    return "\n  for the user, word for word: " + "; ".join('%s "%s"' % kv for kv in t.items())
