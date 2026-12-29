#!/bin/bash
# T3 Code installer: the release archive of the pinned version, checked against its checksum before it is opened. The npm package `t3` is only a
# launcher that downloads this same archive into ~/.t3 at its first run, outside the prefix.
#
# Called by `swarmbox addon install t3` with ADDON_PREFIX, ADDON_VERSION and ADDON_ARCH. Progress goes to stderr only.
# Result: t3/ (the archive) and bin/t3, which keeps T3's things in the state folder of the box, where the server the box runs has them.
set -euo pipefail

: "${ADDON_PREFIX:?ADDON_PREFIX is not set}"
: "${ADDON_VERSION:?ADDON_VERSION is not set (t3 is pinned)}"
: "${ADDON_ARCH:?ADDON_ARCH is not set}"

# of the version in addon.conf; recorded by hand
T3_VERSION_PINNED=0.1.19-nightly.20261228.6952
SHA256_amd64=6d84245bd424bbcc831c366b0d96bd17972695e7f664d2871038c28c90ddb65b
SHA256_arm64=6f3030bf14b837bfefde843c7e26cee9ca85aa63a9ba5705343eb04571532982

[ "$ADDON_VERSION" = "$T3_VERSION_PINNED" ] || { echo "t3: this installer is pinned to $T3_VERSION_PINNED, not $ADDON_VERSION: update its checksums with the version" >&2; exit 1; }
case "$ADDON_ARCH" in
    amd64) arch=x64 sum=$SHA256_amd64 ;;
    arm64) arch=arm64 sum=$SHA256_arm64 ;;
    *) echo "t3: unsupported architecture '$ADDON_ARCH'" >&2; exit 1 ;;
esac

scratch=$(mktemp -d "${TMPDIR:-/tmp}/t3-install.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
file=t3-$ADDON_VERSION-linux-$arch.tar.gz
echo "t3: downloading $file (about 150 MB)" >&2
curl -fsSL --retry 3 -o "$scratch/t3.tar.gz" "https://github.com/pingdotgg/t3code/releases/download/v$ADDON_VERSION/$file" >&2
got=$(sha256sum "$scratch/t3.tar.gz" | cut -d' ' -f1)
[ "$got" = "$sum" ] || { echo "t3: checksum mismatch for $file: expected $sum, computed $got. Nothing was installed." >&2; exit 1; }
mkdir -p "$ADDON_PREFIX/bin" "$scratch/open"
tar -xzf "$scratch/t3.tar.gz" -C "$scratch/open" --no-same-owner
top=$scratch/open
[ -x "$top/t3" ] || top=$(dirname "$(find "$scratch/open" -maxdepth 2 -name t3 -type f | head -n 1)")
[ -x "$top/t3" ] || { echo "t3: the archive has no program t3" >&2; exit 1; }
rm -rf "$ADDON_PREFIX/t3"
mv "$top" "$ADDON_PREFIX/t3"

cat > "$ADDON_PREFIX/bin/t3" << 'LAUNCHER'
#!/bin/sh
# t3: T3 Code of this box (installed by `swarmbox addon install t3`), with the threads of the server the box runs. T3 updates itself never: the box does.
prefix=$(cd "$(dirname "$0")/.." && pwd -P)
state=${SB_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/swarmbox}
export T3CODE_HOME="${T3CODE_HOME:-$state/t3/home}" T3CODE_TELEMETRY_ENABLED="${T3CODE_TELEMETRY_ENABLED:-false}" T3CODE_DISABLE_AUTO_UPDATE=1
exec "$prefix/t3/t3" "$@"
LAUNCHER
chmod 755 "$ADDON_PREFIX/bin/t3"

reported=$(HOME="$scratch" T3CODE_HOME="$scratch/home" "$ADDON_PREFIX/bin/t3" --version 2>/dev/null) || reported=''
case "$reported" in *"$ADDON_VERSION"*) ;; *) echo "t3: the installed program does not run (t3 --version said '$reported')" >&2; exit 1 ;; esac
echo "t3: installed T3 Code $ADDON_VERSION. \`swarmbox t3 pair\` in the box gives the link that opens it" >&2
