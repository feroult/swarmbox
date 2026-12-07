"""The settings of the addon, from the environment of the box: the host keys models.* arrive as SWARMBOX_MODELS_* only when they differ
from the default (docs/design.md, section 9). A wrong value is refused with a sentence (ConfigError), never guessed.

  SWARMBOX_MODELS_MODEL     auto, or a name of the catalogue
  SWARMBOX_MODELS_DEVICE    auto (the GPU when the box has one and its engine is installed, else the CPU), gpu or cpu
  SWARMBOX_MODELS_CONTEXT   auto (the model's default) or a context window in tokens, 2048 to 131072
  SWARMBOX_MODELS_IDLE      seconds with no request before the model is unloaded, 0 (never) to 86400; default 600
  SWARMBOX_MODELS_VISION    on (images go to a model that can read them: its engine loads the vision projector) or off; default on
"""
import os
from collections import namedtuple

from . import catalogue, params

PORT = int(os.environ.get("SWARMBOX_TEST_MODELS_PORT") or 17690)   # the variable is for tests only
Config = namedtuple("Config", "model device context idle vision")


class ConfigError(ValueError):
    pass


ENV = {"model": "SWARMBOX_MODELS_MODEL", "device": "SWARMBOX_MODELS_DEVICE", "context": "SWARMBOX_MODELS_CONTEXT",
       "idle": "SWARMBOX_MODELS_IDLE", "vision": "SWARMBOX_MODELS_VISION"}


def _env(cfg):
    """`cfg` as the environment load() reads."""
    return {ENV[k]: str(getattr(cfg, k)) for k in ENV}


def effective(cfg, folder):
    """The settings in force: the host's `cfg` with the ones chosen in the box (params.py "settings") on top. A box value that does not
    hold (a model deleted since) is skipped, so the host's stays."""
    host = _env(cfg)
    out = cfg
    for key, value in params.load(folder)["settings"].items():
        try:
            one = load(dict(host, **{ENV[key]: value}))
        except ConfigError:
            continue
        out = out._replace(**{key: getattr(one, key)})
    return out


def check(changes, cfg):
    """Raises ConfigError when a box setting of `changes` ({key: text or None}) would not hold."""
    env = _env(cfg)
    for k, v in changes.items():
        if k not in ENV:
            raise ConfigError("unknown setting models.%s" % k)
        if v not in (None, ""):
            env[ENV[k]] = v
    load(env)


def load(env=None):
    e = os.environ if env is None else env
    model = e.get("SWARMBOX_MODELS_MODEL") or "auto"
    if model != "auto" and model not in catalogue.MODELS:
        raise ConfigError("models.model must be auto or one of: %s (not %r)" % (", ".join(sorted(catalogue.MODELS)), model))
    device = e.get("SWARMBOX_MODELS_DEVICE") or "auto"
    if device not in ("auto", "gpu", "cpu"):
        raise ConfigError("models.device must be auto, gpu or cpu (not %r)" % device)
    context = e.get("SWARMBOX_MODELS_CONTEXT") or "auto"
    if context != "auto":
        if not context.isdigit() or not 2048 <= int(context) <= 131072:
            raise ConfigError("models.context must be auto or a whole number of tokens from 2048 to 131072 (not %r)" % context)
        context = int(context)
    idle = e.get("SWARMBOX_MODELS_IDLE") or "600"
    if not idle.isdigit() or int(idle) > 86400:
        raise ConfigError("models.idle must be a whole number of seconds from 0 (never) to 86400 (not %r)" % idle)
    vision = e.get("SWARMBOX_MODELS_VISION") or "on"
    if vision not in ("on", "off"):
        raise ConfigError("models.vision must be on or off (not %r)" % vision)
    return Config(model, device, context, int(idle), vision)
