# sysop

The bot the box comes with: an agent loop that operates the box from a goal ([docs/sysop.md](../../../docs/sysop.md)). Its goals come by
its control socket (`control.py`), from the bots service of the box ([docs/bots.md](../../../docs/bots.md)). It runs a brain, a session of the core with an agent that is closed
(by default the first agent of the box that can be), with sixteen tools (`mcpserver.py`), which read and type into the tabs through the
core ([docs/core.md](../../../docs/core.md)). The host rates every action first (countdown, approval, block), keeps budgets, and writes an audit file.

```
swarmbox-sysop serve [--log] [--watch]   the resident service (prepare.sh starts it, detached, at every start of the box;
                                 --watch starts the service again when it dies)
swarmbox bot ask "text"       give it a goal (--wait follows it, at most --timeout seconds)
swarmbox bot show [--json]   the service and its goals (exit 1 when it is not running)
swarmbox bot stop [GOAL_ID]    the stop key: kills the brain's process group, ends the goal, drops the queue
swarmbox bot answer TEXT       answer the question the running goal asks
swarmbox bot routine       the schedules and triggers; `automation pause|resume|cancel ID` changes one
swarmbox bot memory [list | show NAME | rm NAME]   the sysop's own notes
swarmbox-sysop context [DIR]     write the repository digest of DIR's commit now (--check: how far it is, without writing)
swarmbox-sysop summarize TAB     ask the service for the summary of TAB now
swarmbox-sysop mcp               the MCP server of a goal (the brain's MCP config runs it)
swarmbox bot deny | approve    refuse or allow the pending action (the cockpit keys: Ctrl+A then a approve, Ctrl+A then v veto; Ctrl+A then g focuses the goal box)
swarmbox-sysop help              every command and its options; the exit codes are in the docstring of `lib/swarmbox_sysop/cli.py`
```

Settings (environment, `SWARMBOX_SYSOP_*`, see `lib/swarmbox_sysop/config.py`): `BRAIN` (`auto` or an agent that can be closed),
`MODEL` (`auto`: the `MODEL` of the brain's agent, `sonnet` for Claude Code), `AUTONOMY` (`full-auto` | `auto` | `confirm-risky` | `confirm-all`, default `full-auto`),
`AUTONAME` (1: name the tabs), `AUTOCONTEXT` (1: repository digests), `SUMMARIES` (`auto` | `on` | `off`, default `auto`), `COUNTDOWN` (4 s, 0 = none),
`APPROVAL_TIMEOUT` (60 s), `MAX_STEPS` (0: unlimited), `MAX_SECONDS` (0: unlimited), `MAX_GOALS` (5). The table of `docs/sysop.md` gives their ranges.
Autonomy precedence: the level chosen in the box (Settings, `<state>/sysop/config.json`, read at the start of each goal) wins over `AUTONOMY` (Settings › Sysop in the Studio, `swarmbox config`), which is only the default; the Sysop panel and `status.json` show the level in use.
Its panel in the Web Studio, in the cockpit and in the app is the one of any bot: they ask the bots service, which reads the files below.

Files (all private, folders 0700 and files 0600; `lib/swarmbox_sysop/paths.py`):

- run folder `$SB_RUN_DIR/sysop/`: `serve.lock`, `serve.pid`, `status.json`, `stop.request`, `watch.lock`, `watch.pid` (the watcher that starts the service again when it dies, `watch.py`), `crashloop` (only while the watcher has given up), `mcp-<hash>.sock` (the MCP server of a goal)
- state folder `$SB_STATE_DIR/sysop/`: `events.jsonl` (the audit file, append-only; rotated past 8 MiB, three old files kept: at most 32 MiB), `serve.log` (moved to `serve.log.1` past 1 MiB), `goals/<id>/` with `state.json`, `pending_action.json`,
  `decision.json`, `calls.jsonl`, `say.jsonl`, `done.json`, `context.json`, `mcp.log`;
  `system_events.jsonl` (automations and notifications, beside the audit file), `conversation.json` (the conversation so far), `notes/` (the
  sysop's notes, `notes.py`), `automations.json` and `automations.lock` (schedules and triggers, `automations.py`), `digests/` (the repository
  digests, `digest.py`), `summaries.json` (the tab summaries, `summary.py`), `model.json` (the session of the core the
  conversation's model is, `model.py`)

The contract between the service, the MCP server and the bots service is in the docstring of `lib/swarmbox_sysop/ipc.py`; the risk and the autonomy
table are in `policy.py`; the tools are in `mcpserver.py`. Tests: `tests/fast/test_sysop_*.py` and `tests/slow/test_sysop_*.py` (the slow ones need Podman, see their docstrings and `dev/test-slow.sh`). The soak and fault test of the whole stack for 40 minutes (kills, floods, a full disk, SIGSTOP, a table of fault, what happened, recovery time) is `tests/e2e/soak_v1.sh` (Podman, not part of the fast gate). The whole path with the real Claude Code as the brain and other agents in tabs is `tests/e2e/bots_sysop.sh` (Podman, needs a login, not part of the fast gate); the same from the microphone in a browser, with the web terminal, the voice addon and Whisper, is `tests/e2e/e2e_voice.sh`.
