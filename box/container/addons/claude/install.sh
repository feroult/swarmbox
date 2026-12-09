#!/bin/bash
# Claude Code installer (the vendor's native installer, not npm, so that `claude update` works).
# Called by `swarmbox-addon install claude` with ADDON_PREFIX, ADDON_VERSION and ADDON_ARCH; runs as the agent user with HOME the workspace.
#
# This is the one installer that writes outside $ADDON_PREFIX: an UPDATE=self addon may write the paths of its own installer inside the
# workspace home (~/.local/bin/claude, ~/.local/share/claude, ~/.local/state/claude, ~/.cache/claude). This script itself never writes
# ~/.claude or ~/.claude.json (the user's login and settings), but the vendor installer creates both (measured).
# $ADDON_PREFIX only holds SwarmBox's record of the install.
# The vendor installer verifies its own download; SwarmBox records no checksum for it (design section 11).
# Progress goes to stderr only: stdout belongs to the addon being run.
#
# The host's addon cache (PREFETCH=verified, docs/addons-design.md "The addon cache"). The vendor installer downloads the release
# manifest and the program from DOWNLOAD_BASE, checks the program against the manifest's SHA-256, and runs `<program> install
# [VERSION]`, which sets up ~/.local/bin/claude and asks the vendor for the version (a few KiB; it fails offline). With
# ADDON_FETCH this script does the first two steps itself, into that folder, and installs nothing; with ADDON_CACHE it takes the
# manifest and the program from there, checks the SHA-256 the same way, and runs the third step as the vendor installer does.
set -euo pipefail

DOWNLOAD_BASE="https://downloads.claude.ai/claude-code-releases"

: "${ADDON_PREFIX:?ADDON_PREFIX is not set}"
: "${ADDON_VERSION:=latest}"

# Version "latest" is passed as NO argument; any other value is passed as the one argument.
args=()
if [ "$ADDON_VERSION" != "latest" ]; then
    args=("$ADDON_VERSION")
fi

# platform: the vendor's name of this machine (linux-x64, linux-arm64, with -musl on a musl libc), as its installer computes it
platform() {
    local a=${ADDON_ARCH:-}
    [ -n "$a" ] || case "$(uname -m)" in x86_64 | amd64) a=amd64 ;; arm64 | aarch64) a=arm64 ;; *) a=$(uname -m) ;; esac
    case "$a" in amd64) a=x64 ;; arm64) ;; *) echo "claude: unsupported architecture: $a" >&2; return 1 ;; esac
    if [ -f /lib/libc.musl-x86_64.so.1 ] || [ -f /lib/libc.musl-aarch64.so.1 ] || ldd /bin/ls 2>&1 | grep -q musl; then
        echo "linux-$a-musl"
    else
        echo "linux-$a"
    fi
}
# checksum_of MANIFEST PLATFORM: the SHA-256 the manifest gives the program of PLATFORM (empty when it gives none)
checksum_of() {
    printf '%s' "$1" | tr -d '\n\r\t' \
        | sed -n 's/.*"'"$2"'"[[:space:]]*:[[:space:]]*{[^{}]*"checksum"[[:space:]]*:[[:space:]]*"\([a-f0-9]\{64\}\)".*/\1/p' | head -n 1
}
# verified PROGRAM MANIFEST PLATFORM: the program matches the manifest's SHA-256 for PLATFORM
verified() {
    local want
    want=$(checksum_of "$2" "$3")
    [ -n "$want" ] && [ "$(sha256sum "$1" | cut -d' ' -f1)" = "$want" ]
}

if [ -n "${ADDON_FETCH:-}" ]; then
    plat=$(platform)
    version=$ADDON_VERSION
    if [ "$version" = latest ]; then
        version=$(curl -fsSL --retry 3 --retry-delay 2 "$DOWNLOAD_BASE/latest") || { echo "claude: could not read the newest version (curl exit $?)" >&2; exit 1; }
    fi
    [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+ ]] || { echo "claude: the vendor's newest version is not a version: $version" >&2; exit 1; }
    echo "claude: fetching Claude Code $version ($plat)" >&2
    manifest=$(curl -fsSL --retry 3 --retry-delay 2 "$DOWNLOAD_BASE/$version/manifest.json") || { echo "claude: could not download the release manifest (curl exit $?)" >&2; exit 1; }
    curl -fsSL --retry 3 --retry-delay 2 -o "$ADDON_FETCH/claude" "$DOWNLOAD_BASE/$version/$plat/claude" || { echo "claude: could not download the program (curl exit $?)" >&2; exit 1; }
    verified "$ADDON_FETCH/claude" "$manifest" "$plat" || { echo "claude: the download does not match the SHA-256 of the manifest" >&2; exit 1; }
    printf '%s\n' "$manifest" > "$ADDON_FETCH/manifest.json"
    printf '%s\n' "$version" > "$ADDON_FETCH/version"
    echo "claude: fetched $version" >&2
    exit 0
fi

if [ -n "${ADDON_CACHE:-}" ]; then
    plat=$(platform)
    echo "claude: installing Claude Code $(cat "$ADDON_CACHE/version") from the addon cache" >&2
    scratch=$(mktemp -d "${TMPDIR:-/tmp}/claude-install.XXXXXX")
    trap 'rm -rf "$scratch"' EXIT
    cp "$ADDON_CACHE/claude" "$scratch/claude"
    verified "$scratch/claude" "$(cat "$ADDON_CACHE/manifest.json")" "$plat" || {
        echo "claude: the program in the addon cache does not match the SHA-256 of its manifest" >&2
        exit 1
    }
    chmod 755 "$scratch/claude"
    # Always the cached version as the target, also for latest: `install` with the program's own version copies the program (a few KiB
    # of network, measured with 2.1.340), any other target downloads that one (119 MB for 2.1.339). Claude Code updates itself later.
    # From its own folder, as the vendor installer runs it.
    (cd "$scratch" && exec "$scratch/claude" install "$(cat "$ADDON_CACHE/version")") >&2
else
    echo "claude: installing Claude Code (${ADDON_VERSION}) with the vendor's native installer" >&2
    # The script is read in full before it runs, so a failed download stops here and nothing half-runs.
    script=$(curl -fsSL --retry 3 --retry-delay 2 https://claude.ai/install.sh) || {
        echo "claude: could not download the installer from claude.ai (curl exit $?)" >&2
        exit 1
    }
    printf '%s\n' "$script" | bash -s ${args[@]+"${args[@]}"} >&2
fi

launcher="$HOME/.local/bin/claude"
if [ ! -x "$launcher" ]; then
    echo "claude: the vendor installer finished but $launcher is missing" >&2
    exit 1
fi

mkdir -p "$ADDON_PREFIX"
version=$("$launcher" --version 2>/dev/null | head -n 1 || true)
printf 'requested=%s\nreported=%s\narch=%s\n' "$ADDON_VERSION" "$version" "${ADDON_ARCH:-unknown}" > "$ADDON_PREFIX/installed"
echo "claude: installed ${version:-Claude Code}" >&2
