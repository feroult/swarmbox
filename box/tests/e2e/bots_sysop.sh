#!/bin/sh
# The Sysop with a real model, driven by bots-v1 and by the Web Studio, in a whole box of its own (docs/bots.md).
#   E2E_IMAGE=swarmbox-test-NAME sh tests/e2e/bots_sysop.sh     KEEP=1 leaves the box; E2E_ONLY=words runs the steps that hold them
#   E2E_BRAIN=agy: the agent it thinks with (the default: the one `auto` chooses)
set -eu
E2E_WEB=1
. "$(dirname "$0")/../support/e2e_box.sh"
trap '[ "${KEEP:-0}" = 1 ] && echo "kept: $E2E_BOX $E2E_WS" || e2e_box_down' EXIT
trap 'exit 130' INT TERM
e2e_box_up
e2e_in node /repo/box/tests/e2e/bots_sysop.mjs "${E2E_ONLY:-}" "${E2E_BRAIN:-auto}"
