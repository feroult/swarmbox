#!/bin/sh
# The sessions of the real agents over two restarts of the box, with the Web Studio off (docs/sessions-design.md): the first brings them back, the second,
# after a change of the setting, leaves them parked.
#   E2E_IMAGE=swarmbox-test-NAME sh tests/e2e/restart.sh [AGENT...]     KEEP=1 leaves the box
set -eu
. "$(dirname "$0")/../support/e2e_box.sh"
trap '[ "${KEEP:-0}" = 1 ] && echo "kept: $E2E_BOX $E2E_WS" || e2e_box_down' EXIT
trap 'exit 130' INT TERM
e2e_box_up
[ $# -gt 0 ] || set -- claude codex copilot grok opencode agy
rc=0
for phase in first second third; do
    [ "$phase" = first ] || { podman restart -t 10 "$E2E_BOX" > /dev/null; e2e_model; }
    e2e_in sh -c 'until test -S /tmp/swarmbox/core/box.sock; do sleep 0.2; done'
    echo "== $phase"
    e2e_in node /repo/box/tests/e2e/restart.mjs "$phase" "$@" || rc=1
done
exit $rc
