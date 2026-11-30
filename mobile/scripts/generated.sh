#!/bin/sh
# Lists the generated files of the workspace, one per line (for scripts/gen.sh and scripts/check.sh).
set -eu
mobile=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$mobile"
find app/lib/core/l10n/generated app/lib packages \
  -path '*/.dart_tool' -prune -o -path '*/build' -prune -o \
  -type f \( -name '*.g.dart' -o -name '*.freezed.dart' -o -path 'app/lib/core/l10n/generated/*.dart' \) -print | sort -u
