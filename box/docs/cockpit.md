# The terminal cockpit

`swarmbox` (or `sx`) opens the terminal cockpit in your host terminal: a sidebar with the tabs and their OSC 7501 state, the active
terminal in 24-bit colour, and the panel of the sysop, with nothing installed on the host. It is `container/web/herdr/cockpit.mjs`, run in
the box by `mux_attach_interactive` of `container/scripts/mux/herdr.sh`; `SWARMBOX_HERDR_RAW=1`, or a missing `cockpit.mjs`, gives
`hc attach` instead. `swarmbox <command>` does not use it: it attaches to the command's own terminal with `hc attach`, so exit codes and
detaching stay exact. The cockpit, the Web Studio ([web-terminal.md](web-terminal.md)), `swarmbox-tabs` and the sysop are clients of the
same herdr-core daemon and see the same terminals.

## Shared code

`container/web/herdr/hc-client.mjs` is shared by the Studio (`server.mjs`) and the cockpit:

- `HerdrClient`: the framed JSON-RPC client over `hc connect` (`FRAME_DATA`, `FRAME_CREDIT`, `FRAME_CLOSE`, `FRAME_RESIZE`,
  `FRAME_FOCUS`), with `CREDIT` flow control and a reconnect backoff.
- `isHiddenTerminal(term)`: true for a terminal labelled `swarmbox.role=sysop`, so neither client lists it as a tab.
- `readActiveTab()` / `writeActiveTab()`: `$SB_RUN_DIR/herdr-active-tab`.
- It re-exports the themes (`HERDR_THEMES`, `THEME_ORDER`, `DEFAULT_THEME`, `readSavedTheme`, `saveTheme` from `themes.mjs`).

The panel of the bot is shared too: `bots-link.mjs` follows the main bot on the socket of the bots service ([bots.md](bots.md)) and `bots-view.mjs`
turns what it says into what both of them draw, with the terminals that wait for an answer (OSC 7501 `blocked`). Its name comes from the service.

The eight themes (five dark, three light; [theme.md](theme.md)) are kept in `~/.config/swarmbox/herdr-web-theme`, so the Studio and the
cockpit show the same one.

## Layout

The screen is drawn from an `@xterm/headless` buffer per terminal, as rows of 24-bit ANSI; only the rows that changed are written,
inside synchronized output (`\x1b[?2026h` ... `\x1b[?2026l`). Below 40×12 the frame is one line, "Terminal too small: needs 40×12, now
W×H". `computeLayout` in `cockpit-ansi.mjs` places the panes:

- **Top bar** (1 row): the brand, the active tab and its state or folder, from 96 columns the sysop's state (when its panel is closed or
  an action waits) and the theme, from 112 the
  clock, and `^A ?`. A click on its left end toggles the tab list, on its right part the sysop panel.
- **Tab list** (19 to 25 columns, a fifth of the width; shown from 100 columns, never under 72): the numbered tabs with their state dots
  (green idle or done, accent working, amber blocked, red error), a progress or blocked line when there is room, "+ New tab" and the theme
  row.
- **Terminal**: the active buffer, with scrollback by `Shift+PgUp`/`PgDn` or the wheel. It keeps at least 30 columns; when both side
  panels do not fit, the one toggled last stays.
- **Sysop panel** (26 to 36 columns, 28% of the width; shown from 124 columns, from 80 while an action waits, and while the goal box has
  focus; never under 78): the state, the activity, a pending action with a countdown and **Allow** / **Veto**, a tab blocked on a dialog
  with **Allow** / **Deny** (they type `y` or `n` into that tab), and the goal box. Stopping a running goal is `Ctrl+A X`.

## Keys

Every binding is in `cockpit-keys.mjs`; the footer and the help are built from it, and `tests/fast/test_cockpit_words.py` feeds each
key through `cockpit-input.mjs`. Any other key goes to the active terminal.

- **`Ctrl+A`, then:** `1`..`9` a tab; `n` / `p` next / previous; `c` a new shell tab; `C` a new tab of the default agent; `x` close the
  active tab (not the last); `b` the tab list; `s` the sysop panel; `g` the goal box; `a` allow what the sysop waits on (or `y` to a
  blocked tab); `v` veto it (or `n` to a blocked tab; it does not stop a running goal); `X` stop the running goal; `t` the next theme;
  `Ctrl+A` a literal `Ctrl+A`; `?` the help (any key closes it); `d` or `q` detach (every terminal keeps running).
- **`Alt` layer** (any case): `Alt+1..9`, `Alt+N` (new shell), `Alt+B`, `Alt+S`, `Alt+G`, `Alt+T`. The cockpit always takes Alt+B, Alt+T
  and Alt+N, which are also bash's word keys; readline reads `Esc` then the letter as the same key.
- **Goal box:** `Enter` sends, `Esc` or `Ctrl+C` goes back to the terminal; `←`/`→`, `Home`/`Ctrl+A`, `End`/`Ctrl+E`, `Backspace`,
  `Delete`, `Ctrl+U` clears.
- **Help:** the whole table, in two columns from 104 columns; when it still does not fit its last line says "… N more: make the terminal
  taller".
- **Mouse** (SGR 1006): click a tab, "+ New tab", the theme row, the buttons, the goal box or either end of the top bar; the wheel scrolls
  the history, or goes to the program when it asked for the mouse or runs on the alternate screen.

## Languages

Every word of the cockpit comes from `cockpit-i18n.mjs`, in en-US and pt-BR. The language is the box's `ui` choice in `language.json`
(the Studio's setting, [web-terminal.md](web-terminal.md)); with `auto`, `LC_ALL`, else `LC_MESSAGES`, else `LANG` decides (`pt*` gives
pt-BR). It is read once, at start.

## Failures

- A failed action is a sentence that says what happened and what to do (the daemon gone, a tab that no longer exists, `swarmbox-tabs`
  failing, the sysop missing or not running, nothing waiting, a timeout); anything else keeps the last 48 characters of the raw error.
- When the `hc connect` connection drops, `HerdrClient` reconnects with its backoff. Meanwhile the pane shows "Reconnecting to the
  terminals…" over the last output, a key typed is refused with one toast, and when the connection is back a toast says so and the active
  tab is attached again.

## The sysop's terminal

`swarmbox-sysop serve --dock` starts `HerdrBridge` (`container/addons/sysop/lib/swarmbox_sysop/agent.py`, through `ui_host.py`). It seeds
`~/.config/herdr-core/templates/sysop.md` once, and when herdr-core has no terminal labelled `swarmbox.role=sysop` it starts one:
`hc run --bg --keep --no-parent --name sysop --label swarmbox.role=sysop -- swarmbox-sysop agent`. The Studio, the cockpit and
`swarmbox-tabs` hide that terminal; `hc ls` shows it.

The terminal reports the sysop's state with OSC 7501 (`state.line_of`), checked against herdr-core 0.1.21:

| Sysop state | OSC 7501 | Title (OSC 0) |
| --- | --- | --- |
| `idle` | `\x1b]7501;state=idle\x07` | `sysop · idle` |
| `working` / `queued` | `\x1b]7501;state=working\x07` | `sysop · <sentence>` |
| `allow?` / `sending` | `\x1b]7501;state=blocked:kind=permission\x07` | `sysop · allow? <sentence>` |
| `done` | `\x1b]7501;state=done\x07` | `sysop · done` |
| `failed` / `stopped` | `\x1b]7501;state=error\x07` | `sysop · <state>` |

It prints the goal's steps as text and reads lines typed into it (or `hc send sysop "..."`): while an action waits, `y`, `yes`, `allow`,
`approve`, `ok` approve and `n`, `no`, `veto`, `deny`, `reject`, `cancel` refuse; `/stop` (or `stop`) stops the goal and the queue; `/status` prints the state and recent goals;
any other text is published as a goal on the bus (source `agent`).
