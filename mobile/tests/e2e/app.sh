#!/bin/sh
# The app against a whole box, with real agents: its web build in a browser of the size of a telephone, the box in nested Podman behind its gateway.
#   E2E_IMAGE=swarmbox-test-NAME E2E_WAV=speech.wav sh tests/e2e/app.sh     KEEP=1 leaves the box; E2E_ONLY=words runs the steps that hold them;
#   E2E_SHOTS=folder keeps what the screen looked like; E2E_AT="CONTAINER HOME PORT" uses a box that is up
# E2E_WAV: a recording that says "country" (whisper.cpp has one, samples/jfk.wav); without it the voice is left out.
set -eu
app=$(cd "$(dirname "$0")/../.." && pwd)
dist=$(mktemp -d /tmp/swarmbox-test-app.XXXXXX)
(cd "$app" && npx expo export -p web --output-dir "$dist/web" >"$dist/export.txt" 2>&1) || { tail -30 "$dist/export.txt"; exit 1; }
if [ -n "${E2E_AT:-}" ]; then
    trap 'rm -rf "$dist" || :' EXIT
    # shellcheck disable=SC2086
    set -- $E2E_AT
else
    E2E_WEB=1 E2E_OUT=1
    E2E_VOICE=${E2E_WAV:+1}
    . "$app/../box/tests/support/e2e_box.sh"
    E2E_ROOT=$(cd "$app/../box" && pwd)
    trap '[ "${KEEP:-0}" = 1 ] && echo "kept: $E2E_BOX $E2E_WS $E2E_PORT" || e2e_box_down; rm -rf "$dist" || :' EXIT
    trap 'exit 130' INT TERM
    e2e_box_up
    set -- "$E2E_BOX" "$E2E_WS" "$E2E_PORT"
fi
node "$app/tests/e2e/app.mjs" "$dist" "$@" "${E2E_WAV:-}" "${E2E_ONLY:-}"
