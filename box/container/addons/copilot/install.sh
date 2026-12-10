#!/bin/bash
# GitHub Copilot CLI installer (GitHub's coding agent, command copilot): npm under --prefix. The package `@github/copilot` is a Node
# launcher; the program is the native one of the platform, an optional dependency of the same release (`@github/copilot-linux-x64` or
# `-arm64`, ~250 MB). That program carries its JavaScript package inside it and, at its first run, unpacks it (~360 MB) into
# ${COPILOT_CACHE_HOME:-~/.cache/copilot}/pkg/ of whoever runs it, and runs it from there (measured with 1.0.124).
# So the installer unpacks it once, here, into $ADDON_PREFIX/lib/copilot-dist, and bin/copilot is a launcher of SwarmBox's own that
# runs the native program on that package (COPILOT_CLI_DIST_DIR, the program's own switch for an explicit package): no workspace gets a
# copy, the first start is not slower, and the version that runs is the one installed here, never a newer one its updater downloaded.
# Nothing of the program is changed: its files are run as they come.
# Called by `swarmbox-addon install copilot` with ADDON_PREFIX, ADDON_VERSION and ADDON_ARCH. Writes only below $ADDON_PREFIX (npm's
# cache and the program's first run are in a scratch folder, removed at the end). Progress goes to stderr only: stdout belongs to the
# addon being run.
#
# It does NOT run the vendor's gh.io/copilot-install script: that one checks a checksum it downloads beside the program, and it puts the
# program in ~/.local/bin (SwarmBox owns that). npm checks every package against the registry's integrity.
set -euo pipefail

PACKAGE="@github/copilot"

: "${ADDON_PREFIX:?ADDON_PREFIX is not set}"
: "${ADDON_VERSION:=latest}"

# The install runs in a scratch environment, removed on exit, so nothing is written outside the prefix. npm's cache is in it: the box's
# shared cache (NPM_CONFIG_CACHE, /opt/npm-cache) is neither read nor cleaned.
scratch=$(mktemp -d "${TMPDIR:-/tmp}/copilot-install.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
export npm_config_devdir=$scratch/gyp XDG_DATA_HOME=$scratch/data XDG_STATE_HOME=$scratch/state XDG_CONFIG_HOME=$scratch/config XDG_CACHE_HOME=$scratch/cache
unset NPM_CONFIG_CACHE   # npm reads both spellings; only the lower-case one below may name the cache
export npm_config_cache=$scratch/npm
unset COPILOT_HOME COPILOT_CACHE_HOME COPILOT_CLI_DIST_DIR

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

echo "copilot: installing $spec${offline[*]:+ from the addon cache}" >&2
npm install -g ${offline[@]+"${offline[@]}"} --prefix "$ADDON_PREFIX" "$spec" >&2

pkgdir="$ADDON_PREFIX/lib/node_modules/$PACKAGE"
version=$(node -e 'console.log(require(process.argv[1]).version)' "$pkgdir/package.json")
if [ -n "${ADDON_FETCH:-}" ]; then
    echo "$version" > "$ADDON_FETCH/version"
    rm -rf "$ADDON_FETCH/npm/_logs" "$ADDON_FETCH/npm/_update-notifier-last-checked"
    echo "copilot: fetched $PACKAGE@$version" >&2
    exit 0
fi

# the native program npm chose for this machine: the one the package's launcher would run (@github/copilot-linux-<node's arch>)
arch=$(node -p process.arch)
native="$pkgdir/node_modules/@github/copilot-linux-$arch/copilot"
if [ ! -x "$native" ]; then
    echo "copilot: npm did not install the program of this platform (@github/copilot-linux-$arch)" >&2
    exit 1
fi

# Its first run unpacks the package: into the scratch cache, then moved into the prefix. Only that run's own folder is taken
# (pkg/linux-<arch>/<version>, with its index.js), so a program that unpacks elsewhere or another version fails here, not at a start.
HOME="$scratch/home" COPILOT_CACHE_HOME="$scratch/copilot-cache" COPILOT_AUTO_UPDATE=false "$native" --version > /dev/null 2>&1 || true
unpacked="$scratch/copilot-cache/pkg/linux-$arch/$version"
if [ ! -f "$unpacked/index.js" ]; then
    echo "copilot: the program did not unpack its package where it used to (pkg/linux-$arch/$version): see install.sh" >&2
    exit 1
fi
dist="$ADDON_PREFIX/lib/copilot-dist"
rm -rf "$dist"
mv "$unpacked" "$dist"

# bin/copilot: the launcher. Paths are found from its own place, so a prefix that is moved (swarmbox-addon refresh swaps a new install in)
# still works. The user's own COPILOT_CLI_DIST_DIR or COPILOT_AUTO_UPDATE wins.
rel_native=${native#"$ADDON_PREFIX/"}
rm -f "$ADDON_PREFIX/bin/copilot"
cat > "$ADDON_PREFIX/bin/copilot" <<EOF
#!/bin/sh
# GitHub Copilot CLI, as SwarmBox installed it (container/addons/copilot/install.sh): the native program on the package unpacked beside it.
prefix=\$(dirname "\$(dirname "\$(readlink -f "\$0")")")
COPILOT_CLI_DIST_DIR=\${COPILOT_CLI_DIST_DIR:-\$prefix/lib/copilot-dist}
COPILOT_AUTO_UPDATE=\${COPILOT_AUTO_UPDATE:-false}
export COPILOT_CLI_DIST_DIR COPILOT_AUTO_UPDATE
exec "\$prefix/$rel_native" "\$@"
EOF
chmod 755 "$ADDON_PREFIX/bin/copilot"

# the check runs with a scratch HOME, and fails when the launcher would still unpack the package into it
# the whole output, then its first line: `| head -n 1` under pipefail fails when head closes the pipe before the second line (SIGPIPE)
reported=$(HOME="$scratch/check" "$ADDON_PREFIX/bin/copilot" --version 2>/dev/null) || reported=''   # a program that fails reports nothing
reported=${reported%%$'\n'*}
if [ -z "$reported" ]; then
    echo "copilot: the installed program does not run (copilot --version failed)" >&2
    exit 1
fi
if [ -e "$scratch/check/.cache/copilot/pkg" ]; then
    echo "copilot: the program ignored the unpacked package (COPILOT_CLI_DIST_DIR) and unpacked its own: see install.sh" >&2
    exit 1
fi
echo "copilot: installed $reported" >&2
