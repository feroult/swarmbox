# bots-v1: the bots of the box, for every client

**Draft.** The bots service serves it ([box/docs/bots.md](../../box/docs/bots.md)). `hello.draft` says so on the wire.

A bot answers for itself: it has conversations, asks before what is risky, does things at a time, remembers. The Sysop is the first one, set up with
the box. An agent somebody opens in a folder is a session and belongs to [box-v1](../box-v1/README.md); what a bot does in the box it does by box-v1 too.

## The calls

HTTP with JSON to ask, one WebSocket to listen, as in box-v1.

| Call | Takes | Gives |
|---|---|---|
| `GET /v1` | | `hello` |
| `PATCH /v1` | `main` | `done` |
| `GET /v1/bots/BOT` | | `view` |
| `POST /v1/bots/BOT/threads` | `thread-open` | `done` |
| `PATCH /v1/bots/BOT/threads/THREAD` | `thread-settings` | `done` |
| `POST /v1/bots/BOT/threads/THREAD/messages` | `message` | `done` |
| `POST /v1/bots/BOT/threads/THREAD/actions` | `action` | `done` |
| `POST /v1/bots/BOT/answers` | `answer` | `done` |
| `POST /v1/bots/BOT/routines/ROUTINE` | `routine-action` | `done` |
| `GET /v1/bots/BOT/memory/NOTE` | | `note` |
| `POST /v1/bots/BOT/memory/NOTE` | `note-action` | `done` |
| `PATCH /v1/bots/BOT/settings` | `settings-change` | `done` |
| `POST /v1/bots/BOT/login` | `login-action` | `done` |
| `GET /v1/bots/BOT/repositories` | `?id=` or `?tab=` | `repository-text` |
| `GET /v1/bots/BOT/repositories/check` | `?root=&path=` (a place) | `repository-check` |
| `POST /v1/bots/BOT/repositories/ID` | `repository-action` | `done` |
| `POST /v1/bots/BOT/summaries/TAB` | `summary-action` | `done` |
| `POST /v1/contexts` | `context-ask` | `context` |
| `GET /v1/contexts` | `?commit=` | `context`, as it is now |
| `POST /v1/contexts/began` | `context-began` | `done` |
| `GET /v1/events` | `?after=CURSOR&limit=N&wait_s=S` | `event-page`; with nothing new, `wait_s` holds the answer for that long at most (60) |
| `GET /v1/listen` (WebSocket) | `listen` | `told` |

Anything that is not 2xx carries `error`. A call of a block the bot does not have is `unsupported`.

## What a bot is

- **Blocks.** `bot.blocks` says what a bot has: `conversation`, `approvals`, `routines`, `memory`, `history`, `settings`, `login`, `repositories`,
  `summaries`. A client draws one screen for any bot, from the blocks it knows, in that order. **It asks what a bot has, never which bot it is.**
- **The main bot** (`hello.main_bot`) takes what is said when no conversation is open. It is a setting of the box, and may be nobody.
- **Not decided here**: which tools and which limits other bots have, how a person makes one. The closed profile of the Sysop is its own choice.

## What an agent reads first

A bot with `repositories` writes about each repository, for the agents that begin in it. Who starts an agent (a terminal, the Chat) names no bot: it asks
`contexts` whether there is a text for that commit. The answer is the promise: `writing` means that somebody writes it now, and `none` that nobody will,
so nobody waits in vain. At the end it tells how the agent began.

## The view, and what changes in it

The channel `bot` begins with the whole `view`. After it come `changes`: each one is a part (the bot, a thread, a turn, a block) as it is now, and takes
the place of the one the client had. A client that returns gives its cursor and gets what it missed, or the whole view again.

`done.cursor` says from where on the view shows what a request did: who must show it at once waits until its own view is there.

The channel `live` is the turn being written, word by word. It is not kept and may be merged for a slow client: the view has the turn itself.
No `say.delta` or `reply.delta` comes after the `say` or `done` that has its text whole.

| `type` | `data` |
|---|---|
| `thinking` | `block`, `state` (`started`, `ended`) |
| `text.delta`, `text` | `block`, `text`: free text, the new part and then the whole |
| `say.delta`, `reply.delta` | `block`, `text`: what it says on the way, and its reply |
| `action.start`, `action.args` | `block`, `action`: it chose to do something |
| `call`, `call.end` | `id`, `action`; at the end also `outcome`, `summary`, `refusal` |
| `typing` | `id`, `tab`: it is about to type there |
| `approval`, `question` | `id`, `state` |
| `say`, `done`, `steer`, `notify` | `text` |
| `state` | `state`, `problem` |

## Rules

Those of [../README.md](../README.md) and of [box-v1](../box-v1/README.md): requests have a name and an author and are done once, events are numbered with
no gap and only state facts, no absolute path, open words are shown plainly. The numbers of the two journals say nothing about each other. And:

- **Facts, not sentences.** What a bot did is a name and arguments; the client words it in its language. English texts are for who knows no better.
- **A secret goes in and never comes out** (`login`).
- **A turn is asked once.** `message` gives the turn that answers it. A message given to a turn that runs has its own turn, too.
