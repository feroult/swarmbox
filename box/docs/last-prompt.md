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

- **Typed or pasted in the Studio's terminal** (`web/app/prompt-capture.js`, fed by `sendPtyInput`): the page sees every key it
  sends. Printable text and pastes are the prompt; Backspace, Ctrl+U, Ctrl+C, `\` then Enter, Alt+Enter and Ctrl+J edit it. A key
  that makes it unsure (Esc, an arrow, Home, Tab, a recalled prompt) makes the page read the agent's input box on the screen at Enter
  instead: the cursor is in it, so its line, and the lines of the same box above, are the prompt once the frame and the prompt mark
  are taken off. Nothing typed since the last Enter (a menu answered with the arrows) is no prompt; neither is a `/` command, a `!`
  shell line (the agent's RESERVED_PREFIXES) or a one-character answer.
- **Typed by the box**: a button of a page, `swarmbox session send`, the app, the Sysop's `run`. It goes through the core
  ([core.md](core.md)), which has the exact text and writes it down itself.

The page sends what it captured as `{type: 'asked', text}` on the terminal's own socket, the way its keys go: while that socket
reconnects, both wait in the same queue and go when it opens (so a prompt the agent gets is never one the box misses), and while
the terminal is shown offline the keys are dropped, so nothing is captured (the bar never shows a prompt the agent did not get). The
prompts live in the box, never in the browser: a page opened anywhere shows the same ones. The core (`container/core/asked.mjs`) keeps the
newest 20 of each session, for the 80 sessions told something last, in `<state>/core/asked.json`. They belong to the session, not to the
terminal: one that was parked and woken, or brought back after a restart, keeps its prompts. The same words within two seconds, typed by the
box and seen by a page, are one prompt. Each page gets the newest one with the session, and reads the others from the core's view
`screens/asked`.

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

On a phone the bar is the same over a conversation of the Chat ([chat-mode.md](chat-mode.md)); on a desk the conversation has a mark for
each message instead, and the list opens from the clock of the top bar or with Alt+H. Nothing is captured: the chat has its own
messages, and the page reads them from the conversation. The way back goes by the id of the message (`reveal` of `tab-views.js`), so it
always leads to the message itself: the page asks for the older ones when it does not have it, puts it at the top and lights it for a moment.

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
- Only what a page sees typed, or the core types, is known: a prompt typed in the Terminal Cockpit (`swarmbox` in a terminal) or in an
  `hc attach` reaches the agent without passing by a page, and is not recorded.
- The phone app records its prompts but does not show the bar yet (that is a contract change, `contracts/`).
