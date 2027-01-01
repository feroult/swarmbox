# The bots of the box

A design record: the service that answers for the bots of the box, and how a bot is defined. What a client asks and gets is the contract
[bots-v1](../../contracts/bots-v1/README.md), still a draft. The Sysop ([sysop.md](sysop.md)) is the first bot, set up with the box, and the only one
today.

It runs with the box (`swarmbox-bots`, step 10d of `serve`), with the Web Studio off too, and also when the Sysop is not installed: then it says so. Try
it from a terminal of the box:

```
curl -s --unix-socket /tmp/swarmbox/bots/bots.sock http://box/v1 | jq
```

`swarmbox-bots restart` starts it again. A bot goes on with what it was doing, and a client goes on from where it was. Its log is `bots.log`.

## A bot is a definition

A folder with a `bot.json`: its `id`, its `name`, a line about it, the engine that runs it, the service it is, and its blocks (conversation, approvals,
routines, memory, history, settings, login, repositories, summaries). A client draws the blocks it finds and never asks which bot it is. With another
name, turned off, or with another main bot, everything works with no change of code; `tests/fast/test_bots_api.mjs` runs two other bots to prove it.

The **main bot** takes what is said when no conversation is open. It is a setting of the box: the bot whose definition says `main` until somebody chooses (the Sysop), and may be nobody.

What a person will be able to put in a bot of their own is not decided. The closed profile of the Sysop (no shell, a few tools) is its own choice, not a rule.

## The blocks

```
clients --- bots-v1 ---> bots service ---> goals/ ---> the engine of the Sysop: its files to read, its control socket to ask
```

| File (`container/bots/`) | What it does |
|---|---|
| `sysop/bot.json` | the definition of the Sysop |
| `api.mjs`, `contract/` | the addresses; what a request must look like (copies of the contract's schemas, compared by a test) |
| `bots.mjs` | what can be asked, of the bot it is asked of; the main bot |
| `view.mjs` | what a client sees, in numbered parts |
| `facts.mjs` | the events, from what the engine says happened |
| `goals/` | the only code that knows the engine in `addons/sysop` |

The door (HTTP and one WebSocket on a unix socket), the journal, and the rule that a request is done once are the same code as the core's: `container/api/`.

`goals/` and `addons/sysop` are two sides of one block, one in Node and one in Python. The engine writes what it does to its files, as always: they outlive
it, so the last conversation is there when it is off. What changes something goes by `<run>/sysop/control.sock` (`control.py`), one line in and one out.

## The Web Studio and the cockpit

They know a bot only by this service. `web/app/bot-link.js` and `cockpit/bot.mjs` follow the main bot, or the first one that talks when nobody was chosen,
and draw what it has. A page calls it by its name, and gets a turn being written only while it is open. While the service starts again the last view
stays, as off. Settings has a row for each setting the bot has, also for one the page has no words for, and the choice of the main bot when there is more
than one.

## What an agent reads first

A bot may write what an agent that begins in a repository should know (the Sysop's orientations, [sysop.md](sysop.md)). Who starts an agent, a terminal or
the Chat, does not know which bot that is:

1. The shell function of the agent runs `swarmbox-context AGENT COMMIT`, which asks `POST /v1/contexts`: the answer is `ready` with a file, `writing`, or `none`.
2. While it is `writing`, a terminal shows one line with the bot's name, and Enter begins at once: without the file, or with the one before when there
   is one. It waits at most 30 seconds. The Chat waits as long for a first
   file, and its card says so; with the one before there it begins at once. Where there is neither a terminal nor a Chat it does not wait.
3. It tells the bot how the agent began (`POST /v1/contexts/began`): with the file, without it, skipped, or asked to begin without (`SWARMBOX_CONTEXT=0`).

A box with no bots, or whose service does not answer, starts its agents all the same, without a word.

## The rules that keep it correct

Those of [the core](core.md), and:

1. **What was told is in the journal itself.** Each event is kept with a key. What happened while the service was away is told once when it is back, and what
   is older than the journal is never told.
2. **The view is made again from what is on disk, and only what is different is sent.** A lost notice of the file system costs two seconds, not a wrong view.
3. **A goal is asked by the name of its request.** When the service fell in the middle, the engine is asked again with `again`, and gives the goal that has it.
4. **Settings are written against what was read.** Somebody else changed them meanwhile: `changed_meanwhile`.
5. **The engine is told when somebody watches** (the channel `live`), because only then does it write what only a person reads.

## Files

In `<state>/bots/`: `journal.json` and `events.jsonl`, `requests.jsonl`, `main.json` (the main bot, when one was chosen).
