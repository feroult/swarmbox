#!/bin/sh
# A whole test box from this checkout, for the app: the image built from the working tree, run in nested Podman with the
# sysop, the voice addon and Claude Code, and the web app pairing with it through the dev proxy, both published as
# previews (port<N>.<domain>, behind the box's login). Nothing of the live box is touched: its own container and
# workspace, named swarmbox-test-mobile*. No nested Podman or stacks inside it (not needed by the app).
#
#   sh scripts/dev-box.sh up [--build] [APP_PORT]    (from mobile/, inside a box; APP_PORT 9898 by default)
#   sh scripts/dev-box.sh down                       removes the container, its volumes and its workspace
#
# `up` prints the app's address: open it, Connect to a box, type that same address (no code: the dev proxy stands in for
# the Access login). The test box's Studio is published too. Claude Code there signs in with the token of this box's
# sysop (read from its process, passed by name, never printed). --build rebuilds the image first (one heavy job: run
# nothing else heavy meanwhile). The sysop's autonomy is confirm-risky (SB_DEV_BOX_AUTONOMY), so the app's approvals
# have something to decide.
set -eu

NAME=swarmbox-test-mobile
IMAGE=swarmbox-test-img-mobile
STATE=${TMPDIR:-/tmp}/$NAME.state
mobile=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
repo=$(dirname "$mobile")

down() {
  podman rm -f "$NAME" >/dev/null 2>&1 || true
  if [ -f "$STATE" ]; then
    # shellcheck disable=SC1090
    . "$STATE"
    [ -n "${WS:-}" ] && [ -d "$WS" ] && podman unshare rm -rf "$WS"
    [ -n "${APP_PID:-}" ] && kill "$APP_PID" 2>/dev/null || true
    [ -n "${APP_PORT:-}" ] && swarmbox-preview rm "$APP_PORT" >/dev/null 2>&1 || true
    [ -n "${WEB_PORT:-}" ] && swarmbox-preview rm "$WEB_PORT" >/dev/null 2>&1 || true
    rm -f "$STATE"
  fi
  echo "dev-box: down"
}

free_port() {
  python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()'
}

up() {
  build=0
  app_port=9898
  for a in "$@"; do
    case $a in
      --build) build=1 ;;
      *[!0-9]*) echo "dev-box: unknown option $a" >&2; exit 64 ;;
      *) app_port=$a ;;
    esac
  done
  if ss -ltnH "sport = :$app_port" 2>/dev/null | grep -q .; then
    echo "dev-box: port $app_port is in use in the box" >&2
    exit 1
  fi
  if [ "$build" = 1 ] || ! podman image exists "$IMAGE"; then
    sh "$repo/box/dev/dev-build.sh" --tag "$IMAGE" >/dev/null
  fi
  down >/dev/null

  sysop=
  for p in /proc/[0-9]*; do
    case $(tr '\0' ' ' <"$p/cmdline" 2>/dev/null) in
      *swarmbox_sysop\ serve*) sysop=${p#/proc/}; break ;;
    esac
  done
  [ -n "$sysop" ] || { echo "dev-box: no sysop running in this box to lend its Claude login" >&2; exit 1; }
  CLAUDE_CODE_OAUTH_TOKEN=$(tr '\0' '\n' <"/proc/$sysop/environ" | sed -n 's/^CLAUDE_CODE_OAUTH_TOKEN=//p')
  export CLAUDE_CODE_OAUTH_TOKEN

  ws=$(mktemp -d "${TMPDIR:-/tmp}/$NAME-ws.XXXXXX")
  web_port=$(free_port)
  echo "WS=$ws" >"$STATE"
  echo "WEB_PORT=$web_port" >>"$STATE"
  podman run -d --name "$NAME" --userns=keep-id:uid=1000,gid=1000 --pids-limit=16384 \
    -v "$ws:/home/agent" --tmpfs /tmp/swarmbox \
    -p "127.0.0.1:$web_port:7681" \
    -e CLAUDE_CODE_OAUTH_TOKEN -e SWARMBOX_NAME=mobile-test -e SWARMBOX_WEB=1 -e SWARMBOX_YOLO=1 \
    -e SWARMBOX_WITH=claude,sysop,voice -e "SWARMBOX_VOICE_LANGUAGE=${SWARMBOX_VOICE_LANGUAGE:-en}" \
    -e "SWARMBOX_SYSOP_AUTONOMY=${SB_DEV_BOX_AUTONOMY:-confirm-risky}" \
    -e SWARMBOX_TEST_NO_NESTED=1 --label swarmbox.test=1 \
    "$IMAGE" >/dev/null
  printf 'dev-box: waiting for the test box (addons install on the first start)'
  i=0
  until curl -sf -o /dev/null "http://127.0.0.1:$web_port/"; do
    i=$((i + 1))
    [ "$i" -lt 600 ] || { echo; echo "dev-box: the test box's web did not come up: podman logs $NAME" >&2; exit 1; }
    printf .
    sleep 2
  done
  echo

  (cd "$mobile/app" && flutter build web --no-web-resources-cdn >/dev/null)
  nohup node "$mobile/scripts/dev-studio.mjs" --host 127.0.0.1 --port "$app_port" --box "http://127.0.0.1:$web_port" \
    --mobile "podman exec -i $NAME swarmbox-mobile" >"${TMPDIR:-/tmp}/$NAME-app.log" 2>&1 &
  echo "APP_PID=$!" >>"$STATE"
  echo "APP_PORT=$app_port" >>"$STATE"
  swarmbox-preview "$app_port" --name app >/dev/null
  swarmbox-preview "$web_port" --name test-box >/dev/null
  app=$(swarmbox-preview url "$app_port")
  host=${app#*://}
  echo "dev-box: the app      ${app}phone.html  (Connect to a box, type ${host%/})"
  echo "dev-box: its Studio   $(swarmbox-preview url "$web_port")"
  echo "dev-box: a shell      podman exec -it $NAME bash"
  echo "dev-box: stop it      sh scripts/dev-box.sh down"
}

case ${1:-} in
  up) shift; up "$@" ;;
  down) down ;;
  *) echo "usage: sh scripts/dev-box.sh up [--build] [APP_PORT] | down" >&2; exit 64 ;;
esac
