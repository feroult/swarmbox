# 09 · The skeleton (phase 0, first wiring)

Status: **built** (2026-11-30). The first code of the app: no real screens yet, only the pieces wired end to end, so a hello
screen shows in the Studio's theme.

| Mocha | Latte |
|---|---|
| ![The hello screen in Mocha](../img/hello-mocha.png) | ![The hello screen in Latte](../img/hello-latte.png) |

## What is here

```
mobile/
├── pubspec.yaml                  # the pub workspace: one pubspec.lock, one `flutter pub get` for every member
├── analysis_options.yaml         # strict analysis for every member, format at 120 columns
├── scripts/
│   ├── check.sh                  # everything CI checks (the `mobile` job of .github/workflows/ci.yml)
│   ├── check_imports.dart        # the dependency rules of 02, on the imports
│   └── dev-web.sh                # the app live on the web with hot reload; /phone.html in a phone frame
├── app/                          # the Flutter application, dev.swarmbox.app (Android, iOS, web, Linux)
│   ├── l10n.yaml                 # gen-l10n: lib/core/l10n/app_en.arb → lib/core/l10n/generated/ (committed)
│   ├── lib/main.dart             # ProviderScope; ?theme=latte|mocha sets the first theme (web)
│   ├── lib/app.dart              # MaterialApp.router: the flavour's theme, the localizations
│   ├── lib/router/router.dart    # go_router: one route, /
│   ├── lib/core/l10n/            # the strings (English), context.l10n
│   ├── lib/features/settings/application/  # themeFlavorProvider (Riverpod Notifier: Mocha ⇄ Latte)
│   └── lib/features/hello/       # application/: protocolInfoProvider; presentation/: HelloScreen
└── packages/
    ├── swarmbox_ui/              # palettes (Mocha, Latte), SbColors (ThemeExtension), SbTheme, Inter, JetBrains Mono
    └── swarmbox_protocol/        # pure Dart: protocolVersion, apiBasePath, BoxMeta (GET /m/v1/meta)
```

`sh scripts/check.sh` checks all of it, and CI runs the same script. The `swarmbox_ui` test reads the Studio's `themes.js` and
`app.css` and the design's `design.css`, and fails if a copied colour drifts from them.

## Decisions to review

Each point below is missing from the design docs, or differs from them, and was settled the simplest way:

1. **One pub workspace** at `mobile/`, as 02 proposes (one lockfile). The app still names the packages with `path:`, which
   the workspace resolves to its members. No `melos`.
2. **Code generation for the models only.** `swarmbox_protocol` uses freezed and json_serializable (plan D-f, from step
   1.2); `scripts/gen.sh` regenerates them with the strings, and the generated files are committed. The providers and the
   routes stay hand-written (01 also proposes riverpod_generator and go_router_builder): they are few, and plain Riverpod
   and go_router read well without a build step.
3. **Lints:** one `analysis_options.yaml` for the workspace: `lints` (and `flutter_lints` for the Flutter members) with strict
   casts, inference and raw types, and the rules 01 names (no `print`, no dynamic calls, as errors) plus a few more, clean
   with infos. Not `very_good_analysis`: it also wants a doc comment on every public member, too much for now.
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
9. **Fonts:** both bundled in `swarmbox_ui`, from their official releases, each checked against the hash nixpkgs pins for it
   (the NAR hash of the unpacked download):
   - **Inter v4.1**, the sans and the themes' default on every platform, as the design, the Web Studio and the site use it (05 said
     the platform font before; changed on 2026-11-30). Static Regular, Medium, SemiBold and Bold from `Inter-4.1.zip`
     (`sha256-5vdKKvHAeZi6igrfpbOdhZlDX2/5+UvzlnCQV6DdqoQ=`). The design's one 650 is drawn at 600; the variable font would give it,
     but Flutter applies a variable weight only through `fontVariations`, so every style would have to set it.
   - **JetBrains Mono v2.304**, the mono: Regular, SemiBold and Bold TTFs of the `v2.304` tag
     (`sha256-SW9d5yVud2BWUJpDOlqYn1E1cqicIHdSZjbXjqOAQGw=`). The data URIs in `design/fonts.css` are WOFF2, which Flutter cannot
     load. Symbols Nerd Font is not bundled yet.

   The hello screen follows the design's TYPE table: word mark mono 12 · 700, title sans 22/28, prose sans 14/21, chip mono 11.5.
10. **The theme is not remembered** across launches and does not follow the box yet: Mocha at start, Settings' Theme row toggles.
11. **The web build is fully local:** `flutter build web --no-web-resources-cdn`, so CanvasKit and the fallback font come from
    the app itself, not Google's CDN.
12. **Android's minimum is not raised yet:** `minSdk` is Flutter's default (01 asks for API 26, Android 8.0); set it with the
    first dependency that needs it. iOS already targets 15.0 (as `flutter create` writes it), as 01 asks.
13. **`mobile/.android/`** (the Android user home that devenv points `ANDROID_USER_HOME` to: the debug keystore, caches) is
    ignored, and the `flutter` stack recipe now ignores it too.

14. **A phone frame for the web preview:** `app/web/phone.html` (the design's device, five sizes) runs the app in an iframe of
    the screen's size, so the layout is the phone's. The frame keeps the status bar (54 pt) and the home indicator (34 pt) for itself, so the app gets the safe area
    between them, as on a device. It ships in
    the web build too, as one inert page.

15. **Strings:** gen-l10n with English only (`app_en.arb`); Brazilian Portuguese is one more ARB file
    (`app/lib/core/l10n/README.md`). The generated code is committed (02 commits generated files) and `check.sh` fails
    when it is stale. Brand and theme names (SwarmBox, Mocha, Latte) and the protocol path are not translated.
16. **One theme at a time:** `MaterialApp.theme` is the current flavour's (`SbTheme.of`), not a light/dark pair with a
    `ThemeMode`: that scales to the box's five palettes and to following the box's theme.
17. **The layers are checked:** a screen reaches the protocol through a provider (`sysopHomeProvider`, `boxEntriesProvider`), and
    `scripts/check_imports.dart` fails on an import that breaks 02's rules. The theme state lives in
    `features/settings/application/` (the settings feature will own it), not in `core/`.
18. **CI:** the `mobile` job runs `scripts/check.sh` on every push and pull request, with Flutter 3.50.1 from the official
    releases (`subosito/flutter-action`), not the Nix stack: the check needs no Android SDK, and the stack's first build is
    long. 02 says the job runs only when `mobile/**` or the Web Studio changes; it runs always for now (about 3 minutes),
    since GitHub filters paths per workflow, not per job.

19. **Screen 04's rules the design shows but does not write:** the rail keeps the Studio's grouping (by folder, then
    by tab: Rate Limits before App Flutter UX); until you point at something, the live goal's target is pointed at (the
    dock's chip, where steering goes); a countdown action (the design shows only an approval) asks
    "{agent}: runs when the time is up" with Run now and Cancel. Compared side by side: `docs/img/04-sysop.design.png`
    and the goldens `app/test/features/goldens/sysop_home.{mocha,latte}.png`.
20. **Allow is held** (0.7 s, the button darkens from the left); a tap only says "Hold to allow". A screen reader
    confirms by its long-press action.
21. **The screens may import `router/routes.dart`** (the paths only) besides their layers: they navigate by them.
22. **Tests run in UTC** (`TZ=UTC` in `check.sh`): screens show local times, and the goldens must match on any machine.

23. **Screen 05's choices:** a parked session says "continues" or "fresh" (the design shows `--continue`, which is
    Claude's flag only); merge, wake, + and New agent are drawn as in the design and say "Not in this version yet" until
    the commands of wave 5. The repositories' accents are the Studio's six, by the group's position. Compared:
    `docs/img/05-sessions.design.png` and `app/test/features/goldens/sessions.{mocha,latte}.png`.
24. **The pairings are kept in the platform's secure storage** (`flutter_secure_storage`: the Keychain, the Android
    Keystore's encryption; an encrypted local storage on the web, for the preview only), as one list of known boxes
    with the current one. The device key is a software P-256 key (`DeviceKey`, pure Dart), its private scalar in that
    list: the hardware-bound key of 06 (Secure Enclave, StrongBox, non-exportable) needs a platform package and comes
    later, with the same public key format, so a box sees no difference.
25. **Screen 01 without the QR yet:** "Pair with a code" opens the form (the address, the one-time code, the phone's
    name); the design's "Scan pairing code" comes when the box prints a QR. An address without a scheme is `https`,
    except a local one (localhost, an IP, `.local`), which a box serves on http. Without a box, 01 is home (no Back);
    the hello screen of the skeleton is gone (its theme button is Settings' Theme row).
26. **The paired link follows the events socket:** it loads `GET /snapshot`, then `WS /m/v1/events/ws` from its head,
    applying each event with `snapshot.apply` (as the fake box does); a `reset` reloads the snapshot. Each time the socket
    goes down it reads the snapshot again: that logs in again when the token ended (the box closes the socket at the
    token's end) and learns that the device was unpaired, which marks the box "unpaired by the box" and returns to 01.
    Its commands are refused (`read_only`) until wave 4 signs them. For the unpaired answer to reach the phone, the box
    keeps a revoked device's marker (no key) for 30 days, so `/m/v1` stays there for it; after that, a box without
    phones is inert again.
27. **The web preview pairs through the dev proxy:** a box refuses a browser (`Origin`, `Sec-Fetch-*`), so
    `node scripts/dev-studio.mjs --box http://127.0.0.1:<port>` forwards `/m/v1` from its own page without those
    headers, and the address to type is the preview's own (`localhost:9898`); it forwards the events socket the same way.
28. **`swarmbox_testing`** (02's package of fakes) holds `FakeBoxServer`: a FakeBox behind `/m/v1` on 127.0.0.1 with the
    box's pairing, login and events socket (which refuses a missing token and an unpaired device, as the box does). A dev
    dependency of the client and the app; it uses dart:io, so it never ships. The app's tests that talk to it lift
    `flutter test`'s HTTP mock (every call 400 by default).
29. **The connection's state** is 02's machine, in `LinkStatus` (core/connection): connecting → live ⇄ degraded, and
    two stops, needsLogin (a 401 or 403 without the contract's JSON: a Cloudflare Access page) and incompatible (another
    major of `/m/v`, or a box whose `min_app_version` is newer than the app, `core/app_version.dart`, which a test keeps
    equal to the pubspec's). A stop never retries by itself; "Try again" does. Back in the foreground the link tries at
    once (`EventSocket.retryNow`). Screen 04's head says "offline since 09:41", "sign-in needed" or "update needed" after
    the box's name, and a tap on that line opens the connection's diagnostics (also Settings → Connection): the state,
    what to do, the box, address, device, versions, journal head, last live and the client's last problem, selectable
    for a bug report.
30. **The Cloudflare sign-in (plan D-m)** is the client's `AccessGate`: from Access's 401 to its metadata and a dynamic
    registration (a public client, redirect `dev.swarmbox.app:/oauth/callback`), the login in the system browser
    (`flutter_web_auth_2`: ASWebAuthenticationSession, Custom Tabs; Android's callback activity is in the manifest),
    PKCE S256 and a state, the access token in memory in `cf-access-token`, refreshed a minute before its end. The
    `KnownBox` keeps the client; the refresh token, which rotates at each refresh, is kept apart in secure storage
    (`swarmbox.access.<box>.v1`) so the link, which follows who the box is, is not made again every 15 minutes. Pairing
    signs in first when the box answers Access's 401; a refresh Access refuses, or a box that went behind Access later,
    is "sign-in needed" with **Sign in**, which opens the browser and links again. The box API never follows a redirect:
    a redirect is a login page in front of the box (an Access application without Managed OAuth), a stop, not a retry.
31. **No code through Access (plan D-n):** Connect asks only for the address; the client pairs first (then reads
    `/meta` for the name, so a box with nothing open before the pairing still pairs) and sends no `code`. A box that
    answers `code_needed` (not reached through its login) makes the form show the code field, with what to run. On the
    web preview, `scripts/dev-live.sh` runs this checkout's gateway beside the live box, read-only (its herdr-core client
    refuses every command, the bus and the sysop are off, its config and mobile state are its own), and the dev proxy
    stands in for Access by opening a code with the box's command when a pairing comes without one.

32. **Signed commands (m-v1 1.3)** are `CommandSigner` in `swarmbox_client`: `X-SB-Signature: v1 ts= key= [step_up=1]
    sig=` over the seven lines of contracts/README.md, with the device key (P1363, base64url), a new 16-byte key per try.
    `ts` is the **box's** time: `BoxTime` learns the skew from every answer's `server_time` (shared by the session's
    clients), so a phone whose clock is off still signs within the box's 60 s. The body is encoded once to bytes and
    sent as those bytes (Dio sends a `Uint8List` unchanged, on the web too), so what is hashed is what is sent. A command
    is never retried, except where the box surely did not apply it: an ended token (a new login, then the same command
    with a new key) and `stale_signature` once (a fresh ts from the skew that answer taught). `stale_signature` is a 401
    like an ended token; the session tells them apart by code. The screen (`GET /agents/{id}/screen`) is a read, retried
    as reads are, and its `304` is "unchanged" (null). The voice route's answers are `VoiceResult`s whatever the status
    (its 503s too); an error body is an exception (`voice_unavailable`). Tested against the contract's vector and
    against `FakeBoxServer`, which checks signature, ts, replay and step-up as the box does and records each command.
33. **`BoxLink` has every command** (`decide` with `stepUp`, `answer` in words or an option's text, `sendGoal` with an
    `agentHint`, `stop`, `send` input or run with `stepUp`, `requestSummary`, `screen`, `sendVoice`, and
    `capabilities` from the meta). The paired link sends them through the session; the demo through `FakeBox` (its
    voice hears a fixed sentence when the recording is longer than half a second); the Studio bridge refuses them
    (`read_only`). Every failure is a `LinkRefusal` with the box's code, or `unreachable`, `sign_in_needed`,
    `protocol_error`; the screens word each code (`commandFailure` in the ARB), inline where it was sent, never in a
    dialog. While the link is not live (or is the read-only bridge) the controls are disabled and a line says why.
34. **Step-up (plan 3.8, first version):** `StepUp` in `core/security`: `local_auth` on iOS and Android (biometric or
    the device's PIN; Android's activity is a `FlutterFragmentActivity`, `USE_BIOMETRIC` in the manifest, iOS's
    `NSFaceIDUsageDescription`); elsewhere (the web, Linux, a phone without a lock) a sheet that shows the exact action
    and asks for Confirm. It is asked before Allow of a `high` risk and before every key or answer into a blocked
    agent's dialog; cancelled, nothing is sent and the block says so. Cancel never asks. Attested by the app (the box
    trusts `step_up=1`); the app lock of 3.8 is still to come.
35. **Speak (screen 02, first version)** is the `record` package's PCM stream (`AudioEncoder.pcm16bits`, 16 kHz,
    mono) on iOS, Android, the web (an AudioWorklet that resamples) and Linux (parecord, which the desktop needs
    installed). The app makes the WAV itself (a 44-byte RIFF header); a platform that gives another rate or more
    channels says so (`setOnConfigChanged`) and `Pcm16Converter` averages the channels and resamples with a box filter.
    Hold to record, release to send, slide left 72 pt to discard (no hands-free lock yet); a press under 0.4 s is a tap
    ("Hold Speak to talk"); 60 s at most, then it sends. The microphone is asked for on the first hold (checked without
    asking first, so a granted one never prompts); refused, the line says how to allow it. While held, screen 02's
    panel sits above the dock (the target, the level as 13 bars, not drawn under reduced motion, the time); then one
    line says sent, nothing heard, nobody listening, busy, the bus down or no voice service. Without `voice.box_stt`
    Speak is dimmed and a tap says why. A screen reader's tap starts and its next tap sends.
36. **The sysop's summaries** reach the screens as `TabSummary` (domain): a tile gains a two-line note (the first
    sentence, else the agent's message), a Sessions row's second line becomes it; `waiting` is amber, `failed` red,
    `review` the accent; stale (written before `state_since` while working) is dimmed, with "before your last request"
    on rows and the Lens. The conversation's folded sysop lines are made in the app (`summaryNotesProvider`) when a
    summary with attention arrives, once per `at`; the summaries present at the first read of a box are its starting
    point, not news. A tap on a line points at the agent. The demo box gives Auth Retry Fix a stale summary, keeps the
    example's two (their times moved to just after each state change) and sums up the tests when they pass.
37. **The Lens** gains the summary on top (age and cause, Refresh when the box has `summaries`), then the agent's
    dialog when it is blocked (screen 07: keys 1, 2, 3, y, n, Enter, Esc and an answer in words sent as
    `<words>{Enter}`, `send` mode input) or a line to run (mode run, no step-up), then the redacted screen in mono on
    the well, read every 2 s with `?since=` (120 lines) only while the Lens is the route in front and the app is in the
    foreground (`screenProvider`, polled by the widget's route and lifecycle), newest lines in view. Its dock asks the
    sysop with the agent as the hint.

38. **A tap opens, a long press points (2026-11-30, the owner's review; supersedes the tap/double tap of 2.2 and 36).**
    A tap on a rail tile, a Sessions row (agents and shells) or a sysop line about an agent opens its Lens at once; a long
    press opens its quick actions (`agents/presentation/agent_actions.dart`): "Point the sysop at it" first ("Stop pointing
    at it" when it is), then "Open its Lens". Screen readers: the tap opens (hint "Open"), "Point at" is a custom action,
    the long press the menu. Inside the Lens the dock already asks about that agent. With a chip in the capsule its
    placeholder is short ("Tell it…"; "Steer…" while a goal runs) so it is never cut.
39. **The SwarmBox cube is the identity.** `SbSwarmCube` (swarmbox_ui `brand/`) ports the site's hero (`site/main.js`): the
    favicon's eight polygons sampled on its 32 grid every 0.5 unit, the pixels fly in, the four agents last, then the cube
    floats and they bob; a pointer or finger (`Listener`, and `MouseRegion` hover) pushes pixels within 5 units. It steps at a
    fixed 60 Hz from a `Ticker`, which `TickerMode` mutes on a hidden route; after 12 s untouched the float fades out and
    the ticker stops (no frame, no battery, and `pumpAndSettle` settles); a touch wakes it. Reduced motion or
    `animate: false`: assembled and still. `SbCubeMark` draws the eight polygons as vectors for small sizes. The logo's
    colours are `SbBrand` constants, theme-independent. Used on Connect (240, 144 while the form is open, the word mark
    "SwarmBox" sans 30 · 700 and one line), on "Reaching devbox…" (160), and as 04's head mark. The web build has the
    site's `favicon.svg`, PNG icons rendered from it, and `theme-color` #11111b.
40. **Screen 04's head** is the cube, the **box's name** as the title (mono 15/20 · 700, as every screen's title), and under
    it what the sysop does (`sysop working`, `sysop waits`, …) · DEMO · the link · `allow?`; a tap opens the diagnostics.
    The gear opens Settings, the bell Activity, both 44 square. The bell's badge is the **Needs-you count**
    (`SysopHome.needsYouCount`: held actions, open questions, agents blocked or whose fresh summary says waiting or failed),
    the same list Activity shows. The rail's tiles are sized so two and 40 % of the third show (152 on a 390 phone), a
    deliberate peek; "all" is a 44 high target.
41. **Every screen opened from the sysop shares one head** (`ScreenHead`: Back, mono 15/20 · 700, what it holds in mono 11),
    and lists use the design's set styles (`SetHead`, `SetGroup`, `SetRow` in `common/presentation/set_list.dart`).
42. **The Lens (06/07) puts the screen first among the facts:** hero, facts, the summary (stale on a line of its own, never
    wrapped into the prose; Refresh 44 high), then the redacted screen, 45 % of the phone's height (at least 280, at most
    55 %; 280 while blocked so the dialog is reached sooner), mono 12/17, newest at the bottom; right under it the input,
    as a terminal's prompt (`›`, the line, an arrow to send) with **Keys**: the keys in two even rows (`1 2 3 y n`,
    `↑ ↓ Enter Esc`, `LensKeyGrid`), open by themselves when the summary says the agent waits for an answer, folded
    otherwise. A blocked agent's dialog block replaces the input and uses the same grid, open. "THE SYSOP HERE · 2 TODAY"
    carries today's count; the footer row that repeated it is gone.
43. **Activity (09)** is made from 04's state (`activityProvider`): NEEDS YOU (the held action with Allow and Cancel and the
    open question, the same blocks as home; then the agents that need you, each opening its Lens), TODAY (the goals asked
    today, newest first: text, origin and target, state, time; read only), THE SYSOP (its sentence and autonomy; opens
    Settings). With nothing needing you and nothing asked today it says so, under the cube. Automations and notes come
    with their waves.
44. **Settings (10):** THIS BOX (name, address, Connection with its state → diagnostics), APPEARANCE (Mocha | Latte, a
    segmented control, `SbSegmented`), SYSOP AUTONOMY (the level and what it means, read only: it is changed on the box),
    THIS DEVICE (the name it gave itself, its device id, when it paired, **Forget this box**), ABOUT (app, box API, box).
    Forget asks first, then `KnownBoxesNotifier.forget` removes the pairing, its key and its Access refresh token here and
    the app returns to Connect; the box keeps the device listed until it is removed there. The demo and the Studio view
    have nothing to forget and say so. `KnownBox` now keeps `device_name` (absent in older records).
45. **The working dot breathes down to 55 %**, not the design's 30 %, so it never reads as gone (Latte above all).
46. **Connect's fine print** is two composed lines; the command is joined by non-breaking spaces so it never breaks. The
    device-name field says "This phone's name" on iOS and Android, "This device's name" elsewhere.
47. **No pairing code anywhere (m-v1 1.8, D-n amended 2026-12-02):** Connect asks for the address and the phone's name,
    and pairs; the code field, `PairFailure.codeNeeded` and the fine print about `swarmbox mobile pair` are gone. This
    supersedes the code parts of 25 and 31. A box older than 1.8 that still answers `code_needed` gets a refusal that
    says to update the box.

## Try it

```sh
cd mobile
sh scripts/check.sh                           # everything CI checks
cd app
flutter build web --no-web-resources-cdn      # serve build/web on 127.0.0.1; add ?theme=latte
flutter build apk --debug                     # build/app/outputs/flutter-apk/app-debug.apk
sh ../scripts/dev-web.sh                      # hot reload on :9898, /phone.html in a phone frame
```
