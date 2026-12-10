#!/bin/bash
# The box's MCP servers for OpenCode: they are part of the file its prepare.sh renders (/tmp/swarmbox/opencode.json, with the local
# provider), so this renders that file again. `swarmbox-addon prepare --mcp` (swarmbox-mcp sync) runs only the agents' mcp.sh: this is how
# a server added or connected while the box runs reaches OpenCode's next session (docs/mcp.md).
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
exec bash "$here/../prepare.sh"
