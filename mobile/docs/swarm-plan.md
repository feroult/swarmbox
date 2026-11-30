# Building the app with an agent swarm

Status: **plan**, 2026-11-29. The full Flutter app is built from the start, by parallel agents, not a WebView shell first.
With a swarm, writing code stops being the bottleneck. What matters is **fixed contracts**, so agents work side by side
without colliding, plus the owner's review. The estimates in [implementation/08](implementation/08-roadmap.md) are for one
engineer: the swarm shortens the writing, not the review.

## Step 0 · Settle the disagreements (the owner, one sitting)

The study's tracks were written in parallel and disagree on a few points ([README](README.md#where-the-parts-disagree-to-settle-before-building)).
Agents must not settle these on their own. Recommendations:

| Topic | Recommendation | Why |
|---|---|---|
| What the app talks to | **The `/m/v1` façade** ([04](architecture/04-contracts.md), D1) | An app in the stores breaks when the Studio's internal JSON changes. The façade also gives auth, resume and idempotency, which the Studio's endpoints lack. |
| Speech to text | **Hybrid** (D9): on-device by default, the box's Whisper on request | Screen 02 shows the words live while you speak, which the box's Whisper cannot do. Whisper stays for the box's vocabulary. Either way, the native app asks for the microphone once ([connectivity](connectivity/README.md#two-notes-from-the-same-review)). |
| Push with the app closed | **The relay of D6** (E2E-encrypted, stateless, opt-in), with APNs on iOS and **FCM on Android**; UnifiedPush/ntfy as the alternative for de-Googled Android | APNs only accepts the publisher's key, so iOS needs a relay whatever we do. ntfy on iOS means the ntfy app, not ours. Android without FCM loses its background connection to battery savers. Allow `firebase_messaging` **only**: no Analytics, no Crashlytics. This amends implementation/01's "never Firebase". |
| Pairing | **QR + per-device key** ([06](architecture/06-auth-and-security.md) §6.2), with **one** Cloudflare service token per box | A token per device needs the Cloudflare API token at every pairing ([connectivity](connectivity/README.md#for-the-app-layer-1)). Revoking one phone is done at layer 2. |
| Remote access without a domain | **The workers.dev route**, if [the spike](connectivity/workers-vpc-spike.md) passes; otherwise Tailscale for people with no domain | The app is route-agnostic, so this does not block the app's work, only `remote setup`. |

## Step 1 · The owner's decisions (cannot be delegated)

1. App name and bundle id prefix (a reverse domain you control).
2. Accounts: Apple Developer Program (US$ 99/year), Play Console, a Firebase project used for FCM only.
3. Who runs the push relay and under which terms (open question 1 of [11](architecture/11-decisions.md)). The recommendation is a Worker in
   the owner's Cloudflare account, its code open in the repository.
4. Repository layout. The recommendation is a monorepo folder `mobile/` ([implementation/08](implementation/08-roadmap.md)): a contract change
   and its fixtures land in one PR (risk R5).
5. Whether iOS push is in the first public release (R3).
6. The Cloudflare account for the [Workers VPC spike](connectivity/workers-vpc-spike.md).

## Step 2 · Freeze the contracts (sequential, before the fan-out)

One agent, reviewed by the owner. It turns the prose into files that tests read:

| Contract | From | Output |
|---|---|---|
| `/m/v1` REST and errors | [04](architecture/04-contracts.md) | a schema file per endpoint, with examples |
| Event envelope and types, `seq`, resume | [04](architecture/04-contracts.md), [05](architecture/05-realtime-and-offline.md) | JSON Schemas and recorded event fixtures |
| Pairing QR payload, challenge, token, signature | [06](architecture/06-auth-and-security.md) | schemas plus test vectors (keys, nonces, expected signatures) |
| Push registration and encrypted payload | [09](architecture/09-push-and-wake.md) §9.4, §9.6 | schema plus encryption test vectors |
| PTY for mobile (peek, take over) | [07](architecture/07-terminal.md) | frames recorded from real agent sessions |

These files, and `FakeBoxServer` ([implementation/06](implementation/06-quality.md)) built on them, belong to one owner. Every workstream
reads them, and none edits them except by a PR to that owner.

## Step 3 · Workstreams (parallel)

Box side (this repository, by its conventions):

| # | Scope | Box changes ([10](architecture/10-box-changes.md)) | Depends on |
|---|---|---|---|
| S1 | `mobile` addon, device auth, origin guard | B1, B3, B4 | pairing contract |
| S2 | façade, journal, event stream | B2, B5, B6 | REST and event contracts |
| S3 | push dispatcher, and the relay Worker | B7 | push contract, owner decision 3 |
| S4 | `remote setup`: token link, no flags, Service Auth on `/m/*`, then the workers.dev route | B14, [connectivity](connectivity/README.md) | the spike for the workers.dev part |
| S5 | sysop: attribution, explain, `box.events` triggers | B8, B9, B11 | S2 |
| S6 | PTY and voice for mobile | B12, B13 | PTY contract, S1 |
| S7 | Studio: devices and push settings | B15 | S1, S3 |

App side (`mobile/`):

| # | Scope | Depends on |
|---|---|---|
| A0 | contracts, `swarmbox_protocol`, `FakeBoxServer`, contract tests (step 2) | — |
| A1 | workspace, flavors, CI, `swarmbox_ui` tokens from the box themes | — |
| A2 | connection state machine, pairing by QR, secure storage, app lock, step-up | A0 |
| A3 | the Sysop console: goals, steps, approvals, questions, history | A0, A1 |
| A4 | agents, Lens, terminal (starts with the `xterm` spike of implementation/04) | A0, A1 |
| A5 | voice: on-device STT, Whisper upload, one-time permission | A0 |
| A6 | notifications: local, then push (iOS notification service extension, FCM, UnifiedPush) | A0, S3 |

Spikes run first and in parallel: Workers VPC (with the owner), the terminal renderer, and Access service-token
headers on `dio` and `dart:io` sockets.

## Waves

| Wave | Work | Maps to |
|---|---|---|
| 0 | step 0, step 1, the three spikes, step 2 (A0), A1 | implementation phase 0 |
| 1 · Companion | S1, S2, S3, S4 (token link and Service Auth), A2, A3, A6 (local) | box P0, app phase 1 |
| 2 · Control | S5, S7, A4 (viewer mode), A5 | box P1, app phase 1–2 |
| 3 · Terminal, push, release | S6, A4 (take over), A6 (push), S4 (workers.dev), store release | box P2–P3, app phase 2–3 |

## Rules for the agents

- One workstream per agent, with the files it owns named in its task. Contracts change only through their owner.
- Box-side work follows AGENTS.md: never touch a live box, `swarmbox-test-*` names, `127.0.0.1` on random ports,
  `mktemp -d` homes, child processes ended in `addCleanup`, a `changelog.d/` fragment for user-visible changes.
- Every box endpoint is tested against the same fixtures the app's contract tests use. A fixture change fails both sides
  in the same PR.
- Integrate often: each workstream merges behind its capability flag (`GET /m/v1/meta` `capabilities`), so a half-built
  part is invisible to the app.
- Security code (S1, the signatures in A2, the encryption in S3 and A6) gets a second agent's review that sees the code,
  not the author's summary, then the owner's.
