#!/bin/sh
# A telephone that uses the box from outside it (docs/gateway.md): it stands on this side, the box in nested Podman, and all it has is the port. It pairs,
# works with an agent and with the Sysop with their real models, is told that it is needed, speaks, and goes through the falls of the gateway, the Studio and the box.
#   E2E_IMAGE=swarmbox-test-NAME E2E_WAV=speech.wav sh tests/e2e/gateway.sh     KEEP=1 leaves the box; E2E_ONLY=words runs the steps that hold them
# E2E_WAV: a recording that says "country", 16 kHz mono 16 bits (whisper.cpp has one, samples/jfk.wav); without it the voice is left out.
set -eu
E2E_WEB=1 E2E_OUT=1
E2E_VOICE=${E2E_WAV:+1}
E2E_ENV='SWARMBOX_TEST_NOTICES_URL=http://127.0.0.1:9099/ SWARMBOX_TEST_NOTICES_MS=1000'
. "$(dirname "$0")/../support/e2e_box.sh"
trap '[ "${KEEP:-0}" = 1 ] && echo "kept: $E2E_BOX $E2E_WS" || e2e_box_down' EXIT
trap 'exit 130' INT TERM
e2e_box_up
node "$E2E_ROOT/tests/e2e/gateway.mjs" "$E2E_BOX" "$E2E_WS" "$E2E_PORT" "${E2E_WAV:-}" "${E2E_ONLY:-}"
