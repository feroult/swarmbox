# Power: may the box sleep now

A box that runs in a virtual machine of its own (a cloud service built on SwarmBox, for one) costs money while the VM runs, and
saves it while the VM is suspended (its memory kept) or hibernated (its memory written to disk). `swarmbox power` tells the host
when that is safe: when no agent works and nobody uses the box, and when the box must run again for something it scheduled.

The host gets the minimum it needs to decide, and nothing else: a yes or no, when to ask again, and the next wake. The reasons stay
in the box. What the host gets is a contract of its own, [contracts/power-v1](../../contracts/power-v1/README.md).

The [core](core.md) decides, and works with the Web Studio off. Everybody else is a client of its group `power`
([box-v1](../../contracts/box-v1/README.md), "Sleep"): the command `swarmbox power` in the box ([commands.md](commands.md)), the Studio,
the bots, an agent's hooks. The rules are in `container/core/power.mjs` and `waits.mjs`, what the machine itself says (its processes,
terminals and clocks) in `machine.mjs`. What was asked is kept in the state folder of the core, so it holds over a restart of the box.

## The handshake

On the machine that runs the box, the host runs:

1. `swarmbox power state --json` every `recheck_after_s` seconds. Nothing changes in the box.
2. When `suspendable` is true and its own policy says sleep, `swarmbox power prepare --json`. The box checks again. On `veto` the
   host asks again after `retry_after_s`. On `go` the box has written its disks out (`sync`) and marked itself as about to sleep.
   The host then freezes the VM.
3. If the host does not freeze it after a `go`, it runs `swarmbox power abort --json`.
4. When the VM runs again, the host runs `swarmbox power resumed --json`. The box starts its grace period over, so a woken box stays
   up for at least that long.

`swarmbox power` never starts a box. A box that is not running answers `{"err": "not_running"}` with exit 3. Any error, or no
answer, means: do not suspend.

The host must keep the box reachable while it sleeps. A request for the Web Studio, a preview or the app's API arriving at the host's
front door wakes the VM, and is held until the box answers. That front door is the host's: the box does not listen for it.
Some of those requests come from no person: [background requests](#background-requests-what-an-open-page-sends-by-itself) are
marked, so the front door need not wake the VM for them.

## What keeps the box awake

| Kind | When |
|---|---|
| `agent` | A session's agent works, in a chat or in a terminal, as the box reads it (a `working` that says it waits on background tasks is idle, and a `wait`). It must not be possibly stuck ([stuck-detector.md](stuck-detector.md)): a stuck agent that still computes counts as a `job`. A box that cannot see its terminals or chats counts as busy. |
| `human` | Input on any terminal of the box less than 10 minutes ago (the read time of `/dev/pts/N`, the idle time `w` shows; the read a terminal gets as it starts does not count). This covers the Web Studio's terminals, `swarmbox` attach and the cockpit. Also: a client of the core that says it is in the foreground (the Studio does for its pages) and changed less than 30 minutes ago, or a preview visited less than 10 minutes ago. |
| `job` | A [job](core.md) of the core runs (a merge, an install, a push). Also: the box's processes used more than 0.25 cores on average since the previous answer (over one second when that was just now): a build, tests, a model, a server under load. An idle dev server does not count. It sums the processes of the box's own PID namespace, including the ended children they collected, and not the cgroup's `cpu.stat`: a box whose cgroup is not its own (cgroupfs without delegation, or a box inside a box) would read its host's. |
| `wait` | Something an agent waits on that a frozen VM would freeze, for as long as the mode says ([Waits](#waits-what-an-agent-waits-on)). |
| `hold` | `swarmbox power hold 2h [reason]` keeps the box awake for that long, at most 7 days; `release ID` ends it. A program holds the box the same way and says it again before the time is over, so one that died keeps nothing awake: the bots do, for 2 minutes at a time, while one of them works. |

With no blocker the box is quiet. After 2 minutes of quiet it is `suspendable`. Any blocker ends the quiet.

A client says that somebody is there on the socket it listens on (`here`), and is forgotten with that socket. The Studio's server says
it for all its pages and previews (`container/web/herdr/presence.mjs`), with nothing about who or what.

## Background requests: what an open page sends by itself

An open Web Studio page sends requests that no person caused: a badge it keeps current, the hourly update check, a socket that
reconnects by itself. A front door that wakes the VM at every request cannot tell them from use, and a page left open keeps the VM
from ever sleeping (seen on a hosted box: a visible tab nobody used polled `/api/previews` every 30 s and kept its VM up for hours).

The pages mark them ([power-v1, Background requests](../../contracts/power-v1/README.md#background-requests-since-12)):
the header `X-SwarmBox-Background: 1` on a fetch, the query parameter `swarmbox_background=1` on a WebSocket (a browser cannot add
a header to one). A click, a key, a page load or a tab that shows again never sends the mark. `public/app/background.js` holds the
helpers; what sends the mark:

| Page | Request | When |
|---|---|---|
| Studio | `GET /api/previews` (the Previews badge) | every 30 s while the page shows; see below |
| Studio | `GET /box/v1/box/updates` | every hour while the page shows (a hidden tab skips the hour, and reads when it shows again if the last read is an hour old) |
| Studio | `GET /box/v1/worktrees/status` (a worktree card's work) | when a card's status is due: a minute old, or an agent's turn ended |
| Studio | the git and worktree popovers' reads | every 4 s while one is open and the page shows |
| Studio | `GET /box/v1/jobs/<id>` | while a job or a push the person started runs |
| Studio | `GET /box/v1/browser`, `/box/v1/mcp`, `/box/v1/logins` | while Settings › Browser, an MCP login or an agent's sign-in is open |
| Studio | `/ws/events`, `/ws/pty/<id>` | a reconnect a timer sends, after the socket closed |
| Previews, Browser, Usage pages | their polls, the Browser page's reconnect | every 5 s, 1.5 to 10 s, a minute, while the page shows |

A page that gets `503` (or any failure) for a background request keeps what it shows: no toast, no error line, no retry of its
own. Its timer asks again at its usual pace, and the badge or the list is only out of date until the box answers.

**The sockets.** The Studio holds two kinds of WebSocket: the events socket (`/ws/events`) and a terminal's (`/ws/pty/<id>`).
Read from the code, not yet measured on a hosted box: a VM that sleeps under an open socket freezes it; whether the browser then sees
it close depends on the front door (an idle timeout, a proxy that drops what it cannot reach). When it does close:

- the events socket waits 1.2 s, then twice as long after each failure, a minute at most, and each of these reconnects is marked.
  Against a front door that answers `503` it knocks once a minute;
- a terminal's socket waits for a hidden tab to show again. In a visible tab it reconnects within 3 s, marked, and once it has been
  down for a minute it tries every 30 s;
- a key, a click, the window's focus or the tab showing again reconnects both at once, without the mark: a person came back, and
  the front door wakes the VM for them.

A reconnected events socket of a visible page also tells the gateway it is in the foreground. A reconnect the timer sent says so
(`quiet`), and it stays in the foreground without counting as somebody who did something: a page left open does not renew the `human` blocker each time
the VM wakes for a schedule.

**The Previews badge slows down.** It is read when the page loads and when it shows again, then every 30 s while the person used
the page (a key, a pointer, a wheel) in the last 10 minutes, every 5 minutes after that, and at once on the next input after such a
quiet spell. With the mark, a front door does not count these polls anyway; the slower pace is for front doors that ignore the
mark, and for the box: a page left visible on a desk all night reads 12 times an hour instead of 120.

## The host's mode

`state` and `prepare` take `--mode conservative|balanced|aggressive` (default `balanced`). The host can tie it to a plan or a time
of day. It sets how soon after people stop using the box it may sleep:

| | conservative | balanced | aggressive |
|---|---|---|---|
| grace before `suspendable` | 10 min | 2 min | 1 min |
| no terminal input for | 30 min | 10 min | 5 min |
| a foreground client inactive for | 60 min | 30 min | 10 min |
| no preview visit for | 30 min | 10 min | 5 min |
| awake for a wait | until it ends | 30 min, then wakes | wakes only |

A working agent, a hold, a busy CPU and a wake about to be delivered keep the box awake in every mode. A `SWARMBOX_POWER_*` setting
of the box wins over the mode. The mode goes in and nothing comes out: the answers are the same.

## Wakes: carrying on later

An agent's own timers (`sleep`, `setTimeout`, a scheduled wakeup) are measured with the monotonic clock, which stops while the VM is
suspended. Linux's `nanosleep` says so. A timer set for 20 minutes, with the VM suspended after 5, fires only after 15 more minutes
awake. Waking the VM at the time does not fire it: the box wakes, stays idle and sleeps again.

So the agent asks the box instead: `swarmbox power wake --in 20m "check the CI of the PR"` (or `--at 09:30`, or an ISO 8601 time).
The message is for the caller's own session (`HC_TERMINAL_ID`, or `--session`), in a terminal or in a chat. Its time counts in
`next_wake_at`, so the host wakes the VM for it. At the time, by the wall clock, the core says it to the agent, as the person would.

- **Once.** When the box fell just as it was typing the text, nobody knows whether the agent got it: it is not said again.
- A busy agent, or one with a question open, is tried again every 5 s, for an hour at most.
- It follows the session: over a restart of the box, a move to a worktree, a change of view. A session that is over drops it. One that
  is parked is not brought back for it.
- It is never typed into the shell an agent left behind.
- From 2 minutes before its time until it is said, it keeps the box awake.

A wake **without a text** only has the box awake at a time (from 2 minutes before to 3 after). That is how the bots ask for the next of
their routines: the core knows no routine.

The text stays in the box. The host learns only the minute. `swarmbox power` lists what was asked, and `release ID` cancels one. The
agents learn the command from the box's notes (`container/config/agent-notes.md`).

## Waits: what an agent waits on

An agent that waits on a process (a watch on a CI run, a deploy, a download) or on a timer of its own looks idle. A suspend then
freezes the wait, and a CI run that ends outside is seen only when the VM wakes for something else. The box keeps **waits** for
these ([what was measured](#what-was-measured), and why). A wait comes from one of three places, the surest
first:

- **declared**: `swarmbox power wait --every 1m --max 2h --pid PID "the CI of PR 12"`. The agent says it waits, how often the
  process polls, and for how long: 2 h by default, at most 7 days, or until process PID ends. `release ID`
  ends it. The agents learn it from the box's notes.
- **from the agent's hooks**: Claude Code tells the box about its `Monitor` tasks and its scheduled prompts (`CronCreate`,
  `ScheduleWakeup` and `/loop`) through hooks the box passes it (`agent/power-hooks.json`, read by `agent/power.py`). Those keep
  ids, kinds, cron expressions and times, nothing else. A scheduled prompt is a wait at its exact
  time, with the delay Claude Code adds to a recurring cron. It goes with the session or the agent's process.
- **guessed**: a session whose agent says it awaits background tasks it started (Claude Code's `1 shell still running`, as
  `background` reads it). Claude Code itself tells a server it recognizes from a wait, by its command. A server it does not
  recognize is a wait too, and the box cannot tell: this is the one source it guesses.

A wait with a span keeps the box awake for as long as the mode says: until it ends (conservative), 30 minutes
(`SWARMBOX_POWER_WAIT_AWAKE_S`, balanced) or not at all (aggressive). After that it puts a wake in `next_wake_at` every 15
minutes (`SWARMBOX_POWER_WAIT_WAKE_S`, or the host's `--min-sleep`, or the wait's own `--every` when it is longer). A box woken
for it stays up 2 minutes (`SWARMBOX_POWER_WAIT_WINDOW_S`), or the wait's `--every` plus 30 s, so the poll can run. The poll's
own timer resumes where it was. If the CI ended, the process ends, the agent is notified and works, and that keeps the box
awake. A guessed wait or a monitor lasts 6 hours at most (`SWARMBOX_POWER_WAIT_MAX_S`). A guessed wait ends when the agent
no longer says it (the task ended, or the user wrote to it).

A wait at a time (an agent's scheduled prompt) wakes the VM at that minute, and keeps it awake from 2 minutes before to 3 minutes
after, for the agent's own scheduler to fire. That relies on Claude Code checking its crons against the wall clock. It fired on
the second of the minute when measured, but nobody has yet suspended a VM across one (see [Still open](#still-open)).

The rules behind this, and why:

- **The policy is the box's, and the facts stay in it.** The host gives its mode and `--min-sleep`; the box decides `suspendable`.
  A host that decided from a reported wait would have to follow a signal that changes between versions of Claude Code, and would
  learn every minute what the agents do.
- **`risk` only with `SWARMBOX_POWER_EXPLAIN=1`**, like `blockers`. It is `wait` only for a guessed wait: a declared wait or one
  from the hooks has its wakes in `next_wake_at`.
- **First awake, then wakes.** Most CI runs and deploys end within the first 30 minutes (balanced). After that a wake every 15
  minutes bounds both costs: a wrong guess (a server Claude Code did not recognize) costs at most 24 wakes in 6 hours, a right one
  learns its result 15 minutes late at most.
- **The agent's own words before the box's guesses.** Claude Code's message is its own call on server against wait. The process
  tree (the foreground and the background look the same) and the transcript (a private format that holds content) are not read.
- **The adapter is the addon's.** Reading Claude Code's hooks is in `agent/power.py` of the Claude addon; `swarmbox power hook
  AGENT` is generic, so another agent with hooks needs only its own adapter.
- **Codex keeps `STATUS=none`** in its `agent.conf`. It reports OSC 7501 anyway and `swarmbox-tabs` passes that on, so a Codex turn
  keeps the box awake. Changing `STATUS` would change the sysop's sentinel and transcript reader.

### What was measured

Claude Code 2.1.341 and codex-cli 0.173.0 (2026-12-10), in a private herdr-core, never the live one. The status is the OSC 7501
status as `hc get` gives it.

| What Claude Code's turn left | Status after the turn | The box reads |
|---|---|---|
| nothing, or `python3 -m http.server` in the background | `done`, no `msg` | idle |
| a background `sleep 90; echo CI-FINISHED` | `working`, `1 shell still running` | idle, a guessed wait |
| an inline server, a socket that only listens, a process that prints `Serving HTTP on …` | `working`, `1 shell still running` | idle, a guessed wait |
| a `Monitor` | `working`, `1 monitor still running` | idle; a wait from the hooks |
| a background shell and a `Monitor` | `working`, `1 shell, 1 monitor still running` | idle; waits |
| `CronCreate`, or `/loop` with `ScheduleWakeup` | `done` | idle; a wait at its time, from the hooks |
| a foreground `curl` that never answers | `working`, no `msg` | working, until stuck (10 min) |

The box reads these through the Claude addon's `IDLE_MSG` (`container/addons/claude/agent/agent.conf`):
`[0-9]+ (shells?|monitors?)(, [0-9]+ (shells?|monitors?))* still running`. A `working` whose `msg` matches it whole is idle, and
the numbers in it, added up, are the tab's `background` (`effective_status` in `container/scripts/swarmbox_agents.py`).

- **Claude Code tells a server from a wait by its command, not by what it does.** `python3 -m http.server` gave `done` three times
  out of three; an inline HTTP server that answers the same gave `1 shell still running`. A port or a banner did not matter.
- **The count covers the background tasks started since the user's last prompt that still run.** A turn a task's notification
  starts keeps them counted; the user's next prompt resets the count to `done`, though Claude Code still notifies the agent when
  they end. When a task ends, Claude Code starts a turn by itself (`working`, then `done` or `N … still running` again).
- herdr-core keeps one record per live background task, servers included (`hc get` → `records`, `app` `claude-code`), gone when
  the task ends. `~/.claude/sessions/<pid>.json` says `busy` during a turn and `shell` between turns while shells run.
- Every Bash call, foreground or background, is a `bash` child of the agent in a session of its own: the process tree cannot tell
  them apart.
- `CronCreate` is session-only even with `durable: true` (it writes only `.claude/scheduled_tasks.lock`). `ScheduleWakeup` rounds
  to a minute of the wall clock. Both fired on the second, in a turn of their own, and share one scheduler.
- Claude Code's Bash tool refuses a foreground `sleep 150`: a long foreground wait is a network call or a build.

What Claude Code's hooks carry (a settings file passed with `--settings`; its hooks are added to the user's):

- `PostToolUse` of a background `Bash`: `tool_response` has `backgroundTaskId`, `backgroundOutputPath`. Of `Monitor`:
  `taskId`, `timeoutMs`, `persistent`. Of `CronCreate`: `id`, `humanSchedule`, `recurring`, `durable` (false), `nextFireAt` (ms),
  `maxAgeMs` (30 days); a recurring cron's `nextFireAt` is delayed by a fixed amount (`*/7` made at 01:07 gave 01:16:51). Of
  `CronDelete`: `id`. Of `ScheduleWakeup`: `scheduledFor` (ms), `clampedDelaySeconds`, `wasClamped`.
- `Stop` (every turn's end, including those a notification or a cron starts): `background_tasks` (`id`, `type` shell or
  monitor, `status`, `description`, `command`) and `session_crons` (`id`, `schedule`, `recurring`, `prompt`, `loop`; a
  `ScheduleWakeup` shows as a one-shot cron with `loop: true`). A server is listed like any shell. A cron that fired or a monitor
  that ended is no longer listed.

Codex reports OSC 7501 with `app` `codex` (`idle`, `working`, `done`, no `msg`). A foreground wait is `working` throughout. It has
no background task that wakes it: a process it starts with `nohup … &` is something it will not act on until someone writes to it.
OpenCode 2.4.3 answers the box's probe with `states=idle,working,done,blocked,error`; its background tasks are not measured.

### Still open

- Suspend a VM across an agent's scheduled prompt and see whether it fires within the 3-minute window. If Claude Code timed its
  crons on the monotonic clock, it would fire late by the time asleep, and a scheduled prompt would have to become a
  `swarmbox power wake` instead.
- OpenCode with a provider: its background tasks, if any, and what it says after them.
- Events instead of polls: a CI that calls a webhook on the host's front door would wake the VM without periodic wakes (the host's
  side; it needs authentication).
- The Web Studio shows a wait as an idle agent with `⟳n` background tasks; it does not show declared waits or scheduled prompts.
  `swarmbox power` shows them.

## The next wake

`next_wake_at` is the earliest time asked for or scheduled: a message, the next routine of a bot, a wait. It is rounded down to the
minute. The host wakes the VM before it, allowing its own resume time. `wake_tolerance_s` is how late the box may still run it. What
came due while the box slept runs by the rules of who asked: of the Sysop's automations, an `every` is not caught up, and an `at` overdue
by less than an hour runs ([sysop-design.md](sysop-design.md)).

## What the host learns

- Without `SWARMBOX_POWER_EXPLAIN=1`: `suspendable`, `recheck_after_s`, `next_wake_at`, `wake_tolerance_s`, the box's clock and the
  contract version.
- With it: also `blockers`, the kinds above in a fixed order, and `risk`. `risk` is `wait` while a guessed wait lasts (a
  suspend now may freeze something the box guessed an agent waits on), else `none`. No tab, agent, path, count or reason is
  included.

A wait adds nothing else: its wakes are minutes in `next_wake_at`, like a routine's.

`swarmbox power` with no argument shows a person in the box the full reasons (which agent, how long ago someone typed, the holds'
reasons) and what the host learns. `swarmbox power log` shows the last 200 answers exactly as they were sent.

## Settings

Environment variables of the box (`swarmbox env add NAME` passes one in):

| Variable | Default |
|---|---|
| `SWARMBOX_POWER_GRACE_S` | 120 |
| `SWARMBOX_POWER_HUMAN_IDLE_S` | 600 |
| `SWARMBOX_POWER_FOREGROUND_IDLE_S` | 1800 |
| `SWARMBOX_POWER_TRAFFIC_IDLE_S` | 600 |
| `SWARMBOX_POWER_CPU_BUSY` | 0.25 (cores) |
| `SWARMBOX_POWER_WAIT_AWAKE_S` | by the mode |
| `SWARMBOX_POWER_WAIT_WAKE_S` | 900 (or the host's `--min-sleep`) |
| `SWARMBOX_POWER_WAIT_WINDOW_S` | 120 |
| `SWARMBOX_POWER_WAIT_MAX_S` | 21600 |
| `SWARMBOX_POWER_EXPLAIN` | 0 |

## The box notices its own sleep

Every 5 seconds, and before every answer, the core compares the kernel's two clocks. `CLOCK_BOOTTIME` counts the time the machine was
suspended and `CLOCK_MONOTONIC` does not. When the first has gained more than 5 s on the second, the box slept. A clock of the wall that
is more than a minute ahead of what a look takes says the same, for a freeze that the guest's clocks do not show.

Then the quiet and the CPU mark of before are forgotten, as with `resumed`, and the core tells every client once: `box.resumed`, with
the last moment before the sleep. The terminals are still coming back at that moment, so a message that came due meanwhile is said at
the next look.

Without this, a host that misses `resumed` (its control plane restarted, a lost call) would read the quiet the box had before it slept
and suspend at once a box that had just woken for a schedule. `resumed` stays as the host's own signal.

Two more rules follow from a clock that stands still. A deadline is compared with the wall's clock. And a time that a person has to
answer in begins again after a sleep: the countdown before the Sysop acts, an approval, a question. The time budget of a goal does not
run while the box sleeps.

## A policy for the host (suggested)

- **Call `prepare` before the hypervisor's suspend**, and suspend only on `go`. In the VM, a `systemd-sleep` hook
  (`/usr/lib/systemd/system-sleep/swarmbox-power`) calls `swarmbox power resumed --json` in its `post` phase. That makes the
  resume signal part of the VM, whatever happens to the control plane. A `pre` hook cannot veto a suspend that has already begun,
  so the veto must come from `prepare`, before the API call.

  A sketch, not tested on a cloud VM (rootless Podman needs the user's runtime folder):

  ```sh
  #!/bin/sh
  # /usr/lib/systemd/system-sleep/swarmbox-power: $1 is pre or post
  U=agent   # the user that runs the box
  [ "$1" = post ] && runuser -u "$U" -- env XDG_RUNTIME_DIR="/run/user/$(id -u "$U")" swarmbox power resumed --json > /dev/null 2>&1
  exit 0
  ```

  The box notices the resume by itself anyway (above); the hook makes the grace start at once, not at the host's next question.

- **Do not suspend for a short sleep.** When `next_wake_at` is less than about 15 minutes away, suspend and resume cost more than
  they save: on GCP, each takes 15 to 30 s and writes the memory to disk. Tell the box your own threshold with `--min-sleep`, so a
  wait wakes the box no more often than that.

- Suspend soon after `suspendable` turns true. Where the memory stays in the host's RAM (a local hypervisor), resume takes about a
  second. On GCP, whose suspend writes the memory to disk, it takes 15 to 30 s, which the front door must cover.
- Hibernate (or snapshot to disk) when the box has slept for a while, or when `next_wake_at` is far off or null.
- Wake at `next_wake_at` minus the resume time minus a margin (90 s is a good start on GCP). The resume time is the host's to measure.
- Keep explicit states (running, suspending, suspended, resuming). A request that arrives while the VM is suspending waits for the
  suspend to end and then resumes it: the cloud API refuses a second operation while one is running.
- At the front door, hold the request while the VM resumes. A browser can get a light "waking up" page that reloads when the box
  answers. An API call or a webhook can be held and retried, so it never gets a 502. Hold a WebSocket too, and pass it on when the box answers: the
  Studio shows the wait by itself ([below](#what-the-person-sees-while-the-front-door-holds)), and what a person typed into a held
  terminal socket is sent then.
- **Background requests** (`X-SwarmBox-Background: 1`, or `swarmbox_background=1` in a WebSocket's URL;
  [above](#background-requests-what-an-open-page-sends-by-itself)): for a sleeping VM, answer them without waking it, `503` with a
  `Retry-After` of a minute or so, which the pages take quietly. Do not count them as activity of an awake VM, and do not let them
  hold off a suspend. Wake the VM for any request without the mark: the box still decides, with `state` and `prepare`,
  whether people use it. A host that ignores the mark loses only sleep.
- Learn when people come back only from what the host's front door already sees (the requests that woke the VM), if at all. The box
  does not report it.

## What the person sees while the front door holds

A front door that holds the requests of a waking VM (7.3 s on one hosted box) holds the WebSockets too, so a page with no check of
its own shows nothing meanwhile: no "reconnecting", no echo of the keys.

The Studio checks, when it comes back into view, gets the focus, or gets its first key or click after a minute without
input, that the box answers: a ping on the events socket, which the gateway answers at once (`public/app/conn-probe.js`). Any
message from the socket counts as an answer.

- **3 s without one** (6 s just after the page comes back into view): the [connection card](web-terminal.md#when-the-box-does-not-answer) shows, neutral. The page cannot know why
  the box is slow (a VM that wakes, a slow network), so it does not say. It goes as the first message arrives.
- **The terminal stays as it was.** What is typed goes into its open socket, which the browser keeps and sends when the front door
  passes the connection on, so nothing typed is lost. A front door that drops a held socket instead loses what was typed into it.
  The terminal dims, and typing waits, only when its socket closes.
- **4 s without one**: the events socket is let go and a new one opens; nothing is lost with it. This catches a connection that is
  frozen or gone without waiting for TCP, which can take minutes. To the card it is the same outage, counted from the ping. A socket
  that does not open in 12 s is let go too, and tried again.
- **The terminal's socket gets a ping too**, and is replaced after 4 s only when the box is heard on another connection, so that one is
  dead. With the whole box silent it is kept 30 s, longer than a GCP resume (15 to 30 s), for what was typed into it.
- A socket that closes meanwhile starts the same card, with the backoff of
  [background requests](#background-requests-what-an-open-page-sends-by-itself).