#!/bin/bash
# The Antigravity CLI (agy) status line is the box's own, swarmbox-statusline (container/scripts/swarmbox-statusline.sh), which reads
# agy's input too. This file stays for the settings that were seeded with its path before: it hands the input to that script, the one
# of the same checkout when there is one beside it, else the installed command.
here=$(dirname "$(readlink -f "$0")")
script="$here/../../scripts/swarmbox-statusline.sh"
[ -f "$script" ] && exec bash "$script"
exec swarmbox-statusline
