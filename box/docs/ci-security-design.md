# Security in CI and around releases (Design)

Status: **proposed**, not built. To be discussed after the warden ([warden-design.md](warden-design.md)), which protects the
user's host from an image built in the box. This design protects the **users of SwarmBox** from what a release ships, when the
code may have been written, or tampered with, by an agent in a box.

## 1. What exists

- `ci.yml`: shellcheck of new shell files, the fast and slow tests, the host script under dash, busybox sh and macOS `/bin/sh`,
  image smoke tests on amd64 and arm64.
- `release.yml`: grype (fails on HIGH or CRITICAL, rules in `.grype.yaml`), keyless cosign signature of the digest, an SPDX SBOM
  with syft and its attestation, a verification as a user would run it. `permissions: contents: read` by default.
- Dependabot for the actions (and a literal `FROM`, of which there is none today).

That covers the supply chain of the image. Nothing analyses the **code**, and nothing stops a change to the host script or to the
pipeline itself.

## 2. Threat model

**Attacker**: an agent in a box with the owner's GitHub credentials, after a prompt injection. Commits go straight to `main` (no
pull request), so the gate cannot be a merge. It has to be the release.

**What it could do today**, with the credentials of the development box (checked on 2026-12-03: `gh` token with `repo`, `workflow`
and `delete:packages`, and `git push` over SSH):

- edit `.github/workflows/*`, including whatever check is meant to catch it;
- push a `v*` tag and start a release;
- delete published images on ghcr.io;
- commit a change to `box/container/host/swarmbox-host`, the script that every user runs on their host with their privileges.

**Assets**: the users' hosts (through the host script, the installer and the image), the signing identity (the release workflow on
a tag ref), the published images.

## 3. Credentials first

A pipeline only protects if the agent cannot change it. Before any new check:

1. **A fine-grained token for the box**: this repository only, `contents: write` and `pull requests: write`. No `workflow` (GitHub
   refuses a push that changes a workflow file from a token without it), no packages delete, no Actions, Environments or
   Administration permission.
2. **The box pushes over HTTPS with that token**, not with an SSH key: a user's SSH key can push workflow changes. Whether a
   deploy key with write access can push them is unverified.
3. **A `release` environment** with the owner as required reviewer, used by the jobs that push, sign and attest. Approving is a
   click on GitHub (with 2FA), outside any box. A token without the deployments permission cannot approve it through the API
   [to verify].
4. A ruleset on `v*` tags, if a ruleset can tell the box's token from the owner's session [to verify; with one identity it may not].

## 4. Checks

### 4.1 On every push to `main` (report, do not block)

| Check | What for |
|---|---|
| Semgrep with **project rules** | The invariants of [warden-design.md](warden-design.md) 5.1 as code: no `git` in the host script, no one-argument `podman untag`, no `podman run` of an image other than a release in the host script, no write under the workspace from the host, no flag `guard_flags` must refuse. And the rules of [security-review.md](security-review.md) (every `eval` on a validated name, values of `ENV_KEYS` by name only). |
| CodeQL (JavaScript, Python) | The Web Studio (`box/container/web/herdr/`) and the box's Python scripts: path traversal, command injection, missing `Origin` checks. |
| gitleaks | Secrets committed by mistake (a tunnel token, an API key in a test). |
| actionlint and zizmor | The workflows: `${{ }}` injection in `run:`, broad `permissions`, `pull_request_target`, unpinned third-party actions. |
| **Sensitive paths** | When a push changes `box/container/host/`, `box/install.sh`, `box/container/scripts/swarmbox-install.sh` or `.github/`, the diff goes to the job summary and a notification goes to the owner. A commit by an agent in these files must not pass unseen. |
| OpenSSF Scorecard (weekly) | Repository posture: branch rules, token permissions, signed releases. |

Optional: a review of the sensitive diffs by a model (a Claude Code action). It is a signal, never a gate: the diff can carry a
prompt injection aimed at the reviewer, as with the sysop ([warden-design.md](warden-design.md) 5.6).

### 4.2 At a release (block)

- Everything `release.yml` runs today.
- Semgrep (project rules) and gitleaks, failing the run.
- When `box/container/host/` or the installers changed since the previous tag, the publishing jobs wait for the owner's approval in
  the `release` environment, with the diff in the summary.

## 5. Steps

1. Credentials (3.1 to 3.3): done by the owner on GitHub and in the box's `gh auth`, with written steps.
2. The `release` environment and its use in `release.yml`.
3. Semgrep with the project rules (each rule with a test file that it must flag and one it must pass), gitleaks, actionlint and
   zizmor, as a report on push.
4. The sensitive-path report and notification.
5. CodeQL, then Scorecard.
6. Turn the checks of 4.2 into blocking ones at release.

## 6. Open

- With a single maintainer, *prevent self-review* cannot be on, so the environment gate is "a human clicked on GitHub", not
  "someone else approved". That is the point: the click happens outside the box.
- Whether GitHub's push rulesets that restrict file paths are available for this repository's plan.
