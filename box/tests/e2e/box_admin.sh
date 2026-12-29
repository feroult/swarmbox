#!/bin/sh
# The administration of the box through its core, with the real programs, in a whole box of its own, with the Web Studio off (docs/core.md).
#   E2E_IMAGE=swarmbox-test-NAME sh tests/e2e/box_admin.sh     KEEP=1 leaves the box; E2E_ONLY=words runs the steps that hold them
set -eu
. "$(dirname "$0")/../support/e2e_box.sh"
trap '[ "${KEEP:-0}" = 1 ] && echo "kept: $E2E_BOX $E2E_WS" || e2e_box_down' EXIT
trap 'exit 130' INT TERM
e2e_box_up
e2e_in node /repo/box/tests/e2e/box_admin.mjs before "${E2E_ONLY:-}"
podman restart -t 10 "$E2E_BOX" > /dev/null
e2e_in node /repo/box/tests/e2e/box_admin.mjs after "${E2E_ONLY:-}"
