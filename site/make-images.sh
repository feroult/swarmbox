#!/bin/sh
# Render images/og.png (1200x630 social card) and images/apple-touch-icon.png (180x180) from images/og.html with headless
# Chromium. Run it in this folder after changing images/og.html, and commit the PNGs.
set -eu
cd "$(dirname "$0")/images"
page="file://$PWD/og.html"
profile=$(mktemp -d)
trap 'rm -rf "$profile"' EXIT
shot() {   # shot OUT WIDTH HEIGHT URL
  chromium --headless=new --no-sandbox --disable-gpu --hide-scrollbars --user-data-dir="$profile" \
    --force-device-scale-factor=1 --window-size="$2,$3" --virtual-time-budget=2000 --screenshot="$PWD/$1" "$4" 2>/dev/null
}
shot og.png 1200 630 "$page"
shot apple-touch-icon.png 180 180 "$page#icon"
ls -l og.png apple-touch-icon.png
