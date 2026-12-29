#!/bin/bash
# swarmbox-entrypoint: the image's entry point.
#
#   serve     the box's main process: the ordered startup, the readiness marker and health file,
#             PID 1 signal handling, and the supervisors of the bus broker and of the web server
#   attach    forwards to swarmbox-attach (the session of each tab, the idle window, `swarmbox <command>`)
#   install   forwards to swarmbox-install
#   pubkey    forwards to swarmbox-pubkey (the SSH key; `serve` calls it with --ensure at step 5)
#   addon     forwards to swarmbox-addon
#   bus       forwards to swarmbox-bus (the bus broker's command line)
#   tabs      forwards to swarmbox-tabs (the tabs of the box: list, active, screen, send)
#   pins      forwards to swarmbox-pins (the pinned sessions)
#   worktree  forwards to swarmbox-worktree (the git worktrees of the box)
#   state     forwards to swarmbox-state (the read-only world model: tabs, pins, worktrees)
#   doctor    forwards to swarmbox-doctor (the pass / warn / fail report)
#   usage     forwards to swarmbox-usage (the tokens the agents spent, and their cost at API prices)
#   power     forwards to swarmbox-power (may the box sleep now: what a host that suspends its VM asks)
#   mcp       forwards to swarmbox-mcp (the MCP servers every agent gets: list, add, login, test; docs/mcp.md)
#   disk      forwards to swarmbox-disk (disk usage summary and safe storage cleanups; docs/storage.md)
#   host-helper
#             writes the helper archive (box:/usr/local/share/swarmbox/host/) as a tar archive on stdout
#   (none)    exit 64
#   anything else is run as given (already the final behavior)
#
# Test-only variables (not in the configuration table and not read by anything else): SWARMBOX_TEST_LIB (folder holding dirs.sh), SWARMBOX_TEST_RUN_DIR (replaces
# /tmp/swarmbox), SWARMBOX_TEST_NIX_DIR (replaces /nix), SWARMBOX_TEST_TUN (replaces /dev/net/tun), SWARMBOX_TEST_PODMAN_RUNROOT and SWARMBOX_TEST_NO_STATE_SOCKET=1 and SWARMBOX_TEST_FALLBACK_SOCK (the state folder cannot hold a socket; where the service listens then), SWARMBOX_TEST_PODMAN_LIBPOD_RUN (the folders serve clears before the nested service), SWARMBOX_TEST_PODMAN_GRAPHROOT (the graph root whose stale fuse-overlayfs marker serve removes), SWARMBOX_TEST_FUSE (replaces /dev/fuse), SWARMBOX_TEST_NO_NESTED=1 (no nested Podman: a warning
# instead of a failure for step 2 and no service at step 8), SWARMBOX_TEST_BACKOFF_SCALE (integer multiplier of the
# backoff of both supervisors, 0 for none), SWARMBOX_TEST_BACKOFF_MS (milliseconds the supervisors wait per second of backoff, default 1000: the log still
# says the seconds), SWARMBOX_TEST_BUS_WAIT (seconds to wait for the bus to answer, default 2), SWARMBOX_TEST_SERVICE_WAIT (seconds to wait for the nested service, default 10), SWARMBOX_TEST_LOG_EVERY (seconds between two looks of the log trimmer, default 300), SWARMBOX_TEST_LOG_MAX (bytes past which it trims a log, default 4194304),
# SWARMBOX_TEST_POLL_HZ (looks per second of the waits for the bus and the nested service, and how soon a stop sends its TERM again: 10 looks; 2 to 1000, default 5: the timeouts stay in seconds).

SB_LIB=${SWARMBOX_TEST_LIB:-/usr/local/lib/swarmbox}

# ---------------------------------------------------------------------------------------------------------------------
# serve
# ---------------------------------------------------------------------------------------------------------------------

EARLY_LOG=""   # log lines written before the state folder exists (steps 0 to 2); flushed at step 3
WARNINGS=0
SUP=""
BUSSUP=""
JANITOR=""
CHATSUP=""
CORESUP=""
BOTSUP=""
T3SUP=""
SVC=""
INST=""
STOPPING=0

log() {
    local line
    line="$(date '+%Y-%m-%dT%H:%M:%S') serve[$$]: $*"
    printf '%s\n' "$line"
    if [ -n "${SERVE_LOG:-}" ] && [ -d "${SB_STATE_DIR:-/nonexistent}" ]; then
        printf '%s\n' "$line" >> "$SERVE_LOG" 2>/dev/null
    else
        EARLY_LOG="$EARLY_LOG$line"$'\n'
    fi
    return 0
}

have() { command -v "$1" >/dev/null 2>&1; }

# fuse_usable: 0 when /dev/fuse is a character device the agent can open (a box started by hand with --device /dev/fuse), else 1.
fuse_usable() {
    local f=${SWARMBOX_TEST_FUSE:-/dev/fuse}
    [ -c "$f" ] && [ -r "$f" ] && [ -w "$f" ]
}

health_add() { printf '%s\n' "$1" >> "$SB_HEALTH_FILE" 2>/dev/null; return 0; }

health_remove() {
    # remove one exact line (a rewrite: the only writers are serve's steps, the installer job and the supervisor)
    [ -f "$SB_HEALTH_FILE" ] || return 0
    grep -vxF -- "$1" "$SB_HEALTH_FILE" > "$SB_HEALTH_FILE.tmp.$$" 2>/dev/null
    mv -f "$SB_HEALTH_FILE.tmp.$$" "$SB_HEALTH_FILE" 2>/dev/null
    return 0
}

health_remove_prefix() {
    [ -f "$SB_HEALTH_FILE" ] || return 0
    awk -v p="$1" 'index($0, p) != 1' "$SB_HEALTH_FILE" > "$SB_HEALTH_FILE.tmp.$$" 2>/dev/null
    mv -f "$SB_HEALTH_FILE.tmp.$$" "$SB_HEALTH_FILE" 2>/dev/null
    return 0
}

# W: one health line, one log line, counted for the readiness marker.
warn() {
    WARNINGS=$((WARNINGS + 1))
    health_add "$1"
    log "WARNING: $1"
}

# trim_log FILE MAX: when FILE is bigger than MAX bytes keep its last quarter (the writers append with >>, so they go on at the new end; a line
# written in the instant of the trim may be lost, which a log can bear). Never fails: a disk that is full leaves the file as it was.
trim_log() {
    local f=$1 max=$2 size
    size=$(stat -c %s -- "$f" 2>/dev/null) || return 0
    [ "$size" -gt "$max" ] || return 0
    if tail -c "$((max / 4))" -- "$f" > "$f.trim.$$" 2>/dev/null && cat -- "$f.trim.$$" > "$f" 2>/dev/null; then
        printf '%s %s\n' "$(date '+%Y-%m-%dT%H:%M:%S')" "serve: the log was cut to its last $((max / 4)) bytes (limit $max)" >> "$f" 2>/dev/null
    fi
    rm -f -- "$f.trim.$$"
    return 0
}

# log_trimmer: runs in a subshell. The logs of the box (serve.log, bus.log, web-terminal.log, podman-service.log) are written by `>>` redirections of processes that
# stay up for weeks (the web server logs every connection of a browser), so nothing else would ever shorten them. The local models' two
# logs join them: swarmbox-models appends to serve.log and hands llama-server its log as an appending stdout, so a rotation by rename
# (as the sysop's) would leave llama-server writing to the old file, and a cut in place reaches both writers.
log_trimmer() {
    local sp=0 f
    trap '[ "$sp" -gt 0 ] && kill "$sp" 2>/dev/null; exit 0' TERM
    while :; do
        sleep "${SWARMBOX_TEST_LOG_EVERY:-300}" &
        sp=$!
        wait "$sp" 2>/dev/null
        for f in "$SERVE_LOG" "$SB_STATE_DIR/bus.log" "$SB_STATE_DIR/web-terminal.log" "$SB_STATE_DIR/chat.log" "$SB_STATE_DIR/core.log" "$SB_STATE_DIR/bots.log" "$SB_STATE_DIR/t3.log" "$SB_STATE_DIR/podman-service.log" \
            "$SB_STATE_DIR/local-models/serve.log" "$SB_STATE_DIR/local-models/llama-server.log"; do
            trim_log "$f" "${SWARMBOX_TEST_LOG_MAX:-4194304}"
        done
    done
}

# stop_pid PID: TERM to a child of serve, then waits for its end, looking every 20 ms and sending TERM again every 2 s (SWARMBOX_TEST_POLL_HZ
# shortens it: 10 / Hz s; at 100 Hz or more the looks are every 5 ms) while it lives. A subshell that got the first TERM between its fork and its own `trap` lost it (bash resets the traps
# it inherited), and a plain `wait` would wait for ever: serve never ended and `podman stop` ran into its timeout. The looks read /proc
# (builtins only) and go on only while the pid is a live child of serve (bash may reap it by itself, and the pid then names another
# process); without /proc it is a plain wait.
stop_pid() {
    local p=$1 n_per_s tick n=0 every st state look=0.02
    kill -TERM "$p" 2>/dev/null || return 0
    if [ -r "/proc/$p/stat" ]; then
        poll_tick
        every=$((500 / n_per_s)); [ "$every" -ge 1 ] || every=1
        if [ "$n_per_s" -ge 100 ]; then look=0.005; every=$((2000 / n_per_s)); fi     # a test's stops: 5 ms looks, the same 10 / Hz s
        while read -r st 2>/dev/null < "/proc/$p/stat"; do
            st=${st##*) }                       # the fields after the command name: state, parent, ...
            state=${st%% *}; st=${st#* }
            if [ "$state" = Z ] || [ "${st%% *}" != "$$" ]; then break; fi
            n=$((n + 1))
            [ $((n % every)) -ne 0 ] || kill -TERM "$p" 2>/dev/null
            sleep "$look"
        done
    fi
    wait "$p" 2>/dev/null
}

# stop_children: the web, chat, core, bots, T3 and bus supervisors (which stop what they supervise), the installer job, the nested Podman service.
# The multiplexer backend is left to end with the container.
stop_children() {
    local p
    for p in "$SUP" "$T3SUP" "$BOTSUP" "$CORESUP" "$CHATSUP" "$BUSSUP" "$INST" "$JANITOR"; do
        if [ -n "$p" ]; then
            stop_pid "$p"
        fi
    done
    if [ -n "$SVC" ]; then
        stop_pid "$SVC"
    fi
    SUP=""; CHATSUP=""; CORESUP=""; BOTSUP=""; T3SUP=""; BUSSUP=""; INST=""; JANITOR=""; SVC=""
    rm -f "${SB_RUN_DIR:-/nonexistent}/web-supervisor.pid" "${SB_RUN_DIR:-/nonexistent}/chat-supervisor.pid" "${SB_RUN_DIR:-/nonexistent}/core-supervisor.pid" "${SB_RUN_DIR:-/nonexistent}/bots-supervisor.pid" "${SB_RUN_DIR:-/nonexistent}/t3-supervisor.pid" "${SB_RUN_DIR:-/nonexistent}/bus-supervisor.pid" "${SB_RUN_DIR:-/nonexistent}/podman-supervisor.pid" 2>/dev/null
    return 0
}

load_mux() {
    local cand
    for cand in "${SWARMBOX_TEST_MUX_DIR:-}" "$SB_LIB/mux" "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/scripts/mux"; do
        [ -n "$cand" ] || continue
        if [ -r "$cand/mux.sh" ]; then
            # shellcheck source=/dev/null
            . "$cand/mux.sh"
            return $?
        fi
    done
    return 1
}

on_signal() {
    # $1 signal name, $2 exit status (128 + signal number)
    if [ "$STOPPING" = 0 ]; then
        STOPPING=1
        log "received SIG$1, stopping children"
        stop_children
        if declare -F mux_serve_shutdown_note >/dev/null 2>&1; then
            mux_serve_shutdown_note
        fi
    fi
    exit "$2"
}

# F: print the reason, stop what was started, exit 1 (the box stops; `podman logs` shows the reason).
fatal() {
    log "FATAL: $*"
    echo "swarmbox serve: $*" >&2
    stop_children
    exit 1
}

# run_logged <cmd...>: run it with its output appended to serve.log; return its status.
run_logged() {
    "$@" >> "$SERVE_LOG" 2>&1
}

# sup_last_error FILE OFFSET: the last error line the child wrote to FILE past OFFSET (its size when the child started), at most 200
# characters, or nothing. The web server's own summary of an uncaught error first ("web[42]: uncaught TypeError: ... (at file:line)"), else
# the last line that reads like an error, not a stack frame. A log the trimmer cut in between gives nothing, which is fine.
sup_last_error() {
    local part
    part=$(tail -c "+$(($2 + 1))" -- "$1" 2>/dev/null | grep -v -e '^[[:space:]]*at ' -e ' supervisor\[[0-9]*\]: ')
    { printf '%s\n' "$part" | grep -E '\]: (uncaught|unhandled rejection) ' ||
      printf '%s\n' "$part" | grep -iE 'error|exception|fatal|panic|failed|cannot|denied|refused' | grep -v '^[[:space:]]*Traceback '; } |
        tail -n 1 | tr -d '\r' | cut -c1-200
}

# sup_mark FILE TEXT: one supervisor line in the child's log, stamped as the other lines there.
sup_mark() {
    printf '%s supervisor[%s]: %s\n' "$(date '+%Y-%m-%dT%H:%M:%S')" "$BASHPID" "$2" >> "$1" 2>/dev/null
    return 0
}

# sup_exit_desc STATUS: "code 1, signal -" or, for a child a signal ended (wait gives 128 + its number), "code -, signal KILL".
sup_exit_desc() {
    local sig
    if [ "$1" -gt 128 ] && sig=$(kill -l "$(($1 - 128))" 2>/dev/null); then
        printf 'code -, signal %s' "$sig"
    else
        printf 'code %s, signal -' "$1"
    fi
}

# supervise_one NAME HEALTH-LINE LOGFILE RESTART-COMMAND STOP-STATUS COMMAND [ARGS...]: the restart policy of a long-running child
# (the web server, the bus broker). Runs in a subshell. Restarts it after 1, 2, 4 ... 30 s; after 5 exits within 60 s it records HEALTH-LINE and
# idles (alive) until RESTART-COMMAND sends USR1; TERM stops it. A child that exits with STOP-STATUS (empty: none) is not restarted and
# the supervisor ends: someone else runs that service. Each exit leaves a marker in LOGFILE, where the child's own lines are
# ("... supervisor[7]: web exited (code 1, signal -) after 42 s; restart 3 in the last hour; last error: ..."): `swarmbox doctor` counts them,
# and the HEALTH-LINE of a crash loop names that last error too.
supervise_one() {
    local name=$1 line=$2 wlog=$3 hint=$4 stop_rc=$5
    shift 5
    # SUP_PIDFILE (set for this call only): the supervisor writes its own pid there and removes the file when it ends, whatever the reason
    # (a child with STOP-STATUS, a TERM): a pid file that outlives its supervisor would send USR1 to whatever process has that pid later.
    # It writes it itself, so the file cannot be written after the supervisor already left.
    if [ -n "${SUP_PIDFILE:-}" ]; then
        printf '%s\n' "$BASHPID" > "$SUP_PIDFILE" 2>/dev/null
        # shellcheck disable=SC2064  # the path is expanded now, on purpose
        trap "rm -f -- $(printf '%q' "$SUP_PIDFILE")" EXIT
    fi
    local tp=0 sp=0 stop=0 restart=0 delay=1 i rc off started why mark given=$line
    local -a exits=() keep=() hour=()
    local scale=${SWARMBOX_TEST_BACKOFF_SCALE:-1} unit_ms=${SWARMBOX_TEST_BACKOFF_MS:-1000} ms nap_s
    # shellcheck disable=SC2317,SC2329  # called from the traps below
    kill_pids() {
        [ "$tp" -gt 0 ] && kill "$tp" 2>/dev/null
        [ "$sp" -gt 0 ] && kill "$sp" 2>/dev/null
        return 0
    }
    # nap <seconds|infinity>: an interruptible sleep. A signal that arrived before sp was known sets a flag, which is
    # checked right after sp is assigned, so no signal can be lost between the two.
    nap() {
        sleep "$1" &
        sp=$!
        if [ "$stop" = 1 ] || [ "$restart" = 1 ]; then kill "$sp" 2>/dev/null; fi
        wait "$sp" 2>/dev/null
        sp=0
    }
    trap 'stop=1; kill_pids' TERM
    trap 'restart=1; kill_pids' USR1
    while [ "$stop" = 0 ]; do
        if [ "$restart" = 1 ]; then
            restart=0; exits=(); delay=1; health_remove "$given"
            log "$name restarted by hand; crash count reset"
        fi
        off=$({ wc -c < "$wlog"; } 2>/dev/null); off=${off//[!0-9]/}   # braces: a log not there yet (the first start) is silent too
        started=$SECONDS
        "$@" >> "$wlog" 2>&1 < /dev/null &
        tp=$!
        # a signal that arrived before tp was known must still act on this child
        if [ "$restart" = 1 ] || [ "$stop" = 1 ]; then kill "$tp" 2>/dev/null; fi
        rc=0
        while kill -0 "$tp" 2>/dev/null; do wait "$tp" 2>/dev/null; rc=$?; done   # wait returns early when a trap fires
        tp=0
        [ "$stop" = 1 ] && break
        [ "$restart" = 1 ] && continue
        if [ -n "$stop_rc" ] && [ "$rc" = "$stop_rc" ]; then
            log "$name exited with status $rc: another one is running; not restarting"
            break
        fi
        exits+=("$SECONDS")
        keep=()
        for i in "${exits[@]}"; do
            [ $((SECONDS - i)) -lt 60 ] && keep+=("$i")
        done
        exits=("${keep[@]}")
        keep=()
        for i in "${hour[@]}"; do
            [ $((SECONDS - i)) -lt 3600 ] && keep+=("$i")
        done
        hour=("${keep[@]}")
        why=$(sup_last_error "$wlog" "${off:-0}")
        mark="$name exited ($(sup_exit_desc "$rc")) after $((SECONDS - started)) s"
        if [ "${#exits[@]}" -ge 5 ]; then
            given="$line${why:+; last error: $why}"
            sup_mark "$wlog" "$mark; 5 exits within 60 s: giving up${why:+; last error: $why}"
            health_add "$given"
            log "$name exited 5 times within 60 s: giving up; waiting for '$hint'${why:+; last error: $why}"
            while [ "$restart" = 0 ] && [ "$stop" = 0 ]; do
                nap infinity
            done
            continue
        fi
        hour+=("$SECONDS")
        sup_mark "$wlog" "$mark; restart ${#hour[@]} in the last hour${why:+; last error: $why}"
        log "$name exited; restarting in $((delay * scale)) s"
        if [ "$unit_ms" = 1000 ]; then
            nap "$((delay * scale))"
        else    # a test's shorter second
            ms=$((delay * scale * unit_ms))
            printf -v nap_s '%d.%03d' $((ms / 1000)) $((ms % 1000))
            nap "$nap_s"
        fi
        delay=$((delay * 2)); [ "$delay" -gt 30 ] && delay=30
    done
    exit 0
}

# poll_tick: sets n_per_s (looks per second, SWARMBOX_TEST_POLL_HZ, default 5) and tick (the sleep between two looks, 0.200 by default)
# for the caller, which declares both local.
poll_tick() {
    n_per_s=${SWARMBOX_TEST_POLL_HZ:-5}
    printf -v tick '0.%03d' $((1000 / n_per_s))
}

# wait_for_bus SECONDS: 0 when `swarmbox-bus ping` answers, 1 when the time ran out or the supervisor is gone.
wait_for_bus() {
    local n_per_s tick
    poll_tick
    local n=$(( $1 * n_per_s ))
    while [ "$n" -gt 0 ]; do
        SB_BUS_SOCKET=$SB_BUS_SOCK swarmbox-bus ping > /dev/null 2>&1 && return 0
        kill -0 "$BUSSUP" 2>/dev/null || return 1
        sleep "$tick"
        n=$((n - 1))
    done
    SB_BUS_SOCKET=$SB_BUS_SOCK swarmbox-bus ping > /dev/null 2>&1
}

# socket_works_in DIR: 0 when DIR is a place where the nested Podman socket can live. SWARMBOX_TEST_NO_STATE_SOCKET=1 says no (tests).
# A socket is only kept in the workspace so that a Linux/WSL2 host can reach it (`podman -c <box>`). Two things make that wrong:
#  - the folder is on a file system shared from another machine (the macOS workspace is a virtiofs share, shown as "fuse"; also 9p, nfs,
#    smb): binding a fresh name there may work, which is why a bind probe alone is not enough, but a socket left by an earlier run becomes a
#    node that cannot be stat'ed or removed ("Operation not supported"), and the next bind of the same name fails. Nothing on the host
#    can use a socket through that share anyway.
#  - the real socket name is already a node that cannot be stat'ed or removed.
# So the file system is the test, with a bind probe for any other case.
socket_works_in() {
    [ "${SWARMBOX_TEST_NO_STATE_SOCKET:-0}" = 1 ] && return 1
    case $(stat -f -c %T "$1" 2>/dev/null) in
        fuse|fuseblk|virtiofs|9p|v9fs|nfs|nfs4|cifs|smb|smb2|smbfs) return 1 ;;
    esac
    # whatever sits at the real socket name must be removable (rm -f of a missing name succeeds)
    rm -f "$SB_PODMAN_SOCK" 2>/dev/null || return 1
    local probe="$1/.socket-probe.$$"
    python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$probe" 2>/dev/null
    local rc=$?
    rm -f "$probe" 2>/dev/null
    return $rc
}

wait_for_service() {
    # $1 seconds; returns 0 when the socket exists, 1 when the service died or the time ran out
    local n_per_s tick
    poll_tick
    local n=$(( $1 * n_per_s ))
    while [ "$n" -gt 0 ]; do
        [ -S "$SB_PODMAN_SOCK" ] && return 0
        kill -0 "$SVC" 2>/dev/null || return 1
        sleep "$tick"
        n=$((n - 1))
    done
    [ -S "$SB_PODMAN_SOCK" ]
}

# podman_api: the nested Podman API service on $SB_PODMAN_SOCK, in the mode of <config>/podman.json (Settings > Containers,
# `swarmbox-podman api`). The service is only for `podman -c <box>` from the host, and idle it holds ~55 MB, so by default ("on-demand")
# swarmbox-sockact listens on the socket and starts it at the first connection; it ends itself after SWARMBOX_PODMAN_IDLE seconds (120)
# without a request (the containers live on: they are conmon's) and the next connection starts it again. "always" (or no swarmbox-sockact,
# or SWARMBOX_PODMAN_IDLE=0) runs it for ever. Runs as the supervised child of step 8: it ends in an exec.
podman_api() {
    local idle=${SWARMBOX_PODMAN_IDLE:-120}
    if grep -Eq '"api"[[:space:]]*:[[:space:]]*"always"' "$SB_CONFIG_DIR/podman.json" 2>/dev/null; then
        idle=0
    fi
    rm -f "$SB_PODMAN_SOCK"
    if [ "$idle" != 0 ] && have swarmbox-sockact; then
        log "step 8: the nested Podman service starts on demand on $SB_PODMAN_SOCK (ends after ${idle}s idle)" > /dev/null
        exec swarmbox-sockact "$SB_PODMAN_SOCK" env -u CONTAINER_HOST podman system service --time="$idle"
    fi
    log "step 8: starting the nested Podman service on $SB_PODMAN_SOCK (always on)" > /dev/null
    exec env -u CONTAINER_HOST podman system service --time=0 "unix://$SB_PODMAN_SOCK"
}

serve() {
    # shellcheck source=/dev/null
    . "$SB_LIB/dirs.sh" || { echo "swarmbox serve: cannot read $SB_LIB/dirs.sh" >&2; exit 1; }
    SB_RUN_DIR=${SWARMBOX_TEST_RUN_DIR:-$SB_RUN_DIR}
    SB_BUS_SOCK=$SB_RUN_DIR/bus.sock   # dirs.sh's value, recomputed because the test switch may have moved the run folder
    SERVE_LOG=$SB_STATE_DIR/serve.log
    # the settings chosen in the box (Settings of the Web Studio, box-settings.mjs) over the host's, for everything serve starts
    # shellcheck source=/dev/null
    [ -r "$SB_CONFIG_DIR/box-settings.env" ] && . "$SB_CONFIG_DIR/box-settings.env"
    local tun=${SWARMBOX_TEST_TUN:-/dev/net/tun}
    local no_nested=${SWARMBOX_TEST_NO_NESTED:-0}
    local rc probe

    # PID 1: handlers first, so that `podman stop` ends the box promptly at any point
    trap 'on_signal TERM 143' TERM
    trap 'on_signal INT 130' INT

    # step 0 [-]: delete the readiness marker and every exit.* file, before anything else (second defense after the tmpfs)
    # After a host reboot the run folder has come back as a folder the agent cannot write: no ready marker, no web supervisor pid file, and
    # `swarmbox` waited for a marker that could not appear. The agent has sudo without a password, so make the folder writable first.
    if [ -d "$SB_RUN_DIR" ] && [ ! -w "$SB_RUN_DIR" ] && have sudo; then
        if sudo -n chmod 1777 "$SB_RUN_DIR" 2>/dev/null; then
            log "step 0: $SB_RUN_DIR was not writable by $(id -un); made it writable (mode 1777)"
        fi
    fi
    rm -f "$SB_RUN_DIR/ready" "$SB_RUN_DIR/ready.tmp" "$SB_RUN_DIR"/exit.* "$SB_RUN_DIR/addons.json" 2>/dev/null
    rm -rf "$SB_RUN_DIR/addons.json.d" 2>/dev/null
    log "step 0: old readiness marker, addons record and exit.* files removed"
    # The stack store (the volume <name>-nix, docs/stacks-design.md): a new volume takes the image's owner (agent); one that came back
    # owned by someone else is made the agent's again, the top folder only (the store under it is the agent's own files).
    local nix_dir=${SWARMBOX_TEST_NIX_DIR:-/nix}
    if [ -d "$nix_dir" ] && [ ! -w "$nix_dir" ] && have sudo; then
        if sudo -n chown "$(id -u):$(id -g)" "$nix_dir" 2>/dev/null; then
            log "step 0: $nix_dir was not writable by $(id -un); made it the agent's"
        fi
    fi

    # step 1 [F]: the workspace is a directory and the agent user can create a file in it
    log "step 1: checking the workspace $HOME"
    case "${HOME:-}" in /*) ;; *) fatal "the workspace is not set: HOME is '${HOME:-}'" ;; esac
    [ -d "$HOME" ] || fatal "the workspace $HOME is not a directory"
    if probe=$(mktemp "$HOME/.swarmbox-serve-probe.XXXXXX" 2>/dev/null); then
        rm -f "$probe"
    else
        fatal "cannot create a file in the workspace $HOME (is it writable by the agent user?)"
    fi

    # step 2 [F]: /dev/net/tun exists
    log "step 2: checking $tun"
    if [ ! -e "$tun" ]; then
        if [ "$no_nested" = 1 ]; then
            NOTUN=1
        else
            fatal "nested Podman needs /dev/net/tun ($tun is missing; start the box with --device /dev/net/tun)"
        fi
    fi

    # step 3 [F]: the XDG folders and the run folder
    if ! mkdir -p "$SB_CONFIG_DIR" "$SB_DATA_DIR" "$SB_STATE_DIR" "$SB_ADDONS_DIR" "$SB_SHIMS_DIR" "$SB_LOG_DIR" "$SB_RUN_DIR" 2>/dev/null; then
        fatal "cannot create the SwarmBox folders under $HOME and $SB_RUN_DIR"
    fi
    : > "$SB_HEALTH_FILE" 2>/dev/null || fatal "cannot create $SB_HEALTH_FILE"   # cleared at every start
    printf '%s' "$EARLY_LOG" >> "$SERVE_LOG" 2>/dev/null
    EARLY_LOG=""
    log "step 3: folders created; health file cleared"
    if [ "${NOTUN:-0}" = 1 ]; then
        warn "nested Podman needs /dev/net/tun ($tun is missing; SWARMBOX_TEST_NO_NESTED=1)"
    fi

    # step 5 [W]: ensure the SSH key
    log "step 5: ensuring the SSH key"
    run_logged swarmbox-pubkey --ensure; rc=$?
    [ "$rc" = 0 ] || warn "could not create the Git SSH key (swarmbox-pubkey exit $rc); see serve.log"

    # step 6 [W]: link the user-level addons: shims and index in the workspace
    log "step 6: swarmbox-addon link --user"
    run_logged swarmbox-addon link --user; rc=$?
    [ "$rc" = 0 ] || warn "linking the user addons failed (swarmbox-addon link exit $rc); see serve.log"

    # step 6c [W]: the agent registry (docs/addons.md, "Which agent runs"): <run>/agents.json from the agent/ folders of the addons. The readers
    # compute it from the manifests themselves when it is missing or stale, so this is a convenience; an AGENT that names no agent is a W line.
    if have swarmbox-agents; then
        log "step 6c: swarmbox-agents generate"
        run_logged swarmbox-agents generate; rc=$?
        [ "$rc" = 0 ] || warn "writing the agent registry failed (swarmbox-agents exit $rc); see serve.log"
        if [ -n "${SWARMBOX_AGENT:-}" ] && ! swarmbox-agents resolve "$SWARMBOX_AGENT" >/dev/null 2>&1; then
            warn "AGENT=$SWARMBOX_AGENT is not an agent of this box (no agent/ in its addon); yolo runs $(swarmbox-agents default 2>/dev/null || echo nothing)"
        fi
    fi

    # step 6b [W]: the bus broker, supervised, before step 7 because the prepare.sh of an addon may start subscribers and publishers.
    # It needs only the run folder (step 3): the bus knows nothing about the multiplexer. Nothing of the box depends on it.
    if ! have swarmbox-bus; then
        warn "the bus was not started: swarmbox-bus not found"
    else
        log "step 6b: starting the bus broker supervisor"
        SUP_PIDFILE="$SB_RUN_DIR/bus-supervisor.pid" supervise_one bus "the bus keeps crashing; see bus.log" "$SB_STATE_DIR/bus.log" "swarmbox-bus restart" 8 \
            env "SB_BUS_SOCKET=$SB_BUS_SOCK" swarmbox-bus serve &
        BUSSUP=$!
        wait_for_bus "${SWARMBOX_TEST_BUS_WAIT:-2}" || warn "the bus did not answer on $SB_BUS_SOCK; see bus.log"
    fi

    # step 6d [W]: the host's GPU (docs/gpu.md), before step 8 because the nested Podman service reads the CDI spec and the drop-in
    # that swarmbox-gpu writes. A box without a GPU only has the files of an earlier start removed; each failed part is one W line.
    if have swarmbox-gpu; then
        log "step 6d: swarmbox-gpu setup"
        gpu_out=$(swarmbox-gpu setup 2>&1); rc=$?
        [ -z "$gpu_out" ] || printf '%s\n' "$gpu_out" >> "$SERVE_LOG" 2>/dev/null
        if [ "$rc" != 0 ]; then
            local gwarned=0
            while IFS= read -r gline; do
                case "$gline" in "gpu: ready"*|"gpu: the host gave"*|'') ;; *) warn "$gline"; gwarned=1 ;; esac
            done <<GPUEOF
$gpu_out
GPUEOF
            # a failure that printed nothing to show (or only lines filtered out above) is still one W line, as the other steps
            [ "$gwarned" = 1 ] || warn "setting up the GPU failed (swarmbox-gpu exit $rc); see serve.log"
        fi
    fi

    # step 7 [W]: the MCP configuration (swarmbox-mcp: the box's list, $SB_DATA_DIR/mcp-servers.json), then what every addon prepares
    # (an agent's agent/mcp.sh gives that list to its agent in its own format, its agent/settings.json is seeded, then prepare.sh).
    # When the generator is missing or fails before it wrote anything, an empty valid list is left where there is none.
    log "step 7: swarmbox-mcp generate"
    run_logged swarmbox-mcp generate; rc=$?
    [ "$rc" = 0 ] || warn "generating the MCP configuration failed or was incomplete (swarmbox-mcp exit $rc); see serve.log"
    mcp_file="$SB_DATA_DIR/mcp-servers.json"
    if [ ! -e "$mcp_file" ]; then
        if mkdir -p "$SB_DATA_DIR" 2>/dev/null && printf '{"mcpServers": {}}\n' > "$mcp_file.tmp" && mv -f "$mcp_file.tmp" "$mcp_file"; then
            log "step 7: left an empty mcp-servers.json"
        else
            rm -f "$mcp_file.tmp"
            warn "could not write $mcp_file; the agents get no MCP servers of the box"
        fi
    fi
    log "step 7: swarmbox-addon prepare"
    # prepare prints one "prepare-failed: <addon>: <reason>" line per failing addon; each becomes one W line (health line),
    # and a failure with no such line (the command itself failed) is one generic W line.
    prep_out=$(mktemp "${TMPDIR:-/tmp}/swarmbox-prepare.XXXXXX" 2>/dev/null) || prep_out=/dev/null
    swarmbox-addon prepare > "$prep_out" 2>&1; rc=$?
    [ "$prep_out" = /dev/null ] || cat "$prep_out" >> "$SERVE_LOG" 2>/dev/null
    nfail=0
    if [ "$prep_out" != /dev/null ]; then
        while IFS= read -r pline; do
            case "$pline" in
                "prepare-failed: "*)
                    nfail=$((nfail + 1))
                    warn "preparing ${pline#prepare-failed: } (see serve.log)" ;;
            esac
        done < "$prep_out"
        rm -f "$prep_out"
    fi
    if [ "$rc" != 0 ] && [ "$nfail" = 0 ]; then
        warn "preparing the addons failed (swarmbox-addon prepare exit $rc); see serve.log"
    fi

    # step 8 [W]: start the nested Podman service and check that it answers
    if [ "$no_nested" = 1 ]; then
        warn "nested Podman service not started (SWARMBOX_TEST_NO_NESTED=1)"
        log "step 8: skipped (no nested Podman)"
    elif ! have podman; then
        warn "nested Podman service not started: podman not found"
    else
        # The nested Podman keeps its runtime state in /tmp/storage-run-<uid>, which is in the box's own filesystem, not in a tmpfs. After a
        # host reboot it still holds the old boot ID and Podman refuses to start ("an unhandled reboot has occurred"). Nothing of a previous
        # run is alive when serve starts, so remove it, as the Podman message itself says to do.
        runroot=${SWARMBOX_TEST_PODMAN_RUNROOT:-/tmp/storage-run-$(id -u)}
        # Podman keeps a second runtime folder, the one its own message names ("delete /tmp/podman-run-1000/containers and /tmp/podman-run-1000/libpod/tmp"):
        # with no XDG_RUNTIME_DIR it is /tmp/podman-run-<uid>, and it holds the boot ID too. Both go.
        libpodrun=${SWARMBOX_TEST_PODMAN_LIBPOD_RUN:-/tmp/podman-run-$(id -u)}
        for stale in "$runroot" "$libpodrun"; do
            if [ -e "$stale" ]; then
                rm -rf "$stale" 2>/dev/null && log "step 8: removed the runtime state of the previous run of nested Podman ($stale)"
            fi
        done
        # The box is created without /dev/fuse (the host script passes /dev/net/tun only), so the only overlay that can work is the kernel's own
        # (rootless, kernel 5.13+). But fuse-overlayfs is on the PATH, and Podman falls back to it when its probe of native overlay says "no": that
        # answer is cached in the runtime folder, which is shared by every graph root of this user (one `podman --root /tmp/x ...`, or a run with
        # another HOME, on a file system that cannot do native overlay is enough to cache "no" for the real graph root), and the fallback leaves
        # $graphroot/overlay/.has-mount-program = true, which is never revisited. From then on every run fails with "fuse: device not found".
        # The runtime folder was removed above; this removes the other half of the poison when there is no usable /dev/fuse. With /dev/fuse
        # nothing is touched (a marker there is legitimate).
        if ! fuse_usable; then
            local fuse_marker=${SWARMBOX_TEST_PODMAN_GRAPHROOT:-${XDG_DATA_HOME:-$HOME/.local/share}/containers/storage}/overlay/.has-mount-program
            if [ -f "$fuse_marker" ] && [ "$(cat "$fuse_marker" 2>/dev/null)" = true ]; then
                if rm -f "$fuse_marker" 2>/dev/null; then
                    log "step 8: no usable /dev/fuse: removed the stale marker $fuse_marker (it made Podman use fuse-overlayfs); native overlay is tried again"
                else
                    log "step 8: no usable /dev/fuse and the stale marker $fuse_marker could not be removed"
                fi
            fi
        fi
        # The state folder is in the workspace, and on macOS the workspace is a virtiofs share that cannot hold a unix socket: a stale socket there cannot be
        # seen or removed ("Operation not supported") and Podman cannot bind a new one, so the service never started. When a socket cannot be made in
        # the folder, the service listens on the box's own disk instead (the host reaches no socket through the macOS VM anyway).
        if ! socket_works_in "$SB_STATE_DIR"; then
            SB_PODMAN_SOCK=${SWARMBOX_TEST_FALLBACK_SOCK:-/tmp/swarmbox-podman-$(id -u).sock}
            log "step 8: the state folder cannot hold a unix socket (a shared drive of the host): the nested Podman service uses $SB_PODMAN_SOCK"
            rm -f "$SB_STATE_DIR/podman.sock" 2>/dev/null || true   # a socket left there by an older run; best effort, nothing uses it
        fi
        # Supervised (podman_api, at each start, reads the mode the user chose); `swarmbox-podman api on-demand|always` sends USR1 to the
        # supervisor, which starts it again in the new mode at once.
        SUP_PIDFILE="$SB_RUN_DIR/podman-supervisor.pid" supervise_one podman "the nested Podman service keeps crashing; see podman-service.log" \
            "$SB_STATE_DIR/podman-service.log" "swarmbox-podman api" "" podman_api &
        SVC=$!
        local failed=""
        if ! wait_for_service "${SWARMBOX_TEST_SERVICE_WAIT:-10}"; then
            failed="nested Podman service did not start (no socket at $SB_PODMAN_SOCK); see podman-service.log"
        elif ! timeout 5 podman --url "unix://$SB_PODMAN_SOCK" version > /dev/null 2>&1; then
            failed="nested Podman service did not answer on $SB_PODMAN_SOCK; see podman-service.log"
        fi
        if [ -n "$failed" ]; then
            warn "$failed"
            # one line for one failed step: the supervisor's crash-loop line of these first seconds says the same (a later one stays)
            health_remove_prefix "the nested Podman service keeps crashing"
        fi
    fi

    # step 9 [W]: start the multiplexer daemon (herdr-core)
    if load_mux; then
        mux_serve_init
    else
        warn "multiplexer backend '${SWARMBOX_MUX:-herdr}' could not be loaded; see serve.log"
    fi

    # step 10 [W]: start and supervise the web server (the herdr Web Studio), when the web terminal is on
    if [ "${SWARMBOX_WEB:-1}" = 0 ]; then
        log "step 10: WEB=0, no web terminal and no supervisor"
    else
        log "step 10: starting the web supervisor"
        SUP_PIDFILE="$SB_RUN_DIR/web-supervisor.pid" supervise_one web "web terminal keeps crashing; see web-terminal.log" "$SB_STATE_DIR/web-terminal.log" \
            "swarmbox-web restart" "" swarmbox-web run &
        SUP=$!
    fi

    # step 10b [W]: the engine of the Chat (docs/chat-mode.md), also when the Web Studio does not show its Chat: the core needs it.
    # Its agents belong to processes of their own and outlive its restarts.
    if command -v swarmbox-chat > /dev/null 2>&1; then
        log "step 10b: starting the chat supervisor"
        SUP_PIDFILE="$SB_RUN_DIR/chat-supervisor.pid" supervise_one chat "the chat engine keeps crashing; see chat.log" "$SB_STATE_DIR/chat.log" \
            "swarmbox-chat restart" "" swarmbox-chat run &
        CHATSUP=$!
    fi

    # step 10c [W]: the core of the box (docs/core.md), which every client talks to. It needs neither the web server nor the Chat to be on.
    if command -v swarmbox-core > /dev/null 2>&1; then
        log "step 10c: starting the core supervisor"
        SUP_PIDFILE="$SB_RUN_DIR/core-supervisor.pid" supervise_one core "the core of the box keeps crashing; see core.log" "$SB_STATE_DIR/core.log" \
            "swarmbox-core restart" 3 swarmbox-core run &
        CORESUP=$!
    fi

    # step 10d [W]: the bots of the box (docs/bots.md), for every client. What a bot needs to work (its addon) may come later.
    if command -v swarmbox-bots > /dev/null 2>&1; then
        log "step 10d: starting the bots supervisor"
        SUP_PIDFILE="$SB_RUN_DIR/bots-supervisor.pid" supervise_one bots "the bots service keeps crashing; see bots.log" "$SB_STATE_DIR/bots.log" \
            "swarmbox-bots restart" 3 swarmbox-bots run &
        BOTSUP=$!
    fi

    # step 10e [W]: T3 Code and what joins it to the box (docs/t3.md). It waits until the addon t3 is installed.
    if command -v swarmbox-t3 > /dev/null 2>&1; then
        log "step 10e: starting the T3 supervisor"
        SUP_PIDFILE="$SB_RUN_DIR/t3-supervisor.pid" supervise_one t3 "T3 Code's bridge keeps crashing; see t3.log" "$SB_STATE_DIR/t3.log" \
            "swarmbox-t3 restart" 3 swarmbox-t3 run &
        T3SUP=$!
    fi

    # the log trimmer (not a numbered step: it only keeps the logs from growing for ever)
    log_trimmer &
    JANITOR=$!

    # step 11 [W]: the record of step 12 (<run>/addons.json, every addon of WITH queued), then the readiness marker (ok, or warnings=<n>).
    # The record comes first, so a program that sees `ready` always finds it (docs/design.md, "Step 12 and its record").
    local -a with=()
    local t addons_rec=$SB_RUN_DIR/addons.json
    IFS=', ' read -r -a with <<< "${SWARMBOX_WITH:-}"
    if command -v swarmbox-addon > /dev/null 2>&1; then
        swarmbox-addon startup --plan --status "$addons_rec" "${with[@]}" >> "$SERVE_LOG" 2>&1 \
            || log "WARNING: could not write the addons record $addons_rec"
    fi
    local marker=ok
    [ "$WARNINGS" -eq 0 ] || marker="warnings=$WARNINGS"
    log "step 11: ready ($marker); pid $$"   # logged first: the marker is what other programs wait for
    if ! { printf '%s\n' "$marker" > "$SB_RUN_DIR/ready.tmp" && mv -f "$SB_RUN_DIR/ready.tmp" "$SB_RUN_DIR/ready"; }; then
        warn "could not write the readiness marker $SB_RUN_DIR/ready"
    fi

    # step 12 [W]: in the background, output to serve.log, progress in the record: `swarmbox-addon startup` runs `sync` first, which
    # brings every installed pinned addon to the version this image names (after `swarmbox update`: its data kept, the old version
    # deleted, then its service started; step 7 left it alone until then), then installs the addons of WITH together (those in the
    # host's addon cache at once, those it downloads in at most addons.downloads slots), and marks the record done
    log "step 12: updating the pinned addons to this image${with[*]:+, then installing ${with[*]}}, then the ones that follow the newest release, in the background ($addons_rec)"
    (
        command -v swarmbox-addon > /dev/null 2>&1 || exit 0
        local out
        out=$(swarmbox-addon startup --status "$addons_rec" "${with[@]}" 2>> "$SERVE_LOG")
        while IFS= read -r t; do
            case "$t" in
                sync-failed)
                    health_add "updating an addon to the version of this image failed (it keeps its old version; swarmbox addon doctor); see serve.log"
                    log "WARNING: swarmbox-addon sync failed" ;;
                "failed "*)
                    health_add "installing ${t#failed } failed (the next call of it retries); see serve.log"
                    log "WARNING: installing ${t#failed } failed" ;;
            esac
        done <<< "$out"
        log "step 12: done (swarmbox addon status)"
        # the addons that follow the newest release (VERSION=latest, with a newest.sh) are brought to it now and then once a day (addons.auto_update=0:
        # never): `swarmbox-addon refresh` asks each one's newest.sh, installs a newer release beside the one in use and swaps it in;
        # afterwards, `swarmbox-disk clean safe` runs Tier 1 non-destructive hygiene (old Claude Code versions and dangling nested Podman images),
        # never in the first pass: at boot the user's first pulls and builds start, and an agent addon's own prepare.sh already trims its old versions
        local next what name from to disk_out disk_pass=0
        trap 'kill "$!" 2>/dev/null; exit 0' TERM
        while :; do
            next=$(( $(date +%s) + ${SWARMBOX_TEST_REFRESH_EVERY:-86400} ))
            if [ "${SWARMBOX_ADDONS_AUTO_UPDATE:-1}" != 0 ]; then
                out=$(swarmbox-addon refresh 2>> "$SERVE_LOG")
                while read -r what name from to; do
                    [ -n "$name" ] || continue
                    # one health line per addon, gone again after an update that works
                    health_remove "updating $name to its newest release failed (it keeps the version it has); see serve.log"
                    case "$what" in
                        updated) log "addons: $name updated from $from to $to, its newest release" ;;
                        failed)
                            health_add "updating $name to its newest release failed (it keeps the version it has); see serve.log"
                            log "WARNING: updating $name to its newest release failed" ;;
                    esac
                done <<< "$out"
            fi
            disk_pass=$((disk_pass + 1))
            if [ "$disk_pass" -gt 1 ] && command -v swarmbox-disk > /dev/null 2>&1; then
                disk_out=$(swarmbox-disk clean safe 2>&1 || true)
                case "$disk_out" in
                    ""|*"freed 0 B"*) ;;
                    *) log "disk: $disk_out" ;;
                esac
            fi
            # by the wall clock, an hour at a time: a box suspended for a night refreshes soon after it wakes
            while [ "$(date +%s)" -lt "$next" ]; do
                sleep "${SWARMBOX_TEST_REFRESH_TICK:-3600}" &
                wait $!
            done
        done
    ) &
    INST=$!

    # Block on a background sleep, so that a signal handler runs at once (a foreground sleep would delay it).
    while :; do
        sleep infinity &
        wait $!
    done
}

# ---------------------------------------------------------------------------------------------------------------------

# forward <program> [args...]: replace this process with a program of the image (an exec: the exit status and the signals are
# the program's own). A missing program is 127, named, so a build that lacks it fails loudly.
forward() {
    local prog=$1
    shift
    if ! command -v "$prog" > /dev/null 2>&1; then
        echo "swarmbox-entrypoint: $prog not found on PATH" >&2
        exit 127
    fi
    exec "$prog" "$@"
}

# host-helper: the helper archive as a tar archive on stdout, nothing else on stdout. `swarmbox setup` and `swarmbox update`
# save it to a file and unpack it on the host; owner 0 and the file modes are kept, so `swarmbox-host` stays executable.
host_helper() {
    local dir=${SWARMBOX_TEST_HOST_DIR:-/usr/local/share/swarmbox/host}
    if [ $# -ne 0 ]; then
        echo "usage: swarmbox-entrypoint host-helper" >&2
        exit 64
    fi
    if [ ! -d "$dir" ]; then
        echo "swarmbox-entrypoint host-helper: the helper folder $dir does not exist in this image" >&2
        exit 1
    fi
    exec tar --owner=0 --group=0 --numeric-owner -C "$dir" -cf - .
}

case "${1:-}" in
    serve)
        serve
        ;;
    attach|install|pubkey|addon|bus|tabs|pins|worktree|state|doctor|usage|power|mcp|disk)
        sub=$1
        shift
        case "$sub" in
            attach) forward swarmbox-attach "$@" ;;
            install) forward swarmbox-install "$@" ;;
            pubkey) forward swarmbox-pubkey "$@" ;;
            addon) forward swarmbox-addon "$@" ;;
            bus) forward swarmbox-bus "$@" ;;
            tabs) forward swarmbox-tabs "$@" ;;
            pins) forward swarmbox-pins "$@" ;;
            worktree) forward swarmbox-worktree "$@" ;;
            state) forward swarmbox-state "$@" ;;
            doctor) forward swarmbox-doctor "$@" ;;
            usage) forward swarmbox-usage "$@" ;;
            mcp) forward swarmbox-mcp "$@" ;;
            power) forward swarmbox-power "$@" ;;
            disk) forward swarmbox-disk "$@" ;;
        esac
        ;;
    host-helper)
        shift
        host_helper "$@"
        ;;
    "")
        echo "swarmbox-entrypoint: no command given" >&2
        exit 64
        ;;
    *)
        exec "$@"
        ;;
esac
