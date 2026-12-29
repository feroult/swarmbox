# power-v1: may the box sleep now

What a host that runs a box in a virtual machine (a cloud service that suspends idle VMs to save money) asks the box before
it suspends or hibernates the VM, and tells it after. The prose that explains the box's side is
[box/docs/power.md](../../box/docs/power.md).

## The calls

The host runs them on the machine that runs the box, with the `swarmbox` command. Each prints one JSON object on standard
output; a failure prints an `error` and exits non-zero. There is no network listener: nothing reaches the box that the host
did not run, and the box never calls out.

| Call | Answer | What it does |
|---|---|---|
| `swarmbox power state --json` | `state` | Says whether the box may sleep now, when to ask again, and the earliest time it must run again. Changes nothing. |
| `swarmbox power prepare --json` | `prepare` | Checks again; on `go` writes the disks out and marks the box as about to sleep. The host freezes the VM next. |
| `swarmbox power abort --json` | `ack` | The host did not freeze the VM after a `go`: the mark is taken away. |
| `swarmbox power resumed --json` | `ack` | The VM runs again: the box starts its grace period over. The box also sees by itself that it slept (its kernel's boot-time clock moved ahead of its monotonic one) and does the same, so a host that misses this call does not suspend a box that just woke for a schedule. |

`state` and `prepare` take `--mode conservative|balanced|aggressive` (default `balanced`): how soon after people stop using
the box it may sleep. It changes the grace period and how long the box waits after the last input, foreground client or
preview visit; a working agent, a hold, a busy CPU and a wake about to be delivered keep the box awake in every mode. Give the same
mode to both calls. The box's own settings (`SWARMBOX_POWER_*`), when its owner set them, win over the mode. The mode goes into the
box and nothing comes out: the answers are the same in every mode.

A host that gets an `error`, no answer, or an answer it cannot read, does not suspend the box.

## What the box says, and what it never says

The answers are the minimum a host needs to decide: a yes or no, when to ask again, and the next time the box must be
running. They carry **no content** (no prompt, file, terminal text, tab or repository name), **no counts** (how many agents
or people) and **no times of use** (when someone last typed). `next_wake_at` is rounded down to the minute and does not say
what is scheduled or who asked for it (a sysop automation, or `swarmbox power wake` in the box). `blockers` (the kinds of reason only) and `risk` are sent only when the box's owner turned it on.

`risk` (since 1.1) says whether a suspend now may freeze something the box only guessed an agent waits on: `wait` or `none`.
A wait the box knows (an agent declared it, or its hooks gave its time) is not a risk: it is a time in `next_wake_at`. During
a guessed wait the box already stays awake, then asks for wakes, as the mode says; a host that reads `risk` may be more careful
still (not suspend, or hibernate later). `state` and `prepare` also take `--min-sleep DURATION` (at least `1m`): the
shortest sleep worth a suspend to the host, which is how often a wait wakes the box (15 minutes by default).

## Background requests (since 1.2)

A host that keeps the box reachable while its VM sleeps has a front door that wakes the VM when a request arrives. Some requests
come from no person: a timer of an open Web Studio page (a badge it keeps current, the hourly update check, a socket that
reconnects by itself). Since 1.2 the box's pages mark those, so a front door can tell them from use:

- an HTTP request carries the header `X-SwarmBox-Background: 1`;
- a WebSocket carries the query parameter `swarmbox_background=1` in its URL (a browser cannot add a header to one).

A request a person causes (a click, a key, a page load, a tab that shows again) never carries the mark. A host may then, as its
own policy:

- answer a background request for a sleeping VM without waking it: `503` with `Retry-After` is what the pages expect. They keep
  what they show, with no error and no retry of their own, and ask again at their usual pace;
- not count a background request as activity of an awake VM.

The mark only tells a host what not to count. The box stays the only judge of presence: `state` and `prepare` say whether people
use it (input on a terminal, a client in the foreground, a preview visited), and the mark changes nothing in their answers. A host
that ignores the mark loses nothing but sleep. `power_version` 1.2 or later in an answer says the box's pages send the mark.

## The rules

The [rules of every contract](../README.md#the-rules) apply: closed objects and enums (the box may send only what is written here),
a nullable field is always sent, a field that may be missing is never `null`, a minor version only adds, snake_case names,
times in RFC 3339 UTC with a `Z`, and a change to this folder is its own step.

```
power-v1/
├── schemas/            JSON Schema (draft 2020-12), $id under https://swarmbox.dev/contracts/power-v1/
└── examples/<name>/    answers that <name>.schema.json accepts; invalid/ holds the ones it must refuse
```

The box's tests check every example against its schema (`box/tests/fast/test_contracts.py`), and every answer
`swarmbox-power` prints against the same schemas.
