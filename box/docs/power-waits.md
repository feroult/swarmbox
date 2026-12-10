# Power: agents that look idle while they wait

Status: built on 2026-12-10 (power-v1 1.1). [power.md](power.md), "Waits", says what the box does. This note keeps what was
measured, what was decided and why, and what is still open.

## The question

`swarmbox power` lets the host suspend the VM when no blocker is left. A suspended VM stops every timer in it. Before 1.1, four
cases looked idle to the box:

1. a server the agent left running (sleeping is right);
2. a background process the agent waits on and will act on (`run_in_background` Bash, `Monitor`, a `sleep` loop,
   `gh run watch`, a deploy, a download);
3. the agent's own schedulers (Claude Code `CronCreate`, `/loop`, `ScheduleWakeup`), whose timers stop with the VM and were not
   in `next_wake_at`;
4. a long call in the foreground (a slow `curl`), which the stuck detector stops counting after 10 minutes.

## What the agents report

**Measured** on 2026-12-10 with Claude Code 2.1.341 (model Haiku 5.5) in a private herdr-core 0.1.21, never the live one.
The status is the OSC 7501 status as `hc get` gives it. The last two columns are what the box did with it before 1.1:
`swarmbox_agents.effective_status`, then the `agent` blocker of `swarmbox-power state`, run against that core. Since 1.1, each
of the shell and monitor rows is a `wait`, the cron and the wakeup are wakes at their time, and the rest is unchanged.

| What the turn left | OSC 7501 status after the turn | Box read it (before 1.1) | `agent` blocker (before 1.1) |
|---|---|---|---|
| nothing | `done` | idle | no |
| `python3 -m http.server 18731` in the background (3 times) | `done`, no `msg` | idle | no |
| `sleep 90; echo CI-FINISHED` in the background | `working`, msg `1 shell still running` | idle (IDLE_MSG) | no |
| a socket that listens and answers nothing (`python3 -c '…s.listen()…'`) | `working`, `1 shell still running` | idle | no |
| an HTTP server written inline (`python3 -c 'http.server.HTTPServer(…).serve_forever()'`) | `working`, `1 shell still running` | idle | no |
| a process that prints `Serving HTTP on …` and sleeps | `working`, `1 shell still running` | idle | no |
| `Monitor` (an until-loop on a file) | `working`, `1 monitor still running` | **working** | **yes**, until stuck (10 min) |
| a background `sleep 240` and a `Monitor` | `working`, `1 shell, 1 monitor still running` | **working** | **yes**, until stuck |
| `CronCreate` (one-shot, 3 min ahead) | `done` | idle | no |
| `/loop` that calls `ScheduleWakeup` (120 s) | `done` | idle | no |
| a foreground `curl` to a server that never answers | `working`, no `msg`, transcript unchanged | working | yes, until stuck (10 min) |

More measured facts:

- **Claude Code tells a server from a wait by the command, not by what it does.** `python3 -m http.server` gave `done` three
  times out of three. An HTTP server written inline, which behaves the same and answers the same requests, gave
  `1 shell still running`. Listening on a port, or printing a server's banner, did not matter.
- **The count covers the background tasks started since the last prompt of the user that still run.** A turn started by a
  task's notification keeps them counted (`1 shell still running` again after a Monitor fired). The next prompt from the
  user resets the count: after "reply hi", the status was `done` while four non-server shells still ran. Claude Code still
  notifies the agent when those end. Two of them ended during the test, and each started a turn of its own (`working`,
  then `done`).
- When a background task ends, Claude Code starts a turn by itself. The transcript gets a `queue-operation` `enqueue` with a
  `<task-notification>` that names the task id. The status goes `working`, then `done` (or back to `N … still running`).
- herdr-core keeps one **record** per live background task of the terminal, servers included, keyed by Claude Code's task id
  (`hc get` → `records`: `{"app": "claude-code", "state": "working", "title": <the tool call's description>}`). A record goes
  away when its task ends. Records outlive the user's prompts.
- `~/.claude/sessions/<pid>.json` has a `status`: `busy` during a turn, `shell` between turns while shells run.
- Every Bash call, in the foreground or the background, is a `bash` child of the agent in a session of its own (`setsid`),
  with the command under it (`python3`, `sleep`, `curl`). The process tree cannot tell the foreground from the background.
  The servers listened, and `sleep` and `curl` did not (`curl` held an outbound connection).
- `CronCreate` with `durable: true` answered "Session-only (not written to disk, dies when Claude exits)". It wrote only
  `.claude/scheduled_tasks.lock` (session id, pid) in the working folder. It fired at 00:29:00.5, in a turn of its own.
- `ScheduleWakeup` with `delaySeconds: 120` answered "Next wakeup scheduled for 00:32:00 (in 160s)": it rounds to a minute of the
  wall clock. It fired at 00:32:00.0. It wrote nothing to disk.
- The Bash tool of Claude Code refuses a foreground `sleep 150`, and the model would not run the same wait rewritten. A long
  foreground wait is a network call or a build, not a sleep.

**Measured, Codex** (codex-cli 0.173.0, model GPT-6-Luna, the same private core):

- It reports OSC 7501 with `app` `codex`: `idle` at start, `working` during a turn, `done` after it. No `msg` was seen.
  `agent.conf` says `STATUS=none` (for the sysop: below), but `swarmbox-tabs` passes the status on anyway, and
  `swarmbox-power state` said `agent  codex works in tab t3` during a turn. A Codex turn already keeps the box awake.
- A foreground `curl` that waits 60 s: `working` for the whole wait, then `done` (case 4, as with Claude Code).
- Asked to start `sleep 90; echo CI-FINISHED` in the background, it ran `nohup bash -c '…' &` and said "I won't be notified
  automatically when it ends". The status was `done`. Codex has no background task that wakes it, so case 2 does not exist
  for it. A process it left running is case 1 for the box: the agent will not act on it until someone writes to it.
- It started an `app-server` daemon of its own (`~/.codex/packages/app-server-daemon/…`), which outlived the tab.
  Nothing was found in it that schedules a later turn.

**Not measured:**

- **OpenCode** (no provider login). OpenCode 2.4.3 answers the box's probe with
  `7501;?:states=idle,working,done,blocked,error:kinds=permission,question,auth`. Whether it has background tasks, and what it
  says after them, is not measured.

**Case 1 against case 2.** Claude Code already makes the distinction, roughly: `N shells still running` or
`N monitors still running` means it will be notified and will act. Plain `done` means nothing is awaited, or only a server it
recognized. Before 1.1 the box lost that distinction for shells: `IDLE_MSG` (`([0-9]+) shells? still running`) turned the
first into idle, and its comment said the message came after "a turn that left a server running". A monitor went the other way:
its message did not match `IDLE_MSG`, so the tab read as working until it turned stuck after 10 minutes. Since 1.1, `IDLE_MSG`
matches every form, all of them read as idle (the agent waits for the user), and power counts them as an inferred wait.

### What Claude Code's hooks say (measured)

Claude Code 2.1.341, with a settings file passed by `--settings` beside the user's own (its hooks are added to the user's, and the
user's status line stayed):

- `PostToolUse` of `Bash` with `run_in_background`: `tool_response` has `backgroundTaskId` and `backgroundOutputPath`.
- `PostToolUse` of `Monitor`: `{"taskId", "timeoutMs", "persistent"}`.
- `PostToolUse` of `CronCreate`: `{"id", "humanSchedule", "recurring", "durable": false, "nextFireAt" (ms), "maxAgeMs"}`. A
  recurring `*/7 * * * *` made at 01:07 had `nextFireAt` 01:16:51, not 01:14: Claude Code delays a recurring cron by a fixed
  amount. `maxAgeMs` is 30 days.
- `PostToolUse` of `CronDelete`: `{"id"}`.
- `PostToolUse` of `ScheduleWakeup`: `{"scheduledFor" (ms), "clampedDelaySeconds", "wasClamped"}`. The next `Stop` lists it in
  `session_crons` as a one-shot cron (`"schedule": "9 1 * * *"`, `"loop": true`). `ScheduleWakeup` and `CronCreate` share one
  scheduler.
- `Stop` (every turn's end, including the turns a task's notification or a cron starts): `background_tasks` (`id`, `type` shell
  or monitor, `status`, `description`, `command`) and `session_crons` (`id`, `schedule`, `recurring`, `prompt`, `loop`). A
  server is listed like any shell: only the OSC 7501 message tells them apart.
- After a cron fired (01:25:00) and a monitor ended, the next `Stop` no longer listed them.

End to end, with the box's own layer (`agent/power-hooks.json`, through `swarmbox-power hook claude` and `agent/power.py`), a
turn that left a background `sleep`, a `Monitor` and a one-shot cron gave three waits. Under balanced, the monitor and the
inferred shell were blockers, and the cron was a wake at its minute. The cron fired at its time and left the state, then the
monitor did. Under aggressive, the answer was `blockers: []`, `risk: wait`, and `next_wake_at` 15 minutes after the wait began.

## What was decided, and why

- **The policy goes into the box, and the facts stay there.** The host gives its mode, and `--min-sleep` (its shortest sleep
  worth a suspend, which sets how often a wait wakes the box). The box decides `suspendable`. The alternative was the box
  reporting a wait and the host deciding: every host would then have to rewrite a policy on a signal that changes between versions
  of Claude Code (its `IDLE_MSG` comment was already out of date), and the host would learn every minute what the agents do.
- **`risk` only with `SWARMBOX_POWER_EXPLAIN=1`**, like `blockers`: the owner decides whether the host may see it. It is `wait`
  only for an inferred wait, the one the box guessed. A declared wait, or one from the agent's hooks, is not a risk: its wakes
  are in `next_wake_at`.
- **A wait first keeps the box awake, then wakes it.** Most CI runs and deploys end within the first 30 minutes (balanced). After
  that, a wake every 15 minutes bounds both costs: a wait the box got wrong (a server Claude Code did not recognize) costs at
  most 24 wakes in 6 hours, and a wait it got right learns its result 15 minutes late at most.
- **The agent's own words before the box's guesses.** Claude Code's message is its own call on server against wait, and the
  box reads it as it is. The process tree (the foreground and the background look the same) and the transcript (a private format
  that reads content) were left out.
- **The adapter is the addon's.** Reading Claude Code's hook events is Claude Code's knowledge (`agent/power.py`, a hook of the
  registry like `usage.py`). `swarmbox-power hook AGENT` is generic, so another agent with hooks needs only its own adapter.
- **Codex keeps `STATUS=none`.** It reports OSC 7501 (measured), and `swarmbox-tabs` already passes that on, so a Codex turn keeps
  the box awake. Changing `STATUS` would change the sysop's sentinel and transcript reader, which is a separate step. Codex has
  no task that wakes it, so it needs nothing more.

## Still open

- **Measure a VM suspend across an agent's scheduled prompt.** On a VM with the box: arm a `ScheduleWakeup` 10 minutes ahead,
  suspend the VM after 2 minutes (`prepare` will veto it while the wait is near, so use `SWARMBOX_POWER_GRACE_S=0` and a
  hypervisor suspend), let the host wake it at `next_wake_at`, and see whether the prompt fires within the 3-minute window.
  If Claude Code measures its crons on the monotonic clock instead of the wall clock, it would fire late, by the time asleep.
  Then a scheduled prompt has to become a `swarmbox power wake` that types it instead, at the cost of firing twice.
- **OpenCode**: measure it with a provider (its background tasks, if any, and what it says after them).
- **Events instead of polls**: a CI that calls a webhook on the host's front door wakes the VM without any periodic wake. That is
  the host's side, and it needs authentication.
- The Web Studio shows a wait as an idle agent with `⟳n` background tasks (a monitor too, now). It does not show the
  declared waits or the agent's scheduled prompts. `swarmbox power` and `swarmbox power waits` show them all.
