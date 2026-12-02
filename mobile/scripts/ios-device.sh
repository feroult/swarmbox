#!/bin/sh
# The app on your iPhone, from a Mac with this checkout: checks the tools, builds a release build, installs it on the
# iPhone connected by cable (or on the same Wi-Fi, once paired in Xcode) and opens it. Idempotent: run it again after a
# git pull, or every 7 days with a free Apple ID (its builds expire).
#
#   sh scripts/ios-device.sh [--demo] [--device UDID]       (from mobile/, on the Mac)
#
#   --demo        the demo box in memory (SB_DEMO), no box needed
#   --device      which iPhone, when more than one is connected (the ids: flutter devices)
#
#   SB_IOS_TEAM=XXXXXXXXXX       the Apple team to sign with (default: the one of your Apple Development certificate)
#   SB_IOS_BUNDLE_ID=dev.x.y     another bundle id, if the free account refuses dev.swarmbox.app (nothing is committed)
#
# Once, by hand: Xcode from the App Store, signed in to your Apple ID (Xcode → Settings → Accounts); on the iPhone,
# Settings → Privacy & Security → Developer Mode on. The project files are never changed: the signing goes to the build
# as FLUTTER_XCODE_* settings.
set -eu

demo=0
device=
while [ $# -gt 0 ]; do
  case $1 in
    --demo) demo=1; shift ;;
    --device) [ $# -ge 2 ] || { echo "ios-device: --device needs a value" >&2; exit 64; }; device=$2; shift 2 ;;
    -h|--help) sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "ios-device: unknown option $1 (see --help)" >&2; exit 64 ;;
  esac
done

mobile=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
step() { printf '\n== %s\n' "$*"; }
fail() { echo "ios-device: $*" >&2; exit 1; }

[ "$(uname -s)" = Darwin ] || fail "this is for a Mac (an iOS build needs Xcode)"

step "Xcode"
xcode-select -p >/dev/null 2>&1 && xcodebuild -version >/dev/null 2>&1 \
  || fail "no Xcode: install it from the App Store, then: sudo xcode-select -s /Applications/Xcode.app"
xcodebuild -version | head -1
if ! xcodebuild -checkFirstLaunchStatus >/dev/null 2>&1; then
  echo "Xcode's first launch is not done: running it (asks for your password)"
  sudo xcodebuild -runFirstLaunch
fi
if ! xcodebuild -showsdks 2>/dev/null | grep -q iphoneos; then
  echo "the iOS platform is missing: downloading it"
  xcodebuild -downloadPlatform iOS
fi

step "Flutter and CocoaPods"
command -v flutter >/dev/null 2>&1 || fail "no flutter: brew install --cask flutter (the version of devenv.nix, 3.50)"
flutter --version | head -1
if ! command -v pod >/dev/null 2>&1; then
  command -v brew >/dev/null 2>&1 || fail "no CocoaPods and no Homebrew: install one (https://brew.sh), then brew install cocoapods"
  brew install cocoapods
fi
command -v python3 >/dev/null 2>&1 || fail "no python3 (Xcode's command line tools bring it: xcode-select --install)"

step "the iPhone"
if [ -z "$device" ]; then
  devices=$(flutter devices --machine 2>/dev/null | python3 -c '
import json, sys
for d in json.load(sys.stdin):
    if d.get("targetPlatform") == "ios" and not d.get("emulator"):
        print(d["id"] + "\t" + d.get("name", ""))
')
  [ -n "$devices" ] || fail "no iPhone: connect it by cable, unlock it, tap Trust, turn on Developer Mode, and try again"
  [ "$(printf '%s\n' "$devices" | wc -l)" -eq 1 ] \
    || fail "more than one iPhone; choose with --device:
$devices"
  device=$(printf '%s' "$devices" | cut -f1)
  echo "$devices"
else
  echo "$device"
fi

step "signing"
team=${SB_IOS_TEAM:-}
if [ -z "$team" ]; then
  team=$(security find-certificate -c "Apple Development" -p 2>/dev/null \
    | openssl x509 -noout -subject 2>/dev/null | sed -n 's/.*OU *= *\([A-Z0-9]\{10\}\).*/\1/p' | head -1)
fi
[ -n "$team" ] || fail "no Apple Development certificate: in Xcode → Settings → Accounts, add your Apple ID and
  Manage Certificates → + → Apple Development (or give SB_IOS_TEAM=<team id>)"
bundle=${SB_IOS_BUNDLE_ID:-dev.swarmbox.app}
echo "team $team, bundle id $bundle"
FLUTTER_XCODE_DEVELOPMENT_TEAM=$team
FLUTTER_XCODE_CODE_SIGN_STYLE=Automatic
FLUTTER_XCODE_PRODUCT_BUNDLE_IDENTIFIER=$bundle
export FLUTTER_XCODE_DEVELOPMENT_TEAM FLUTTER_XCODE_CODE_SIGN_STYLE FLUTTER_XCODE_PRODUCT_BUNDLE_IDENTIFIER

step "dependencies"
cd "$mobile"
flutter pub get --enforce-lockfile

step "release build$( [ "$demo" = 1 ] && echo ', demo box')"
cd "$mobile/app"
if [ "$demo" = 1 ]; then
  flutter build ios --release --dart-define=SB_DEMO=true
else
  flutter build ios --release
fi
app="$mobile/app/build/ios/iphoneos/Runner.app"
[ -d "$app" ] || fail "the build left no $app"

step "install on the iPhone"
if ! xcrun devicectl device install app --device "$device" "$app"; then
  fail "the install failed. The first time with a free Apple ID: open app/ios/Runner.xcworkspace in Xcode, choose your
  team in Runner → Signing & Capabilities and run once on the iPhone (that registers it), then run this again"
fi
if ! xcrun devicectl device process launch --device "$device" "$bundle" >/dev/null 2>&1; then
  echo "installed, not opened: unlock the iPhone and open SwarmBox. If iOS says the developer is not trusted:"
  echo "  Settings → General → VPN & Device Management → your Apple ID → Trust"
fi

step "done"
