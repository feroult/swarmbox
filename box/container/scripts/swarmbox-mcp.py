#!/usr/bin/python3 -I
"""swarmbox-mcp: the box's MCP servers (docs/mcp.md); the work is in swarmbox_mcp.py. `swarmbox-mcp --help` lists the commands."""
import os
import sys

for _d in (os.path.dirname(os.path.abspath(__file__)), "/usr/local/lib/swarmbox"):
    if os.path.isfile(os.path.join(_d, "swarmbox_mcp.py")):
        if _d not in sys.path:
            sys.path.insert(0, _d)
        break

import swarmbox_mcp  # noqa: E402

if __name__ == "__main__":
    sys.exit(swarmbox_mcp.main(self_path=os.path.abspath(__file__)))
