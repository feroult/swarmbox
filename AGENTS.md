# SwarmBox agent notes

## The repository
- `box/`: the box itself (host CLI, image, Web Studio, addons, stacks) with its tests, dev scripts, docs and changelog. Its own notes: `box/AGENTS.md`.
- `site/`: the website. `mobile/`: the phone app (`mobile/AGENTS.md`). `contracts/`: what the box and the app agree on, as JSON Schemas and examples both sides test against (`contracts/README.md`; a change there is its own step).
- Each part runs its own commands from its own folder (`cd box`, `cd site`); a folder with a `devenv.nix` brings its own programs (`swarmbox-stack info`).

## Safety: never touch a live box
- Name test containers, volumes, networks, and images `swarmbox-test-*` only, and remove them by exact name (never `podman system prune`, `rm -a`, or `stop -a`).
- Never run `hc` against a running daemon or kill processes by name (`pkill`, `killall`); bind test services to `127.0.0.1` on a random port.
- Use `mktemp -d` for workspaces, `HOME`, and `XDG_*`; never write to `~/.config/swarmbox`, `~/.local/share/swarmbox`, or `~/.swarmbox`.
- Run one heavy job at a time (image builds, first stack builds, `swarmbox-stack gc`): on WSL2 they can exhaust the host's memory or disk.
