#!/bin/sh
# install.sh: install the `swarmbox` command from a GitHub release (the other way is `podman run --rm IMAGE install | sh`).
# `sh install.sh --help` says what it does. SWARMBOX_RELEASE_URL replaces the download folder (tests use file://).
set -eu
# The image repository: the same value as SWARMBOX_DEFAULT_IMAGE_REPO in container/host/DEFAULTS (a test compares them).
REPO='ghcr.io/feroult/swarmbox'
VERSION='' IMAGE='' WITH='' DEFAULT=''
USAGE='usage: sh install.sh [--version X.Y.Z] [--image REF] [--default AGENT] [--with ADDONS]'
fail() { echo "install.sh: $*" >&2; exit 1; }
help() { cat <<EOF
$USAGE

Installs the \`swarmbox\` command from a GitHub release: downloads it, checks it against the release's swarmbox.sha256 and
writes it to ${SWARMBOX_BIN_DIR:-\$HOME/.local/bin}/swarmbox (SWARMBOX_BIN_DIR changes the folder), then runs \`swarmbox setup\`:
it checks Podman (4.3 or newer), fetches the support files and records your choices. It edits no shell startup file, and
running it again changes nothing that is already right.

  --version X.Y.Z   a given release, not the latest       e.g. --version 2.0.0
  --image REF       the box image, not $REPO:VERSION
  --default AGENT   the agent the box starts first, by its addon name
  --with ADDONS     more addons to install, with commas   e.g. --with voice,local-models
  -h, --help        print this help
EOF
}
while [ $# -gt 0 ]; do
    case $1 in -h|--help) help; exit 0 ;; esac
    [ $# -ge 2 ] || fail "$USAGE (--help explains each option)"
    case $1 in
        --version) VERSION=$2 ;;
        --image) IMAGE=$2 ;;
        --default) DEFAULT=$2 ;;
        --with) WITH=$2 ;;
        *) fail "$USAGE (--help explains each option)" ;;
    esac
    shift 2
done
case $VERSION in ''|[0-9]*.[0-9]*.[0-9]*) ;; *) fail "--version must look like 2.0.0" ;; esac
case $VERSION$IMAGE in *[!A-Za-z0-9._/:@-]*) fail "--version or --image has a character that is not allowed" ;; esac
command -v podman > /dev/null 2>&1 || fail "Podman is not installed (https://podman.io/docs/installation)."
command -v curl > /dev/null 2>&1 || fail "curl is not installed."

if [ -n "$VERSION" ]; then URL=https://github.com/${REPO#*/}/releases/download/v$VERSION; else URL=https://github.com/${REPO#*/}/releases/latest/download; fi
URL=${SWARMBOX_RELEASE_URL:-$URL}
BIN=${SWARMBOX_BIN_DIR:-${HOME:?HOME is not set}/.local/bin}
mkdir -p "$BIN"
tmp=$(mktemp "$BIN/.swarmbox.XXXXXX")
trap 'rm -f "$tmp" "$tmp.sha256"' EXIT
curl -fsSL -o "$tmp" "$URL/swarmbox" || fail "cannot download $URL/swarmbox"
curl -fsSL -o "$tmp.sha256" "$URL/swarmbox.sha256" || fail "cannot download $URL/swarmbox.sha256"
want=$(cut -d ' ' -f 1 < "$tmp.sha256")
if command -v sha256sum > /dev/null 2>&1; then got=$(sha256sum < "$tmp" | cut -d ' ' -f 1); else got=$(shasum -a 256 < "$tmp" | cut -d ' ' -f 1); fi
# shellcheck disable=SC2015  # A && B || C is the intent: fail unless both hold
[ -n "$want" ] && [ "$want" = "$got" ] || fail "the checksum of swarmbox does not match $URL/swarmbox.sha256; nothing was installed."
chmod 755 "$tmp"
[ -n "$VERSION" ] || { VERSION=$("$tmp" version 2> /dev/null) || :; case $VERSION in *[!A-Za-z0-9._-]*) VERSION= ;; esac  # it becomes the image tag
    case $VERSION in [0-9]*.[0-9]*.[0-9]*) ;; *) fail "could not read the version of the downloaded swarmbox" ;; esac; }
mv -f "$tmp" "$BIN/swarmbox"
rm -f "$tmp.sha256"
trap - EXIT
exec "$BIN/swarmbox" setup --image "${IMAGE:-${REPO}:$VERSION}" ${DEFAULT:+--default "$DEFAULT"} ${WITH:+--with "$WITH"} < /dev/null
