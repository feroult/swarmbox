# Sourced from /etc/bash.bashrc (the last thing it does): turns the Starship prompt on in interactive bash.
#
#  - SwarmBox ships its own prompt config (/etc/swarmbox/starship.toml, a palette unlike a typical personal one).
#    Your own ~/.config/starship.toml, if it exists, is used instead; so is an STARSHIP_CONFIG you already set.
#  - Opt out with SWARMBOX_STARSHIP=0 (plain bash prompt).

case $- in *i*) ;; *) return 0 ;; esac
[ "${SWARMBOX_STARSHIP:-1}" = "0" ] && return 0
command -v starship >/dev/null 2>&1 || return 0

if [ -z "${STARSHIP_CONFIG:-}" ] && [ ! -f "$HOME/.config/starship.toml" ]; then
    export STARSHIP_CONFIG=/etc/swarmbox/starship.toml
fi
eval "$(starship init bash)"

# A blank line between the output of a command and the next prompt, but none at the top of a new or cleared terminal.
# Only with the prompt of SwarmBox: a config of yours has its own add_newline.
if [ "${STARSHIP_CONFIG:-}" = /etc/swarmbox/starship.toml ]; then
    _sb_prompt_gap() { [ -z "${_sb_prompt_drawn:-}" ] || echo; _sb_prompt_drawn=1; }
    starship_precmd_user_func=_sb_prompt_gap
    clear() { command clear "$@" && _sb_prompt_drawn=; }
fi
