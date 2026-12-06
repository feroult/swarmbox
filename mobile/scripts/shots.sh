#!/bin/sh
# Screenshots of the app, on the web, in the box's headless Chromium (no emulator, no browser of yours).
#
#   sh scripts/shots.sh [--build] <steps.json|walk> [outDir]
#
# Lints the steps first (scripts/shots/README.md, "The lint"). Then builds the web app when asked with --build or when
# app/build/web is missing, serves it on a random 127.0.0.1 port, plays the steps in headless Chromium (on a throw-away
# profile) and writes PNGs to outDir (default: a new temporary folder, printed at the end). The steps, and the built-in
# `walk` of every main screen, are described in scripts/shots/README.md and at the top of scripts/shots.mjs; step files
# live in scripts/shots/. The server and Chromium are stopped by PID. Exit 1 when the lint or a step fails.
set -eu

mobile=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)

build=0
if [ "${1:-}" = --build ]; then build=1; shift; fi
[ $# -ge 1 ] || { echo "usage: sh scripts/shots.sh [--build] <steps.json|walk> [outDir]" >&2; exit 2; }
steps=$1
case $steps in
  walk) ;;
  *) [ -f "$steps" ] || { echo "shots: no steps file $steps" >&2; exit 2; }
     steps=$(CDPATH= cd -- "$(dirname -- "$steps")" && pwd)/$(basename -- "$steps") ;;
esac
out=${2:-}
if [ -z "$out" ]; then out=$(mktemp -d "${TMPDIR:-/tmp}/swarmbox-shots-out.XXXXXX"); fi
mkdir -p "$out"
out=$(CDPATH= cd -- "$out" && pwd)

command -v node >/dev/null 2>&1 || { echo "shots: needs node (24 or later)" >&2; exit 1; }
command -v "${SB_CHROMIUM:-chromium}" >/dev/null 2>&1 || { echo "shots: no chromium here (\$SB_CHROMIUM names another)" >&2; exit 1; }

# The lint first, before a build: a tap at coordinates with no reason, or an unknown step, refuses the file.
lintfile=$steps
[ "$steps" = walk ] && lintfile=$mobile/scripts/shots/walk.json
node "$mobile/scripts/shots.mjs" --lint "$lintfile" >/dev/null || exit 1

web=$mobile/app/build/web
if [ "$build" = 1 ] || [ ! -f "$web/index.html" ]; then
  command -v flutter >/dev/null 2>&1 || {
    echo "shots: no flutter here to build the app; run it from mobile/ (its stack loads by itself), see swarmbox-stack doctor" >&2
    exit 1
  }
  echo "shots: building the web app"
  (cd "$mobile/app" && flutter build web --no-web-resources-cdn)
fi

tmp=$(mktemp -d "${TMPDIR:-/tmp}/swarmbox-shots.XXXXXX")
server=
stop() {
  if [ -n "$server" ]; then kill "$server" 2>/dev/null || true; wait "$server" 2>/dev/null || true; fi
  rm -rf "$tmp"
}
trap stop EXIT
trap 'exit 130' INT TERM

# Port 0: the server takes a free port and says which.
python3 -u -m http.server 0 --bind 127.0.0.1 -d "$web" >"$tmp/server.log" 2>&1 &
server=$!
port=
i=0
while [ -z "$port" ] && [ $i -lt 100 ]; do
  port=$(sed -n 's/.* port \([0-9][0-9]*\).*/\1/p' "$tmp/server.log" | head -n 1)
  [ -n "$port" ] && break
  kill -0 "$server" 2>/dev/null || { cat "$tmp/server.log" >&2; echo "shots: the web server did not start" >&2; exit 1; }
  i=$((i + 1))
  sleep 0.1
done
[ -n "$port" ] || { echo "shots: the web server did not say its port" >&2; exit 1; }

status=0
node "$mobile/scripts/shots.mjs" "http://127.0.0.1:$port/" "$steps" "$out" || status=$?
echo "shots: $out"
exit "$status"
