# SwarmBox agent notes

These are the only agent notes of the repository: some agents read no others.

## Layout
- `box/`: the box (host CLI, image, core, gateway, cockpit, addons, stacks) with its tests, docs and changelog. `web/`: the Web Studio. `mobile/`: the phone app. `contracts/`: the JSON Schemas they agree on; a change there is its own step (`contracts/README.md`).
- Run the commands of a part from its folder. Code, comments and docs are in English. A change a user sees gets a fragment in `box/changelog.d/`.

## Safety: never touch a live box
- Name test containers, volumes, networks and images `swarmbox-test-*`, and remove them by exact name (never `podman system prune`, `rm -a` or `stop -a`).
- Never run `hc` against a running daemon or kill processes by name (`pkill`, `killall`). Test services bind `127.0.0.1` on a random port.
- Use `mktemp -d` for workspaces, `HOME` and `XDG_*`; never write to `~/.config/swarmbox`, `~/.local/share/swarmbox` or `~/.swarmbox`.
- One heavy job at a time (image builds, first stack builds, the slow tests): on WSL2 they can exhaust the host.

## Tests: fast here, slow in CI
Run these in `box/`; they cover `web/` too.

| When | Run |
|---|---|
| after an edit | `sh tests/run.sh loop` (one file: `--only <file>`) |
| before a commit | `sh tests/run.sh commit` |
| before a merge into `main` or a push of it | `sh dev/check.sh`, once, on the merged result (the pre-push hook is this same check) |
| `mobile/` changed | `cd mobile && npm run check -- --fast`; without `--fast` before a commit |

- **Do not run the slow suite to commit, merge or push.** CI runs it (browser, image, Podman, macOS, arm64) on every push.
- Run a slow test here only when you changed it, when what you changed shows only there, or to reproduce a red CI. Then only that file: `sh dev/test-slow.sh -- --only <file>`.
- After a push of `main`, look at its CI run. Red is fixed before anything else is merged; a release needs it green.
- How to write a test: `box/tests/README.md`.

## The clients
- `web/` and `mobile/` know the box only by its APIs and import nothing from outside their folder.
- Every word a person reads exists in both languages: `web/app/i18n/`, `mobile/src/ui/words.ts`.
- `web/` has no build step in a checkout. A new file at its top level is published as a page unless `NOT_PAGES` in `web/build.mjs` names it.
- `mobile/src/box/` takes nothing from React Native and imports with `.ts`. `contracts.ts` there is generated (`scripts/types.mjs`).
- The phone is touch only: targets of 44 points, no hover, choices in a system sheet.
