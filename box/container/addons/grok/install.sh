#!/bin/bash
# Grok Build installer (xAI's coding agent, command grok): npm under --prefix. The package `@xai-official/grok` has the native program of the
# platform as an optional dependency (`@xai-official/grok-linux-x64`, brotli-compressed); its postinstall decompresses it beside the
# package's entry (bin/grok-native) and points bin/grok at it, so a launch is that one process (measured with 1.0.106).
# Called by `swarmbox-addon install grok` with ADDON_PREFIX, ADDON_VERSION and ADDON_ARCH. Writes only below $ADDON_PREFIX (npm's cache is
# a scratch folder, removed at the end). Progress goes to stderr only: stdout belongs to the addon being run.
#
# It does NOT run the vendor's x.ai/cli/install.sh: that one publishes no checksum (it only checks that the download runs) and edits the
# shell's startup files (SwarmBox owns those). npm checks every package against the registry's integrity.
set -euo pipefail

PACKAGE="@xai-official/grok"

: "${ADDON_PREFIX:?ADDON_PREFIX is not set}"
: "${ADDON_VERSION:=latest}"

# The install runs in a scratch environment, removed on exit, so nothing is written outside the prefix. GROK_HOME above all: the
# postinstall also copies the program (~200 MB) into $GROK_HOME/bin and writes $GROK_HOME/config.toml (`[cli] installer = "npm"`), both
# unused here (the program runs from the prefix). npm's cache is in it too: the box's shared cache (NPM_CONFIG_CACHE, /opt/npm-cache) is
# neither read nor cleaned.
scratch=$(mktemp -d "${TMPDIR:-/tmp}/grok-install.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
export npm_config_devdir=$scratch/gyp XDG_DATA_HOME=$scratch/data XDG_STATE_HOME=$scratch/state XDG_CONFIG_HOME=$scratch/config XDG_CACHE_HOME=$scratch/cache
unset NPM_CONFIG_CACHE   # npm reads both spellings; only the lower-case one below may name the cache
export npm_config_cache=$scratch/npm
export GROK_HOME=$scratch/grok-home
unset GROK_INSTALL_COMPLETIONS GROK_NPM_REGISTRY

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

echo "grok: installing $spec${offline[*]:+ from the addon cache}" >&2
npm install -g ${offline[@]+"${offline[@]}"} --prefix "$ADDON_PREFIX" "$spec" >&2

pkgdir="$ADDON_PREFIX/lib/node_modules/$PACKAGE"
if [ -n "${ADDON_FETCH:-}" ]; then
    node -e 'console.log(require(process.argv[1]).version)' "$pkgdir/package.json" > "$ADDON_FETCH/version"
    rm -rf "$ADDON_FETCH/npm/_logs" "$ADDON_FETCH/npm/_update-notifier-last-checked"
    echo "grok: fetched $PACKAGE@$(cat "$ADDON_FETCH/version")" >&2
    exit 0
fi

# bin/grok must be the native program the postinstall put beside the package's entry. Its other form, the Node launcher, would copy the
# program into ~/.grok/bin of the workspace at the first run, outside the prefix: refuse it rather than install that.
native="$pkgdir/bin/grok-native"
if [ ! -x "$native" ] || [ "$(readlink -f "$ADDON_PREFIX/bin/grok" 2>/dev/null)" != "$(readlink -f "$native")" ]; then
    echo "grok: the package did not put its native program in place (bin/grok is not bin/grok-native): did its postinstall run?" >&2
    exit 1
fi
# the compressed copy it came from (~58 MB) is not used again: only the Node launcher reads it, when grok-native is missing
find "$pkgdir/node_modules/@xai-official" -path '*/bin/grok.br' -type f -delete 2>/dev/null || true

# the check runs with a scratch HOME: the program may create its folders in HOME the first time it runs
# the whole output, then its first line: `| head -n 1` under pipefail fails when head closes the pipe before the second line (SIGPIPE)
reported=$(HOME="$scratch/home" "$ADDON_PREFIX/bin/grok" --version 2>/dev/null) || reported=''   # a program that fails reports nothing
reported=${reported%%$'\n'*}
if [ -z "$reported" ]; then
    echo "grok: the installed program does not run (grok --version failed)" >&2
    exit 1
fi
echo "grok: installed $reported" >&2
