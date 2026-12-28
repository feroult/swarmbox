# The last-prompt bar

The Web Studio shows the last prompt the user sent to an agent as the second row of the agent's header, under its name and worktree:
the same surface and inset as the row above, its `❯` (in the agent's colour) in the column of the agent's icon, then the text (a click
shows it all), the time, and the buttons: show it in the conversation, copy it, and the earlier prompts (Alt+H; ↑ ↓ and Enter go back to
one). A button that cannot work is not shown: there is no way back for an agent that draws a full screen, so that button is not there,
and in that agent's list Enter copies the prompt, and the list's foot says why. The bar's row is always there, so every tab's terminal has one
size and switching tabs resizes nothing (a resize makes an agent redraw, and Claude Code print its conversation again): an agent tab
fills it, with or without a prompt; a shell tab leaves it blank.

## Where the prompts come from

The same for every agent, with nothing asked of it:

- **Typed or pasted in the Studio's terminal** (`public/app/prompt-capture.js`, fed by `sendPtyInput`): the page sees every key it
  sends. Printable text and pastes are the prompt; Backspace, Ctrl+U, Ctrl+C, `\` then Enter, Alt+Enter and Ctrl+J edit it. A key
  that makes it unsure (Esc, an arrow, Home, Tab, a recalled prompt) makes the page read the agent's input box on the screen at Enter
  instead: the cursor is in it, so its line, and the lines of the same box above, are the prompt once the frame and the prompt mark
  are taken off. Nothing typed since the last Enter (a menu answered with the arrows) is no prompt; neither is a `/` command, a `!`
  shell line (the agent's RESERVED_PREFIXES) or a one-character answer.
- **A Studio button** that types a prompt (`typePrompt`, POST `/api/tabs/<t>/send`) and **the phone app** (`/m/v1 … send`,
  `mode: input`, not an answer to a dialog): the server has the exact text.
- **The sysop** (its `run` into an agent tab): it types through `swarmbox-tabs`, straight into herdr-core, so the Studio sees none of
  it; after the text is submitted the sysop posts it to POST `/api/tabs/<t>/prompts` (`{text, src: "sysop"}`, loopback only;
  `tabsclient.record_prompt`), best effort: a Studio that is not running records nothing and the run goes on.

The page sends what it captured as `{type: 'prompt', text}` on the tab's PTY socket, the way its keys go: while that socket
reconnects, both wait in the same queue and go when it opens (so a prompt the agent gets is never one the server misses), and while
the terminal is shown offline the keys are dropped, so nothing is captured (the bar never shows a prompt the agent did not get). The
prompts live on the server, never in the browser: a page opened anywhere shows the same ones. The server (`prompt-store.mjs`, through
`session-hub.mjs recordPrompt`) keeps them for an agent tab only: the newest 20 of each tab, saved to
`$XDG_STATE_HOME/swarmbox/prompts.json`. A tab is its session's pin (`swarmbox.pin_id`) when it has one: the same session parked and
woken, or brought back after a restart, is a new terminal that goes on with the same conversation and keeps its prompts. Else it is
its address and its `created_ms` (herdr-core may give an old address to a new terminal, which starts with none). Every snapshot
carries the newest of each live tab (`prompts`), a `prompts` message goes to every page at once, and GET `/api/tabs/<t>/prompts`
lists them.

## The way back

When the page captures a prompt it puts a marker (xterm.js `registerMarker`) on the cursor's line: the marker moves with the
history. An agent prints the prompt back near it (Claude Code one line above, once its input box is gone), and may print the whole
conversation again (Claude Code after a resize, which disposes of the markers), so going back looks for the prompt's first words next
to the marker, then in the whole history, newest first; a line that starts with a prompt mark (`❯ `, `> `) wins over one that only
has the words. A prompt this page did not see typed (the phone, another page) is found by its words alone.

The way back scrolls to the prompt's first line and lights every row of it for a moment: a long prompt wraps, a multi-line one goes on
in lines of its own (Claude Code indents them). Its words are followed down from the first line, spaces, frame and prompt marks
aside, until they are all there or a line is not theirs (the agent's answer); a blank line counts only inside the prompt
(`promptRows`).

There is no way back when the prompt left the terminal's history (Settings › Terminal › Scrollback), and none for an agent that
draws a full screen (the alternate screen): its history is inside the program, not in the terminal. The button then says so.

## Over a chat

The bar is the same over a conversation of the Chat (`docs/chat-mode.md`), and nothing is captured: the chat has its own messages. The
engine gives the newest one, with its id and how many there are, in the chat's summary, and the newest 50 at
GET `/api/tabs/<cN>/prompts`. The way back goes by the id (`reveal` of `tab-views.js`), so it always leads to the message itself: the page
asks for the older ones when it does not have it, puts it at the top and lights it for a moment.

## Why the way back needs the normal screen

Measured with each agent in a private herdr-core, driven by a headless xterm through the Studio's own attach code:

| Agent | Screen | Input line at Enter | The prompt printed back |
|---|---|---|---|
| Claude Code 2.1 | normal (inline) | `❯ text` | one line above, `❯ text`; a paste shows in full |
| Antigravity 1.5 | normal (inline) | `> text` | on the same line, `> text` |
| Codex 0.177 | alternate | `› text` | inside its own screen |
| OpenCode 2.5 | alternate | `┃  text` | inside its own screen |
| Grok Build 1.0 | alternate | `│ ❯ text │` | inside its own screen |
| Copilot 1.0 | alternate | `┃ text` | inside its own screen |

The screen at Enter can lag the keys by a few milliseconds (the last characters of a fast paste not drawn yet), which is why the
typed text comes first and the screen only when the keys are unsure.

## Known limits

- A prompt sent with nothing typed (an agent's suggested prompt accepted with Tab, a recalled one sent as it is) is not caught: with no
  keys typed, an Enter cannot be told from the answer to a menu.
- After an arrow, Esc or Tab, the text comes from the screen at Enter. Keys sent faster than the agent redraws (a script, not a person)
  can leave the last edit out.
- Only what goes through the box's server is seen: a prompt typed in the Terminal Cockpit (`swarmbox` in a terminal) or in an
  `hc attach` reaches the agent without passing by a page, and is not recorded.
- The phone app records its prompts but does not show the bar yet (that is a contract change, `contracts/`).
