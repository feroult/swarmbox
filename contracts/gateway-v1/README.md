# gateway-v1: who may come in from outside

**Draft.** The gateway of the box serves it ([box/docs/gateway.md](../../box/docs/gateway.md)). `hello.draft` says so on the wire.

The gateway is the only part of the box with a port. It carries the other APIs over the network as they are, says who is asking, and has a few calls
of its own: the devices that were paired, what each one may do, and how it is told that it is needed.

## The addresses

| From | Address | Who is taken to ask |
|---|---|---|
| a page of the box | `/box/v1/...`, `/bots/v1/...`, `/voice/v1/...`, `/gateway/v1/...` | the owner, when the page is of the same origin |
| a device | the same under `/device`: `/device/box/v1/...` | the device that signed |
| a program in the box | the socket of each block | the owner |

Under `/device` everything is signed, but for `GET /device/gateway/v1` and `POST /device/gateway/v1/devices`. What stands before the box (a tunnel and its
login) can let a device into `/device` and nowhere else.

## The calls

| Call | Takes | Gives | Who |
|---|---|---|---|
| `GET /v1` | | `hello` | anybody |
| `POST /v1/devices` | `pairing` | `paired` | a device not paired, unsigned |
| `GET /v1/devices` | | `device-list` | the owner |
| `PATCH /v1/devices/DEVICE` | `device-change` | `done` | the owner: name, permissions. The device itself: its name, its notices |
| `POST /v1/devices/DEVICE/actions` | `device-action` | `done` | the owner; the device, for itself |

Anything that is not 2xx carries `error`.

## The signature

A device has an ECDSA P-256 key and signs each request, the opening of a WebSocket included. There is no session, no token and nothing to renew.

```
SwarmBox-Signature: v1 device=dev_01JG... ts=1798545031120 sig=<64 bytes, P1363, base64url>
SwarmBox-Signature: v1 device=dev_01JG... ts=1798545031120 confirmed=1 sig=...
```

The text that is signed, with SHA-256, in UTF-8, one line each with no line after the last:

```
swarmbox-v1
<method>
<path and query as they are sent, from /device on; without the parameter `signature`>
<SHA-256 of the body, in hexadecimal; of nothing when there is none>
<ts: milliseconds since 1970>
<device id>
<box id>
<confirmed: 1 or 0>
```

- What cannot send a header (an image, a WebSocket of a browser) gives the same text in the query, as `signature`.
- `ts` is at most 60 s from the clock of the box, else `stale`: the answer's `Date` has the clock. A signature is taken once; a request asked again is
  signed again, with the same `request.id`, and is done once by the block it goes to.
- `confirmed=1` says that the person was asked on the device (a face, a finger, its code) for this request. What needs it and has not is refused with
  `confirmation_needed`: everything of `manage` that changes something, and allowing what a bot rates `high`.

## Rules

Those of [../README.md](../README.md), and:

- **The gateway writes the author.** `request.author.client` and `.device` of what comes through it are what the gateway knows, whatever was sent.
- **What only a service of the box may ask is refused**: a session with an `owner` or a `profile`.
- **A device without `see` has nothing.** A permission taken away counts from the next request; a device that is revoked loses what it has open.
- **A notice says that something is there, never what.** It passes through the servers of others; the app asks the box for the rest.
