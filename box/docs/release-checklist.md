# Release checklist

A release is one command, `sh dev/release.sh` ([CONTRIBUTING.md, "Releasing"](../../CONTRIBUTING.md#releasing)): it merges `changelog.d/`, bumps the version, runs
`dev/check.sh` and `dev/release-check.sh`, waits for the CI, tags and verifies the published release. This page lists what that command
cannot check: the checks by hand on real machines, and the open questions an owner decides.

`sh dev/release-check.sh` is read-only and prints one line per condition (it also reports any `[OWNER-TODO: ...]` placeholder left in
`SECURITY.md`, `CODE_OF_CONDUCT.md` and `THIRD_PARTY_NOTICES.md`). `release.sh` runs it on the release commit.

## 1. Before the release: the container tests

`dev/check.sh` skips the tests that need the image. Build it from the tree (`sh dev/dev-build.sh --tag swarmbox-test-img-<name>`) and run
`tests/slow/test_bashrc_container.py`, `tests/slow/test_image_build.py`, `tests/slow/test_image_with_addons.py` and `tests/slow/smoke_image.py`
with `SWARMBOX_IMAGE_BUILD=1 SWARMBOX_IMAGE_TAG=<that tag>`; remove the image by its exact tag afterwards. After the release, check the CI run
of the tag too: `release.sh` waits only for the CI of the release commit on `main`.

## 2. On real machines

Use a second box (`SWARMBOX_NAME=dev`, its own workspace and web port) so a real box is never touched. Record every failure with its exact message.

| Check | What to do | Expected |
|---|---|---|
| A real Linux host | `dev/host-smoke.sh` first (builds the image, makes a throw-away box with its own names, prints OK/FAIL lines; paste them), then `swarmbox`, a second tab, `swarmbox claude`, `swarmbox url`, `reset`, `stop`; `podman run alpine echo ok` inside the box; `podman -c dev ps` on the host | all work; the nested run needs a normal 65536 subuid range |
| macOS (Podman machine) | `brew install podman; podman machine init; podman machine start`, then the same commands with the workspace under your home | each exits 0; a file written in the box shows on the Mac; the web terminal opens. An unshared folder is exit 4. `podman -c` may fail across the VM: write down what you see |
| Host UID other than 1000 | as another user (a Mac user is 501), start a box and write a file | `ls -ln` shows that UID as the owner |
| Lowest Podman | Podman 4.0, 4.3, 4.9 and the latest: `swarmbox` and `SWARMBOX_SMOKE_FULL=1 python3 tests/slow/smoke_image.py` | 4.3 and newer work; older ones are refused with exit 3. If 4.0 to 4.2 pass, lowering the limit in `check_podman_version` is your choice |
| macOS shell details | `printf '2.0.10\n2.0.9\n' \| sort -V` (2.0.9 first); `/bin/bash --version`; `stat -f %Lp` on a file with an xattr; `podman run --rm <image> install | sh` with `SWARMBOX_BIN_DIR` in a temp folder; `swarmbox remote status` without Command Line Tools | the script works under bash 3.2 and macOS `/bin/sh`; the installer writes one file and edits no rc file; a missing `python3` exits 3 with a message |
| WSL2 | a workspace under `/mnt/c/...`, then one on the Linux filesystem; `swarmbox remote token` with the home on a Windows drive | the first is refused with exit 4; the second works; mode 600 accepted, 644 ignored with a warning |
| Cloudflare end to end | the "Owner checklist" of [cloudflare.md](cloudflare.md), with a real account | the URL asks for an e-mail code, a different e-mail is refused, `remote off` removes everything |
| Clean machine, README only | on a fresh user with only Podman: install by the README Quick start; `swarmbox`; a second tab joins; `claude --version` installs it; `swarmbox url`; `swarmbox stop`; the [uninstall](uninstall.md) steps | every place you had to leave the README is a README defect |

## 3. Open owner questions

1. **Security review by a human.** [security-review.md](security-review.md) was written by the same AI agent that wrote the host helper. Have a
   person read `container/host/swarmbox-host`, `container/scripts/swarmbox-install.sh`, `install.sh`, `cloudflare-setup.py` and the update path,
   and revise the review. Check `THIRD_PARTY_NOTICES.md` and its redistribution questions.
2. **OpenCode package.** The addon installs one npm package, named in the single variable `PACKAGE` at the top of
   `container/addons/opencode/install.sh`: `@opencode/cli` 2.x today, or `opencode-ai` 1.x (both showed as MIT by `npm view`). Keep
   `THIRD_PARTY_NOTICES.md` in step with the choice.
3. **Name and trademark.** `sh dev/name-check.sh` asks public, unauthenticated indexes (npm, PyPI and GitHub already had other projects called
   `swarmbox` on 2026-11-08). A trademark search (USPTO, EUIPO, WIPO Global Brand Database, software classes 9 and 42) was not done; this is a
   name lookup, not legal advice.
4. **History and identities.** `git log --format='%an <%ae>' | sort | uniq -c` lists every author identity that is public with the history.
   A rewrite changes every hash and breaks the published tags; push only `main` and the tag you intend, never `--all`, `--mirror` or `--tags`.

## 4. The first publish of a new image repository

Only when the image repository of `container/host/DEFAULTS` changes: the first publish creates the package as private. Set it public once (the
repository's Packages, the package, Package settings, Change visibility) and check from a logged-out machine (`podman logout ghcr.io`, then a pull).
