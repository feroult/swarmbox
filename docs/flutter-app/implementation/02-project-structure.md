# 02 · Project structure and modules

## Where the code lives

A top-level `mobile/` folder **in this repository**, not a separate one. Reason: the protocol is the Web Studio's, and the contract
tests (06) must run against the same commit of `container/web/herdr/` that the app claims to support. A box change that breaks the app
then fails in the same PR. The mobile CI jobs run only when `mobile/**` or `container/web/herdr/**` changes.

## Dart pub workspace

One workspace (`pubspec.yaml` with `workspace:` at `mobile/`), one lockfile, one `dart pub get`. `melos` is optional, used only for scripts
(`melos run test:all`) if the plain workspace is not enough.

```
mobile/
├── pubspec.yaml                  # workspace root, dev dependencies only
├── analysis_options.yaml         # very_good_analysis + project rules
├── .fvmrc                        # pinned Flutter SDK
├── app/                          # the Flutter application (thin shell + features)
├── packages/
│   ├── swarmbox_protocol/        # pure Dart: models, sealed event messages, JSON fixtures
│   ├── swarmbox_client/          # pure Dart: REST + sockets, reconnection, auth headers, no Flutter
│   ├── swarmbox_terminal/        # Flutter: terminal view, input bar, viewer/owner modes, xterm adapter
│   ├── swarmbox_ui/              # Flutter: tokens, themes, components, icons, fonts
│   └── swarmbox_testing/         # fakes: FakeBoxServer (shelf), fixture loaders, golden helpers
├── scripts/                      # token generator, fixture capture, release scripts
├── fastlane/                     # lanes for both platforms (07)
└── widgetbook/                   # component catalog app (05)
```

### Dependency rules (checked in CI with `import_lint` or a small script)

```
app ──► swarmbox_ui, swarmbox_terminal, swarmbox_client, swarmbox_protocol
swarmbox_terminal ──► swarmbox_ui
swarmbox_client ──► swarmbox_protocol
swarmbox_protocol ──► (nothing but json/freezed annotations)
swarmbox_testing ──► everything (dev dependency only)
```

`swarmbox_client` and `swarmbox_protocol` are pure Dart, so their tests run with `dart test` in seconds and could later serve a CLI or a
desktop client.

## The application: feature-first

```
app/lib/
├── main_dev.dart / main_prod.dart       # flavors (07)
├── bootstrap.dart                       # ProviderScope, logging, error zones, crash opt-in
├── app.dart                             # MaterialApp.router, theme, l10n
├── router/                              # go_router config, typed routes, guards, deep links
├── core/
│   ├── connection/                      # BoxConnection: events socket, state machine, resume
│   ├── auth/                            # secure storage, Access token/cookie, app lock
│   ├── storage/                         # drift database, DAOs, migrations
│   ├── notifications/                   # local notifications, channels, action routing
│   ├── logging/                         # logger, file sink, redaction
│   └── l10n/                            # ARB files (en, pt_BR)
└── features/
    ├── pairing/                         # scan QR, manual host, test connection, list of boxes
    ├── sysop/                           # the centre: conversation, composer, approval card, question card,
    │                                    #   automations, notes, stop / new
    ├── agents/                          # agent items (rail / grid), states, double tap → detail
    ├── agent_detail/                    # live terminal, sysop actions in this tab, worktree, diff
    ├── voice/                           # hold-to-talk, level meter, result notes
    ├── box/                             # health, addons, system section of box_state, theme
    └── settings/                        # boxes, lock, notifications, appearance, diagnostics, about
```

Each feature folder has the same inner layout:

```
features/sysop/
├── data/            # repository: maps client calls and protocol models to domain objects
├── domain/          # plain Dart entities and value objects (Goal, PendingAction, Question)
├── application/     # Riverpod notifiers / providers (the only place with state)
└── presentation/    # screens and widgets; no client import allowed here
```

Presentation imports only `application/` and `swarmbox_ui`. That rule keeps widget tests free of sockets: they override providers.

## The connection layer (core)

One `BoxConnection` per paired box, a small state machine:

```
disconnected → connecting → authenticating → live ⇄ degraded (socket lost, retrying)
                                    ↓
                               needsLogin (401/403 from Access) / incompatible (api version)
```

- Backoff: 0.5 s, 1 s, 2 s, … capped at 30 s, with jitter; immediate retry on `AppLifecycleState.resumed` and on a connectivity change.
- On `live`, the first `snapshot` replaces the cached state; `sysop_events` with `replay: true` are merged by id so the conversation does
  not duplicate.
- Terminal sockets are owned by their screen (autoDispose) and never kept in the background.

## Code generation

`build_runner` for freezed, json_serializable, riverpod_generator, go_router_builder, drift. Generated files **are committed**, so a
reviewer sees them and CI checks they are up to date (`dart run build_runner build` then `git diff --exit-code`).

## Fixtures

`swarmbox_protocol/test/fixtures/` holds real messages captured from a test box (`scripts/capture_fixtures.dart` against a
`swarmbox-test-*` container, never a live box), with secrets removed. They feed unit tests, the `FakeBoxServer`, goldens and the contract
check (06).
