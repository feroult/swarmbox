#!/bin/bash
# The box's MCP servers for Codex: a block of its own in ${CODEX_HOME:-~/.codex}/config.toml, between the lines
# "# BEGIN swarmbox mcp" and "# END swarmbox mcp", one [mcp_servers."<name>"] table per server (command, args, env). Codex reads
# MCP servers only from its config.toml, so the block is written there; the rest of the file is the user's and stays as it is.
# Run by `swarmbox-addon prepare` (serve step 7, after an install, and swarmbox-mcp sync) with SWARMBOX_MCP_FILE, the box's list
# written by swarmbox-mcp (docs/mcp.md). Rewritten every time: the block moves to the end of the file (TOML: a key after a table belongs to
# it, so nothing of the user's may follow the block), a server removed from the box goes away, an empty list removes the block. A server
# the user defines outside the block keeps the user's table (the box's of the same name is left out). Atomic; exit 1 when the list is
# not a usable MCP file (the file is left as it was).
set -u
src=${SWARMBOX_MCP_FILE:-}
conf_dir=${CODEX_HOME:-$HOME/.codex}
command -v python3 > /dev/null 2>&1 || { echo "codex mcp: python3 not found" >&2; exit 2; }
exec python3 -I - "$src" "$conf_dir/config.toml" <<'PY'
import json, os, re, sys, tempfile
src, out = sys.argv[1], sys.argv[2]
BEGIN, END = "# BEGIN swarmbox mcp", "# END swarmbox mcp"
servers = {}
if src and os.path.isfile(src):
    try:
        with open(src) as f:
            doc = json.load(f)
        servers = doc.get("mcpServers", {}) if isinstance(doc, dict) else None
        if not isinstance(servers, dict):
            raise ValueError
    except (OSError, ValueError):
        sys.stderr.write("codex mcp: %s is not a usable MCP file: Codex gets no MCP servers of the box\n" % src)
        sys.exit(1)
try:
    with open(out, encoding="utf-8") as f:
        text = f.read()
except FileNotFoundError:
    text = None
except OSError as e:
    sys.stderr.write("codex mcp: cannot read %s: %s\n" % (out, e.strerror))
    sys.exit(1)
if text is None and not servers:
    sys.exit(0)
# the user's part: everything outside the block
lines, user, inside = (text or "").splitlines(), [], False
for line in lines:
    if line.strip().startswith(BEGIN):
        inside = True
    elif line.strip() == END and inside:
        inside = False
    elif not inside:
        user.append(line)
while user and not user[-1].strip():
    user.pop()
taken = set()
table = re.compile(r'^\s*\[\s*mcp_servers\s*\.\s*(?:"((?:[^"\\]|\\.)*)"|\'([^\']*)\'|([A-Za-z0-9_-]+))\s*(?:\]|\.)')
for line in user:
    m = table.match(line)
    if m:
        taken.add(next(g for g in m.groups() if g is not None))
s = lambda v: json.dumps(str(v), ensure_ascii=False)   # a JSON string is a TOML basic string (ensure_ascii=False: no surrogates)
block = []
for name, e in servers.items():
    if not isinstance(e, dict) or not isinstance(e.get("command"), str) or name in taken:
        continue
    block += ["", "[mcp_servers.%s]" % s(name), "command = %s" % s(e["command"])]
    args = e.get("args") if isinstance(e.get("args"), list) else []
    if args:
        block.append("args = [%s]" % ", ".join(s(a) for a in args))
    env = e.get("env") if isinstance(e.get("env"), dict) else {}
    if env:
        block.append("env = { %s }" % ", ".join("%s = %s" % (s(k), s(v)) for k, v in env.items()))
body = "\n".join(user)
if block:
    head = [BEGIN + " (written by SwarmBox at every start: change the servers with swarmbox-mcp or Settings > MCP)"]
    body = (body + "\n\n" if body else "") + "\n".join(head + block[1:] + [END])
new = body + "\n" if body else ""
if new == (text or ""):
    sys.exit(0)
d = os.path.dirname(out)
os.makedirs(d, exist_ok=True)
fd, tmp = tempfile.mkstemp(prefix=".config.toml.", dir=d)
try:
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(new)
    try:
        os.chmod(tmp, os.stat(out).st_mode & 0o7777)
    except OSError:
        os.chmod(tmp, 0o600)
    os.replace(tmp, out)
except OSError as e:
    try:
        os.unlink(tmp)
    except OSError:
        pass
    sys.stderr.write("codex mcp: cannot write %s: %s\n" % (out, e.strerror))
    sys.exit(1)
PY
