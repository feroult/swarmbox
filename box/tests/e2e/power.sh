#!/bin/sh
# The power of the box with real agents and the Web Studio off (docs/power.md): a message at a time, what Claude Code says it waits on, the machine's
# questions, and a box that was frozen over the time of a message. Every process of the box is stopped for 100 s: no machine is really suspended here.
#   E2E_IMAGE=swarmbox-test-NAME sh tests/e2e/power.sh [AGENT...]     KEEP=1 leaves the box
set -eu
. "$(dirname "$0")/../support/e2e_box.sh"
trap '[ "${KEEP:-0}" = 1 ] && echo "kept: $E2E_BOX $E2E_WS" || e2e_box_down' EXIT
trap 'exit 130' INT TERM
e2e_box_up
[ $# -gt 0 ] || set -- claude codex copilot grok opencode agy
rc=0
e2e_in node /repo/box/tests/e2e/power.mjs before "$@" || rc=1
echo "== frozen for 100 s"
# Every process of this container's own namespace but its first and this shell. A shell that saw its agent stopped would take the terminal back, as after
# ctrl-z, which no machine that sleeps does: so the shells stop a second before the others, and wake a second after them.
podman exec -u 0 -e E2E_BOX="$E2E_BOX" "$E2E_BOX" bash -c '[ "$SWARMBOX_NAME" = "$E2E_BOX" ] || exit 1
shells="" others=""
while read -r p name; do
    case "$p $name" in "1 "* | "$$ "*) ;; *" bash" | *" sh") shells="$shells $p" ;; *) others="$others $p" ;; esac
done < <(ps -eo pid=,comm=)
kill -STOP $shells; sleep 1; kill -STOP $others 2> /dev/null; sleep 100; kill -CONT $others 2> /dev/null; sleep 1; kill -CONT $shells; true'
e2e_in node /repo/box/tests/e2e/power.mjs after "$@" || rc=1
exit $rc
