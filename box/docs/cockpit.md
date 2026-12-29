# The terminal cockpit

`swarmbox` (or `sx`) opens the terminal cockpit in your host terminal: a sidebar with the terminals of the box and their state, the active
one in 24-bit colour, and the panel of the main bot, with nothing installed on the host. It is `container/cockpit/main.mjs`, run in
the box by `mux_attach_interactive` of `container/scripts/mux/herdr.sh`; `SWARMBOX_HERDR_RAW=1` gives `hc attach` instead.
`swarmbox run <command>` does not use it: it attaches to the command's own terminal with `hc attach`, so exit codes and detaching stay
exact.

The cockpit is a client of the box, as the Web Studio and the app are: what it shows and asks goes through [box-v1](core.md) and
[bots-v1](bots.md), on their sockets. So a terminal has the same name, state and size rule everywhere, and the panel is that of the main
bot, whatever it is called, or of the first that talks when nobody was chosen.

| File (`container/cockpit/`) | What it does |
|---|---|
| `main.mjs` | the program: the terminal of the person, its keys and its size |
| `box.mjs` | the box, through its API: the terminals, the settings, what is typed and drawn |
| `bot.mjs` | the bot of the panel, through its API |
| `session.mjs` | what the cockpit does: it follows, opens, closes and asks |
| `keys.mjs`, `input.mjs` | the keys, and what each does |
| `pane.mjs`, `chrome.mjs`, `ansi.mjs` | the drawing |
| `themes.mjs`, `words.mjs` | the colours of the eight themes ([theme.md](theme.md)); the words |

## Layout

The screen is drawn from an `@xterm/headless` buffer per terminal, as rows of 24-bit ANSI; only the rows that changed are written,
inside synchronized output (`\x1b[?2026h` ... `\x1b[?2026l`). Below 40×12 the frame is one line, "Terminal too small: needs 40×12, now
W×H". `computeLayout` in `ansi.mjs` places the panes:

- **Top bar** (1 row): the brand, the active tab and its state or folder, from 96 columns the bot's state (when its panel is closed or
  an action waits) and the theme, from 112 the
  clock, and `^A ?`. A click on its left end toggles the tab list, on its right part the panel of the bot.
- **Tab list** (19 to 25 columns, a fifth of the width; shown from 100 columns, never under 72): the numbered tabs with their state dots
  (green idle or done, accent working, amber blocked, red error), a progress or blocked line when there is room, "+ New tab" and the theme
  row.
- **Terminal**: the active buffer, with scrollback by `Shift+PgUp`/`PgDn` or the wheel. It keeps at least 30 columns; when both side
  panels do not fit, the one toggled last stays.
- **Panel of the bot** (26 to 36 columns, 28% of the width; shown from 124 columns, from 80 while an action waits, and while the goal box has
  focus; never under 78): the state, the activity, a pending action with a countdown and **Allow** / **Veto**, a tab blocked on a dialog
  with **Allow** / **Deny** (they type `y` or `n` into that tab), and the goal box. Stopping a running goal is `Ctrl+A X`.

## Keys

Every binding is in `keys.mjs`; the footer and the help are built from it, and `tests/fast/test_cockpit_keys.mjs` feeds each
key through `input.mjs`. Any other key goes to the active terminal.

- **`Ctrl+A`, then:** `1`..`9` a tab; `n` / `p` next / previous; `c` a new shell tab; `C` a new tab of the default agent; `x` close the
  active tab (not the last); `b` the tab list; `s` the panel of the bot; `g` the goal box; `a` allow what the bot waits on (or `y` to a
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

Every word of the cockpit comes from `words.mjs`, in en-US and pt-BR. The language is the box's setting `language.people`
(the Studio's too, [web-terminal.md](web-terminal.md)); with `auto`, `LC_ALL`, else `LC_MESSAGES`, else `LANG` decides (`pt*` gives
pt-BR). It is read once, at start.

## Failures

- A failed action is a sentence that says what happened and what to do; what the box answers in its own words is shown as it is, cut to one line.
- When the box does not answer, the pane shows "Reconnecting…" over the last output, a key typed is refused with one line, and after 10
  seconds it says how to leave and what to run on the host. When the box is back, the terminal is drawn again and keys go to it.
- What is typed before a new terminal is there is kept for it. It never goes to the one that was active before.
