#!/bin/bash
# The box's MCP servers for grok, as a grok plugin of SwarmBox's own: ${GROK_HOME:-~/.grok}/plugins/swarmbox/{plugin.json,.mcp.json}.
# grok trusts the plugins of that folder by itself but loads one only when it is enabled, so this also adds "swarmbox" to
# `[plugins] enabled` of its config.toml (once: a "swarmbox" in `[plugins] disabled`, the user's choice, is left as it is). The user can turn
# it off like any plugin. The other ways do not hold (measured with 1.0.106): grok syncs managed_config.toml and requirements.toml with
# the account's console at every logged-in start and deletes them for a personal account, and it rewrites config.toml itself (it loads
# and serializes it again), which drops a managed block's comment markers.
# It also sets `[cli] auto_update = false` in config.toml when the key is not there yet (before grok's first run writes its default,
# true): grok's updater would run `npm i -g` into the box's npm prefix, not the addon's (SwarmBox updates it: swarmbox addon install grok
# --force). A value the user set stays.
# The edit of config.toml is the smallest one (a table at the end, a line after a table's header, a word in a one-line array), and it is
# written only when the file, read back, is the old one plus those keys; otherwise the file is left alone and a line says what to add.
# Run by `swarmbox-addon prepare` (serve step 7, after an install, and swarmbox-mcp sync) with SWARMBOX_MCP_FILE, the box's list written by
# swarmbox-mcp (docs/mcp.md; serve writes it before this runs). The plugin is rewritten every time, so a server removed from the box goes
# away; a missing list writes nothing at all. Atomic; exit 1 when the list is not a usable MCP file (the plugin is left as it was) or config.toml could not be changed.
set -u
src=${SWARMBOX_MCP_FILE:-}
home=${GROK_HOME:-$HOME/.grok}
command -v python3 > /dev/null 2>&1 || { echo "grok mcp: python3 not found" >&2; exit 2; }
exec python3 -I - "$src" "$home" <<'PY'
import json, os, re, sys, tempfile, tomllib
src, home = sys.argv[1], sys.argv[2]
NAME = "swarmbox"
plugin = os.path.join(home, "plugins", NAME)
conf = os.path.join(home, "config.toml")


def say(msg):
    sys.stderr.write("grok mcp: %s\n" % msg)


def write(path, text, mode):
    d = os.path.dirname(path)
    os.makedirs(d, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix="." + os.path.basename(path) + ".", dir=d)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text)
        os.chmod(tmp, mode)
        os.replace(tmp, path)
    except OSError:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


if not (src and os.path.isfile(src)):
    sys.exit(0)
try:
    with open(src, encoding="utf-8") as f:
        doc = json.load(f)
    servers = doc.get("mcpServers", {}) if isinstance(doc, dict) else None
    if not isinstance(servers, dict):
        raise ValueError
except (OSError, ValueError):
    say("%s is not a usable MCP file: grok gets no MCP servers of the box" % src)
    sys.exit(1)

# the plugin: the servers of the box with a command (the box's list has nothing else: remote ones go through swarmbox-mcp)
keep = {}
for name, e in servers.items():
    if isinstance(e, dict) and isinstance(e.get("command"), str):
        keep[name] = {k: e[k] for k in ("command", "args", "env") if k in e and isinstance(e[k], (str, list, dict))}
files = {"plugin.json": json.dumps({"name": NAME, "version": "1.0.0",
                                    "description": "The MCP servers of the SwarmBox (written by SwarmBox at every start)"}, indent=2) + "\n",
         ".mcp.json": json.dumps({"mcpServers": keep}, indent=2, ensure_ascii=False) + "\n"}
try:
    for fname, text in files.items():
        path = os.path.join(plugin, fname)
        try:
            with open(path, encoding="utf-8") as f:
                if f.read() == text:
                    continue
        except (OSError, ValueError):
            pass
        write(path, text, 0o600)
except OSError as e:
    say("cannot write %s: %s" % (plugin, e.strerror))
    sys.exit(1)

# config.toml: the plugin enabled, and the updater off unless the user said otherwise
try:
    with open(conf, encoding="utf-8") as f:
        text = f.read()
except FileNotFoundError:
    text = ""
except (OSError, ValueError) as e:
    say("cannot read %s: %s" % (conf, getattr(e, "strerror", None) or e))
    sys.exit(1)
try:
    old = tomllib.loads(text)
except tomllib.TOMLDecodeError:
    say("%s is not valid TOML: add %s to [plugins] enabled yourself for the box's MCP servers" % (conf, NAME))
    sys.exit(1)

want = json.loads(json.dumps(old))   # what the file must read as afterwards
edits = []   # (table, key, value as TOML, word to add to a one-line array or None)
plugins = old.get("plugins") if isinstance(old.get("plugins"), dict) else None
if "plugins" in old and plugins is None:
    plugins = {}
enabled = (plugins or {}).get("enabled")
disabled = (plugins or {}).get("disabled")
if not (isinstance(disabled, list) and NAME in disabled) and not (isinstance(enabled, list) and NAME in enabled):
    want.setdefault("plugins", {})
    if enabled is None:
        want["plugins"]["enabled"] = [NAME]
        edits.append(("plugins", "enabled", '["%s"]' % NAME, None))
    else:
        want["plugins"]["enabled"] = [NAME] + list(enabled)
        edits.append(("plugins", "enabled", None, NAME))
cli = old.get("cli") if isinstance(old.get("cli"), dict) else {}
if "auto_update" not in cli:
    want.setdefault("cli", {})["auto_update"] = False
    edits.append(("cli", "auto_update", "false", None))
if not edits:
    sys.exit(0)

lines = text.splitlines()
header = lambda t: re.compile(r"^\s*\[\s*%s\s*\]\s*(#.*)?$" % re.escape(t))
for table, key, value, word in edits:
    heads = [i for i, l in enumerate(lines) if header(table).match(l)]
    if word is not None:
        # a one-line array in the table's section: the word goes first
        end = next((i for i in range(heads[0] + 1, len(lines)) if re.match(r"^\s*\[", lines[i])), len(lines)) if len(heads) == 1 else 0
        hits = [i for i in range(heads[0] + 1, end) if re.match(r"^\s*%s\s*=\s*\[.*\]\s*(#.*)?$" % key, lines[i])] if heads else []
        if len(hits) == 1:
            lines[hits[0]] = re.sub(r"\[", '["%s", ' % word, lines[hits[0]], count=1).replace(", ]", "]")
    elif table not in old:
        while lines and not lines[-1].strip():
            lines.pop()
        lines += ([""] if lines else []) + ["[%s]" % table, "%s = %s" % (key, value)]
    elif len(heads) == 1:
        lines.insert(heads[0] + 1, "%s = %s" % (key, value))
new = "\n".join(lines) + "\n"
try:
    ok = tomllib.loads(new) == want
except tomllib.TOMLDecodeError:
    ok = False
if not ok:
    say("could not change %s safely: add %s to [plugins] enabled (and auto_update = false under [cli]) for the box's MCP servers"
        % (conf, NAME))
    sys.exit(1)
try:
    mode = os.stat(conf).st_mode & 0o7777
except OSError:
    mode = 0o644
try:
    write(conf, new, mode)
except OSError as e:
    say("cannot write %s: %s" % (conf, e.strerror))
    sys.exit(1)
PY
