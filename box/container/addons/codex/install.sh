#!/bin/bash
# OpenAI Codex CLI installer: npm under --prefix. The package `@openai/codex` is a small Node launcher with the native program of the platform
# as an optional dependency (npm installs only the one of this machine: measured with 0.172.0, @openai/codex-linux-x64).
# Called by `swarmbox-addon install codex` with ADDON_PREFIX, ADDON_VERSION and ADDON_ARCH. Writes only below $ADDON_PREFIX (npm's cache is
# a scratch folder, removed at the end). Progress goes to stderr only: stdout belongs to the addon being run.
set -euo pipefail

PACKAGE="@openai/codex"

: "${ADDON_PREFIX:?ADDON_PREFIX is not set}"
: "${ADDON_VERSION:=latest}"

# The install runs in a scratch environment, removed on exit, so nothing is written outside the prefix (a postinstall may run the program).
# npm's cache is in it too: the box's shared cache (NPM_CONFIG_CACHE, /opt/npm-cache) is neither read nor cleaned.
scratch=$(mktemp -d "${TMPDIR:-/tmp}/codex-install.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
export npm_config_devdir=$scratch/gyp XDG_DATA_HOME=$scratch/data XDG_STATE_HOME=$scratch/state XDG_CONFIG_HOME=$scratch/config XDG_CACHE_HOME=$scratch/cache
unset NPM_CONFIG_CACHE   # npm reads both spellings; only the lower-case one below may name the cache
export npm_config_cache=$scratch/npm
export CODEX_HOME=$scratch/codex-home

# The host's addon cache (PREFETCH=verified, docs/addons-design.md "The addon cache"): with ADDON_FETCH npm's cache is that folder's npm/,
# the install goes to the throwaway prefix swarmbox-addon gives, and nothing else happens; with ADDON_CACHE a copy of its npm/ is the
# scratch cache and npm installs the version it holds --offline (npm checks every package against the registry's integrity on read).
spec="$PACKAGE@$ADDON_VERSION"
offline=()
if [ -n "${ADDON_FETCH:-}" ]; then
    export npm_config_cache=$ADDON_FETCH/npm
elif [ -n "${ADDON_CACHE:-}" ]; then
    rm -rf "$npm_config_cache"
    cp -R "$ADDON_CACHE/npm" "$npm_config_cache"
    spec="$PACKAGE@$(cat "$ADDON_CACHE/version")"
    offline=(--offline)
fi

echo "codex: installing $spec${offline[*]:+ from the addon cache}" >&2
npm install -g ${offline[@]+"${offline[@]}"} --prefix "$ADDON_PREFIX" "$spec" >&2

if [ -n "${ADDON_FETCH:-}" ]; then
    node -e 'console.log(require(process.argv[1]).version)' "$ADDON_PREFIX/lib/node_modules/$PACKAGE/package.json" > "$ADDON_FETCH/version"
    rm -rf "$ADDON_FETCH/npm/_logs" "$ADDON_FETCH/npm/_update-notifier-last-checked"
    echo "codex: fetched $PACKAGE@$(cat "$ADDON_FETCH/version")" >&2
    exit 0
fi

if ! "$ADDON_PREFIX/bin/codex" --version >/dev/null 2>&1; then
    echo "codex: the installed program does not run (codex --version failed)" >&2
    exit 1
fi
echo "codex: installed $("$ADDON_PREFIX/bin/codex" --version 2>/dev/null | head -n 1)" >&2
