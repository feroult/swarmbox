"""The box's language for agents, from the box's settings (docs/core.md): `language.agents` (auto, en-US, pt-BR), `language.people` (the
interface's own choice) and `language.seen` (what the browser that opened the Studio last speaks). `auto` for the agents means the same as
the interface: the locale chosen there, else the one seen.

The sysop reads it at the start of each goal, so a schedule or a trigger that runs with no browser open speaks the same language as
the Studio's buttons. It is a default, not a rule: once the user writes to the sysop in another language, the sysop answers in theirs.
A missing or damaged file says nothing (None): the brain then keeps the conversation's language.
"""
import json
import os

LOCALES = {"en-US": "English", "pt-BR": "Brazilian Portuguese"}


def path(env=None):
    e = os.environ if env is None else env
    xdg = e.get("XDG_CONFIG_HOME", "")
    base = xdg if xdg.startswith("/") else os.path.join(e.get("HOME") or os.path.expanduser("~"), ".config")
    return os.path.join(base.rstrip("/") or "/", "swarmbox", "settings.json")


def resolve(env=None):
    """The agents' choice, else the interface's, else the language seen, else None."""
    try:
        with open(path(env), encoding="utf-8") as f:
            values = json.load(f)["values"]
        chosen = [values.get("language." + k) for k in ("agents", "people", "seen")]
    except (OSError, ValueError, KeyError, TypeError, AttributeError):
        return None
    return next((v for v in chosen if v in LOCALES), None)


def block(env=None):
    """The note for the brain at the start of a goal, or "" when the box has no language."""
    loc = resolve(env)
    if not loc:
        return ""
    return ("[language of this box: %s (%s). It is your default language: write say, done, notify, ask, answer, the prompts of your "
            "schedules and triggers, and the messages you type to agents in it, unless you pass the user's own words verbatim. When the user "
            "writes to you in another language, the user's language wins over this line: write in it from that message on, until they "
            "write in yet another (a message too short to tell, such as ok, a name or a command, changes nothing). A goal the user did not "
            "type (a UI button, whose instruction is in English, a schedule or a trigger) is not a switch: it keeps the language of the "
            "user's latest message in this conversation, else this one. Never name a language inside a schedule or trigger prompt, not "
            "even the one you write in: each run finds its own (the user's latest message, else this line, which comes with every run). "
            "The language of commit messages, code, and docs is each repository's own convention: never ask an agent to change it.]" % (LOCALES[loc], loc))
