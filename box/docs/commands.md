# The command of the box

`swarmbox GROUP ACTION` in the box asks the box's own APIs: it is a client, as the Web Studio is, and changes nothing by itself. The program
is `container/cli/swarmbox.py`; each group is a module of `container/cli/swarmbox_cli/`.

On the host, the command of the same name (`container/host/swarmbox-host`) makes, starts and stops boxes. It passes `power` on to the
running box.

| Group | What it does |
|---|---|
| `power` | may the box sleep, what keeps it awake, and what it must wake for ([power.md](power.md)) |
| `preview` | share a server of the box, and the address to give for it ([previews.md](previews.md)) |

`swarmbox help` lists the groups and `swarmbox GROUP --help` the actions of one. The other programs of the box still have a name of their
own (`swarmbox-tabs`, `swarmbox-worktree`, ...).

## The same for every group

- `--json` after the action prints JSON: what the API gave, as its contract has it.
- A failure is one line on standard error. With `--json` it is `{"error": {"code", "message"}}` on standard output. The code is the API's.
- A duration is `90s`, `30m`, `2h` or `1d`. A time is `HH:MM`, the next one here, or ISO 8601.

| Exit code | |
|---|---|
| 0 | done |
| 1 | refused, for the reason given |
| 2 | the command line is wrong |
| 3 | the box does not run (said by the host's command) |
| 4 | the part of the box that would answer does not run |
| 5 | it is not known whether it was done: look before asking again |

One exception: `power state`, `prepare`, `abort` and `resumed` are for the machine that runs the box, and answer in the words of
[power-v1](../../contracts/power-v1/README.md), also when they fail.

## A new group

A module with `ABOUT` (one line) and `add(parser)`, which declares its actions with `common.action`. It asks with `common.core` or
`common.act` and prints with `common.show`. It opens no file of another part of the box and runs none of its programs.
