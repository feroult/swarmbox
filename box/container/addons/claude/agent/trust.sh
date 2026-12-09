#!/bin/bash
# Pre-trust the session folder and mark onboarding complete in ~/.claude.json before Claude Code starts in auto-approve mode.
# The box is the sandbox, so every new worktree or folder should open straight into the prompt without repeating trust/onboarding dialogs.
# SWARMBOX_YOLO=0 does not run this hook. Silent, atomic (0600), exit 0 always.
set -u
dir=${1:-}
case "$dir" in /*) ;; *) exit 0 ;; esac
command -v jq > /dev/null 2>&1 || exit 0
f="$HOME/.claude.json"
phys=$(cd "$dir" 2> /dev/null && pwd -P) || phys=$dir
[ -n "$phys" ] || phys=$dir

if [ -e "$f" ]; then
    have=$(jq -r --arg a "$dir" --arg b "$phys" '
        if type != "object" then "bad"
        elif (.hasCompletedOnboarding == true)
             and (.projects[$a].hasTrustDialogAccepted == true)
             and (.projects[$b].hasTrustDialogAccepted == true) then "yes"
        else "no" end' "$f" 2> /dev/null) || exit 0
    [ "$have" = no ] || exit 0
fi

tmp="${f}.sb-tmp.$$"
umask 077
if [ -e "$f" ]; then
    jq --arg a "$dir" --arg b "$phys" '
        .hasCompletedOnboarding = true
        | .projects = ((.projects // {}) | if type == "object" then . else {} end)
        | .projects[$a] = ((.projects[$a] // {}) | if type == "object" then . else {} end | .hasTrustDialogAccepted = true)
        | .projects[$b] = ((.projects[$b] // {}) | if type == "object" then . else {} end | .hasTrustDialogAccepted = true)
    ' "$f" > "$tmp" 2> /dev/null || { rm -f "$tmp"; exit 0; }
else
    jq -n --arg a "$dir" --arg b "$phys" '
        {
            hasCompletedOnboarding: true,
            projects: {
                ($a): { hasTrustDialogAccepted: true },
                ($b): { hasTrustDialogAccepted: true }
            }
        }' > "$tmp" 2> /dev/null || { rm -f "$tmp"; exit 0; }
fi
chmod 600 "$tmp" 2> /dev/null || true
mv -f "$tmp" "$f" 2> /dev/null || rm -f "$tmp"
exit 0
