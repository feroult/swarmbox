# `swarmbox connect`: your box, from any device

```sh
swarmbox connect            # shows a code to confirm in your browser, asks if the account is yours, and puts this box in it
swarmbox connect --status   # how it is
swarmbox connect --off      # takes it out: the address is deleted and whoever is in is put out
```

Then open **swarmbox.app** on a phone or another computer, sign in with the same Google or GitHub account, and the box is there. There is no domain to buy,
no port to open and nothing to configure. It is off until you run the command. The box is then reachable from the internet, by that account only.

It works on Linux and on Windows with WSL. On macOS the command says that it was not tried yet. To use a domain and a Cloudflare account of your own
instead, see [cloudflare.md](cloudflare.md): the two do not get in each other's way.

## What goes where

```
a browser ─> <id>.swarmbox.app            ─> the service ─> a tunnel ─> connector ─> the box's second door ─> gateway
             <port|name>-<id>.swarmbox.app   checks                      (host)      checks again             (box)
```

- **The service** knows your account, your boxes and who is signed in. What you see passes through it and through Cloudflare, which carries the tunnel,
  encrypted on each part of the way but not from end to end. It keeps none of it. It is also what says who you are, so you trust it with your box: whoever
  controlled it could open one.
- **The connector** is a container on the host, `<box>-connect`. It starts with the box, and again by itself.
- **The box's door** is a socket at `/run/swarmbox-connect/door.sock`, not a port ([gateway.md](gateway.md)).

Previews have an address each, under the same name (`3030-<id>.swarmbox.app`), only for you ([previews.md](previews.md)).

## Who gets in

The port of the box, `127.0.0.1:7681`, has no login: who reaches it is at the machine. What comes through the connector does not go there. It goes to the
second door, which lets a request pass only with a session that

- was signed by the service, with a key the box knows only the public half of;
- is for this very host: the session of a preview does not open the Studio, nor the other way round;
- is not over, and still stands: the box asks the service every 30 seconds about who is in, and closes what a removed session has open.

A session starts with a ticket: one use, one minute, one host, sent by the browser in a form of the service's own page. The door takes the session off the
request before it goes on, so a server behind a preview never sees it. When the service does not answer, who was in stays for five minutes, and nobody new
gets in.

**The box signs nothing.** It holds a credential that trades tickets and asks about its own sessions; it opens no box. The tunnel's token stays on the host.

**The connector reaches nothing but that door.** Whoever runs a tunnel says where its connector sends requests, so this one shuts its own network before it
starts: out of it go only name lookups and the servers where Cloudflare's tunnels end, nothing of your machine, your local network or the rest of the internet, and it holds no
right to change that. If
the firewall cannot be set, it does not start.

## Files

| Where | What |
|---|---|
| `~/.config/swarmbox/.connect` (host, mode 600) | the service, the box's name there, its credential, the tunnel's token |
| `<state>/connect/box.json` (box, mode 600) | the same without the token, and the service's public keys. Without this file there is no door |
| `~/.local/state/swarmbox/connect/<box>/` (host, mode 700) | the folder of the door's socket, `/run/swarmbox-connect` in the box. It is all that the connector is given, and the box cannot put another in its place |

`SWARMBOX_CONNECT_SERVICE` names another service, for who runs one: a box stays with the one it was connected to.

## When it does not work

- `swarmbox connect --status` says whether the box answers from the internet.
- `podman logs swarmbox-connect` is the connector's own log; `gateway.log` in the box has the lines that start with `connect:`.
- **Offline** at swarmbox.app: the computer is off, asleep or without internet, or the box is stopped. `swarmbox up` starts both.
- A network that blocks port 7844 out blocks the tunnel.
- *Run `swarmbox update`, then `swarmbox reset`*: the box was made by a version without connect, and has no place for its door.

## The calls

Version 1, under `<service>/connect/v1/`. An answer is JSON, or lines of `key=value` for `Accept: text/plain`. The secret goes as `Authorization: Bearer`.

| Call | By | For |
|---|---|---|
| `POST codes` `{name}` | the host | `code`, `secret`, `url` |
| `POST codes/poll` | the host, with the secret | `state=waiting`, then `box`, `host`, `credential`, `tunnel_token`, `keys`, `account` |
| `GET box`, `DELETE box` | the host, with the credential | `state`: `starting`, `online`, `offline`; out of the account |
| `POST sessions/trade` `{ticket, host}` | the box | `{session}` |
| `POST sessions/check` `{sessions}` | the box | `{standing, keys}` |

A session is a JWT signed with Ed25519: `iss` `swarmbox-connect`, `aud` the host, `box`, `sub`, `jti`, `role`, `client`, `exp`. It comes in the cookie
`__Host-swarmbox`, or in `x-swarmbox-session` from an app. The door lets the role `owner` in; `check` gets an empty answer at `/__swarmbox/ready` and nothing else.
