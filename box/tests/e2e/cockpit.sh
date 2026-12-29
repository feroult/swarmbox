#!/bin/sh
# The terminal cockpit (docs/cockpit.md) as `swarmbox` opens it, on a real pty in a whole box, with the Web Studio off.
#   E2E_IMAGE=swarmbox-test-NAME sh tests/e2e/cockpit.sh [AGENT]     KEEP=1 leaves the box
set -eu
. "$(dirname "$0")/../support/e2e_box.sh"
trap '[ "${KEEP:-0}" = 1 ] && echo "kept: $E2E_BOX $E2E_WS" || e2e_box_down' EXIT
trap 'exit 130' INT TERM
e2e_box_up
e2e_in node /repo/box/tests/e2e/cockpit.mjs "${1:-claude}"
