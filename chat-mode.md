# Chat mode

Status: proposed, not built. See [README.md](README.md) for what *seen*, *deduced* and *proposed* mean.

## Goal

Every agent can be used in a rich chat of SwarmBox's own (messages, tool cards, diffs, approvals and questions with buttons), the same for all
agents, on the computer and on the phone. The agent runs in its **program mode**: a process that exchanges structured messages, not a screen.

Two views of an agent, called **Chat** and **Terminal**. They are two screens of the same conversation, not two products.

**Not goals:** a chat of its own per agent; equal features in both views; changing or replacing an agent's program; removing the terminal.

## Verdict of the PoC

It works for Claude Code 2.1.358 and Antigravity CLI 1.6.4, both unmodified. Seen: 59 cases of the agents (Claude Code 32, Antigravity 27), 14
of resistance and 48 of the page (12 cases, two agents, computer and phone size) passed. Claude Code 2.1.332 and 2.1.283, about one and three months
old, passed the same 32 cases with no code change.

| Measure (seen) | Claude Code | Antigravity |
|---|---|---|
| Idle memory of one agent (PSS) | 43 to 46 MB (two terminal tabs: 93 and 115 MB) | 137 to 143 MB |
| Wake a sleeping conversation, memory kept | 0.26 s | 0.27 s |
| Six agents started at once | 0.27 s | 0.47 s |
| Stop | about 20 ms | about 20 ms |

The engine, killed in the middle of an answer, was back in 67 ms with nothing lost. A 3000-item conversation loads in 0.25 s; how the page
scrolls with it was not tried.

## Architecture

```
agent process <-> holder <-> engine -> windows: Studio, phone app, Sysop, T3
                    |          |
                log.jsonl   adapter of the agent -> one conversation format
```

- **Holder:** one tiny process per live agent. It owns the agent's stdin and stdout, appends every message to `log.jsonl`, and offers a socket.
  It understands nothing, so it almost never needs to change.
- **Engine:** the state of a conversation is only a **fold of its log**. A crash or an update of the engine reads the log again and
  reconnects; the agent never notices. Commands go through the log too, so nothing lives only in memory.
- **Adapter:** translates one agent to the common format. No drawing, no storage, no network.
- **Windows:** receive a snapshot and then numbered changes, and resume from the last number after a disconnect. They never learn which protocol
  the agent speaks.

*Proposed:* the engine is its own service, not a part of the Studio's server, for the reason the Sysop's sentinel is: it must work with no page open.
It is in Node, as the PoC and the Studio's server are.

### Rules that keep it correct

1. **One process per conversation.** Two processes resumed on the same conversation can split it. Every move between Chat and Terminal stops one,
   then starts the other.
2. **Whatever the engine owes the agent follows from the state**, never from "I already sent it". A restart then repeats nothing and forgets nothing.
3. **One answer per request.** Two windows can answer at once; the second gets "already answered".
4. **Never resend a person's message on a reconnect.** Seen: the window comes back and nothing is sent twice.
5. **The agent's own history stays the source for the agent.** The log is ours, for the page and for recovery.

## The common format

Rich, with optional parts: the lowest common denominator would lose Claude Code's plans, helpers and background jobs.

**Items** of a conversation:

| Type | Carries |
|---|---|
| `user` | text, pictures, waiting (queued during a turn) |
| `text`, `thought` | Markdown, live while it grows |
| `tool` | name, kind (`read`, `edit`, `execute`, `search`, `fetch`, `agent`, `mcp`, `question`, `plan`, `other`), title, input, output, diffs, pictures, status (`writing`, `pending`, `running`, `done`, `failed`, `denied`, `stopped`), parent (the helper agent it belongs to) |
| `plan` | steps, each with a status |
| `notice` | the box's words: stopped, context compacted, error |

**Asks**, what waits for the person: `permission` (command or diff, options), `question` (one or more, single or multiple choice, own
words), `plan` (approve or keep planning).

**Info:** the agent's native conversation id, title, model and models, effort, permission mode and modes, commands, context used, cost, background
tasks, turn on or off, activity, place (chat or terminal), login needed, error.

**Status**, one word for every consumer: `needs`, `working`, `idle`, `error`, `login`, `terminal`.

**Changes** a window receives: `set` and `append` on an item, `info`, `ask`, `unask`, `wipe`, each with a number.

What has no card of its own goes to a **generic card** (name, input, output). An unknown tool or message must never break the page.

*Proposed:* the format becomes a versioned schema in `contracts/`, since the phone app reads it, only **after a third agent fits**. Two are too
few to freeze it. Codex is the best third: it is the most different.

## The adapter: `agent/chat.mjs` in each addon

It follows the existing rule: generic code never names an agent (`tests/fast/test_guard_agents.py`), and what differs is declared in `agent.conf` or
is a hook in the addon's `agent/` folder.

| Function | What it answers |
|---|---|
| `command(S, resume)` | how to start it, new or resumed |
| `terminal(S)` | the command that opens the same conversation in its own screen |
| `begin(S)`, `next(S)`, `ready(S)` | the handshake: what is owed to the agent now, and when it can take a message |
| `prompt`, `stop`, `answer`, `setModel`, `setMode`, `setEffort`, `stopTask` | a person's action, as the agent's messages |
| `sent(S, m)`, `got(S, m)` | one logged message, to or from the agent, folded into the state |
| `record(S)`, `history(S, line)`, `past(cwd)` | the agent's own transcript, and older conversations |
| `restartFor(S, mode)` | a setting this agent only takes at start |

- **It declares what it can do** (pictures, cost, plan, helpers), and the page shows only that: no dead buttons.
- **A generic ACP adapter in the core.** Antigravity speaks the Agent Client Protocol, an open one, so its adapter is mostly a plain ACP client.
  Another ACP agent should need little more than its command (*deduced*). Which of the other agents speak it was **not checked**.
- **One conformance suite.** The same cases run for every agent, against its real binary and a scripted model. No pass, no Chat: that agent stays in
  the Terminal.
- An agent with no program mode, and any plain shell, are Terminal only.

### Claude Code

`claude -p --input-format stream-json --output-format stream-json --verbose --include-partial-messages --replay-user-messages
--permission-prompt-tool stdio --allow-dangerously-skip-permissions --permission-mode MODE [--model M] [--resume ID]`, with
`CLAUDE_CODE_EMIT_SESSION_STATE_EVENTS=1`. The messages are typed in `sdk.d.ts` of `@anthropic-ai/claude-agent-sdk`; read the types, do not ship the
package for this.

- Control requests used: `initialize` (commands, models), `interrupt`, `set_model`, `set_permission_mode`, `apply_flag_settings` (effort),
  `get_context_usage`, `stop_task`. It asks with `can_use_tool`; questions (`AskUserQuestion`) and plans (`ExitPlanMode`) arrive that way too.
- Answer an unknown control request with an error, or the agent waits forever.
- `session_state_changed` says when a turn really ends; `result` alone does not.
- Its transcript has almost the same words, so one reader serves live messages, old conversations and what happened in the terminal.
- A `/clear` changes the conversation's id.
- **Only in the terminal:** login, logout, resume, permissions, hooks, memory, status, rewind, theme, vim, ide, export, copy, cost, review, plugin.

### Antigravity

`agy acp [--dangerously-skip-permissions]`: `initialize`, `authenticate`, `session/new|load|resume`, then `session/prompt`, `session/cancel`,
`session/set_model`, `session/set_mode`, `session/set_config_option` (`thought_level`), with `session/update`, `session/request_permission` and
`elicitation/create` coming back.

- Auto-approve is a flag of the process: changing it restarts the process, about 0.3 s.
- `session/load` replays the whole history, `session/resume` does not. Load only after a visit to the terminal, and wipe first.
- A refusal comes back as `failed`; remember that the person refused, to show it so.
- It gives no cost. Its first terminal shows a tour with a data-collection consent, ticked by default: the person's choice, never ours.
- Plan approval, helper agents, background jobs, `/clear` and two tools at once were **not exercised**.

## Chat and Terminal

- **Open in terminal** stops the program and opens a normal tab with the agent's own resume words. **Back to chat**, or the tab closing, does the
  reverse, and what was said there appears in the chat. Seen both ways. Claude Code's terminal is followed live; Antigravity's shows on return.
- Refused during a turn: stop or wait first. Trust the folder before opening (the addon's `trust.sh`).
- The terminal is the emergency exit for a broken protocol, the place for sign-in and for commands Chat does not offer.
- **Its promise is smaller, on purpose:** open, type, basic state, go to Chat. Diffs, approvals from the list and new features are Chat's. Promising
  equality is what would make two views expensive.
- *Recommended:* Terminal is the default and Chat is offered. Swap once Chat has been used with real models and people rarely go back.

## The rest of the box

**This is most of the work, and the PoC did none of it.** Today everything reads terminals. The rule: each consumer asks one layer "what is this
agent's state?" and does not know which view it is in. One feature written twice is the cost to avoid.

| Part | Today | With Chat |
|---|---|---|
| `swarmbox-tabs` | terminals of herdr-core; `screen`, `send` | *proposed:* also lists chats, each with an address and `kind`; `send` and a readable text work on both; an `answer` command for asks |
| Launch | the shell function `_sb_agent_run`: worktree guard, auto-approve, MCP, repository context | the same words for the program. **The PoC ran the bare binary**, so this is untested. Move the rules out of the shell so both share them |
| Studio | `session-hub.mjs`, `hc-client.mjs`, cards, Inbox, `last-reply.mjs`, `prompt-store.mjs` | the engine's status, last text and prompts, exact instead of inferred |
| Pins | `pins-store.mjs`: resume after a restart | a sleeping chat already resumes; one list for both |
| Sysop | `sentinel.py`, `observer_adapter.py`, `tabsclient.py`: OSC 7501, transcript, screen | the engine publishes the same `box.events` and `tab.events`; asks are exact, no dialog parsing. The guards (a prompt must not answer a dialog) stay |
| Stuck detector | status and transcript time | time of the last logged message, while no ask is open |
| Notifications | `attention-engine.mjs` | fed by asks and turn ends; its rules do not change |
| Phone app | `contracts/m-v1`: agent, dialog, screen, terminal | a chat contract, its own step, by version |
| Usage | `usage.py` reads the agents' transcripts | should be unchanged, since the program writes them too (*deduced*) |
| Power, worktrees, names, voice | tabs | through the same layer |
| Terminal Cockpit | terminals | lists a chat and offers its terminal; no chat there at first |

## The page

Standard: messages, five kinds of tool card plus the generic one, three kinds of ask, a composer with `/`, `@`, pictures, model and permissions.

What takes real care:

- **Markdown that is still being written:** an open code block or a half table must not flicker or break.
- **Long conversations:** draw only what is visible.
- **Phone:** the keyboard, the scroll that follows the answer but not a reader who went up, drafts that survive a reload. Try it on a real iPhone.
- **Combinations:** a question during a Stop, several helpers, a connection lost in an approval, plan limits, MCP forms.

Build a **catalogue page** with every card in every state, and turn recorded real conversations (with secrets removed) into tests.

Lessons already paid for:

- **The Studio's `renderMarkdown('## ')` never ends** (`viewer/markdown.js`): a heading marker followed by a space and no words. The heading
  rule rejects the line and the paragraph rule does not take it, so the loop never moves. A streamed answer passes through that text. Fix it first.
- One event stream per window uses one of the browser's six connections per host over plain HTTP, so a seventh window hangs. Use a WebSocket.
- A list rebuilt on each update loses clicks: update only the card that changed.
- The preview proxy rewrites `Origin` to the inner address. An origin check must accept that and still refuse other sites.

## Security

- The log holds everything the agent saw, secrets and pictures included. Files 0600, folders 0700, never in a diagnosis; what the Sysop reads goes
  through the same redaction as a screen.
- The engine takes orders that run commands: `127.0.0.1` only, JSON only, other origins refused for calls and for the stream.
- Never touch the agents' logins: the agent signs in by itself, in its terminal.
- The Sysop's risk rules apply to a chat as to a tab.

## Risks

1. **The vendors' rules.** Read on their pages in December 2026; not legal advice.
   - *Antigravity* ([terms](https://antigravity.google/terms)): its supported uses include "wrapping it with a third-party user interface
     (e.g., via agent client protocol)".
   - *Claude Code* ([legal and compliance](https://code.claude.com/docs/en/legal-and-compliance)): a person may sign in to the unmodified binary with
     their own plan. A product that runs it needs the Commercial Terms, and developers may not offer that login or route requests through plan
     credentials. Whether a third-party screen over the program mode is ordinary use of a plan is **not written**.
     *Precedent:* T3 Code already does it: it starts the installed `claude` in the same program mode, with the person's own login. That lowers the
     risk; it is not a permission. So this does not block the work: follow the rules as they change, and keep the Terminal as the way out.
   - *Limits:* third-party reports say program mode counts like the terminal today, and that a separate credit for it was announced and
     then paused in June 2026. Not confirmed on an Anthropic page.
2. **The size of moving the rest of the box** (above).
3. **Protocols change.** Claude Code's is typed, not promised. Agents install `latest`, so run the conformance suite on every new version, and fall back
   to the Terminal when it fails.
4. **New features of an agent arrive late in Chat**, at once in the Terminal.
5. **The log grows:** 47 MB for 1500 short turns, about 31 KB each, most of it repeated by the agent. Drop the partial messages once the whole one is
   there, and define how long logs stay.

## Order of work

**The first round is steps 1 to 4, for Claude Code and Antigravity only.** Codex is step 5, the other agents step 6; until then they stay in the
Terminal, as today. T3 is not part of this work.

Each step is useful alone and leaves the Terminal as it is. Chat stays behind a setting until step 6.

0. **Fix the Markdown bug. Real models early:** the owner signs in and uses the PoC, or step 1 as soon as it runs, for some days. Scripted answers are
   short and polite. The code of steps 1 to 3 does not wait for it; the end of step 4 does.
1. **Engine, holder, format, two adapters**, rewritten as product code with tests, and the conformance suite with scripted models in CI. *Done when*
   the 59 cases and the resistance cases pass there.
2. **Launch as the box does:** guard, auto-approve, MCP, context, trust. *Done when* a chat and a tab of the same agent have the same tools and rules.
3. **The one layer:** `swarmbox-tabs`, events, pins. *Done when* the Sysop finds, reads, prompts and answers a chat without knowing it is one.
4. **The page in the Studio**, with the catalogue, and Chat ⇄ Terminal. *Done when* a person works a day in it, on a computer and a phone.
5. **Codex as the third adapter**, then freeze the format in `contracts/`.
6. **Notifications, stuck, the phone app**, then the other agents. Then decide the default. Then [T3](t3-integration.md).

## Open choices

- Whether to ask Anthropic about the program mode in a third-party screen. *Worth asking; it blocks nothing.*
- Which view opens by default, and when to swap. *Recommended: Terminal first.*
- Whether chats join `swarmbox-tabs` or get a command of their own. *Recommended: join, since every consumer already uses it.*
- The Studio's own Markdown reader, repaired, or a proven library.
- How long logs are kept, and whether closing a chat deletes its log.
