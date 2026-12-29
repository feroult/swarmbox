"""Settings of the sysop: the ONE place of the defaults and of the checks.

The host passes the non-default values as SWARMBOX_SYSOP_* variables (the same way voice gets SWARMBOX_VOICE_*); missing or empty means the
default. A wrong value raises ConfigError with a line that names the variable: the service does not start with a setting it cannot honour.
The ranges below are the ones `swarmbox config set` enforces (swarmbox-host, validate_value); where load() takes a wider range, it is said
in brackets. APPROVAL_TIMEOUT and MAX_GOALS are not `swarmbox config` keys: only load() checks them.

  SWARMBOX_SYSOP_BRAIN             `auto` (default: the brain an agent of the box declares), an agent's name (its preset) or a command
                                   template, see brain.py: split into words like a shell would, but never run
                                   by a shell. {mcp_config} is required; {model}, {system_prompt_file}, {system_prompt}, {max_turns} and {goal_dir}
                                   are known; leading NAME=value words are environment; {{ and }} are literal braces
  SWARMBOX_SYSOP_TOPIC             the bus topic the sysop listens on for goals (default goal); voice publishes on its own voice.topic: they meet by
                                   the same name. 1 to 63 characters of a-z 0-9 . _ - (a digit or a letter first)
  SWARMBOX_SYSOP_GROUP             the group the sysop subscribes with (default sysop; same characters): sysops of one group share the goals, one gets each
  SWARMBOX_SYSOP_MODEL             model name for the brain (default auto: the MODEL of the brain's agent, sonnet for Claude Code)
  SWARMBOX_SYSOP_AUTONOMY          full-auto (default) | auto | confirm-risky | confirm-all, see policy.py. The default only: the `autonomy` of
                                   <state>/sysop/config.json (what was chosen in the box), when valid, wins at each goal (file_autonomy)

<state>/sysop/config.json (what was chosen in Settings › Sysop) also holds brain, model, countdown, max_steps,
max_seconds, autoname, autocontext and summaries; each valid one wins over its variable (file_settings, with_file): brain, model, countdown
and the two limits from the next goal, autoname, autocontext and summaries as soon as the service sees the file change.
  SWARMBOX_SYSOP_AUTONAME          1 (default): name the tabs from what is asked in them (autoname.py, with `serve --dock`) | 0: leave them
                                   [load() also takes true and false]
  SWARMBOX_SYSOP_AUTOCONTEXT       1 (default): a digest of each repository an agent works in (digest.py) | 0: none, and the digests are
                                   removed [load() also takes true and false]
  SWARMBOX_SYSOP_COUNTDOWN         seconds a low-risk action waits for a veto (default 4; 0 = none), a whole number from 0 to 30
                                   [load(): any number from 0 to 60]
  SWARMBOX_SYSOP_APPROVAL_TIMEOUT  seconds a high-risk action waits for the word `run` before it is refused (default 60; 1 to 3600)
  SWARMBOX_SYSOP_MAX_STEPS         tool calls (not say/done) per goal (default 0: unlimited, Stop ends the goal; else 1 to 500)
  SWARMBOX_SYSOP_MAX_SECONDS       seconds per goal, the brain is stopped after that (default 0: unlimited; else 10 to 3600)
                                   [load(): 5 to 86400]
  SWARMBOX_SYSOP_MAX_GOALS         goals that may wait in the queue (default 5; 1 to 100)
  SWARMBOX_SYSOP_SUMMARIES         auto (default: a summary of each tab only while a phone watches the box) | on (always) | off (never), see summary.py
"""
import re
from collections import namedtuple

DEFAULTS = {
    "topic": "goal",
    "group": "sysop",
    "brain": "auto",
    "model": "auto",
    "autonomy": "full-auto",
    "autoname": "1",
    "autocontext": "1",
    "summaries": "auto",
    "countdown": "4",
    "approval_timeout": "60",
    "max_steps": "0",
    "max_seconds": "0",
    "max_goals": "5",
}
ENV = {k: "SWARMBOX_SYSOP_" + k.upper() for k in DEFAULTS}
AUTONOMY = ("confirm-all", "confirm-risky", "auto", "full-auto")
SUMMARIES = ("auto", "on", "off")
MAX_BRAIN = 2000

Config = namedtuple("Config", sorted(DEFAULTS))


class ConfigError(ValueError):
    pass


def _number(name, raw, lo, hi, integer):
    try:
        v = int(raw) if integer else float(raw)
    except ValueError:
        raise ConfigError("%s: %s expected, got %r" % (name, "a whole number" if integer else "a number", raw))
    if v != v or not lo <= v <= hi:
        raise ConfigError("%s: between %g and %g, got %s" % (name, lo, hi, raw))
    return v


def goal_topic(env=None):
    """The topic goals are published on (what the service listens to): SWARMBOX_SYSOP_TOPIC, default `goal`. Raises ConfigError. For the publishers
    (the web panel, the key g, `swarmbox-sysop goal`), which read one setting and not all of them."""
    import os
    env = os.environ if env is None else env
    raw = env.get(ENV["topic"], "")
    raw = raw if raw.strip() != "" else DEFAULTS["topic"]
    if not re.fullmatch(r"[a-z0-9][a-z0-9._-]{0,62}", raw):
        raise ConfigError("%s: a name of 1 to 63 characters (a-z 0-9 . _ -, a letter or a digit first)" % ENV["topic"])
    return raw


def load(env):
    """Config from a mapping (pass os.environ, or an explicit dict in tests); numbers are converted."""
    raw = {}
    for key, default in DEFAULTS.items():
        v = env.get(ENV[key], "")
        raw[key] = v if v.strip() != "" else default
        if "\0" in raw[key] or (key != "brain" and ("\n" in raw[key] or "\r" in raw[key])):
            raise ConfigError("%s: no line breaks or NUL allowed" % ENV[key])
    v = {}
    for key in ("topic", "group"):
        if not re.fullmatch(r"[a-z0-9][a-z0-9._-]{0,62}", raw[key]):
            raise ConfigError("%s: a name of 1 to 63 characters (a-z 0-9 . _ -, a letter or a digit first)" % ENV[key])
        v[key] = raw[key]
    brain = raw["brain"].strip()
    if len(brain) > MAX_BRAIN:
        raise ConfigError("%s: at most %d characters" % (ENV["brain"], MAX_BRAIN))
    from . import brain as brainmod            # the template is checked where it is understood
    if brain != brainmod.AUTO:                 # auto is resolved for each goal: the agents of the box may change
        try:
            brainmod.parse_template(brain)
        except brainmod.TemplateError as e:
            raise ConfigError("%s: %s" % (ENV["brain"], e))
    v["brain"] = brain
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._:/-]{0,99}", raw["model"]):
        raise ConfigError("%s: a model name (letters, digits and . _ : / -, no blanks or quotes)" % ENV["model"])
    v["model"] = raw["model"]
    if raw["autonomy"] not in AUTONOMY:
        raise ConfigError("%s: one of %s" % (ENV["autonomy"], ", ".join(AUTONOMY)))
    v["autonomy"] = raw["autonomy"]
    an = raw["autoname"].strip().lower()
    if an not in ("0", "1", "true", "false"):
        raise ConfigError("%s: 0 or 1 expected, got %r" % (ENV["autoname"], raw["autoname"]))
    v["autoname"] = an in ("1", "true")
    ac = raw["autocontext"].strip().lower()
    if ac not in ("0", "1", "true", "false"):
        raise ConfigError("%s: 0 or 1 expected, got %r" % (ENV["autocontext"], raw["autocontext"]))
    v["autocontext"] = ac in ("1", "true")
    sm = raw["summaries"].strip().lower()
    if sm not in SUMMARIES:
        raise ConfigError("%s: one of %s, got %r" % (ENV["summaries"], ", ".join(SUMMARIES), raw["summaries"]))
    v["summaries"] = sm
    v["countdown"] = _number(ENV["countdown"], raw["countdown"], 0, 60, False)
    v["approval_timeout"] = _number(ENV["approval_timeout"], raw["approval_timeout"], 1, 3600, False)
    v["max_steps"] = _number(ENV["max_steps"], raw["max_steps"], 0, 500, True)
    v["max_seconds"] = 0 if raw["max_seconds"].strip() == "0" else _number(ENV["max_seconds"], raw["max_seconds"], 5, 86400, True)
    v["max_goals"] = _number(ENV["max_goals"], raw["max_goals"], 1, 100, True)
    return Config(**v)


# The keys of config.json that win over their variables (file_settings): the app's sysop settings
FILE_KEYS = ("autonomy", "brain", "model", "countdown", "autoname", "autocontext", "summaries", "max_steps", "max_seconds")
BRAIN_NAME_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,63}")
MODEL_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9._:/-]{0,99}")


def _whole(v):
    return isinstance(v, int) and not isinstance(v, bool)


def file_settings(path):
    """The settings of <state>/sysop/config.json that win over SWARMBOX_SYSOP_*: ({key: value}, why). Each key of FILE_KEYS is taken when it is
    valid (brain auto or an agent's name, never a command template; countdown a number from 0 to 60; autoname and autocontext booleans) and
    left out otherwise, with why naming the first one left out; no file is ({}, None), a damaged one ({}, why)."""
    import json
    try:
        with open(path, encoding="utf-8") as f:
            raw = f.read(65536)
    except FileNotFoundError:
        return {}, None
    except OSError as e:
        return {}, "%s: cannot be read (%s)" % (path, e.strerror or e)
    try:
        d = json.loads(raw)
    except ValueError:
        return {}, "%s: not valid JSON" % path
    if not isinstance(d, dict):
        return {}, "%s: not a JSON object" % path
    out, why = {}, None
    checks = {
        "autonomy": lambda v: v in AUTONOMY,
        "brain": lambda v: isinstance(v, str) and BRAIN_NAME_RE.fullmatch(v) is not None and v != "custom",
        "model": lambda v: isinstance(v, str) and MODEL_RE.fullmatch(v) is not None,
        "countdown": lambda v: isinstance(v, (int, float)) and not isinstance(v, bool) and v == v and 0 <= v <= 60,
        "autoname": lambda v: isinstance(v, bool),
        "autocontext": lambda v: isinstance(v, bool),
        "summaries": lambda v: v in SUMMARIES,
        "max_steps": lambda v: _whole(v) and 0 <= v <= 500,
        "max_seconds": lambda v: _whole(v) and (v == 0 or 10 <= v <= 3600),
    }
    for key in FILE_KEYS:
        if key not in d or d[key] is None:
            continue
        if checks[key](d[key]):
            out[key] = d[key]
        elif why is None:
            why = "%s: %s is not a valid value, got %r" % (path, key, d[key])
    return out, why


def with_file(cfg, settings):
    """cfg with the valid settings of config.json (file_settings) over it."""
    return cfg._replace(**{k: v for k, v in settings.items() if k in FILE_KEYS})


def file_autonomy(path):
    """The autonomy the user chose on the phone or the Studio: <state>/sysop/config.json (written by the Web Studio's writeSysopConfig), read by the
    service at the start of each goal. (level, None) when the file has a valid one, (None, None) when there is no file, (None, why) when it is damaged
    or its level unknown: the service then keeps SWARMBOX_SYSOP_AUTONOMY and says why once. Other keys of the file are not ours to judge."""
    import json
    try:
        with open(path, encoding="utf-8") as f:
            raw = f.read(65536)
    except FileNotFoundError:
        return None, None
    except OSError as e:
        return None, "%s: cannot be read (%s)" % (path, e.strerror or e)
    try:
        d = json.loads(raw)
    except ValueError:
        return None, "%s: not valid JSON" % path
    if not isinstance(d, dict):
        return None, "%s: not a JSON object" % path
    level = d.get("autonomy")
    if level is None:
        return None, None
    if level not in AUTONOMY:
        return None, "%s: autonomy must be one of %s, got %r" % (path, ", ".join(AUTONOMY), level)
    return level, None
