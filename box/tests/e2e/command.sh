#!/bin/sh
# The one command of the box, `swarmbox GROUP ACTION` (docs/commands.md), in a whole box with the Web Studio off (WEB=0): every group answers, a person and an
# agent work with it alone, and no terminal sees another program of the box.
#   E2E_IMAGE=swarmbox-test-NAME sh tests/e2e/command.sh [AGENT]     KEEP=1 leaves the box; E2E_ONLY=words runs the steps that hold them
set -eu
. "$(dirname "$0")/../support/e2e_box.sh"
trap '[ "${KEEP:-0}" = 1 ] && echo "kept: $E2E_BOX $E2E_WS" || e2e_box_down' EXIT
trap 'exit 130' INT TERM
e2e_box_up
podman exec -i -w /home/agent "$E2E_BOX" node /repo/box/tests/e2e/command.mjs "${1:-claude}" "${E2E_ONLY:-}"
