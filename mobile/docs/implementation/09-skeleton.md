# 09 · The skeleton (phase 0, first wiring)

Status: **built** (2026-11-30). The first code of the app: no real screens yet, only the pieces wired end to end, so a hello
screen shows in the Studio's theme.

| Mocha | Latte |
|---|---|
| ![The hello screen in Mocha](../img/hello-mocha.png) | ![The hello screen in Latte](../img/hello-latte.png) |

## What is here

```
mobile/
├── app/                          # the Flutter application, dev.swarmbox.app (Android, iOS, web, Linux)
│   ├── lib/main.dart             # ProviderScope; ?theme=latte|mocha sets the first theme (web)
│   ├── lib/app.dart              # MaterialApp.router, the two themes, themeMode from the provider
│   ├── lib/router/router.dart    # go_router: one route, /
│   ├── lib/core/theme/           # themeFlavorProvider (Riverpod Notifier: Mocha ⇄ Latte)
│   └── lib/features/hello/       # HelloScreen: title, greeting, protocol version, theme button
└── packages/
    ├── swarmbox_ui/              # palettes (Mocha, Latte), SbColors (ThemeExtension), SbTheme, JetBrains Mono
    └── swarmbox_protocol/        # pure Dart: protocolVersion, apiBasePath, BoxMeta (GET /m/v1/meta)
```

Each folder runs its own `flutter analyze` and `flutter test`. The `swarmbox_ui` test reads the Studio's `themes.js` and
`app.css` and the design's `design.css`, and fails if a copied colour drifts from them.

## Decisions to review

Each point below is missing from the design docs, or differs from them, and was settled the simplest way:

1. **No pub workspace yet.** The app depends on the two packages with `path:` (02 proposes one workspace at `mobile/` with one
   lockfile). Move to a workspace when a third package arrives.
2. **No code generation yet.** `BoxMeta.fromJson`, the providers and the route are written by hand (01 proposes freezed,
   json_serializable, riverpod_generator, go_router_builder). Three small classes do not pay for `build_runner` yet.
3. **Lints:** the defaults of `flutter create` (`flutter_lints`, and `lints` for the pure Dart package), not `very_good_analysis`.
4. **`material_ui`.** Since Flutter 3.47 the Material library is the `material_ui` package (`package:flutter/material.dart`
   is deprecated); the app and `swarmbox_ui` import it, pinned at 1.11.1 in the app.
5. **Platforms:** Android, iOS, web and Linux (01 says iOS and Android only). Web and Linux are for previews and screenshots
   in the box; nothing promises them as products.
6. **Versions pinned:** the app's direct dependencies are exact (`flutter_riverpod 3.5.0`, `go_router 18.1.4`,
   `material_ui 1.11.1`); `pubspec.lock` pins the rest. The libraries use caret ranges. Flutter itself is pinned by
   `devenv.lock` (3.50.1), not by FVM's `.fvmrc`.
7. **`api_version` is a `major.minor` string** (`"1.0"`): 04 names the field but not its form. The major is the one in the
   path (`/m/v1`); `protocolVersion` in `swarmbox_protocol` is what the app implements. `BoxMeta` reads only
   `api_version`, `box_version` and `capabilities` for now: a missing or non-string version is a `FormatException`, an
   unknown field is ignored, a capability that is not a string is skipped.
8. **The palettes are copied by hand**, with a test against their sources, instead of 05's generator
   (`scripts/gen_tokens.dart`). The Studio has no Latte: its values come from `design/design.css` (`.t-light`). Only the
   Catppuccin pair is in; the other four palettes of the box come with the settings screen.
9. **Fonts:** JetBrains Mono v2.304, Regular, SemiBold and Bold TTFs from the official release
   (`github.com/JetBrains/JetBrainsMono`, tag `v2.304`), checked against the hash nixpkgs pins for that tag
   (`sha256-SW9d5yVud2BWUJpDOlqYn1E1cqicIHdSZjbXjqOAQGw=`, the NAR hash of the unpacked source). The data URIs in
   `design/fonts.css` are WOFF2, which Flutter cannot load. Symbols Nerd Font is not bundled yet. The UI text uses the
   platform font (Roboto on Android and the web), as 05 says.
10. **The theme is not remembered** across launches and does not follow the box yet: Mocha at start, the button toggles.
11. **The web build is fully local:** `flutter build web --no-web-resources-cdn`, so CanvasKit and the fallback font come from
    the app itself, not Google's CDN.
12. **Android's minimum is not raised yet:** `minSdk` is Flutter's default (01 asks for API 26, Android 8.0); set it with the
    first dependency that needs it. iOS already targets 15.0 (as `flutter create` writes it), as 01 asks.
13. **`mobile/.android/`** (the Android user home that devenv points `ANDROID_USER_HOME` to: the debug keystore, caches) is
    ignored, and the `flutter` stack recipe now ignores it too.

## Try it

```sh
cd mobile/app
flutter test && flutter analyze
flutter build web --no-web-resources-cdn      # serve build/web on 127.0.0.1; add ?theme=latte
flutter build apk --debug                     # build/app/outputs/flutter-apk/app-debug.apk
```
