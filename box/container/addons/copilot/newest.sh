#!/bin/bash
# Whether a newer GitHub Copilot CLI is out (swarmbox-addon refresh, docs/addons-design.md "Who brings a new version"). Prints one line, the
# version installed under $ADDON_PREFIX and the newest one npm's registry tags latest; any failure (offline) exits non-zero, and nothing
# happens. The package is the one install.sh installs (its PACKAGE line). npm's cache is a scratch folder: the box's one is not touched.
set -euo pipefail

: "${ADDON_PREFIX:?ADDON_PREFIX is not set}"
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
package=$(sed -n 's/^PACKAGE="\([^"]*\)"$/\1/p' "$here/install.sh" | head -n 1)
[ -n "$package" ] || { echo "copilot newest: no PACKAGE line in install.sh" >&2; exit 1; }

installed=$(node -e 'console.log(require(process.argv[1]).version)' "$ADDON_PREFIX/lib/node_modules/$package/package.json")
unset NPM_CONFIG_CACHE
export npm_config_cache=${TMPDIR:-/tmp}/npm npm_config_update_notifier=false
newest=$(npm view "$package@latest" version)
echo "$installed $newest"
