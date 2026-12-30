#!/bin/sh
# t3: T3 Code of this box (docs/t3.md), with the threads of the server the box runs. T3 updates itself never: the box does.
# What would start another server, or give an address that only answers inside the box, is `swarmbox t3` here. SWARMBOX_T3_ITSELF=1: T3's own words, always.
prefix=$(cd "$(dirname "$0")/.." && pwd -P)
state=${SB_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/swarmbox}
export T3CODE_HOME="${T3CODE_HOME:-$state/t3/home}" T3CODE_TELEMETRY_ENABLED="${T3CODE_TELEMETRY_ENABLED:-false}" T3CODE_DISABLE_AUTO_UPDATE=1

box=''
case "${1:-}" in
    '' | serve | up) box=status ;;
    pair) box=pair ;;
    connect) case "${2:-}" in '' | -*) box=connect ;; esac ;;   # its other words (link, status, unlink) start nothing
    -h | --help | -v | --version | --completions* | --wizard) ;;
    -*) box=status ;;                             # flags of a server
    *) [ ! -d "$1" ] || box=status ;;             # `t3 FOLDER` starts one there
esac
for a; do case "$a" in -h | --help) box='' ;; esac; done
if [ -n "$box" ] && [ "${SWARMBOX_T3_ITSELF:-}" != 1 ] && command -v swarmbox > /dev/null 2>&1; then
    if [ "$box" = connect ]; then
        echo "t3: \`t3 connect\` would install a server of its own beside that of the box. Here it is: t3 connect link --headless, then swarmbox t3 restart" >&2
        exit 1
    fi
    echo "t3: the box runs T3 Code already, at an address of its own. This is \`swarmbox t3 $box\` (SWARMBOX_T3_ITSELF=1 t3 ... runs T3's own command)" >&2
    exec swarmbox t3 "$box"
fi
exec "$prefix/t3/t3" "$@"
