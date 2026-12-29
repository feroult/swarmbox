# The core of the box

A design record: the one service every client can talk to, what it is made of and the rules that keep it correct. What a client asks and gets is the
contract [box-v1](../../contracts/box-v1/README.md), still a draft. Today the core serves events, sessions and conversations. The Web Studio does not
use it yet.

It runs with the box (`swarmbox-core`, step 10c of `serve`), with the Web Studio off too. Try it from a terminal of the box:

```
curl -s --unix-socket /tmp/swarmbox/core/box.sock http://box/v1/sessions | jq
```

`swarmbox-core restart` starts it again. No agent notices, and a client goes on from where it was. Its log is `core.log`.

## The blocks

```
clients --- box-v1 ---> core ---> Chat engine (its socket)      the conversations and their agents
                             ---> swarmbox-tabs                 the terminals
                             ---> swarmbox-worktree, swarmbox-agents
```

A block reaches another one by its API only: it does not import its files, open what it keeps on disk or, but for the terminals' block, speak to the
multiplexer. `tests/fast/test_guard_blocks.py` checks it, and lists what still does not obey. This isolates the design, not the security: everything in
the box runs as one user, and an agent can open any socket.

| File (`container/core/`) | What it does |
|---|---|
| `api.mjs`, `contract/` | the addresses; what a request must look like: copies of the contract's schemas, compared by a test |
| `core.mjs` | what can be asked, done with the blocks below it |
| `sessions.mjs`, `facts.mjs` | the open sessions and the events of each change |
| `talk.mjs` | a conversation, folded once for all who follow it |
| `chats.mjs`, `tabs.mjs` | the two neighbours |
| `shape.mjs` | the words of box-v1 |

What every block with an API needs is one library, `container/api/`: the door (HTTP and one WebSocket on `<run>/core/box.sock`, mode 0600), the numbered
events, the requests done once by name, the names, the check against the schemas. The [bots service](bots.md) is made of it too.

Node, with no dependency.

## The rules that keep it correct

1. **What a neighbour says is only a doorbell.** What is true is asked again, one session at a time, in one queue. A late word does no harm.
2. **An event is written with what the core must find again.** The state on disk is a snapshot and the journal after it, so a crash between two writes
   repeats nothing and loses nothing.
3. **What happened while the core was away is still told.** The Chat engine keeps its last facts (a turn began, it ended, an agent waits) and the core reads
   on from the last one it knows. A terminal keeps none: a turn that began and ended there while the core was away is not told. While the core is there,
   `swarmbox-tabs watch` passes every state on, however short.
4. **A request is written down before it is done.** The same name again gets the first answer. One that was cut by a crash is finished when it is asked
   again. Text typed in a terminal leaves no trace to check: when the core fell meanwhile, or the agent did not begin after it, the answer is
   `outcome_unknown`, and who asked looks at the terminal before sending it again.
5. **Who changed something reads it back changed.** An answer waits until the session shows it, and a conversation is read up to where the engine is.
6. **A slow client holds nobody.** The core keeps only its place, and gives it what came since, or the whole again.
7. **A session is the same one in a terminal and in a chat.** The label `swarmbox.session` carries its name across.

## Files

In `<state>/core/`: `journal.json` and `events.jsonl` (the last 5000 events), `requests.jsonl` (the last 5000 requests), `sessions.json`, `box.json` (the name of
this box in the world). Without this folder the core begins again: new names for the sessions and a new journal, and clients are told to take a new
snapshot. The same happens to the journal when the machine stopped without warning, for its last lines may be lost.
