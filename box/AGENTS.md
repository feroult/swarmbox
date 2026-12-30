# The box: agent notes

The rules of the repository root (`../AGENTS.md`, never touch a live box) apply here too. Every command below runs in `box/`.

## Test workflow
- Inner loop (changed files + guards, fail-fast): `sh tests/run.sh loop` (or `--since <ref>`)
- Targeted area: `sh tests/run.sh --area <name>` (`guards`, `web`, `contracts`, `core`, `bots`, `herdr`, `sysop`, `voice`, `models`, `host`, `tabs`, `bus`, `worktree`, `addons`, `stack`, `release`, `runner`)
- Before committing (full fast suite): `sh tests/run.sh commit` (alias of `fast`; `sh dev/check.sh` also runs shellcheck)
- Real Podman / PTY / image integration: `sh tests/run.sh smoke` (alias of `slow`; prefer `sh dev/test-slow.sh`)
