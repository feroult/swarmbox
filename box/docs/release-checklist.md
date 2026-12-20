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
| macOS (Podman machine) | on the Mac: `podman machine start`, then the Linux commands above with the workspace under your home, and `swarmbox remote status` without Command Line Tools. The CI's `macos` job already runs the shell-level tests under its `/bin/sh` (bash 3.2) with a fake Podman (`tests/support/macos.list`), so only the real Podman machine is checked by hand | each exits 0; a file written in the box shows on the Mac with your UID (501) as the owner (`ls -ln`); the web terminal opens. An unshared folder is exit 4; a missing `python3` exits 3 with a message. `podman -c` may fail across the VM: write down what you see |
| Lowest Podman | Podman 4.0, 4.3, 4.9 and the latest: `swarmbox` and `SWARMBOX_SMOKE_FULL=1 python3 tests/slow/smoke_image.py` | 4.3 and newer work; older ones are refused with exit 3. If 4.0 to 4.2 pass, lowering the limit in `check_podman_version` is your choice |
| WSL2 | a workspace under `/mnt/c/...`, then one on the Linux filesystem; `swarmbox remote token` with the home on a Windows drive | the first is refused with exit 4; the second works; mode 600 accepted, 644 ignored with a warning |
| Cloudflare end to end | [2.1](#21-cloudflare-end-to-end), with a real account | the URL asks for an e-mail code, a different e-mail is refused, `remote off` removes everything |
| Clean machine, README only | on a fresh user with only Podman: install by the README Quick start; `swarmbox`; a second tab joins; `claude --version` installs it; `swarmbox url`; `swarmbox stop`; the [uninstall](uninstall.md) steps | every place you had to leave the README is a README defect |

### 2.1 Cloudflare end to end

The tests use a fake Cloudflare API and a fake `podman`. Run this with a real domain as a host user that does not run the phone's
box (`cloudflare.json` is one file per host user, and `setup` rewrites it), with a box name of its own (`--name rc`), so the live
route stays:

1. `swarmbox remote setup --dry-run --name rc`: reads only, lists what it would create, checks the API token's scopes.
2. `swarmbox remote setup --name rc`, then `swarmbox remote status`: the login check passes; the host lines show the public address,
   the connector running and the login session. `swarmbox url` prints the same name.
3. Open the URL from outside your network (a phone on mobile data): Cloudflare mails a one-time code and the Studio opens. A
   different e-mail is refused.
4. `swarmbox remote setup --name rc` again without `--session`: the session length stays.
5. `swarmbox remote off --name rc --dry-run`, then without `--dry-run`: the URL stops answering, `remote status` reports nothing
   for it. The connector stays while the phone's hostname uses the tunnel.
6. Not yet verified: whether the connector comes back by itself after a host reboot. Reboot, do not run `swarmbox`, wait a minute,
   then `podman ps --filter name=swarmbox-cloudflared`. It needs `systemctl --user enable --now podman-restart.service` (and linger
   to start without a login); otherwise the next `swarmbox up` brings it back. Note what you see in [cloudflare.md](cloudflare.md).

## 3. Before the release: the notices

Regenerate the Debian package list from the release image and commit it if it changed:
`sh dev/gen-notices.sh --image swarmbox-test-img-<name> > docs/debian-packages.tsv` (the image of section 1; it reads `dpkg-query`
in a throwaway container). Check that the package count in `THIRD_PARTY_NOTICES.md` ("Every Debian package of the built image
(N packages)") and its counts of flagged and named packages match the new file, and that no `[unverified` is left
(`release-check.sh` fails on one).

## 4. Open owner questions

1. **Security review by a human.** [security-review.md](security-review.md) was written by the same AI agent that wrote the host helper. Have a
   person read `container/host/swarmbox-host`, `container/scripts/swarmbox-install.sh`, `install.sh`, `cloudflare-setup.py` and the update path,
   and revise the review. Check `THIRD_PARTY_NOTICES.md` and its redistribution questions.
2. **OpenCode package.** The addon installs one npm package, named in the single variable `PACKAGE` at the top of
   `container/addons/opencode/install.sh`: `@opencode/cli` 2.x today, or `opencode-ai` 1.x (both showed as MIT by `npm view`). Keep
   `THIRD_PARTY_NOTICES.md` in step with the choice.
3. **Name and trademark.** `sh dev/name-check.sh` is a name lookup in public indexes, not legal advice. A trademark search (USPTO, EUIPO,
   WIPO Global Brand Database, classes 9 and 42) was not done.
4. **History and identities.** `git log --format='%an <%ae>' | sort | uniq -c` lists every author identity that is public with the history.
   A rewrite changes every hash and breaks the published tags; push only `main` and the tag you intend, never `--all`, `--mirror` or `--tags`.

## 5. The first publish of a new image repository

Only when the image repository of `container/host/DEFAULTS` changes: the first publish creates the package as private. Set it public once (the
repository's Packages, the package, Package settings, Change visibility) and check from a logged-out machine (`podman logout ghcr.io`, then a pull).
