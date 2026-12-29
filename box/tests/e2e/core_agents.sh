#!/bin/sh
# The core of the box with the real agents and their real logins, in a whole box of its own, with the Web Studio off (docs/core.md).
#   E2E_IMAGE=swarmbox-test-NAME sh tests/e2e/core_agents.sh [AGENT...]     KEEP=1 leaves the box; E2E_ONLY=words runs the steps that hold them
set -eu
. "$(dirname "$0")/../support/e2e_box.sh"
trap '[ "${KEEP:-0}" = 1 ] && echo "kept: $E2E_BOX $E2E_WS" || e2e_box_down' EXIT
trap 'exit 130' INT TERM
e2e_box_up
[ $# -gt 0 ] || set -- claude codex copilot grok opencode agy
out=$(mktemp -d /tmp/stb-out.XXXXXX)
pids=""
for a in "$@"; do e2e_in env E2E_TOGETHER=$# E2E_LONG_MS="${E2E_LONG_MS:-120000}" node /repo/box/tests/e2e/core_agent.mjs "$a" "${E2E_ONLY:-}" > "$out/$a" 2>&1 & pids="$pids $!"; done
rc=0
for p in $pids; do wait "$p" || rc=1; done
for a in "$@"; do echo "== $a"; cat "$out/$a"; done
rm -rf "$out"
exit $rc
