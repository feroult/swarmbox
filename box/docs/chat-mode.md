# The Chat: how it works

A design record: what the Chat of the Web Studio is made of, the rules that keep it correct, and why. It is off by default:
`swarmbox config set chat.enabled 1`, or Settings.

An agent runs in its **program mode**: a process that exchanges structured messages, not a screen. The same conversation has two views, **Chat**
(ours, the same for every agent) and **Terminal** (the agent's own). Claude Code and Antigravity have a Chat; the other agents and plain
shells have a terminal only.

## The parts

```
agent process <-> holder <-> engine <-> unix socket: Web Studio, swarmbox-tabs
                    |          |
                log.jsonl   adapter of the agent -> one conversation format
```

Code: `container/web/herdr/chat/`, in Node, with no dependency.

| Part | File | What it does |
|---|---|---|
| Holder | `holder.mjs` | one small process per live agent. It owns the agent's stdin and stdout, writes every message to `log.jsonl` and offers a socket. It understands nothing, so it almost never changes |
| Engine | `engine.mjs`, `main.mjs` | the conversations, their processes, the terminal and back. A service of its own (`swarmbox-chat`, step 10b of `serve`), not a part of the Studio's server: it works with no page open |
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
  line of the engine: `want` and `unwant` (a person's message, and its end without being sent), `place`, `hist` (a line of the agent's own transcript),
  `settings`, `wipe`.
- `<state>/chat/cN/meta.json`: agent, folder, mode, model, labels. `start.json`: what the holder starts.
- `<state>/chat/closed/cN/`: a closed chat, for `chat.keep_days` days (30). With 0 it is deleted when it is closed, unless the agent's own history of
  it is gone: the last copy of a conversation is never deleted at once. The agent's own history is never touched.
- An address (`c1`, `c2`...) is never used twice.

## The rules that keep it correct

1. **One process per conversation.** Two processes resumed on one conversation can split it. A conversation open in a chat or in a tab is refused
   anywhere else, and every move between Chat and Terminal stops one, then starts the other.
2. **What the engine owes the agent follows from the state**, never from "I already sent it". `next(S)` is asked after every line; each message to the
   agent has a name (`w`), and the holder drops a name it already sent. A restart repeats nothing and forgets nothing.
3. **A person's message is written down before it is sent**, and sent once. A window names its message, so asking again after a lost answer is safe.
4. **One answer per request.** Two windows can answer at once; the second gets `answered`.
5. **The agent's own history stays the source for the agent.** The log is ours, for the page and for recovery.
6. **A message ends at the byte `\n` only.** Node's `readline` also cuts at U+2028, which JSON text may hold.

The log is made smaller only while the agent sleeps (nobody writes it then): each adapter's `trim` drops what the agent said again (the pieces of a
message that came whole, its set-up at every turn). A trimmed log gives the same state.

An agent with nothing to do for 30 minutes (`SWARMBOX_CHAT_SLEEP_MINUTES`) is stopped; the next message wakes it, with its memory, in about 0.3 s.

## The common format

Rich, with optional parts: the lowest common denominator would lose Claude Code's plans, helpers and background jobs.

**Items** of a conversation:

| Type | Carries |
|---|---|
| `user` | text, pictures, `waiting` (given during a turn) |
| `text`, `thought` | Markdown, `live` while it grows |
| `tool` | name, kind (`read`, `edit`, `execute`, `search`, `fetch`, `agent`, `mcp`, `question`, `plan`, `other`), title, input, output, diffs, pictures, status (`writing`, `pending`, `running`, `done`, `failed`, `denied`, `stopped`), `parent` (the helper it belongs to) |
| `plan` | steps, each with a status |
| `notice` | the box's words, with a `code` the page translates |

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

- **`swarmbox-tabs`** (`Chats`, `WithChats`) lists the chats after the terminals (`"kind": "chat"`). `screen` gives the conversation as text
  (`transcript.mjs`), the open request last with its options numbered, through the secrets filter. `send --run` gives it a message under the guards of
  an agent's tab (`dialog_open`, `busy_tab`, `slash_refused`), `send --input` takes `{Esc}` or an answer, `answer` only an answer, `open --chat`
  makes one. So the Sysop, the sentinel, `swarmbox-state`, the worktree checks and the wakes of `swarmbox power` work on it unchanged.
- **The Studio's `HerdrClient`** (`chat-link.mjs`) follows the engine and gives each chat the shape of a terminal: in the snapshot, by address, and in
  `call()`. So the list, its order, the last message and answer, the worktrees and `tab.events` work on it unchanged.

What differs, on purpose:

- **No pin.** The engine keeps a chat until it is closed, through a restart and a reset of the box.
- **A chat in a terminal is its tab.** The chat leaves the list, its tab carries `swarmbox.chat=cN` and is not pinned (`swarmbox.persist=off`), and the
  chat's address leads to the tab.
- **An engine that does not answer hides the chats, never the terminals.**
- `<run>/tabs/cN.session.json` names its conversation, where the status line writes it for a tab. The stuck detector uses the time of its last message.
- A chat whose agent has a monitor or a scheduled prompt of its own (docs/power.md) is not put to sleep: they end with the process.
- The cockpit and the phone app's API do not show chats.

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
| `restartFor(S, mode)` | a setting this agent only takes at start |
| `trim(lines)` | the log without what it repeats |

**No pass, no Chat:** `tests/support/chat/real.sh AGENT` runs the same cases for every agent, against its real program and a scripted model.
CI runs it every week with the newest agents (`tests/slow/test_chat_real.py`); the fast tests fold recordings of it.

### Claude Code

`claude -p` with stream-json both ways, and `CLAUDE_CODE_EMIT_SESSION_STATE_EVENTS=1`. The messages are typed in `sdk.d.ts` of
`@anthropic-ai/claude-agent-sdk` (read, not shipped).

- `session_state_changed` says when a turn really ends; `result` alone does not.
- An unknown control request is answered with an error, or the agent waits for ever.
- Its transcript has almost the same words, so one reader serves live messages, old conversations and what happened in the terminal.
- `/clear` changes the conversation's id.

### Antigravity

`agy acp`, an ACP server.

- Auto-approve is a flag of the process: changing it starts the process again, about 0.3 s.
- `session/load` replays the history, `session/resume` does not. It loads after a visit to the terminal, and wipes first.
- A refusal comes back as `failed`; the adapter remembers that the person refused.
- Given a second prompt during a turn it ends the first at once and goes on writing its answer: the end of a prompt does not end its message.
- It gives no cost. It does not ask before it writes in the system's temporary folder.
