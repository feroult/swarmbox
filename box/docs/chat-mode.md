# The Chat: how it works

A design record: what the Chat of the Web Studio is made of, the rules that keep it correct, and why. Its engine always runs, for
every client of the box ([core.md](core.md)). In the Web Studio a new agent
opens in the Chat unless the person chose the terminal last. `swarmbox config set chat.enabled 0`, or Settings, takes the choice away; a conversation that is open stays in the list.

An agent runs in its **program mode**: a process that exchanges structured messages, not a screen. The same conversation has two views, **Chat**
(ours, the same for every agent) and **Terminal** (the agent's own). All six coding agents of the box — Claude Code, Antigravity, Codex,
GitHub Copilot, OpenCode and Grok — have a Chat; plain shells have a terminal only.

## The parts

```
agent process <-> holder <-> engine <-> unix socket: Web Studio, swarmbox-tabs
                    |          |
                log.jsonl   adapter of the agent -> one conversation format
```

Code: `container/chat/`, in Node, with no dependency.

| Part | File | What it does |
|---|---|---|
| Holder | `holder.mjs` (the process), `hold.mjs` (what it does) | one small process per live agent. It owns the agent's stdin and stdout, writes every message to `log.jsonl` and offers a socket. It understands nothing, so it almost never changes |
| Engine | `engine.mjs`, `main.mjs` | the conversations, their processes, the terminal and back. A service of its own (`swarmbox-chat`, step 10b of `serve`): it works with no page open |
| State | `session.mjs` | one conversation in the common format: a **fold of its log**, so an engine that crashes or is updated reads the log again and reconnects; the agent never notices |
| Adapter | `agent/chat.mjs` of the addon | one agent's protocol to the common format. No drawing, no storage, no network |
| ACP | `acp.mjs` | the adapter of any agent that speaks the Agent Client Protocol; the addon adds its command and its names |
| Launch | `launch.mjs` | how the box starts an agent: it asks the shell function every tab uses (`_sb_agent_run`) for its words instead of running them |
| Tabs | `tabs.mjs` | the terminal side, through `swarmbox-tabs` |
| API | `api.mjs` | HTTP and JSON on `<run>/chat/engine.sock`, mode 0600 |

A unix socket and not a port: no web page can reach it, whatever its origin, and no other user of the machine. The Studio is the one door for
browsers and applies its own checks.

### Files

- `<state>/chat/cN/log.jsonl`: every message, `{t, d, v[, w]}`. `d` is `start`, `i` (to the agent), `o` (from it), `e` (stderr), `end`, or a
  line of the engine: `want` and `unwant` (a person's message, and its end without being sent), `aside` and `answer` (a command the adapter answers
  itself), `place`, `hist` (a line of the agent's own transcript),
  `settings`, `wipe`.
- `<state>/chat/cN/meta.json`: agent, folder, mode, model, labels. `start.json`: what the holder starts.
- `<state>/chat/closed/cN/`: a closed chat, for `chat.keep_days` days (30). With 0 it is deleted when it is closed, unless the agent's own history of
  it is gone: the last copy of a conversation is never deleted at once. The agent's own history is never touched.
  `reopen` (by a label) puts it back as it was, under its old address; nothing of it runs until somebody writes.
- An address (`c1`, `c2`...) is never used twice.

## The rules that keep it correct

1. **One process per conversation.** Two processes resumed on one conversation can split it. A conversation open in a chat or in a tab is refused
   anywhere else, and every move between Chat and Terminal stops one, then starts the other.
2. **What the engine owes the agent follows from the state**, never from "I already sent it". `next(S)` is asked after every line; each message to the
   agent has a name (`w`), and the holder drops a name it already sent. A restart repeats nothing and forgets nothing.
3. **A person's message is written down before it is sent**, and sent once. A window names its message, so asking again after a lost answer is safe.
4. **A command the adapter answers itself is not a message**: it waits for no turn and the agent never hears of it (below).
5. **One answer per request.** Two windows can answer at once; the second gets `answered`.
6. **The agent's own history stays the source for the agent.** The log is ours, for the page and for recovery.
7. **A message ends at the byte `\n` only.** Node's `readline` also cuts at U+2028, which JSON text may hold.

The log is made smaller only while the agent sleeps (nobody writes it then): each adapter's `trim` drops what the agent said again (the pieces of a
message that came whole, its set-up at every turn). A trimmed log gives the same state.

An agent with nothing to do for 30 minutes (`SWARMBOX_CHAT_SLEEP_MINUTES`) is stopped; the next message wakes it, with its memory, in about 0.3 s.

## The common format

Rich, with optional parts: the lowest common denominator would lose Claude Code's plans, helpers and background jobs.

**Items** of a conversation:

| Type | Carries |
|---|---|
| `user` | text, pictures, and for one given during a turn `delivery` and `steered` ("A message during a turn") |
| `text`, `thought` | Markdown, `live` while it grows, `looking` while the answer to a command is on its way |
| `tool` | name, kind (`read`, `edit`, `execute`, `search`, `fetch`, `agent`, `mcp`, `question`, `plan`, `other`), title, input, output, diffs, pictures, status (`writing`, `pending`, `running`, `done`, `failed`, `denied`, `stopped`), `parent` (the helper it belongs to), and when they apply: `exit` (a command's code), `created` (a file that did not exist), `links` (what a search found), `back` (it went on in the background), `hidden` (the agent's own housekeeping) |
| `plan` | steps, each with a status |
| `notice` | the box's words, with a `code` the page translates |

### A message during a turn

Where it is, in one set of words for every agent and every client:

| State | Where it is | The page says |
|---|---|---|
| in the queue (`wants`) | the box holds it, and it can be taken back | Queued |
| `delivery: sent` | the agent has it, and its model does not yet | Delivered, read at the next step |
| `delivery: read`, `steered: true` | the model got it in the middle of the turn, which went on with it | Read during the turn |
| `delivery: read` | the model has it. One that begins a turn is this from the start | nothing |
| `delivery: later` | the turn was stopped before the agent read it; it goes with the next message | Not read yet |
| `delivery: lost` | the agent never reads it: a Stop came first, its process ended, or it refused it | Stopped before the agent read it, and Send again |

What each agent does (measured with the real programs; `real.sh AGENT message` measures it again, and asks the model what it really has):

| Agent | During a turn | Known to be read by | Stopped before |
|---|---|---|---|
| Claude Code | at its next step | its own word (`isReplay`) | it begins the next turn with it |
| GitHub Copilot, OpenCode, Antigravity | at its next step (`can.steer`) | what comes from the next request to the model: `comes()` in `acp.mjs` | Copilot forgets it (`lost`); the others keep it (`later`) |
| Codex, Grok | the box queues it, one for each turn (`oneByOne`) | the turn it begins | `lost` |

ACP has no word for "read": the adapter takes as the next request what comes after the running tools ended, or other words after words. It is never
early; at worst it is said one step late.

**Asks**, what waits for the person: `permission` (command or diff), `question` (one or more, single or multiple choice, own words), `plan`. Options
carry a `role` the page translates (`allow`, `always`, `deny`, `plan_keep`...).

**Info:** the agent's conversation id, title, model and models, effort, permission mode and modes, commands, context used, cost, background tasks, turn,
activity, place, sign-in needed, error, and `can`: what this agent does (pictures, cost, plans, helpers). The page shows only that.

**Status**, one word for every reader: `needs`, `working`, `idle`, `error`, `login`, `terminal`.

A window gets a snapshot (the newest 200 items; the older ones by page) and then numbered changes: `set`, `append`, `info`, `ask`, `unask`, `want`,
`unwant`, `wipe`. It resumes from the last number. Pictures are named by their hash and fetched apart.

The format is not in `contracts/` yet: two agents are too few to freeze it.

## One layer for the rest of the box

A chat is a tab with the address `cN`. Nothing that uses tabs learned what a chat is; two places translate:

- **`swarmbox-tabs`** (`swarmbox_chats.py`, a `TabsBackend` beside the one of the terminals: `swarmbox_tabs_base.py`) lists the chats after the terminals (`"kind": "chat"`). `screen` gives the conversation as text
  (`transcript.mjs`), the open request last with its options numbered, through the secrets filter. `send --run` gives it a message under the guards of
  an agent's tab (`dialog_open`, `busy_tab`, `slash_refused`), `send --input` takes `{Esc}` or an answer, `answer` only an answer, `open --chat`
  makes one. So the Sysop, `swarmbox-state`, the worktree checks and the wakes of `swarmbox power` work on it unchanged.
- **The Studio's `HerdrClient`** (`chat-link.mjs`) follows the engine and gives each chat the shape of a terminal: in the snapshot, by address, and in
  `call()`. So the list, its order, the last message and answer and the worktrees work on it unchanged.

What differs, on purpose:

- **Parked, it only leaves the list.** The engine keeps a chat until it is closed, through a restart and a reset of the box, and nothing of it runs while it is idle. Parking puts the
  label `swarmbox.parked` on it: it is under Settled until somebody writes in it or resumes it. One that works or waits for an answer is not parked.
- **A chat in a terminal is its tab.** The chat leaves the list, its tab carries `swarmbox.chat=cN`, and the
  chat's address leads to the tab.
- **An engine that does not answer hides the chats, never the terminals.**
- `<run>/tabs/cN.session.json` names its conversation, where the status line writes it for a tab. The stuck detector uses the time of its last message.
- A chat whose agent has a monitor or a scheduled prompt of its own (docs/power.md) is not put to sleep: they end with the process.
- The cockpit and the phone app's API do not show chats.

## The page

Plain JavaScript, like the rest of the Studio. New agent asks **Open as: Terminal or Chat** for an agent that has both (Terminal until somebody
chooses, then the last choice), and always starts a new conversation. The menu of its card (`⋯`, or the right button) moves an open conversation from one to the other.

| File (`web/`) | What it does |
|---|---|
| `app/chat-model.js` | one conversation as the page knows it: a fold of the numbered changes, what must be drawn again, the blocks it is drawn in. No DOM |
| `app/chat-text.js` | Markdown that is still being written |
| `app/chat-cards.js` | one element per item, and the requests. A card follows the item's kind and status, never the agent |
| `app/chat-composer.js` | the box to write in: drafts, pictures, `/`, `@`, context, the model with its effort (one panel, with a search); under it, where the agent works and its permissions |
| `app/chat-tasks.js` | what runs in the background: a drawer behind the composer, one line whatever their number, with their stop |
| `app/chat-turns.js` | the marks at the left: one for each message of the person, the one being read longer; a press leads to it |
| `app/chat-pane.js` | one conversation on the page: what is drawn, the requests that wait, what a person does in it |
| `app/chat-socket.js` | its connection: it goes on from a number, comes back, and notices one that died without a word (the gateway says every 8 s that it lives) |
| `app/chat-scroll.js` | its scroll: it follows the end, or stays with the reader |
| `app/chat.js` | its place in the Studio: which chat is shown, and the way to the terminal and back |
| `app/chat-agents.js` | the agents that have a Chat, for New agent |
| `app/tab-views.js` | what stands in the place of the terminal. `terminal.js` and `app.js` ask it and know no Chat: another kind of tab is one more view |
| `chat-catalog.html`, `.js` | **`/chat-catalog`: every card in every state**, drawn by the same code. Look at it, on a computer and a phone, before and after a change |

The rules that keep it calm:

- **Only what changed is drawn**, once a frame. An answer is cut at its blank lines and its last piece is changed node by node, so a selection or a
  scrolled block stays. What cannot be drawn yet (half a table, an open `**`) waits or is closed for the moment: no sign of Markdown is ever seen.
- **The page follows the end while the reader is there, and never moves a reader who went up.** Older messages come 120 at a time, with the line being
  read kept in its place; a long conversation left at its end lets the oldest go.
- **What is written is never lost.** The draft is in the browser at each key. A message shows at once under the name it will have in the log, so sending
  it again is safe; one that was refused returns to the box with the reason. While the agent works, messages wait in the engine, not in the page.
- **A request is one card**, over the composer, never drawn again under a finger, and gone when it is answered in any window.
- **A lost connection** is told after 1.5 s, and the page goes on from the last change it saw. When the engine itself is away the conversation stays on
  the screen.
- A step is one line without a frame; only what it shows (a change, an output) has one. A command's line names only the programs it runs
  (`git · grep`); all of it is under the line. Three or more in a row that worked and changed
  nothing become one line that counts them ("5 files read · 1 search") once the work went on; while the agent is at it the newest four stay
  in view, the one that runs included, and a step that went behind the line does not come back by itself. Edits show their change, in the colors of the language; a command that failed keeps its line and says so.
- **Show the conversation as a chat**, in the card's menu of a terminal of an agent that has one, closes the terminal and goes on with its conversation here
  (`POST /v1/chats/adopt`). It waits for a terminal that works or asks, and a terminal that asks before it acts gives a chat that asks.
  A conversation that cannot be found from the terminal's folder is refused, with its terminal left open. Only Claude Code and Antigravity name
  their conversation in the tab; for the others it is the one on the command line, or the only one written in that folder since the terminal
  opened. With two that could be it, or another terminal of the agent in the folder, it is refused too (`not_told`).
- A chat nobody wrote in starts new in the terminal when its agent has not saved it yet (Codex and Copilot save at the first message); what is
  said there comes back with it.
- The end holds a reader who is there, and lets go at the first pixel up. Page Up and Page Down move the conversation from the composer too.
- On a desk the marks at the left lead to each message of the person that the page has, and the clock of the top bar (Alt+H) lists the earlier prompts.
  A phone has only the clock (`docs/last-prompt.md`).
- On a phone Enter is a new line and the button sends; the keys of the terminal and its Sysop bar make room, with the Sysop in the top bar.

## The adapter

The default export of `agent/chat.mjs` is a function that takes the kit (`acp`, `hunks`, `env`, `maxOutput`) and returns:

| Function | What it answers |
|---|---|
| `command(S, launch, resume)` | the words and variables that start it, from the box's `launch` (`yolo`, `mcp`, `context`) |
| `terminal(S)` | the words that open the same conversation in its own screen |
| `begin(S)`, `next(S)`, `ready(S)` | the handshake: what is owed to the agent now, and when it takes a message |
| `prompt`, `stop`, `answer`, `setModel`, `setMode`, `setEffort`, `stopTask` | a person's action, as the agent's messages |
| `sent(S, m)`, `got(S, m)` | one logged message, folded into the state |
| `record(S)`, `wanted(line)`, `history(S, line)`, `past(cwd)`, `kept(S)` | the agent's own transcript and older conversations |
| `begun(file)` | whether anything was said in a transcript (an agent with a `record`): what a terminal needs to go on as a chat |
| `restartFor(S, mode)` | a setting this agent only takes at start |
| `trim(lines)` | the log without what it repeats |
| `commands` | the `/` commands it answers itself (optional) |
| `closed(S, {profile, home, write, env, owner}, resume)` | the words, files and variables that start it closed (optional: without it the agent cannot be one) |

### Commands of its own

An agent holds every `/` command until its turn ends, also one that only reads, as `/usage`. An adapter may answer such a command itself:

```js
commands: { usage: async (S, args, { ask, cmd }) => 'Markdown' }
```

- The names are commands the agent already has, typed with `/`; a name may have two words (`swarm board`), and the longest that fits wins. **Only
  for what reads**: a command that changes the conversation (`/compact`, `/clear`, a skill) is not declared, goes to the agent and waits its turn.
- `ask(message)` sends the running agent one message beside its turn and gives its answer (it wakes one that sleeps); the adapter gives the answer
  up with `S.reply(name, value, error)` in `got`. `cmd` is the agent's program, for a subcommand of it.
- `null` means "not here": the words go to the agent as a message. An error, or 20 s without an answer, is told in the conversation.
- Its place is taken at once (`looking`), and the page says there that the answer is on its way.
- The answer is Markdown, drawn as any text. It is not in the agent's history, nor in the title or the last answer of the chat.
- `usageText` (`usage.mjs`) writes the numbers of `/usage` the same way for every agent.

Claude Code answers `get_usage` on its control channel in about 1 ms. Antigravity's comes from `agy usage --json`, about 2 s: a `/usage` in a copy of
the conversation (`session/fork`) is faster, but the copy stays in its history and cannot be deleted through ACP.

**No pass, no Chat:** `tests/support/chat/real.sh AGENT` runs the same cases for every agent, against its real program and a scripted model.
CI runs it every week with the newest agents (`tests/slow/test_chat_real.py`); the fast tests fold recordings of it. `CHAT_TERMINAL=1` adds the way
to the terminal and back, in a `herdr-core` of its own (inside a box): run it for any change to `terminal`, `past` or `kept`. (Claude Code and Antigravity stop there at the first-run screens of an empty home.)

### A closed agent

A service of the box can have a conversation of its own with an agent that does nothing by itself: a *closed* one. It gives a profile (`contracts/box-v1`,
`profile`): the instructions, the MCP servers and which of their calls it may use, and the variables. The person's setup, their MCP servers and the box's
context do not come in. `closed.mjs` builds the start, and any part of it that fails is a start that fails: nothing runs half closed.

- **Its own words take away what it could do**: the adapter's `closed`. What an agent still asks is refused by the engine; nobody is asked. (Antigravity ends
  its turn there.)
- **Its environment is built, not inherited**: what a program needs to run, the agent's login, the variables of the profile.
- **Its home is `home/` in the conversation's folder**, and goes with it. The binding file, the older conversations and the terminal do not know it.
- **It is shut in before it starts** (`swarmbox_enclose.py`): by Landlock it writes in its home and nowhere else, no file passes 32 MB, and it ends with
  its holder. A kernel without Landlock starts nothing, unless the profile says `"disk": "open"`.
- **What Landlock does not do**: it stops no read, no network and no connection to a socket. The first line of defence is that the agent has no
  shell and no file calls; this is the second.
- **Proved with the real programs**: `tests/support/chat/real.sh closed` gives each one a model that does its worst, by script.
- Its profile can change between two turns: the process starts again with the next message, in the same conversation.
- A session with `listed: false` is not in the lists of the page nor of `swarmbox session list`; only `?all=1` gives it.

### Claude Code

`claude -p` with stream-json both ways, and `CLAUDE_CODE_EMIT_SESSION_STATE_EVENTS=1`. The messages are typed in `sdk.d.ts` of
`@anthropic-ai/claude-agent-sdk` (read, not shipped).

- `session_state_changed` says when a turn really ends; `result` alone does not.
- An unknown control request is answered with an error, or the agent waits for ever.
- Its transcript has almost the same words, so one reader serves live messages, old conversations and what happened in the terminal.
- `/clear` changes the conversation's id.
- Closed: `--system-prompt-snapshot off`, or a resumed conversation goes on with the instructions it began with. The cost it tells counts from its start, so the adapter adds them up.

### The agents that speak ACP

Back from the terminal the agent tells its history again. The chat keeps its own items (the agents' records have no answers, no hours and
not every picture), tells the messages it knows by their words, in order, and adds only what comes after them. A history that does not match
takes the place of the chat's.

### Antigravity

`agy acp`, an ACP server.

- Auto-approve is a flag of the process: changing it starts the process again, about 0.3 s.
- `session/load` replays the history, `session/resume` does not. It loads after a visit to the terminal.
- A refusal comes back as `failed`; the adapter remembers that the person refused.
- Given a second prompt during a turn it ends the first at once and goes on writing its answer: the end of a prompt does not end its message.
- It refuses a prompt while it waits for an answer: the box holds it until then (`holds`).
- It gives no cost. It does not ask before it writes in the system's temporary folder.
- `past(cwd)` asks its ACP server (`session/list` with the folder): `agy conversations list` gives every folder's, to the minute. A used-up quota comes as words of the answer (`⚠ Individual quota reached…`): the adapter makes it an error.
- Closed: it uses the person's sign-in when there is no API key, copied into its home. Reading is not denied, because it reads what its MCP servers offer from files
  of its own; a read outside its folder is asked, and refused.

### Codex

`codex app-server --stdio`, a bidirectional JSON-RPC 2.0 server.

- Modes (`untrusted`, `on-request`, `never`), model, and reasoning effort switch live on `turn/start` without restarting the process; the box is the sandbox (`danger-full-access`).
- Mid-turn prompts wait in `wants` and go one for each turn (`oneByOne`): a `turn/start` during a turn, or right after another, cuts off the answer in flight.
- Its server reads no `/` in a message: `/compact` and `/review` are requests of their own, and a skill typed as `/name` goes beside the words.
- Its screen refuses the `untrusted` policy, so Ask opens there as `-a on-request -s read-only`: it asks before anything that writes.
- A message of the agent may carry questions while it goes on working (`delivery: async`): the adapter makes them a `question` request, answered with `turn/steer` during the turn. One nobody answered stays as the agent's words.
- Rollout transcripts under `$CODEX_HOME/sessions/YYYY/MM/DD/rollout-*-<id>.jsonl` serve `past(cwd)`, `kept(S)`, and Chat <-> Terminal handoff (`codex resume <id>`).
- `/usage` combines live `thread/tokenUsage/updated` context with `account/rateLimits/read`.

### GitHub Copilot

`copilot --acp`, an ACP server (`clientCapabilities._meta["github.com/copilot"].interactive: true`).

- Modes (`ask`, `plan`, `assisted`, `bypass`) switch live via `session/set_mode` and `session/set_config_option` (`allow_all`), with no process restart.
- Advertises `session/load` without `session/resume`: waking from sleep calls `session/load` while skipping replayed chunks so the log stays single-copy.
- Mid-turn prompts use ACP `_session/steering` (falling back to `session/prompt` on `promptRequired`).
- `$COPILOT_HOME/session-state/<id>/{workspace.yaml,events.jsonl}` serves `past(cwd)`, `kept(S)`, and instant `/usage`.

### OpenCode

`opencode acp`, an ACP server.

- Exposes models, reasoning effort, and modes through ACP `configOptions` (model switches use `session/set_config_option`).
- Permission tiers (`ask`, `edits`) are merged into `OPENCODE_CONFIG_CONTENT` alongside any repository context `instructions`; changing permission tier restarts the process and calls `session/resume` (about 0.2 s), while `plan` switches live from `ask`. Auto-approve adds no rule: the adapter allows what OpenCode asks, so what the user's config denies stays denied, as with `--auto`.
- `$XDG_DATA_HOME/opencode/opencode.db` (read-only via `node:sqlite`) serves `past(cwd)`, `kept(S)`, and instant `/usage`; `terminal(S)` resumes with `--session <id>`.

### Grok

`grok agent --no-leader stdio`, an ACP server with `_x.ai/*` extensions.

- `default` (Ask) and `plan` switch live; `auto` (`--permission-mode auto`) and `bypassPermissions` (`--always-approve`) restart the process and resume via `session/resume`.
- It gets no repository context: `--add-dir` makes its terminal refuse to start ("additionalDirectories is not supported") and `--rules` does not reach `grok agent`.
- It has a queue of its own and reads none of it before the turn ends, so the box queues (`oneByOne`): there a message can be taken back, and each answer is under its own message.
- Handles `_x.ai/ask_user_question`, `_x.ai/exit_plan_mode`, nested `spawn_subagent` child updates, and `_meta.details` diff context lines cleanly inside the addon adapter.
- `$GROK_HOME/sessions/<encoded-cwd>/<id>/{summary.json,usage.json}` serves `past(cwd)`, `kept(S)`, and instant `/usage`; `terminal(S)` resumes with `--resume <id>`.
