#!/bin/sh
# Runs INSIDE the test box, by the person, in a shell tab of the Studio: prints a new link that opens T3 on one device. The link is a
# password: it is good for one device and 15 minutes, and it is on that screen only.
#   sh ~/poc/scripts/pair.sh https://<the T3 preview address>
set -eu
export T3CODE_HOME="$HOME/poc/t3home" T3CODE_TELEMETRY_ENABLED=false
exec "$HOME/poc/t3/node_modules/.bin/t3" auth pairing create --ttl 15m --label owner --base-url "${1:?usage: pair.sh https://<the T3 address>}"
