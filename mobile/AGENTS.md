# SwarmBox app: agent notes

The native app (Flutter). **What to build next is `docs/plan.md`** (waves of one-commit steps, the open decisions, the box
changes); a step ticks itself there when done. The design, architecture and study are in `docs/` (start at `docs/README.md`);
what is built and its decisions are in `docs/implementation/09-skeleton.md`.

## Layout
- One Dart pub workspace: `pubspec.yaml` here, one `pubspec.lock`, one `flutter pub get`. Members: `app/` (the application,
  `dev.swarmbox.app`), `packages/swarmbox_protocol/` (pure Dart: the `/m/v1` models and what each event changes),
  `packages/swarmbox_client/` (pure Dart: REST and the events socket, reconnecting), `packages/swarmbox_ui/` (tokens,
  themes, fonts), `packages/swarmbox_fake/` (an in-memory box
  for the demo mode and the tests, pure Dart), `packages/swarmbox_testing/` (the tests' `FakeBoxServer`: the fake box
  behind `/m/v1` on 127.0.0.1; a dev dependency only). A new package goes in `packages/` and in the `workspace:` list.
- The app is feature-first: `app/lib/features/<feature>/{data,domain,application,presentation}/`, app-wide pieces in
  `app/lib/core/`, routes in `app/lib/router/`.

## Rules (`scripts/check.sh` enforces them)
- Dependencies as in `docs/implementation/02-project-structure.md`: a screen (`presentation/`) imports only `application/`,
  `domain/`, other `presentation/` widgets, `core/l10n`, `core/platform`, `core/feedback` (haptics), `core/layout` (breakpoints, the adaptive frame), `core/shortcuts` (the hardware keyboard's keys), `router/routes.dart` (the paths) and `swarmbox_ui`, never `data/`, the protocol or a client: state
  reaches it through Riverpod providers in `application/`. `swarmbox_protocol` stays pure Dart.
- Dialogs and sheets go through `app/lib/core/platform/adaptive.dart` (`showConfirm`, `showActionSheet`, `showSbSheet`,
  `adaptiveSwitch`), so each takes the platform's idiom (Cupertino on iOS, Material 3 on Android); a raw `AlertDialog`,
  `showDialog` or `showModalBottomSheet` elsewhere fails the check. `?platform=ios|android` on the web shows either look.
- Colours, type and spacing come from `swarmbox_ui` (`SbColors.of(context)`, `SbTheme.sans` / `SbTheme.mono`), never raw
  values in a widget; sizes follow the design's TYPE table (`docs/design/index.html`).
- The wire models live in `packages/swarmbox_protocol` (freezed + json_serializable) and follow `../contracts/m-v1`: a
  change to the contract comes first, then the model, and every contract example must read and write back unchanged.
- Generated code (models, strings) is committed: after changing a model or an ARB file, run `sh scripts/gen.sh`.
- Every string a person reads is in `app/lib/core/l10n/app_en.arb` and, translated, in `app_pt.arb` (see
  `app/lib/core/l10n/README.md`) and is read with `context.l10n`. The generated code is committed.
- Analysis is strict (`analysis_options.yaml`: strict casts, inference and raw types, no `print`, no dynamic calls) and must
  be clean with infos; format at 120 columns (`dart format .`).
- No telemetry or analytics package (no Firebase).

## Commands (from `mobile/`)
- Everything CI checks: `sh scripts/check.sh` (run it before a commit to `mobile/`)
- One member: `cd app && flutter test` / `flutter analyze --fatal-infos`
- The app live with hot reload: `sh scripts/dev-web.sh` (port 9898, published by the box), `http://localhost:9898/phone.html`
  in a phone frame, `?demo` for the demo box (the design's box in memory, alive), `?theme=latte`;
  `flutter build apk --debug` for Android
- Screenshots of the web app, for every change you can see: `sh scripts/shots.sh [--build] <steps.json|walk> [outDir]`
  builds the app if needed, serves it on a random 127.0.0.1 port, plays the steps in the box's headless Chromium over
  CDP (throw-away profile; stopped by PID) and writes PNGs; `walk` takes every main screen in Mocha and Latte, phone
  and tablet, as iOS and as Android, in under 3 minutes; `scripts/shots/states.json` takes home, the Lens, Previews
  and Usage in `?demo=empty|offline|loading|states`. The steps (`nav`, `click`, `screen`, `route`, `expect`, `theme`,
  `size`, `shot`…) are in `scripts/shots/README.md`; step files in `scripts/shots/`. Exit 1 when a step fails. Open
  every PNG and look at it. A walk checks a screen by its anchor (`ScreenAnchor`, `["screen","lens"]`) and the router's
  location (`["route","/agents/t1"]`), never by words or counts; a new screen gets a `ScreenAnchor` and a line in the
  walk. `SB_SHOTS=1 sh scripts/check.sh` plays both walks too: run it before a merge
- The Android emulator with its screen in the browser: `sh scripts/emulator.sh up [PORT]` (needs `/dev/kvm` in the box)
  makes the AVD `swarmbox` on the first run, boots it as `emulator-5554` (so `flutter run -d emulator-5554` and `adb`
  reach it) and prints a preview address (noVNC, behind the box's login) to watch and use it; `sh scripts/emulator.sh
  down` stops it. A screenshot without the browser: `adb exec-out screencap -p > shot.png`
- On your iPhone, from a Mac with this checkout: `sh scripts/ios-device.sh [--demo]` checks Xcode, Flutter and
  CocoaPods, builds a release build signed with your Apple ID, installs and opens it; idempotent
- A whole test box of this checkout for the app (the image built from the working tree in nested Podman, with the sysop,
  Claude Code and the voice addon, the sysop `confirm-risky`): `sh scripts/dev-box.sh up [--build] [PORT]` prints the
  app's preview address; `sh scripts/dev-box.sh down` removes it. The way to check the app end to end before a release.
- The web app against this box for real, through `/m/v1` (plan D-n): `sh scripts/dev-live.sh [PORT]` runs this checkout's
  gateway beside the live box, read-only, builds the web app, and publishes it as a preview; open the address it prints,
  Connect to a box, and type that same address (no code)
- Your own box, read-only, before `/m/v1` (plan D-l): `flutter build web` in `app/`, then
  `node scripts/dev-studio.mjs` and `http://localhost:9898/phone.html?studio&name=<box>` (it forwards only the Studio's
  state socket); a native build reads one with `--dart-define=SB_STUDIO=ws://<studio>/ws/events`

<!-- swarmbox-stack: environment -->
## Environment (SwarmBox stack)

This project's programs come from `devenv.nix` (recipe `flutter`: Flutter 3.50 with the Android SDK 36 (NDK, CMake), web through the box's Chromium, Linux desktop). They load by themselves in this folder, for shells and for agents' commands.

- What is here: `swarmbox-stack info` · problems: `swarmbox-stack doctor`
- Need a program: `swarmbox-stack add <nixpkgs-name>` (or edit `devenv.nix`); never `sudo apt install`, which the next box reset loses
- The change is a diff of `devenv.nix` and `devenv.lock`: commit both
- Test: `flutter test` · analyze: `flutter analyze` · Android build: `flutter build apk --debug`
- Web preview: `flutter run -d web-server --web-hostname 127.0.0.1 --web-port <port>`; headless checks with the box's Chromium
- The Android SDK is read-only (Nix store): change platforms, build-tools or NDK in `devenv.nix`, never with `sdkmanager`
- Emulator: set `android.emulator.enable` and `android.systemImages.enable` to `true` in `devenv.nix` (needs `/dev/kvm` in the box)
<!-- swarmbox-stack: end -->
