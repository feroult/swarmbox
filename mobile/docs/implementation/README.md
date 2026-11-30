# SwarmBox for phones: technology and implementation proposal

Status: **proposal only** (2026-11-28). Nothing here is built. The mobile web version of the Web Studio stays; this is the concept of a
complete native Flutter app next to it.

This folder covers **technology and implementation** only. Two companion tracks are owned by other agents and are referenced, not
duplicated: UX and prototypes (screens, flows, copy) and architecture (box-side services, protocol evolution, trust model). Where this
proposal needs something from them, it says so under "Dependencies on the other tracks".

## The product in one paragraph

The **sysop** is the centre of the app: one conversation where you give goals (typed or spoken), answer its questions, allow or cancel the
actions it holds, and see its automations and notifications. The **agents** (Claude Code, Codex, OpenCode, Antigravity, shells: the
herdr-core tabs of the box) appear as items around that conversation, each with its live OSC 7501 state (idle, working, blocked, error). A
**double tap** on an agent opens it: its live terminal, what the sysop did in it, its worktree and diff.

## What the app talks to (today)

Everything the app needs already exists in the Web Studio (`container/web/herdr/`), behind Cloudflare Access when the box is remote:

| Need | Existing endpoint |
|---|---|
| Box state, tabs, agent states, sysop state, theme | `GET /ws/events` (JSON `snapshot`, `event`, `sysop`, `theme`, `sysop_events`) |
| A live terminal | `GET /ws/pty/<address>` (binary output and input; JSON `resize`, `focus`, `input`) |
| Goals, approvals, answers, stop, new conversation, automations, notes | `POST /api/sysop/{goal,approve,veto,answer,stop,new,automation,note}` |
| Tabs, pins, worktrees, diffs, files | `/api/tabs`, `/api/pins`, `/api/worktrees/*`, `/api/files/*` |
| Voice | `GET /voice/health`, `POST /voice/audio` (16 kHz mono 16-bit WAV, up to 8 MiB) |
| Health | `GET /api/health` |

The app is a **second client of the same box**, exactly like the browser and the terminal cockpit. It adds no agent logic of its own.

## The documents

| File | What it decides |
|---|---|
| [01-stack.md](01-stack.md) | Flutter/Dart baseline and every package: state, navigation, network, models, persistence, terminal, audio, notifications, security |
| [02-project-structure.md](02-project-structure.md) | Monorepo placement, Dart pub workspace, packages and feature modules, dependency rules, code generation |
| [03-connectivity-and-security.md](03-connectivity-and-security.md) | Pairing, Cloudflare Access from a native client, credential storage, app lock, reconnection, threat model |
| [04-terminal-voice-notifications.md](04-terminal-voice-notifications.md) | The three hard subsystems: terminal rendering on a phone, voice capture, notifications without our own cloud |
| [05-design-system.md](05-design-system.md) | Tokens, themes (the five palettes of the box), typography, components, the double-tap gesture |
| [06-quality.md](06-quality.md) | Tests (unit, widget, golden, integration, contract), accessibility, performance budgets, observability |
| [07-delivery.md](07-delivery.md) | CI/CD, signing, flavors, versioning and compatibility with the box, iOS and Android distribution |
| [08-roadmap.md](08-roadmap.md) | Phases with estimates, exit criteria and the risk register |
| [09-skeleton.md](09-skeleton.md) | What is built (the first wiring, a hello screen) and the decisions it took to review |

## The decisions, short

| Area | Choice | Main alternative kept on file |
|---|---|---|
| Framework | Flutter stable (Impeller on both platforms), Dart 3, null-safe, no web/desktop target at first | — |
| State | Riverpod 3 with code generation | Bloc |
| Navigation | go_router with `StatefulShellRoute` and typed routes | auto_route |
| Models | freezed + json_serializable, sealed classes for protocol messages | dart_mappable |
| HTTP | dio (interceptors for auth, retry, logging) | package:http + cupertino_http / cronet_http |
| WebSocket | `dart:io` `WebSocket` behind our own reconnecting wrapper | web_socket_channel |
| Local data | drift (SQLite) for the cache; `SharedPreferencesAsync` for small preferences | Isar (unmaintained risk) |
| Secrets | flutter_secure_storage (Keychain / Android Keystore), local_auth for the app lock | — |
| Terminal | `xterm` (Dart, CustomPainter) as the renderer, spike first; xterm.js in a WebView as the fallback | WebView only |
| Voice | `record` (WAV, 16 kHz, mono) to the existing Whisper service | on-device STT (not chosen: parity and privacy). The [swarm plan](../swarm-plan.md) recommends the hybrid of D9: screen 02 needs live words |
| Notifications | flutter_local_notifications while connected; optional self-hosted push (ntfy / UnifiedPush) later | Firebase (not chosen: no telemetry). The [swarm plan](../swarm-plan.md) recommends FCM only, for the push relay |
| Design system | own `swarmbox_ui` package: Material 3 base + `ThemeExtension` tokens generated from the box's themes | — |
| Tests | package:test, mocktail, flutter_test, alchemist (goldens), integration_test + patrol, contract tests against a real Web Studio | — |
| CI/CD | GitHub Actions + fastlane (match for iOS signing) | Codemagic |
| Distribution | TestFlight / App Store, Play internal → production, signed APK on GitHub Releases | F-Droid (possible: no Google deps) |
| Observability | local structured logs, opt-in crash reports to a self-hostable Sentry DSN, off by default | — |

## Principles carried over from the box

- **No telemetry by default.** The box makes no network call of its own; the app does not phone home either. Crash reporting is opt-in
  and points to a DSN the user chooses.
- **Every action stays visible.** The app never types into a tab on its own; it only sends what the user did (goal, allow, cancel, answer,
  keystrokes in an opened terminal).
- **One protocol, several clients.** No endpoint is added for the app alone if the browser could use it too. Changes go through the
  architecture track.
- **Phones are viewers first.** A phone must never resize a shared terminal by just looking at it (see 04).

## Dependencies on the other tracks

| From | Needed | Why |
|---|---|---|
| Architecture | A protocol version in `GET /api/health` (for example `api: 1`) | the app must refuse or degrade cleanly on an older box (07) |
| Architecture | A pairing flow (`swarmbox remote pair` printing a QR with the hostname and a per-device Cloudflare service token; the [connectivity study](../connectivity/README.md#for-the-app-layer-1) recommends one token per box plus the device key) | a native client cannot do the browser's e-mail code login reliably (03) |
| Architecture | Optional push hook for `notify` (publish to a user-owned ntfy topic) | notifications while the app is closed (04) |
| Architecture | JSON Schema (or a typed fixture set) of `/ws/events` messages | generated models and contract tests (02, 06) |
| UX | Final gesture map for agent items, screen list, empty and error states | widget and golden tests are written per screen (06) |

## What this proposal does not do

It does not build the app, change the box, or add a changelog fragment (nothing user-visible changes). Package versions are named, not
pinned: pin them at the start of phase 0 to the then-current stable releases and re-check each package's maintenance status.
