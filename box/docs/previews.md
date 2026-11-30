# Previews: a server of the box at its own address, through the web port

A dev server, Flutter web, a demo or a docs site inside the box is shared by its port, and reached through the **web port** (7681),
so it works at home and through the Cloudflare tunnel alike, with no `--ports` and no change to the tunnel per port:

```
http://port3030.localhost:7681/      at home (browsers resolve *.localhost to the loopback)
https://port3030.example.com/        through the tunnel, behind the same e-mail login as the Studio
```

```
browser ── port3030.example.com ──> Cloudflare Access ──> tunnel ──> 7681 (Web Studio) ──> 127.0.0.1:3030 in the box
browser ── web.example.com      ──> Cloudflare Access ──> tunnel ──> 7681 (Web Studio)
```

## Use

Inside the box, start the server on `127.0.0.1` (0.0.0.0 works too) and share its port:

```sh
flutter run -d web-server --web-hostname 127.0.0.1 --web-port 3030
swarmbox-preview 3030 --name flutter    # prints the addresses; --open also opens it for you
swarmbox-preview url 3030               # only the address to give (the public one when there is one)
swarmbox-preview ls                     # the shared ports, up or down
swarmbox-preview rm 3030                # stop sharing (or --all)
```

A built static site has no server of its own: `python3 -m http.server 3030 --bind 127.0.0.1 -d build/web`, then share 3030.

The agents are told this in every session (`container/config/agent-notes.md`, given with the repository context): a file is
shown by its absolute path (the Studio opens it in its viewer, `swarmbox-open FILE` opens it for the user), a server by
`swarmbox-preview`, never by a `localhost` URL, `/api/files/...` or `--ports`.

## Through the tunnel: once per domain

On the host, `swarmbox remote setup` asks on its first run whether to add the previews (default yes; `--previews` or
`--no-previews` answers without asking; a box set up before can add them with `swarmbox remote setup --previews`). It adds, beside the Studio's name and in the same order (login before route), the wildcard of the zone: an Access application and
policy for `*.<domain>` (the same e-mails), the tunnel route `*.<domain>` -> `localhost:<web port>` (after every exact name, so it
never takes the Studio's), and the proxied DNS record `*.<domain>`. It is remembered: a later `remote setup` keeps it. New ports
never touch Cloudflare again. `swarmbox remote off` removes it with the Studio's name; `remote off --previews` removes only it.

It also tells the box: it writes the domain into `previews-host.json` in the box's state folder in the workspace (the
Studio and `swarmbox-preview` read it beside their own list), so nothing is run inside the box; `remote off` removes it. The
Studio answers a preview name only for `localhost` and those domains (plus any added inside the box with
`swarmbox-preview domain add <domain>`, for a tunnel set up by hand).

Limits:

- **One box per domain** has previews: the wildcard routes to one web port. A second box on the same domain is refused (`another
  box has the previews of this domain`); give it another domain.
- The wildcard answers every name of the zone that has no record of its own (exact records still win): a name nobody set up
  shows the login of the box instead of "not found". A domain used only for the box avoids that.
- The free certificate covers one level: `port3030.example.com`, not `port3030.box.example.com`.

## What the Studio does

A request whose `Host` is `port<N>.<parent>` never reaches a route of the Studio (`preview-proxy.mjs`, checked first in
`server.mjs`, for HTTP and websocket upgrades). It is proxied to `127.0.0.1:<N>` when `<N>` is registered and `<parent>` is
`localhost` or a listed domain; otherwise the page says what to run. The web port itself is never a preview.

- The app sees `Host`, `Origin` and `Referer` as `127.0.0.1:<N>` (what Vite's `allowedHosts` and similar checks accept), the
  public name in `X-Forwarded-Host`, and `X-Forwarded-Proto` / `-For`. A redirect to `http://127.0.0.1:<N>/...` comes back relative.
- The login of the box stays with the box: the `CF_Authorization` cookie and `Cf-Access-Jwt-Assertion` are not forwarded.
- A preview is a different origin from the Studio: its scripts cannot call the Studio's `/api/*` or open its terminals.
- Websockets (hot reload, HMR) are piped both ways after the same-origin check of the Studio.
- With the voice addon, its front sits on the web port and handles `/voice/*` itself, for every name: an app's own `/voice/...`
  paths do not reach it; its frame headers apply to previews too (a preview cannot be framed by another site).

The registry is `$XDG_STATE_HOME/swarmbox/previews.json` (`{"domains": [...], "ports": {"3030": {"name": ..., "added": ...}}}`),
written under a lock by `swarmbox-preview` and read by the Studio when it changes.

Tests: `python3 tests/fast/test_previews.py` (proxy, wiring, command), `python3 tests/fast/test_cloudflare_setup.py` (the wildcard
against a fake Cloudflare API).
