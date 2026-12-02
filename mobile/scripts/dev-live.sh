#!/bin/sh
# The web app against this box for real, before the box's image has /m/v1: the gateway of this checkout reads the live
# box (its agents, the sysop, the repositories) READ-ONLY beside the running Studio, and the app's web build pairs with
# it through the dev proxy, published as a preview (<N>.<domain>, behind the box's login).
#
#   sh scripts/dev-live.sh [PORT]          (from mobile/, inside the box; PORT 9898 by default)
#   SB_DEV_LIVE_BUILD=0 sh scripts/dev-live.sh    to keep the last `flutter build web`
#   SB_DEV_LIVE_SYSOP=1 sh scripts/dev-live.sh    the live box's sysop for real: goals, answers, approvals, summaries
#
# Then open the address it prints, "Connect to a box", type that same address (<N>.<domain>, no code: the dev proxy
# stands in for the Access login, plan D-n). Ctrl-C stops everything.
#
# Never a second writer of the live box: the gateway's herdr-core client refuses every command (only hello, the event
# subscription, terminal.list and terminal.get pass), the bus and the sysop commands are /bin/true and /bin/false (no
# duplicated tab events for the auto-namer), its config (pins) is a copy, and its mobile state (paired devices) is its
# own, in a temporary folder that goes with it. The phone's commands are refused anyway (read_only until wave 4).
# SB_DEV_LIVE_SYSOP=1 lets the sysop commands through to the live box's one sysop (as the Studio sends them): the gateway
# calls swarmbox-sysop only for a request, never by itself, so nothing is doubled; terminal commands stay refused.
set -eu

port=${1:-9898}
mobile=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
repo=$(dirname "$mobile")
herdr="$repo/box/container/web/herdr"
modules=/usr/local/share/swarmbox/herdr-web/node_modules
[ -d "$modules/ws" ] || { echo "dev-live: no $modules: run it inside a SwarmBox box" >&2; exit 1; }
command -v swarmbox-preview >/dev/null 2>&1 || { echo "dev-live: no swarmbox-preview in this box" >&2; exit 1; }
if ss -ltnH "sport = :$port" 2>/dev/null | grep -q .; then
  echo "dev-live: port $port is in use in the box (ss -ltnp shows by whom)" >&2
  exit 1
fi

# A short path: herdr-core's socket paths are limited, and the folder goes on exit.
dir=$(mktemp -d "${TMPDIR:-/tmp}/sbm-live.XXXXXX")
pids=
cleanup() {
  for p in $pids; do kill "$p" 2>/dev/null || true; done
  rm -rf "$dir"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

mkdir -p "$dir/web" "$dir/config" "$dir/state"
for f in "$herdr"/*.mjs; do ln -s "$f" "$dir/web/"; done
ln -s "$modules" "$dir/web/node_modules"
[ -d "${XDG_CONFIG_HOME:-$HOME/.config}/swarmbox" ] && cp -r "${XDG_CONFIG_HOME:-$HOME/.config}/swarmbox" "$dir/config/"
cat >"$dir/web/run.mjs" <<'EOF'
import fs from 'node:fs';
import { createGateway } from './server.mjs';
import { createMobileSide } from './routes-mobile.mjs';
import { createMobileStore } from './mobile-store.mjs';
import { HerdrClient } from './hc-client.mjs';

const READS = new Set(['hello', 'events.subscribe', 'terminal.list', 'terminal.get']);
class ReadOnlyHc extends HerdrClient {
  call(method, params) {
    if (READS.has(method)) return super.call(method, params);
    console.log(`dev-live: refused ${method} (read-only)`);
    return Promise.resolve({});
  }
}
const hc = new ReadOnlyHc();
const store = createMobileStore({ dir: process.env.DEV_LIVE_MOBILE });
const gw = createGateway({ hc, mobile: createMobileSide({ store, version: 'checkout' }), previewRegistry: '/nonexistent' });
await hc.start();
gw.server.listen(0, '127.0.0.1', () => {
  fs.writeFileSync(process.env.DEV_LIVE_PORT_FILE, String(gw.server.address().port));
  console.log(`dev-live: the checkout's gateway on 127.0.0.1:${gw.server.address().port}, read-only`);
});
EOF

sysop=/bin/false
if [ "${SB_DEV_LIVE_SYSOP:-0}" = 1 ]; then
  sysop=$(command -v swarmbox-sysop) || { echo "dev-live: SB_DEV_LIVE_SYSOP=1 but no swarmbox-sysop in this box" >&2; exit 1; }
  echo "dev-live: the live sysop for real (SB_DEV_LIVE_SYSOP=1): the app's goals and approvals act on this box"
fi

# The live box's herdr-core and state, without this terminal's scope; everything that would write, elsewhere.
env -u HC_SCOPE -u HC_TERMINAL_ID -u HC_TERMINAL_SOCKET \
  XDG_CONFIG_HOME="$dir/config" \
  SWARMBOX_TEST_BUS_BIN=/bin/true SWARMBOX_TEST_SYSOP_BIN="$sysop" SWARMBOX_TEST_WORKTREE_BIN=/bin/false \
  DEV_LIVE_MOBILE="$dir/state/swarmbox/mobile" DEV_LIVE_PORT_FILE="$dir/gateway.port" \
  node --preserve-symlinks --preserve-symlinks-main "$dir/web/run.mjs" &
pids="$pids $!"
i=0
until [ -s "$dir/gateway.port" ]; do
  i=$((i + 1))
  [ "$i" -lt 100 ] || { echo "dev-live: the gateway did not start" >&2; exit 1; }
  sleep 0.1
done

if [ "${SB_DEV_LIVE_BUILD:-1}" != 0 ] || [ ! -f "$mobile/app/build/web/index.html" ]; then
  (cd "$mobile/app" && flutter build web --no-web-resources-cdn)
fi

node "$mobile/scripts/dev-studio.mjs" --host 127.0.0.1 --port "$port" --box "http://127.0.0.1:$(cat "$dir/gateway.port")" \
  --mobile "env XDG_STATE_HOME=$dir/state python3 $repo/box/container/scripts/swarmbox-mobile.py" &
pids="$pids $!"
swarmbox-preview "$port" --name app >/dev/null
url=$(swarmbox-preview url "$port")
echo
address=${url#*://}
echo "dev-live: open ${url}phone.html, tap Connect to a box, and type ${address%/}"
echo "dev-live: Ctrl-C stops it (the preview stays registered: swarmbox-preview rm $port)"
wait
