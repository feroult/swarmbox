#!/bin/sh
# Everything the app's CI checks, from any folder: sh scripts/check.sh   (run before a commit to mobile/)
#
#   the lockfile is respected, the generated code (strings, models) is up to date, the code is formatted, the dependency rules of
#   02-project-structure.md hold (scripts/check_imports.dart), and every member of the workspace analyzes clean (infos
#   too) and passes its tests. With SB_SHOTS=1 it also plays the screenshot walks (run it before a merge).
set -eu

mobile=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$mobile"
members="app packages/swarmbox_client packages/swarmbox_fake packages/swarmbox_protocol packages/swarmbox_terminal packages/swarmbox_testing packages/swarmbox_ui"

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

step "screenshot step files (scripts/shots.mjs --lint)"
command -v node >/dev/null 2>&1 || fail "no node here to lint the screenshot steps"
node scripts/shots.mjs --lint scripts/shots/*.json

step "dependency rules"
dart scripts/check_imports.dart

step "analyze"
dart analyze --fatal-infos scripts
for m in $members; do (cd "$m" && flutter analyze --fatal-infos); done

# One member's tests, in UTC. A file that failed to load only because its flutter_tester could not reach the runner is run
# once more, when that is the run's only failure: a program that probes every listening port of the machine (the box's
# Previews looks for dev servers, which a `flutter test` in a repository looks like) can hit the runner's socket while a
# test process connects to it ("Invalid WebSocket upgrade request"). Any other failure fails the check at once.
member_tests() {
  log=$(mktemp "${TMPDIR:-/tmp}/swarmbox-check.XXXXXX")
  # The run's own exit status says how it went, kept in a file (a pipe's status is tee's): the summary line is not to be read,
  # since it depends on the reporter (`All tests passed!` in a terminal, `🎉 977 tests passed.` with GitHub Actions' reporter).
  { TZ=UTC flutter test 2>&1; echo $? >"$log.status"; } | tee "$log"
  status=$(cat "$log.status")
  rm -f "$log.status"
  if [ "$status" = 0 ]; then
    rm -f "$log"
    return 0
  fi
  # how many failed: `-2: Some tests failed.` in a terminal, `959 tests passed, 2 failed.` with GitHub Actions' reporter
  failed=$(grep -o -- '-[0-9][0-9]*: Some tests failed' "$log" | tail -1 | sed 's/^-\([0-9]*\):.*/\1/')
  [ -n "$failed" ] || failed=$(grep -o -- 'tests\{0,1\} passed, [0-9][0-9]* failed' "$log" | tail -1 | sed 's/.* \([0-9]*\) failed/\1/')
  unloaded=$(sed -n 's/^ *Failed to load "\([^"]*\)": Unable to connect to flutter_tester process.*/\1/p' "$log" | sort -u)
  rm -f "$log"
  count=$(printf '%s\n' "$unloaded" | grep -c .) || true
  if [ -z "$failed" ] || [ "$count" -eq 0 ] || [ "$count" -ne "$failed" ]; then return 1; fi
  printf '\ncheck: %s file(s) could not reach the test runner (a port probe); running them again\n' "$count"
  # shellcheck disable=SC2086 # one path per word: the test files have no spaces
  TZ=UTC flutter test $unloaded
}

step "tests (in UTC: goldens show times, and CI runs in UTC)"
for m in $members; do [ -d "$m/test" ] || continue; (cd "$m" && member_tests) || fail "the tests of $m failed"; done

# SB_SHOTS=1: also both screenshot walks, `walk` and states.json, on a fresh web build (scripts/shots/README.md).
if [ "${SB_SHOTS:-}" = 1 ]; then step "screenshot walks (SB_SHOTS=1)"; { sh scripts/shots.sh --build walk && sh scripts/shots.sh scripts/shots/states.json; } || fail "a screenshot walk failed"; fi

printf '\ncheck: all good\n'
