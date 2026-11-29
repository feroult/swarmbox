# 06 · Quality: tests, accessibility, performance, observability

## Test pyramid

| Layer | Runner | What | Where it runs |
|---|---|---|---|
| Unit (pure Dart) | `package:test`, `mocktail`, `fake_async` | protocol parsing of every fixture, tolerant reader, connection state machine and backoff, redaction, notification payload mapping, voice result mapping | every PR, seconds |
| Provider | `ProviderContainer` with overrides | notifiers: goal lifecycle, approval countdown, question timeout, replay merge without duplicates | every PR |
| Widget | `flutter_test` | each screen in each state (loading, live, degraded, needsLogin, incompatible, empty, error), gestures (tap vs double tap vs long press), semantics | every PR |
| Golden | `alchemist` (CI-stable goldens, platform-independent fonts) | components × palettes × light/dark × text scale 1.0/2.0; key screens at phone and small-tablet sizes; the terminal view with recorded sessions | every PR, Linux runner only |
| Integration | `integration_test` + `patrol` | on emulators/simulators against `FakeBoxServer`: pairing by QR fixture, goal → approval → allow, voice permission dialog, notification tap → agent detail, app lock | nightly and before a release |
| Contract | `dart test` in `swarmbox_client` against a **real Web Studio** in a `swarmbox-test-*` container | the app's models parse what the current server sends; every endpoint the app uses answers with the expected shape | PRs touching `mobile/**` or `container/web/herdr/**` |
| Device farm | Firebase Test Lab or AWS Device Farm **without** app SDKs, or a few physical devices | smoke on low-end Android and the oldest supported iPhone | before a release |

Rules carried over from the repository's tests: one test per behaviour, no tests of documentation wording, every server or process a
test starts is stopped in teardown, test servers bind `127.0.0.1` on a random port, containers are named `swarmbox-test-*` and removed by
exact name, and nothing touches a live box.

### `FakeBoxServer`

A `shelf` server in `swarmbox_testing` that serves `/ws/events`, `/ws/pty/*`, `/api/*` and `/voice/*` from fixtures and scripted
scenarios ("a goal runs three steps, holds a high-risk action, waits"). The same scenarios drive widget tests (in-process), integration
tests (on loopback) and the Widgetbook "live" mode, so the UX track can demo flows without a box.

### Coverage and mutation

Line coverage is reported, not gated, except `swarmbox_protocol` and `swarmbox_client` (≥ 90 %). The redaction and auth-header code is
added to the repository's mutation practice (`dev/mutate.py` style) once it exists.

## Accessibility

Target: WCAG 2.2 AA where it applies to native apps, plus platform guidelines.

- Semantics on every interactive element; `SbAgentTile` as described in 05 (double tap = system activation under a screen reader, secondary
  actions as custom semantics actions).
- Contrast: a unit test computes the contrast ratio of each palette's text roles on their surfaces (≥ 4.5:1 for text, ≥ 3:1 for state
  dots and icons); state is never shown by colour alone (dot shape or icon + label).
- Dynamic Type / font scale up to 200 % without clipping (goldens at 2.0); the terminal keeps its own zoom.
- Touch targets ≥ 48 × 48 dp; the approval buttons are larger and separated.
- Voice: hold-to-talk has a tap-to-start / tap-to-stop alternative; every voice outcome is also announced (`SemanticsService.announce`).
- Live regions: new sysop messages and approval requests are announced politely; urgent ones assertively.
- Reduced motion respected (05). Full keyboard / switch-control navigation on tablets with a hardware keyboard.
- Automated: `flutter_test`'s `meetsGuideline` (`androidTapTargetGuideline`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline`,
  `textContrastGuideline`) in widget tests of every screen; manual VoiceOver and TalkBack pass before each release (checklist in the repo).

## Performance budgets

| Metric | Budget | How measured |
|---|---|---|
| Cold start to cached conversation | < 1.2 s (mid-range Android), < 0.8 s (recent iPhone) | `integration_test` + `traceAction`, release mode, on device |
| Cold start to live snapshot | < 2.5 s on 4G | same, with the fake server at 100 ms RTT |
| Frame build + raster | 99th percentile < 16 ms on 60 Hz, < 8 ms on 120 Hz screens, agents list and conversation | `FrameTiming` in profile builds; DevTools timeline |
| Terminal | 60 fps scroll, 1 MB burst without a frame over 32 ms | spike harness (04), kept as a benchmark test |
| Memory | < 200 MB with one terminal open; terminal buffers released on close | DevTools memory, a leak test opening and closing 50 agent details |
| App size | < 25 MB download (Android split APK / iOS thinned) | CI size report per build (`--analyze-size`) |
| Battery | events socket only while foreground; no wakeups in background except the optional Android watcher | Android Battery Historian, Xcode Energy report |

Practices: `const` widgets, Riverpod `select` for per-row rebuilds, `ListView.builder` / slivers everywhere, `RepaintBoundary` around the
terminal and the state dots' animation, images avoided (vector icons, fonts), deferred work after first frame, warm-up of the shared
shaders is not needed with Impeller but startup is profiled on each Flutter upgrade.

## Observability

Within the "no telemetry" promise:

- **Local logs**: `logging` with a rotating file sink (5 × 1 MB) in the app's private folder; levels per module; every line passes the
  redaction function. Settings → Diagnostics shows the log and lets the user **share** it (share sheet), which is the support path.
- **Connection diagnostics** screen: current state, last error, RTT of the last ping, box version and `api` version, socket reconnect
  count, last snapshot age. The same data is in the shared log.
- **Crash reports (opt-in)**: `sentry_flutter` initialized only if the user enters a DSN (self-hosted Sentry or GlitchTip) and turns it
  on; `beforeSend` applies the redaction, strips breadcrumbs with URLs' query strings and drops terminal text entirely. Off by default and
  off in the F-Droid build.
- **Release health without a server**: the store consoles (App Store Connect, Play Console vitals) give crash and ANR rates without an SDK;
  they are reviewed per release (07).
- **Debug builds**: Riverpod `ProviderObserver` logs state transitions; a hidden "protocol inspector" shows the last 200 socket messages
  (debug flavor only).
