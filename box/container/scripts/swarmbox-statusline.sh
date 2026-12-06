#!/bin/bash
# swarmbox-statusline: one status line, one line, for every agent that runs a command for it (Claude Code, Antigravity CLI). The agent
# hands it a JSON document on standard input and prints what it prints under the input. Set it with
#   "statusLine": {"type": "command", "command": "swarmbox-statusline"}
# in ~/.claude/settings.json or ~/.gemini/antigravity-cli/settings.json (the addons seed it once).
#
#   …/a/swarmbox  main !  Sonnet 5.5  34%  5h 71%
#
# The directory (the last two folders, "~" for the home), the branch with "!" when a tracked file has changes, the model, how full the
# context is, and a usage limit only once it reaches 70%. It reads both inputs: Claude Code's (model.display_name, context_window,
# rate_limits) and the Antigravity CLI's (model as a string or an object, quota with remaining_fraction, terminal_width).
#
# The colors are the 16 of the terminal (blue, magenta, yellow, red), never fixed numbers, so the line follows the theme of the Web
# Studio or of any terminal: the context and the limits turn yellow from 70% and red from 90%. NO_COLOR turns them off.
#
# Always one line: when the width is known (COLUMNS, else the terminal_width of the input) it drops the limits, then the model, then
# the branch. It never fails the line: without jq, with input that is not JSON, or in a directory git cannot read, it prints what it
# can, or nothing, and exits 0. It takes no arguments: --help prints what it is, any other argument is a usage error (exit 2).

case ${1:-} in
    '') ;;
    -h | --help | help)
        echo "usage: <agent's status JSON> | swarmbox-statusline"
        echo "  the one-line status of an agent (directory, branch, model, context, usage limits), for the statusLine setting of"
        echo "  Claude Code and the Antigravity CLI; it reads the JSON the agent gives on standard input and takes no arguments"
        exit 0 ;;
    *) printf 'swarmbox-statusline: takes no arguments (got %s)\ntry: swarmbox-statusline --help\n' "$1" >&2; exit 2 ;;
esac

LC_ALL=C.UTF-8
export LC_ALL

command -v jq > /dev/null 2>&1 || exit 0
input=$(cat)
[ -n "$input" ] || exit 0

# one jq call; the fields are joined with the unit separator, which is not blank to `read`, so an empty field stays empty.
# limits: "label percent" pairs joined by commas, only the ones at 70% or more, the 5h first
IFS=$'\037' read -r dir vbranch vdirty model ctx limits twidth sid tpath product < <(
    printf '%s' "$input" | jq -r '
        def pct: if type == "number" then floor | if . < 0 then 0 elif . > 100 then 100 else . end else empty end;
        def lname($k; $sec):
            ($k | ascii_downcase) as $l |
            if ($l | test("5h|five")) then "5h"
            elif ($l | test("week|7d|seven")) then "7d"
            elif ($l | test("day|daily|24h|1d")) then "1d"
            elif ($sec | type) == "number" and $sec > 86400 then "7d"
            elif ($sec | type) == "number" and $sec > 0 and $sec <= 21600 then "5h"
            else ($k | .[0:8]) end;
        def rank: if .l == "5h" then 0 elif .l == "1d" then 1 elif .l == "7d" then 2 else 3 end;
        (
            [ (.rate_limits // {} | if type == "object" then to_entries[] else empty end
                | select((.value | type) == "object") | {l: lname(.key; null), u: (.value.used_percentage | pct)}),
              (.quota // {} | if type == "object" then to_entries[] else empty end
                | select((.value | type) == "object" and .value.disabled != true and (.value.remaining_fraction | type) == "number")
                | {l: lname(.key; .value.reset_in_seconds), u: ((1 - .value.remaining_fraction) * 100 | pct)})
            ]
            | group_by(.l) | map({l: .[0].l, u: (map(.u) | max)}) | map(select(.u >= 70)) | sort_by(rank)
            | map("\(.l) \(.u)") | join(",")
        ) as $limits |
        [ (.workspace.current_dir // .workspace.project_dir // .cwd // ""),
          (.vcs.branch // ""),
          (if .vcs.dirty == true then "1" else "" end),
          (if (.model | type) == "string" then .model
           elif (.model | type) == "object" then (.model.display_name // .model.label // .model.name // .model.id // "")
           else "" end),
          (.context_window.used_percentage | pct // ""),
          $limits,
          (if (.terminal_width | type) == "number" and .terminal_width > 0 then (.terminal_width | floor) else "" end),
          (if (.session_id | type) == "string" then .session_id
           elif (.conversation_id | type) == "string" then .conversation_id
           else "" end),
          (if (.transcript_path | type) == "string" then .transcript_path else "" end),
          (if (.product | type) == "string" then .product else "" end)
        ] | map(tostring) | join("\u001f")' 2> /dev/null
) || exit 0
[ -n "$dir" ] || dir=$PWD

# The Antigravity CLI (1.5.25) reports its transcript under ~/.gemini/antigravity/brain/ but writes it under ~/.gemini/antigravity-cli/brain/: when the
# path it gives is not there and that one is, the binding names that one (the stuck detector and the sysop read the transcript's time)
if [ -n "${tpath:-}" ] && [ ! -e "$tpath" ] && [[ $tpath == */.gemini/antigravity/brain/* ]]; then
    _sb_alt="${tpath/\/.gemini\/antigravity\/brain\//\/.gemini\/antigravity-cli\/brain\/}"
    [ -e "$_sb_alt" ] && tpath=$_sb_alt
fi

# L1 session binding: record <SB_RUN_DIR>/tabs/<tab>.session.json when the session or its transcript path changes (best effort, never
# fails the line)
if [ -n "${HC_TERMINAL_ID:-}" ] && [ -n "${sid:-}" ] && [[ $HC_TERMINAL_ID =~ ^[A-Za-z0-9_.:@-]{1,64}$ ]]; then
    _sb_tabs_dir="${SB_RUN_DIR:-/tmp/swarmbox}/tabs"
    _sb_sess_file="${_sb_tabs_dir}/${HC_TERMINAL_ID}.session.json"
    _sb_prev_sid=""
    _sb_prev_tp=""
    if [ -r "$_sb_sess_file" ]; then
        IFS=$'\037' read -r _sb_prev_sid _sb_prev_tp < <(jq -r '[(.session_id // ""), (.transcript_path // "")] | map(tostring) | join("\u001f")' \
            "$_sb_sess_file" 2> /dev/null) || true
    fi
    if [ "$_sb_prev_sid" != "$sid" ] || [ "$_sb_prev_tp" != "$tpath" ]; then
        (
            umask 077
            mkdir -p "$_sb_tabs_dir" 2> /dev/null || exit 0
            _sb_tmp="${_sb_sess_file}.tmp.$$"
            jq -nc --arg tab "$HC_TERMINAL_ID" --arg sid "$sid" --arg tp "$tpath" --arg cwd "$dir" --arg ag "$product" \
                '{tab:$tab, session_id:$sid, transcript_path:$tp, cwd:$cwd, agent:$ag, updated_at:(now | floor)}' \
                > "$_sb_tmp" 2> /dev/null && mv -f "$_sb_tmp" "$_sb_sess_file" 2> /dev/null || rm -f "$_sb_tmp" 2> /dev/null
        ) 2> /dev/null || true
    fi
fi

# the colors: the terminal's own, so they follow its theme
if [ -n "${NO_COLOR:-}" ]; then
    c_dir=''; c_branch=''; c_warn=''; c_alert=''; c_off=''
else
    esc=$'\033'
    c_dir="${esc}[34m"; c_branch="${esc}[35m"; c_warn="${esc}[33m"; c_alert="${esc}[31m"; c_off="${esc}[0m"
fi

# level PERCENT -> REPLY: no color below 70, yellow from 70, red from 90
level() {
    if (($1 >= 90)); then REPLY=$c_alert; elif (($1 >= 70)); then REPLY=$c_warn; else REPLY=''; fi
}

# the directory as the prompt shows it: ~ for the home, the last two folders with a leading "…/" when there are more
shown=$dir
[[ $shown == "$HOME" ]] && shown='~'
# shellcheck disable=SC2088  # the tilde is the one shown on the screen, not one to expand
[[ $shown == "$HOME"/* ]] && shown="~/${shown#"$HOME"/}"
IFS=/ read -r -a parts <<< "${shown#/}"
if ((${#parts[@]} > 2)); then shown="…/${parts[-2]}/${parts[-1]}"; fi

# the branch (the input's when it gives one), and "!" when a tracked file has changes; no locks, so it never blocks a git command of yours
branch=$vbranch
dirty=''
if [ -n "$branch" ]; then
    [ "$vdirty" = 1 ] && dirty=' !'
else
    if branch=$(GIT_OPTIONAL_LOCKS=0 git -C "$dir" symbolic-ref --short -q HEAD 2> /dev/null) && [ -n "$branch" ]; then
        :
    elif short=$(GIT_OPTIONAL_LOCKS=0 git -C "$dir" rev-parse --short HEAD 2> /dev/null); then
        branch=$short   # a detached HEAD: the short hash
    fi
    if [ -n "$branch" ] && [ -n "$(GIT_OPTIONAL_LOCKS=0 git -C "$dir" status --porcelain --untracked-files=no 2> /dev/null | head -c 1)" ]; then
        dirty=' !'
    fi
fi

# the parts, each with what it shows and its visible length; two spaces between them
sep='  '
dir_part="${c_dir}${shown}${c_off}"; dir_len=${#shown}
branch_part=''; branch_len=0
if [ -n "$branch" ]; then branch_part="${sep}${c_branch}${branch}${dirty}${c_off}"; branch_len=$((2 + ${#branch} + ${#dirty})); fi
model_part=''; model_len=0
if [ -n "$model" ]; then model_part="${sep}${model}"; model_len=$((2 + ${#model})); fi
ctx_part=''; ctx_len=0
if [[ $ctx =~ ^[0-9]+$ ]]; then
    level "$ctx"
    ctx_part="${sep}${REPLY}${ctx}%${REPLY:+$c_off}"; ctx_len=$((2 + ${#ctx} + 1))
fi
lim_part=''; lim_len=0
if [ -n "$limits" ]; then
    IFS=, read -r -a pairs <<< "$limits"
    for p in "${pairs[@]}"; do
        u=${p##* }
        [[ $u =~ ^[0-9]+$ ]] || continue
        level "$u"
        lim_part+="${sep}${REPLY}${p}%${c_off}"; lim_len=$((lim_len + 2 + ${#p} + 1))
    done
fi

# fit the width when it is known: the limits go first, then the model, then the branch; never a second line
width=''
if [[ ${COLUMNS:-} =~ ^[0-9]+$ ]] && ((COLUMNS > 0)); then width=$COLUMNS
elif [[ $twidth =~ ^[0-9]+$ ]]; then width=$twidth
fi
if [ -n "$width" ]; then
    total=$((dir_len + branch_len + model_len + ctx_len + lim_len))
    if ((total > width && lim_len > 0)); then lim_part=''; total=$((total - lim_len)); fi
    if ((total > width && model_len > 0)); then model_part=''; total=$((total - model_len)); fi
    if ((total > width && branch_len > 0)); then branch_part=''; fi
fi

printf '%s%s%s%s%s\n' "$dir_part" "$branch_part" "$model_part" "$ctx_part" "$lim_part"
exit 0
