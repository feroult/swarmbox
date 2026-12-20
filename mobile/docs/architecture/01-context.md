# 1. Context: what the app builds on

Everything below is read from the code and docs of this repository at `2c9be7a`; each fact names its source so it can be
checked. The native app adds a client, not a new box.

## 1.1 The box as it is

```mermaid
flowchart TB
  subgraph Host
    SCRIPT["swarmbox script"]
    CFD["cloudflared connector<br/>(host container)"]
  end
  subgraph Box["box (rootless Podman)"]
    SERVE["serve (PID 1)"]
    BUS(["swarmbox-bus<br/>unix socket 0600, SO_PEERCRED"])
    HC["herdr-core daemon (hc)<br/>terminals = tabs"]
    WEB["Web Studio gateway (Node)<br/>127.0.0.1:7681"]
    FRONT["voice front<br/>/voice/health, /voice/audio"]
    SYSOP["swarmbox-sysop serve<br/>+ resident brain (claude -p)"]
    MCP["sysop MCP server"]
    TABS["swarmbox-tabs (CLI)"]
  end
  Browser -- "https" --> CF["Cloudflare Access<br/>(e-mail one-time code)"] --> CFD --> FRONT --> WEB
  SERVE --> BUS & HC & WEB
  WEB -- "hc connect" --> HC
  WEB -- "pub tab.events / goal" --> BUS
  BUS -- "goal (group sysop)" --> SYSOP
  SYSOP --> MCP --> TABS --> HC
  FRONT -- "pub goal (source voice)" --> BUS
  SYSOP -- "files: state, events.jsonl,<br/>approvals, questions" --> WEB
```

| Piece | What matters for the app | Source |
|---|---|---|
| Web gateway | Node, one `hc connect`; `/ws/pty/<address>` (binary in/out, JSON control: `resize`, `resizing`, `resized`, viewport owner), `/ws/events` (`snapshot`, `event`, `sysop`, `theme`, `sysop_events` with replay of the live goal), `/api/*` (tabs, pins, worktrees, files, config, sysop goal/approve/veto/answer/stop/new/automation/note) | `container/web/herdr/server.mjs`, `session-hub.mjs`, `pty-bridge.mjs`, `routes-*.mjs` |
| Gateway security | listens on `127.0.0.1` only; **no login**; refuses cross-origin WebSockets and mutating calls by `Origin`; a request **without** `Origin` passes (fine for a local port, not for a remote native client) | `http-utils.mjs` `checkSameOrigin`, `docs/web-terminal.md` |
| `/ws/events` | full snapshot on connect and on change (hash dedupe): `terminals`, `active`, `sysop`, `pins`, `worktrees`, `repo_statuses`, `installed_agents`, ...; **no sequence number, no resume**: a reconnect gets a new snapshot and the replay of the live goal only | `session-hub.mjs` `buildSnapshot`, `broadcast` |
| Tabs | a tab is a herdr-core terminal; address `t3`, **never reused** (a good stable id); OSC 7501 state `idle/working/blocked/error/done` with progress and message; the sysop's own terminal (`swarmbox.role=sysop`) is hidden | `docs/design.md` §6 "The tabs" |
| `swarmbox-tabs screen` | text of a tab with **secrets removed** and `[sel]/[bg]/[err]` marks; the safe way to show a screen without the raw PTY | same |
| `swarmbox-tabs send` | the safe way to type: per-tab lock, `dialog_open`, `busy_tab`, `slash_refused`, `not_submitted` | same |
| Bus | publish/subscribe on a unix socket, uid-checked; **no buffering, no ack, no replay**; topics free (`goal`, `tab.events` today) | `container/scripts/swarmbox-bus.py`, `docs/design.md` §6 |
| Sysop | one goal at a time (five wait); MCP calls `box_state`, `read_tab`, `run`, `input`, `wait`, `tab`, `worktree`, `say`, `done`, `schedule`, `trigger`, `notify`, `ask`, `read_file`, `note`; autonomy levels (default `full-auto`); approvals time out after 60 s; questions after `seconds` (default 300); stop interrupts the turn | `docs/sysop.md` |
| Sysop events | per goal `events.jsonl`, event types `call`, `approval`, `call.end`, `say`, `done`, `notify`, `question`, `steer`; plus the audit `events.jsonl` (append-only, rotated at 8 MiB) | `swarmbox_sysop/events.py` `MCP_EVENTS`, `docs/sysop.md` "The audit file" |
| Automations | `schedule` (cron / every / at) and `trigger` (tab blocked/idle/working/done, a regex on the screen, the tab went away), kept in `<state>/sysop/automations.json`, fired as goals with source `schedule`/`trigger` | `docs/sysop-design.md, "Automations"` |
| Notifications | `notify` is a toast in every open Web Studio and a browser notification when allowed; **nothing reaches a phone whose page is closed** | `docs/sysop.md` |
| Voice | `POST /voice/audio`, 16 kHz mono 16-bit WAV; Whisper in the box; the text becomes `{"text"}` on topic `goal`, source `voice` | `swarmbox_voice/front.py`, `docs/voice.md` |
| Remote access | Cloudflare Tunnel + Access with the e-mail one-time code; tunnel token and connector on the **host**, never in the box | `docs/cloudflare.md`, `docs/design.md` §7 |

## 1.2 The gaps a native app exposes

1. **No identity at the box.** The gateway trusts whoever reaches the port; remote access relies on Cloudflare Access's
   browser login, which a native app cannot do silently and which says nothing about *which device* acts.
2. **No resumable stream.** `/ws/events` is "latest snapshot + live goal". A phone that sleeps for an hour cannot ask
   "what happened since I left".
3. **No push.** `notify`, `ask` and pending approvals only reach an open page. The Sysop can be woken by events (triggers),
   but it cannot wake *you*.
4. **Internal shapes.** The snapshot is the Studio's private shape and changes with the Studio; a shipped app needs a
   stable, versioned contract.
5. **Approvals are not attributed.** An approval is a file the panel writes; the docs say so ("Limits of version 1").
   A remote device needs at least an authenticated, audited approval at the gateway boundary.

## 1.3 Constraints that stay

- **The box is the source of truth.** The app holds a cache; nothing is decided on the phone.
- **No telemetry** (`docs/design.md` §12). Push is opt-in, and what leaves the box for push is either nothing readable or
  ciphertext only the device can open.
- **Credentials of the transport stay on the host** (the tunnel token). Anything new that needs the Cloudflare API runs
  on the host side, like `swarmbox remote` does now.
- **The bus stays inside the box.** It has no authentication beyond the uid; it is never exposed to the network.
- **Everything the Sysop does is typed in a tab you can see.** The app adds eyes and a voice, not hands that bypass the
  tabs.
- **The web mobile version stays.** The native app is a second client of the same box, and the two see the same state.

## 1.4 Principles of this architecture

1. **One façade, versioned.** The app speaks only `/m/v1`. The gateway maps it onto what exists.
2. **Sysop-first, not Sysop-only.** Talking, asking and explaining go through the Sysop; approve, cancel, stop, open an
   agent and the terminal are direct calls, so the app keeps control when the brain is slow, down or not logged in.
3. **Events, not polling.** One stream of typed events with a sequence; snapshots only to (re)start.
4. **Idempotent commands.** Every mutation carries a client id, so a retry after a lost answer is harmless.
5. **Least data on the phone.** Cache what is redacted (screen text, summaries), never the raw PTY bytes; nothing secret
   in a push payload in clear.
6. **Graceful degradation.** Live → degraded → offline are designed states, not errors.
