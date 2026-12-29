#!/bin/bash
# swarmbox-core (installed as /usr/local/bin/swarmbox-core): the core of the box, which serves box-v1 to every client (docs/core.md).
#
#   swarmbox-core run       what the core supervisor of `serve` runs: container/core/main.mjs. Exit 3: another one is running
#   swarmbox-core restart   make the supervisor start it again (SIGUSR1 to the PID in core-supervisor.pid). No agent notices
#
# Test-only variables: SWARMBOX_TEST_LIB (folder with dirs.sh), SWARMBOX_TEST_CORE_DIR (folder with main.mjs), SWARMBOX_TEST_RUN_DIR (in
# place of /tmp/swarmbox, which dirs.sh sets whatever the environment says: without it a test would reach the live box).

SB_LIB=${SWARMBOX_TEST_LIB:-/usr/local/lib/swarmbox}
CORE_DIR=${SWARMBOX_TEST_CORE_DIR:-/usr/local/share/swarmbox/core}

USAGE='usage: swarmbox-core run | restart
  run       run the core of the box (what the core supervisor of `serve` runs)
  restart   make the supervisor start it again; the agents go on working'
usage_error() { printf 'swarmbox-core: %s\ntry: swarmbox-core --help\n' "$1" >&2; exit 2; }
die() { echo "swarmbox-core: $*" >&2; exit "${2:-1}"; }

[ $# -gt 0 ] || { printf '%s\n' "$USAGE" >&2; exit 2; }
case "$1" in
    -h|--help|help) printf '%s\n' "$USAGE"; exit 0 ;;
    run|restart) [ $# -eq 1 ] || usage_error "$1 takes no arguments" ;;
    *) usage_error "unknown command $1" ;;
esac

# shellcheck source=/dev/null
. "$SB_LIB/dirs.sh" || die "cannot read $SB_LIB/dirs.sh"
export SB_RUN_DIR=${SWARMBOX_TEST_RUN_DIR:-$SB_RUN_DIR}

if [ "$1" = restart ]; then
    pidfile=$SB_RUN_DIR/core-supervisor.pid
    [ -r "$pidfile" ] || die "no core supervisor is running (no $pidfile)"
    read -r pid < "$pidfile"
    case "$pid" in
        ''|*[!0-9]*) die "$pidfile does not hold a process number" ;;
    esac
    [ "$pid" -gt 1 ] || die "$pidfile holds $pid, which is not a supervisor"
    kill -USR1 "$pid" 2>/dev/null || die "could not signal the core supervisor (process $pid)"
    echo "swarmbox-core: asked the supervisor (process $pid) to restart the core"
    exit 0
fi

# the settings chosen in the box (box-settings.mjs) over the host's
# shellcheck source=/dev/null
[ -r "$SB_CONFIG_DIR/box-settings.env" ] && . "$SB_CONFIG_DIR/box-settings.env"

exec node "$CORE_DIR/main.mjs"
