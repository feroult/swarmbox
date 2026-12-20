# Web terminal

The box serves its terminals in a browser: the **Herdr Web Studio** (`container/web/herdr/server.mjs`, installed as
`/usr/local/share/swarmbox/herdr-web/`), a client of the herdr-core daemon (`hc`) of the box, so the terminals survive closing the
page. It is on by default and listens on `127.0.0.1:<WEB_PORT>` of your machine, port 7681 unless you change it. `swarmbox url` prints
the address (and the public one, when `swarmbox remote setup` has been run). A second box needs its own port:
`SWARMBOX_NAME=dev swarmbox config set WEB_PORT 7682`, then `SWARMBOX_NAME=dev swarmbox reset`. `swarmbox config set WEB 0` turns it off
(the port is a creation setting: `swarmbox reset` applies it). Inside the box the server always uses port 7681; `WEB_PORT` is only the
host side of the mapping. There is no host-network mode.

Since 0.1.0, the first public release, herdr-core is the only multiplexer of the box: the tmux and ttyd page of the earlier scripts, its `web-terminal.conf`, the
controls strip and `swarmbox-web render` are gone.

**Same tabs in the browser and in your terminal.** The Studio, the terminal cockpit that `swarmbox` opens in your host terminal
(`container/web/herdr/cockpit.mjs`, [herdr-cockpit-design.md](herdr-cockpit-design.md)), `swarmbox-tabs` and the sysop all see the same
live terminals of one herdr-core daemon. A tab opened in one is a tab in the others; closing the page or the host terminal only detaches.
`swarmbox --plain` gives a plain bash instead.

**What the page has.** A sidebar with the tabs (a status dot from the OSC 7501 state each agent reports: idle, working, blocked, error),
buttons to open a shell or an agent, the terminal itself (xterm.js, 24-bit colour, the fonts served by the box: JetBrains Mono and a Nerd
Font symbol set, no CDN), the panel of the sysop when that addon is installed ([sysop.md](sysop.md)) and a settings page that shows the
configuration of the box. The agents are grouped by repository, in the user's order: they move by drag or Alt+↑/↓, fold to one line,
and what waits on the user is listed at the top ([sidebar-order.md](sidebar-order.md)). On a phone the sidebar and the sysop panel become drawers. A new browser gets a short welcome tour of these
controls (Esc or a tap outside skips it; Settings › Appearance or the command palette plays it again).

**Closing a tab.** An idle tab closes at its ✕ at once. A tab whose agent is mid-turn (working, or waiting on a dialog) takes a second
press: its ✕ turns into *End?* for about 4 seconds, and Esc, moving away or pressing elsewhere cancels; a worktree with work to keep
opens its popover first. An agent that says it is working but has not moved for 10 minutes shows a *stuck?* badge (on a phone, a tap
shows what it means under the row); it only reports.

**Toolbar.** Usage, Previews and Settings sit together at the bottom left: in the sidebar's foot, in the status bar while the
sidebar is hidden, and in the foot of the sessions sheet on a phone. Usage ([usage.md](usage.md)) and Previews ([previews.md](previews.md))
open in a side panel (a full-screen sheet on a phone); a Ctrl/Cmd, Shift or middle click opens them in a browser tab instead. A
button is lit while what it opens is open, and Previews shows how many shared previews answer.

**Keys** (left Alt; on a Mac, Option, shown as ⌥): `Alt+1..9` a tab (in the order on screen), `Alt+J` the next agent that waits on you, `Alt+A` a new agent, `Alt+N` a new shell, `Alt+R` rename the tab,
`Alt+K` the command palette; `Alt+B` the sidebar, `Alt+U` the usage, `Alt+P` the previews, `Alt+,` the settings; `Alt+S` the sysop panel,
`Alt+Shift+S` the sysop in center focus, `Alt+G` type a goal; `Alt+T` the next theme, `Alt+=` / `Alt+-` / `Alt+0` the font size. The same
keys work with any keyboard layout (the page matches the physical key). They come from one table (`public/app/shortcuts.js`): the cheat
sheet in Settings › System lists them all, and the status bar shows the ones that fit with an *All shortcuts* link to it.

**Command palette** (`Ctrl+K`, `Cmd+K` or `Alt+K`): one fuzzy search over the open tabs (jump to one), the parked sessions (wake one),
the actions on the active tab (a new worktree agent in its repository, merge its worktree, park it, rename it), the Studio's own actions
(among them the previews, the usage and the tour again),
and the repositories of the box (an agent in one, or a new worktree agent in one). Arrows or `Ctrl+N` / `Ctrl+P` move, `Enter` runs,
`Esc` closes; a screen reader hears the selected row and the number of results. Commands also match their Portuguese words
("custo", "tema"), with or without accents. In a terminal `Ctrl+K` stays the shell's kill-line: there `Cmd+K` or `Alt+K` opens it. Park closes the tab and keeps its
session (and its worktree) as a parked one, which does not start with the box (`DELETE /api/tabs/<id>?park=1`).

**Themes.** Five palettes: Catppuccin Mocha (the default), SwarmBox Purple Glow ([theme.md](theme.md)), Tokyo Night, Nord and Rosé Pine.
The choice is kept in `~/.config/swarmbox/herdr-web-theme` and shared with the cockpit.

**Copy and paste.** `Ctrl+C` copies while text is selected (and is `^C` otherwise), `Ctrl+V` pastes; on macOS `Cmd+C` and `Cmd+V` do the same (`Cmd+C` with nothing selected does nothing), and a program in a terminal can write
the browser clipboard with OSC 52; a clipboard *read* request (`OSC 52 ; ... ; ?`) is never answered, so nothing in the terminal can read
what you copied elsewhere. An image pasted into the page is saved in the box and its path typed into the terminal.

**On a phone.** The terminal keeps one size: the on-screen keyboard goes over it and never resizes the PTY, so an agent's screen is not
redrawn (and nothing reflows) each time the keyboard comes or goes (`public/app/kb-overlay.js`). While the keyboard is up the terminal
slides up so the rows by the cursor stay in view above it, the bottom of the screen by default, where a coding agent's prompt is; the
rows it covers come back when it goes down. A turned phone (another width) is fitted again. The key row under the terminal has, after
Esc, Tab, ^C, the arrows and Enter, **Paste** (the clipboard's text as a bracketed paste, or its image, saved in the box with its path
typed; iOS asks with its *Paste* bubble). A long press on the terminal opens the selection view
(`public/app/term-select.js`): the terminal's text, scrollback included, laid over it row for row in its font, as plain text the phone
selects natively (handles, magnifier, the system's Copy). What is copied, from that menu or the view's Copy button, goes through the
same smart copy as a desk's selection (soft wraps and the agents' boxes undone). The view is a still of the terminal: Close, Esc, a
copy from its button or another tab leaves it, and so does a plain tap on its text, which brings the keyboard back up (an accent frame
tells the view from the terminal, which it otherwise looks like).

**Voice.** With the `voice` addon installed the page has a microphone button: hold it and speak, and what you said becomes a goal on the
bus, which the `sysop` addon acts on when it is installed ([voice.md](voice.md)). The addon's front then owns the web port and passes
everything but `/voice/health` and `/voice/audio` to the Studio.

**Languages.** The box has two, in Settings › SwarmBox › Language, kept in `$SB_CONFIG_DIR/language.json` as
`{"ui": ..., "agent": ..., "detected": ...}`. **Interface** is the language of the Studio's words: `Auto` lets each browser show its own
language (English when it is not a supported one), `English` or `Português (Brasil)` makes every device show that one; changing it
reloads the page. **Language with Agents** is the language of the prompts the Studio's buttons type and of the Sysop
([worktrees-design.md](worktrees-design.md)); its default, `Same as interface`, is the interface's choice, or with `Auto` the browser that
opened the Studio last. The words are in `public/app/i18n/<namespace>.js`, both languages side by side; the page reads them with
`t('namespace.key')` (`public/app/i18n.js`), and static markup with `data-i18n`. A new language is a table in every namespace with the same
keys, `{placeholders}` and plural forms (`tests/fast/test_ui_i18n.py` checks it) and its code in `UI_LOCALES`, `AGENT_LOCALES`, and
`language.py`.

**Restart and rebuild.** Settings › System › Box shows the image the box runs, where it came from (the published image, or a
checkout built in the box), and what is pending. Its button restarts the box, applies settings changed on the host (a reset), or
rebuilds the image from the checkout and switches to it; ⋯ holds the others, *Build from a checkout…* and *Back to the release*. Each
ends the running sessions (the pinned tabs come back), so the first click arms it and the second runs it. The page shows
*Switching…* and reloads by itself when the box answers again. In a terminal of the box the same is `swarmbox-box status|restart|reset|
release|rebuild [--from PATH]`. It needs the host's warden, a systemd user service of the host (`swarmbox warden on` there,
[warden-design.md](warden-design.md); `swarmbox setup` turns it on); without it the card shows the command to run on the host instead.
Rebuilding from a checkout is a dev option of the warden: until `swarmbox warden on --dev` on the host, the card offers no rebuild.

**That local port has no login.** It is published on `127.0.0.1` only, and the server refuses cross-origin websockets and mutating API
calls and forbids framing by another origin, but anything running on your machine can open it, and the shell has `sudo`. To reach it from
elsewhere, put Cloudflare Access in front of it ([cloudflare.md](cloudflare.md)), and do not publish the port on `0.0.0.0`. Every
answer also carries `Referrer-Policy: same-origin`, `Cross-Origin-Opener-Policy: same-origin` and a `Permissions-Policy` that allows
only the microphone. An address the Studio does not have shows a page in its colours with a way back (JSON under `/api/`, plain text
for a program).

**Crashes and logs.** `serve` supervises the web server and restarts it after 1, 2, 4 ... 30 seconds; after five exits within a minute it
stops trying, writes the line "web terminal keeps crashing; see web-terminal.log; last error: ..." to the `health` file and waits for
`swarmbox-web restart` (inside the box). The log is `<workspace>/.local/state/swarmbox/web-terminal.log`: every line of the web server
(`web[pid]:`), the voice front (`voice-front[pid]:`) and the voice service (`voice[pid]:`) starts with the local time; an error nobody
caught is one `uncaught ...` line with its first frame before Node's stack; and each exit leaves a supervisor line
(`supervisor[pid]: web exited (code 1, signal -) after 42 s; restart 3 in the last hour; last error: ...`). `swarmbox doctor` warns when
the web server (or the bus, from `bus.log`) restarted three times or more in the last hour. The server always runs with a UTF-8 locale.

**Terminal sizes.** An agent's terminal has one size for every window and device that shows it: the last one to type, take focus
or open it full screen on the phone sets it, and the others show that size; a mouse move, a focus change or anything else a window
that does not own the size sends never changes it. When the owner's window closes (or the phone leaves full screen), the size goes
to the window that shows the terminal and was used last, 2.5 seconds later on a close (time for a dropped connection to come back).
When a window shows the wrong number of columns,
`<workspace>/.local/state/swarmbox/pty-size.log` says why: one line per event, with the local time, for each attach (the window's
size, its screen and font, whether it came through the tunnel, the browser), each change of the size and of the client that owns it
(and the reason: a key, a focus, a window resize, the phone's hold, herdr), each refused resize and each detach. It keeps 2 MiB and
one older file, `pty-size.log.1`.

[← Back to the README](../../README.md)
