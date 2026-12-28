# PoC: SwarmBox with the agents in program mode

**Question.** Can SwarmBox run Claude Code and Antigravity as programs, with a chat of its own instead of their terminal screen, at the level of
a product, and what are the risks? 2026-12-27, a743bc82. Claude Code 2.1.358, Antigravity CLI 1.6.4, Node 24.

**Answer.** Yes for what was tested. One engine of about 500 lines drives both unmodified binaries; one page shows both. All 59 cases of the
agents, 14 of resistance and 48 of the page pass, against the real binaries **with a scripted model**. No case ran with a real model.

## How it works

```
agent (claude -p stream-json | agy acp)  <- holder.mjs: owns the process, writes every message to log.jsonl
                                              |
engine: claude.mjs | agy.mjs  -> one shape of conversation (session.mjs) -> WebSocket -> the page (web/), later the app, the Sysop, T3
```

- **The state is a fold of the log.** The engine can die or be updated in a turn: the agent goes on, and the engine reads the log again.
- **One shape for every agent:** items (user, text, thought, tool, plan, notice) and asks (permission, question, plan). The page does not know
  which agent it shows.
- **Antigravity speaks ACP**, an open protocol, so `agy.mjs` is mostly an ACP client: a third agent with ACP should cost little.
- **The terminal stays.** "Open in terminal" ends the program and opens the same conversation in the agent's own screen, a normal tab of the
  box; coming back brings what was said there. One process at a time, so a conversation never splits.

## What was tried

| | Claude Code | Antigravity |
|---|---|---|
| Text as it is written, thinking, pictures sent | yes | yes |
| Approve or refuse a command, an edit, a new file, with the diff first | yes | yes |
| Question: an option, own words, skip | yes | yes |
| Stop: writing, in a command, with a request open | yes, about 20 ms | yes, about 20 ms |
| A message during a turn | yes, queued | yes, queued |
| Model, effort, permissions changed in the conversation | yes | yes; auto-approve restarts the process (about 0.3 s) |
| Commands (`/`), files (`@`), context used | yes, 44 commands | yes, 12 commands |
| Cost | yes | the agent does not say |
| Sleep and wake with memory | 0.26 s | 0.27 s |
| Chat to terminal and back | yes, the terminal seen live in the chat | yes, seen on return |
| Conversations made before in the terminal | open with their history | the same |
| Process killed in a turn; model error; not signed in | said, and it goes on | the same |
| Plan approval, helper agents, background jobs, two tools at once, `/clear` | yes | not tried |
| Memory per idle agent (PSS) | about 45 MB (93 to 115 MB in the two terminal tabs measured) | about 140 MB |

Resistance, both agents: engine killed in an answer and with a request open (back in 67 ms, nothing lost), one request answered twice, six agents
at once; also 3000 items (up in 0.25 s) and another site trying to order or listen (refused).

**Stability of Claude's protocol:** the same 32 cases pass unchanged with 2.1.332 (a month old) and 2.1.283 (three months old). No older
Antigravity was tried.

## Risks

1. **Rules of the plans.** Read on the vendors' pages, not legal advice.
   - Antigravity: its terms name "wrapping it with a third-party user interface (e.g., via agent client protocol)" among the supported uses.
   - Claude Code: the user may sign in to "the unmodified Claude Code binary" with their own plan; a product that runs it needs the Commercial
     Terms, an unmodified binary and no handling of credentials. The same page tells developers of products to use API keys and forbids routing
     requests through plan credentials for users. This design starts the user's own binary with the user's own login, but whether the program mode
     of a third-party screen is "ordinary use" is not written. **Ask Anthropic before making it the default.** Do not ship the Agent SDK for this.
   - Plan limits: third-party articles say program mode counts like the terminal today and that a separate credit was announced and paused in
     June 2026. It can come back.
2. **The protocol belongs to the vendor.** Claude's is typed in its SDK, not promised. Keep these tests as a gate for each new version, and the
   terminal as the way out when one fails.
3. **What only the terminal has.** Claude does not offer `/login`, `/resume`, `/permissions`, `/hooks`, `/memory`, `/rewind` here. Sign in goes through
   "Open in terminal". New features of an agent need work from us before they show.
4. **The rest of the box reads tabs.** Sysop, stuck detector, usage, names, notifications, worktrees, the app: all look at terminals today. This
   is most of the real work, and none of it was done here.
5. **The log grows:** about 31 KB a turn in the test (47 MB for 1500 turns), most of it repeated by the agent. It needs trimming.

## Found on the way

- **A bug in today's Studio:** `renderMarkdown('## ')` (`viewer/markdown.js`), a heading with no words, never ends and freezes the page. A
  streamed answer has it for an instant. Worked around here, not fixed there.
- An event stream per window blocks the seventh window over plain HTTP: use WebSocket.
- A list redrawn while a finger is on it loses the tap: redraw only the card that changed.
- Antigravity's first terminal shows a tour with a data consent, ticked by default. It is the person's choice; it was unticked in the test box.

## Not tried

A real model and login beyond the sign-in screen; a real phone; hours of use; MCP servers and the box's own launch options (automatic context);
Antigravity's helpers, plan and background jobs; Codex and the others; T3 on top of the engine.

## Run it

The test box is `../t3-session/scripts/box.sh`. `sh scripts/push.sh` copies this folder there and starts all; `sh scripts/cover.sh`,
`test/hard.mjs` (inside), `node test/ui.mjs PORT DIR` and `node test/public.mjs HOST` are the tests. The scripted model answers to: `story`, `think`, `edit`, `create`,
`run COMMAND`, `ask`, `fail`, `recall`, and in Claude also `plan`, `helper`, `background`, `both`.
`up.sh real` (inside) uses the person's own login instead: any folder but the `*-lab` ones.
