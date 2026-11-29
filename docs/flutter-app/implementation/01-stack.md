# 01 · Stack and packages

Rule for every dependency: maintained (a release in the last 12 months, issues answered), null-safe, iOS and Android supported, licence
compatible with Apache-2.0, and no analytics SDK pulled in transitively. Each choice below names the alternative so a reviewer can swap it
without re-reading everything. Versions are pinned at phase 0 (see the README).

## Baseline

| Item | Choice | Notes |
|---|---|---|
| Flutter | latest **stable** channel, upgraded once per quarter in its own PR | FVM (`.fvmrc`) pins the SDK for developers and CI |
| Dart | the version shipped with that Flutter, language features: sealed classes, patterns, records, extension types | |
| Renderer | Impeller (default on iOS and Android) | the terminal is a hot path: re-profile on every Flutter upgrade |
| Minimum OS | iOS 15, Android 8.0 (API 26) | covers secure storage, biometrics and notification channels without shims |
| Targets | iOS, Android | the browser keeps the web; desktop is out of scope |
| Lints | `very_good_analysis` + project rules (no `print`, no `dynamic` in public APIs) | `custom_lint` for Riverpod rules |

## State management: Riverpod 3 (with `riverpod_generator`)

Why: the app is mostly **streams of server state** (one events socket, N terminal sockets) fanned out to many small widgets. Riverpod gives
dependency injection, caching, `autoDispose` for terminal sockets that should close when their screen closes, `family` providers keyed by
tab address, `select` to rebuild only the agent row whose state changed, and overrides for tests without a service locator.

Shape:

- `boxConnectionProvider` (keepAlive): the events socket, connection state, last snapshot.
- `agentsProvider`, `agentProvider(address)`: derived from the snapshot, `select`ed per row.
- `sysopProvider`: conversation, pending approval, open question, automations, notes.
- `terminalSessionProvider(address)` (autoDispose): one `/ws/pty` socket and its `Terminal` model.
- Commands (`sendGoal`, `approve`, `veto`, `answer`, `stop`) are methods on `Notifier`s that call the repository and expose `AsyncValue`.

Alternative: **Bloc** (flutter_bloc) if the team prefers explicit events and states; the repository layer (02) is the same either way.

## Navigation: go_router

`StatefulShellRoute.indexedStack` for the top level (Sysop, Agents, Box), so each branch keeps its scroll and its open terminal. Typed
routes with `go_router_builder`. Deep links (`swarmbox://box/<id>/agent/<address>`, and the https host for universal / app links) open an
agent from a notification. Redirect guard: no paired box → pairing; app locked → lock screen.

## Models and serialization

- `freezed` + `json_serializable` for snapshot and REST models; **sealed** `EventMessage` with one subclass per `type` (`snapshot`, `event`,
  `sysop`, `theme`, `sysop_events`) and an `Unknown` case so a newer box never crashes an older app.
- Unknown JSON fields are ignored; unknown enum values map to `unknown`. Tolerant reader on purpose.
- When the architecture track publishes a JSON Schema of the events, models are checked against it in CI (06), not generated from it at
  first (generated Dart from JSON Schema is still weaker than hand-written freezed classes).

## Networking

| Concern | Package | Why |
|---|---|---|
| REST | `dio` | interceptors: Cloudflare Access headers / cookie, a per-request id, retry with backoff for idempotent GETs, redaction-aware logging |
| Native HTTP stacks (optional) | `cupertino_http`, `cronet_http` via `native_dio_adapter` | system proxy, VPN and HTTP/3 behaviour that users expect; measure before switching |
| WebSocket | `dart:io` `WebSocket.connect` with custom headers, behind `ReconnectingSocket` (ours) | custom headers are required for Cloudflare service tokens; we control ping, backoff and resume |
| Connectivity | `connectivity_plus` | only as a hint to reconnect sooner; never trusted as "online" |
| QR pairing | `mobile_scanner` | scans the code printed by the pairing command (03) |

The app sends **no `Origin` header** on sockets or mutating calls: the Web Studio accepts a request without one (`checkSameOrigin` in
`container/web/herdr/http-utils.mjs`) and refuses a foreign one. Cloudflare Access is the gate, as for the browser.

## Persistence

| Data | Store | Notes |
|---|---|---|
| Paired boxes (name, hostname, non-secret settings) | drift (SQLite) | migrations tested (`drift_dev` schema dumps) |
| Cached sysop conversation and events (last 12 h, like the panel) | drift | instant cold start, offline reading; purged on unpair |
| UI preferences (theme override, font size, haptics) | `SharedPreferencesAsync` | never a secret |
| Secrets (service token, Access cookie, lock settings) | `flutter_secure_storage` | Keychain (`first_unlock_this_device`, not synced) / Android Keystore-backed |

No terminal output is persisted: it may contain secrets, and the box is the source of truth.

## Terminal

`xterm` (pub.dev, the TerminalStudio emulator: a VT parser and a `TerminalView` painted with `CustomPainter`) is the first choice, behind
our `swarmbox_terminal` package so it can be replaced. A WebView with the same xterm.js build the Web Studio serves is the fallback. The
spike and the criteria are in [04](04-terminal-voice-notifications.md).

## Audio and voice

| Concern | Package |
|---|---|
| Recording | `record` (`AudioEncoder.wav`, 16000 Hz, 1 channel, 16-bit PCM: exactly what `/voice/audio` takes) |
| Level meter for the hold-to-talk button | `record`'s amplitude stream |
| Permission | `permission_handler` |
| Audio session (stop music, Bluetooth headsets) | `audio_session` |
| Haptics | `HapticFeedback` from Flutter services |

## Notifications

| Concern | Package |
|---|---|
| Local notifications (approval waiting, question, `notify`) | `flutter_local_notifications` (Android channels per level: info, warn, urgent) |
| Actions on a notification (Allow / Cancel / Open) | its action buttons; Allow requires the app lock (03) |
| Push when the app is closed (phase 3, optional) | `unifiedpush` (Android, ntfy distributor) and an APNs path decided with the architecture track (04) |
| iOS Live Activity / Android ongoing notification for a running goal (phase 4) | `live_activities`; Android foreground-service notification |

## Security

| Concern | Package |
|---|---|
| Secret storage | `flutter_secure_storage` |
| App lock (biometrics / device passcode) | `local_auth` |
| Hide content in the app switcher | `secure_application` or a small platform channel (`FLAG_SECURE` on Android, blur on iOS) |
| Cloudflare Access browser login (fallback) | `flutter_web_auth_2` (ASWebAuthenticationSession / Custom Tabs) |
| Certificate pinning | not by default (Cloudflare rotates certificates); public-key pin of the Cloudflare edge CA as an option, re-evaluated in phase 3 |

## Other

| Concern | Package |
|---|---|
| Localization | `flutter_localizations` + `gen-l10n` (ARB), English and Brazilian Portuguese at launch |
| Logging | `logging` + our file sink with rotation (06) |
| Crash reporting (opt-in) | `sentry_flutter` with a user-supplied DSN, default off |
| Diff rendering | our own `SbDiffView` over the unified diff text of `/api/worktrees/diff` (the box already computes it; no diff package) |
| Markdown in sysop replies | `flutter_markdown_plus` (or `gpt_markdown`), links opened with `url_launcher` after confirmation |
| Fonts | JetBrains Mono and Symbols Nerd Font bundled as assets (OFL / MIT), the same fonts the Web Studio serves |

## Explicitly not used

Firebase (Analytics, Crashlytics, FCM), any ad or attribution SDK, `get`/GetX, code-push services. Each would break the "no telemetry"
promise or the review-ability of the app.

> Amended by the [swarm plan](../swarm-plan.md) (2026-11-29, recommendation): `firebase_messaging` for FCM **only**, as the
> Android transport of the push relay. Analytics, Crashlytics and the rest stay out. Android without FCM loses background delivery to
> battery savers, and iOS needs the relay anyway (APNs).
