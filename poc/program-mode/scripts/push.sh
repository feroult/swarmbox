#!/bin/sh
# From this folder: copy the PoC into the test box and restart the engine there.
set -eu
C=swarmbox-test-t3poc
for d in engine fake scripts test web; do [ -d "$d" ] && podman cp "$d" "$C:/home/agent/poc/pm/" >/dev/null; done
podman exec -u agent "$C" bash -lic 'sh ~/poc/pm/scripts/up.sh' 2>&1 | grep -v 'job control\|ioctl'
