#!/bin/bash
# The box's MCP servers for copilot, as a copilot plugin of SwarmBox's own: ~/.copilot/swarmbox-plugin/{plugin.json,.mcp.json}, the folder
# the copilot function passes with --plugin-dir (agent.conf MCP_ARGS). copilot lists them as "Plugin servers" of the plugin swarmbox, and
# `/mcp disable NAME` turns one off. A plugin rather than the user's own ~/.copilot/mcp-config.json (`copilot mcp add` writes there) or
# --additional-mcp-config, which stops copilot when its file is missing (measured with 1.0.124); a missing --plugin-dir is a warning.
# Run by `swarmbox-addon prepare` (serve step 7, after an install, and swarmbox-mcp sync) with SWARMBOX_MCP_FILE, the box's list written by
# swarmbox-mcp (docs/mcp.md; serve writes it before this runs). The plugin is rewritten every time, so a server removed from the box goes
# away; a missing list writes nothing at all. Atomic, mode 0600; exit 1 when the list is not a usable MCP file (the plugin is left as it was).
set -u
src=${SWARMBOX_MCP_FILE:-}
command -v python3 > /dev/null 2>&1 || { echo "copilot mcp: python3 not found" >&2; exit 2; }
exec python3 -I - "$src" "$HOME/.copilot/swarmbox-plugin" <<'PY'
import json, os, sys, tempfile
src, plugin = sys.argv[1], sys.argv[2]


def say(msg):
    sys.stderr.write("copilot mcp: %s\n" % msg)


def write(path, text):
    d = os.path.dirname(path)
    os.makedirs(d, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix="." + os.path.basename(path) + ".", dir=d)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text)
        os.chmod(tmp, 0o600)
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
    say("%s is not a usable MCP file: copilot gets no MCP servers of the box" % src)
    sys.exit(1)

# the servers of the box with a command (the box's list has nothing else: remote ones go through swarmbox-mcp)
keep = {}
for name, e in servers.items():
    if isinstance(e, dict) and isinstance(e.get("command"), str):
        keep[name] = {k: e[k] for k in ("command", "args", "env") if k in e and isinstance(e[k], (str, list, dict))}
files = {"plugin.json": json.dumps({"name": "swarmbox", "version": "1.0.0",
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
        write(path, text)
except OSError as e:
    say("cannot write %s: %s" % (plugin, e.strerror))
    sys.exit(1)
PY
