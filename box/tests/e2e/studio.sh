#!/bin/sh
# The Web Studio in a real browser on a whole box of its own, with a real agent (docs/web-terminal.md): what a person sees and does, on a desk and on a telephone.
#   E2E_IMAGE=swarmbox-test-NAME sh tests/e2e/studio.sh [AGENT]     KEEP=1 leaves the box; E2E_ONLY=words runs the steps that hold them
# E2E_WAV: a recording that says "country", as for gateway.sh: it is spoken into the microphone of the page; without it the voice is left out.
# The screenshots are in $E2E_SHOTS (a new folder of /tmp).
set -eu
E2E_WEB=1
E2E_VOICE=${E2E_WAV:+1}
. "$(dirname "$0")/../support/e2e_box.sh"
trap '[ "${KEEP:-0}" = 1 ] && echo "kept: $E2E_BOX $E2E_WS" || e2e_box_down' EXIT
trap 'exit 130' INT TERM
E2E_SHOTS=${E2E_SHOTS:-$(mktemp -d /tmp/studio-shots.XXXXXX)}
e2e_box_up
[ -z "${E2E_WAV:-}" ] || podman cp "$E2E_WAV" "$E2E_BOX:/tmp/mic.wav"
rc=0
e2e_in node /repo/box/tests/e2e/studio.mjs "${1:-claude}" "${E2E_ONLY:-}" || rc=$?
podman exec "$E2E_BOX" tar -C /tmp/shots -c . 2>/dev/null | tar -C "$E2E_SHOTS" -x 2>/dev/null || :
echo "screenshots: $E2E_SHOTS"
exit $rc
