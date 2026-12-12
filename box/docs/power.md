# Power: may the box sleep now

A box that runs in a virtual machine of its own (a cloud service built on SwarmBox, for one) costs money while the VM runs, and
saves it while the VM is suspended (its memory kept) or hibernated (its memory written to disk). `swarmbox power` tells the host
when that is safe: when no agent works and nobody uses the box, and when the box must run again for something it scheduled.

The host gets the minimum it needs to decide, and nothing else: a yes or no, when to ask again, and the next wake. The reasons stay
in the box. The contract is [contracts/power-v1](../../contracts/power-v1/README.md); the command is `swarmbox-power`
(`container/scripts/swarmbox-power.py`).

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
| `agent` | A tab's agent says `working`, as the box reads it (a `working` that says it waits on background tasks is idle, and a `wait`). The tab must not be possibly stuck ([stuck-detector.md](stuck-detector.md)): a stuck agent that still computes counts as a `job`. A box whose tabs cannot be read counts as busy. |
| `human` | Input on any terminal of the box less than 10 minutes ago (the read time of `/dev/pts/N`, the idle time `w` shows; the read a terminal gets as it starts does not count). This covers the Web Studio's terminals, `swarmbox` attach and the cockpit. Also: a Web Studio or app client in the foreground whose presence changed less than 30 minutes ago, or a preview visited less than 10 minutes ago. |
| `job` | The box's processes used more than 0.25 cores on average since the previous answer: a build, tests, a model, a server under load. An idle dev server does not count. It sums the processes of the box's own PID namespace, including the ended children they collected, and not the cgroup's `cpu.stat`: a box whose cgroup is not its own (cgroupfs without delegation, or a box inside a box) would read its host's. |
| `wait` | Something an agent waits on that a frozen VM would freeze, for as long as the mode says ([Waits](#waits-what-an-agent-waits-on)). |
| `hold` | `swarmbox power hold 2h [reason]` keeps the box awake for that long, at most 7 days. `holds` lists the holds and `release ID` ends one. |

With no blocker the box is quiet. After 2 minutes of quiet it is `suspendable`. Any blocker ends the quiet.

The gateway writes the foreground and preview signals (`container/web/herdr/power-presence.mjs`) to `<SB_RUN_DIR>/power/`. Each
file holds two times and nothing about who or what.

## Background requests: what an open page sends by itself

An open Web Studio page sends requests that no person caused: a badge it keeps current, the hourly update check, a socket that
reconnects by itself. A front door that wakes the VM at every request cannot tell them from use, and a page left open keeps the VM
from ever sleeping. Seen on a hosted box (a VM on GCE whose front door wakes it at any request, 2026-12-11, from the host's access
logs): a Studio tab left visible on a Mac, with nobody at it, sent `GET /api/previews` every 30 s for about 4 hours, and the host
never suspended the VM though `swarmbox power state` said `suspendable`. When that tab went quiet for 3 minutes the host suspended
the VM, and the next poll woke it 11 s later. A tab sent `GET /api/box/update` once an hour, at the same minute (hidden or not),
which would wake a sleeping VM every hour.

Since power-v1 1.2 ([Background requests](../../contracts/power-v1/README.md#background-requests-since-12)) the pages mark them:
the header `X-SwarmBox-Background: 1` on a fetch, the query parameter `swarmbox_background=1` on a WebSocket (a browser cannot add
a header to one). A click, a key, a page load or a tab that shows again never sends the mark. `public/app/background.js` holds the
helpers; what sends the mark:

| Page | Request | When |
|---|---|---|
| Studio | `GET /api/previews` (the Previews badge) | every 30 s while the page shows; see below |
| Studio | `GET /api/box/update` | every hour while the page shows (a hidden tab skips the hour, and reads when it shows again if the last read is an hour old) |
| Studio | `GET /api/tabs/<id>/worktree` (a worktree card's work) | when a card's status is due: a minute old, or an agent's turn ended |
| Studio | the git and worktree popovers' reads | every 4 s while one is open and the page shows |
| Studio | `GET /api/jobs/<id>`, `GET /api/worktrees/push-job` | while a job or a push the person started runs |
| Studio | `GET /api/browser`, `/api/mcp`, `/api/agents/auth` | while Settings › Browser, an MCP login or an agent's sign-in is open |
| Studio | `/ws/events`, `/ws/pty/<id>` | a reconnect a timer sends, after the socket closed |
| Previews, Browser, Usage pages | their polls, the Browser page's reconnect | every 5 s, 1.5 to 10 s, a minute, while the page shows |

A page that gets `503` (or any failure) for a background request keeps what it shows: no toast, no error line, no retry of its
own. Its timer asks again at its usual pace, and the badge or the list is only out of date until the box answers.

**The sockets.** The Studio holds two kinds of WebSocket: the events socket (`/ws/events`) and a terminal's (`/ws/pty/<id>`).
Read from the code, not yet measured on a hosted box: a VM that sleeps under an open socket freezes it; whether the browser then sees
it close depends on the front door (an idle timeout, a proxy that drops what it cannot reach). When it does close:

- the events socket reconnected every 1.2 s, hidden tab or not, for as long as it failed. It now waits 1.2 s, then twice as long
  after each failure, a minute at most, and each of these reconnects is marked. So it no longer wakes a sleeping VM, and against a
  front door that answers `503` it knocks once a minute;
- a terminal's socket already waited for a hidden tab to show again. In a visible tab it reconnects within 3 s; it now marks those
  reconnects, and once it has been down for a minute it tries every 30 s;
- a key, a click, the window's focus or the tab showing again reconnects both at once, without the mark: a person came back, and
  the front door wakes the VM for them.

A reconnected events socket of a visible page also tells the gateway it is in the foreground. That used to count as a change of
presence and kept the box from sleeping for 30 more minutes (`balanced`), so a page left open renewed the `human` blocker every
time the VM woke for a schedule. A reconnect the timer sent now says so (`quiet`), and the gateway keeps the page in the foreground
without moving `active_at` ([power-presence.mjs](../container/web/herdr/power-presence.mjs)).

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
The box binds the wake to the caller's tab (`HC_TERMINAL_ID`, or `--tab`). It counts the time in `next_wake_at`, so the host wakes
the VM for it. At the time, by the wall clock, the Web Studio's gateway types the text into that tab (`power-wakes.mjs`), as the
person would. A busy agent is tried again every 10 s, for an hour at most. A tab that is gone drops the wake. From 2 minutes
before its time until it is delivered, a wake keeps the box awake.

The text and the tab stay in the box (`<SB_RUN_DIR>/power/wakes/`). The host learns only the minute, the same way it learns an
automation's. `swarmbox power wakes` lists them and `release ID` cancels one. The agents learn the command from the box's notes
(`container/config/agent-notes.md`).

## Waits: what an agent waits on

An agent that waits on a process (a watch on a CI run, a deploy, a download) or on a timer of its own looks idle. A suspend then
freezes the wait, and a CI run that ends outside is seen only when the VM wakes for something else. The box keeps **waits** for
these ([power-waits.md](power-waits.md) has the measurements and the reasons). A wait comes from one of three places, the surest
first:

- **declared**: `swarmbox power wait --every 1m --max 2h --pid PID "the CI of PR 12"`. The agent says it waits, how often the
  process polls, and for how long: 2 h by default, at most 7 days, or until process PID ends. `waits` lists them and `release ID`
  ends one. The agents learn it from the box's notes.
- **from the agent's hooks**: Claude Code tells the box about its `Monitor` tasks and its scheduled prompts (`CronCreate`,
  `ScheduleWakeup` and `/loop`) through hooks the box passes it (`agent/power-hooks.json`, read by `agent/power.py`). Those keep
  ids, kinds, cron expressions and times, nothing else, in `<SB_RUN_DIR>/power/agents/`. A scheduled prompt is a wait at its exact
  time, with the delay Claude Code adds to a recurring cron. Its state goes with the session, the tab or the agent's process.
- **inferred**: a tab whose agent says it awaits background tasks it started (Claude Code's `1 shell still running`, as
  `background` reads it). Claude Code itself tells a server it recognizes from a wait, by its command. A server it does not
  recognize is a wait too, and the box cannot tell: this is the one source it guesses.

A wait with a span keeps the box awake for as long as the mode says: until it ends (conservative), 30 minutes
(`SWARMBOX_POWER_WAIT_AWAKE_S`, balanced) or not at all (aggressive). After that it puts a wake in `next_wake_at` every 15
minutes (`SWARMBOX_POWER_WAIT_WAKE_S`, or the host's `--min-sleep`, or the wait's own `--every` when it is longer). A box woken
for it stays up 2 minutes (`SWARMBOX_POWER_WAIT_WINDOW_S`), or the wait's `--every` plus 30 s, so the poll can run. The poll's
own timer resumes where it was. If the CI ended, the process ends, the agent is notified and works, and that keeps the box
awake. An inferred wait or a monitor lasts 6 hours at most (`SWARMBOX_POWER_WAIT_MAX_S`). An inferred wait ends when the agent
no longer says it (the task ended, or the user wrote to it).

A wait at a time (an agent's scheduled prompt) wakes the VM at that minute, and keeps it awake from 2 minutes before to 3 minutes
after, for the agent's own scheduler to fire. That relies on Claude Code checking its crons against the wall clock. It fired on
the second of the minute when measured, but nobody has yet suspended a VM across one: see power-waits.md, "Still to measure".

## The next wake

`next_wake_at` is the earliest `next` of an active scheduled sysop automation (`cron`, `every` or `at`; see
[sysop-automations-design.md](sysop-automations-design.md)), of a wake or of a wait, rounded down to the minute. The host wakes the VM before it, allowing
its own resume time. `wake_tolerance_s` is how late the box may still run it. What came due while the box slept runs by the
automations' own rules: an `every` is not caught up, and an `at` overdue by less than an hour runs.

## What the host learns

- Without `SWARMBOX_POWER_EXPLAIN=1`: `suspendable`, `recheck_after_s`, `next_wake_at`, `wake_tolerance_s`, the box's clock and the
  contract version.
- With it: also `blockers`, the kinds above in a fixed order, and `risk`. `risk` is `wait` while an inferred wait lasts (a
  suspend now may freeze something the box guessed an agent waits on), else `none`. No tab, agent, path, count or reason is
  included.

A wait adds nothing else: its wakes are minutes in `next_wake_at`, like an automation's.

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

Every call first compares the kernel's two clocks. `CLOCK_BOOTTIME` counts the time the machine was suspended and
`CLOCK_MONOTONIC` does not. When the first has gained more than 5 s on the second since the last call, the box slept, and it does
what `resumed` does: the about-to-sleep mark, the quiet and the CPU mark are forgotten.

Without this, a host that misses `resumed` (its control plane restarted, a lost call) would read the quiet the box had before it
slept. It would then suspend at once a box that had just woken for a schedule, before the sysop ran it. `resumed` stays as the
host's own signal, and for a hypervisor freeze that the guest's clocks do not see.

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
  hold off a suspend. Wake the VM for any request without the mark as before: the box still decides, with `state` and `prepare`,
  whether people use it. A host that ignores the mark loses only sleep.
- Learn when people come back only from what the host's front door already sees (the requests that woke the VM), if at all. The box
  does not report it.

## What the person sees while the front door holds

Measured on a hosted box (2026-12-11, from the host's access logs): the VM slept with a Studio tab open and not in focus. When the
person came back to the tab, the read of `/api/previews` the page sends as it shows woke the VM, and the front door held the
requests for 7.3 s, as this page tells hosts to. The WebSockets were held too, not closed. So the Studio showed nothing for those
seconds: no "reconnecting", no echo of the keys. Then the whole page loaded again (`GET /`).

Since then the Studio checks, when it comes back into view, gets the focus, or gets its first key or click after a minute without
input, that the box answers: a ping on the events socket, which the gateway answers at once (`public/app/conn-probe.js`). Any
message from the socket counts as an answer.

- **1.5 s without one**: the banner under the top bar says "Reconnecting…", neutral. The page cannot know why the box is slow (a
  VM that wakes, a slow network), so it does not say. The banner goes as the first message arrives.
- **The terminal stays as it was.** What is typed goes into its open socket, which the browser keeps and sends when the front door
  passes the connection on, so nothing typed is lost. A front door that drops a held socket instead loses what was typed into it.
  The terminal shows "Reconnecting to the terminal" only when its socket closes, as before.
- **30 s without one**: the events socket is let go and a new one opens. This catches a connection that is frozen or gone without
  waiting for TCP, which can take minutes. It is longer than a GCP resume (15 to 30 s), so a held socket is normally answered first.
  Until the new one opens, the banner says "Connection lost — reconnecting…".
- A socket that closed meanwhile says so by itself: "Connection lost — reconnecting…", with the backoff of
  [background requests](#background-requests-what-an-open-page-sends-by-itself).

**The page that loaded again.** It was not the Studio: its code reloads the page only when the person changes the interface's
language, and nothing in it reloads on a reconnect or a slow answer. Not measured, assumed: the person reloaded a page that had
shown nothing for 7 s, or the browser discarded the tab while it was hidden and loaded it again on return. A host can tell them
apart in its logs: a reload a person asks for usually carries `Cache-Control: max-age=0` and `Sec-Fetch-User: ?1`. With the banner,
a page that waits now says so, which leaves less reason to reload it.

