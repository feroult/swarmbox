# Contributing to SwarmBox

SwarmBox is a Podman-based sandbox for running AI coding agents in auto-approve mode. The architecture is in `docs/design.md`
and the index of the documentation in `docs/README.md`. Contributions are accepted under the Apache License 2.0 (`LICENSE`). Please follow `CODE_OF_CONDUCT.md`; report security problems as `SECURITY.md` says, not in a public issue; user-visible changes go in a fragment file under `changelog.d/` (see `changelog.d/README.md`).

The repository has parts: `box/` (the box: everything this guide is about), `web/` (the Web Studio: `docs/web-terminal.md`) and `mobile/` (the
phone app: `mobile/README.md`). **Unless a line says otherwise, the paths and commands of this guide are those of `box/`: run them there (`cd box`).**

## Safety first: never touch a live box

Tests and experiments run on a machine where someone may have a real SwarmBox running. Never touch the live box.

- Create only containers, volumes, networks and images whose names start with `swarmbox-test-` and remove them by their exact name.
  Never use `podman system prune`, `rm -a`, `stop -a` or a similar command that matches by anything but a name.
- Never run `hc` (herdr-core) against the running daemon: no `hc server stop`, `hc kill` or `hc rm` from a test. The fast tests use a fake `hc`
  (`tests/support/tabs_support.py`, `tests/support/serve_support.py`).
- Never kill processes by name or pattern (`pkill`, `killall`). Test services bind `127.0.0.1` on a random high port, never on `0.0.0.0`.
- Use `mktemp -d` directories for workspaces, `HOME` and the `XDG_*` variables. Never write to `~/.config/swarmbox`,
  `~/.local/share/swarmbox`, `~/.swarmbox` or the default workspace.

## Running the tests

Box and Web Studio tests are Python `unittest` scripts (Python 3 standard library only) and JavaScript `node:test` (`.mjs`, Node 24) files. Contract schemas live in `contracts/` (verified by `tests/fast/test_contracts.py` and `mobile/scripts/types.mjs`), and the phone app in `mobile/` has its own check script (`npm run check -- --fast`). The suite is small on purpose: one test per
behaviour or branch, no copies of the same case, no tests of wording in docs. Box tests live in three folders by what they need, and those of the pages of the Web Studio in `web/tests/fast/`, run by the same runner
(`tests/README.md` has the layout, the gating rules and how to add a test):

- `tests/fast/`: no real herdr-core, browser, Podman or network, no long waits (`.py` and `.mjs`); fakes and a `mktemp` world. The default, and what `dev/check.sh` and the pre-push hook run.
- `tests/slow/`: integration tests with a pty, Podman or the image. They skip with a message when a program is missing. CI runs them on every push, so a commit, a merge or a push does not wait for them here; `sh dev/test-slow.sh -- --only FILE` runs the one you work on, in Podman.
- `tests/e2e/`: whole boxes in nested Podman with the real agents and their logins. Manual, never in a default run (see its README).

```
python3 tests/fast/test_host_up.py   # one Python file directly
sh tests/run.sh --only test_core_rules.mjs  # one .py or .mjs file through the runner
sh tests/run.sh loop                 # while you work: what your changes can break, and the guards; stops at the first failure
sh tests/run.sh commit               # before a commit: the fast tests without those of tests/support/push.list
sh tests/run.sh smoke                # slow integration tests (alias of `slow`; prefer dev/test-slow.sh)
sh tests/run.sh                      # the fast tests, in parallel (default -j up to 8), compact output; dev/check.sh runs them before a push (`-v` for per-file OK lines)
sh tests/run.sh macos                # the fast files of tests/support/macos.list: what the macOS job runs
sh tests/run.sh slow                 # the slow ones (use dev/test-slow.sh: real processes belong in a container)
sh dev/test-slow.sh                  # the slow ones in Podman, in the image of dev/test-image/Containerfile (built when missing)
sh dev/test-slow.sh fast             # the fast ones in the same container, offline with a read-only root file system: the world of a CI runner
cd ../mobile && npm run check -- --fast  # phone app: contract types, TypeScript and unit tests
```

The fast suite (`box/tests/fast/` + `web/tests/fast/`) runs in parallel by default (`-j` up to 8 CPUs) using cached timings in `$XDG_CACHE_HOME/swarmbox-tests/timings.json` to start the longest units first, and the slow ones take about two minutes in
Podman. A test is a regression test when a past bug lives on in it: `tests/regressions.md` lists each bug of
version 1 with the test that guards it, and `tests/fast/test_layout.py` checks that those tests still exist, so change that file when you
rename or delete one of them.

`tests/run.sh` options: `-j N` (files in parallel), `--area NAME` (targeted area + guards), `--fail-fast` (stop on first failing file; default for `loop`, override with `--no-fail-fast`), `--since REF` (diff base for `loop`), `--only a.py,b.mjs`, `--list`, `-v` / `--verbose` (print every passing file line), `--repeat N`, `--werror` (each Python file under `python3 -W error`),
`--timings` / `--timing N`, `--timeout S`. Every file runs under a child subreaper (in-process on Linux, `tests/support/reap_run.py` elsewhere), which kills by PID whatever a file left behind and shows
it as `reaped N`; a test that leaks a process is a bug to fix in that test (end children in `addCleanup`). Run the slow and the whole
suites in the background.

To see whether a change to the tests lost coverage, `dev/mutate.py` applies about 250 small mutations to the product code (a comparison
flipped, a condition negated, an exit code changed, a call dropped, ...) and runs the tests that cover each one: a mutant that no test
kills is behaviour that nothing checks. `python3 dev/mutate.py --help`; run it in the test image (`tests/README.md`), never on a machine with a SwarmBox you use.

What each group covers (a file name tells the rest):

| Files | What they cover |
|---|---|
| `test_host_*.py`, `test_security_review.py`, `test_cloudflare_setup.py` | the script `container/host/swarmbox-host` (installed as `swarmbox`) against a fake `podman` (`tests/support/helpers.py`): `up`, `reset`, `stop`, `url`, `update`, `config`, `env`, `remote`, create flags with golden files in `tests/support/fixtures/`, the host connection, the connector, hostile input; `cloudflare-setup.py` against a fake Cloudflare API on loopback |
| `test_swarmbox_command.py`, `test_install.py`, `test_host_shells.py` | the `swarmbox` script as a program: which words it handles and which go to the box, `podman exec` forwarding and the `-t` rule; the two installers (`container/scripts/swarmbox-install.sh`, `install.sh`): idempotence, atomic write, PATH advice, old-function warning, the Podman version check; the script under dash, bash and busybox |
| `test_serve_steps.py`, `test_entrypoint.py`, `test_attach_command.py`, `test_bashrc_fragment.py`, `test_starship.py`, `test_ssh_key.py`, `test_mcp_registry.py`, `test_dirs.py` | what runs inside the box: `serve` steps and signals with fakes on `PATH`, `swarmbox-attach` (a recording fake backend in `test_attach_command.py`), `swarmbox-web`, the shell fragment, the key, the MCP registry, the XDG paths |
| `test_mcp_*.py`, `test_tabs*.py`, `test_sysop_*.py`, `test_voice_*.py`, `test_herdr_backend.py` | the version 1 core by prefix: `tabs` swarmbox-tabs, `sysop` the sysop addon (policy, brain, service, MCP server); `mcp` the registry of MCP servers, `voice` the voice addon, `herdr` the multiplexer backend, the Web Studio and the cockpit. They use fakes of the core and of `hc` (`tests/support/sysop_support.py`, `tests/support/tabs_support.py`, `tests/support/voice_support.py`) |
| `test_theme.py`, `test_statusline.py`, `test_pull_ui.py`, `test_dirs.py`, `slow/test_nested_fuse_real.py` | the smaller pieces by name: the theme, the statusline, the pull progress line, the state folders, the nested Podman marker |
| `test_addon_*.py` | the addon machinery `swarmbox-addon` and `swarmbox-shim` (manifests, link, install, run, prepare, use, remove, doctor, image level, the per-addon installers; the shared fake world is `tests/support/addon_support.py`); `test_addon_real.py` also installs for real in throwaway containers, only with `SWARMBOX_TEST_NETWORK=1` and `SWARMBOX_IMAGE_BUILD=1` |
| `test_dockerfile.py`, `test_dev_build.py`, `test_image_build.py`, `test_image_with_addons.py`, `test_bashrc_container.py` | the `Dockerfile` (static: pins, checksums, the user, the order of the addon wiring, the data of the smoke test) and the built image (skipped unless `SWARMBOX_IMAGE_BUILD=1`; the image comes from `dev/dev-build.sh` or `SWARMBOX_IMAGE_TAG`, shared by `tests/support/image_support.py`). `tests/slow/smoke_image.py` is the image smoke test (not a `test_*.py`): `SWARMBOX_IMAGE_BUILD=1 python3 tests/slow/smoke_image.py` is the reduced run for a development box, `SWARMBOX_SMOKE_FULL=1` the full run for CI |
| `test_workflows.py`, `test_release_check.py`, `test_release_script.py`, `test_release_version.py`, `test_gen_notices.py`, `test_name_check.py` | the repository machinery: text checks of the two workflows, the release scripts under `dev/` on fixture repositories (with a fake `curl` and a fake `podman`), the notices generator |
| `test_guard_names.py`, `test_guard_docs.py`, `test_runner.py`, `test_dev_check.py`, `test_layout.py`, `test_helpers.py` | guards: no old name of the addon concept anywhere (the allowlist of legitimate uses of the old word is in the test) and no default name or image repository written as a literal (read `container/host/DEFAULTS`), both through one read of the repository (`tests/support/repo_scan.py`); the README commands exist and its links resolve, the policy files exist, the notices list what the image installs; the runner and the gate (`dev/check.sh`, the pre-push hook) themselves, the fake `podman` |

Shared helpers (the fake `podman`, the helper archive of an image, a pseudo terminal) are in `tests/support/helpers.py`. Write a test first, with fakes; use a real
container only for a smoke test, with a `swarmbox-test-` name.

## Before you push: the local gate

CI rejects a push for things that pass on a developer machine: shellcheck findings, and tests that need the variables of your terminal
(`TERM`, `COLORTERM`, `STARSHIP_SHELL`; a CI runner has none of them). `dev/check.sh` runs those checks here:

```bash
sh dev/check.sh                # shellcheck 0.9 on the files ci.yml lists in parallel with the fast tests in a clean environment
sh dev/check.sh --release      # and dev/release-check.sh, before a release tag
git config core.hooksPath box/dev/hooks    # once per clone, at the repository root: run it before every push of main or of a v* tag
```

The shellcheck file lists are read from `.github/workflows/ci.yml`, so they cannot drift; a new shell file goes into that list and is checked from then on.
The version is pinned to 0.9, the one of the CI runner: when none is installed, `dev/check.sh` fetches it with pip into `~/.cache/swarmbox-dev`.
The tests run under `env -i` with `PATH`, `HOME`, `XDG_CACHE_HOME` (when set) and a UTF-8 `LANG`: a test that reads `TERM` or another variable must set it itself.
A push of another branch is not checked. Skip it once with `git push --no-verify` (or `SWARMBOX_SKIP_CHECK=1 git push`).
It cannot cover what only CI has: the macOS job (bash 3.2), the arm64 job and the image smoke test. It also prints how many tests were skipped
here (no dash or busybox, for example): CI installs them and runs those tests.

## Adding an agent

A coding agent is one folder, `container/addons/<addon>/`, and nothing else changes: the shell, the Web Studio, the cockpit, `swarmbox-tabs`,
the pins, the worktrees, `swarmbox state` and the sysop read it through the agent registry. `tests/fast/test_guard_agents.py` fails when an
agent's name appears anywhere else in the product.

1. The addon itself: `addon.conf` and `install.sh` like any addon (`docs/addons.md`).
2. `agent/agent.conf`: at least `ID` (and `CMD` when the command is another word). Then what the agent needs, all optional: `LABEL` and
   `COLOR`; `ALIASES` (the `app` it reports with OSC 7501: run it in a tab and read `hc ls --json`); `YOLO_ARGS`, `MCP_ARGS`, `PASSTHROUGH`
   and `PRINT_FLAGS` from its `--help`; `RESUME_ARGS`; `RESERVED_PREFIXES`; `ANSWER_ALLOW` and `ANSWER_DENY` only after you saw what the
   keys do in its real permission dialog; `SECRET_ENV` and `SECRET_FILES`; `HISTORY*`, `BRAIN`, `NAMER` for the sysop. The keys and what they
   do: the table in `docs/addons.md`.
3. Files next to it when needed: `agent/icon.svg` (16x16), `agent/settings.json` with `SETTINGS_FILE`, `agent/mcp.sh` (the box's MCP servers
   in its format: `container/addons/claude/agent/mcp.sh`), `agent/screen.py` (when it reports no state:
   `container/addons/claude/agent/screen.py`), `agent/history.py` (`container/addons/opencode/agent/history.py`). A shell function of its own
   in the addon (`container/addons/opencode/shell.sh`) only when a declaration cannot say how it starts.
4. Check: `container/scripts/swarmbox-addon.sh validate container/addons`, `python3 container/scripts/swarmbox-agents.py list`, then
   `sh tests/run.sh` (the registry tests read every agent folder) and a real run in the box: open it from **New agent**, close and wake its
   pin, open a second one in the same repository (the worktree check), and let the sysop name its tab.

## Adding a language

The Web Studio and the agents' language setting share one list of languages (`docs/web-terminal.md`, "Language"). A new language is a
table in every namespace of `web/app/i18n/` with the same keys, `{placeholders}` and plural forms
(`web/tests/fast/test_ui_i18n.py` checks it), and its code in `UI_LOCALES` (`web/app/i18n.js`), in
`LANGUAGES` (`container/core/settings.mjs`), in `container/core/prompts.mjs` and `container/cockpit/words.mjs`, and in `container/addons/sysop/lib/swarmbox_sysop/language.py`.

## Releasing

A release is one command, and the part that needs a writer is the changelog fragments under `changelog.d/`, written **before** it runs by whoever made the changes (a person or an agent): one file per change (for example `changelog.d/20261126-short-slug.md`) with one `- ` item per user-visible change, in the same commit as the change when you can (that is when the reason is fresh, and separate files avoid merge conflicts across branches and worktrees). Changes only to `dev/`, tests or CI go in one short line, or are left out. Do not edit `CHANGELOG.md` directly.

```bash
sh dev/release.sh               # the next patch version; or: minor, major, 0.2.0
sh dev/release.sh --dry-run     # checks and says what it would do, changes nothing
```

It checks that you are on `main`, in step with `origin`, and that only `changelog.d/` has uncommitted changes; it **refuses to go on when `changelog.d/` has no fragments, or an item is a placeholder or too thin**, and its error says what to do, with the commits since the last release and the last entry as a model, so the author can write a fragment and run the command again. Then it merges the fragments into `CHANGELOG.md` under the new dated heading, removes the consumed fragment files, sets the version (`container/host/VERSION` and `SCRIPT_VERSION`), runs `sh dev/check.sh`, makes the commit `release: X.Y.Z`, runs `dev/release-check.sh`, pushes `main`, **waits for the CI of that commit** and only then creates and pushes the tag `vX.Y.Z`, which starts the release workflow. It then waits for the release and verifies it: the checksum of `swarmbox`, the version it reports and, with Podman, that the image tags agree and have two architectures. A failure after the bump puts all files back (your fragments included); a CI that fails leaves no tag. `GH_TOKEN` (optional) avoids the anonymous rate limit of the API.

## Smoke test on a host

`dev/host-smoke.sh` builds the image and checks the product end to end on a real host (not inside a box): it installs the `swarmbox` script of its own image into a temporary folder (twice) and puts it on `PATH` for the run, then checks `up`, labels, `config`,
`env`, `pubkey`, the user and workspace, herdr-core, the web terminal, nested Podman, `stop`, `reset`, `url` and `help`. It prints one
`OK`, `FAIL` or `SKIP` line per step and `RESULT: N ok, M fail, K skip`; paste that when you report a failure. It uses only
`swarmbox-test-*` names, a temporary workspace, a private config folder, a private install folder and a random port on `127.0.0.1`, and removes them on exit
(`--keep` leaves them, `--with-addons` also installs Go, `--no-cache` builds from scratch, `--dry-run` prints the commands only).

## Building the image locally

The image is the root `Dockerfile`. In a development box (nested Podman) build it with

```
sh dev/dev-build.sh            # tag swarmbox-test-img-<random>; then: podman rmi <that exact tag>
```

which builds from a scratch copy of the `Dockerfile` that carries the apt override (see below); the product file is never changed.
`SWARMBOX_IMAGE_BUILD=1 python3 tests/slow/test_image_build.py` builds and inspects it. To try a change in your own box without a release, run `swarmbox-box rebuild --from <checkout>` in the box (it needs `swarmbox warden on --dev` on the host once, Linux and WSL with systemd): the box builds the image from the checkout with its own Podman, hands it to the host's warden, which loads it laundered and resets the box on it, and puts the box back on the previous image when it does not come up (docs/warden-design.md). `swarmbox-box release` goes back to the published image. When the change touches the host script, run `swarmbox update --local` on the host: it shows the diff of the script and the support files and asks before it installs them. To see what a user sees when installing, `sh dev/install-preview.sh --isolated` builds the image and runs the real `| sh` installer into a throwaway home (its header lists the other options). To build by hand: `podman build --build-context web=../web -t localhost/swarmbox:local .`
(then install it as the README Quick start shows: `podman run --rm localhost/swarmbox:local install --default claude --image localhost/swarmbox:local | sh`; `SWARMBOX_BIN_DIR=DIR` installs somewhere else). Tests-only variables: `SWARMBOX_TEST_SUPPORT_DIR` (where the script keeps its support files), `SWARMBOX_TEST_HOST_DIR` and `SWARMBOX_TEST_CONTAINERENV` (what `install` reads).

Caveats when building inside a SwarmBox (nested rootless Podman 4.3.1):

- Only about 64,000 user IDs are available, so a base image with very high UIDs can fail to unpack.
- `apt` inside a nested build fails with a `setgroups` error unless `APT::Sandbox::User "root";` is set. Put that line in a
  configuration file of a scratch copy of the `Dockerfile`, never in the product `Dockerfile`.
- A container cannot start another Podman that needs `/dev/net/tun` or an unmasked `/proc` (a third nesting level): test that
  part with a fake or a test-only switch and say so in the test.
- No cgroup controller is delegated to a nested container, so `--pids-limit` and `--memory` are ignored there: bound a nested test
  with `--ulimit nproc=...` and `timeout` instead.
- Builds take minutes and the image is several GB; run them in the background and give them a long timeout.

See `docs/nested-podman.md` for the nested engine in detail.

## Bumping pinned versions

Every version the repository pins, who bumps it, and how. `.github/dependabot.yml` (Dependabot, weekly) bumps what its
managers can read: the `uses:` lines of the workflows and a literal `FROM` line. It cannot read the shell-style
`addon.conf` files or the `ARG` pins of the Dockerfile, so those are bumped by hand. Keep this table in step with the pins.

| Pin | Bumped by | How |
|---|---|---|
| `NODE_VERSION` | by hand | the base image is `FROM node:${NODE_VERSION}-slim`, which Dependabot does not read; change the `ARG` (and `ARG NODE_VERSION` in the test) and rebuild |
| `node:${NODE_VERSION}-slim` | by hand | the same line as `NODE_VERSION` (a FROM built from an ARG is not read by Dependabot) |
| `STARSHIP_VERSION` | by hand | change the `ARG`; the build checks the release's `.sha256` file |
| `UV_VERSION` | by hand | change the `ARG` |
| `CHROME_DEVTOOLS_MCP_VERSION` | by hand | change the `ARG` and check its Node range against the base image |
| `cloudflared image` | by hand | change the default in `container/host/swarmbox-host` AND `cloudflare-setup.py` together (the tests compare them) |
| `container/addons/claude/addon.conf` | floating (nothing to bump) | `VERSION=latest`; the addon updates itself |
| `container/addons/antigravity/addon.conf` | floating (nothing to bump) | `VERSION=latest`; the program updates itself (the installer reads the vendor's manifest, which is always the newest release) |
| `container/addons/opencode/addon.conf` | floating (nothing to bump) | `VERSION=latest` |
| `container/addons/codex/addon.conf` | floating (nothing to bump) | `VERSION=latest`; `swarmbox addon install codex --force` gets the newest npm release |
| `container/addons/grok/addon.conf` | floating (nothing to bump) | `VERSION=latest`; `swarmbox addon install grok --force` gets the newest npm release |
| `container/addons/copilot/addon.conf` | floating (nothing to bump) | `VERSION=latest`; `swarmbox addon install copilot --force` gets the newest npm release |

A pinned addon that checks its downloads (`voice`) needs its checksums changed with its `VERSION`, or the installer refuses
the new files; the pull request template reminds you. Programs from nixpkgs (stacks, Settings › Packages) are pinned by a
nixpkgs revision, not here.

GitHub Actions are pinned by version tag (`actions/checkout@v4`), not by commit SHA. A SHA is stronger against a moved tag; Dependabot bumps
tags and can also update SHA-pinned actions, so the choice can be reversed. Whether the Dependabot entries open pull requests as described is
unverified until the repository is on GitHub.

## Branches and commits

- Work on a branch, not on `main`. Do not rewrite history or move tags.
- One logical change per commit. Start the message with a type: `feat:`, `fix:`, `test:`, `docs:`, `refactor:` or `build:`.
- Add only the files you changed (no `git add -A`).
- Keep `docs/design.md` consistent in the same commit as the change; say in the docs what you could not check.
- Code, comments and docs are in English.
