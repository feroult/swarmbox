#!/bin/sh
# T3 Code itself on the box (docs/t3.md): the addon from the internet, the real agents, the Sysop, and T3's own page in a browser.
#   E2E_IMAGE=swarmbox-test-NAME sh tests/e2e/t3.sh     KEEP=1 leaves the box; E2E_ONLY="words|others" runs the steps that hold either;
#   E2E_AGENTS="claude|codex" leaves out the others, as one whose login has ended
# The screenshots are in $E2E_SHOTS (a new folder of /tmp).
set -eu
E2E_WEB=1
. "$(dirname "$0")/../support/e2e_box.sh"
trap '[ "${KEEP:-0}" = 1 ] && echo "kept: $E2E_BOX $E2E_WS" || e2e_box_down' EXIT
trap 'exit 130' INT TERM
E2E_SHOTS=${E2E_SHOTS:-$(mktemp -d /tmp/t3-shots.XXXXXX)}
e2e_box_up
rc=0
e2e_in node /repo/box/tests/e2e/t3.mjs "${E2E_ONLY:-}" "${E2E_AGENTS:-}" || rc=$?
podman exec "$E2E_BOX" tar -C /tmp/shots -c . 2>/dev/null | tar -C "$E2E_SHOTS" -x 2>/dev/null || :
echo "screenshots: $E2E_SHOTS"
exit $rc
