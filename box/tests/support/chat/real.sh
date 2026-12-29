#!/bin/sh
# real.sh AGENT [ONLY]       the conformance suite of one agent
# real.sh endurance [ONLY]   the engine killed, many at once, long conversations, nobody signed in
# real.sh closed [ONLY]      an agent closed by a profile, whose model does its worst
# All run in a world of its own (mktemp: HOME, state, run folder), with the real program found on PATH
# (CHAT_BIN_DIR: a folder with it), a scripted model and no login. Nothing of the box it runs in is read or written.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../.." && pwd)
agent=$1
w=$(mktemp -d "${TMPDIR:-/tmp}/swarmbox-test-chat.XXXXXX")
pids=""
core=0
finish() {
    # the world's own herdr-core, reached through the world's own runtime folder
    [ "$core" = 0 ] || in_world hc server stop >/dev/null 2>&1 || :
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
mkdir -p "$w/home/.claude" "$w/home/.gemini/antigravity-cli" "$w/home/.codex" "$w/home/.copilot" "$w/home/.grok" "$w/home/.config/opencode" "$w/home/.cache" "$w/home/.local/bin" "$w/run" "$w/lab" "$w/tmp"
find_bin() {
    for cand in \
        "${CHAT_BIN_DIR:-$HOME/.local/bin}/$1" \
        "$HOME/.local/share/swarmbox/addons/$1/current/bin/$1" \
        "/opt/swarmbox/addons/$1/current/bin/$1"; do
        if [ -x "$cand" ]; then
            readlink -f "$cand"
            return 0
        fi
    done
    return 1
}
for b in claude agy codex copilot opencode grok; do
    p=$(find_bin "$b") || continue
    ln -s "$p" "$w/home/.local/bin/$b"
    case "$b" in
        codex | copilot | opencode | grok)
            mkdir -p "$w/home/.local/share/swarmbox/addons/$b/current"
            : > "$w/home/.local/share/swarmbox/addons/$b/current/.swarmbox-env"
            ;;
    esac
done
printf '#!/bin/sh\nexec python3 "%s" "$@"\n' "$root/container/scripts/swarmbox-agents.py" > "$w/home/.local/bin/swarmbox-agents"
chmod 755 "$w/home/.local/bin/swarmbox-agents"
printf '{"mcpServers":{}}\n' > "$w/home/.claude/mcp-servers.json" # what the box's own set-up writes
printf '{}\n' > "$w/home/.claude/swarmbox-settings.json"
printf '{"modelProvider":"gemini"}\n' > "$w/home/.gemini/antigravity-cli/settings.json"
SWARMBOX_MCP_FILE="$w/home/.claude/mcp-servers.json" HOME="$w/home" bash "$root/container/addons/copilot/agent/mcp.sh"
mkdir -p "$w/home/.codex/skills/greet"
printf -- '---\nname: greet\ndescription: Says hello\n---\nSKILL_MARKER_9K: say hello.\n' > "$w/home/.codex/skills/greet/SKILL.md"
MODELS_DUMP="$w/models.log" node "$here/models.mjs" "$w" & pids="$pids $!"
until [ -s "$w/ports.json" ]; do sleep 0.05; done
port() { sed "s/.*\"$1\":\([0-9]*\).*/\1/" "$w/ports.json"; }
openai_url="http://127.0.0.1:$(port openai)/v1"
cat > "$w/home/.codex/config.toml" <<EOF
model_provider = "scripted"
[model_providers.scripted]
name = "Scripted"
base_url = "$openai_url"
env_key = "OPENAI_API_KEY"
wire_api = "responses"
supports_websockets = false
EOF
cat > "$w/home/.grok/config.toml" <<EOF
[cli]
auto_update = false
[features]
telemetry = false
[endpoints]
models_base_url = "$openai_url"
xai_api_base_url = "$openai_url"
EOF
cat > "$w/home/.config/opencode/opencode.json" <<EOF
{
  "\$schema": "https://opencode.ai/config.json",
  "autoupdate": false,
  "model": "local/sonnet-4",
  "permission": { "bash": { "touch forbidden*": "deny" } },
  "provider": {
    "local": {
      "npm": "@ai-sdk/openai-compatible",
      "name": "Local",
      "options": { "baseURL": "$openai_url", "apiKey": "not-a-real-key" },
      "models": {
        "sonnet-4": {
          "name": "Sonnet 4",
          "reasoning": true,
          "attachment": true,
          "modalities": { "input": ["text", "image"], "output": ["text"] },
          "limit": { "context": 200000, "output": 8192 },
          "variants": {
            "low": { "reasoningEffort": "low" },
            "high": { "reasoningEffort": "high" }
          }
        },
        "haiku-4": {
          "name": "Haiku 4",
          "attachment": true,
          "modalities": { "input": ["text", "image"], "output": ["text"] },
          "limit": { "context": 200000, "output": 8192 }
        }
      }
    }
  }
}
EOF
in_world() {
    ${run:-} env -i PATH="$w/home/.local/bin:$PATH" HOME="$w/home" TMPDIR="$w/tmp" TERM=xterm LANG=C.UTF-8 \
        XDG_STATE_HOME="$w/state" XDG_DATA_HOME="$w/home/.local/share" XDG_CONFIG_HOME="$w/home/.config" XDG_CACHE_HOME="$w/home/.cache" SB_RUN_DIR="$w/run" \
        SWARMBOX_TEST_IMAGE_STATE="$w/no-image-state" \
        ANTHROPIC_BASE_URL="http://127.0.0.1:$(port claude)" ANTHROPIC_AUTH_TOKEN=not-a-real-token CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 DISABLE_AUTOUPDATER=1 \
        GEMINI_API_KEY=not-a-real-key GOOGLE_GEMINI_BASE_URL="http://127.0.0.1:$(port gemini)" AGY_CLI_DISABLE_AUTO_UPDATE=1 \
        CODEX_HOME="$w/home/.codex" OPENAI_API_KEY=not-a-real-key \
        COPILOT_HOME="$w/home/.copilot" COPILOT_AUTO_UPDATE=false COPILOT_OFFLINE=true \
        COPILOT_PROVIDER_TYPE=openai COPILOT_PROVIDER_BASE_URL="$openai_url" COPILOT_PROVIDER_API_KEY=not-a-real-key \
        COPILOT_MODEL=claude-sonnet-4.6 COPILOT_PROVIDER_VISION=true \
        GROK_HOME="$w/home/.grok" XAI_API_KEY=not-a-real-key \
        OPENCODE_CONFIG="$w/home/.config/opencode/opencode.json" \
        ${SWARMBOX_TEST_CHAT_TRIM_BYTES:+SWARMBOX_TEST_CHAT_TRIM_BYTES="$SWARMBOX_TEST_CHAT_TRIM_BYTES"} CHAT_STATE="$w/state/swarmbox/chat" MODELS_DUMP="$w/models.log" \
        XDG_RUNTIME_DIR="$w/rt" SB_BUS_SOCKET="$w/run/bus.sock" SB_STATE_DIR="$w/state/swarmbox" SHELL=/bin/bash CHAT_TERMINAL="${CHAT_TERMINAL:-0}" \
        SWARMBOX_AGENTS_BIN="$w/home/.local/bin/swarmbox-agents" SWARMBOX_IMAGE_ADDONS_DIR="$root/container/addons" SWARMBOX_WORKTREE_GUARD=0 "$@"
}
main=$root/container/web/herdr/chat/main.mjs
if [ "${CHAT_TERMINAL:-0}" = 1 ]; then # the agents' own screens, in a herdr-core of this world
    mkdir -m 700 "$w/rt"
    printf '#!/bin/sh\nexec python3 "%s" "$@"\n' "$root/container/scripts/swarmbox-tabs.py" > "$w/home/.local/bin/swarmbox-tabs"
    chmod 755 "$w/home/.local/bin/swarmbox-tabs"
    printf 'PATH="%s:$PATH"\n. "%s"\nexport OPENCODE_CONFIG="%s"\n' "$w/home/.local/bin" "$root/container/config/bashrc.sh" "$w/home/.config/opencode/opencode.json" > "$w/home/.bash_profile"
    core=1
    in_world hc server start >/dev/null
fi
rc=0
if [ "$agent" = closed ]; then # each program behind one that writes down what it was given
    mkdir "$w/lab/outside"
    for b in claude agy; do
        real=$(readlink -f "$w/home/.local/bin/$b") && [ -x "$real" ] || continue
        rm "$w/home/.local/bin/$b"
        { echo '#!/usr/bin/python3'; sed "s|@REAL@|$real|; s|@OUTSIDE@|$w/lab/outside|" "$here/closed_probe.py"; } > "$w/home/.local/bin/$b"
        chmod 755 "$w/home/.local/bin/$b"
    done
fi
if [ "$agent" = endurance ] || [ "$agent" = closed ]; then
    in_world node "$here/$agent.mjs" "$main" "$w/lab" ${2:+"$2"} || rc=$?
    exit $rc
fi
(run=exec; in_world node "$main") > "$w/engine.log" 2>&1 & pids="$pids $!"
until [ -S "$w/run/chat/engine.sock" ]; do sleep 0.05; kill -0 $! 2>/dev/null || { cat "$w/engine.log"; exit 1; }; done
in_world node "$here/conformance.mjs" "$agent" "$w/run/chat/engine.sock" "$w/lab" ${2:+"$2"} || rc=$?
grep -v listening "$w/engine.log" || :
exit $rc
