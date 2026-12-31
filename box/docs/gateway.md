# The gateway

A design record: the only part of the box with a port. It says who is asking, what of the box they may reach, and passes the request on. What a client asks
and gets is the contract [gateway-v1](../../contracts/gateway-v1/README.md), still a draft, and behind it the contracts of the blocks.

```
a browser  ──> 127.0.0.1:<WEB_PORT> of the host, or Cloudflare ──> 7681 ──> gateway ──> /box, /bots, /voice   the API of each block (a socket)
the app    ──> Cloudflare ──> /device/... , signed               ──> 7681 ──>         ──> a preview            127.0.0.1:<port>
                                                                                      ──> everything else       the pages of the Web Studio (a folder)
```

It runs with the box (`swarmbox-gateway`, step 10 of `serve`) unless `WEB=0`, which leaves the box with no port at all. `swarmbox-gateway restart` starts it
again: pages and telephones come back by themselves, and no block or agent notices. Its log is `gateway.log`.

## What a request meets

1. **The name it was asked at.** `3030.example.com` is a preview, whatever the address says ([previews.md](previews.md)).
2. **`/device/...`** is a paired device. Everything there is signed.
3. **`/box/v1`, `/bots/v1`, `/voice/v1`, `/gateway/v1`** are the APIs of the box for its own pages. A page of another origin is refused.
4. **Anything else** is a page of the Web Studio: a finished file of `web/`, which the gateway gives with the rules of what a page may load
   ([web-terminal.md](web-terminal.md)).

An API is passed on as it is: the gateway keeps no answer, retries nothing and reads only what it needs to judge. It writes the author of a request
(`studio`, or `app` with the device), whatever was sent. A session that only a service of the box may open is refused to everybody at the port.

## Who is who

- **At the machine, and behind the login of the tunnel**, who opens a page is the owner. There is no other user.
- **A device** has a key of its own, made on it and never sent. It pairs itself, with no code: to get as far as asking, it was signed in at the login that
  stands before the box. From then on it signs each request, and there is no token to steal, renew or lose.

`swarmbox device`, or Settings › Devices, lists them:

```sh
swarmbox device                                  # who is paired, when it was last here and what it may do
swarmbox device deny "My phone" terminals manage # less
swarmbox device allow "My phone" files           # more
swarmbox device rename "My phone" Pocket
swarmbox device try Pocket                       # a notice, now
swarmbox device revoke Pocket                    # no more: what it has open is closed at once
```

| Permission | It opens |
|---|---|
| `see` | what can be read, but files. A device without it has nothing |
| `talk` | sessions, messages, answers to an agent, the bots, the voice |
| `approve` | what a bot asks before it acts |
| `files` | what is in the files of the box |
| `terminals` | to type in a terminal, and to write to a session that is a plain shell |
| `manage` | the rest: merging and removing worktrees (asking an agent to commit or to resolve is `talk`), previews, addons, settings, power |

A new device has them all. What changes something under `manage`, and what a bot rates as a high risk, is asked of the person on the device each time (a face,
a finger, its code): the box refuses it until the request says so. A call that is not known yet is `manage`, so a new API is closed until it is judged.

## The notices

A device that turned them on is told, through the service that carries notices to its telephones, when:

- **something needs you**: an agent or a bot waits for an answer, an agent is signed out, failed or got stuck;
- **long work ended** (two minutes or more);
- **a bot has something to say**.

Only when nobody has the box before them, after 15 seconds, and all of one moment in one notice. A notice never says what is asked or what was done, only
that something is there and in which session: it passes through the servers of others. What waited is told after the gateway starts again, and what is older
than an hour is not.

## What it keeps

In `<state>/gateway/`: `devices.json` (the public keys, the permissions, the address for notices), what was done under each request's name, what waits to be
told and the place in the journals of the core and of the bots. A `devices.json` that cannot be read is put aside, never written over.

| File (`container/gateway/`) | What it does |
|---|---|
| `door.mjs` | the port: which of the four a request is, and who asks |
| `keys.mjs`, `devices.mjs` | the signature, the paired devices |
| `connect.mjs` | the second door, for who comes through `swarmbox connect` ([connect.md](connect.md)) |
| `rights.mjs` | the permission each call needs, and which need the person |
| `blocks.mjs` | the sockets of the blocks, asked and joined |
| `api.mjs`, `contract/` | what the gateway itself answers; copies of its schemas |
| `previews.mjs`, `routes.mjs` | the previews |
| `notices.mjs` | what is told, when and to whom |

## Limits

- 20 devices. 30 wrong signatures, or 30 pairings, in a minute stop everybody at `/device` for the rest of it.
- The clock of a device may be 60 seconds off. A signature is taken once.
- A device at the port of your own machine (`localhost:7681`) is as good as one that came through the tunnel: who reaches that port is already you.
- That a notice arrived is not checked with the service that carries it. A telephone that uninstalled the app is forgotten when that service says so.
- A program inside the box needs none of this: it speaks to the sockets of the blocks. The gateway guards the box from outside, not from its agents.
