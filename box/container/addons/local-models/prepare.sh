#!/bin/bash
# Local-models prepare.sh: run by `swarmbox-addon prepare` at every box start (serve step 7) and after an install, under `timeout -k 2`.
#
# 1. Like the voice and sysop addons, it makes the library of the image (next to this script) the one in use: when lib differs from the
#    installed copy it is replaced by a fresh one (copy beside it, then two renames). The engine and the models are not touched.
# 2. It writes the endpoint file <SB_RUN_DIR>/local-llm.json (swarmbox-models endpoint), before OpenCode's prepare.sh runs (the addons are
#    prepared in the order of their names), so OpenCode gets the local provider with no setting.
# 3. It starts the service detached (`setsid nohup swarmbox-models serve --log &`), away from this script's streams; nothing is loaded
#    until a request needs it. Idempotent: a running service (status -q) is left alone, and two at once end with one (it takes a flock).
# Exit 0, or 1 with a line on stderr when the library could not be refreshed or the service did not answer within 5 s (see serve.log).
set -u
here=${SWARMBOX_ADDON_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
real=$(swarmbox-addon where local-models swarmbox-models 2>/dev/null) || exit 0   # not installed: nothing to do
prefix=${real%/bin/swarmbox-models}
[ "$prefix" != "$real" ] && [ -d "$prefix" ] || { echo "local-models prepare: cannot place the install of $real" >&2; exit 1; }
rc=0
d=lib
if [ -d "$here/$d" ] && ! { [ -d "$prefix/$d" ] && diff -rq -x __pycache__ "$here/$d" "$prefix/$d" > /dev/null 2>&1; }; then
    new=$prefix/.$d.new.$$
    old=$prefix/.$d.old.$$
    rm -rf "$new"
    if cp -R "$here/$d" "$new" && find "$new" -name __pycache__ -prune -exec rm -rf {} + \
        && { [ ! -d "$prefix/$d" ] || mv "$prefix/$d" "$old"; } && mv "$new" "$prefix/$d"; then
        rm -rf "$old"
        echo "local-models prepare: refreshed $d from the image" >&2
    else
        rm -rf "$new"
        [ -d "$prefix/$d" ] || { [ ! -d "$old" ] || mv "$old" "$prefix/$d"; }
        echo "local-models prepare: could not refresh $d in $prefix" >&2
        rc=1
    fi
fi
bin=$prefix/bin/swarmbox-models
run=${SB_RUN_DIR:-/tmp/swarmbox}
mkdir -p "$run"
if json=$("$bin" endpoint 2> /dev/null); then
    printf '%s\n' "$json" > "$run/.local-llm.json.$$" && mv -f "$run/.local-llm.json.$$" "$run/local-llm.json"
else
    echo "local-models prepare: no endpoint file and no service: a setting is refused (run: swarmbox-models status)" >&2
    exit 1   # the service would refuse the same setting
fi
"$bin" status -q > /dev/null 2>&1 && exit "$rc"   # a service runs already
setsid nohup "$bin" serve --log < /dev/null > /dev/null 2>&1 &
n=0
until "$bin" status -q > /dev/null 2>&1; do
    n=$((n + 1))
    if [ "$n" -gt 50 ]; then
        echo "local-models prepare: the service did not come up (see serve.log in the state folder, local-models/)" >&2
        exit 1
    fi
    sleep 0.1
done
exit "$rc"
