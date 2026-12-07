#!/bin/bash
# The folder trust of agy, given before a session starts: agy asks "Do you trust the contents of this project?" in every folder that is
# not in `trustedWorkspaces` of ~/.gemini/antigravity-cli/settings.json, and it has no setting that turns the question off; even
# --dangerously-skip-permissions asks (measured with 1.5.25). It trusts one exact path, not the folders under it, so every new worktree
# asked again. The box is the sandbox (settings.json already gives allowNonWorkspaceAccess), so in auto-approve mode the launcher
# (_sb_agent_run) runs this hook with the folder the session starts in, and it adds the folder (and its physical path, when a symlink
# leads there) to that list. Entries under the box's worktree folder whose folder is gone are dropped as it writes, so the list does not
# grow with every worktree. SWARMBOX_YOLO=0 does not run it: agy asks as it always did.
# Silent and best-effort: a missing jq, a settings file that is not a JSON object, or one it cannot write leaves everything as it was
# (agy asks). Atomic (a temporary file beside it, then a rename), mode 0600 like agy's own file. Exit 0 always.
set -u
dir=${1:-}
case "$dir" in /*) ;; *) exit 0 ;; esac
command -v jq > /dev/null 2>&1 || exit 0
f="$HOME/.gemini/antigravity-cli/settings.json"
phys=$(cd "$dir" 2> /dev/null && pwd -P) || phys=$dir
[ -n "$phys" ] || phys=$dir

if [ -e "$f" ]; then
    # the fast path: both paths are there already (one jq; it also refuses a file that is not an object)
    have=$(jq -r --arg a "$dir" --arg b "$phys" '
        if type != "object" then "bad"
        elif ((.trustedWorkspaces // []) | type) != "array" then "bad"
        elif ((.trustedWorkspaces // []) | index([$a]) != null and index([$b]) != null) then "yes"
        else "no" end' "$f" 2> /dev/null) || exit 0
    [ "$have" = no ] || exit 0
fi

# entries under the worktree folder of the box whose folder is gone (swarmbox-worktree.py: SB_WORKTREE_ROOT, else <data>/worktrees)
root=${SB_WORKTREE_ROOT:-}
if [ -z "$root" ]; then
    case "${XDG_DATA_HOME:-}" in /*) root="${XDG_DATA_HOME%/}/swarmbox/worktrees" ;; *) root="$HOME/.local/share/swarmbox/worktrees" ;; esac
fi
gone=()
if [ -e "$f" ]; then
    while IFS= read -r p; do
        case "$p" in "$root"/*) [ -d "$p" ] || gone+=("$p") ;; esac
    done < <(jq -r '(.trustedWorkspaces // [])[] | strings | select(test("\n") | not)' "$f" 2> /dev/null)
fi

mkdir -p "${f%/*}" 2> /dev/null || exit 0
t=$(mktemp "${f%/*}/.settings.json.XXXXXX" 2> /dev/null) || exit 0
chmod 600 "$t"
gone_json=$(jq -cn '$ARGS.positional' --args ${gone[@]+"${gone[@]}"}) || gone_json='[]'
add() {
    jq --arg a "$dir" --arg b "$phys" --argjson gone "$gone_json" '
        .trustedWorkspaces = reduce ([(.trustedWorkspaces // [])[] | select(. as $p | $gone | index([$p]) | not)] + [$a, $b])[] as $x
            ([]; if index([$x]) then . else . + [$x] end)'
}
if if [ -e "$f" ]; then add < "$f"; else printf '{}' | add; fi > "$t" 2> /dev/null; then
    mv -f "$t" "$f" 2> /dev/null || rm -f "$t"
else
    rm -f "$t"
fi
exit 0
