"""The parameters of each model and the GPU headroom, kept in the box (PARAMS_FILE next to the models), set in Settings > Local models,
by `swarmbox-models params` or by `swarmbox-models tune`. They are not host keys: they change the next load, with no `swarmbox reset`.

  {"headroom_mb": 2048,
   "models": {"NAME": {"context": 65536, "n_cpu_moe": 4, "ubatch": 1024, "kv": "q8_0", "mtp": "on",
                       "tuned": {"at": "2026-12-02", "gpu_total_mb": 16303, "gen_tps": 104.2, "prefill_tps": 2100, "gpu_mb": 13100,
                                 "configs": 10, "headroom_mb": 2048}}}}

A key that is absent is `auto` (the plan decides, plan.py). The context of a model's parameters wins over models.context. A value that
does not hold is dropped when the file is read, never guessed.

"settings" holds the models.* settings chosen in the box (Settings > Local models, `swarmbox-models use`): {"model", "device",
"context", "idle", "vision"}, each a string as the host key would be. They win over the host keys (config.effective), which stay the defaults
of a new box; the service reads them at each load, so a change applies at once, with no `swarmbox reset`.
"""
import json
import os

PARAMS_FILE = "params.json"
KEYS = ("context", "n_cpu_moe", "ubatch", "kv", "mtp")
UBATCH = (128, 256, 512, 1024, 2048, 4096)
KV = ("f16", "q8_0", "q4_0")


class ParamError(ValueError):
    pass


def check(key, value):
    """The value of `key` from text or a number, or raises ParamError with a sentence; None means auto."""
    if value is None or value == "auto" or value == "":
        return None
    if key == "context":
        v = _int(key, value)
        if not 2048 <= v <= 1048576:
            raise ParamError("context must be auto or 2048 to 1048576 tokens")
        return v
    if key == "n_cpu_moe":
        v = _int(key, value)
        if not 0 <= v <= 512:
            raise ParamError("n_cpu_moe must be auto or 0 to 512 layers")
        return v
    if key == "ubatch":
        v = _int(key, value)
        if v not in UBATCH:
            raise ParamError("ubatch must be auto or one of %s" % ", ".join(map(str, UBATCH)))
        return v
    if key == "kv":
        if value not in KV:
            raise ParamError("kv must be auto, %s" % ", ".join(KV))
        return value
    if key == "mtp":
        if value not in ("on", "off"):
            raise ParamError("mtp must be auto, on or off")
        return value
    raise ParamError("unknown parameter %s (known: %s)" % (key, ", ".join(KEYS)))


def _int(key, value):
    if isinstance(value, bool):
        raise ParamError("%s must be a whole number" % key)
    if isinstance(value, int):
        return value
    if isinstance(value, str) and value.isdigit():
        return int(value)
    raise ParamError("%s must be auto or a whole number (not %r)" % (key, value))


def check_headroom(value):
    v = _int("headroom", value)
    if not 0 <= v <= 65536:
        raise ParamError("the headroom must be 0 to 65536 MB")
    return v


def _path(folder):
    return os.path.join(folder, PARAMS_FILE)


def load(folder):
    """{"headroom_mb": int or None, "models": {name: {...}}} with what holds."""
    try:
        with open(_path(folder)) as f:
            data = json.load(f)
    except (OSError, ValueError):
        data = {}
    if not isinstance(data, dict):
        data = {}
    out = {"headroom_mb": None, "models": {}, "settings": {}}
    settings = data.get("settings") if isinstance(data.get("settings"), dict) else {}
    out["settings"] = {k: v for k, v in settings.items() if k in SETTINGS and isinstance(v, str) and 0 < len(v) <= 64}
    try:
        out["headroom_mb"] = None if data.get("headroom_mb") is None else check_headroom(data["headroom_mb"])
    except ParamError:
        pass
    models = data.get("models") if isinstance(data.get("models"), dict) else {}
    for name, p in models.items():
        if not isinstance(p, dict):
            continue
        clean = {}
        for k in KEYS:
            try:
                v = check(k, p.get(k))
            except ParamError:
                v = None
            if v is not None:
                clean[k] = v
        if isinstance(p.get("tuned"), dict):
            clean["tuned"] = {k: v for k, v in p["tuned"].items() if isinstance(v, (int, float, str)) and not isinstance(v, bool)}
        out["models"][name] = clean
    return out


def _save(folder, data):
    os.makedirs(folder, exist_ok=True)
    tmp = os.path.join(folder, ".%s.%d" % (PARAMS_FILE, os.getpid()))
    with open(tmp, "w") as f:
        json.dump(data, f, indent=1, sort_keys=True)
    os.replace(tmp, _path(folder))


def of(folder, name):
    return load(folder)["models"].get(name, {})


def headroom(folder, default):
    h = load(folder)["headroom_mb"]
    return default if h is None else h


def update(folder, name, changes, tuned=None):
    """Set the parameters `changes` ({key: value or None for auto}) of `name`; `tuned` replaces its tuning record (None keeps it,
    {} drops it). A change by hand drops the record: what was measured is no longer what runs."""
    data = load(folder)
    p = dict(data["models"].get(name, {}))
    for k, v in changes.items():
        v = check(k, v)
        if v is None:
            p.pop(k, None)
        else:
            p[k] = v
    if tuned is not None:
        if tuned:
            p["tuned"] = tuned
        else:
            p.pop("tuned", None)
    elif changes:
        p.pop("tuned", None)
    if p:
        data["models"][name] = p
    else:
        data["models"].pop(name, None)
    _save(folder, data)
    return p


def set_headroom(folder, value):
    data = load(folder)
    data["headroom_mb"] = None if value in (None, "auto", "") else check_headroom(value)
    _save(folder, data)


SETTINGS = ("model", "device", "context", "idle", "vision")


def set_settings(folder, changes):
    """Set the box's models.* settings `changes` ({key: text, or None to fall back to the host key}); checked by the caller."""
    data = load(folder)
    for k, v in changes.items():
        if k not in SETTINGS:
            raise ParamError("unknown setting %s (known: %s)" % (k, ", ".join(SETTINGS)))
        if v is None or v == "":
            data["settings"].pop(k, None)
        else:
            data["settings"][k] = str(v)
    _save(folder, data)
    return data["settings"]


def forget(folder, name):
    data = load(folder)
    if data["models"].pop(name, None) is not None:
        _save(folder, data)
