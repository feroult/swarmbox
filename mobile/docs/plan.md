# The build plan, wave by wave

Status: **the plan of record** (2026-11-30). It says *what comes next and when it is done*. The study says *why*, and this file
points to it instead of repeating it:

| For | Read |
|---|---|
| The screens, pixel by pixel | [design/index.html](design/index.html) (01 Connect … 10 Settings) and [ux/README.md](ux/README.md) |
| The contracts, auth, real time, push | [architecture/](architecture/README.md), above all [04](architecture/04-contracts.md), [05](architecture/05-realtime-and-offline.md), [06](architecture/06-auth-and-security.md) |
| What changes in the box | [architecture/10-box-changes.md](architecture/10-box-changes.md) (B1 … B16) |
| Packages, structure, tests | [implementation/01](implementation/01-stack.md), [02](implementation/02-project-structure.md), [05](implementation/05-design-system.md), [06](implementation/06-quality.md) |
| Phases, estimates, risks (R1 … R12) | [implementation/08-roadmap.md](implementation/08-roadmap.md), [swarm-plan.md](swarm-plan.md) |
| What is built, and its decisions | [implementation/09-skeleton.md](implementation/09-skeleton.md) |

Where this plan and an older document disagree on order or scope, this plan wins; on a design or architecture question, the
study wins until a decision below changes it.

## How the work is done

- **One step, one commit, one review.** A step is small enough to review in one sitting: the files it touches, its tests, and
  for a screen a screenshot next to the design's (Mocha and Latte, `phone.html` at 390 × 844). The owner reviews each step.
- **Two tracks.** *App* (`mobile/`) and *Box* (`box/`) steps are independent until the app needs the real box (wave 3). One
  agent works one step at a time; an app step and a box step can run side by side when the owner wants speed, because they
  meet only at the contracts.
- **The contracts are the meeting point.** `contracts/` at the repository root (wave 1) is what both sides test against. A
  change to it is its own step, reviewed before the code that uses it.
- **Done means:** `sh mobile/scripts/check.sh` green for an app step; `cd box && sh tests/run.sh commit` green and a
  `changelog.d/` fragment for a box step (box/AGENTS.md); the step's own acceptance below met; docs updated where the step
  changes what they say.
- **Security code** (wave 3 auth, the signatures, push encryption) gets a second review that reads the code, not its summary,
  then the owner's.

## Where we are

**Wave 0 · Skeleton: done** (commits `1ffdcd2`, `3d61845`, `4177758`). The workspace, `swarmbox_ui` (Catppuccin tokens,
themes, Inter, JetBrains Mono), `swarmbox_protocol` (`BoxMeta`), the app with Riverpod, go_router and gen-l10n, strict
analysis, `scripts/check.sh` and its CI job, the phone-frame preview. Details: [09-skeleton.md](implementation/09-skeleton.md).

The box has nothing for the app yet: no `/m/v1` and no auth in the gateway. What exists to build on: the
Studio's `/api/*`, `/ws/events`, `/ws/pty/`, and `hub.buildSnapshot()` in `box/container/web/herdr/session-hub.mjs`.

## Decisions

The study's recommendations are the defaults. A wave does not start while a decision it needs is open.

| # | Decision | Default (recommended) | Needed by | Status |
|---|---|---|---|---|
| D-a | Repository layout | `mobile/` in this repository | — | **done** |
| D-b | Bundle id | `dev.swarmbox.app` | — | **done**; confirm the owner controls `swarmbox.dev` before a store upload (wave 7) |
| D-c | State, navigation, strings, fonts | Riverpod 3, go_router, gen-l10n (English first), Inter + JetBrains Mono | — | **done** |
| D-m | The transport gate behind Cloudflare | **the Studio's own e-mail login, through Access's Managed OAuth**, instead of a service token: an Access application for the path `/m/*` of the Studio's name (`web.<domain>/m/*`), with the Studio's policy (the same people, the same one-time PIN) and Managed OAuth on. The app signs in in the system browser (authorization code, PKCE S256, a public client registered by dynamic client registration, redirect `dev.swarmbox.app:/oauth/callback`) and sends the access token in `cf-access-token` on every call and the socket; `Authorization: Bearer` stays the device's token for the box. Access tokens last 15 min, refresh tokens rotate; "sign-in needed" (3.6) becomes "Sign in". Nothing secret in the QR; nothing new in the tunnel (the route of the Studio's name already reaches 7681). Proven against the owner's account on 2026-11-30 ([06 §6.1a](architecture/06-auth-and-security.md)) | wave 3 (3.5, 3.9) | decided (2026-11-30) |
| D-l | A real box before `/m/v1` | a **read-only bridge to the Web Studio** (`swarmbox_client/studio`): its `/ws/events` snapshot read into the contract's models, so the screens show a real box now; commands are refused on it. The Studio's JSON is internal, so the bridge is for previews and goes when `/m/v1` comes (wave 3) | the owner's first look at real agents | **done** (2026-11-30) |
| D-k | The box side: an addon or native | **native**: the modules in the gateway and a `swarmbox-mobile` command in the box (`swarmbox mobile` on the host), inert until a phone is paired, `mobile.enabled` to turn it off. The study's `mobile` addon (B1) would only have been the switch, the CLI and the settings of code that lives in the gateway anyway (D2); the app is a client of the box like the Studio and the cockpit | wave 3 | **done** (2026-11-30) |
| D-d | What the app talks to | the `/m/v1` façade in the gateway ([D1, D2](architecture/11-decisions.md)) | wave 1 | **done** (2026-11-30) |
| D-e | Navigation shape | **the prototype's** ([design/index.html](design/index.html), as [ux §4](ux/README.md) describes it): no tab bar; the sysop is home, with its dock (the goal capsule, Stop, Speak); "all" opens Sessions; every other screen has Back towards the sysop. [01](implementation/01-stack.md)'s three top tabs (`StatefulShellRoute`) are dropped | wave 2 | **done** (2026-11-30) |
| D-f | Models | `freezed` + `json_serializable` from wave 1 (01): wave 1 brings about fifteen models at once, and the sealed event type with an `unknown` case is what freezed's unions are for. The reader stays tolerant: unknown fields ignored, unknown enum values read as `unknown`, an unknown event type kept whole (03 §3.3). The generated files are committed and `check.sh` fails when they are stale | wave 1 | **done** (2026-11-30) |
| D-g | Pairing | a per-device key, registered **without a code anywhere** (D-n as amended 2026-12-02: the address only; [06 §6.2a](architecture/06-auth-and-security.md)); the transport gate by D-m, not a service token | wave 3 | done (m-v1 1.8): the address only; the code, its QR and `swarmbox mobile pair` gone |
| D-n | A pairing code | **none, anywhere** (amended 2026-12-02, m-v1 1.8): the box is reached only through the tunnel (D-m) or from its own host, where the Studio and its terminals open without a login, so a code guarded nothing; the owner wants no LAN or tailnet transport. A pairing that does not come through Access is the box host's (`paired_by: local`). As decided 2026-11-30, for the tunnel: through the tunnel the person already passed the Studio's own login (D-m), which opens the Studio and its terminals anyway, so a code adds nothing there. The box reads Access's assertion of the person (`Cf-Access-Jwt-Assertion`, RS256, checked against the team's keys, issuer, the audience the host wrote in `mobile-access.json`, and its times) and registers the device key without a code (`pair-request` without `code`, m-v1 1.2; the device records `paired_by: access` and the e-mail). The device key stays: it signs risky commands (wave 4), carries the push's end-to-end key (wave 7) and is revoked by the box. (Before 1.8, elsewhere the box answered `code_needed` and the app asked for a code.) On the web preview the dev proxy stands in for Access (`scripts/dev-live.sh`) | wave 3 (3.5, 3.7) | decided (2026-11-30), amended (2026-12-02); the box and the app done; Access's assertion on the Managed OAuth path to check on the owner's box with 3.5 |
| D-h | Speech to text | hybrid: on-device by default, the box's Whisper on request (D9) | wave 6 | open |
| D-i | Push | the E2E relay of D6, a Worker in the owner's Cloudflare account; APNs on iOS, FCM only on Android (no other Firebase); UnifiedPush as the alternative | wave 7 | open |
| D-j | Accounts and release | Apple Developer Program, Play Console, iOS push in the first public release or not (R3) | wave 7 | open |

## Waves

Each wave ends with something the owner can see. Waves 1 and 2 need no real box: the app runs on a **demo box**, an
in-memory fake fed by the contract examples, so `phone.html` shows the real screens with realistic data before the box side
exists.

### Wave 1 · Contracts and the demo box (app and contracts; no box change)

The contract of [04](architecture/04-contracts.md) and [05](architecture/05-realtime-and-offline.md) as files the tests
read, and the app's side of it, tested against fakes. Needs D-d, D-f.

| Step | What | Done when |
|---|---|---|
| ✅ 1.1 | `contracts/` at the root: `README.md` (who owns it, how it changes), `m-v1/` JSON Schemas with examples for `GET /meta`, the error body, `GET /snapshot` (agents, folders, worktrees, sysop with the live goal, pending approvals and questions) and the event envelope (`seq`, epoch, the types P0 needs: snapshot, `agent.status`, `sysop.*`, `approval.*`, `question.*`) | every example validates against its schema in a test; the shapes match 04 or the differences are written in 04 |
| ✅ 1.2 | `swarmbox_protocol`: the models of 1.1, the sealed event type with an `unknown` case, unknown enum values as `unknown` | each example of `contracts/` parses; a field or event the app does not know is kept or ignored, never a crash |
| ✅ 1.3 | What an event changes, in one place: `snapshot.apply(event)` in `swarmbox_protocol`, for the app and the fake alike. `swarmbox_fake` (new package, pure Dart; not `swarmbox_testing`, because the demo mode ships it): `FakeBox`, the contract's design box with its journal, live events and a script (a tab's status, an approval held and expired, a question, steps, the sysop's words) and the app's commands (decide, answer, send a goal) with the box's refusals | everything it emits is valid against `contracts/`; its state is its first state with its journal applied; the journal resumes from a seq or asks for a reload; it runs on the web (no `dart:io`) |
| ✅ 1.4 | The demo box in the app: `--dart-define=SB_DEMO=true` (and `?demo` on the web preview) puts `FakeBox` behind the providers | `sh scripts/dev-web.sh`, then `phone.html?demo` shows data from the fake |
| ✅ 1.5 | `swarmbox_client` (new package, pure Dart): `BoxApi` (meta, snapshot; reads retried with backoff on a retryable error; the box's error codes as `BoxApiException`) and `EventSocket` (reconnects with backoff and jitter, resumes from the last seq, drops a repeat, reconnects at once on a gap, answers pings, treats silence past two and a half heartbeats as death, waits for a snapshot after a reset); `web_socket_channel` with headers on native platforms and the bearer in `Sec-WebSocket-Protocol` on the web. A gap is filled by resuming the socket, so `GET /events` waits for a later minor of the contract | tested against `FakeBoxServer` (its `test/support`, until another package needs it) on `127.0.0.1` with a random port: a dropped socket, a lost frame, a repeat, a reset, a new epoch, silence, a retryable and a final error, an unreachable box |

### Wave 2 · The frame and the first screens (app; no box change)

The app's shape and its components, screen by screen against the design, on the demo box. Needs D-e.

| Step | What | Done when |
|---|---|---|
| ✅ 2.1 | Navigation of [ux §4](ux/README.md): home = Sysop; routes for Sessions, Lens, Activity, Settings, Connect; Back towards the sysop; deep-link paths reserved for notifications | a widget test walks every route and back |
| ✅ 2.2 | `swarmbox_ui` components: state dot (with the pulse only while `working`, off under reduced motion), agent tile (a tap opens, a long press points first in its menu, since 09-skeleton 38; the semantics of [05](implementation/05-design-system.md)), decision block, composer capsule with the target chip and Speak | each component in Mocha and Latte, with widget tests of its gestures and semantics; the bundled fonts load in golden tests |
| ✅ 2.3 | Screen 04, Sysop home: the agents' tiles, your goal, the sysop's folded actions, a held approval | the screenshot matches the design's 04 in both themes; text scales to 200 % without overflow |
| ✅ 2.4 | Screen 05, Sessions: repo groups, agents in three lines, worktrees with `merge`, shells, parked sessions | as 2.3, for 05 |
| ✅ 2.5 | Screens 03 (the sysop asks) and 07 (blocked) as the decision block in place | as 2.3; Allow is a hold or a confirm, never a light tap (goldens `sysop_asks`, `lens_t2`) |
| ✅ 2.6 | Screens 09 (Activity) and 10 (Settings) with what the demo box has | as 2.3; the theme setting replaces the hello screen's toggle, and the hello screen goes (goldens `activity`, `settings`; 09-skeleton 43, 44) |

### Wave 3 · The first real box: auth, pairing, read-only `/m/v1` (box and app)

The phone connects to a real box and reads it. This is the wave with the risk (R2, R7) and the security review. Needs D-g.

**Box** ([10](architecture/10-box-changes.md) B1–B6, B14; B1 native by D-k), each step with its tests by box/AGENTS.md (a `swarmbox-test-*`
gateway on `127.0.0.1`, a random port, a `mktemp -d` home):

| Step | What | Done when |
|---|---|---|
| ✅ 3.1 | B1, native (D-k): the `swarmbox-mobile` command in the box (`pair`, `devices`, `revoke`; `swarmbox mobile` on the host forwards to it, as `swarmbox tabs` does) and the `mobile.*` settings (`mobile.enabled`, retention, push transport) | with no device paired and no pairing code open, every `/m/v1` path answers as if it did not exist; `mobile.enabled=0` turns it off; tests by box/AGENTS.md |
| ✅ 3.2 | B3 + B4: `mobile-auth.mjs` (device registry 0600, pairing codes, challenge and token, P-256 signatures, scopes, rate limits) and the origin rule for `/m/v1` | negative tests first (wrong key, replay, expired code, an `Origin` header, a browser cookie); the second review. Done: the review's findings fixed in the same step (one `.lock` for the command and the gateway; wrong guesses charged to a failures' budget and a paired device's logins to its own; every raw path under `/m/` routed to the mobile side only; any `Sec-Fetch-*` refused like an `Origin`; bodies and device names checked; `last_seen` and a log line at pairing) |
| ✅ 3.3 | B2 (read): `routes-mobile.mjs` with `GET /meta` and `GET /snapshot` on `hub.buildSnapshot()`, DTOs in one file | the responses validate against `contracts/` in a box test, the same examples the app parses |
| ✅ 3.4 | B5 + B6: the journal (`seq` per epoch, bounded retention) and `WS /m/v1/events/ws` with heartbeats | resume from a `seq`, `410` with `reset` from an old one, a journal write failure never breaks the Studio. Done: the journal in memory (one epoch per process, the last 2000), made by comparing each Snapshot with the last; the contract's folder, worktree and parked events (1.1); a `reset` frame rather than a 410; the app follows it (09-skeleton, decision 26) |
| 3.5 | B14 by D-m: `swarmbox remote setup --mobile` on the host: an Access application for `web.<domain>/m/*` with the Studio's policy and Managed OAuth (dynamic client registration, the app's redirect URI), and `mobile-access.json` (the team's domain and the application's AUD) in the box's state folder, so the box pairs through it without a code (D-n); `remote status` shows it, `remote off` removes it | tested against the fake Cloudflare API like today's `remote`; the owner's real check: the app signs in with the e-mail code and reaches `/m/v1`. Built (2026-12-02): `cloudflare-setup.py` `--mobile`/`--no-mobile` against the fake API (docs/cloudflare.md, "The phone app"); the owner's real check is open |

**App**:

| Step | What | Done when |
|---|---|---|
| ✅ 3.6 | The connection state machine of [02](implementation/02-project-structure.md) (disconnected → … → live ⇄ degraded, needsLogin, incompatible) and its diagnostics view | every transition in a unit test against `FakeBoxServer`. Done (09-skeleton, decision 29); the decision block disabled while the link is not live comes with wave 4's commands |
| 3.7 | Screen 01, Connect: a manual address and pairing code (the QR when 3.1 prints one), the device key in secure storage, the list of known boxes | pairs with a real box in a test container (`swarmbox-test-*`); a revoked device lands in needsLogin First version (09-skeleton, decisions 24–27): the form, secure storage, the known boxes, the paired link polling the snapshot, "unpaired by the box"; checked in a browser against the worktree's gateway. Left: the QR, a `swarmbox-test-*` container test |
| 3.8 | The app lock and step-up for risky actions (`local_auth`) | widget tests with the platform faked; the threat model of [03](implementation/03-connectivity-and-security.md) re-checked. Step-up done, attested by the app (09-skeleton, decision 34): Face ID or the PIN on a phone, an explicit confirmation elsewhere; left: the app lock, the hardware-bound key, the threat model re-checked |
| 3.9 (code ✅) | D-m in the app: the sign-in in the system browser (OAuth code + PKCE, the redirect `dev.swarmbox.app:/oauth/callback`), its tokens in secure storage and refreshed, `cf-access-token` on every call and the socket; Connect signs in first when the box answers Access's 401; "sign-in needed" offers "Sign in" | against the fake box behind a fake Access (401 with `WWW-Authenticate`, the token endpoint); then on the owner's box  Done in code against the fake Access (09-skeleton, decision 30); left: the check on the owner's box |

**Exit:** the owner's phone (the debug APK) pairs with their own box, shows the real agents and the sysop live, and survives
sleep and a network change.

### Wave 4 · Companion: watch and approve (P0 complete)

Approvals and questions from the phone, and notifications while connected. Box: the `approve`, `veto` and `answer` routes of
B2 with `decided_by` (B8). A write route never rests on the token's scope alone (the review of 3.2): each command is signed
with the device key (`X-SB-Signature` over the method, path, body hash and a nonce) and a risky one carries a fresh step-up
(3.8). App: the decision block wired to them (signed where 06 says), "while you were away" from the
journal, local notifications (`flutter_local_notifications`, channels info, warn, urgent), the offline home (the last state
and its age). **Exit:** the owner uses it for approvals for a week; the [06](implementation/06-quality.md) budgets hold.

**Done (2026-11-30), first version, box and app:** the signed commands (m-v1 1.3: `X-SB-Signature`, goals, stop,
approvals, answers, send to a tab, a recording, a summary asked for) in the gateway (`mobile-commands.mjs`), the client and
every link; the decision block wired (Allow with step-up for a high risk: `local_auth` on a phone, a confirmation of the
exact action on the web; Cancel), the sysop's questions answered by option or in words, the dock's goal, Stop, controls
disabled with why while the link is not live (09-skeleton, decisions 32–37). Checked end to end in a test box of this
checkout (`scripts/dev-box.sh`) with a real sysop, Claude Code and Whisper, driving the web app in Chromium. Left in this
wave: "while you were away", local notifications, the offline home's age, step-up with a hardware key (3.8), a week of use
on the owner's box (after its image is updated).

**Done (2026-11-30): sysop-first** ([box/docs/sysop-design.md](../../box/docs/sysop-design.md#tab-summaries), B11
rewritten): each tab's summary (what it did, whether it needs you), made by the sysop only while the app is open, on the
tiles, the rows, the conversation and the Lens; the Lens's redacted screen and the keys to answer an agent's own dialog.
The Web Studio does not change.

### Wave 5 · Control through the sysop (P1)

Goals by text with an explicit target (ux §10.3), stop, new conversation, explain an agent (B11), automations and notes,
the Studio's Devices settings (B15). Box: B2 (commands), B8, B11, B15. **Exit:** everything the sysop panel of the Studio
does, from the phone.

### Wave 6 · Lens, terminal, voice (P2)

✅ First version done ahead of the wave (2026-11-30, for the owner's first look at a real box): screen 06 from the
snapshot (the state large with its progress and time, the message, branch → base, folder, the sysop's context, what
the sysop did in this tab). ✅ Second version (2026-11-30): the sysop's summary on top with Refresh, the redacted screen
read every 2 s while seen, a blocked agent's dialog answered from the Lens (screen 07, with step-up), a line to run;
and voice (screen 02) through the box's Whisper (D-h's box side only: no on-device recognition, no live words), on
iOS, Android and the web (09-skeleton, decisions 35–37). Still to come in this wave: the live terminal (xterm, take
over), the hands-free lock, on-device speech. Starts with the terminal spike of [implementation/04](implementation/04-terminal-voice-notifications.md) (Dart `xterm` against
recorded sessions, WebView fallback; R1). Then screen 06 (Lens) with the screen text, the live terminal in viewer mode,
take over on demand (B12, R4), answering an agent's dialog (screen 07, ux §10.4), and voice (screen 02) by D-h with B13 for
Whisper. **Exit:** the owner unblocks an agent and runs a command from the phone without touching the desktop.

### Wave 7 · Push and the stores (P3)

The relay (S3 of the swarm plan, by D-i), the push dispatcher (B7), screen 08 on the lock screen, the iOS notification
service extension and FCM on Android, then signing, fastlane, TestFlight and Play internal, a demo mode for store review
(R6), store listings, and Brazilian Portuguese (`app_pt.arb`). Needs D-i, D-j. **Exit:** a public beta.

Later, as in [08](implementation/08-roadmap.md) phase 4: the box waking the sysop on CI, worktrees and webhooks (B9, B10),
Live Activities, widgets, tablet layouts.

## What the box gains, in one place

| Wave | Box changes | Where |
|---|---|---|
| 1 | none (`contracts/` is shared, not box code) | `contracts/` |
| 3 | B1 `swarmbox-mobile` and the `mobile.*` settings, B3 auth, B4 origin rule, B2 read routes, B5 journal, B6 event socket, B14 `remote setup --mobile` | `box/container/scripts/swarmbox-mobile`, `box/container/host/swarmbox-host` (forwarding), `box/container/web/herdr/` (`routes-mobile.mjs`, `mobile-auth.mjs`, `journal.mjs`), `box/cloudflare-setup.py` |
| 4 | B2 approve, veto, answer; B8 attribution | gateway, sysop |
| 5 | B2 commands, B11 explain, B15 Studio devices | gateway, sysop, Studio front end |
| 6 | B12 PTY for mobile, B13 voice route | `pty-bridge.mjs`, gateway |
| 7 | B7 push dispatcher, the relay Worker | gateway, a Worker in the repository |
| later | B9 triggers on `box.events`, B10 event producers | sysop, gateway |

The box side is native (D-k) and **inert until the first pairing**: with no phone paired, `/m/v1` is not there, nothing is
journalled for it and nothing calls out; `mobile.enabled=0` keeps it off for good. The Studio's routes are untouched (B3).

## Keeping this file true

Each step that finishes ticks itself here (a ✅ before its number) in its own commit, so `git log -S'✅ 1.1'` finds it. A decision taken moves
to "done" with its date. A step that turns out too big is split here first.
