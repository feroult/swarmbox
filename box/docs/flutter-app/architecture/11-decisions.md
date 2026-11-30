# 11. Decisions and open questions

Each decision lists the options that were weighed, with pros and cons, and the choice. "Revisit if" says what would
change it.

## D1 · What the app talks to

| Option | Pros | Cons |
|---|---|---|
| **A. A dedicated, versioned façade `/m/v1`** ✅ | stable contract for a shipped app; typed errors; room for auth, journal, idempotency; the Studio keeps its freedom | a second surface to maintain; mapping code |
| B. The Studio's own `/api/*` and `/ws/events` | nothing to build | shapes change with the Studio; no auth, no resume, no idempotency; a store-released app breaks with a box update |
| C. The bus, exposed | already pub/sub | no auth beyond uid, no buffering, no replay by design; exposing it widens the attack surface of everything that subscribes |
| D. GraphQL / gRPC | schemas, codegen, streaming | a new runtime and build chain in a box that prefers small and stdlib; gRPC over Cloudflare Tunnel adds friction |

Revisit if: the Studio converges on `/m/v1` (then B and A become one).

## D2 · Where the façade runs

| Option | Pros | Cons |
|---|---|---|
| **A. Inside the Node gateway** ✅ | shares the `hc connect`, the PTY rooms and their viewport ownership (critical for peek/take over), the sysop file watchers; one supervised process | a bug in mobile code can take the Studio down (mitigated: the supervisor restarts it; mobile modules isolated with try/catch at the route boundary) |
| B. A separate service (Python, like the addons) | crash isolation; stdlib Python like `sysop` and `voice` | a second herdr-core client fighting for viewport ownership; duplicated watchers; a proxy hop for the PTY |
| C. A Rust/Go sidecar | performance | a new language and build for the image |

Revisit if: the gateway's restarts become a problem in practice.

## D3 · Transport

| Option | Pros | Cons |
|---|---|---|
| **A. REST commands + one event WebSocket + one PTY WebSocket per open terminal** ✅ | commands are retryable and idempotent with plain HTTP semantics (outbox-friendly); events are push; PTY keeps the existing binary protocol | three kinds of connection to manage |
| B. Everything on one multiplexed WebSocket | one connection | request/response over WS reinvents HTTP (timeouts, retries, status codes); a large PTY frame delays an approval event (head-of-line) |
| C. SSE for events + REST | simple; `Last-Event-ID` resume built in; plain HTTP | one-way (presence/ack need REST); Dart clients less mature; some proxies buffer; still needs WS for the PTY |
| D. Polling only | simplest; works everywhere | latency and battery; still needs a journal |

The envelope is transport-agnostic, so SSE (C) and polling (D) are **fallbacks** of the same stream (Degraded state).

## D4 · Real time and resume

| Option | Pros | Cons |
|---|---|---|
| **A. Journal with dense `seq` per epoch; snapshot to reset** ✅ | exact resume; dedupe; offline catch-up; feeds push decisions and "while you were away" | disk (bounded) and a normalizer to write |
| B. Snapshot on every reconnect (today's model) | nothing new | loses *what happened* (an approval that came and expired, a goal that ended); heavy on mobile |
| C. Make the bus durable | one mechanism | breaks the bus's deliberate simplicity; every subscriber pays for it |

## D5 · Authentication

| Option | Pros | Cons |
|---|---|---|
| **A. Two layers: Access service token (or private network) + device key with challenge tokens and step-up** ✅ | per-device identity and revocation; no long-lived bearer on the phone; attributable approvals; survives a leaked service token | more moving parts; pairing UX |
| B. Cloudflare Access only (in-app browser login, `CF_Authorization` cookie) | reuses what exists; e-mail one-time code | no device identity at the box; session expiry interrupts background actions from notifications; WebView login on mobile is clumsy |
| C. Device key only (bypass Access on `/m/*`) | simplest client | exposes the gateway's pre-auth code to the internet with nothing in front |
| D. A private network only (Tailscale/WireGuard) | strong network gate; no Cloudflare | another app to install and keep connected on the phone; still needs B's identity |
| E. mTLS client certificates | strong, standard | certificate lifecycle on phones; Cloudflare support depends on the plan (not verified) |

A is chosen with D as a supported alternative for layer 1.

## D6 · Push

| Option | Pros | Cons |
|---|---|---|
| **A. Pluggable dispatcher; default a publisher-run stateless relay; payloads E2E-encrypted or content-free; opt-in** ✅ | works for store builds on iOS and Android; the relay sees nothing; no telemetry unless enabled | someone must run the relay; metadata (timing) is visible to Apple/Google |
| B. Box calls FCM/APNs directly | no relay | needs the publisher's store credentials inside every box: impossible for a store build; fine for self-builds (kept as a transport) |
| C. ntfy / UnifiedPush | self-hostable; no Google | no iOS equivalent; another server |
| D. No push; background fetch | nothing to run | iOS background fetch is rare and unpredictable: approvals would expire unseen |

## D7 · Offline

| Option | Pros | Cons |
|---|---|---|
| **A. Read cache + outbox with per-command rules** ✅ | useful on a train; honest about time-bound actions | rules to explain in the UX (queued, stale, expired) |
| B. Online only | simplest | a phone is offline often; voice notes lost |
| C. Full replication with conflict resolution (CRDT) | edit anywhere | the box is a live system, not a document: most actions are meaningless out of time |

## D8 · Terminal

| Option | Pros | Cons |
|---|---|---|
| **A. Reuse the PTY bridge; peek by default, take over on demand; screen text first** ✅ | no desktop resize surprises; one ownership model across Studio, cockpit and app; cheap default | two views (text and live) to build |
| B. Always live, phone owns the viewport | simplest client | resizes the agent on your desktop to phone width; TUIs reflow badly |
| C. Screen text only | very cheap, always redacted | no real TUI interaction (dialogs, menus) |
| D. A WebView with the Studio's xterm.js | reuses the web code | not native; auth and lifecycle glue; double rendering stack |

## D9 · Voice

| Option | Pros | Cons |
|---|---|---|
| **A. Hybrid: on-device STT by default, box Whisper on request; on-device TTS** ✅ | low latency; offline capture; privacy choice | two paths to test |
| B. Box Whisper only (today's web path) | one model, box vocabulary | needs connectivity; slower; mobile upload |
| C. Device only | simplest | loses the box vocabulary; OS recognizers may send audio to the vendor |

## D10 · The role of the Sysop in the app

| Option | Pros | Cons |
|---|---|---|
| **A. Sysop-first, not Sysop-only** ✅ | the concept holds (you talk to the Sysop, it orchestrates); direct controls (approve, stop, take over, interrupt) keep working when the brain is down, slow or out of quota | two ways to act on an agent (through the Sysop, or directly) — the UX must make the direct ones look like controls, not chat |
| B. Sysop-only (every action is a goal) | conceptually pure; everything audited by the Sysop | a stuck or unauthenticated brain locks you out of your own box; every tap costs a model turn |
| C. Agents-first (the Sysop is one tab among others) | familiar | not the concept asked for |

## D11 · Local store

| Option | Pros | Cons |
|---|---|---|
| **A. SQLite per box, encrypted at rest** ✅ | relational queries (steps by agent, pending by goal); transactions for `seq`; mature on both platforms | schema migrations |
| B. Key-value / object store | fast to start | joins by hand; weaker transactions |
| C. Memory only | nothing on disk | no offline, no fast start |

## D12 · Multi-box

| Option | Pros | Cons |
|---|---|---|
| **A. Isolated BoxScopes; one live in front, push for the rest** ✅ | no cross-box leaks; simple revocation | switching costs a reconnect |
| B. One merged view of all boxes | one inbox | ids collide; mixed trust levels on one screen |

The UX track may still show a merged *attention* inbox (counts and links), which A supports.

## Open questions

1. **Who runs the push relay** for store builds, and under which terms? (Needed before P0 ships with push.) *Recommended
   (2026-11-29): a Worker in the owner's Cloudflare account, its code open. See the [swarm plan](../swarm-plan.md).*
2. **Cloudflare service tokens per device or one per box?** Per device gives revocation at the edge too but needs the
   Cloudflare API at every pairing (on the host). *Recommended (2026-11-29): one per box; revocation by the device key.
   See [connectivity](../connectivity/README.md#for-the-app-layer-1).*
3. **Approval by voice** for low and medium risk: allowed per box, or never?
4. **"Stay live" mode on Android** (foreground service): worth it for long runs, or is push enough?
5. **Journal retention**: is 7 days the right horizon for "while you were away"?
6. **The Studio on `/m/v1`**: should the web mobile version move to the same façade (one contract, two clients)?
7. **Approvals outside the box**: is a host-side approval authority (a real boundary, see [06](06-auth-and-security.md) §6.5)
   worth building for `confirm-all` users?
8. **Inbound webhooks** expose a new public path: keep them in P3 or leave them to addons that poll instead?
9. **Brain streaming** (`goal.delta`) over Cloudflare on mobile: worth the battery, or only final texts?
