#!/bin/sh
# What the bridge uses of T3 Code's own API, on the real T3 with an agent of ours (docs/t3.md). No box, no model, no login: half a minute.
#   sh tests/e2e/t3_api.sh [T3]     T3: the program; without it, that of the addon installed here
set -eu
T3=${1:-$HOME/.local/share/swarmbox/addons/t3/current/t3/t3}
[ -x "$T3" ] || { echo "no T3 Code at $T3: swarmbox addon install t3" >&2; exit 2; }
exec node --lite-mode "$(dirname "$0")/t3_api.mjs" "$T3"
