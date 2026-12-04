"""Registry of inference engine backends (llama.cpp by default; extensible for engines such as Basalt)."""
from .base import EngineBackend
from .llamacpp import LlamaCppBackend

LLAMACPP = LlamaCppBackend()
BACKENDS = {LLAMACPP.name: LLAMACPP}
DEFAULT = LLAMACPP.name


def get(name=None):
    """Return the backend registered under `name` (default: llamacpp)."""
    key = name or DEFAULT
    if key not in BACKENDS:
        raise KeyError("unknown engine backend: %s" % key)
    return BACKENDS[key]


def for_model(model_or_path=None):
    """Pick the backend for a catalogue entry dict or a file path/name (default: llamacpp)."""
    if isinstance(model_or_path, dict):
        if model_or_path.get("backend") in BACKENDS:
            return BACKENDS[model_or_path["backend"]]
        target = model_or_path.get("file") or ""
    else:
        target = str(model_or_path or "")
    for b in BACKENDS.values():
        if target and b.handles_file(target):
            return b
    return BACKENDS[DEFAULT]


def all_backends():
    return list(BACKENDS.values())


__all__ = ["EngineBackend", "LlamaCppBackend", "BACKENDS", "DEFAULT", "get", "for_model", "all_backends"]
