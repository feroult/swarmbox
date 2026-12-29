#!/bin/bash
# T3 prepare.sh: run by `swarmbox-addon prepare` at every box start and after an install. The box has a supervisor for T3 that waits while T3 is not
# installed: it is told that it is, or that this is another version. At box start the supervisor is not there yet, and finds out by itself.
set -u
bin=$(swarmbox-addon where t3 t3 2>/dev/null) || exit 0
run=${SB_RUN_DIR:-/tmp/swarmbox}
[ -r "$run/t3-supervisor.pid" ] || exit 0
[ "$(cat "$run/t3/program" 2>/dev/null)" != "$bin" ] || exit 0   # that one is what runs
swarmbox-t3 restart >&2
