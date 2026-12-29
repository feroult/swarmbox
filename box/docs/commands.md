# The command of the box

`swarmbox GROUP ACTION` in the box asks the box's own APIs: it is a client, as the Web Studio is, and changes nothing by itself. The program
is `container/cli/swarmbox.py`; each group is a module of `container/cli/swarmbox_cli/`.

On the host, the command of the same name (`container/host/swarmbox-host`) makes, starts and stops boxes, and passes every group of the box
on to it: `swarmbox session list` is the same on both sides. A few words are the host's own: `up`, `stop`, `restart`, `reset`, `update`,
`config`, `env`, `remote`, `url`, `warden`, `doctor` (the host first, then the box) and `addon prefetch|status`. Any other word runs in a
terminal of the box (`swarmbox claude`).

| Group | What it does |
|---|---|
| **The work** | |
| `session` | the agents and the shells: open, send, wait, answer, read the screen, press keys, rename, park, close |
| `job` | what takes long: follow it, stop it |
| `event` | what happens in the box, as it happens |
| `worktree` | the worktrees of the agents: what each holds, merge it, remove it |
| `repo` | what a main checkout needs: pull, verify, push, undo a merge |
| `usage` | the tokens the agents spent, and what they would cost ([usage.md](usage.md)) |
| `bot` | the bots, the Sysop among them: ask, allow, stop, routines, memory ([bots.md](bots.md)) |
| `preview` | share a server of the box, and the address to give for it ([previews.md](previews.md)) |
| `device` | the paired devices: what each may do, revoke one ([gateway.md](gateway.md)) |
| `open` | show a file or an address in the Web Studio |
| **The box** | |
| `status` | the box in one look |
| `box` | its version and its key; restart, reset or update it from inside |
| `doctor` | what is not well, and what to do about it |
| `setting` | the settings, and where each value comes from |
| `agent` | the agents, their logins and their keys |
| `addon` | what the box can install ([addons.md](addons.md)) |
| `stack`, `package` | the environment of a project; programs for the whole box ([stacks.md](stacks.md)) |
| `mcp` | the MCP servers every agent gets ([mcp.md](mcp.md)) |
| `browser` | the browser of the box ([browser.md](browser.md)) |
| `container`, `storage` | what the nested Podman holds; what takes the disk ([storage.md](storage.md)) |
| `power` | may the box sleep, what keeps it awake, and what it must wake for ([power.md](power.md)) |
| `model`, `voice`, `t3` | of the addons of those names, each with its own group |

`swarmbox help` lists the groups and `swarmbox GROUP --help` the actions of one.

The other programs of the box (`swarmbox-tabs`, `swarmbox-addon` and the like) are its own: the core and the start of the box run them. They are in
`/usr/local/lib/swarmbox/bin`, which is on the PATH of no terminal and no agent, and what they take and print may change with any version.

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
`common.act` and prints with `common.show`. It opens no file of another part of the box and runs none of its programs; `open` and `doctor`
are the exceptions (`common.program`): one shows a thing in the browser of a person, the other must answer when the core does not.

An addon that has something of its own to ask brings its group in `cli/NAME.py` of its folder.

A new group is also added to the list that the host's command passes on (a test says so).
