# The Sysop: Time, Triggers, Memory and a Channel to You (Design)

Status: **implemented (2026-11-27)**. Builds on the resident brain ([sysop-resident-brain-design.md](sysop-resident-brain-design.md)): a
goal no longer pays a start, so the host can wake the brain often.

## 1. Purpose

The sysop answered a goal and forgot the world until the next one. It could not watch an agent and act later ("when the quota comes back, tell
it to go on"): its only workaround was to ask an agent in a tab to keep a timer of its own (Claude Code's `CronCreate`), which lives in the
memory of that session and acts through no policy, audit or panel. The CLIs' own schedulers are no answer either: Claude Code's lives in its
process, Antigravity's holds the turn open ([spikes/resident-brain.md](spikes/resident-brain.md) section 2).

What this adds, all of it owned by the host (the service), whatever the brain:

| Tool | What it is |
|---|---|
| `schedule` | a goal at a time: a cron line, an interval, or once |
| `trigger` | a goal when a tab changes: its state (blocked, idle, working, done), a text that appears on its screen, or the tab going away |
| `notify` | a message that reaches you even when you are not looking at the panel |
| `ask` | a question with buttons (or a free answer); the goal waits for it |
| `note` | the sysop's own notes, kept across goals, sessions and restarts |
| `read_file` | a log or a file of the box, read-only, the secrets removed: no `cat` typed into a tab |

And one change of the conversation: a message you send while a goal runs reaches that goal (**steering**) instead of waiting for it to end.

## 2. Automations (schedule and trigger)

### 2.1 The record

`<state>/sysop/automations.json`, private, written under a lock (`automations.lock`, flock) by whoever changes it: the MCP server (the brain
creates one), the CLI and the Web Studio (you pause, resume or cancel one), the service (it fires one). Each item:

```
{"id": "a3", "kind": "schedule" | "trigger", "name": "Test loop", "prompt": "...", "state": "active" | "paused" | "ended", "why": "...",
 "created": t, "goal": "the goal that created it", "source": "its source",
 "cron": "*/10 * * * *" | "every": 600 | "at": t,                       (schedule)
 "tab": "t8y", "label": "2:api", "when": "blocked" | "idle" | "working" | "done" | "text" | "gone", "text": "regex", "cooldown": 300,   (trigger)
 "expires": t, "max_runs": n | 0, "runs": n, "counted": n, "ok_runs": n, "failed_runs": n, "last": t, "next": t,
 "history": [{"run": 4, "goal": "a3-s-...", "t": t, "state": "done" | "failed" | "stopped" | "lost", "quiet": true | false, "summary": "one line",
              "error_code": "brain_quota"}]}
```

`runs` counts the runs that fired (the next run's number). The others are counted when a run's goal ends (`automations.record_run`):
`ok_runs`, the runs that did not fail; `failed_runs`, the ones that failed or were lost, whatever the reason; and `counted`, the ones
that count toward `max_runs`. A record kept before these counts has `counted` and `ok_runs` equal to its `runs`.

`history` holds the outcome of the last 50 runs (each summary cut to 200 characters), written by the service when a run's goal ends. What a
run found is read there, not only in the chat: the `list` action of the tools and `swarmbox-sysop automations` add `last: run 4 quiet: ...`
under each automation, and the Web Studio's automations carry the last 30 as `history` (the last one is how it last went).

### 2.2 The tools

`schedule(action=create, prompt, cron | every | at, expires, max_runs, name)` and `trigger(action=create, prompt, tab, when, text, cooldown, expires,
max_runs, name)`; `action=list | cancel | pause | resume` with `id` for both. The names and the shape follow Claude Code's `CronCreate` (a cron line,
a prompt), so a model knows how to use them.

- `cron`: five fields in the box's time zone (minute hour day month weekday: `*`, lists, ranges, steps). `every`: `90s`, `10m`, `2h`, `1d`
  (at least 60 s). `at`: `2026-11-27 14:10`, `14:10` (today, else tomorrow) or `in 20m`; once.
- `expires`: when it ends by itself; default 7 days for a schedule and 1 day for a trigger, at most 30 days. `max_runs`: 0 = until it expires.
- A trigger fires on a change, never on a state that only goes on: `when=blocked` fires when the tab becomes blocked; `when=text` when the
  text appears on a screen that did not show it at the last look. `cooldown` (default 5 min, at least 30 s) is the least time between two runs.
- `name`: a short name the user sees instead of the id (at most 40 characters, one line, no brackets or quotes). The tool asks the brain
  for one; without it, its kind and cadence ("Schedule every 1 min", "Trigger when 2:api becomes idle"), never the prompt's first words,
  which read as an instruction and not as a title. An automation made before names had none is named the same way
  when it is read. The listing and every line about it (`describe`) quote it: `a3 [active] "Test loop", every 10 min, ...`.
- At most 20 active automations.

### 2.3 Policy

- Creating one is a medium-risk action of the goal, rated and audited like `run`; at autonomy `full-auto` it goes at once.
- **A goal started by an automation cannot create another one without your approval**, at every autonomy level (the approval card of the
  panel; refused after `sysop.approval_timeout`): an automation must not grow automations.
- Cancel, pause and resume are low risk.
- Every change and every run is in the audit file (`automation` events) and in the panel's Events tab.

### 2.4 Firing

A thread of the service, apart from the goals (a schedule is due while a goal runs too), looks every 3 s at the schedules that are due and,
while a trigger is active, at the tabs (`swarmbox-tabs list`, and the screen only of a tab with a text trigger). A due automation becomes a goal of the queue with
source `schedule` or `trigger`; its text is framed: `[automation a3 (every 10 min, run 4, until 2026-12-04 10:00): ...]` then the prompt
and, for a trigger, what changed. One goal of an automation at a time: when its last goal still waits or runs, the run is skipped (the
Events tab says so).

**After downtime.** No schedule fires in the first 60 s after the service starts (`SWARMBOX_SYSOP_START_GRACE`), while the agent tabs
come back. Every 30 s, and at its end, the service writes its last sign of life to `<state>/sysop/alive.json`; the next start reads it to
tell how long it was down. A schedule that was due while the sysop was down fires **once** after the grace, never once per missed time
(its next time is then in the future), and its reason says it is late: `late: due 00:24, the sysop was down 2 min` (in the frame and in
`run_fields`, with `late: true`). A run that fires late (held by the grace or by a restart) starts an `every` schedule's times again from
itself, and a cron line skips a time less than half its period away, so the next run is never seconds after it. A schedule's run that
was still queued when the sysop died is not queued again: it is a `lost` line in the history, and the schedule fires once after the grace,
said late, instead (the two would be one schedule running twice). An `at` overdue by more than an hour does not run: it ends with `missed: due 09:00, the sysop was down
5 h` (why code `missed`) and one `ended` row in Events.

The frame is for the brain. The run is also data on the goal (`state.json`, the `state` event of `running` in its events and the `goal` line
of the audit), so nothing has to read the frame: `automation` (the id), `automation_name`, `automation_kind`, `run` (its number), `run_of`
(`max_runs`, 0 for no limit), `every` (seconds) or `cron` or `at`, `until` (when it expires) and `reason` (what changed, a trigger). The Web
Studio's snapshot passes them on per turn (times in ms), with `auto_head` (the frame's text) kept for goals written before these fields.
In the conversation the next goals are given (history.py), a run is the sysop's own automation, never the user's words:
`your schedule "Test loop" ran (run 4). Its prompt (yours): "..."`.

**A quiet end.** A run that finds nothing new ends with `done(summary, quiet: true)` and one short line (the source notes of `schedule` and
`trigger` tell the brain so). `quiet` is taken only in a goal an automation started: in a goal the user typed it is refused with the reason
(a user's question always gets an answer), and the brain calls `done` again without it. The goal keeps `quiet` (`done.json`, `state.json`,
the final `state` event, the audit) and its history line says so; the Web Studio's snapshot marks the turn `quiet` so the chat can show it
as a line instead of a reply.

**Quiet is earned** (a fold the user can trust). Quiet is the exception: the source notes and the `quiet` description say a run that
acted, or whose prompt asks for a report, is never quiet, and "when in doubt, not quiet". The brain has a reference point for "nothing
new": the first line of a run carries the automation's previous run (`previous: run 11 quiet: alpha and beta unchanged`), and the
conversation history marks quiet runs `(quiet)`. The host checks it twice:
- `mcpserver.Server.call()` records each successful effect (`mcpserver.effect()`): `run`, `input`, any `tab` action, `worktree` merge and
  remove, `schedule`/`trigger` create, cancel, pause and resume, `say`, `notify` and `ask`. Reads, `note` and `answer` are not effects.
  `done(quiet: true)` after an effect, or with a summary of several lines or over 160 characters, is refused once with the reason; a second
  try is taken but stored loud, with `quiet_refused: [...]` in `done.json` for diagnosis.
- `service.finish` checks the same again from `calls.jsonl` and clears `quiet` when it finds an effect (`brain.quiet_cleared` in the goal's
  state says why), for a brain or a server that got past the first check.

**In the chat** (public/app/sysop-chat.js `renderTurn`, `foldRuns`). A run is one dim line, never a card: clock (schedule) or bolt
(trigger) · name · `run N` · start time, worded by the page from those fields in its own language (an old goal reads its id and run number
from `auto_head`). The line is a disclosure button (click, Enter, Space, tap; `aria-expanded`, `aria-controls`) for the prompt, and for a
quiet run its one line; nothing opens on hover. A run that is going shows its live step on the same line. A quiet run has nothing under its
line; a run with news (or one that failed) has its reply under it, as any Sysop reply. Consecutive quiet runs of one automation fold into
one line, `12 runs, nothing new · last 14:32`, which opens to each run's number, time and one line.

An automation whose time passed, whose runs are done or whose tab is gone (a trigger) ends with the reason.

**2.5 A run limit counts the runs the user got.** `max_runs` counts `counted`, not the runs that fired. A run that failed for a reason of the
host or the brain does not count: lost in a restart (`lost`, `lost_run`), the service stopping, an internal error, a full disk or queue,
any `brain_*` code (quota, login, overload, timeout, the breaker's `brain_paused_*`) and `incomplete` (a turn with no accepted `done`). So
"stop after 6 runs" with one run lost and one out of quota fires 8 times and gives the user 6. A run that failed in its own work (no code, or
another one) counts. The limit is reached when the 6th run that counts ends, not when it fires: `expire()` ends the automation at the next
turn of the timers (`done: 6 runs`), and the history keeps all 8. Every automation still ends at `expires`, so a schedule whose runs always
fail does not run for ever. When runs were made again, the frame says which of the limit a run is: `run 8, the 6th of 6 that count`.
The automation's system events carry the counts (`event_fields`: `ok_runs`, `failed_runs`, `counted`).

The Web Studio words them (sysop-mission.js `runsMade`, `limitWord`): a live schedule with a limit reads `3 of 6 runs`, the runs that
ended and count, whatever runs now (`stops after 6 runs` before the first ended), and `1 failed` beside it; an ended one reads
`ended 11:32 · after 6 runs · 2 failed` in Now and `6 runs · 2 failed` in Events. Without a limit the count is the runs that did not fail.

**A brain that cannot work pauses them (the brain breaker, service.py `brain_breaker`).** A brain that is logged out or out of quota fails
every run the same way, so a 1-minute loop would leave a failed turn every minute. The service counts the goals, of any source, that fail in a
row with one brain error class (`brain.error_class`: `login`, the "not logged in" failure; `quota`, a usage, rate or credit limit). At the 3rd,
every active automation pauses with `paused_by: "brain"` and `why: "brain: not logged in"` (or `"brain: out of quota"`), and the user is told
once: one `notify` (warn), one `automation` system event of phase `paused` (`ids` lists them), and the reply of that 3rd goal, whose
`error_code` is `brain_paused_login` or `brain_paused_quota` (the Studio translates it). A failure of another kind, or a stop, leaves the
count as it is. The next goal that succeeds (typed, most likely) ends the count and resumes what the breaker paused, with one `resumed`
system event; an automation a person or the sysop paused stays paused, and a pause or resume by hand drops the breaker's mark. The mark is
in automations.json, so a restart of the sysop still resumes them on the next success.

## 3. `notify`

`notify(text, level=info | warn | urgent)`: written to the Events of the panel (`system_events.jsonl`, kind `notify`), shown as a toast in
every open Web Studio, and as a browser notification when the page allows it (the Web Studio asks once, from Settings → Sysop). `urgent` also
keeps the toast until it is closed. It counts as a step.

## 4. `ask`

`ask(question, options=[...], seconds=300)`: the goal writes `pending_question.json`; the panel shows the question with one button per option
and a field for another answer (the Web Studio, and `swarmbox-sysop answer TEXT` from any shell); the answer comes back as the tool's result.
No answer in `seconds` (at most 1800, and never past the goal's time budget): the result says so and the brain decides. Stop ends the wait.
A question is not an approval: it decides nothing by itself and the policy still rates what the brain does with the answer.

## 5. `note`

`note(action=write | read | list | delete, name, text)`: `<state>/sysop/notes/<name>.md`, at most 50 notes of 4000 characters. Each goal's
message starts with the list of notes (name and first line), so the brain knows what it kept; it reads one in full with `read`. The notes
are the sysop's, not the user's: + New does not remove them; `swarmbox-sysop notes [rm NAME]` lists or removes them.

## 6. Steering

A goal typed or spoken while another runs (sources web, panel, cockpit and voice; not cli or agent, whose scripts expect a queue) is first offered to the running goal: the MCP server adds
it to the result of the brain's next tool call (`[the user wrote while you were working: "..."]`). Delivered: that message's own goal ends
`done` ("passed to the goal that was running"). Not delivered when the running goal ends (no tool call came): it runs as a goal of its own,
first in the queue. Goals of automations never steer. A goal typed during a schedule or trigger run is steered into the run too: the
message comes with its goal id (`- goal fb-3: "..."`), a pending one ends a running `wait` early, and the brain answers it with
`answer(goal, text)` (`answers.jsonl` of the run). Only an answer ends that message's goal `done`, with the answer as its summary (its own
turn in the chat); one the run took but did not answer runs as a goal of its own, first in the queue, when the run ends.
A timer run waiting in the queue holds no message back: a message is steered into the running goal unless a goal of the user's waits, and
a goal that is not an automation's is queued ahead of the queued timer runs, behind the other goals, in order.

## 7. `read_file`

`read_file(path, lines=200, start=false)`: a file of the box read without a tab (a log, a config, a report), its last lines (or its first),
at most 1 MiB and 1000 lines; a folder gives its entries (name, size, time). The text passes the one secrets filter of the box
(`swarmbox-tabs redact`, the filter of every screen) and comes framed as untrusted data, as a screen does. Refused, whatever the path or
a link says (the real path is judged): the logins and keys of the box and of its agents (`~/.ssh`, `~/.claude`, `~/.gemini`, `~/.codex`,
`~/.config/gh`, `~/.aws`, ...), files named like credentials (`.env`, `*.pem`, `*.key`, `auth.json`, `.netrc`, ...), the environment and
memory of a process, `/etc/shadow`. It reads, never writes, so it waits for nobody; every call is in the audit.

## 8. Where it lives

| Part | File |
|---|---|
| record, cron, intervals, firing rules | `automations.py` |
| notes | `notes.py` |
| tools | `mcpserver.py` (`schedule`, `trigger`, `notify`, `ask`, `note`, `read_file`; steering in `call`) |
| the secrets filter for read_file | `container/scripts/swarmbox-tabs.py`: `redact` |
| firing, trigger watcher, steering, preseed | `service.py` |
| CLI | `cli.py`: `automations`, `automation cancel|pause|resume ID`, `answer TEXT`, `notes` |
| panel | `container/web/herdr`: `sysop-store.mjs` (snapshot), `routes-system.mjs` (`/api/sysop/automation`, `/api/sysop/answer`), `public/app.js` |
