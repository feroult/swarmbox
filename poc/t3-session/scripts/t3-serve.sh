#!/bin/sh
# Runs INSIDE the test box: T3 Code on 127.0.0.1:3773 with its own T3CODE_HOME. Its output holds a pairing link (a password): it goes
# to a mode-600 file and never to a screen.
set -eu
umask 077
export T3CODE_HOME="$HOME/poc/t3home" T3CODE_TELEMETRY_ENABLED=false T3CODE_DISABLE_AUTO_UPDATE=1
mkdir -p "$T3CODE_HOME/userdata"
if [ -f "$HOME/poc/t3.pid" ] && kill -0 "$(cat "$HOME/poc/t3.pid")" 2>/dev/null; then
  kill "$(cat "$HOME/poc/t3.pid")"; sleep 2
fi
[ "${1:-}" = stop ] && exit 0
cd "$HOME/projects/demo"
nohup setsid "$HOME/poc/t3/node_modules/.bin/t3" serve --host 127.0.0.1 --port 3773 >"$HOME/poc/t3-private.log" 2>&1 &
echo $! >"$HOME/poc/t3.pid"
i=0
until curl -sf -o /dev/null http://127.0.0.1:3773/; do i=$((i + 1)); [ $i -lt 60 ] || { echo "t3 did not start"; exit 1; }; sleep 0.5; done
echo "t3 is up"
