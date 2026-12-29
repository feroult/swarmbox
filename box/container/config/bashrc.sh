# SwarmBox shell fragment. Installed as /etc/swarmbox/bashrc.sh and sourced from the
# image's /etc/bash.bashrc; `swarmbox-attach` also sources it directly for a command run without a terminal.
#
# It gives every shell: the Python venv, the PATH additions of the addons, the colored ls and grep aliases, the
# `shell.sh` of every addon, a function per agent of the registry (auto-approve, the box's MCP servers) and the `yolo` function, and, in an
# interactive shell only, the startup-health lines and the Starship prompt. Nothing here
# regenerates a file: that is `serve`'s job.
#
# bash only (arrays and here-strings; bash 3.2 semantics are kept). Sourcing twice is harmless.
# Test-only variables (the paths the design fixes): SWARMBOX_DIRS_SH, SWARMBOX_IMAGE_ADDONS_DIR, SWARMBOX_IMAGE_SHIMS_DIR,
# SWARMBOX_STARSHIP_INIT, SWARMBOX_VENV.

# An interactive shell is unchanged; a command run without a terminal (SWARMBOX_CMD=1) gets the aliases, the functions of the addons and the PATH
# and nothing else; any other shell (scripts, `bash -c`) is left alone.
case $- in *i*) ;; *) [ -n "${SWARMBOX_CMD:-}" ] || return 0 ;; esac

# shellcheck source=/dev/null
. "${SWARMBOX_DIRS_SH:-/usr/local/lib/swarmbox/dirs.sh}" 2>/dev/null || {
    SB_CONFIG_DIR=${XDG_CONFIG_HOME:-$HOME/.config}/swarmbox
    SB_DATA_DIR=${XDG_DATA_HOME:-$HOME/.local/share}/swarmbox
    SB_STATE_DIR=${XDG_STATE_HOME:-$HOME/.local/state}/swarmbox
    SB_ADDONS_DIR=$SB_DATA_DIR/addons
    SB_SHIMS_DIR=$SB_DATA_DIR/shims
    SB_HEALTH_FILE=$SB_STATE_DIR/health
}
# the settings chosen in the box (Settings of the Web Studio) over the host's: AGENT, YOLO, TZ, BROWSER_URL... for this shell and its agents
# shellcheck source=/dev/null
[ -r "$SB_CONFIG_DIR/settings.env" ] && . "$SB_CONFIG_DIR/settings.env"
_sb_image_addons=${SWARMBOX_IMAGE_ADDONS_DIR:-/usr/local/lib/swarmbox/addons}
_sb_image_shims=${SWARMBOX_IMAGE_SHIMS_DIR:-/usr/local/lib/swarmbox/shims}

# --- Python virtual environment (before the PATH additions, so the shims still come first) ---
_sb_venv=${SWARMBOX_VENV:-/opt/flow}
if [ -z "${VIRTUAL_ENV:-}" ] && [ -r "$_sb_venv/bin/activate" ]; then
    # shellcheck source=/dev/null
    . "$_sb_venv/bin/activate"
fi
unset _sb_venv

# --- PATH: user shims, image shims, the addons' current/bin, ~/.local/bin, the box's packages, then what was there ---
_sb_path_add() {
    case ":$PATH:" in *":$1:"*) ;; *) PATH="$1:$PATH" ;; esac
}
# the packages of the whole box (`swarmbox package add`, Settings › Packages): always on PATH, so one installed after this shell
# started is found too (after `hash -r`); a project's own environment still comes first in its folder
_sb_path_add "${SWARMBOX_STACK_GLOBAL:-/nix/var/swarmbox/global}/bin"
# the stack programs (Nix, devenv, direnv) once `swarmbox stack setup` made their profile; just above the packages
_sb_stack_profile=${SWARMBOX_STACK_PROFILE:-/nix/var/swarmbox/profile}
[ -d "$_sb_stack_profile/bin" ] && _sb_path_add "$_sb_stack_profile/bin"
_sb_path_add "$HOME/.local/bin"
for _sb_d in "$SB_ADDONS_DIR"/*/current/bin; do
    [ -d "$_sb_d" ] && ! compgen -G "$_sb_d/swarmbox-*" > /dev/null && _sb_path_add "$_sb_d"
done
_sb_path_add "$_sb_image_shims"
_sb_path_add "$SB_SHIMS_DIR"
# the box's own programs, which a process of the box that opened this shell may have on its PATH: here they are only for this file, below
_sb_programs=${SWARMBOX_BIN_DIR:-/usr/local/lib/swarmbox/bin}
PATH=:$PATH: PATH=${PATH//":$_sb_programs:"/:} PATH=${PATH#:} PATH=${PATH%:}
export PATH
unset _sb_d
unset -f _sb_path_add

# --- colors and small helpers (moved from the image's bashrc echo lines) ---
# The purple glow of the box, in 256-colour numbers (not the 16 colours of the terminal, which every scheme paints its own way): folders
# bold violet, links lavender, programs green, the special files amber and fuchsia, the dangerous ones on a dark red or amber background.
export LS_COLORS='rs=0:di=1;38;5;141:ln=38;5;183:mh=00:pi=38;5;179:so=1;38;5;176:do=1;38;5;176:bd=38;5;179;48;5;236:cd=38;5;179;48;5;236:or=1;38;5;203;48;5;236:mi=00:su=1;38;5;255;48;5;88:sg=1;38;5;16;48;5;179:ca=1;38;5;16;48;5;203:tw=1;38;5;141;48;5;236:ow=38;5;141;48;5;236:st=1;38;5;255;48;5;54:ex=1;38;5;78:'
# grep: the match in bold lavender, the file names violet, the line numbers and the separators gray
export GREP_COLORS='mt=1;38;5;183:fn=38;5;141:ln=38;5;243:bn=38;5;243:se=38;5;240'
alias ls='ls --color=auto'
alias ll='ls -alF --color=auto'
alias la='ls -A --color=auto'
alias l='ls -CF --color=auto'
alias grep='grep --color=auto'
alias fgrep='fgrep --color=auto'
alias egrep='egrep --color=auto'

# --- Worktree collision guard for manual agent launches in interactive shells ---
# Checks whether another live agent tab occupies the current Git working tree before an agent starts
# interactively (the agent functions call it). Honors the setting `worktrees.when` (ask|auto|off) and stays
# silent in non-TTY scripts, for --help and --version, and when launched via Web Studio
# (SWARMBOX_WORKTREE_GUARD=0, where the gateway popover already ran the guard). An agent's one-shot
# form (its PRINT_FLAGS, such as -p) never calls it.
_sb_worktree_guard() {
    [ -t 0 ] && [ -t 1 ] || return 0
    [ "${SWARMBOX_WORKTREE_GUARD:-1}" != 0 ] || return 0
    [ -z "${SWARMBOX_CMD:-}" ] || return 0
    local _sb_ag=$1
    shift || true
    local _sb_a
    for _sb_a in "$@"; do
        case "$_sb_a" in
            -h|--help|-v|--version) return 0 ;;
        esac
    done
    local PATH=$PATH:$_sb_programs _sb_wt_bin=${SWARMBOX_TEST_WORKTREE_BIN:-swarmbox-worktree}
    command -v "$_sb_wt_bin" > /dev/null 2>&1 || return 0
    local _sb_wt_dir _sb_rc
    _sb_wt_dir=$("$_sb_wt_bin" guard --shell --agent "$_sb_ag" --exclude "${HC_TERMINAL_ID:-}" "$PWD")
    _sb_rc=$?
    if [ "$_sb_rc" -eq 130 ]; then
        return 130
    fi
    if [ "$_sb_rc" -eq 0 ] && [ -n "$_sb_wt_dir" ] && [ -d "$_sb_wt_dir" ]; then
        cd "$_sb_wt_dir" || return 1
    fi
    return 0
}

# --- The addons ---
# The shell.sh of every addon is sourced: what an addon wants in the shell (OpenCode's environment, an agent
# function that the registry's cannot express) is in its own file; this fragment reads no manifest. The user level (<config>/addons) wins over the
# image level for the same name. A failing file does not stop the shell.
_sb_seen=" "
for _sb_base in "$SB_CONFIG_DIR/addons" "$_sb_image_addons"; do
    for _sb_d in "$_sb_base"/*/; do
        [ -d "$_sb_d" ] || continue
        _sb_d=${_sb_d%/}
        _sb_name=${_sb_d##*/}
        case "$_sb_seen" in *" $_sb_name "*) continue ;; esac
        _sb_seen="$_sb_seen$_sb_name "
        [ -r "$_sb_d/shell.sh" ] || continue
        # shellcheck source=/dev/null
        . "$_sb_d/shell.sh" </dev/null 2>/dev/null || true
    done
done
unset _sb_seen _sb_base _sb_d _sb_name

# --- The agents ---
# One function per agent of the registry (swarmbox-agents sh: the agent/agent.conf of every agent addon), unless its addon has a
# shell.sh of its own (sourced above). Each starts its agent in auto-approve mode with the box's MCP servers; SWARMBOX_YOLO=0 (the host's
# YOLO setting) turns auto-approve off. SWARMBOX_AGENTS_BIN (tests) replaces the registry command.
_sb_registry() ( PATH=$PATH:$_sb_programs; exec "${SWARMBOX_AGENTS_BIN:-swarmbox-agents}" "$@" 2>/dev/null </dev/null )
eval "$(_sb_registry sh)" || true

# yolo: run the default agent of the box, the one the agent registry names (swarmbox-agents default: AGENT if it names an agent, else
# the first agent of WITH, else the first installed agent). The agent's own function starts it in auto-approve mode; yolo asks for that
# mode even when SWARMBOX_YOLO=0. SWARMBOX_AGENTS_BIN (tests) replaces the registry command.
yolo() {
    local _sb_agent=""
    if [ "${SWARMBOX_AGENT:-}" = yolo ]; then
        echo "yolo: the default agent cannot be 'yolo'. Set an agent on the host (swarmbox config set AGENT claude, then swarmbox reset)." >&2
        return 1
    fi
    _sb_agent=$(_sb_registry default --cmd)
    if [ -z "$_sb_agent" ]; then
        if [ -n "${SWARMBOX_AGENT:-}" ]; then
            echo "yolo: the default agent '$SWARMBOX_AGENT' is not an agent of this box, and no other agent is installed. Set the agent on the host (swarmbox config set AGENT claude, then swarmbox reset)." >&2
            return 127
        fi
        echo "yolo: this box has no default agent. Set one on the host (swarmbox config set AGENT claude, then swarmbox reset) or install with --default claude." >&2
        return 1
    fi
    if ! command -v "$_sb_agent" > /dev/null 2>&1; then
        echo "yolo: the default agent '$_sb_agent' is not a command in this box. Set the agent on the host (swarmbox config set AGENT claude, then swarmbox reset)." >&2
        return 127
    fi
    SWARMBOX_YOLO=1 "$_sb_agent" "$@"
}

# --- Stacks (docs/stacks-design.md, section 7) ---
# Once the stack profile exists: every bash without a terminal (an agent's tool call) loads the environment of the folder it starts in
# through BASH_ENV, and an interactive shell gets direnv's prompt hook, run once at once so `bash -ic` and a shell opened in a project
# have the project's programs before any prompt. SWARMBOX_STACK_HOOK (tests) replaces the hook's path.
_sb_stack_hook=${SWARMBOX_STACK_HOOK:-/usr/local/lib/swarmbox/stack-env.sh}
if [ -x "$_sb_stack_profile/bin/direnv" ] && [ -r "$_sb_stack_hook" ]; then
    export BASH_ENV="$_sb_stack_hook"
    case $- in
        *i*)
            if [ -z "${_sb_stack_hooked:-}" ]; then
                _sb_stack_hooked=1
                eval "$("$_sb_stack_profile/bin/direnv" hook bash 2>/dev/null)" || true
                if declare -F _direnv_hook > /dev/null 2>&1; then
                    # A first load in a folder (a new worktree) evaluates devenv.nix: seconds of a blank terminal before the agent
                    # appears. On a terminal, inside a project, a load still running after 1 s shows a line that counts the
                    # seconds and is erased when the load ends. In a tab of the box (HC_TERMINAL_ID) it first leaves a mark,
                    # $SB_RUN_DIR/stack-loading/<tab> (project TAB start; SWARMBOX_STACK_LOADING_DIR in tests), so the Web Studio covers the terminal with its own loader
                    # meanwhile, and the line starts 2 s later (SWARMBOX_STACK_LINE_DELAY), under that loader: the Studio goes straight to
                    # its loader, and a view without one (an attach) still gets the line. The spinner runs in $(...) so the shell announces no job.
                    _sb_spin=; _sb_mark=
                    _sb_d=${PWD%/}
                    while [ -n "$_sb_d" ] && [ ! -e "$_sb_d/.envrc" ]; do _sb_d=${_sb_d%/*}; done
                    if [ -n "$_sb_d" ] && [ -t 2 ] && [ -z "${SWARMBOX_STACK_NO_SPINNER:-}" ]; then
                        case "${HC_TERMINAL_ID:-}" in
                            ""|*[!A-Za-z0-9_.:@-]*) ;;
                            *) _sb_mark=${SWARMBOX_STACK_LOADING_DIR:-${SB_RUN_DIR:-/tmp/swarmbox}/stack-loading}/$HC_TERMINAL_ID ;;
                        esac
                        _sb_spin=$( {
                            trap '[ -n "$_sb_on" ] && printf "\r\033[K" >&2; [ -z "$_sb_mark" ] || rm -f "$_sb_mark"; exit 0' TERM HUP INT
                            _sb_on=; _sb_i=0; _sb_f="|/-\\"
                            sleep "${SWARMBOX_STACK_SPINNER_DELAY:-1}" & wait
                            if [ -n "$_sb_mark" ] && mkdir -p "${_sb_mark%/*}" 2>/dev/null; then
                                printf '%s\t%s\n' "${_sb_d##*/}" "$(date +%s)" > "$_sb_mark.$$" 2>/dev/null && mv -f "$_sb_mark.$$" "$_sb_mark" 2>/dev/null
                                # the Studio sees the mark at its next poll (0.6 s): the line waits longer, so it never shows before the loader
                                sleep "${SWARMBOX_STACK_LINE_DELAY:-2}" & wait
                            fi
                            while :; do
                                _sb_on=1
                                printf '\r\033[K%s Loading the environment of %s (devenv)... %ss' \
                                    "${_sb_f:_sb_i%4:1}" "${_sb_d##*/}/" "$(( _sb_i / 4 + 1 ))" >&2
                                _sb_i=$(( _sb_i + 1 ))
                                sleep 0.25 & wait
                            done
                        } < /dev/null > /dev/null & echo $! )
                    fi
                    _direnv_hook 2>/dev/null
                    if [ -n "$_sb_spin" ]; then
                        kill "$_sb_spin" 2>/dev/null
                        # the spinner erases its line and its mark on TERM; wait for it so the agent's first output does not race it.
                        # A zombie has ended (its parent is a subreaper that has not collected it yet): no need to wait for it.
                        _sb_i=0
                        while kill -0 "$_sb_spin" 2>/dev/null && [ "$_sb_i" -lt 50 ]; do
                            _sb_st=; { read -r _sb_st < "/proc/$_sb_spin/stat"; } 2>/dev/null
                            _sb_st=${_sb_st##*) }
                            [ "${_sb_st%% *}" != Z ] || break
                            sleep 0.02; _sb_i=$(( _sb_i + 1 ))
                        done
                        [ -z "$_sb_mark" ] || rm -f "$_sb_mark" "$_sb_mark".* 2>/dev/null
                    fi
                    unset _sb_spin _sb_d _sb_i _sb_mark _sb_st
                fi
            fi
            ;;
    esac
fi
unset _sb_stack_hook _sb_stack_profile

# --- Interactive only: startup-health warnings, then the Starship prompt ---
# Not for a shell started with -c (the command window of `swarmbox <command>` runs `bash -ic`).
# Once per shell: a second sourcing prints nothing.
if [ -z "${SWARMBOX_CMD:-}" ] && [ -z "${BASH_EXECUTION_STRING:-}" ] && [ -z "${_sb_fragment_done:-}" ]; then
    _sb_fragment_done=1
    # Lines of <state>/health (written by `serve` and by the host helper, including the stale-image line), one per
    # failed step or warning. Control characters are dropped so a line cannot repaint the terminal.
    if [ -s "$SB_HEALTH_FILE" ]; then
        while IFS= read -r _sb_line || [ -n "$_sb_line" ]; do
            _sb_line=${_sb_line//[[:cntrl:]]/}
            [ -n "$_sb_line" ] && printf '  \033[0;33m!\033[0m %s\n' "$_sb_line"
        done < "$SB_HEALTH_FILE"
    fi
    unset _sb_line
    # History written at every prompt, not only when the shell exits: a `swarmbox reset` (or a closed tab) kills the shell
    # without its exit, and bash would lose the session's commands. Shells append instead of overwriting each other, and keep
    # more than bash's 500 lines. ~/.bashrc runs after this fragment, so its own HIST* settings win. The hook keeps $? for
    # the prompt (Starship and direnv read it).
    shopt -s histappend
    HISTSIZE=10000
    HISTFILESIZE=100000
    _sb_history_sync() { local _sb_rc=$?; history -a; return "$_sb_rc"; }
    PROMPT_COMMAND="_sb_history_sync${PROMPT_COMMAND:+;$PROMPT_COMMAND}"
    # Starship redefines PS1, so it comes last.
    _sb_starship=${SWARMBOX_STARSHIP_INIT:-/etc/swarmbox/scripts/starship-init.sh}
    # shellcheck source=/dev/null
    [ -r "$_sb_starship" ] && . "$_sb_starship"
    unset _sb_starship
fi
unset _sb_image_addons _sb_image_shims
