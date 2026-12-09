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

## What keeps the box awake

| Kind | When |
|---|---|
| `agent` | A tab's agent says `working`, as the box reads it (a `working` that says it only waits on its shells is idle). The tab must not be possibly stuck ([stuck-detector.md](stuck-detector.md)): a stuck agent that still computes counts as a `job`. A box whose tabs cannot be read counts as busy. |
| `human` | Input on any terminal of the box less than 10 minutes ago (the read time of `/dev/pts/N`, the idle time `w` shows; the read a terminal gets as it starts does not count). This covers the Web Studio's terminals, `swarmbox` attach and the cockpit. Also: a Web Studio or app client in the foreground whose presence changed less than 30 minutes ago, or a preview visited less than 10 minutes ago. |
| `job` | The box's processes used more than 0.25 cores on average since the previous answer: a build, tests, a model, a server under load. An idle dev server does not count. It sums the processes of the box's own PID namespace, including the ended children they collected, and not the cgroup's `cpu.stat`: a box whose cgroup is not its own (cgroupfs without delegation, or a box inside a box) would read its host's. |
| `hold` | `swarmbox power hold 2h [reason]` keeps the box awake for that long, at most 7 days. `holds` lists the holds and `release ID` ends one. |

With no blocker the box is quiet. After 2 minutes of quiet it is `suspendable`. Any blocker ends the quiet.

The gateway writes the foreground and preview signals (`container/web/herdr/power-presence.mjs`) to `<SB_RUN_DIR>/power/`. Each
file holds two times and nothing about who or what.

## The next wake

`next_wake_at` is the earliest `next` of an active scheduled sysop automation (`cron`, `every` or `at`; see
[sysop-automations-design.md](sysop-automations-design.md)), rounded down to the minute. The host wakes the VM before it, allowing
its own resume time. `wake_tolerance_s` is how late the box may still run it. What came due while the box slept runs by the
automations' own rules: an `every` is not caught up, and an `at` overdue by less than an hour runs.

## What the host learns

- Without `SWARMBOX_POWER_EXPLAIN=1`: `suspendable`, `recheck_after_s`, `next_wake_at`, `wake_tolerance_s`, the box's clock and the
  contract version.
- With it: also `blockers`, the kinds above in a fixed order. No tab, agent, path, count or reason is included.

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
| `SWARMBOX_POWER_EXPLAIN` | 0 |

## A policy for the host (suggested)

- Suspend to memory soon after `suspendable` turns true. Resume takes about a second, and a person who comes back barely notices.
- Hibernate (or snapshot to disk) when the box has slept for a while, or when `next_wake_at` is far off or null.
- Wake at `next_wake_at` minus the resume time minus a margin. The resume time is the host's to measure.
- Learn when people come back only from what the host's front door already sees (the requests that woke the VM), if at all. The box
  does not report it.
