#!/bin/sh
# Everything the app's CI checks, from any folder: sh scripts/check.sh   (run before a commit to mobile/)
#
#   the lockfile is respected, the generated code (strings, models) is up to date, the code is formatted, the dependency rules of
#   02-project-structure.md hold (scripts/check_imports.dart), and every member of the workspace analyzes clean (infos
#   too) and passes its tests.
set -eu

mobile=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$mobile"
members="app packages/swarmbox_client packages/swarmbox_fake packages/swarmbox_protocol packages/swarmbox_testing packages/swarmbox_ui"

step() { printf '\n== %s\n' "$*"; }
fail() { echo "check: $*" >&2; exit 1; }

command -v flutter >/dev/null 2>&1 || fail "no flutter here; run it from mobile/ (its stack loads by itself), see swarmbox-stack doctor"

# The generated files as they are now, before anything regenerates them (with generate: true, pub get does too).
snapshot() { sh scripts/generated.sh | while read -r f; do printf '%s\n' "$f"; cat "$f"; done | cksum; }
before=$(snapshot)

step "dependencies (the workspace, as pubspec.lock says)"
flutter pub get --enforce-lockfile

step "generated code (strings, models) matches its sources"
sh scripts/gen.sh
[ "$before" = "$(snapshot)" ] || fail "a generated file was stale or missing: scripts/gen.sh has rewritten it; review and commit it"

step "format (page width 120, analysis_options.yaml)"
dart format --output=none --set-exit-if-changed app/lib app/test packages scripts

step "dependency rules"
dart scripts/check_imports.dart

step "analyze"
dart analyze --fatal-infos scripts
for m in $members; do (cd "$m" && flutter analyze --fatal-infos); done

step "tests (in UTC: goldens show times, and CI runs in UTC)"
for m in $members; do [ -d "$m/test" ] || continue; (cd "$m" && TZ=UTC flutter test); done

printf '\ncheck: all good\n'
