# 6. Authentication and security

Whoever controls the app controls the box: a shell with `sudo` and agents in auto-approve mode
([design.md](../../../box/docs/design.md) §12). The security model therefore has to say **who** acts, not only that someone passed a
gate, and has to survive a lost phone.

## 6.1 Two layers

```mermaid
flowchart LR
  APP["App<br/>device key (P-256, non-exportable)"] -->|"1 · transport gate"| GATE{"Cloudflare Access<br/>service token<br/>— or —<br/>LAN / tailnet only"}
  GATE -->|"2 · box auth"| GW["Gateway /m/v1<br/>device registry · tokens · signatures"]
  GW --> BOX["sysop · tabs · herdr-core"]
```

| Layer | What it stops | How |
|---|---|---|
| 1 · Transport gate | anyone on the internet reaching the gateway at all | Behind Cloudflare: an Access policy on the path `/m/*` of the existing application, action **Service Auth**, with a service token for mobile; the browser paths keep the e-mail one-time code. On a private network (LAN, a tailnet): the gate is the network itself. |
| 2 · Box auth | a leaked service token; a lost phone; one device acting as another | Per-device key pair created on the phone (Secure Enclave on iOS, StrongBox/TEE Keystore on Android; P-256 because the Secure Enclave has no Ed25519), registered at pairing; short-lived access tokens obtained by signing a challenge; signatures on risky commands. |

> Amended by the [plan](../plan.md) (D-m, 2026-11-30): **layer 1 behind Cloudflare is the Studio's e-mail login, through
> Access's Managed OAuth**, not a service token. See §6.1a; where this document says "service token", read that.

Layer 2 is mandatory even on a LAN: the gateway has **no login today** ([web-terminal.md](../../../box/docs/web-terminal.md)), and the
`/m/v1` prefix must never inherit that.

## 6.1a The transport gate by Managed OAuth (D-m, proven 2026-11-30)

The owner wants the app behind the same login as the Studio. Cloudflare Access does that for clients that are not a
browser with **Managed OAuth**, per Access application. Proven on the owner's account with a temporary application for
`web.<domain>/m/*` carrying the Studio's reusable policy (e-mail, one-time PIN):

```
app ── https://web.<domain>/m/v1/... ──> Access (the /m/* application: an OAuth token) ──> tunnel ──> 7681 ──> routes-mobile
```

| Asked | Found |
|---|---|
| A client without a token | `401` with `WWW-Authenticate: Bearer ... resource_metadata=".../.well-known/cloudflare-access-protected-resource/m/v1/meta"`, not the login page |
| Discovery | the resource metadata names the team's authorization server; its RFC 8414 metadata: `authorization_code` and `refresh_token`, PKCE `S256`, token auth `none` (a public client), a registration endpoint |
| Registration | dynamic: a public client with its redirect URI (the application allows localhost, loopback and `dev.swarmbox.app:/oauth/callback`) |
| The login | the Studio's: the one-time PIN by e-mail, in a browser |
| Tokens | an opaque access token (`oauth:...`, 15 minutes) and a refresh token, rotated at each use; revocation works |
| The header | `cf-access-token: <token>` passes Access (so does `Authorization: Bearer`); with `cf-access-token`, an `Authorization: Bearer` of the box's own passes untouched, so the device's token keeps its header |
| Calls | `GET`, `POST` and the WebSocket upgrade of `/m/*` pass; without a token, `401` |
| The Studio | unchanged: `/` keeps the browser's e-mail login, and the app's token does **not** open `/api/*` (Access answers it with the login): the token is worth `/m/*` only |

So: no service token, nothing secret in the QR, nothing new in the tunnel (the Studio's route already reaches the web
port), and the gate re-checks the person against the policy at each refresh. The device key (layer 2) is unchanged: it
revokes one phone and signs commands. The gateway may also check `Cf-Access-Jwt-Assertion` (Access's assertion of the
person) as a third lock. Limits: on the web (the dev preview only) a WebSocket cannot carry `cf-access-token`, so the
preview reaches a box through the dev proxy, not through Access; a refresh token lasts the application's grant session,
after which the app asks for the e-mail code again.

## 6.2 Pairing

> Superseded for the code by §6.2a as amended (2026-12-02, m-v1 1.8): **a phone pairs without a code**, from the box's
> address alone; there is no QR and no `swarmbox mobile pair`. The device key, `devices` and `revoke` below stand.

```mermaid
sequenceDiagram
  autonumber
  actor U as You
  participant H as Host / Studio
  participant GW as Gateway
  participant App
  U->>H: swarmbox mobile pair  (or Settings → Devices → Pair in the Studio)
  H->>GW: create pairing (one-time code, 128-bit, 5 min, single use)
  GW-->>H: QR payload
  H-->>U: QR on screen: {box_id, name, urls[], code, box_key_fingerprint, cf_service_token?}
  U->>App: scan
  App->>App: create device key (non-exportable), ask for biometric
  App->>GW: POST /m/v1/pair {code, device_public_key, device_name, platform}
  GW->>GW: check code (once), store device (scopes: default), burn code
  GW-->>App: {device_id, box_public_key, scopes}
  App->>App: pin box_public_key (verifies box-signed push payloads and responses where signed)
  GW-->>H: event device.paired → shown in the Studio
```

- The QR travels on a screen next to you; it may carry the Cloudflare service token (layer 1) because that token alone
  opens nothing at layer 2. Rotating the service token re-issues it to devices on their next successful login (a field of
  the token response) — or the user rescans.
- The service token is created on the **host** by `swarmbox remote` (it already holds the Cloudflare API flow and keeps
  credentials out of the box); the box only receives the client id/secret to put in the QR, never the API token or the
  tunnel token.
- `swarmbox mobile devices` and `swarmbox mobile revoke <id>` (and the Studio settings page) list and revoke devices.

## 6.2a No code (D-n, 2026-11-30; everywhere since 2026-12-02, m-v1 1.8)

The box is reached in two ways only: through the tunnel, where the person has already passed the Studio's own login
(D-m), which opens the Studio and its terminals; or from the box's own host (`127.0.0.1`: the host publishes the web port
there only), where the Studio opens **without** a login. A pairing code would ask again for what the login proved, or
lock a back door while the front one stands open, and the owner wants no LAN or tailnet transport. So the box pairs a
device key without a code, always, and keeps who it was when the request came through Access:

- Access hands the box `Cf-Access-Jwt-Assertion`, a JWT signed (RS256) by the team's keys. The gateway checks it
  (`mobile-access.mjs`): the signature against `https://<team>/cdn-cgi/access/certs` (kept an hour, fetched again at most
  once a minute for an unknown key id), `iss` the team, `aud` one the host wrote, `exp`, `nbf`, `iat`, and an e-mail or a
  subject. A header alone is nothing: anything reaching the web port without Access (the host's loopback, a LAN) can send
  one, so a forged, ended or foreign assertion names nobody: the device is the box host's (`paired_by: local`).
- The host writes what the box trusts, `<state>/swarmbox/mobile-access.json` (`{"team_domain", "aud": [...]}`), with
  `swarmbox remote setup --mobile` (plan 3.5). Without it a phone still pairs, as the box host's.
- The device record says how it was paired (`paired_by: access` with the e-mail, or `local`), and `swarmbox mobile
  devices` shows whose it is. The device key is unchanged: it signs risky commands, will carry the push's end-to-end key, and is revoked by
  the box.
- `/m/v1` is there whenever `mobile.enabled` is on; new devices have a shared budget (30 a minute) so a looping client
  cannot fill the registry. If the box is ever published elsewhere (a `PORTS` on `0.0.0.0`, which `swarmbox` warns
  about), the Studio is open there too: that, not pairing, is the thing to close.
- Before 1.8 a pairing outside Access needed the one-time code of §6.2 (`code_needed`); a 1.8 box ignores a `code`.
- To check on the owner's box with 3.5: that Access adds the assertion on the Managed OAuth path (`cf-access-token`) as it
  does for the browser's cookie.

## 6.3 Tokens and signatures

```mermaid
sequenceDiagram
  participant App
  participant GW as Gateway
  App->>GW: POST /auth/challenge {device_id}
  GW-->>App: {nonce, expires_in: 60}
  App->>App: sign(nonce ‖ device_id ‖ box_id) with device key
  App->>GW: POST /auth/token {device_id, nonce, signature}
  GW-->>App: {access_token (opaque, 15 min), scopes, server_time}
```

- **Access token**: opaque, random, 15 minutes, held in memory; the gateway keeps them in memory too (a gateway restart
  just means one more challenge). No long-lived bearer secret exists on the phone: the device key *is* the credential, and
  it cannot leave the secure hardware.
- **Signed commands**: some commands add `X-SB-Signature: sig(method ‖ path ‖ sha256(body) ‖ idempotency_key ‖ ts)` with
  the device key. The gateway refuses a `ts` more than 60 s from its clock and a reused key.
- **Step-up**: the key is created with "user presence required" for the signing usage that matters, so a signature for a
  step-up action needs a fresh biometric/PIN. Two keys per device: a *session key* (no biometric, for the challenge) and a
  *step-up key* (biometric each time).

| Action | Token | Signature | Step-up (biometric) |
|---|---|---|---|
| Read anything | ✓ | | |
| Send a goal, answer a question, notes | ✓ | | |
| Allow an action of risk low/medium; cancel anything; stop | ✓ | ✓ | |
| Allow an action of risk **high** | ✓ | ✓ | ✓ |
| `POST /agents/{id}/send` with `input` into a `blocked` agent (a dialog) | ✓ | ✓ | ✓ |
| Take over a terminal (write to the PTY) | ✓ | ✓ | ✓ once per session (configurable) |
| Close an agent, remove a worktree, revoke another device | ✓ | ✓ | ✓ |
| Administer the box (`box.admin`: jobs, restart, stacks, packages, addons, local models), reads too | ✓ | ✓ | ✓ every call |

## 6.4 Scopes

Devices carry scopes so a "watch-only" phone (or a tablet on the desk) is possible:
`read`, `goal`, `approve`, `approve.high`, `terminal.read`, `terminal.write`, `agents.manage`, `files.read`, `devices.manage`,
`box.admin` (1.14).
Default at pairing: everything but `devices.manage`, which is granted from the Studio or the CLI. `box.admin` is in the
default (since 2026-12-06; before, the owner opened it on the box for one phone): the phone came through the same Cloudflare
Access login as the Studio, whose Settings do all of it, and it adds its own key and step-up at every call. A lost phone is
cut off by Access (its session ends or is revoked) and by `swarmbox mobile revoke <id>`; `swarmbox mobile admin <id> off|on`
takes the box's administration from one phone or gives it back. The box reads `box.admin` from the device record at every
call, not from the token, so taking it back holds at once.

## 6.5 Approvals become attributed

Today an approval is a file in the state folder that any process of the agent user can write (`docs/sysop.md`,
"Limits of version 1"). With the app:

- The gateway records `decided_by: {device_id, key_fingerprint, signature}` with the approval and in the sysop audit.
- The sysop service may check that an approval file carries a valid record from the gateway (a MAC with a key only the
  gateway and the sysop read). **Honest limit:** both run as the same user in the box, so a process of that user can still
  read the key; this proves *who approved through the app* and gives an audit trail, it does not create a boundary inside
  the box. A real boundary would need the decision to live outside the box (for instance on the host), which is out of scope.

## 6.6 Threat model (summary)

| Threat | Mitigation | Residual |
|---|---|---|
| Phone lost, unlocked | step-up for high risk and terminal write; app lock with biometric after N minutes | reads and low-risk actions until revoked |
| Phone lost, locked | keys need presence; store encrypted with a keystore key | none beyond the OS's guarantees |
| Service token leaked | layer 2 still requires a paired device key | the gateway's `/m/v1` pre-auth surface (pair, challenge) is reachable: rate limits, small parsers, codes single use |
| QR photographed | code single use, 5 min; device appears in the Studio list with a notice | a fast attacker inside 5 min: the user sees an unexpected device and revokes |
| Push payload read by Apple/Google/relay | payloads empty or encrypted to the device key | metadata: that a push happened and when |
| Malicious agent output on the phone | screen text is the redacted one; terminal renderer never answers OSC 52 reads (as in the Studio); links open only after a confirm | a convincing fake text in a screen |
| Replay of a signed command | idempotency key + timestamp window | none in practice |
| Rogue box (wrong URL) | the box public key is pinned at pairing; TLS through Cloudflare or a private network | first pairing trusts the QR |
| Bus exposure | never exposed; the gateway is the only bridge and validates every input | — |

## 6.7 What is stored where

| Secret | Phone | Box |
|---|---|---|
| Device private keys | secure hardware, non-exportable | — |
| Device public keys | — | `<state>/mobile/devices.json` (0600) |
| Access tokens | memory | memory |
| CF Access service token (client id/secret) | secure storage | only in the QR at pairing (not stored) |
| Push token of the device | — | `devices.json`, encrypted with a box key |
| Payload encryption key (box → device) | private part in secure hardware | device public key |
