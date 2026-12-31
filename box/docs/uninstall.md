# Removing SwarmBox

## Uninstall

There is no `swarmbox uninstall` command, and the installer never edited a startup file, so there is no rc edit. Do these by hand, in this order:

1. If you set up remote access, run `swarmbox remote off` first (it needs the script): it removes the DNS record, the route and the Access application. Then remove the connector: `podman rm -f swarmbox-cloudflared`. If the box is in your account at `swarmbox.app`, run `swarmbox connect --off`: it takes the box out of the account and removes its connector.
2. Turn the warden off, once per box: `swarmbox warden off` (for a second box, `SWARMBOX_NAME=<name> swarmbox warden off`). `setup` turned it on, and it is a systemd socket of your user that would keep listening after the box is gone. If the script is already deleted, do it by hand: `systemctl --user disable --now swarmbox-warden-swarmbox.socket`, then remove its two unit files, `rm ~/.config/systemd/user/swarmbox-warden-swarmbox.socket ~/.config/systemd/user/swarmbox-warden-swarmbox@.service`, and run `systemctl --user daemon-reload` (`swarmbox-warden-<name>` for a second box).
3. Stop and remove the box: `podman rm -f swarmbox`, and the host connection `podman system connection rm swarmbox` (an error that none exists can be ignored). For a second box give its `SWARMBOX_NAME` instead of `swarmbox`, one box at a time.
4. Delete the script: `rm ~/.local/bin/swarmbox` (or `$SWARMBOX_BIN_DIR/swarmbox` if you set it), and the short name next to it, `~/.local/bin/sx`, if the installer wrote one (`grep -l swarmbox-short-name ~/.local/bin/sx` tells you it is ours). An early version added a `swarmbox` function to
   `~/.bashrc`, `~/.zshrc` or `~/.config/fish/config.fish`: if one is there, delete the lines from `# >>> swarmbox X.Y.Z >>>` to `# <<< swarmbox X.Y.Z <<<` and the comment line above them.
5. Remove the support files the installer fetched from the image, the state and the host's addon cache: `rm -rf ~/.local/share/swarmbox`, `rm -rf ~/.local/state/swarmbox` (locks, notices, the warden's folders) and `rm -rf ~/.cache/swarmbox` (the addons of `swarmbox addon prefetch`; `$XDG_CACHE_HOME/swarmbox` if you set it).
6. Remove the host configuration: `rm -rf ~/.config/swarmbox` (the config, `cloudflare.json`, the folders of second boxes; it may hold the tunnel token).
7. Optional: the workspace folder `~/swarmbox` (your projects, logins and addons; back up what you need), the nested Podman volume, `podman volume rm swarmbox-containers`, and the stack store, `podman volume rm swarmbox-nix` (`<name>-containers` and `<name>-nix` for a second box).
8. Optional: the images. The published one is `podman rmi ghcr.io/feroult/swarmbox:<tag>`; a local build is `localhost/swarmbox:local`; an image the warden built in the box is `localhost/swarmbox:box-swarmbox`, and the one it replaced `localhost/swarmbox:box-swarmbox-previous` (`box-<name>` for a second box). `podman images | grep swarmbox` lists what is there.
