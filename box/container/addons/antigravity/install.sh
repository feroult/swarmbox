#!/bin/bash
# Antigravity CLI installer: the vendor's own release manifest and download, verified with the SHA-512 of that manifest. It does NOT run the
# vendor's install.sh, because that script ends with `agy install`, which edits the shell's startup files (SwarmBox owns those).
# Called by `swarmbox-addon install antigravity` with ADDON_PREFIX, ADDON_VERSION and ADDON_ARCH; runs as the agent user with HOME the workspace.
#
# Like claude, this is an UPDATE=self installer: the program lives in ~/.local/bin/agy (the place the vendor installer uses too) and updates itself.
# $ADDON_PREFIX only holds SwarmBox's record of the install. The binary inside the tarball is named `antigravity`; it is installed as `agy`.
# The program keeps its login and data in ~/.gemini/antigravity-cli and ~/.gemini/config (measured with 1.5.13): the folder Gemini CLI uses too.
# Progress goes to stderr only: stdout belongs to the addon being run.
#
# The host's addon cache (PREFETCH=verified, docs/addons-design.md "The addon cache"): with ADDON_FETCH it downloads and verifies the
# manifest and the release into that folder and installs nothing; with ADDON_CACHE it takes both from there instead of the vendor, and
# checks the release against the SHA-512 of the manifest the same way.
set -euo pipefail

: "${ADDON_PREFIX:?ADDON_PREFIX is not set}"
: "${ADDON_VERSION:=latest}"
: "${ADDON_ARCH:=}"

BASE="https://antigravity-cli-auto-updater-974169037036.us-central1.run.app"

arch=$ADDON_ARCH
if [ -z "$arch" ]; then
    case "$(uname -m)" in
        x86_64 | amd64) arch=amd64 ;;
        arm64 | aarch64) arch=arm64 ;;
        *) echo "antigravity: unsupported architecture: $(uname -m)" >&2; exit 1 ;;
    esac
fi
case "$arch" in amd64 | arm64) ;; *) echo "antigravity: unsupported architecture: $arch" >&2; exit 1 ;; esac

# a pinned version is not offered by the vendor (the manifest is always the newest); say so instead of installing another one
if [ "$ADDON_VERSION" != "latest" ]; then
    echo "antigravity: the vendor publishes only the newest release; version $ADDON_VERSION cannot be installed" >&2
    exit 1
fi

platform="linux_$arch"
if [ -f /lib/libc.musl-x86_64.so.1 ] || [ -f /lib/libc.musl-aarch64.so.1 ] || ldd /bin/ls 2>&1 | grep -q musl; then
    platform="${platform}_musl"
fi

scratch=$(mktemp -d "${TMPDIR:-/tmp}/antigravity-install.XXXXXX")
tmpbin=""   # the copy beside ~/.local/bin/agy, removed here too if the rename never happens
trap 'rm -rf "$scratch"; [ -z "$tmpbin" ] || rm -f "$tmpbin"' EXIT

cache=${ADDON_CACHE:-}
if [ -n "$cache" ]; then
    echo "antigravity: reading the release manifest from the addon cache" >&2
    manifest=$(cat "$cache/manifest.json")
else
    echo "antigravity: reading the release manifest ($platform)" >&2
    manifest=$(curl -fsSL --retry 3 --retry-delay 2 "$BASE/manifests/$platform.json") || {
        echo "antigravity: could not download the release manifest from the vendor (curl exit $?)" >&2
        exit 1
    }
fi
field() { printf '%s\n' "$manifest" | sed -n 's/.*"'"$1"'"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1; }
version=$(field version)
url=$(field url)
sha512=$(field sha512)
if [ -z "$url" ] || [ -z "$sha512" ]; then
    echo "antigravity: the release manifest has no url or sha512" >&2
    exit 1
fi
case "$url" in https://*) ;; *) echo "antigravity: the release url is not https: $url" >&2; exit 1 ;; esac

if [ -n "$cache" ]; then
    cp "$cache/payload" "$scratch/payload"
else
    echo "antigravity: downloading ${version:-the newest release}" >&2
    curl -fsSL --retry 3 --retry-delay 2 -o "$scratch/payload" "$url" || {
        echo "antigravity: could not download the release from $url (curl exit $?)" >&2
        exit 1
    }
fi
actual=$(sha512sum "$scratch/payload" | cut -d' ' -f1)
# a hex digest is the same in either case
if [ "${actual,,}" != "${sha512,,}" ]; then
    echo "antigravity: the download does not match the SHA-512 of the manifest: nothing installed" >&2
    exit 1
fi

if [ -n "${ADDON_FETCH:-}" ]; then
    [ -n "$version" ] || { echo "antigravity: the release manifest names no version" >&2; exit 1; }
    printf '%s\n' "$manifest" > "$ADDON_FETCH/manifest.json"
    cp "$scratch/payload" "$ADDON_FETCH/payload"
    printf '%s\n' "$version" > "$ADDON_FETCH/version"
    echo "antigravity: fetched $version" >&2
    exit 0
fi

case "$url" in
    *.tar.gz*)
        # the member may be stored as `antigravity` or `./antigravity`, depending on how the archive was made
        member=$(tar -tzf "$scratch/payload" 2>/dev/null | grep -xE '(\./)?antigravity' | head -n 1 || true)
        if [ -z "$member" ]; then
            echo "antigravity: the download has no antigravity program" >&2
            exit 1
        fi
        tar -xzf "$scratch/payload" -C "$scratch" "$member"
        bin=$scratch/antigravity
        ;;
    *) bin=$scratch/payload ;;
esac

mkdir -p "$HOME/.local/bin"
chmod 755 "$bin"
# a copy next to the target, then a rename: a running agy is never overwritten in place
tmpbin="$HOME/.local/bin/.agy.$$"
cp "$bin" "$tmpbin"
mv -f "$tmpbin" "$HOME/.local/bin/agy"
tmpbin=""

launcher="$HOME/.local/bin/agy"
if [ ! -x "$launcher" ]; then
    echo "antigravity: the install finished but $launcher is missing" >&2
    exit 1
fi

mkdir -p "$ADDON_PREFIX"
# the check runs with a scratch HOME: the program creates its folders in HOME the first time it runs
reported=$(HOME="$scratch/home" "$launcher" --version 2>/dev/null | head -n 1 || true)
printf 'requested=%s\nreported=%s\narch=%s\n' "$ADDON_VERSION" "$reported" "$arch" > "$ADDON_PREFIX/installed"
echo "antigravity: installed agy ${reported:-$version}" >&2
