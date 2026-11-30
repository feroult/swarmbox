# SwarmBox stack hook for commands run without a terminal. Installed as /usr/local/lib/swarmbox/stack-env.sh.
#
# bashrc.sh exports BASH_ENV pointing here once stacks are set up, so every non-interactive bash an agent starts (its
# tool calls are `bash -c ...`) loads the environment of the project it runs in, as an interactive shell does with the
# direnv prompt hook. Design: docs/stacks-design.md, section 5.
#
# Rules, each one a test in tests/fast/test_stack_hook.py:
#   - re-entry is refused: direnv evaluates .envrc with bash, which would read BASH_ENV again, then run direnv again,
#     without end (a fork bomb that took a whole WSL2 VM down during the spike). _SB_STACK_IN guards it, and direnv
#     itself is run with BASH_ENV empty;
#   - interactive shells are left to the prompt hook;
#   - no .envrc between $PWD and / : nothing runs but a few tests of the shell (no process);
#   - direnv decides what loads: an .envrc that was not allowed (`swarmbox-stack trust`) loads nothing;
#   - a fresh environment (no DIRENV_DIR inherited) is served from a cache keyed by the project folder, PATH and the
#     size and time of the files the environment is built from, so a command pays a few milliseconds, not a direnv
#     evaluation (about 130 ms in the spike). An inherited DIRENV_DIR means the caller already loaded something: then
#     direnv is asked directly, without the cache, because its answer depends on what was inherited.
#
# POSIX-ish bash; sourced, so everything is cleaned up and `return` is used, never `exit`.

[ -z "${_SB_STACK_IN:-}" ] || return 0
case $- in *i*) return 0 ;; esac
command -v direnv >/dev/null 2>&1 || return 0

# the nearest folder with an .envrc, from $PWD up to / (an empty _sb_d means none)
_sb_d=${PWD%/}
while :; do
    if [ -e "$_sb_d/.envrc" ]; then _sb_d=${_sb_d:-/}; break; fi
    if [ -z "$_sb_d" ]; then break; fi
    _sb_d=${_sb_d%/*}
done
if [ -z "$_sb_d" ]; then
    # outside every project: unload what the caller may have inherited from one, else nothing to do
    [ -z "${DIRENV_DIR:-}" ] || eval "$(_SB_STACK_IN=1 BASH_ENV='' DIRENV_LOG_FORMAT='' direnv export bash </dev/null 2>/dev/null)"
    unset _sb_d
    return 0
fi

if [ -n "${DIRENV_DIR:-}" ]; then
    eval "$(_SB_STACK_IN=1 BASH_ENV='' DIRENV_LOG_FORMAT='' direnv export bash </dev/null 2>/dev/null)"
    unset _sb_d
    return 0
fi

_sb_c=${XDG_CACHE_HOME:-$HOME/.cache}/swarmbox/stack-env
_sb_k=$({ printf '%s\n%s\n' "$_sb_d" "$PATH"
          cd "$_sb_d" 2>/dev/null && stat -c '%n %s %Y' .envrc devenv.nix devenv.yaml devenv.lock devenv.local.nix .env 2>/dev/null
          stat -c '%s %Y' "${XDG_DATA_HOME:-$HOME/.local/share}/direnv/allow" 2>/dev/null; } | cksum)
_sb_f=$_sb_c/${_sb_k%% *}-${_sb_k##* }.sh
if [ ! -r "$_sb_f" ]; then
    _sb_o=$(_SB_STACK_IN=1 BASH_ENV='' DIRENV_LOG_FORMAT='' direnv export bash </dev/null 2>/dev/null) && [ -n "$_sb_o" ] && {
        mkdir -p "$_sb_c" 2>/dev/null && printf '%s\n' "$_sb_o" > "$_sb_f.$$" 2>/dev/null && mv -f "$_sb_f.$$" "$_sb_f" 2>/dev/null
    }
    eval "${_sb_o:-}"
    unset _sb_o
else
    # shellcheck source=/dev/null
    . "$_sb_f"
fi
unset _sb_d _sb_c _sb_k _sb_f
