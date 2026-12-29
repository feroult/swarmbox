"""swarmbox_settings: the settings of the box as its core keeps them (docs/core.md, "Settings"), for the programs that only read them. The
twin of settings-file.mjs. Changing one is asked of the core, which alone writes the file."""
import json
import os


def path(env=None):
    env = os.environ if env is None else env
    xdg = env.get("XDG_CONFIG_HOME") or ""
    base = xdg if xdg.startswith("/") else os.path.join(env.get("HOME") or os.path.expanduser("~"), ".config")
    return os.path.join(base, "swarmbox", "settings.json")


def setting(name, otherwise=None, env=None):
    """What was chosen in the box for the setting NAME, or OTHERWISE (nothing chosen, or a file that cannot be read)."""
    try:
        with open(path(env), encoding="utf-8") as f:
            values = json.load(f)["values"]
        value = values.get(name)
    except (OSError, ValueError, KeyError, TypeError, AttributeError):
        return otherwise
    return otherwise if value is None else value
