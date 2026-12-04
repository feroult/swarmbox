# Herdr Cockpit & Native Sysop Agent Design

This document specifies SwarmBox's native terminal experience and remote `herdr-app` integration on top of `herdr-core` (`hc`), complementing the browser Web Gateway described in `docs/mux-architecture.md`.

## Goals

1. **Terminal parity with the Web UI (`sx` / `swarmbox`):** running `swarmbox` (or `sx`) opens a 3-pane SwarmBox Terminal Cockpit directly inside the user's host terminal — sidebar with live OSC 7501 status dots, full 24-bit center PTY, right-hand Sysop panel with live approvals and goal input, and the 5 synchronized themes — with zero extra software installed on the host.
2. **Single source of truth (`herdr-core`):** the Web UI, the Terminal Cockpit (`cockpit.mjs`), `swarmbox-tabs`, and any external `herdr-app` client all attach to the exact same `herdr-core` daemon and see the exact same live terminals.
3. **Sysop as a native OSC 7501 agent for `herdr-app` without UI duplication:** Sysop publishes a persistent `herdr-core` terminal labeled `swarmbox.role=sysop` that speaks native OSC 7501 (`idle`, `working`, `blocked:permission`, `done`, `error`) so remote `herdr-app` users can monitor and interact with Sysop in their Agent Inbox, while the SwarmBox Web UI, Terminal Cockpit, and `swarmbox-tabs` filter out `swarmbox.role=sysop` so Sysop appears only in its dedicated panel and never as a duplicate tab.
4. **Remote `herdr-app` readiness:** external `herdr-app` clients connect over the existing Podman/SSH transport (`hc machine add <name> --via 'podman exec -i <box> hc connect'`) without exposing any extra TCP port.

## Visibility Matrix (`swarmbox.role=sysop`)

| Surface | Regular terminals | `swarmbox.role=sysop` terminal |
| --- | --- | --- |
| **Web UI (`herdr-web`)** | Shown in left sidebar tab list | Hidden from tab list; Sysop shown exclusively in right panel / mobile glass capsule |
| **Terminal Cockpit (`sx`)** | Shown in left sidebar tab list | Hidden from tab list; Sysop shown exclusively in right panel |
| **`swarmbox-tabs` (`HerdrBackend`)** | Listed & targetable by Sysop brain | Hidden from `list`, `active`, `screen`, `send` so Sysop never inspects or drives itself |
| **`herdr-app` / `hc ls`** | Shown as terminals/agents | Shown natively in Agent Inbox with live OSC 7501 states and interactive prompt |

## Component 1: Shared Herdr Runtime Module (`container/web/herdr/hc-client.mjs`)

Both `server.mjs` (Web Gateway) and `cockpit.mjs` (Terminal Cockpit) share one ESM module to prevent drift:

- **`HerdrClient`:** framed binary JSON-RPC 2.0 client over `hc connect` (`FRAME_DATA=0`, `FRAME_CREDIT=1`, `FRAME_CLOSE=2`, `FRAME_RESIZE=3`, `FRAME_FOCUS=4`) with automatic `CREDIT` flow control, reconnect backoff, and live event state.
- **`isHiddenRole(terminal)`:** returns `true` when `terminal.labels && terminal.labels['swarmbox.role'] === 'sysop'`. Applied by `listSnapshot()` so neither UI lists internal role terminals as user tabs.
- **Theme registry (`COCKPIT_THEMES` + `HERDR_THEMES`):** exact 5 palettes (`purple-glow`, `catppuccin`, `tokyo-night`, `nord`, `rose-pine`) persisted in `~/.config/swarmbox/herdr-web-theme` (`readSavedTheme` / `saveTheme`), keeping Web UI and Terminal Cockpit synchronized in real time.
- **Active-tab tracking:** `readActiveTab()` / `writeActiveTab()` reading/writing `$SB_RUN_DIR/herdr-active-tab`.
- **Real Sysop state reader & CLI bridge:** `readSysopSnapshot()` (reading `status.json`, `state.json`, `calls.jsonl`, `say.jsonl`, `pending_action.json`, plus live OSC 7501 `blocked` terminals) and `runCommand()` for `swarmbox-sysop goal|approve|veto|stop`.

## Component 2: SwarmBox Terminal Cockpit (`container/web/herdr/cockpit.mjs`)

Launched by `mux_attach_interactive` in `container/scripts/mux/herdr.sh` (with fallback to `hc attach` when `SWARMBOX_HERDR_RAW=1` or when `cockpit.mjs` is unavailable). `mux_attach_command CMD` continues to attach directly to the single command terminal via `hc attach` so shell command exit codes and detach semantics remain exact.

### Rendering Architecture

- **Terminal emulator:** `@xterm/headless` (`5.5.0`, MIT, pure JavaScript — no native compilation, zero `node-pty`) maintains an exact headless screen buffer per attached `herdr-core` terminal at the center viewport dimensions `(paneCols, paneRows)`.
- **Compositor:** composes each frame as rows of 24-bit TrueColor ANSI (`\x1b[38;2;r;g;bm` / `\x1b[48;2;r;g;bm`) and writes only the rows that differ from the last frame, inside synchronized output (`\x1b[?2026h` ... `\x1b[?2026l`), then the cursor. A render that changed no row and did not move the cursor writes zero bytes (no sync or cursor sequence). A cell past the end of a buffer line (the buffer is narrower than the pane for a moment) is drawn as a blank.
- **Too small:** below 40×12 the frame is one centered line, "Terminal too small: needs 40×12, now W×H" (a shorter "Needs 40×12, now W×H" when that does not fit), and nothing else is drawn.
- **Responsive 3-pane layout** (`computeLayout` in `cockpit-ansi.mjs`):
  - **Top bar (1 row):** brand mark, active tab name and its state or folder, the Sysop's state pill (from 96 columns only when the panel is closed or something waits on you), from 96 columns the theme, from 112 the clock, and the help chord `^A ?`. A click on its left end toggles the tab list; on its right part, the Sysop panel.
  - **Left sidebar** (19–25 columns, a fifth of the width; shown by default from 100 columns, never under 72; toggleable): "TERMINALS" and the count, the numbered tabs with their OSC 7501 dots (green = idle/done, accent = working, amber = blocked, red = error), a progress or blocked line under a tab when there is room, then "+ New tab" (`^A c`, a shell) and the theme row (`^A t`).
  - **Center viewport:** exact 24-bit cell rendering of the active `@xterm/headless` buffer (foreground, background, bold, dim, italic, underline, inverse, wide characters, real cursor positioning, scrollback viewing via `Shift+PgUp`/`PgDn` or the wheel). It keeps at least 30 columns: when the two side panels do not both fit, the one toggled last (the Sysop panel while something waits or the goal box has focus) stays.
  - **Right Sysop panel** (26–36 columns, 28% of the width; shown by default from 124 columns, from 80 while an action waits, and whenever the goal box has focus; never under 78; toggleable): the state pill, the activity feed, a pending action as an `ALLOW?` or `SENDING` card with a countdown and two buttons, **Allow `^Aa`** and **Veto `^Av`**, a tab blocked on a dialog (OSC 7501) as a `BLOCKED` card with **Allow** and **Deny** (they type `y` or `n` into that tab), and the goal box ("Ask the Sysop"). Stopping the running goal has no button: `Ctrl+A X`.

### Languages

Every word the cockpit shows (footer, help, sidebar, Sysop panel, goal box, toasts, the "Connecting…" frame) comes from `cockpit-i18n.mjs`, in en-US and pt-BR. The language is the box's `ui` choice in `language.json` (`agent-language.mjs`, the Studio's setting); with `auto`, the terminal's locale decides: `LC_ALL`, else `LC_MESSAGES`, else `LANG`, `pt*` giving pt-BR and anything else en-US. It is read once, at start.

### Failures and the daemon connection

- A failed action is a sentence that says what happened and what to do: the daemon gone, a tab that no longer exists, `swarmbox-tabs` failing, the Sysop missing or not running, nothing waiting, a timeout each have their own words; anything else keeps a short tail (48 characters) of the raw error after the sentence.
- When the `hc connect` connection drops, `HerdrClient` reconnects with its own backoff. Meanwhile the pane shows a one-line "Reconnecting to the terminals…" bar over the last output, a key typed then is refused with one toast (never dropped silently), and when the connection is back a "Reconnected" toast shows and the active tab is attached again.

### Keyboard & Mouse Ergonomics

Every binding is in one table, `cockpit-keys.mjs`; the footer, the help overlay and this list are built from it (`tests/fast/test_cockpit_words.py` feeds each key through `cockpit-input.mjs`).

- All other keystrokes pass straight to the active `herdr-core` terminal.
- **`Ctrl+A` prefix**, then:
  - `1`..`9`: switch to that tab; `n` / `p`: next / previous tab
  - `c`: new shell tab; `C`: new agent tab (the default agent)
  - `x`: close the active tab (not the last one)
  - `b`: show or hide the tab list; `s`: show or hide the Sysop panel
  - `g`: focus the goal box
  - `a`: allow what the Sysop waits on (or answer `y` to a blocked tab)
  - `v`: veto what waits (or answer `n` to a blocked tab); it does not stop a running goal
  - `X`: stop the Sysop's running goal
  - `t`: next of the 5 synchronized themes
  - `Ctrl+A`: send a literal `Ctrl+A` to the program
  - `?`: open the help (any key closes it)
  - `d` or `q`: detach (all `herdr-core` terminals keep running)
- **`Alt` layer** (any case, mirroring the Web UI): `Alt+1..9` switch tab, `Alt+N` new shell tab, `Alt+B` tab list, `Alt+S` Sysop panel, `Alt+G` goal box, `Alt+T` next theme. Alt+B, Alt+T and Alt+N are bash's word keys (back a word, swap words, history search) and the cockpit always takes them; the cockpit has no key to pass them through, but bash's readline reads `Esc` then the letter as the same key.
- **`Shift+PgUp` / `Shift+PgDn`:** scroll the terminal history (any other key goes back to live).
- **Goal box:** `Enter` sends, `Esc` or `Ctrl+C` goes back to the terminal, `←`/`→`, `Home`/`Ctrl+A`, `End`/`Ctrl+E`, `Backspace`, `Delete`, `Ctrl+U` clears.
- **Help overlay:** lists the whole table; when it does not fit, it uses two columns (from 104 columns), and when even that does not fit, its last line says how many entries are hidden ("… N more: make the terminal taller").
- **SGR 1006 mouse:** click a tab, "+ New tab", the theme row, the Allow / Veto (or Deny) buttons, the goal box, or either end of the top bar; the wheel scrolls the history, or goes to the program when it asked for the mouse or runs on the alternate screen.

## Component 3: Sysop Native OSC 7501 Agent (`swarmbox-sysop agent`)

Implemented in `container/addons/sysop/lib/swarmbox_sysop/agent.py` (pure Python stdlib) and wired into `cli.py` and `ui_host.py`.

### OSC 7501 Protocol (Verified Against `herdr-core 0.1.21`)

`herdr-core` parses colon-delimited `key=value` OSC 7501 sequences terminated by BEL (`\x07`):

| Sysop state (`state.line_of`) | OSC 7501 emitted | Terminal title (`OSC 0`) |
| --- | --- | --- |
| `idle` | `\x1b]7501;state=idle\x07` | `sysop · idle` |
| `working` / `queued` | `\x1b]7501;state=working\x07` | `sysop · <sentence>` |
| `allow?` / `sending` | `\x1b]7501;state=blocked:kind=permission\x07` | `sysop · allow? <sentence>` |
| `done` | `\x1b]7501;state=done\x07` | `sysop · done` |
| `failed` / `stopped` | `\x1b]7501;state=error\x07` | `sysop · <state>` |

### Interactive Session Loop

- Runs inside a persistent `herdr-core` terminal started with `--name sysop --label swarmbox.role=sysop --keep --no-parent`.
- Streams real-time goal steps (`say`, MCP calls, approvals, summaries) cleanly to stdout so both `herdr-app` viewers and `hc read sysop` see readable progress.
- Accepts line input from a human in `herdr-app` or programmatically via `hc send sysop "..."`:
  - While an approval or veto countdown is live: `y` / `yes` / `allow` / `approve` approves (`actions.approve`); `n` / `no` / `veto` / `deny` refuses (`actions.veto`).
  - `/stop` stops the active goal and queue (`actions.stop`).
  - `/status` prints current service state and recent goals.
  - Any other non-empty text publishes a goal on the bus (`actions.publish_goal(..., source="agent")`).

### Lifecycle & Template Seeding (`ui_host.py`)

When `swarmbox-sysop serve --dock` runs:

1. `ui_host.start_ui()` starts `HerdrBridge` (a lightweight background watcher thread in `agent.py`).
2. `HerdrBridge` seeds `~/.config/herdr-core/templates/sysop.md` once (never overwriting user edits) so `hc templates` and `herdr-app` expose the Sysop template.
3. `HerdrBridge` checks `hc ls --json` for a live terminal with label `swarmbox.role=sysop`; if none exists and `herdr-core` is up, it spawns one (`hc run --bg --keep --no-parent --name sysop --label swarmbox.role=sysop -- swarmbox-sysop agent`).
4. In `container/scripts/swarmbox-tabs.py`, `HerdrBackend.list_tabs_raw()` excludes any terminal whose `labels.get("swarmbox.role") == "sysop"`, keeping `swarmbox-tabs` and the Sysop brain cleanly isolated from the bridge terminal.

## Remote `herdr-app` Workflow

Users who run `herdr-app` on their workstation can connect directly to a local or remote SwarmBox container without exposing any extra TCP port:

```sh
# Local SwarmBox container
hc machine add swarmbox --via 'podman exec -i swarmbox hc connect'

# Remote SwarmBox over SSH
hc machine add swarmbox-vps --via 'ssh my-vps podman exec -i swarmbox hc connect'
```

Once added, `herdr-app` discovers all live terminals plus the `sysop` agent (with live OSC 7501 status badges and permission prompts) natively inside the user's own `herdr-app` workspace.
