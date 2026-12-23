# The shared browser

The box has one headless Chromium that the agents' MCP servers share, started at its first use and stopped when idle; the Web Studio's
Browser page (`/browser`) watches and drives it, and Settings > Browser sets it up.

## Modes

The image's `chrome-devtools` MCP server ([mcp.md](mcp.md)) drives a headless Chromium. Where that Chromium lives is the mode:

| Mode | Who starts Chromium | Who can see it |
|---|---|---|
| `shared` (the default) | `swarmbox-browser`, once for the whole box | anyone in the box, on its DevTools port (127.0.0.1 only); a viewer through the Studio |
| `isolated` | each agent session, at its first browser tool call (`--headless`, a private profile) | nobody: no port is open |
| remote (`BROWSER_URL` of the box) | you, outside the box | as you set it up; this wins over both modes |

In `shared` mode the agents see each other's tabs: one may select a page another one opened. It is the default so the Browser page
shows what the agents do; choose `isolated` when parallel agents must not touch each other's pages.

```
swarmbox-browser mode isolated   # saved in ~/.config/swarmbox/browser.json; swarmbox-mcp sync gives the agents the new list
swarmbox-browser status          # running, port, connections, pages, memory
swarmbox-browser start | stop
swarmbox-browser set idle-minutes 30   # 0 never stops it; a running browser follows the change
swarmbox-browser set profile kept      # keep cookies and logins between starts (fresh: a new profile each time)
```

An agent session that is running keeps the browser it had; the next one gets the new mode.

## Started at the first use, stopped when idle

- `swarmbox-mcp generate` gives a browser client (a server with `browserUrlArgs`) the command
  `swarmbox-browser mcp -- chrome-devtools-mcp --browserUrl=http://127.0.0.1:<port>`, still behind `swarmbox-mcp-lazy`. The lazy
  proxy runs that command only at the session's first tool call, and `swarmbox-browser mcp` starts Chromium (under a lock, one start
  for many callers) before it runs the server. A session that never calls a browser tool starts nothing.
- The supervisor (`swarmbox-browser serve`, ~5 MB) runs Chromium in its own process group and counts the established connections to
  the DevTools port every 5 s (`/proc/net/tcp`). Each MCP server and each viewer holds one websocket. After `idleMinutes` (default
  10; 0 never) with none, it stops Chromium and removes its profile. The next use starts it again in about half a second.
- The profile is new at every start (`profile: fresh`, the default), so logins do not survive a stop; `profile: kept` keeps cookies and
  logins between starts (Settings, below). Chromium writes new cookies to disk within about 30 s: a stop sooner than that after a
  sign-in loses it.
- One exception to "nothing before the first use": the very first session after the command line changes has no discovery cache
  yet, so `swarmbox-mcp-lazy` runs the server at once and Chromium starts with it (then stops when idle).

Chromium is started with `--remote-debugging-address=127.0.0.1` and without `--remote-allow-origins`: a client that sends an
`Origin` (a web page, including one Chromium itself opened) is refused, so a page an agent visits cannot drive the browser over CDP.
A viewer reaches it through a proxy that drops the `Origin` header.

It is the ordinary Chromium on the platform with no display (`--ozone-platform=headless`), not `--headless`: that one calls itself
`HeadlessChrome`, to which sites such as x.com answer 403, and a `--user-agent` over it empties the client hints (architecture,
bitness, full version list). This way the user agent and the hints are Chromium's own and agree. `--keep-alive-for-test` keeps it
running when its last tab closes, as `--headless` does.

## Watching it: the Browser page

The Web Studio shows the shared browser at `/browser`: alone in a browser tab, or in the side panel (the globe button in the dock,
or "Browser" in the command palette). The page:

- starts Chromium if it is not running (opening the page counts as a use) and shows its pages as tabs: switch, open, close;
- streams the page with `Page.startScreencast` through the Studio (`/ws/browser/<target>`, same origin only) and, once the page is
  still, replaces the last frame with a screenshot at the viewer's full pixel ratio (a JPEG of quality 92), so small text and
  captchas stay legible;
- sends mouse, wheel, touch and keys back (`Input.*`), with a text field for a phone's keyboard;
- pastes this device's text into the page with Cmd+V or Ctrl+V;
- lists the agents' steps beside the page: each browser tool call an agent made, who made it (its tab), its arguments and its answer.

While someone watches, the page sets the viewport to the size of the viewer (`Emulation.setDeviceMetricsOverride`, at the screen's
pixel ratio when HiDPI is on), and agents see that viewport too; the override goes when the viewer leaves.

### When the page shows at the wrong size

A tab has one size for everybody who watches it, and the last viewer to connect sets it. "Fit to this screen", in the page's options
menu (⋯), takes the size again for this window.

`<workspace>/.local/state/swarmbox/browser-size.log` says what happened, one line per change (2 MiB and one older file, as
`pty-size.log`). `fit` is a size set by the page, `change` one that nobody asked this viewer for, `refit` a press of "Fit to this
screen" (so the line, and those before it, show what was wrong) and `refitted` the result. The fields:

| Field | What it is |
|---|---|
| `want`, `mobile` | the size and pixel ratio asked for the page, and whether as a phone |
| `page` | what the page has: its size, `@` its pixel ratio, `_z` its zoom |
| `cast`, `still` | the pixels of the last moving and still images |
| `box`, `stage` | where the image shows, and the room it has |
| `window`, `outer`, `dpr`, `pinch` | the viewer's window, its pixel ratio (the browser's own zoom changes it) and its trackpad or touch zoom |
| `viewer`, `panel`, `conns`, `ua`, `via` | which page wrote the line, whether in the Studio's panel, how many connections Chromium had, the browser, tunnel or direct |
| `ago` | milliseconds between the change and the line's time |

It holds sizes only, never an address or a text of a site.

### The Browser page's states

The stage under the address bar shows one of these at a time (`tests/slow/test_browser_page.py` drives each one with a real
Chromium):

| State | When | What it shows |
|---|---|---|
| first look | the page opens | only a small ring (and the panel's × and ↗) until the page is drawn at its final size; 8 s at most, 6 s by CSS alone |
| loading | no image yet: the browser starting, a tab opening | a ring and one line |
| live | the page | the screencast, then a sharp still when it stops moving |
| switching | another tab picked, or the one on show closed | the last image, dimmed, under a ring, until the other tab is drawn |
| reconnecting | the socket dropped (the browser stopped by hand or when idle, a tunnel hiccup) | the same, with "Reconnecting…"; the list is read again first, so a tab that is gone is not waited for |
| empty | no tab open | a card: what to do, and a New tab button (an address typed in the bar also opens one) |
| failed | the browser did not start | a card naming `/tmp/swarmbox/browser/chromium.log`, with Try again |
| crashed | the tab's renderer died (`Inspector.targetCrashed`) | a card with Reload |
| blocked | the page was held before this viewer came (a dialog opened earlier, a busy script): `Page.enable` unanswered for 1.5 s while the browser answers | a card with Reload |

Over the live page:

- a dialog of the page (`alert`, `confirm`, `prompt`, `beforeunload`) shows as a dialog of the Browser page; OK, Cancel, Enter and
  Escape answer it (`Page.handleJavaScriptDialog`), and an agent that answers first makes it go away here too. Chromium shows a
  dialog only to the sessions attached when it opened: one that came later is the blocked state above;
- a thin bar under the address while the main frame loads, and Reload turns into Stop;
- the pointer takes the page's cursor (a screencast carries none): the page is asked what is under it, one question at a time,
  so a link shows a hand and a text field a caret;
- a new window the page opens (a link with a target, `window.open`) is followed, as a browser does, when it appears within 6 s;
- closing the tab on show moves to its right neighbour (else the left one); closing the last one leaves the empty card, never the
  closed tab's last image;
- the strip keeps its order (Chromium lists tabs by last use); a blank tab is called "New tab".

### The agents' steps

`swarmbox-browser mcp` relays the MCP server line by line, untouched, and writes each `tools/call` and its answer to
`/tmp/swarmbox/browser/activity.jsonl` (0600, in a 0700 folder; rotated to `.1` past 2 MB): the tool, its arguments (strings cut at
300 characters), whether it succeeded, how long it took and the first line of its answer, with the agent's terminal id
(`HC_TERMINAL_ID`) and folder. The page reads it through `GET /api/browser/activity?since=<ms>`.

### The routes

| Route | What it does |
|---|---|
| `GET /browser` | the page |
| `GET /api/browser` | status (mode, running, memory, connections) and the open tabs |
| `POST /api/browser/start`, `/stop` | start or stop Chromium |
| `POST /api/browser/mode` | `{"mode": "shared" \| "isolated"}` |
| `POST /api/browser/settings` | `{"idleMinutes": 0..1440, "profile": "fresh" \| "kept"}` (either or both), through `swarmbox-browser set`; answers the status |
| `POST /api/browser/tabs`, `DELETE /api/browser/tabs/<id>` | open a tab (http(s) or about:blank only), close one |
| `GET /api/browser/activity?since=` | the agents' steps after `since` |
| `WS /ws/browser/<id>` | the page's DevTools socket, Origin and cookies removed |

The routes reach Chromium's DevTools endpoints with `node:http` (`http-client.mjs`), never `fetch`: the box runs the Studio as
`node --lite-mode`, which has no WebAssembly, and `fetch` (undici) needs it to parse HTTP. `tests/fast/test_browser_web.py` runs with the
flag, and `tests/fast/test_http_client.py` keeps `fetch` out of the server's modules.

## Settings

`$XDG_CONFIG_HOME/swarmbox/browser.json` (`~/.config/swarmbox/browser.json` in the workspace):

| Field | Default | Meaning |
|---|---|---|
| `mode` | `shared` | `shared` or `isolated` |
| `idleMinutes` | `10` | minutes without a connection before Chromium stops; `0` never |
| `port` | `9222` | the DevTools port on 127.0.0.1 (1024 to 65535) |
| `profile` | `fresh` | `fresh`: a new profile at every start; `kept`: `$XDG_DATA_HOME/swarmbox/browser/profile` (0700) keeps cookies and logins between starts, for every agent that uses the browser |

A value out of range is the default's. The supervisor reads `idleMinutes` again at every count, so a change applies to a running
browser; `profile` applies from the next start (`running-profile` in the runtime folder says which one the running browser has, and
`status` reports it as `runningProfile`). Runtime files are in `/tmp/swarmbox/browser/` (`lock`, `serve.pid`, `chromium.pid`,
`running-profile`, the profile, `chromium.log` of the current run).

### Settings > Browser

The Studio's Settings has a Browser section (`public/app/settings-browser.js`):

- **Mode**: isolated or shared. The change runs `swarmbox-mcp sync`, so the control shows a spinner until the agents have the new
  list. When the host sets a remote browser, a note says it wins over the mode.
- **Shared browser** (shared mode only): Chromium's state (memory, tabs, connections) with Open the Browser (the side panel), Start and
  Stop; **Stop when idle** (5, 10, 30 or 60 minutes, or never; a value set by hand stays among the choices); **Keep logins** (the
  `kept` profile). While the running browser has the other profile, a note says that a stop applies it.
- **Remote browser**: `BROWSER_URL`, set in the box at once (over the host's value; the agents started after it use it), under
  Advanced.

The section reads `GET /api/browser` again every 5 s while it is on screen: the browser starts and stops on its own.

## Looking like a person's browser

Sites that fight bots read more than the user agent. Besides its own user agent and client hints, the shared Chromium reports a
1920x1080 screen, has WebGL by software (`--enable-unsafe-swiftshader`; a browser with
none is rare; it costs no memory until a page draws with WebGL: 278 MB PSS at about:blank with it or with `--disable-gpu`)
and asks for the languages of the person's browser (`detected` in `language.json`, else the Studio's language, then English); the first one is also its own locale (`Intl`), through
`LANGUAGE` and the image's `chromium-l10n`. What it cannot hide: its address is the box's, it has no history, and the WebGL renderer says SwiftShader. A kept profile
(`"profile": "kept"`) with a site's login in it is what makes challenges rare: sign in once on the Browser page.

## Measured

- Memory (Pss of the whole group, `swarmbox-browser status`): about 345 MB with one blank tab, 390 MB with a Wikipedia page and the MCP
  server attached. In `isolated` mode each agent session that used the browser holds its own Chromium.
- The still frame is a JPEG of quality 92, not a PNG: a PNG screenshot of a page of photos was 1.7 MB at 2x and 3.2 MB at 3x in one
  websocket message, which the tunnel dropped; the JPEG is 0.43 and 0.8 MB, faster to take, and as legible. Screencast frames come at 1x
  whatever the pixel ratio, so the sharpness of a still page is the screenshot's alone.
