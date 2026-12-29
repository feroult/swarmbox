#!/bin/sh
# Worktrees with real agents through the core, in a whole box of its own, with the Web Studio off (docs/worktrees-design.md): agents commit, the box merges, a
# conflict is resolved, a push that was refused is fixed, and the core falls while a merge waits.
#   E2E_IMAGE=swarmbox-test-NAME sh tests/e2e/worktrees.sh [AGENT AGENT]     KEEP=1 leaves the box; E2E_ONLY=words runs the steps that hold them
set -eu
. "$(dirname "$0")/../support/e2e_box.sh"
trap '[ "${KEEP:-0}" = 1 ] && echo "kept: $E2E_BOX $E2E_WS" || e2e_box_down' EXIT
trap 'exit 130' INT TERM
e2e_box_up
e2e_in node /repo/box/tests/e2e/worktrees.mjs "${1:-claude}" "${2:-codex}" "${E2E_ONLY:-}"
