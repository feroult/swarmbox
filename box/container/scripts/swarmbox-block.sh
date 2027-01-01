#!/bin/bash
# The launcher of the blocks with an API of their own, installed under the name of each: swarmbox-core (docs/core.md), swarmbox-chat (docs/chat-mode.md), swarmbox-bots
# (docs/bots.md), swarmbox-gateway (docs/gateway.md), swarmbox-t3 (docs/t3.md) and swarmbox-speech (docs/voice.md).
#
#   swarmbox-NAME run       what the NAME supervisor of `serve` runs: container/NAME/main.mjs. Exit 3: another one is running
#   swarmbox-NAME restart   make the supervisor start it again (SIGUSR1 to the PID in NAME-supervisor.pid). What it serves goes on
#   swarmbox-NAME WORD      what NAME/command.mjs does with it, when the block has one
#
# A block with a file `addon` (`ADDON COMMAND`) needs that addon: while it is not installed `run` waits, and the addon's prepare.sh restarts it. One without a
# main.mjs is the addon's own service: `COMMAND serve`.
#
# Test-only variables: SWARMBOX_TEST_LIB (folder with dirs.sh), SWARMBOX_TEST_BLOCKS_DIR (folder with NAME/main.mjs), SWARMBOX_TEST_RUN_DIR (in
# place of /tmp/swarmbox, which dirs.sh sets whatever the environment says: without it a test would reach the live box).

ME=${0##*/}
ME=${ME%.sh}
NAME=${ME#swarmbox-}
SB_LIB=${SWARMBOX_TEST_LIB:-/usr/local/lib/swarmbox}
BLOCK=${SWARMBOX_TEST_BLOCKS_DIR:-/usr/local/share/swarmbox}/$NAME

USAGE="usage: $ME run | restart
  run       run it (what its supervisor in \`serve\` does)
  restart   make the supervisor start it again; the agents go on working"
usage_error() { printf '%s: %s\ntry: %s --help\n' "$ME" "$1" "$ME" >&2; exit 2; }
die() { echo "$ME: $*" >&2; exit "${2:-1}"; }

[ $# -gt 0 ] || { printf '%s\n' "$USAGE" >&2; exit 2; }
case "$1" in
    -h|--help|help) printf '%s\n' "$USAGE"; [ ! -r "$BLOCK/command.mjs" ] || node "$BLOCK/command.mjs" --help; exit 0 ;;
    run|restart) [ $# -eq 1 ] || usage_error "$1 takes no arguments" ;;
    *) [ -r "$BLOCK/command.mjs" ] || usage_error "unknown command $1" ;;
esac

# shellcheck source=/dev/null
. "$SB_LIB/dirs.sh" || die "cannot read $SB_LIB/dirs.sh"
export SB_STATE_DIR SB_RUN_DIR=${SWARMBOX_TEST_RUN_DIR:-$SB_RUN_DIR}

if [ "$1" = restart ]; then
    pidfile=$SB_RUN_DIR/$NAME-supervisor.pid
    [ -r "$pidfile" ] || die "no $NAME supervisor is running (no $pidfile)"
    read -r pid < "$pidfile"
    case "$pid" in
        ''|*[!0-9]*) die "$pidfile does not hold a process number" ;;
    esac
    [ "$pid" -gt 1 ] || die "$pidfile holds $pid, which is not a supervisor"
    kill -USR1 "$pid" 2>/dev/null || die "could not signal the $NAME supervisor (process $pid)"
    echo "$ME: asked the supervisor (process $pid) to restart it"
    exit 0
fi

# the settings chosen in the box over the host's
# shellcheck source=/dev/null
[ -r "$SB_CONFIG_DIR/settings.env" ] && . "$SB_CONFIG_DIR/settings.env"

# UTF-8, whatever the host said: a letter with an accent typed alone is lost on its way to a terminal without it
case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in
    *[Uu][Tt][Ff]-8*|*[Uu][Tt][Ff]8*) ;;
    *) export LANG=C.UTF-8; unset LC_CTYPE; [ -z "${LC_ALL:-}" ] || export LC_ALL=C.UTF-8 ;;
esac

if [ "$1" != run ]; then exec node "$BLOCK/command.mjs" "$@"; fi

if [ -r "$BLOCK/addon" ]; then
    read -r addon command < "$BLOCK/addon"
    program=$(swarmbox-addon where "$addon" "$command" 2> /dev/null) || {
        rm -f "$SB_RUN_DIR/$NAME/program"   # nothing runs: an install of the same version is to start it
        exec sleep infinity
    }
    [ -r "$BLOCK/main.mjs" ] || exec "$program" serve   # the addon has the whole service
fi
# V8 without its compilers and with one helper thread: a service waits more than it computes, and each one is a process of its own (about 9 MB less in the
# core). As arguments, never NODE_OPTIONS, which the agents and programs a service starts would get too
exec node --lite-mode --max-semi-space-size=2 --v8-pool-size=1 "$BLOCK/main.mjs"
