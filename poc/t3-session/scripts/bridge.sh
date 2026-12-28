#!/bin/sh
# Runs INSIDE the test box: (re)start the two bridges, the tabs' and the Sysop's. `bridge.sh stop` only stops them.
set -eu
export T3CODE_HOME="$HOME/poc/t3home" T3CODE_TELEMETRY_ENABLED=false
for b in bridge sysop; do
  P="$HOME/poc/$b.pid"
  if [ -f "$P" ] && kill -0 "$(cat "$P")" 2>/dev/null; then kill "$(cat "$P")"; sleep 0.5; fi
  [ "${1:-}" = stop ] && continue
  nohup setsid node "$HOME/poc/bridge/$b.mjs" >"$HOME/poc/$b.err" 2>&1 &
  echo $! >"$P"
done
