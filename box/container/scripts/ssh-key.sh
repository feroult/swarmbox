#!/bin/bash
# swarmbox-pubkey: makes the SSH key the box uses for git, when there is none, and says which it is (step 5 of `serve`). `swarmbox box key` shows it.
#
# The key is ~/.ssh/id_ed25519. The home directory is the workspace folder on the host, so the key survives
# `swarmbox reset`; it is generated once and never overwritten.
SSH_DIR="${SWARMBOX_SSH_DIR:-$HOME/.ssh}"
KEY="$SSH_DIR/id_ed25519"

if [ ! -f "$KEY" ]; then
    mkdir -p "$SSH_DIR" && chmod 700 "$SSH_DIR"
    ssh-keygen -q -t ed25519 -N "" -C "swarmbox@$(hostname)" -f "$KEY" || { echo "could not create $KEY" >&2; exit 1; }
    echo "Git SSH key created in $SSH_DIR"
fi
# the public half is always derivable from the private one
[ -s "$KEY.pub" ] || ssh-keygen -y -f "$KEY" > "$KEY.pub"
echo "Git SSH key: $(ssh-keygen -lf "$KEY.pub" | awk '{print $2}')"
