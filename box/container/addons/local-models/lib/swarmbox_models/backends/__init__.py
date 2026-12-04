"""Registry of inference engine backends (llama.cpp by default; Basalt for NVIDIA Blackwell .basalt packs)."""
import os

from .basalt import BasaltBackend
from .base import EngineBackend
from .llamacpp import LlamaCppBackend

LLAMACPP = LlamaCppBackend()
BASALT = BasaltBackend()
BACKENDS = {LLAMACPP.name: LLAMACPP, BASALT.name: BASALT}
DEFAULT = LLAMACPP.name


class UnknownBackend(ValueError):
    """A backend name or a model format no engine here handles (a sentence, not a KeyError)."""


def get(name=None):
    """Return the backend registered under `name` (default: llamacpp)."""
    key = name or DEFAULT
    if key not in BACKENDS:
        raise UnknownBackend("unknown engine backend: %s (known: %s)" % (key, ", ".join(BACKENDS)))
    return BACKENDS[key]


def for_model(model_or_path=None):
    """Pick the backend for a catalogue entry dict or a file path/name (nothing given: llamacpp). Raises UnknownBackend for an entry
    that names a backend that is not one, or a file of a format no backend reads (it would fail later, on the wrong engine)."""
    if isinstance(model_or_path, dict):
        if model_or_path.get("backend"):
            return get(model_or_path["backend"])
        target = model_or_path.get("file") or ""
    else:
        target = str(model_or_path or "")
    if not target:
        return BACKENDS[DEFAULT]
    for b in BACKENDS.values():
        if b.handles_file(target):
            return b
    raise UnknownBackend("no engine reads %s (formats: %s)" % (
        os.path.basename(target), ", ".join(f for b in BACKENDS.values() for f in b.formats)))


def all_backends():
    return list(BACKENDS.values())


__all__ = ["EngineBackend", "LlamaCppBackend", "UnknownBackend", "BACKENDS", "DEFAULT", "get", "for_model", "all_backends"]
