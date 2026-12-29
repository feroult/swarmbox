# Storage management

`swarmbox-disk` gives a fast breakdown of disk usage inside the box and runs targeted, safe cleanups without ever walking
all of `$HOME` or `/nix/store`.

## Two tiers of cleanup

- **Tier 1 (automatic, non-destructive):** runs with zero data loss and no surprise redownloads:
  - **Claude Code old versions** (`addons/claude/prepare.sh` at box start and `swarmbox storage clean safe` daily): keeps the
    active version pointed to by `~/.local/bin/claude` plus the 1 most recently modified other version in
    `~/.local/share/claude/versions`, and removes older regular files in that folder.
  - **Dangling nested Podman images** (`swarmbox storage clean safe` in `entrypoint.sh`'s daily wall-clock loop, never in its
    first pass at boot): removes untagged `<none>` images with zero containers made more than a day ago
    (`swarmbox-podman prune dangling --older-than 24h`), never touching named images or volumes. The age limit keeps it away
    from an image a pull or a build is making at that moment, which has no name yet either.
  - **Dangling host images** (`swarmbox warden`): after a successful `update` or `load` switch — or on an explicit `prune`
    request — the warden runs `podman image prune --force` (dangling only, never `--all`), keeping the running image,
    `localhost/swarmbox:box-<name>-previous` for rollback, and every other named image on the host.
- **Tier 2 (manual):** run explicitly from the terminal or from Web Studio (**Settings › Storage**):
  - `swarmbox storage clean containers` — `swarmbox container prune all` (stopped containers and unused images; never volumes).
  - `swarmbox storage clean nix` — `swarmbox stack gc` (unused Nix store paths and hardlink deduplication).
  - `swarmbox storage clean worktrees` — `swarmbox worktree clean` (merged or idle worktrees held by nothing).
  - `swarmbox storage clean agents` — old Claude Code versions beyond active + 1 previous.
  - `swarmbox storage clean caches` — `~/.cache/{pnpm,npm,pip,nix,node}` and the pnpm store (`pnpm store prune` when installed).

Named nested Podman volumes can hold databases and are never removed by `swarmbox-disk`; use `swarmbox container prune volumes`
directly when you want to discard unused volumes (see [nested-podman.md](nested-podman.md)).

## Command line

```sh
swarmbox storage          # human-readable disk and bucket summary
swarmbox storage --json   # JSON for scripts and Web Studio
swarmbox storage clean safe      # Tier 1 cleanup (old Claude versions + dangling nested images)
swarmbox storage clean caches    # clear package caches
```

### Filesystem reporting and thresholds

`status` reads `os.statvfs($HOME)` and reports `free` from `f_bavail` (space writable by the non-root `agent` user, excluding
ext4's root reserve), `used = (f_blocks - f_bfree) * f_frsize`, and `total = used + free`:

- `ok`: below both thresholds.
- `warn`: `free < 5 GiB` or `percent >= 80`.
- `critical`: `free < 2 GiB` or `percent >= 92`.

Everything used on the filesystem outside the tracked buckets (`containers`, `nix`, `worktrees`, `addons`, `agents`, `caches`)
appears in `buckets.system.size` so the buckets reconcile with `df`.
