# The core of the box

A design record: the one service every client can talk to, what it is made of and the rules that keep it correct. What a client asks and gets is the
contract [box-v1](../../contracts/box-v1/README.md), still a draft. It serves events, sessions, conversations and what the box is made of: addons, logins,
stacks, packages, containers, storage, local models, MCP servers, the browser, the settings, the usage, and the restart and update of the box itself.
The Settings of the Web Studio go through it; its terminals and chats do not yet.

It runs with the box (`swarmbox-core`, step 10c of `serve`), with the Web Studio off too. Try it from a terminal of the box:

```
curl -s --unix-socket /tmp/swarmbox/core/box.sock http://box/v1/sessions | jq
```

A page finds the same calls at the address of the Web Studio, behind its login: `/box/v1/...` is `/v1/...` of the core and `/bots/v1/...` that of the
[bots](bots.md). The [gateway](gateway.md) passes them on, and a paired device's too, once it has judged who asks.

`swarmbox-core restart` starts it again. No agent notices, and a client goes on from where it was. Its log is `core.log`.

## The blocks

```
clients --- box-v1 ---> core ---> Chat engine (its socket)      the conversations and their agents
                             ---> swarmbox-tabs                 the terminals
                             ---> swarmbox-worktree, swarmbox-agents
                             ---> swarmbox-addon, -stack, -mcp, ...   one program for each group of the administration
```

A block reaches another one by its API only: it does not import its files, open what it keeps on disk or, but for the terminals' block, speak to the
multiplexer. `tests/fast/test_guard_blocks.py` checks it, and lists what still does not obey. This isolates the design, not the security: everything in
the box runs as one user, and an agent can open any socket.

| File (`container/core/`) | What it does |
|---|---|
| `api.mjs`, `contract/` | the addresses; what a request must look like: copies of the contract's schemas, compared by a test |
| `core.mjs` | what can be asked, done with the blocks below it |
| `sessions.mjs`, `facts.mjs` | the open sessions and the events of each change |
| `kept.mjs` | the sessions over a restart of the box: parked, brought back ([sessions-design.md](sessions-design.md)) |
| `talk.mjs` | a conversation, folded once for all who follow it |
| `chats.mjs`, `tabs.mjs` | the two neighbours |
| `shape.mjs` | the words of box-v1 |
| `power.mjs`, `waits.mjs`, `cron.mjs`, `machine.mjs` | may the box sleep, what it must wake for, and what the machine says of itself ([power.md](power.md)) |
| `ports.mjs` | who listens in the box, and which of those servers are the person's ([previews.md](previews.md)) |
| `groups/` | the administration, the worktrees and the repositories: one file for each group, with how it is read, its views and its actions |
| `jobs.mjs` | the long works, one at a time in each lane |
| `settings.mjs` | the settings of the box: what each one is, and their one file |
| `repos.mjs` | the repositories and the folders of the box, read from git's files |
| `prompts.mjs` | what the box writes to an agent for a person who pressed a button, in the language of the agents |

What every block with an API needs is one library, `container/api/`: the door (HTTP and one WebSocket on `<run>/core/box.sock`, mode 0600), the numbered
events, the requests done once by name, the names, the check against the schemas. The [bots service](bots.md) and the [gateway](gateway.md) are made of it too.

Node, with no dependency.

## The rules that keep it correct

1. **What a neighbour says is only a doorbell.** What is true is asked again, one session at a time, in one queue. A late word does no harm.
2. **An event is written with what the core must find again.** The state on disk is a snapshot and the journal after it, so a crash between two writes
   repeats nothing and loses nothing.
3. **What happened while the core was away is still told.** The Chat engine keeps its last facts (a turn began, it ended, an agent waits) and the core reads
   on from the last one it knows. A terminal keeps none: a turn that began and ended there while the core was away is not told. While the core is there,
   `swarmbox event follow` passes every state on, however short.
4. **A request is written down before it is done.** The same name again gets the first answer. One that was cut by a crash is finished when it is asked
   again. Text typed in a terminal leaves no trace to check: when the core fell meanwhile, or the agent did not begin after it, the answer is
   `outcome_unknown`, and who asked looks at the terminal before sending it again.
5. **Who changed something reads it back changed.** An answer waits until the session shows it, and a conversation is read up to where the engine is.
6. **A slow client holds nobody.** The core keeps only its place, and gives it what came since, or the whole again.
7. **A job never works unseen.** Jobs are on disk with the process that does each one. One that ran when the core ended is stopped and told as `interrupted`;
   one that restarts the box is told as done when the box is back.
8. **A setting has one owner and one place.** Only the core writes the settings of the box, after checking the version the writer had read; the programs read
   the file where they start, and a change starts again only the part that needs it. The settings of a bot are the bot's.
9. **What waits for an agent waits on disk.** A "commit and merge" is made when a turn of its agent ends with everything committed, once, also when the core
   fell in between.
10. **A session is the same one in a terminal and in a chat.** The label `swarmbox.session` carries its name across.
11. **A session of a service is a session as any other, that says so.** `owner` names the service, `listed: false` keeps it out of the lists of a person, and a
   closed agent has a `profile` (docs/chat-mode.md, "A closed agent"). It keeps the box awake while it works, and no worktree or folder is its own.

## Files

A client with no WebSocket at hand asks for the next page of events with `wait_s`: it is held until something happens. The Sysop follows the box so.

In `<state>/core/`: `journal.json` and `events.jsonl` (the last 5000 events), `requests.jsonl` (the last 5000 requests), `sessions.json`, `box.json` (the name of
this box in the world), `jobs.json` (the last 50 jobs), `updates.json` (whether the box looks for releases by itself, and the one that was skipped),
`merges.json` (the merges that wait for their agent), `folders.json` (the folders used last to start an agent). Without this folder the core begins again: new names for the sessions and a new journal, and clients are told to take a new
snapshot. The same happens to the journal when the machine stopped without warning, for its last lines may be lost.

In `<config>/swarmbox/`: `settings.json` (what was chosen in the box) and `settings.env`, the same for a shell. See [design.md](design.md), "Settings chosen in
the box".
