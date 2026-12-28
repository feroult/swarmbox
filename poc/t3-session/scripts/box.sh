#!/bin/sh
# The disposable test box of the PoC: this checkout's image, Claude Code only, no credentials passed in.
#   sh box.sh up      start it (the image: sh box/dev/dev-build.sh --tag swarmbox-test-img-t3poc)
#   sh box.sh down    remove the container and its workspace, by exact name
set -eu
NAME=swarmbox-test-t3poc
IMAGE=swarmbox-test-img-t3poc
STATE=${TMPDIR:-/tmp}/$NAME.state
case ${1:-} in
  up)
    WS=$(mktemp -d "${TMPDIR:-/tmp}/$NAME-ws.XXXXXX")
    PORT=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
    printf 'WS=%s\nWEB_PORT=%s\n' "$WS" "$PORT" >"$STATE"
    podman run -d --name "$NAME" --userns=keep-id:uid=1000,gid=1000 --pids-limit=16384 \
      -v "$WS:/home/agent" --tmpfs /tmp/swarmbox -p "127.0.0.1:$PORT:7681" \
      -e SWARMBOX_NAME=t3-poc -e SWARMBOX_WEB=1 -e SWARMBOX_YOLO=1 -e SWARMBOX_WITH=claude \
      -e SWARMBOX_TEST_NO_NESTED=1 --label swarmbox.test=1 "$IMAGE" >/dev/null
    cat "$STATE" ;;
  down)
    podman rm -f "$NAME" >/dev/null 2>&1 || true
    if [ -f "$STATE" ]; then
      . "$STATE"
      case $WS in */$NAME-ws.*) podman unshare rm -rf "$WS" ;; esac
      rm -f "$STATE"
    fi ;;
  *) echo "usage: box.sh up|down" >&2; exit 64 ;;
esac
