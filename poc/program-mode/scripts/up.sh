#!/bin/sh
# up.sh [real]: with "real", the agents use the person's own login (Claude Code: any folder but the *-lab ones) and no scripted model.
# Inside the test box: start (or restart) the scripted models and the engine. Only processes named in our own pid files are stopped.
set -eu
P=$HOME/poc/pm; cd "$P"
G=$HOME/.gemini/antigravity-cli/settings.json; T=$(mktemp)
if [ "${1:-}" = real ]; then jq 'del(.modelProvider)' "$G" >"$T"; export AGY_CLI_DISABLE_AUTO_UPDATE=1; else jq '.modelProvider="gemini"' "$G" >"$T"; . ./env; fi
cat "$T" >"$G"; rm -f "$T"
for n in fake-claude fake-gemini server; do
  if [ -f "$n.pid" ] && grep -q "$n" "/proc/$(cat "$n.pid")/cmdline" 2>/dev/null; then kill "$(cat "$n.pid")"; fi
done
sleep 0.4
for f in fake/fake-claude.mjs fake/fake-gemini.mjs engine/server.mjs; do
  n=$(basename "$f" .mjs); setsid node "$f" >"$n.log" 2>&1 </dev/null & echo $! >"$n.pid"
done
sleep 0.8; cat server.log
