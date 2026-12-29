# shellcheck shell=sh
# A whole box for the end-to-end harnesses (tests/e2e/*.sh): this checkout's image in nested Podman, with the logins of the box it runs in.
#
#   . tests/support/e2e_box.sh; e2e_box_up; e2e_in node /repo/box/tests/e2e/x.mjs; e2e_box_down
#
# The logins are copied into a folder of mktemp that is deleted with the box. They are never printed. What renews a login is left out where using it
# would end the login of the box we are in (Codex, Grok). The box is $E2E_BOX, its home $E2E_WS on this side, the repository /repo, read only.
# E2E_OUT=1 gives its web port a port of this side, $E2E_PORT, on 127.0.0.1; E2E_VOICE=1 takes the voice addon along; E2E_OPENCODE_MODEL=opencode/NAME, or
# local/scripted, the model of scripted_model.mjs; E2E_ENV: more variables, NAME=VALUE.
E2E_ROOT=$(cd "$(dirname "$0")/../.." && pwd)
E2E_BOX=${E2E_BOX:-swarmbox-test-e2e-$(od -An -N3 -tx1 /dev/urandom | tr -d ' \n')}
E2E_ADDONS=$HOME/.local/share/swarmbox/addons

e2e_logins() {
    python3 -I - "$HOME" "$E2E_WS" <<'PY'
import json, os, shutil, sys
home, ws = sys.argv[1:]
def put(rel, change=None):
    a, b = os.path.join(home, rel), os.path.join(ws, rel)
    if not os.path.exists(a):
        return
    os.makedirs(os.path.dirname(b), exist_ok=True)
    if change is None:
        shutil.copy(a, b)
    else:
        with open(a) as f:
            o = json.load(f)
        change(o)
        with open(b, "w") as f:
            json.dump(o, f)
    os.chmod(b, 0o600)
put(".codex/auth.json", lambda o: o.get("tokens", {}).update(refresh_token=""))
put(".grok/auth.json", lambda o: [v.update(refresh_token="") for v in o.values() if isinstance(v, dict)])
for rel in (".gemini/oauth_creds.json", ".gemini/google_accounts.json", ".gemini/settings.json", ".gemini/antigravity-cli/antigravity-oauth-token",
            ".gemini/antigravity-cli/settings.json", ".gemini/antigravity-cli/installation_id", ".copilot/config.json"):
    put(rel)
with open(os.path.join(ws, ".claude.json"), "w") as f:
    json.dump({"hasCompletedOnboarding": True, "theme": "dark"}, f)
PY
}

e2e_box_up() {
    : "${E2E_IMAGE:?the image of this checkout: dev/dev-build.sh --tag swarmbox-test-NAME}"
    E2E_WS=$(mktemp -d /tmp/stb-ws.XXXXXX)
    mkdir -p "$E2E_WS/.local/share/swarmbox/addons" "$E2E_WS/.local/share/claude/versions" "$E2E_WS/.local/bin" "$E2E_WS/lab"
    for a in claude codex copilot grok opencode antigravity; do
        [ ! -d "$E2E_ADDONS/$a" ] || cp -a "$E2E_ADDONS/$a" "$E2E_WS/.local/share/swarmbox/addons/"
    done
    c=$(readlink -f "$HOME/.local/bin/claude") && cp "$c" "$E2E_WS/.local/share/claude/versions/" \
        && ln -s "/home/agent/.local/share/claude/versions/$(basename "$c")" "$E2E_WS/.local/bin/claude"
    [ ! -x "$HOME/.local/bin/agy" ] || cp "$HOME/.local/bin/agy" "$E2E_WS/.local/bin/agy"
    e2e_logins
    if [ -n "${E2E_OPENCODE_MODEL:-}" ]; then # another free model, when the one it takes by itself is used up
        mkdir -p "$E2E_WS/.config/opencode" && printf '{"model":"%s"}\n' "$E2E_OPENCODE_MODEL" >"$E2E_WS/.config/opencode/opencode.json"
    fi
    if [ "${E2E_VOICE:-0}" = 1 ]; then
        cp -a --reflink=auto "$E2E_ADDONS/voice" "$E2E_WS/.local/share/swarmbox/addons/"
    fi
    if [ "${E2E_OUT:-0}" = 1 ]; then set -- -p 127.0.0.1::7681; else set -- -e SWARMBOX_TEST_WEB_IFACE=127.0.0.1; fi
    [ "${E2E_OPENCODE_MODEL:-}" != local/scripted ] || set -- "$@" -e LOCAL_LLM_URL=http://127.0.0.1:8099/v1 -e LOCAL_LLM_MODEL=scripted
    for v in ${E2E_ENV:-}; do set -- "$@" -e "$v"; done
    token=$(tr '\0' '\n' < /proc/1/environ | sed -n 's/^CLAUDE_CODE_OAUTH_TOKEN=//p')
    # the name alone: podman takes the value from its own environment, so it is in no command line
    CLAUDE_CODE_OAUTH_TOKEN=$token podman run -d --name "$E2E_BOX" --userns=keep-id:uid=1000,gid=1000 -v "$E2E_WS:/home/agent" -v "$(dirname "$E2E_ROOT"):/repo:ro" \
        --tmpfs /tmp/swarmbox -e CLAUDE_CODE_OAUTH_TOKEN -e SWARMBOX_NAME="$E2E_BOX" -e SWARMBOX_WEB="${E2E_WEB:-0}" \
        "$@" -e SWARMBOX_TEST_NO_NESTED=1 "$E2E_IMAGE" >/dev/null
    unset token
    [ "${E2E_OUT:-0}" != 1 ] || E2E_PORT=$(podman port "$E2E_BOX" 7681/tcp | sed 's/.*://')
    i=0
    until podman exec "$E2E_BOX" test -S /tmp/swarmbox/core/box.sock 2>/dev/null; do
        i=$((i + 1)); [ $i -lt 120 ] || { echo "the box did not start"; podman logs "$E2E_BOX" 2>&1 | tail -30; return 1; }
        sleep 0.5
    done
    e2e_model
    e2e_first_run
}

# The model with a script, when it is the one asked for. A restart of the box ends it: called again after one.
e2e_model() {
    [ "${E2E_OPENCODE_MODEL:-}" != local/scripted ] || podman exec -d "$E2E_BOX" node /repo/box/tests/support/scripted_model.mjs 8099
}

# The screens an agent shows once in a new home, passed as a person would: Claude Code's approval of its managed settings, and Antigravity's set-up.
e2e_first_run() {
    e2e_in bash -s <<'IN'
at() { swarmbox-tabs screen "$1" | grep -q "$2"; }
wait_for() { for _ in $(seq 60); do at "$1" "$2" && return 0; sleep 0.5; done; echo "first run: no '$2' in $1"; swarmbox-tabs screen "$1" | tail -c 600; return 1; }
key() { swarmbox-tabs send "$1" --input "$2" >/dev/null; sleep 0.7; }
tab() { swarmbox-tabs open --cwd "$HOME/lab" --agent "$1" | python3 -c 'import json,sys; print(json.load(sys.stdin)["tab"])'; }
(t=$(tab claude); for _ in $(seq 30); do at "$t" "Managed settings" && { key "$t" '{Down}'; key "$t" '{Enter}'; break; }; at "$t" "bypass permissions" && break; sleep 0.5; done; sleep 2; swarmbox-tabs close "$t" >/dev/null) &
(t=$(tab agy); wait_for "$t" "Next" && key "$t" '{Enter}' && wait_for "$t" "Done" && key "$t" '{Down}' && key "$t" '{Right}' && key "$t" '{Enter}'; sleep 2; swarmbox-tabs close "$t" >/dev/null) &
wait
IN
}

# with the box's own programs on the PATH, which no terminal of the box has: a test looks at them too
e2e_in() { podman exec -i -w /home/agent "$E2E_BOX" sh -c 'export PATH=$PATH:/usr/local/lib/swarmbox/bin; exec "$@"' sh "$@"; }

e2e_box_down() {
    podman rm -f -t 5 "$E2E_BOX" >/dev/null 2>&1 || :
    case ${E2E_WS:-} in /tmp/stb-ws.*) podman unshare rm -rf "$E2E_WS" ;; esac
}
