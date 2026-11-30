## What and why

<!-- One logical change. Say what was not checked. -->

## Checklist

- [ ] Tests added or updated and run (`sh tests/run.sh` in `box/`, the part you changed).
- [ ] `box/docs/design.md` is consistent with the change.
- [ ] A bump of `VERSION` in `box/container/addons/go/addon.conf` or `box/container/addons/gcloud/addon.conf` ran
      `sh box/dev/record-checksums.sh go` (or `gcloud`) so `SHA256_amd64` and `SHA256_arm64` match the new version.
- [ ] Any other pinned version that moved is listed in CONTRIBUTING.md "Bumping pinned versions".
