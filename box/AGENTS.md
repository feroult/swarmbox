# The box: agent notes

The rules of the repository root (`../AGENTS.md`, never touch a live box) apply here too. Every command below runs in `box/`.

## Test workflow
- Inner loop (the tests that read what you changed + guards, fail-fast): `sh tests/run.sh loop` (or `--since <ref>`)
- Targeted area: `sh tests/run.sh --area <name>` (`addons`, `bots`, `browser`, `chat`, `contracts`, `core`, `gateway`, `guards`, `herdr`, `host`, `mcp`, `models`, `release`, `runner`, `stack`, `start`, `studio-sysop`, `sysop`, `t3`, `tabs`, `voice`, `web`, `worktree`)
- Single file (`.py` or `.mjs`): `sh tests/run.sh --only <file>` (add `-v` for per-file `OK` lines, `--timings` for slowest files)
- Before committing: `sh tests/run.sh commit` (the fast tests of `box/tests/fast/` and `web/tests/fast/`, without the few that start chains of real processes: `tests/support/push.list`)
- Before a push: `sh dev/check.sh` (shellcheck and `sh tests/run.sh fast`, every fast test; the pre-push hook runs it)
- Writing a test: in memory first, one real process only for what memory cannot show, and wait for the effect, not for a time (`tests/README.md`, "A fast and stable test")
- Phone app (`../mobile/`): `cd ../mobile && npm run check -- --fast`
- Real Podman / PTY / image integration: `sh tests/run.sh smoke` (alias of `slow`; prefer `sh dev/test-slow.sh`)
