#!/bin/sh
# real.sh AGENT [ONLY]       the conformance suite of one agent
# real.sh endurance [ONLY]   the engine killed, many at once, long conversations, nobody signed in
# Both run in a world of its own (mktemp: HOME, state, run folder), with the real program found on PATH
# (CHAT_BIN_DIR: a folder with it), a scripted model and no login. Nothing of the box it runs in is read or written.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../.." && pwd)
agent=$1
w=$(mktemp -d "${TMPDIR:-/tmp}/swarmbox-test-chat.XXXXXX")
pids=""
finish() {
    for p in $pids; do kill "$p" 2>/dev/null || :; done
    # the agents outlive the engine: end what this world still holds
    for f in "$w"/state/swarmbox/chat/c*/log.jsonl; do
        [ -e "$f" ] || continue
        p=$(sed -n 's/.*"d":"start".*"holder":\([0-9]*\).*/\1/p' "$f" | tail -n 1)
        if [ -n "$p" ] && grep -q "$w" "/proc/$p/cmdline" 2>/dev/null; then kill "$p"; fi
    done
    if [ "${KEEP:-0}" = 1 ]; then echo "kept: $w"; else sleep 1; rm -rf "$w"; fi
}
trap finish EXIT
trap 'exit 130' INT TERM
mkdir -p "$w/home/.claude" "$w/home/.gemini/antigravity-cli" "$w/home/.local/bin" "$w/run" "$w/lab" "$w/tmp"
for b in claude agy; do
    p=$(readlink -f "${CHAT_BIN_DIR:-$HOME/.local/bin}/$b") || continue
    ln -s "$p" "$w/home/.local/bin/$b"
done
printf '#!/bin/sh\nexec python3 "%s" "$@"\n' "$root/container/scripts/swarmbox-agents.py" > "$w/home/.local/bin/swarmbox-agents"
chmod 755 "$w/home/.local/bin/swarmbox-agents"
printf '{"mcpServers":{}}\n' > "$w/home/.claude/mcp-servers.json" # what the box's own set-up writes
printf '{}\n' > "$w/home/.claude/swarmbox-settings.json"
printf '{"modelProvider":"gemini"}\n' > "$w/home/.gemini/antigravity-cli/settings.json"
node "$here/models.mjs" "$w" & pids="$pids $!"
until [ -s "$w/ports.json" ]; do sleep 0.05; done
port() { sed "s/.*\"$1\":\([0-9]*\).*/\1/" "$w/ports.json"; }
in_world() {
    env -i PATH="$w/home/.local/bin:$PATH" HOME="$w/home" TMPDIR="$w/tmp" TERM=xterm LANG=C.UTF-8 XDG_STATE_HOME="$w/state" SB_RUN_DIR="$w/run" \
        ANTHROPIC_BASE_URL="http://127.0.0.1:$(port claude)" ANTHROPIC_AUTH_TOKEN=not-a-real-token CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 DISABLE_AUTOUPDATER=1 \
        GEMINI_API_KEY=not-a-real-key GOOGLE_GEMINI_BASE_URL="http://127.0.0.1:$(port gemini)" AGY_CLI_DISABLE_AUTO_UPDATE=1 \
        ${SWARMBOX_TEST_CHAT_TRIM_BYTES:+SWARMBOX_TEST_CHAT_TRIM_BYTES="$SWARMBOX_TEST_CHAT_TRIM_BYTES"} CHAT_STATE="$w/state/swarmbox/chat" "$@"
}
main=$root/container/web/herdr/chat/main.mjs
rc=0
if [ "$agent" = endurance ]; then
    in_world node "$here/endurance.mjs" "$main" "$w/lab" ${2:+"$2"} || rc=$?
    exit $rc
fi
in_world node "$main" > "$w/engine.log" 2>&1 & pids="$pids $!"
until [ -S "$w/run/chat/engine.sock" ]; do sleep 0.05; kill -0 $! 2>/dev/null || { cat "$w/engine.log"; exit 1; }; done
in_world node "$here/conformance.mjs" "$agent" "$w/run/chat/engine.sock" "$w/lab" ${2:+"$2"} || rc=$?
grep -v listening "$w/engine.log" || :
exit $rc
