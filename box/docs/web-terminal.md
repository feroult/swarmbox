# Web terminal

The box serves its terminals in a browser: the **Web Studio**, a folder of pages (`web/`) with no server of its own. The
[gateway](gateway.md) gives the files, and the pages are a client of the box as any other: all they show and do goes through the APIs of the
[core](core.md) and of the [bots](bots.md). The terminals are herdr-core's (`hc`), so they survive closing the page. It is on by default; the
gateway listens on `127.0.0.1:<WEB_PORT>` of your machine, port 7681 unless you change it. `swarmbox url` prints
the address (and the public one, when `swarmbox remote setup` has been run). A second box needs its own port:
`SWARMBOX_NAME=dev swarmbox config set WEB_PORT 7682`, then `SWARMBOX_NAME=dev swarmbox reset`. `swarmbox config set WEB 0` turns it off,
the port and all behind it included (the port is a creation setting: `swarmbox reset` applies it). Inside the box the gateway always uses port 7681; `WEB_PORT` is only the
host side of the mapping.

## Same tabs everywhere

The Studio, the terminal cockpit that `swarmbox` opens in your host terminal ([cockpit.md](cockpit.md)), `swarmbox-tabs` and the sysop
all see the same live terminals of one herdr-core daemon. A tab opened in one is a tab in the others; closing the page or the host
terminal only detaches. `swarmbox --plain` gives a plain bash instead.

## The page

A sidebar with the tabs (a status dot from the OSC 7501 state each agent reports: idle, working, blocked, error), buttons to open a shell
or an agent, the terminal itself (xterm.js, 24-bit colour, the fonts served by the box: JetBrains Mono and a Nerd Font symbol set, no
CDN), the panel of the sysop when that addon is installed ([sysop.md](sysop.md)) and a settings page that shows the configuration of the
box. The agents are grouped by repository, in the user's order: they move by drag or Alt+↑/↓, fold to one line, and what waits on the
user is listed at the top ([sidebar-order.md](sidebar-order.md)). On a phone the sidebar and the sysop panel become drawers. A new
browser gets a short welcome tour of these controls (Esc or a tap outside skips it; Settings › Appearance or the command palette plays it
again).

**Closing a tab.** An idle tab closes at its ✕ at once. A tab whose agent is mid-turn (working, or waiting on a dialog) takes a second
press: its ✕ turns into *End?* for about 4 seconds, and Esc, moving away or pressing elsewhere cancels; a worktree with work to keep
opens its popover first, unless another agent is still in it. An agent that says it is working but has not moved for 10 minutes shows a *stuck?* badge
([stuck-detector.md](stuck-detector.md)); it only reports.

**Top of the sidebar.** `+` starts an agent (Alt+A); the search opens the command palette, which finds tabs, agents and actions. The bar
over the terminal says the project, the session and where it works (the main folder or its worktree: a press opens its git), and a state only when the agent works, waits or went wrong.

**Toolbar.** Usage, Previews and Settings sit together at the bottom left: in the sidebar's foot (the drawings alone), in the status bar while the sidebar is
hidden, and in the foot of the sessions sheet on a phone. Usage ([usage.md](usage.md)) and Previews ([previews.md](previews.md)) open in a
side panel (a full-screen sheet on a phone); a Ctrl/Cmd, Shift or middle click opens them in a browser tab instead. A button is lit while
what it opens is open, and Previews shows how many shared previews answer. The list of all shortcuts is in Settings › System.

**Settings.** A window over the Studio (Alt+,; Esc, × or a click outside closes it), a sheet on a phone: the sections at the left in three groups, and each page in parts, a name and
a sentence at the left and the settings in a card at the right (one over the other in a narrow window or on a phone). What a setting does is
under its name; "Only in this browser" marks what the other devices do not get. The search lists the sections and the settings that match
and leads to the one chosen. On a phone, one section at a time.

**Themes.** Ten, six dark and four light, shared with the cockpit: [theme.md](theme.md).

## A shell under the agent

On a desk the panel button of the top bar (Alt+I) opens a shell in the folder of the agent, under its conversation or its terminal
(`web/app/under.js`). It is a session of the box as any other, with its row in the sidebar: hiding the panel leaves it running, and the
button brings the same one back. Each browser keeps which shell is whose, whether it is shown, and the panel's height. The panel only takes
the size of its shell (`resize` with `claim`): the active tab of the box stays the agent. The folder button beside it (Alt+E) opens the
files of the same folder. Both are in the card's menu too, which on a phone is the only place; there the shell opens as a tab.

## Keys

Left Alt; on a Mac, Option, shown as ⌥. `Alt+1..9` a tab (in the order on screen), `Alt+J` the next agent that needs you or has a new
answer, `Alt+W` wake every quiet agent of the list, `Alt+A` a new agent, `Alt+N` a new shell, `Alt+R` rename the tab, `Alt+K` the
command palette; `Alt+B` the sidebar, `Alt+U` the usage, `Alt+P` the previews, `Alt+,` the settings, `Alt+H` the earlier prompts to the
agent of the tab, `Alt+E` the files of its folder, `Alt+I` a terminal in that folder under it; `Alt+S` the sysop panel, `Alt+Shift+S` the sysop in center focus, `Alt+M` the sysop's Now view, `Alt+G` type a goal;
`Alt+T` the next theme, `Alt+=` / `Alt+-` / `Alt+0` the font size. The same keys work with any keyboard layout (the page matches the
physical key). They come from one table (`web/app/shortcuts.js`): the cheat sheet in Settings › System lists them all, and the status
bar shows the ones that fit with an *All shortcuts* link to it.

**Command palette** (`Ctrl+K`, `Cmd+K` or `Alt+K`): one fuzzy search over the open tabs (jump to one), the settled and interrupted sessions (wake one),
the actions on the active tab (a new worktree agent in its repository, merge its worktree, settle it, rename it), the Studio's own actions,
and the repositories of the box (an agent in one, or a new worktree agent in one). Arrows or `Ctrl+N` / `Ctrl+P` move, `Enter` runs,
`Esc` closes; a screen reader hears the selected row and the number of results. Commands also match their Portuguese words ("custo",
"tema"), with or without accents. In a terminal `Ctrl+K` stays the shell's kill-line: there `Cmd+K` or `Alt+K` opens it. Settle closes the
tab and keeps its session (and its worktree) under **Settled**, which does not start with the box. What a restart of the box left waiting is under **Interrupted**.

## Copy and paste

`Ctrl+C` copies while text is selected (and is `^C` otherwise), `Ctrl+V` pastes; on macOS `Cmd+C` and `Cmd+V` do the same (`Cmd+C` with
nothing selected does nothing). A program in a terminal can write the browser clipboard with OSC 52; a clipboard *read* request
(`OSC 52 ; ... ; ?`) is never answered, so nothing in the terminal can read what you copied elsewhere. An image pasted into the page is
saved in the box and its path typed into the terminal.

## The phone's keyboard

The terminal keeps one size: the on-screen keyboard goes over it and never resizes the PTY, so an agent's screen is not redrawn (and
nothing reflows) each time the keyboard comes or goes (`web/app/kb-overlay.js`). While the keyboard is up the terminal slides up so
the rows by the cursor stay in view above it, the bottom of the screen by default, where a coding agent's prompt is; the rows it covers
come back when it goes down; the font stays too (the short window the keyboard leaves is not a turned phone). The row of terminal keys,
pinned by its button, goes over the terminal the same way. A Sysop approval floats over the bottom of the terminal, above the dock. A
turned phone (another width) is fitted again. The key row under the terminal has, after Esc, Tab, ^C, the
arrows and Enter, **Paste** (the clipboard's text as a bracketed paste, or its image, saved in the box with its path typed; iOS asks with
its *Paste* bubble).

Backspace held on the phone's keyboard keeps deleting until it is let go, one character at a time and, after a second, faster and faster
(`web/app/hold-backspace.js`). iOS repeats the key only in a field with text before the caret, so there the terminal's hidden textarea
keeps a filler of zero-width spaces: the system deletes from it, and each deletion goes to the terminal. Single taps always take one.

A tap on the terminal (`web/app/terminal-tap.js`) opens the link it is on, and never brings the keyboard then. In an agent's tab the
keyboard comes only for a tap on its input box: from the top of the box the cursor is in to the foot of the screen, the last four rows
always; on the rest of the screen, or scrolled further up, a tap does nothing. In a shell a tap anywhere brings it.

## Links

A tap or a click opens an `http(s)` address, a file path the box has, and a hyperlink a program prints (OSC 8, how the agents print a
Markdown link). Whether a path exists is asked of the box: when the answer comes after the finger lifted, as over a tunnel, the link
opens then (within 3 seconds, unless something else was touched).

herdr-core's replay, which a page gets when it is loaded or reconnects, keeps a hyperlink's words and colour and drops where it goes. The
page takes it from the agent's transcript (the core's view `screens/links`; Claude Code and Codex): coloured words that are
the label of a link in its answers go where that link goes (`web/app/answer-links.js`). A label written with several targets is told
apart by its order on the screen.

What opens looks like a link (`web/app/link-marks.js`): in an agent's tab the addresses, the absolute paths the box has and the links of
the answers are underlined, and take the theme's bright blue where the program left them in the default colour. No icon: it would cover a
character or push the columns of the line. A relative name (`main.py`) opens with a tap but is not marked, or half of a coding
agent's screen would be underlined. A full-screen program gets the colour and no underline (xterm.js hides it there).

## Selecting text on a phone

A long press on the terminal opens the selection view (`web/app/term-select.js`): the terminal's text, scrollback included, laid over
it row for row in its font, as plain text the phone selects natively (handles, magnifier, the system's Copy). What is copied, from that
menu or the view's Copy button, goes through the same smart copy as a desk's selection (soft wraps and the agents' boxes undone). The view
is a still of the terminal: Cancel, Esc, a copy from its button or another tab leaves it, and so does a plain tap on its text, which brings
the keyboard back up. Its bar at the top tells the view from the terminal: filled with the primary button's colours (`--btn-grad-*`,
`--btn-text`, AA in every theme; never white on `--accent`, which is light in the dark themes), it names the mode and what to do. One
button is solid at a time: Cancel until something is selected, then Copy, beside how many lines are. The text can be scrolled out from
under it. The view fills the room the terminal has, not the terminal, which is taller and slid up while the keyboard or the row of keys
shows: its bar is always whole, under the header. Nothing frames the view, since a ring around the whole terminal reads as a stray focus outline.

## On a phone's Home Screen

The Studio installs as an app (`web/manifest.webmanifest`): Chrome's menu › Install app on Android or a computer, Share › Add to Home
Screen on an iPhone. It opens at `/` in its own window, with no address bar, and every page of the Studio links the same manifest, so
the app is the same wherever it was added from. Behind Cloudflare Access ([cloudflare.md](cloudflare.md)) the manifest is fetched with
the page's cookies (`crossorigin="use-credentials"`), or Access would answer it with its login page and the phone would add a plain
bookmark. The Studio has no service worker: Chrome installs without one, and one would stand between Access's login redirect and the
page. On an iPhone the app keeps its own cookies, apart from Safari's, so it asks for the Access code once when first opened.

Links stay in the app: a new browser tab would leave it for the system browser. A preview of the box opens in the link sheet
([previews.md](previews.md)), a file or a `/view` address in the file viewer, and the Studio's own pages (Usage, Previews, Browser) in
their panel; any other site still opens in the system browser, as does the sheet's `↗`. In a browser tab links open a new tab, as before.

The microphone in the app: on Android it is Chrome's site permission, the same as in a tab. An iPhone keeps none for a Home Screen app
(Safari's per-site Allow does not reach it) and asks again for a new stream after a while, so there the box's way keeps the stream of the
last recording while the app is on the screen and takes it again for the next one: it asks once, then not while you keep using it
(the system's microphone light stays on meanwhile). The stream goes when the app leaves the screen, a call takes the microphone, or after
10 minutes without a recording. Not every iOS has this bug: where the app does take Safari's Allow (Settings for the site, before
adding it), the browser says the microphone is granted and the stream ends with each recording, as in a tab, with no light left on and
no sound when the app leaves the screen. The browser's own recognition opens the microphone by itself and asks each time; in an iPhone's
Home Screen app it starts and then hears nothing (WebKit bug 321436), so there Speak never takes it: the box's recognizer is the only way,
and without it Speak says so ([voice.md](voice.md)). The first Speak of the Home Screen app (or the first after a refusal) asks in the
conversation before the system's prompt comes, and its button opens the microphone inside that tap; a tap before the box answered
`/voice/v1` waits for it (4 s at most) instead of going another way; a recording in which the microphone gave no sound at all is not
sent and says to open the app again. Settings › Voice › Microphone › Test opens the microphone for a few seconds and shows its level.
Each start and failure of Speak is a line of the core's `traces/voice.log` ([voice.md](voice.md#troubleshooting)).

## Voice

The page has a microphone button: speak, and what you said goes to the Sysop as if you had typed it. The words are made by the `voice` addon
when it is installed, or by the browser ([voice.md](voice.md)).

## Language

The box has two, in Settings › SwarmBox › Language, the settings `language.people` and `language.agents` of the box.
**Interface** is the language of the Studio's words: `Auto` lets each browser show its own language (English when it is not a supported
one), `English` or `Português (Brasil)` makes every device show that one; changing it reloads the page. **Language with Agents** is the
language of the prompts the Studio's buttons type and of the Sysop; its default, `Same as interface`, is the interface's choice, or with
`Auto` the browser that opened the Studio last. The words are in `web/app/i18n/<namespace>.js`, both languages side by side
(`web/tests/fast/test_ui_i18n.py` checks that they have the same keys).

## When the box does not answer

One card, in the middle of the page and over every panel, says so, on the desk and on the phone. What is behind it is a little blurred, and
stays in reach. The page cannot know the cause (the
network, a tunnel, a proxy, a machine that sleeps), so the card depends on none: it follows only whether the box answers.

| Without an answer for | The card |
|---|---|
| under 3 s | nothing |
| 3 s | "No answer from the box. Waiting for the connection…" |
| 10 s | the same, with **Retry now** |
| 2 min | "No connection to the box", with **Retry now** and **Reload page** (a reload also shows a sign-in page that stands before the box) |

The time a page is hidden does not count: a phone cuts the connections of a page it hides, so when you open it again the page has 6 s to
connect before it says anything.

The page goes on trying by itself all along, and a connection that hangs is replaced: one that does not open in 12 s, and an open one that
no longer answers while the box does (about 4 s). "Back online" shows for 2 s when the box answers. A restart asked for in Settings uses the
same card, with its own words.

**What you asked for is kept.** A click in Settings, on a tab (a new one, its name, closing it, its worktree) or in the browser, a message
or an answer to the Sysop, a recording or a pasted image made while the box is away waits, and goes when the box answers. The card names
it and offers **Cancel**; Settings shows "Saving…". A reload of the page drops what waits.

**A key is not.** A key of the phone's row, an interrupt or typing goes at once or not at all, and the card says so: a `Ctrl+C` kept for a
box that sleeps would stop whatever runs when it wakes.

**The other pages** (the browser, the previews, the usage, a file) use the card of the Studio when they are in its panel, and have the same
card when they are open in a tab of their own. A panel opened while the box is away loads by itself when it answers.

- After 5 s without news from the box, the page first asks `GET /gateway/v1`, and sends the action only once it is answered.
- Each action has a name of its own, made by the page. When its answer is lost, the page asks again with the same name, and the part of the box
  that did it, which keeps its last 5000 requests on disk, gives the first answer instead of doing it twice, also after a restart.
- When the box cannot know whether it was done (it fell in the middle of typing in a terminal), it says so, and the page asks you to look before
  you try again.
- Every answer of the box carries `X-SwarmBox-Instance`, which the gateway writes. An answer without it (a proxy's error, a sign-in page) is
  not the box's, so the page goes on waiting. Nothing that stands before the box needs to know of any of this.

The code is `web/app/box-call.js` (`box-host.js` and `page-box.js` for the other pages) and, in the box, `container/api/requests.mjs`.
`web/tests/fast/test_box_calls.py` lists the few requests that may go around it.

The terminal dims while its connection is down, and typing waits: a key pressed then is not kept, and the card says so. When only one
terminal is down and the box answers, the notice is over that terminal instead. The code is `web/app/connection.js`: a part of the
page that needs to say that the box is away uses it, not words of its own.

## Restart and rebuild

Settings › System › Box shows the image the box runs, where it came from, and what is pending. Its button restarts the box, applies
settings changed on the host (a reset), or rebuilds the image from a checkout; ⋯ holds *Build from a checkout…* and *Back to the release*.
Each ends the running sessions (the agents come back), so the first click arms it and the second runs it; the page reloads by itself
when the box answers again. In a terminal of the box the same is `swarmbox box show|restart|reset|release|rebuild [--from PATH]`. It
needs the host's warden (`swarmbox warden on`, turned on by `swarmbox setup`; rebuilding needs `swarmbox warden on --dev`); without it the
card shows the command to run on the host. Details: [warden-design.md](warden-design.md).

## That local port has no login

It is published on `127.0.0.1` only, and the [gateway](gateway.md) refuses cross-origin websockets and mutating API calls and the page forbids
framing by another origin, but anything running on your machine can open it, and the shell has `sudo`. To reach it from elsewhere, put Cloudflare Access in
front of it ([cloudflare.md](cloudflare.md)), and do not publish the port on `0.0.0.0`. Every answer also carries
`Referrer-Policy: same-origin`, `Cross-Origin-Opener-Policy: same-origin` and a `Permissions-Policy` that allows only the microphone. The
security model of the box: [design.md](design.md#12-security-model).

## Crashes and logs

The Studio has no process that could crash: the gateway gives its files. `serve` supervises the gateway, the core, the bots and the Chat, and
starts each one again after 1, 2, 4 ... 30 seconds; after five exits within a minute it stops trying, writes "the gateway of the box keeps
crashing; see gateway.log; last error: ..." to the `health` file and waits for `swarmbox-gateway restart` (`swarmbox-core restart`, and so
on). Each has its log in `<workspace>/.local/state/swarmbox/` (`gateway.log`, `core.log`, `bots.log`, `chat.log`), where an exit leaves a
line of the supervisor with how long it ran and the last error. `swarmbox doctor` warns about one that restarted three times or more in the
last hour. What a page reports of itself (the size of a terminal, Speak, the browser's picture, touches) is in `core/traces/` there.

## The active tab

The box has one active tab for every window and device: opening a tab on one shows it on the others. Only an act of the person moves it (a
click, a key, a new tab, the Sysop asked to go there); a page that reconnects, or a terminal that answers its program's queries, does not.
A page whose terminal had a key in the last 30 seconds stays on its tab when another device switches; it still follows the Sysop and
`swarmbox session open --front`.

## Terminal sizes

An agent's terminal has one size for every window and device that shows it: the last one to type, take focus or open it full screen on
the phone sets it, and the others show that size; a mouse move, a focus change or anything else a window that does not own the size sends
never changes it. When the owner's window closes (or the phone leaves full screen), the size goes to the window that shows the terminal
and was used last, 2.5 seconds later on a close. When a window shows the wrong number of columns,
`<workspace>/.local/state/swarmbox/core/traces/terminal.log` says why: one line per attach, size change, change of owner (with the reason), refused
resize and detach, and each change of the active tab (`active`, with who moved it and why). It keeps 2 MiB and one older file, `terminal.log.1`.

A resize makes the agent redraw its screen (Claude Code prints its conversation again), so a window sends one only when the room the
terminal has really changes: the window, the sidebar, the Sysop panel or the shell under the agent opened or closed, the font. Switching tabs never does: the
top bar is one row for every tab, and each agent keeps its own shell under it. The Sysop in focus, which takes the whole stage, leaves the terminal's
size as it was instead of sizing it to nothing, and dragging the Sysop panel's edge sends one size, at the end of the drag.

## Scrollback

Settings › Appearance › Terminal sets how many lines each tab keeps to scroll back (1,500 to 10,000; 3,000 by default). The page asks herdr-core
for that many lines each time it opens a tab's connection, so a reconnect (a phone waking up, a reload) brings the scrollback back in
full. herdr-core keeps a terminal's history by size, `history_mb` in `~/.config/herdr-core/config.toml`: the box seeds 16 (about 9,500
lines at 200 columns, more on narrower terminals; herdr-core's own default holds about 2,900), and a change applies at the next
`hc server restart`. A program that clears the scrollback (`\e[3J`, as some agents do when they redraw) leaves nothing to scroll back
to, whatever the setting.

[← Back to the README](../../README.md)
