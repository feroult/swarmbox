#!/bin/bash
# swarmbox-web (installed as /usr/local/bin/swarmbox-web).
#
#   swarmbox-web run       what the web supervisor of `serve` runs: the server of the herdr Web Studio (container/web/herdr/server.mjs) on
#                          <run>/studio/studio.sock, through the multiplexer backend (mux_web_run in container/scripts/mux/herdr.sh)
#   swarmbox-web restart   make the supervisor start the Studio's server again (SIGUSR1 to the PID in box:/tmp/swarmbox/web-supervisor.pid);
#                          the box and its terminals stay up, and so does its web port, which is the gateway's (docs/gateway.md)
#
# Test-only variables (not in the configuration table): SWARMBOX_TEST_LIB (folder with dirs.sh), SWARMBOX_TEST_MUX_DIR (folder with mux.sh),
# SWARMBOX_TEST_RUN_DIR (replaces /tmp/swarmbox).

SB_LIB=${SWARMBOX_TEST_LIB:-/usr/local/lib/swarmbox}

# shellcheck disable=SC2016  # the backticks are literal
USAGE='usage: swarmbox-web run | restart
  run       run the server of the Web Studio (what the web supervisor of `serve` runs)
  restart   make the supervisor start the web server again; the box and its terminals stay up'
usage_error() { printf 'swarmbox-web: %s\ntry: swarmbox-web --help\n' "$1" >&2; exit 2; }
die() { echo "swarmbox-web: $*" >&2; exit "${2:-1}"; }

[ $# -gt 0 ] || { printf '%s\n' "$USAGE" >&2; exit 2; }
case "$1" in
    -h|--help|help) printf '%s\n' "$USAGE"; exit 0 ;;
    run|restart) [ $# -eq 1 ] || usage_error "$1 takes no arguments" ;;
    *) usage_error "unknown command $1" ;;
esac
MODE=$1

# shellcheck source=/dev/null
. "$SB_LIB/dirs.sh" || die "cannot read $SB_LIB/dirs.sh"
SB_RUN_DIR=${SWARMBOX_TEST_RUN_DIR:-$SB_RUN_DIR}

# ---------------------------------------------------------------------------------------------------------------------
if [ "$MODE" = restart ]; then
    pidfile=$SB_RUN_DIR/web-supervisor.pid
    [ -r "$pidfile" ] || die "no web terminal supervisor is running (no $pidfile; is the web terminal off, WEB=0, or is serve not running?)"
    read -r pid < "$pidfile"
    case "$pid" in
        ''|*[!0-9]*) die "$pidfile does not hold a process number" ;;
    esac
    [ "$pid" -gt 1 ] || die "$pidfile holds $pid, which is not a supervisor"
    kill -0 "$pid" 2>/dev/null || die "the web terminal supervisor (process $pid) is not running"
    kill -USR1 "$pid" 2>/dev/null || die "could not signal the web terminal supervisor (process $pid)"
    echo "swarmbox-web: asked the supervisor (process $pid) to restart the web terminal"
    exit 0
fi

# the settings chosen in the box over the host's: a restart from Settings takes the new ones
# shellcheck source=/dev/null
[ -r "$SB_CONFIG_DIR/settings.env" ] && . "$SB_CONFIG_DIR/settings.env"

# Load the multiplexer backend (herdr): its mux_web_run owns the web server.
for _sb_mc in "${SWARMBOX_TEST_MUX_DIR:-}" "$SB_LIB/mux" "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/mux"; do
    [ -n "$_sb_mc" ] || continue
    if [ -r "$_sb_mc/mux.sh" ]; then
        # shellcheck source=/dev/null
        . "$_sb_mc/mux.sh" || exit $?
        break
    fi
done
unset _sb_mc

# UTF-8 locale: shells and web terminals need it so accented characters are never dropped.
case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in
    *[Uu][Tt][Ff]-8*|*[Uu][Tt][Ff]8*) ;;
    *)
        export LANG=C.UTF-8
        [ -n "${LC_ALL:-}" ] && export LC_ALL=C.UTF-8
        ;;
esac

declare -F mux_web_run > /dev/null 2>&1 || die "the multiplexer backend has no web server (mux_web_run)" 127
mux_web_run "$SB_RUN_DIR/studio/studio.sock"
exit $?

