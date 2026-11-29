# 07 · CI/CD, versioning and distribution

## Flavors and configuration

| Flavor | Bundle / application id | Use |
|---|---|---|
| `dev` | `….swarmbox.dev` | local development, cleartext to loopback allowed, protocol inspector, fake server shortcut |
| `beta` | `….swarmbox.beta` | TestFlight and Play internal / closed testing |
| `prod` | `….swarmbox` | stores and signed APK |

Configuration through `--dart-define-from-file=config/<flavor>.json` (no secrets in it: there are none to ship). Native flavors via
Android `productFlavors` and iOS schemes / xcconfig. The bundle id prefix is decided by the project owner (a reverse domain they control).

## Versioning and compatibility with the box

- The app has its own semantic version (`mobile/app/pubspec.yaml`), independent of the box's `container/host/VERSION`; the build number
  is the CI run number.
- **Protocol version**: the app declares `supportedApi: [min, max]`. The box reports its `api` in `GET /api/health` (architecture track,
  README). Below `min` → `incompatible` with "update the box" (`swarmbox update`); above `max` → works with the tolerant reader and shows
  "update the app" softly.
- A user-visible box change that alters the protocol carries a `changelog.d/` fragment as usual; the app has its own
  `mobile/CHANGELOG.md` for store notes.

## CI (GitHub Actions)

Added to `.github/workflows/` as `mobile.yml`, path-filtered on `mobile/**` and `container/web/herdr/**`:

| Job | Runner | Steps |
|---|---|---|
| `analyze` | ubuntu | FVM Flutter, `dart format --set-exit-if-changed`, `flutter analyze`, `custom_lint`, import rules, generated files up to date |
| `test` | ubuntu | `dart test` (pure packages), `flutter test --coverage` (widget + goldens), coverage report |
| `tokens` | ubuntu | export the box themes, regenerate tokens, `git diff --exit-code` |
| `contract` | ubuntu | build the Web Studio test image, run it as `swarmbox-test-mobile-contract` on `127.0.0.1:<random>`, run contract tests, remove it by exact name |
| `build-android` | ubuntu | `flutter build appbundle --flavor beta` + split APKs, size report |
| `build-ios` | macos | `flutter build ipa --flavor beta --no-codesign` on PRs; signed only on release |
| `security` | ubuntu | `osv-scanner` on `pubspec.lock`, licence check of dependencies, no `INTERNET`-unrelated permissions added without review (manifest diff check) |
| `integration` | nightly; Android emulator (ubuntu, KVM) and iOS simulator (macos) | `patrol test` against `FakeBoxServer` |

Golden files are generated and compared on Linux only; macOS developers update them through a CI job (`/update-goldens` label) to avoid
font-rendering drift.

## CD (release)

Triggered by a tag `mobile-v<semver>`:

1. Re-run the full CI, plus integration tests.
2. **fastlane** lanes:
   - iOS: `match` (certificates and profiles in a private encrypted git repo or an S3 bucket the owner controls), `build_app`,
     `upload_to_testflight`; promotion to the App Store is a manual lane after the beta period.
   - Android: upload key in GitHub encrypted secrets, Play App Signing on; `supply` to the internal track; promotion internal → closed →
     production with staged rollout (10 % → 50 % → 100 %) after Play vitals are checked.
3. Signed universal and split APKs attached to a GitHub Release, with SHA-256 sums and a provenance attestation
   (`actions/attest-build-provenance`), matching how the box's own release is verified.
4. Release notes from `mobile/CHANGELOG.md`, translated (en, pt-BR) for the stores.

Secrets used by CD live only in GitHub environments with required reviewers (`mobile-release`); PR builds never see them.

## Distribution

| Channel | Notes |
|---|---|
| App Store / TestFlight | App Review needs a reviewer access path: a **demo mode** in the app backed by the in-app scripted `FakeBoxServer` scenarios (clearly labelled), since reviewers cannot pair a box |
| Google Play | same demo mode; Data safety form: no data collected (crash reports only if the user configures their own DSN) |
| GitHub Releases APK | for people who avoid Play; in-app "new version" notice only if the user enables an update check (it is a network call) |
| F-Droid (optional, phase 4) | possible because there is no Google dependency; reproducible build required; Sentry compiled out |

Store review risks and how they are handled are in the roadmap's risk register (08): the app is a remote shell client, which both stores
accept (SSH and terminal apps exist), as long as it does not download and execute code itself.
