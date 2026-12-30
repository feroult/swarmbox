#!/bin/bash
# T3 prepare.sh: run by `swarmbox-addon prepare` at every box start and after an install. The box has a supervisor for T3 that waits while T3 is not
# installed: it is told that it is, or that this is another version. At box start the supervisor is not there yet, and finds out by itself.
set -u
bin=$(swarmbox-addon where t3 t3 2>/dev/null) || exit 0
# an install of before has the launcher of its day
own=$(dirname "$0")/launcher.sh
if ! cmp -s "$own" "$bin" && [ -w "$bin" ]; then { cp "$own" "$bin.new" && chmod 755 "$bin.new" && mv -f "$bin.new" "$bin"; } || rm -f "$bin.new"; fi
run=${SB_RUN_DIR:-/tmp/swarmbox}
[ -r "$run/t3-supervisor.pid" ] || exit 0
[ "$(cat "$run/t3/program" 2>/dev/null)" != "$bin" ] || exit 0   # that one is what runs
swarmbox-t3 restart >&2
