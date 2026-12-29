#!/bin/sh
# The previews in a whole box of its own (docs/previews.md): an agent shares a server as its notes say, the command shares with the Web Studio off, the Studio
# takes a request to the port, and what is shared outlives the core and the Studio.
#   E2E_IMAGE=swarmbox-test-NAME sh tests/e2e/previews.sh [AGENT]     KEEP=1 leaves the box; E2E_ONLY=words runs the steps that hold them
set -eu
. "$(dirname "$0")/../support/e2e_box.sh"
trap '[ "${KEEP:-0}" = 1 ] && echo "kept: $E2E_BOX $E2E_WS" || e2e_box_down' EXIT
trap 'exit 130' INT TERM
E2E_WEB=1
e2e_box_up
e2e_in node /repo/box/tests/e2e/previews.mjs "${1:-claude}" "${E2E_ONLY:-}"
