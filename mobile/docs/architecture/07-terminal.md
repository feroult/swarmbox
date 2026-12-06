# 7. The embedded agent terminal

The agent detail (double tap on an item) can show the agent's live terminal. The terminal is a window into the same
herdr-core terminal the Studio, the cockpit and the Sysop see; closing it on the phone only detaches.

## 7.1 Three ways to see an agent, by cost

| Mode | What it is | Bandwidth | Offline | Secrets |
|---|---|---|---|---|
| **Status** | the item: state, progress, message (OSC 7501) | events only | last known | none |
| **Screen text** | `GET /agents/{id}/screen` → redacted text with `[sel]/[bg]/[err]` marks, rendered as styled text; refreshed on `agent.status` or pull-to-refresh | a few KiB per refresh | the last one is cached | **redacted** by the box's secrets filter |
| **Live terminal** | a terminal emulator widget attached to `WS /agents/{id}/terminal/ws` (1.13) | the raw stream | never cached | raw (what the agent prints) |

The detail opens in **screen text** (cheap, safe to cache, readable on a small screen because it reflows) and offers
"Live" for the full terminal. This keeps most looks at an agent cheap and keeps raw bytes off the phone's disk.

## 7.2 Live terminal: reuse of the PTY bridge

> **As built (1.13, M85).** The full-screen terminal already sized the PTY for the phone (`PUT /agents/{id}/size`, 1.4)
> and typed through `POST /agents/{id}/send`. The live socket is `WS /m/v1/agents/{id}/terminal/ws`
> ([04 §4.10](04-contracts.md)): it carries the bytes of that same held stream (a `replay` first, then live), never
> input and never a size of its own, so the peek/take-over below became the hold (the phone that shows the terminal full
> screen is its active device until it leaves, as a Studio window typed in). The design below is kept for its reasons.

`/m/v1/agents/{id}/pty` is the gateway's existing `/ws/pty/<address>` behind the mobile auth. The protocol stays:

| Frame | Direction | Meaning |
|---|---|---|
| binary | box → app | terminal output (DEC 2026 synchronized frames coalesced by the gateway, so a TUI redraw arrives whole) |
| binary | app → box | keystrokes (only when the device holds the write scope and has taken over) |
| `{"type":"resize","cols","rows","seq","claim"}` | app → box | the size the phone wants; `claim` asks to own the viewport |
| `{"type":"resizing"/"resized",...,"owner"}` | box → app | the resize handshake and who owns the viewport |

### Peek and take over

herdr-core sizes a PTY from its attached streams, and the gateway already has a **viewport owner** per terminal
(`pty-bridge.mjs`). A phone that attached as owner would resize Claude Code on your desktop to 40 columns. So:

```mermaid
stateDiagram-v2
  [*] --> Peek: open Live (attach with focused=0)
  Peek: read-only, scaled to fit, PTY keeps the desktop size
  Peek --> TakeOver: tap "Take over" (signature + step-up)
  TakeOver: owner of the viewport, PTY resized to the phone, input enabled (key bar)
  TakeOver --> Peek: "Give back" / idle 2 min / desktop types
  Peek --> [*]: close
  TakeOver --> [*]: close (viewport goes back to the last desktop owner)
```

- **Peek** attaches passive (`focused=0`), renders at the PTY's size and scales or pans; nothing is sent but the size it
  would like (never claimed).
- **Take over** claims the viewport (the same mechanism as a click in the Studio), shows the key bar (Esc, Tab, Ctrl, arrows,
  `/`), and is a signed, step-up action because it is raw input into an agent that may show a permission dialog.
- A keystroke from the desktop takes ownership back (the gateway's rule today), and the phone falls back to peek.

### Sending text without the raw terminal

Most of the time you want to *tell an agent something*, not type in its TUI. The detail's input box therefore uses
`POST /agents/{id}/send {mode: run}`, i.e. `swarmbox-tabs send`: the per-tab lock, `dialog_open`, `slash_refused` and the
"did it leave the input box" check all apply, and the text is queued by a working agent like a line you typed. Raw PTY
input is reserved for take over.

## 7.3 Rendering

- A terminal emulator widget in Dart (candidate: an xterm-compatible package; the choice is the technology track's) with
  24-bit colour, the box's theme palette (`/api/theme` mapped into `/m/v1/meta`), and a monospace font with Nerd Font
  symbols bundled in the app (the Studio serves its fonts; the app ships them).
- OSC 52 **write** to the clipboard is allowed after a toast; OSC 52 **read** is never answered (same rule as the Studio).
- Hyperlinks (OSC 8) and paths open only after a confirm; paths go to the read-only file preview (`/m/v1/files/read`).

## 7.4 Bandwidth and battery

- Only the open detail holds a PTY socket; leaving the screen closes it at once (the gateway detaches, nothing stops).
- On a metered network the app starts in screen text and asks before Live.
- The gateway may add a per-socket **frame-rate cap** for mobile (for instance 15 frames/s by coalescing output within
  66 ms) — a box change listed in [10](10-box-changes.md).
