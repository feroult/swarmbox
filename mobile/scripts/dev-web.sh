#!/bin/sh
# Run the app on the web with hot reload, to open from the host's browser.
#
#   sh scripts/dev-web.sh [PORT] [flutter run options...]
#
# PORT (default 9898, or $SB_DEV_WEB_PORT) must be published by the box: on the host,
# `swarmbox config set PORTS 9898` then `swarmbox reset`. The server listens on 0.0.0.0 inside the
# box so the box's port forwarder reaches it; the host publishes it on its 127.0.0.1 only.
# $SB_DEV_WEB_HOST changes the address (127.0.0.1 for a server only the box can reach).
# /phone.html shows the app in a phone frame (web/phone.html). In the terminal: r hot reload, R restart, q quit.
set -eu

port=${SB_DEV_WEB_PORT:-9898}
case ${1:-} in
  ''|-*) ;;
  *[!0-9]*) echo "dev-web: the port must be a number: $1" >&2; exit 2 ;;
  *) port=$1; shift ;;
esac
host=${SB_DEV_WEB_HOST:-0.0.0.0}

app=$(CDPATH= cd -- "$(dirname -- "$0")/../app" && pwd)
cd "$app"

command -v flutter >/dev/null 2>&1 || {
  echo "dev-web: no flutter here; run it from mobile/ (its stack loads by itself), see swarmbox-stack doctor" >&2
  exit 1
}
if command -v ss >/dev/null 2>&1 && ss -ltnH "sport = :$port" | grep -q .; then
  echo "dev-web: port $port is already in use in the box (ss -ltnp shows by whom)" >&2
  exit 1
fi

echo "dev-web: http://localhost:$port/phone.html in a phone frame, http://localhost:$port the app alone (?theme=latte for Latte)"
# --no-dds: with the Dart Development Service in between, the tool's debug connection fails in the box ("was not upgraded to
# websocket"), and the web-server device then never starts main (the page stays on the loading bar). Hot reload works without it.
exec flutter run -d web-server --web-hostname "$host" --web-port "$port" --no-web-resources-cdn --no-dds "$@"
