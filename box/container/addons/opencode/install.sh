#!/bin/bash
# OpenCode installer: npm under --prefix, then the unused platform builds are removed.
# Called by `swarmbox-addon install opencode` with ADDON_PREFIX, ADDON_VERSION and ADDON_ARCH. Writes only below $ADDON_PREFIX (npm's cache is
# a scratch folder, removed at the end). Progress goes to stderr only: stdout belongs to the addon being run.
#
# THE PACKAGE CHOICE IS THIS ONE VARIABLE. "@opencode/cli" is the 2.x line; "opencode-ai" is a 1.x line. They are
# different release lines: a home written by one fails under the other ("Database is not empty and has no session table"), so do not
# swap them silently. 2.x starts a shared background server per user account (`--standalone`
# avoids it) [unverified here: not exercised under the box's supervisor].
set -euo pipefail

PACKAGE="@opencode/cli"

: "${ADDON_PREFIX:?ADDON_PREFIX is not set}"
: "${ADDON_VERSION:=latest}"
: "${ADDON_ARCH:=}"

# The install runs in a scratch environment, removed on exit, so nothing is written outside the prefix: node-gyp (a native dependency)
# unpacks Node headers into ~/.cache/node-gyp (measured in 4b.7: 2811 files, gemini) and a package's postinstall may run the program
# (measured in 4b.7: opencode wrote ~/.local/share/opencode/log). npm's cache is in the scratch folder too: the box's shared cache
# (NPM_CONFIG_CACHE, /opt/npm-cache) is neither read nor cleaned, and the download goes with the scratch folder.
scratch=$(mktemp -d "${TMPDIR:-/tmp}/opencode-install.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
export npm_config_devdir=$scratch/gyp XDG_DATA_HOME=$scratch/data XDG_STATE_HOME=$scratch/state XDG_CONFIG_HOME=$scratch/config XDG_CACHE_HOME=$scratch/cache
unset NPM_CONFIG_CACHE   # npm reads both spellings; only the lower-case one below may name the cache
export npm_config_cache=$scratch/npm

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

echo "opencode: installing $spec${offline[*]:+ from the addon cache}" >&2
npm install -g ${offline[@]+"${offline[@]}"} --prefix "$ADDON_PREFIX" "$spec" >&2

if [ -n "${ADDON_FETCH:-}" ]; then
    node -e 'console.log(require(process.argv[1]).version)' "$ADDON_PREFIX/lib/node_modules/$PACKAGE/package.json" > "$ADDON_FETCH/version"
    rm -rf "$ADDON_FETCH/npm/_logs" "$ADDON_FETCH/npm/_update-notifier-last-checked"
    echo "opencode: fetched $PACKAGE@$(cat "$ADDON_FETCH/version")" >&2
    exit 0
fi

# The package ships one build per platform and hard-links the right one to bin/opencode.exe. Keep the build(s) that file is linked to and
# remove the others. Never a fixed list of names: the count and the names move with the version and the architecture.
# If no build can be identified as the linked one, NOTHING is removed (safe: the cost is disk, not a broken addon).
pkgdir="$ADDON_PREFIX/lib/node_modules/$PACKAGE"
exe="$pkgdir/bin/opencode.exe"
builds="$pkgdir/node_modules/@opencode"
[ -d "$builds" ] || builds="$pkgdir/node_modules"   # opencode-ai keeps its builds directly under node_modules

archtoken=x64
[ "$ADDON_ARCH" != arm64 ] || archtoken=arm64

if [ -f "$exe" ] && [ -d "$builds" ]; then
    keep=()
    others=()
    for d in "$builds"/*/; do
        [ -d "$d" ] || continue
        d=${d%/}
        if [ -n "$(find "$d" -type f -samefile "$exe" -print -quit 2>/dev/null)" ]; then
            keep+=("$d")
        else
            others+=("$d")
        fi
    done
    if [ "${#keep[@]}" -eq 0 ]; then
        echo "opencode: no platform build is hard-linked to bin/opencode.exe: nothing removed" >&2
    else
        for d in "${others[@]+"${others[@]}"}"; do
            # the current architecture's build is never removed, whatever the link says
            case "${d##*/}" in
                *-linux-"$archtoken") echo "opencode: keeping ${d##*/} (current architecture)" >&2; continue ;;
            esac
            rm -rf "$d"
        done
        echo "opencode: removed the unused platform builds, kept: ${keep[*]##*/}" >&2
    fi
else
    echo "opencode: the package layout is not the expected one (no bin/opencode.exe or no builds folder): nothing removed" >&2
fi

if ! "$ADDON_PREFIX/bin/opencode" --version >/dev/null 2>&1; then
    echo "opencode: the installed program does not run (opencode --version failed)" >&2
    exit 1
fi
echo "opencode: installed $("$ADDON_PREFIX/bin/opencode" --version 2>/dev/null | head -n 1)" >&2
