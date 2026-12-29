#!/bin/bash
# Claude Code's copy of the box's MCP servers: <workspace>/.claude/mcp-servers.json, the file the claude function passes with
# --mcp-config (agent.conf MCP_ARGS), and the box's layer of settings beside it (its hooks, below). Run by `swarmbox-addon prepare` (serve step 7, and right after an install) with SWARMBOX_MCP_FILE,
# the box's list written by swarmbox-mcp. The format is the same {"mcpServers": {...}}. Claude Code refuses a --mcp-config file that is
# missing, so a missing or broken list gives an empty one (and exit 1 for a broken one). Atomic, mode 0600.
set -u
src=${SWARMBOX_MCP_FILE:-}
out="$HOME/.claude/mcp-servers.json"
command -v jq > /dev/null 2>&1 || { echo "claude mcp: jq not found" >&2; exit 2; }
mkdir -p "$HOME/.claude" || { echo "claude mcp: cannot create $HOME/.claude" >&2; exit 1; }
tmp=$(mktemp "$HOME/.claude/.mcp-servers.json.XXXXXX") || { echo "claude mcp: cannot create a temporary file" >&2; exit 1; }
trap 'rm -f "$tmp"' EXIT
chmod 600 "$tmp"
rc=0
if [ -n "$src" ] && [ -f "$src" ] && jq -e '(.mcpServers // {}) | type == "object"' "$src" > /dev/null 2>&1; then
    jq '{mcpServers: (.mcpServers // {})}' "$src" > "$tmp" || { echo "claude mcp: cannot read $src" >&2; exit 1; }
else
    if [ -n "$src" ] && [ -f "$src" ]; then
        echo "claude mcp: $src is not a usable MCP file: Claude Code gets no MCP servers of the box" >&2
        rc=1
    fi
    printf '{"mcpServers": {}}\n' > "$tmp"
fi
mv -f "$tmp" "$out" || { echo "claude mcp: cannot write $out" >&2; exit 1; }

# The box's own layer of settings, <workspace>/.claude/swarmbox-settings.json, which MCP_ARGS passes with --settings beside the user's
# settings (Claude Code adds its hooks to the user's, measured with 2.1.341): the hooks of agent/power-hooks.json, which tell
# the power of the box about the agent's monitors and scheduled prompts (docs/power.md, "What was measured"). Rewritten at every prepare, so a new image's
# hooks reach every workspace. Claude Code refuses a --settings file that is missing, so a copy that fails leaves an empty one.
layer="$HOME/.claude/swarmbox-settings.json"
ltmp=$(mktemp "$HOME/.claude/.swarmbox-settings.json.XXXXXX") || { echo "claude mcp: cannot create a temporary file" >&2; exit 1; }
trap 'rm -f "$tmp" "$ltmp"' EXIT
chmod 600 "$ltmp"
hooks="$(dirname "$0")/power-hooks.json"
if ! { jq -e '.hooks | type == "object"' "$hooks" > /dev/null 2>&1 && jq . "$hooks" > "$ltmp"; }; then
    echo "claude mcp: agent/power-hooks.json is not usable: Claude Code gets no hooks of the box" >&2
    printf '{}\n' > "$ltmp"
    rc=1
fi
mv -f "$ltmp" "$layer" || { echo "claude mcp: cannot write $layer" >&2; exit 1; }
exit "$rc"
