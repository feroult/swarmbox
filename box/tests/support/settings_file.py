"""The settings of a test's box, as its core would have written them (container/core/settings.mjs), for the programs that only read them."""
import json
import os


def choose(env, values):
    """Adds VALUES ({id: value}) to what was chosen in the box of ENV (its HOME, or its XDG_CONFIG_HOME)."""
    f = os.path.join(env.get("XDG_CONFIG_HOME") or os.path.join(env["HOME"], ".config"), "swarmbox", "settings.json")
    os.makedirs(os.path.dirname(f), exist_ok=True)
    doc = {"values": {}, "env": {}}
    if os.path.exists(f):
        with open(f, encoding="utf-8") as h:
            doc = json.load(h)
    doc["values"].update(values)
    with open(f + ".new", "w", encoding="utf-8") as h:
        json.dump(doc, h)
    os.replace(f + ".new", f)
