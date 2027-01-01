# Stacks: each project brings its own programs

A project in the box can declare what it needs (a Flutter SDK, Java 21, the Android SDK, Node, Python, any of the
packages of nixpkgs) and get exactly that, in that folder only, for you and for every agent working there. Two projects
with different versions live side by side. The declaration is a file in the project, so it travels with it in git.
Design and reasons: [stacks-design.md](stacks-design.md).

## Start a project

In a shell of the box (a terminal tab of the Web Studio, the cockpit, or `swarmbox`):

```bash
mkdir -p ~/projects/shop && cd ~/projects/shop
swarmbox stack init flutter        # or just `swarmbox stack init` for an empty environment
```

The first time, this installs Nix into the box's store and downloads the environment (minutes for Flutter and Android;
seconds for the next project that uses the same versions). Then:

```bash
flutter --version                  # here: Flutter 3.50 · elsewhere: not there
claude                             # an agent started here finds the same programs in every command it runs
```

For anything else, start empty and add what you need (next section), or ask an agent ("I want Go 1.27 here"):
one line of `devenv.nix` turns on a language. `swarmbox stack recipes` lists the few starting points that carry more
than that. A recipe is only a start: `init` writes `devenv.nix`, `devenv.yaml`
and `.envrc` into the project and a short section into its `AGENTS.md`, so agents know what is there. Commit them, and
`devenv.lock` after the first build.

## Change what is there

```bash
swarmbox stack add jq protobuf     # any nixpkgs package (https://search.nixos.org/packages)
swarmbox stack remove protobuf
```

Or edit `devenv.nix` yourself, or ask an agent to: languages, services and options are described at
[devenv.sh](https://devenv.sh/). The folder reloads by itself. Do not `sudo apt install` a project's programs: the next
`swarmbox reset` loses them, and no other machine gets them.

A Google Apps Script project: `swarmbox stack add google-clasp` (or `@google/clasp` as a dev dependency of its
`package.json`). Log in with `clasp login --no-localhost`: open the URL it prints on any device, allow, and paste back into
the terminal the `localhost` address the browser then fails to load.

## Programs for the whole box

A program you want in every shell, outside any project (`gcloud`, `gh`, `kubectl`, `awscli2`), is a package of the whole
box. In the Web Studio: **Settings › Packages** searches nixpkgs, installs, updates and removes. In a shell:

```bash
swarmbox package search gcloud      # by the program it runs, its name or its description: gcloud is google-cloud-sdk
swarmbox package add google-cloud-sdk
swarmbox package list               # what is installed, and the newer version the index knows of each
swarmbox package update             # install the newer version of each (or name some)
swarmbox package remove google-cloud-sdk
```

The packages come from the package index of the nixpkgs-unstable channel (about 10 MB, downloaded at the first search; **Check
for updates** or `global refresh` downloads a newer one). A package is installed from the exact nixpkgs revision of that index, so
the version shown is the one you get. The packages live in the box's store, so a `swarmbox reset` keeps them; they are on the
`PATH` of every shell (an open one finds a new program after `hash -r`), and in a project's folder its own environment comes
first. A removed or replaced version leaves the disk with **Free space** in Settings › Stacks (`swarmbox stack gc`).

Packages from nixpkgs are read-only, so `gcloud components install` refuses. Name the component instead:
`swarmbox package add google-cloud-sdk.components.gke-gcloud-auth-plugin` (also typed whole in the search of Settings ›
Packages) builds the gcloud again with it, at the version it has; `global remove` of the same name takes it out, and `global update`
keeps the components. `gcloud components update` is `swarmbox package update`. A project that needs a fixed version of a
program puts it in its own stack instead.

## A project you cloned

Loading an environment runs the code of its `.envrc` and `devenv.nix`, so a project you did not create loads nothing until
you allow it:

```bash
swarmbox stack info                # what it declares
swarmbox stack trust               # allow it, and build it now
swarmbox stack untrust             # stop it from loading
```

## Worktrees

A worktree of a project you trust is ready at once: its projects are trusted when their environment files are the same as
in the checkout it came from (a branch that changed them asks for `swarmbox stack trust`). In the Web Studio, **New agent**
lists the parts of a repository that have a stack (`swarmbox › mobile`): pick one, and a new worktree opens its agent there.

## In the Web Studio

**Settings › Stacks** shows whether stacks are set up (with a **Set up** button before the first use), the size of the store and
the free disk (**Free space** runs `swarmbox stack gc` after a second click), and every project with a stack: its recipe,
whether it is trusted and built, with its actions: **Review & trust** shows the project's `.envrc` and `devenv.nix` whole before
**Trust and build** (trusting lets them run), **Build**, **Upgrade .envrc** (an older template; the confirmation warns when an
agent works in that worktree, since the change shows up in its git) and **Untrust**. A project nobody trusted yet (a clone, a
worktree whose environment files changed) is listed too.

## Updates

A newer SwarmBox brings the box's own stack files up to date by itself. A project's `.envrc` is in git, so it is only reported
(doctor, Settings › Stacks) when an older SwarmBox wrote it; `swarmbox stack upgrade` in the project replaces it, then you commit it.

## When something is off

```bash
swarmbox stack check              # every check, with the fix
swarmbox stack setup              # repair the store when files of /nix were deleted
swarmbox stack build               # build the current project now and show the progress
swarmbox stack gc                  # free the store from what no project uses
```

Never delete files of `/nix` by hand: use `swarmbox stack gc`. When it happened, `swarmbox doctor` says how many paths are gone, and
`swarmbox stack setup` repairs the store: it installs Nix again and the packages of the whole box at the versions they had, and each
project gets its programs back at its next build. It sees paths that are gone and emptied folders, not a folder that lost only some
of its files.

A box created before stacks existed has no store volume: `swarmbox stack` says so, and `swarmbox reset` on the host (the
workspace is kept) creates the box with it. The store is the volume `<name>-nix`; it survives `reset` and `update`.

## On WSL2

A first Flutter and Android environment downloads and writes tens of GB. WSL2 lets its VM grow to most of the host's
memory and its disk file grow with every write, and under heavy I/O that can starve Windows until everything stops.
Before big environments, cap the VM in `%UserProfile%\.wslconfig` and restart it (`wsl --shutdown`):

```ini
[wsl2]
memory=32GB          # well below the host's RAM
[experimental]
autoMemoryReclaim=gradual
```

Keep free space on the Windows drive that holds the WSL disk, and run one big build or `swarmbox stack gc` at a time.

## Quiet, and no telemetry

Entering a project prints nothing unless something is wrong; `swarmbox stack build` shows the whole build. The Flutter
recipe turns off the analytics of Flutter and Dart, as SwarmBox itself sends none.

## Limits

- The Android emulator needs `/dev/kvm` in the box: the host passes it when it has one you can open ([kvm.md](kvm.md)); on
  macOS the emulator runs on the Mac. Builds, tests and installs on a phone over `adb` work without it.
- iOS builds need a Mac.
- Nix's build sandbox is off in the box (the container's own protection refuses it); packages come built from the binary
  cache.

[Back to the README](../../README.md)
