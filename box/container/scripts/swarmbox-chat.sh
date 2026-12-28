#!/bin/bash
# swarmbox-chat (installed as /usr/local/bin/swarmbox-chat): the engine of the Chat (docs/chat-mode.md).
#
#   swarmbox-chat run       what the chat supervisor of `serve` runs: the engine (container/web/herdr/chat/main.mjs) when the setting
#                           chat.enabled is 1; else it ends the agents that still run in a chat and waits, so that the setting can be
#                           turned on without restarting the box
#   swarmbox-chat restart   make the supervisor start it again, with the settings of now (SIGUSR1 to the PID in chat-supervisor.pid).
#                           The agents go on working meanwhile: each belongs to a process of its own (chat/holder.mjs)
#
# Test-only variables: SWARMBOX_TEST_LIB (folder with dirs.sh), SWARMBOX_TEST_CHAT_DIR (folder with main.mjs).

SB_LIB=${SWARMBOX_TEST_LIB:-/usr/local/lib/swarmbox}
CHAT_DIR=${SWARMBOX_TEST_CHAT_DIR:-/usr/local/share/swarmbox/herdr-web/chat}

USAGE='usage: swarmbox-chat run | restart
  run       run the engine of the Chat (what the chat supervisor of `serve` runs); it waits when chat.enabled is 0
  restart   make the supervisor start it again with the settings of now; the agents go on working'
usage_error() { printf 'swarmbox-chat: %s\ntry: swarmbox-chat --help\n' "$1" >&2; exit 2; }
die() { echo "swarmbox-chat: $*" >&2; exit "${2:-1}"; }

[ $# -gt 0 ] || { printf '%s\n' "$USAGE" >&2; exit 2; }
case "$1" in
    -h|--help|help) printf '%s\n' "$USAGE"; exit 0 ;;
    run|restart) [ $# -eq 1 ] || usage_error "$1 takes no arguments" ;;
    *) usage_error "unknown command $1" ;;
esac

# shellcheck source=/dev/null
. "$SB_LIB/dirs.sh" || die "cannot read $SB_LIB/dirs.sh"

if [ "$1" = restart ]; then
    pidfile=$SB_RUN_DIR/chat-supervisor.pid
    [ -r "$pidfile" ] || die "no chat supervisor is running (no $pidfile)"
    read -r pid < "$pidfile"
    case "$pid" in
        ''|*[!0-9]*) die "$pidfile does not hold a process number" ;;
    esac
    [ "$pid" -gt 1 ] || die "$pidfile holds $pid, which is not a supervisor"
    kill -USR1 "$pid" 2>/dev/null || die "could not signal the chat supervisor (process $pid)"
    echo "swarmbox-chat: asked the supervisor (process $pid) to restart the chat engine"
    exit 0
fi

# the settings chosen in the box (box-settings.mjs) over the host's
# shellcheck source=/dev/null
[ -r "$SB_CONFIG_DIR/box-settings.env" ] && . "$SB_CONFIG_DIR/box-settings.env"

if [ "${SWARMBOX_CHAT_ENABLED:-0}" != 1 ]; then
    for s in "$SB_RUN_DIR"/chat/c*.sock; do
        [ -S "$s" ] || continue
        node "$CHAT_DIR/main.mjs" stop-agents
        break
    done
    exec sleep infinity
fi
exec node "$CHAT_DIR/main.mjs"
