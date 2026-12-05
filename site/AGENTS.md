<!-- swarmbox-stack: environment -->
## Environment (SwarmBox stack)

This project's programs come from `devenv.nix` (recipe `empty`: an empty environment; add any nixpkgs package with `swarmbox-stack add NAME`). They load by themselves in this folder, for shells and for agents' commands.

- What is here: `swarmbox-stack info` · problems: `swarmbox-stack doctor`
- Need a program: `swarmbox-stack add <nixpkgs-name>` (or edit `devenv.nix`); never `sudo apt install`, which the next box reset loses
- The change is a diff of `devenv.nix` and `devenv.lock`: commit both
<!-- swarmbox-stack: end -->
