#!/bin/sh
# Regenerates every generated file of the workspace, from any folder: sh scripts/gen.sh
#
#   the app's strings (gen-l10n, app/l10n.yaml); the contract's examples embedded in swarmbox_fake; the box's sprites
#   and the design's icons in swarmbox_ui; in each member that uses build_runner, its models (freezed and
#   json_serializable, the member's build.yaml). Then it formats them like the rest of the code, so they are committed
#   as they are generated. scripts/check.sh runs it and fails when a committed file was stale.
set -eu

mobile=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$mobile"

(cd app && flutter gen-l10n)
dart scripts/embed_examples.dart
dart scripts/embed_sprites.dart
dart scripts/embed_icons.dart
for m in app packages/*; do
  grep -q '^  build_runner:' "$m/pubspec.yaml" 2>/dev/null || continue
  (cd "$m" && dart run build_runner build)
done
sh scripts/generated.sh | xargs dart format >/dev/null
