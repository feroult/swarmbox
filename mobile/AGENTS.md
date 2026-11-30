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
