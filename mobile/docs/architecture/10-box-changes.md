# 10. What changes on the box

The native app needs the box to gain an identity layer, a durable event history, a stable contract and a way out to
the phone. Everything below is additive: the Web Studio, the cockpit, the CLI and the web mobile version keep working
unchanged, and a box without the `mobile` addon serves nothing new.

## 10.1 Overview

```mermaid
flowchart TB
  subgraph New["new"]
    MA["mobile addon<br/>addon.conf · install.sh · prepare.sh<br/>swarmbox-mobile CLI (pair, devices, revoke, push test)"]
    MR["gateway: routes-mobile.mjs<br/>/m/v1 façade, DTO mapping"]
    MAUTH["gateway: mobile-auth.mjs<br/>devices, challenge, tokens, signatures, scopes, rate limits"]
    MJ["gateway: journal.mjs<br/>normalizer, segments, retention, idempotency store"]
    MPD["gateway: push-dispatcher.mjs<br/>policy, presence, encryption, transports"]
    BEV(["bus topic box.events"])
  end
  subgraph Changed["changed"]
    SH["session-hub.mjs<br/>feeds the journal; presence"]
    PTY["pty-bridge.mjs<br/>auth hook; passive default for mobile; optional frame cap"]
    SYS["sysop service<br/>client_id/device_id on goals; decided_by on approvals;<br/>trigger engine reads box.events"]
    VF["voice front<br/>(no change needed: passes /m/v1/* through)"]
    CF["cloudflare-setup.py (host)<br/>Service Auth policy on /m/*; service token for mobile"]
    HOST["swarmbox host script<br/>`swarmbox mobile ...` forwarded"]
  end
  MA --> MR & MAUTH & MJ & MPD
  SH --> MJ
  MJ --> MPD
  BEV --> SYS
  BEV --> MJ
```

## 10.2 By component

| # | Component | Change | Why | Risk |
|---|---|---|---|---|
| B1 | **`mobile` addon** (`container/addons/mobile/`) | Manifest, `prepare.sh` that renders `<run>/mobile.conf` (enables the gateway modules), a stdlib Python CLI `swarmbox-mobile`: `pair` (prints the QR in the terminal and a link for the Studio), `devices`, `revoke`, `push test`, `journal stat`. Settings `mobile.*` (push transport, relay URL, retention, default scopes) passed as `SWARMBOX_MOBILE_*` like the sysop's. | Same addon model as `sysop` and `voice` ([addons-design.md](../../../box/docs/addons-design.md)); off unless installed | low |
| B2 | **Mobile façade** (`container/web/herdr/routes-mobile.mjs`) | The `/m/v1` routes of [04](04-contracts.md), mapping onto existing internals (`buildSnapshot`, `routes-tabs`, `routes-worktrees`, sysop store, `swarmbox-tabs`). DTOs defined in one file with a schema test. | A stable contract decoupled from the Studio's JSON | medium: a second surface to keep in sync — covered by contract tests on shared fixtures |
| B3 | **Auth** (`mobile-auth.mjs`) | Device registry (`<state>/mobile/devices.json`, 0600), pairing codes, challenge/token, signature verification (P-256, WebCrypto in Node), scopes, step-up flags, rate limits on pre-auth routes. Every `/m/v1` route and the mobile WebSockets go through it; **the Studio's routes are untouched** and stay loopback/Access-only. | The gateway has no login today | high (security code): small, reviewed, with negative tests |
| B4 | **Origin guard** (`http-utils.mjs`) | Unchanged for `/api/*`. `/m/v1/*` has no cookies and requires a bearer token, so CSRF does not apply; an `Origin` header on `/m/v1` is refused (native clients send none), which keeps browsers out of it. | Keep the browser and native surfaces apart | low |
| B5 | **Journal** (`journal.mjs`) | Normalizer (snapshot diff → typed events; sysop events mapped 1:1), segments in `<state>/mobile/journal/`, `seq` per epoch, retention (7 d / 32 MiB), snapshot under the writer lock, idempotency store (24 h). The log trimmer of `serve` does not touch it (it has its own retention). | Resume after sleep; push decisions; "what happened while I was away" | medium: disk use bounded; write failures must not break the Studio (degrade to `reset`) |
| B6 | **Event stream** | `WS /m/v1/events/ws` and `GET /m/v1/events/sse`, heartbeats 25 s, `presence` and `ack` frames | Real time for the app | low |
| B7 | **Push dispatcher** (`push-dispatcher.mjs`) | Policy of [09](09-push-and-wake.md) §9.3, presence, collapse/clear, payload encryption to the device key, transports `relay` / `ntfy` / `fcm` / `apns` behind one interface, retries, `unregistered` handling. Outbound HTTPS only; no call unless a device enabled push. | Reach the phone when the app is closed | medium: a new outbound call — opt-in, documented, no content in clear |
| B8 | **Sysop: attribution** | Goal envelope on the bus gains optional `client_id`, `device_id`, `source` values `app`, `app.voice`, `app.explain`; the gateway's approve/veto/answer write `decided_by`; the audit records them. | Idempotency and an audit of who did what | low |
| B9 | **Sysop: box events** | The trigger engine subscribes to `box.events` (group `sysop.triggers`) besides its tab watching; new trigger conditions `event: <type>` with an optional JSON match; same limits (cooldown, expiry, no automation creating automations without approval). | The box wakes the Sysop on more than tab state | medium: more ways to start goals — bounded by the existing automation policy |
| B10 | **Event producers** | The gateway publishes `agent.status` on `box.events` (it already publishes `tab.events`); worktree hub publishes `worktree.*`; an optional addon (e.g. a `gh` poller) publishes `ci.*`; `/m/v1/hooks/{id}` publishes `hook.*` (secret per hook, size cap, rate limit). | Sources for 9.2 | low each |
| B11 | **Sysop: the reading of each tab** (replaces "explain", 2026-11-30) | Two or three sentences per tab and whether it needs you, made by the sysop's small model at turn ends and blocks, kept in `readings.json`, sent as `agent.reading`; the redacted screen for the Lens. Design: [box/docs/sysop-first-design.md](../../../box/docs/sysop-first-design.md) | The sysop-first app: read the box at a glance, the raw terminal only to debug | medium: cost and prompt quality, measured before it is on by default |
| B12 | **PTY bridge** | Accept the mobile auth on `/m/v1/agents/{id}/pty`; default to passive attach for mobile; take over requires the `terminal.write` scope and a signed claim; optional frame-rate cap per socket. | Never resize the desktop from a phone by accident | medium: the resize/ownership logic is delicate (tested heavily today) — reuse, do not fork |
| B13 | **Voice** | `/m/v1/voice/audio` in the gateway forwards to the voice service's address (the front keeps owning `/voice/*` for the Studio). | Authenticated voice from the app | low |
| B14 | **Cloudflare (host)** | `swarmbox remote setup --mobile`: add a Service Auth policy for `/m/*` to the existing Access application, create a service token, and hand it to `swarmbox mobile pair` on the host (the box never sees the API token or the tunnel token). `remote status` shows it; `remote off` removes it. | Layer 1 of [06](06-auth-and-security.md) | medium: tested against the fake API like today, plus the owner's real end-to-end checklist |
| B15 | **Studio** | Settings → Devices (list, pair with QR, revoke), Settings → Push; shows `decided_by` on approvals. | The user manages devices where they already manage the box | low |
| B16 | **Docs, tests, changelog** | `docs/mobile.md` (user guide), `docs/design.md` sections 6/7/12 updated, fragments in `changelog.d/`; tests below. | Project conventions | — |

> Amended by the [plan](../plan.md) (D-m, 2026-11-30): **B14 adds an Access application for `/m/*` with the Studio's policy
> and Managed OAuth**, not a Service Auth policy and a service token ([06 §6.1a](06-auth-and-security.md)).

> Amended by the [plan](../plan.md) (D-k, 2026-11-30): **B1 is native, not an addon.** The modules live in the gateway
> (D2) and a `swarmbox-mobile` command in the box carries `pair`, `devices` and `revoke`; the side is inert until a phone is
> paired, and `mobile.enabled=0` turns it off. Where this document says "the `mobile` addon", read that.

## 10.3 Tests the box changes need (by the repository's conventions)

- `tests/fast/test_mobile_auth.py`: pairing code single use and expiry; challenge reuse refused; bad signature; clock
  window; revoked device; scope denied; step-up required; rate limit on pre-auth routes.
- `tests/fast/test_mobile_contract.py`: DTOs built from the same herdr and sysop fixtures the Studio tests use; unknown
  fields; every error code mapped.
- `tests/fast/test_mobile_journal.py`: dense `seq`; resume; `reset` on old cursor and on new epoch; snapshot/stream with no
  lost event under concurrent writes; retention; idempotency replay.
- `tests/fast/test_mobile_push.py`: policy table (presence, quiet hours, collapse, clear), encryption round trip, transport
  errors and `unregistered`, nothing sent when push is off.
- Sysop tests for `box.events` triggers and `decided_by` in the audit.
- All of them: `127.0.0.1` on a random port, `mktemp -d` for `HOME`/`XDG_*`, children ended in `addCleanup`, no live box
  touched (AGENTS.md).

## 10.4 Phases

```mermaid
gantt
  dateFormat  X
  axisFormat %s
  section P0 · Companion (read + approve)
  B1 addon, B3 auth, B4 guard        :p0a, 0, 3
  B2 façade (read), B5 journal, B6 stream :p0b, 0, 3
  B7 push (approval, question only)  :p0c, 2, 2
  B14 Cloudflare service auth        :p0d, 2, 2
  section P1 · Control via the Sysop
  B2 façade (commands), B8 attribution :p1a, 4, 2
  B11 explain, B15 Studio devices    :p1b, 4, 2
  section P2 · Terminal and voice
  B12 PTY for mobile                 :p2a, 6, 2
  B13 voice                          :p2b, 6, 1
  section P3 · The box wakes the Sysop
  B9 triggers on box.events, B10 producers :p3a, 8, 3
  B7 push (notify, digest, health)   :p3b, 8, 2
```

(Units are relative, not weeks.)

| Phase | The app can | Box changes |
|---|---|---|
| **P0 Companion** | pair; see agents and the Sysop's conversation live; resume after sleep; get pushed and act on approvals and questions | B1, B2 (read), B3, B4, B5, B6, B7 (approval, question), B14 |
| **P1 Control** | send goals (text), stop, new conversation, explain an agent, manage automations and notes; signed and attributed actions | B2 (commands), B8, B11, B15 |
| **P2 Terminal & voice** | live terminal with peek / take over; voice in and out | B12, B13 |
| **P3 Wake** | automations on CI, worktrees, webhooks; richer pushes (digest, health) | B9, B10, B7 (rest) |

P0 is useful on its own (the phone as a remote for approvals and a window on the agents) and carries most of the risk
(auth, journal, push), so it is where the design gets proven.
