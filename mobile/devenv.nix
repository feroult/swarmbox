# recipe: Flutter 3.50 with the Android SDK 36 (NDK, CMake), web through the box's Chromium, Linux desktop
{ pkgs, inputs, ... }:
let
  unstable = import inputs.nixpkgs-unstable { system = pkgs.stdenv.system; config.allowUnfree = true; };
in {
  # swarmbox-stack: packages (managed by `swarmbox-stack add/remove`; edit freely outside this block)
  packages = [
    pkgs.xvfb
    pkgs.x11vnc
    pkgs.novnc
    pkgs.openbox
  ];
  # swarmbox-stack: end

  android = {
    enable = true;
    flutter.enable = true;
    flutter.package = unstable.flutterPackages.v3_50;
    # What Flutter 3.50's Gradle build asks for, so Gradle never tries to download into the read-only SDK; 35 for the
    # plugins that still compile against it (jni, under path_provider_android).
    platforms.version = [ "35" "36" ];
    buildTools.version = [ "36.0.0" ];
    ndk.version = [ "28.2.13676358" ];
    cmake.version = [ "3.22.1" ];
    abis = [ "x86_64" ];
    # The emulator and a Google APIs x86_64 image per platform above (several GB); it runs only with /dev/kvm in the box
    # (`swarmbox-stack doctor`). `sh scripts/emulator.sh` starts it and shows its screen in the browser.
    emulator.enable = true;
    systemImages.enable = true;
    systemImageTypes = [ "google_apis" ];
    googleAPIs.enable = false;
    googleTVAddOns.enable = false;
    extras = [ ];
  };

  # `flutter run -d chrome` and web tests use the box's Chromium.
  env.CHROME_EXECUTABLE = "/usr/bin/chromium";

  # SwarmBox sends no telemetry, and the programs of a project it sets up do not either. Flutter's analytics are off for this
  # environment (it would report even on a bot when it detects an AI agent), and Dart's opt-out, a file shared with Flutter in
  # ~/.dart-tool, is written on the first load (`flutter --disable-analytics` leaves that file reporting).
  env.FLUTTER_SUPPRESS_ANALYTICS = "true";
  enterShell = ''
    if ! grep -qs '^reporting=0' "$HOME/.dart-tool/dart-flutter-telemetry.config"; then
      dart --disable-analytics > /dev/null 2>&1 || true
    fi
  '';
}
