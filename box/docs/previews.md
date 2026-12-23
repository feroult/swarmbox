# Previews: a server of the box at its own address, through the web port

A dev server, Flutter web, a demo or a docs site inside the box is shared by its port, and reached through the **web port** (7681),
so it works at home and through the Cloudflare tunnel alike, with no `--ports` and no change to the tunnel per port:

```
http://3030.localhost:7681/          at home (browsers resolve *.localhost to the loopback)
https://3030.example.com/            through the tunnel, behind the same e-mail login as the Studio
https://flutter.example.com/         the same port by the name given with --name (and flutter.localhost:7681 at home)
```

`port3030.example.com` answers too.

Behind one wildcard certificate (`*.example.com`, many boxes or hosts under one domain), a box can also answer **flat** previews, one
level below the parent of its Studio (opt-in, see [One wildcard level](#one-wildcard-level-flat-previews)):

```
https://mybox.example.com/           the Studio
https://3030-mybox.example.com/      port 3030
https://hello-mybox.example.com/     the name given with --name hello
```

```
browser ── 3030.example.com     ──> Cloudflare Access ──> tunnel ──> 7681 (Web Studio) ──> 127.0.0.1:3030 in the box
browser ── web.example.com      ──> Cloudflare Access ──> tunnel ──> 7681 (Web Studio)
```

## Use

Inside the box, start the server on `127.0.0.1` (0.0.0.0 works too) and share its port:

```sh
flutter run -d web-server --web-hostname 127.0.0.1 --web-port 3030
swarmbox-preview 3030 --name flutter    # prints the addresses (flutter.<domain> first); --open also opens it for you
swarmbox-preview url 3030               # only the address to give (the public one when there is one)
swarmbox-preview ls                     # the shared ports, up or down
swarmbox-preview rm 3030 [3031...]      # stop sharing (--down: every port nothing listens on anymore; --all: every one)
```

A name is one part of an address: a lowercase letter first, then letters, digits and `-`, up to 40. It belongs to one port
at a time (`swarmbox-preview rm <old port>` frees it), so the address by name stays the same when the server moves to another
port. The box's name, `www`, `web`, `localhost` and the first label of the Studio's own host (`studio` for `studio.example.com`) are refused:
the Studio's host is never a preview, whatever is registered. A free-text name of the first form (`my app`) stays a label for
`ls` only.

A built static site has no server of its own: `python3 -m http.server 3030 --bind 127.0.0.1 -d build/web`, then share 3030.

The agents are told this in every session (`container/config/agent-notes.md`, given with the repository context): a file is
shown by its absolute path (the Studio opens it in its viewer, `swarmbox-open FILE` opens it for the user), a server by
`swarmbox-preview`, never by a `localhost` URL, `/api/files/...` or `--ports`.

## The gallery: every preview on one page

The Studio's **Previews** panel (the Previews button of the Studio's toolbar at the bottom left, `Alt+P` or the command palette; a
full-screen sheet on a phone, and `/previews` in a tab of its own; `GET /api/previews` is its data, `previews-gallery.mjs`) lists:

- **Shared**: every port of the registry, with its name, the `<title>` of its page, the repository and branch (or worktree) of the
  program that listens on it, and **Open** / **Copy link** (the public address through the tunnel, the `*.localhost` one at home).
- **Detected, not shared**: a port some program listens on (127.0.0.1 or every address) while it runs in a Git repository: a dev
  server not shared yet, with **Share**, which shares it from the page (`POST /api/previews/<port>` runs `swarmbox-preview <port>`;
  the Studio proxies registered ports only). It moves to Shared, reached at `<port>.<domain>`; a name is given from a terminal
  (`swarmbox-preview <port> --name <name>`). The agents' own servers are left out: a port whose program is an agent of the box, one of
  the box's services (Sysop, voice, local models, the Web Studio) or a language or MCP server an agent started. They are read from the
  program and its parents in `/proc`, never from the port number; a dev server an agent starts (`npm run dev`) is listed, and a shared
  port is listed whatever owns it. The stub servers of SwarmBox's own test suite (a process whose environment holds
  `SWARMBOX_TEST_SUITE=1`, which `tests/run.sh` exports) are left out too, and never probed, so a probe never reaches a test's stub.

**Remove** on a shared preview stops sharing it (`DELETE /api/previews/<port>`): at once when it is down, after a second click
(**Stop sharing?**) while it still answers. **Remove N offline**, beside the Shared heading when some are down, stops sharing every
port nothing listens on (`POST /api/previews/prune`, which checks the ports again then). Both run `swarmbox-preview rm`, and Share
`swarmbox-preview <port>`: the command is the one writer of the registry (under its lock), the page never writes it. Removing never
stops the server itself.

The health dot is checked every 5 seconds while the page is visible: green when the port answers HTTP (`GET /`), amber when it
accepts but answers no HTTP within 1.5 s, red when nothing listens; its tooltip and a screen reader say it in words (up, listening, down).
The page takes the Studio's theme, shows a focus ring for the keyboard, and on a phone its buttons are touch-sized. The owner of a
port is read from `/proc` (`net/tcp`, `net/tcp6` and the processes' `fd` links), with no subprocess. The web port itself is never listed.

In the panel, **Open** shows the preview in the panel itself, one level down: `‹` (or `Esc`) goes back to the list, the bar shows its
address with a reload button and a **Desktop** / **Phone** width (390 px), and `↗` opens it in a browser tab, as a Ctrl/Cmd click on
Open does. The preview's frame is sandboxed and of its own origin, so it can never reach the Studio. Each address loads in a new frame, so the
system's Back does not step through blank pages after the panel closes; a page the preview opens inside its frame still adds its
own steps, as in a browser.

In the installed app (the Studio added to a phone's Home Screen, or installed from Chrome), a link to a preview opens in the same
frame without going through the list: the **link sheet**, full screen on a phone and the wide side panel on a desk, under one slim
bar with the preview's name and address, reload, `↗` (the system browser) and `×`. That covers a preview address clicked in a
terminal, opened by an agent (`swarmbox-open`, `$BROWSER`) or linked from a Markdown file in the viewer, and a loopback address of a
shared port (`http://localhost:5173/docs`, as a dev server prints it) opens as that port's preview. The system's Back, `Esc` and `×`
close it; a Ctrl/Cmd or middle click keeps the browser tab. In a browser tab nothing changes: links open a new tab, as before. Where
the link goes is `public/app/link-router.js`.

Who may frame what is decided by the web server, for every answer it gives (nothing in front of it, the voice front included,
changes it):

- A page of the Studio (every route, the API, the files, the mobile API, a 404): the Studio only (`frame-ancestors 'self'`,
  `X-Frame-Options: SAMEORIGIN`), set before any route runs.
- A preview: itself and the Studio. The proxy adds `Content-Security-Policy: frame-ancestors 'self' <the Studio's origins>` beside
  the app's own policy, which stays (a browser applies each one). The Studio's origins are, at home, `http://localhost:<web port>` and
  `http://127.0.0.1:<web port>`; through the tunnel, the Studio's hosts that `swarmbox remote setup` wrote into `previews-host.json`.
  With none told, no other origin.
- A page of the proxy itself: for an address it refuses (a port or a name not shared, an unknown domain), the Studio's rule; for a
  shared port with nothing answering, or answering too slowly, the preview's rule, so its sentence (start the server, then reload)
  shows in the panel instead of the browser's broken-frame page.

`GET /api/previews` says in `in_panel` whether the Studio, at the address it was reached at, is one of those origins. When it is not
(the Studio through a tunnel host not in `previews-host.json`), Open opens a browser tab instead of a blank panel. A preview whose own
policy refuses every frame still stays blank in the panel: `↗` opens it. The toolbar's Previews
button shows how many shared previews answer (polled every 30 s while the page is visible), also in its name for a screen reader.

## Signing in to a preview

The login in front of the box (Cloudflare Access, a cloud's own) is kept per address: signed in at the Studio is not signed in at
`3030.example.com`. A browser tab goes through it by itself; a frame cannot, because a login page refuses every frame and Safari
keeps its cookies from it. So when a preview opens in the panel or in the link sheet, the Studio also asks the preview's address, in
a hidden frame, whether the box answers there. When something else does, a card takes the place of the frame:

- **Sign in** takes the window to the preview's address, where the login can be done (at once when you are still signed in to it), and
  then back to the Studio, which opens the same preview again. It is asked again when that login expires.
- **Open in the browser** opens the preview outside, as `↗` does. It comes first when a sign-in ended and the preview still does not
  open in the frame.

At home (`*.localhost`) no login stands in front of the box, and nothing is asked. Two paths of a shared preview are the box's own, never
its app's, whether or not its server is up (`preview-proxy.mjs`; the page's side is `public/app/preview-signin.js`):

- `/__swarmbox/frame`: a page that only tells the Studio framing it that this address answers. The same `frame-ancestors` as the preview.
- `/__swarmbox/return?studio=<host>`: a redirect to `https://<host>/?preview=signed-in`, for a Studio that may frame this preview; 404
  for any other host.

A login in front of the box must therefore end at the address that was asked for (Cloudflare Access does). One that always ends at
`/` still signs in: go back to the Studio, and the preview shows by itself. The preview's frame sends the Studio's origin as its
`Referer`, never its path: a proxy in front may refuse a frame that does not say where it comes from.

## Through the tunnel: once per domain

On the host, `swarmbox remote setup` asks on its first run whether to add the previews (default yes; `--previews` or
`--no-previews` answers without asking; a box set up before can add them with `swarmbox remote setup --previews`). It adds, beside the Studio's name and in the same order (login before route), the wildcard of the zone: an Access application and
policy for `*.<domain>` (the same e-mails), the tunnel route `*.<domain>` -> `localhost:<web port>` (after every exact name, so it
never takes the Studio's), and the proxied DNS record `*.<domain>`. It is remembered: a later `remote setup` keeps it. New ports
never touch Cloudflare again. `swarmbox remote off` removes it with the Studio's name; `remote off --previews` removes only it. A Studio address that looks
like a preview (`3030.<domain>`, `port3030.<domain>`) is refused.

It also tells the box: it writes the domain, and the Studio's own host, into `previews-host.json` in the box's state folder in the workspace (the
Studio and `swarmbox-preview` read it beside their own list), so nothing is run inside the box; `remote off` removes it. The
Studio answers a preview name only for `localhost` and those domains (plus any added inside the box with
`swarmbox-preview domain add <domain>`, for a tunnel set up by hand).

Limits:

- **One box per domain** has previews: the wildcard routes to one web port. A second box on the same domain is refused (`another
  box has the previews of this domain`); give it another domain.
- The wildcard answers every name of the zone that has no record of its own (exact records still win): a name nobody set up
  shows the login of the box instead of "not found". A domain used only for the box avoids that.
- The free certificate covers one level: `3030.example.com`, not `3030.box.example.com`.

## One wildcard level: flat previews

A TLS wildcard covers one label: `*.example.com` covers `mybox.example.com` and `3030-mybox.example.com`, never
`3030.mybox.example.com`. A box whose Studio is `mybox.example.com` behind such a certificate (a VM behind a proxy that serves many
boxes under one domain, SwarmBox Cloud) turns on the flat form for that host; the nested form keeps answering beside it.

For a Studio host `S = <label>.<parent>` told to the box, the Studio also answers:

- `<N>-<label>.<parent>`: port `N`, 1 to 65535 with no leading zero (`3030-mybox.example.com`);
- `<name>-<label>.<parent>`: a name of `swarmbox-preview --name` (`hello-mybox.example.com`). The preview part is everything before the
  last `-<label>`, so a name may hold hyphens (`meu-site-mybox.example.com` is `meu-site`).

The parent is compared exactly and so is the label after the last `-`: `3030-mybox.example.com.evil.org`, `3030-myboxx.example.com`
and `3030-mybox.other.example.com` are not previews of `mybox.example.com`. A host of the flat shape whose preview part is not a shared
port or name is refused (404, or 403 for the web port), never answered by the Studio. `S` itself is a Studio host: never a
preview, and it may frame its previews in the Previews panel. The `Host` header decides (what the proxy in front sends);
`X-Forwarded-Host` is never read. With several flat hosts of one parent, the longest label that fits wins. A name that ends in
`-<label>` is refused by `swarmbox-preview`, so a nested name never hides behind a flat address.

With it on, `swarmbox-preview` and the Previews panel give the flat addresses first (`https://hello-mybox.example.com/`,
`https://3030-mybox.example.com/`), then the nested ones of the domains, then the local `http://3030.localhost:7681/`, which stays.

It is told to the box either way, nothing being run inside it:

- **The host setting `previews.flat`**: `swarmbox config set previews.flat mybox.example.com` (a comma list of the Studio's own
  hosts, lowercase), or `SWARMBOX_PREVIEWS_FLAT=mybox.example.com` in the environment of `swarmbox up`. It reaches the box as the
  variable `SWARMBOX_PREVIEWS_FLAT` when the box is created; changing it later asks for `swarmbox reset`, as any creation setting.
  Empty (the default) adds no variable and leaves the box's fingerprint as it was.
- **The file `previews-host.json`** in the box's state folder in the workspace (`<WORKSPACE>/.local/state/swarmbox/`): the list
  `"flat"`, read live (no reset), merged with the setting: `{"flat": ["mybox.example.com"]}`. `swarmbox remote setup` and
  `remote off` keep it as they find it.

Off by default: with neither, the Studio routes exactly as before.

An example behind one wildcard certificate, a proxy that serves `*.example.com` and sends each box's names (`mybox.example.com`,
`*-mybox.example.com`) with their `Host` unchanged to the box's web port, after its own login:

```sh
# on the box's host, before its first start
swarmbox config set previews.flat mybox.example.com
swarmbox up
# inside the box
python3 -m http.server 3030 --bind 127.0.0.1 &
swarmbox-preview 3030 --name hello     # https://hello-mybox.example.com/, https://3030-mybox.example.com/, ...
curl -H 'Host: 3030-mybox.example.com' http://127.0.0.1:7681/     # the server on 3030
curl -H 'Host: mybox.example.com' http://127.0.0.1:7681/          # the Studio
```

## What the Studio does

A request whose `Host` is `<N>.<parent>` (or `port<N>.<parent>`) never reaches a route of the Studio (`preview-proxy.mjs`,
checked first in `server.mjs`, for HTTP and websocket upgrades). It is proxied to `127.0.0.1:<N>` when `<N>` is registered and
`<parent>` is `localhost` or a listed domain; otherwise the page says what to run. The web port itself is never a preview, and
an IPv4 address (`127.0.0.1:7681`) is the Studio, not port 127. A `Host` whose first label is a registered name goes to its
port the same way; any other name, the Studio's own hosts and the box's name are the Studio's.

- The app sees `Host`, `Origin` and `Referer` as `127.0.0.1:<N>` (what Vite's `allowedHosts` and similar checks accept), the
  public name in `X-Forwarded-Host`, and `X-Forwarded-Proto` / `-For`. A redirect to `http://127.0.0.1:<N>/...` comes back relative.
- The login of the box stays with the box: the `CF_Authorization` cookie and `Cf-Access-Jwt-Assertion` are not forwarded.
- `/__swarmbox/frame` and `/__swarmbox/return` are answered by the Studio's server ([Signing in to a preview](#signing-in-to-a-preview)).
- A preview is a different origin from the Studio: its scripts cannot call the Studio's `/api/*` or open its terminals.
- Websockets (hot reload, HMR) are piped both ways after the same-origin check of the Studio.
- With the voice addon, its front sits on the web port and handles `/voice/*` itself, for every name: an app's own `/voice/...`
  paths do not reach it; it passes every other answer on untouched, frame headers included.

The registry is `$XDG_STATE_HOME/swarmbox/previews.json` (`{"domains": [...], "ports": {"3030": {"name": ..., "added": ...}}}`;
`previews-host.json` beside it: `{"domains": [...], "studio": ["web.example.com"], "flat": ["mybox.example.com"]}`),
written under a lock by `swarmbox-preview` and read by the Studio when it changes.

Tests: `python3 tests/fast/test_previews.py` (proxy, wiring, command), `python3 tests/fast/test_previews_gallery.py` (the gallery),
`python3 tests/fast/test_previews_page.py` (the page), `python3 tests/fast/test_cloudflare_setup.py` (the wildcard against a fake
Cloudflare API).
