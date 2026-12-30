#!/bin/bash
# swarmbox-addon (installed as /usr/local/bin/swarmbox-addon). Subcommands:
#
#   validate [DIR]                         read the manifests of both levels (or only DIR) and check the manifest rules; 0 good, 1 failed
#   link --system | --user                 shims and index of a level (the image level also writes addon-ports)
#   install NAME [--version X] [--force]   first-use install under the addon's lock (--image: at image build, into /opt/swarmbox/addons)
#   run NAME COMMAND [-- ARGS...]          install when needed, then exec the real program
#   where NAME COMMAND                     print the real program when the install is complete (never installs); exit 1 otherwise
#   list                                   every addon of both levels and its state
#   update NAME                            runs UPDATE_CMD of a self-updating addon; a managed addon says how to update it, exit 1
#   use NAME VERSION                       switch the active version of a managed addon
#   remove NAME [--purge]                  delete the install of NAME (--purge also its user-level manifest)
#   new NAME [--repo | --dir DIR]          write a skeleton that passes validate (user level by default)
#   sync [NAME]                            bring every installed pinned addon (or NAME) to the version the image names, keeping its KEEP folders
#   refresh [NAME]                         bring every installed addon that follows the newest release and ships newest.sh (or NAME) to it,
#                                          when its vendor has a newer one; prints `updated NAME OLD NEW` and `failed NAME` lines on stdout
#   doctor [--fix]                         ok / needs reinstall / update pending / missing for every addon; --fix repairs the ones that need it
#   prepare                                prepare every installed or WITH-declared addon: an agent's agent/mcp.sh and agent/settings.json, then prepare.sh
#   prepare --mcp                          only the agents' agent/mcp.sh: give them the box's MCP servers again (swarmbox-mcp sync)
#   startup [--plan] [--status FILE] NAME...  serve step 12: sync, then install NAME... together (cache hits at once, downloads in at
#                                          most SWARMBOX_ADDONS_DOWNLOADS slots), recording the progress in FILE (<run>/addons.json); --plan
#                                          only writes FILE with every NAME queued. Prints `sync-failed` and `failed NAME` lines on stdout
#   status [--json] [--wait SECS]          the progress of the start's installs (<run>/addons.json): 0 done, 1 done with a failure,
#                                          2 no record, 4 still installing
#   prefetch --to DIR NAME...              fill the host's addon cache DIR with what the installs of NAME... download (image manifests only; the
#                                          host's `swarmbox addon prefetch` runs it in a throwaway container of the image, no box needed)
#   --help, -h, help                       the command list on stdout, exit 0 (COMMAND --help: the lines of COMMAND)
#   anything else                          usage, exit 64 (the host's `swarmbox addon` shares this code)
#
# Manifests are shell-sourceable KEY=VALUE files. Loading one SOURCES it in a subshell, so it executes arbitrary shell:
# that is why only two levels are ever read, the image (read-only, built from the repository) and the user level (the user's own
# workspace), never a project folder (see "Addons and shims" in docs/design.md). The `install.sh` lint of validate is a lint: it catches mistakes,
# it does not make an installer safe to run.
#
# Test-only variables (not in the configuration table): SWARMBOX_TEST_HOST_DIR replaces
# /usr/local/share/swarmbox/host, SWARMBOX_TEST_IMAGE_ADDONS replaces /usr/local/lib/swarmbox/addons, SWARMBOX_TEST_USER_ADDONS
# replaces the user level ($SB_CONFIG_DIR/addons), SWARMBOX_TEST_LIB is the folder with dirs.sh:
# SWARMBOX_TEST_IMAGE_SHIMS replaces /usr/local/lib/swarmbox/shims (its index is the sibling `index`) and
# SWARMBOX_TEST_USER_SHIMS replaces $SB_SHIMS_DIR (index: sibling `index`); SWARMBOX_TEST_LOCK replaces
# /tmp/swarmbox/addons.lock, whose sibling folder addons.locks/ holds the locks, and SWARMBOX_TEST_ARCH forces ADDON_ARCH (amd64 or arm64) instead of reading `uname -m`; SWARMBOX_TEST_NODE_MAJOR (may be empty) and SWARMBOX_TEST_LIBC (glibc or musl) replace the Node major and the libc that
# the fingerprint reads from the running image; SWARMBOX_TEST_NODE_BIN replaces the image's /usr/local/bin/node; SWARMBOX_TEST_IMAGE_STATE replaces /opt/swarmbox/addons;
# SWARMBOX_TEST_ADDON_CACHE replaces /run/swarmbox-addon-cache (the host's addon cache, read-only) and SWARMBOX_TEST_NOW the clock of its age check. SWARMBOX_TEST_ADDONS_STATUS replaces <run>/addons.json, the record of startup. The addons
# folder itself follows dirs.sh (HOME and the XDG variables), so tests move it by moving HOME.

HOST_DIR=${SWARMBOX_TEST_HOST_DIR:-/usr/local/share/swarmbox/host}
IMAGE_ADDONS=${SWARMBOX_TEST_IMAGE_ADDONS:-/usr/local/lib/swarmbox/addons}
IMAGE_SHIMS=${SWARMBOX_TEST_IMAGE_SHIMS:-/usr/local/lib/swarmbox/shims}
# The image-level INSTALLS: what `install NAME --image` writes at build (WITH_ADDONS). Not the manifests (IMAGE_ADDONS).
IMAGE_STATE=${SWARMBOX_TEST_IMAGE_STATE:-/opt/swarmbox/addons}
IMAGE_MODE=0
# The host's addon cache (`swarmbox addon prefetch`), mounted read-only by the host only when it has one (docs/addons.md, "The addon cache")
ADDON_CACHE_ROOT=${SWARMBOX_TEST_ADDON_CACHE:-/run/swarmbox-addon-cache}
SB_LIB=${SWARMBOX_TEST_LIB:-/usr/local/lib/swarmbox}
# the box's own programs are off the PATH: this one and the prepare.sh of the addons find them, the program that `run` starts does not
OUTSIDE_PATH=$PATH
PATH=$PATH:${SWARMBOX_BIN_DIR:-/usr/local/lib/swarmbox/bin}
# dir_of PATH: sets DIR_V to what `dirname PATH` prints, without a process
dir_of() {
    local p=$1
    while [ "$p" != / ] && [ "${p%/}" != "$p" ]; do p=${p%/}; done
    case $p in
        */*) p=${p%/*}; while [ "${p%/}" != "$p" ]; do p=${p%/}; done; [ -n "$p" ] || p=/ ;;
        *) p=. ;;
    esac
    DIR_V=$p
}
# the folder of this script (dirname "$0")
dir_of "$0"
SELF_DIR=$DIR_V
SCHEMA_KNOWN=1
KNOWN_KEYS=(SCHEMA NAME DESCRIPTION VERSION COMMANDS UPDATE UPDATE_CMD PORTS SHA256_amd64 SHA256_arm64 KEEP PREFETCH)

# user_addons_dir: the user level, <workspace>/.config/swarmbox/addons (from dirs.sh), or the test override.
user_addons_dir() {
    if [ -n "${SWARMBOX_TEST_USER_ADDONS:-}" ]; then
        printf '%s' "$SWARMBOX_TEST_USER_ADDONS"
        return 0
    fi
    dirs_values || return 1
    printf '%s' "$D_CONFIG/addons"
}

WORK=
cleanup() { [ -z "$WORK" ] || rm -rf "$WORK"; }
trap cleanup EXIT

# load_manifest DIR: sources DIR/addon.conf in a subshell (cwd = DIR, the known keys unset first so that the environment cannot
# leak in) and fills the associative array M with the known keys. Unknown keys are ignored. Returns 0 when it sourced, 1 when
# it did not (LOAD_ERR says why). A manifest that calls `exit` or fails to parse counts as not sourced.
declare -A M
LOAD_ERR=
load_manifest() {
    local dir=$1 k v seen_end=0
    M=()
    LOAD_ERR=
    if [ ! -f "$dir/addon.conf" ]; then
        LOAD_ERR="no addon.conf"
        return 1
    fi
    [ -n "$WORK" ] || WORK=$(mktemp -d "${TMPDIR:-/tmp}/swarmbox-addon.XXXXXX") || { LOAD_ERR="cannot create a temporary folder"; return 1; }
    if ! (
        cd "$dir" || exit 98
        unset "${KNOWN_KEYS[@]}"
        # shellcheck disable=SC1091  # the manifest under test
        . ./addon.conf >/dev/null 2>"$WORK/err" </dev/null || exit 97
        for k in "${KNOWN_KEYS[@]}"; do
            printf '%s\0%s\0' "$k" "${!k-}"
        done
        printf 'END\0'
    ) >"$WORK/out" 2>>"$WORK/err"; then
        LOAD_ERR="addon.conf does not source: $(head -n 1 "$WORK/err" | tr -d '\r')"
        [ "$LOAD_ERR" != "addon.conf does not source: " ] || LOAD_ERR="addon.conf does not source (it failed or called exit)"
        return 1
    fi
    while IFS= read -r -d '' k; do
        if [ "$k" = END ]; then
            seen_end=1
            break
        fi
        IFS= read -r -d '' v || break
        M[$k]=$v
    done <"$WORK/out"
    if [ "$seen_end" -ne 1 ]; then
        M=()
        LOAD_ERR="addon.conf does not source (it called exit before the end)"
        return 1
    fi
    # COMMANDS, PORTS and KEEP are lists of plain words; a glob character would be expanded against the folder swarmbox-addon runs in
    case "${M[COMMANDS]:-}${M[PORTS]:-}${M[KEEP]:-}" in
        *[\*\?\[]*)
            M=()
            LOAD_ERR="COMMANDS, PORTS and KEEP are lists of plain words: a glob character (* ? [) is not allowed"
            return 1 ;;
    esac
    return 0
}

# ---- validate ------------------------------------------------------------------------------------------------

ERRS=()
err() { ERRS+=("$1"); }

# lint_install FILE UPDATE NAME: the static checks of an installer. A LINT, not a guarantee: full-line comments are skipped, quoting is
# not understood, and a hostile script gets past it. Adds to ERRS.
lint_install() {
    local file=$1 update=$2 name=$3 n=0 line seg rest target verb w words
    local sys_re='^/(usr|etc|opt|var|root|bin|sbin|lib|lib64|srv|home|boot|sys|proc)(/|$)'
    local rc_re='(^|/)\.(bashrc|bash_profile|bash_login|profile|zshrc|zprofile|zshenv|zlogin)$|(^|/)\.config/fish(/|$)'
    # shellcheck disable=SC2016  # a regular expression, not an expansion
    local home_re='^(~|\$HOME|\$\{HOME\})(/|$)'
    local own_re="^(~|\\\$HOME|\\\$\\{HOME\\})/(\\.local/(bin|share/$name|state/$name)|\\.cache/$name)(/|\$)"
    local -a bad=() targets
    while IFS= read -r line || [ -n "$line" ]; do
        n=$((n + 1))
        case "$line" in
            *[![:space:]]*) ;;
            *) continue ;;
        esac
        [[ "$line" =~ ^[[:space:]]*# ]] && continue
        if [[ "$line" =~ (^|[^[:alnum:]_-])(apt-get|apt|sudo)([^[:alnum:]_-]|$) ]]; then
            err "install.sh line $n uses ${BASH_REMATCH[2]} (lint): an installer never uses apt or sudo"
        fi
        targets=()
        # redirections: the word after > or >> (not >&N)
        rest=$line
        while [[ "$rest" =~ \>\>?[[:space:]]*([^[:space:]\;\&\|\>\<]+) ]]; do
            targets+=("${BASH_REMATCH[1]}")
            rest=${rest#*"${BASH_REMATCH[0]}"}
        done
        # commands that write: split into simple commands, take the destination words
        seg=${line//&&/;}
        seg=${seg//||/;}
        seg=${seg//|/;}
        seg=${seg//&/;}
        local IFS_SAVE=$IFS
        IFS=';'
        # shellcheck disable=SC2206  # intended word splitting on ;
        local -a segs=($seg)
        IFS=$IFS_SAVE
        for seg in "${segs[@]}"; do
            # shellcheck disable=SC2206
            words=($seg)
            [ "${#words[@]}" -gt 0 ] || continue
            verb=
            for w in "${words[@]}"; do
                case "$w" in
                    [A-Za-z_]*=*) continue ;;
                    *) verb=${w##*/}; break ;;
                esac
            done
            case "$verb" in
                mkdir|touch|chmod|chown|rm|rmdir|tee)
                    for w in "${words[@]:1}"; do
                        case "$w" in -*) ;; *) targets+=("$w") ;; esac
                    done ;;
                cp|mv|ln|install)
                    w=${words[${#words[@]}-1]}
                    case "$w" in -*) ;; *) [ "${#words[@]}" -gt 2 ] && targets+=("$w") ;; esac ;;
            esac
        done
        for target in "${targets[@]}"; do
            target=${target#[\"\']}
            target=${target%[\"\']}
            case "$target" in '&'*|"") continue ;; esac
            if [[ "$target" =~ $sys_re ]] || [[ "$target" =~ $rc_re ]]; then
                bad+=("install.sh line $n writes outside \$ADDON_PREFIX (lint): $target")
            elif [[ "$target" =~ $home_re ]]; then
                if [ "$update" = self ] && [[ "$target" =~ $own_re ]]; then
                    :
                else
                    bad+=("install.sh line $n writes outside \$ADDON_PREFIX (lint): $target")
                fi
            fi
        done
    done <"$file"
    for ((n = 0; n < ${#bad[@]}; n++)); do err "${bad[$n]}"; done
}

# agents_lib: the agent registry library (swarmbox_agents.py) next to dirs.sh, or next to this script (the repository); 1 when absent.
agents_lib() {
    local f
    for f in "$SB_LIB/swarmbox_agents.py" "$SELF_DIR/swarmbox_agents.py"; do
        [ -r "$f" ] && { printf '%s' "$f"; return 0; }
    done
    return 1
}

# check_agent_dir DIR: an addon with an agent/ folder is a coding agent (docs/addons.md, "Agent addons"); its agent.conf, icon and hooks are
# checked by the registry library itself (one reader of the format), each problem appended to ERRS.
check_agent_dir() {
    local dir=$1 lib line
    [ -d "$dir/agent" ] || return 0
    if ! lib=$(agents_lib) || ! command -v python3 >/dev/null 2>&1; then
        err "agent/ cannot be checked: python3 or swarmbox_agents.py is missing"
        return 0
    fi
    while IFS= read -r line; do
        [ -z "$line" ] || err "$line"
    done < <(python3 -I "$lib" check "$dir" 2>&1)
}

# check_manifest DIR LEVEL: with M loaded, appends every problem to ERRS.
check_manifest() {
    local dir=$1 base c update version h a
    base=$(basename "$dir")
    local schema=${M[SCHEMA]:-}
    if [ -z "$schema" ]; then
        err "SCHEMA is missing"
        return
    fi
    if [[ ! "$schema" =~ ^[0-9]+$ ]]; then
        err "SCHEMA must be a whole number, found '$schema'"
        return
    fi
    if [ "$schema" -gt "$SCHEMA_KNOWN" ]; then
        err "SCHEMA=$schema is a newer manifest format than this SwarmBox reads ($SCHEMA_KNOWN): update SwarmBox"
        return
    fi
    if [ "$schema" -lt 1 ]; then
        err "SCHEMA must be 1 or more, found '$schema'"
        return
    fi
    if [ -z "${M[NAME]:-}" ]; then
        err "NAME is missing"
    elif [[ ! "${M[NAME]}" =~ ^[a-z0-9][a-z0-9_-]*$ ]]; then
        err "NAME '${M[NAME]}' is not a plain lowercase word (letters, digits, - and _)"
    elif [ "${M[NAME]}" != "$base" ]; then
        err "NAME '${M[NAME]}' does not match its folder '$base' (the folder is the install name)"
    fi
    if [ -z "${M[DESCRIPTION]:-}" ]; then
        err "DESCRIPTION is missing"
    elif [[ "${M[DESCRIPTION]}" == *$'\n'* ]]; then
        err "DESCRIPTION must be one line"
    fi
    if [ -z "${M[COMMANDS]:-}" ]; then
        err "COMMANDS is missing"
    else
        for c in ${M[COMMANDS]}; do
            [[ "$c" =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*$ ]] || err "COMMANDS entry '$c' is not a plain command name"
        done
    fi
    version=${M[VERSION]:-}
    if [ -z "$version" ]; then
        err "VERSION is missing"
    elif ! version_ok "$version"; then
        err "VERSION '$version' is not a plain version name (letters, digits, . _ + -; not current or self)"
    fi
    update=${M[UPDATE]:-managed}
    case "$update" in
        managed) ;;
        self)
            [ -z "$version" ] || [ "$version" = latest ] || err "UPDATE=self needs VERSION=latest (6.7), found '$version'"
            [ -n "${M[UPDATE_CMD]:-}" ] || err "UPDATE=self needs a non-empty UPDATE_CMD (6.7)" ;;
        *) err "UPDATE must be managed or self, found '$update'" ;;
    esac
    # UPDATE says who updates: managed (SwarmBox installs again, for a pinned version or for latest, the newest release at that moment) or
    # self (the program does, with UPDATE_CMD, and then VERSION is latest: checked above)
    # KEEP: folders of a pinned managed install that hold data, not program (downloaded models): a new version takes them over (sync)
    if [ -n "${M[KEEP]:-}" ]; then
        if [ "$update" = self ] || [ "$version" = latest ]; then
            err "KEEP is for a pinned managed addon (its folders move to the next version), not for one with VERSION=latest or UPDATE=self"
        fi
        for c in ${M[KEEP]}; do
            case "$c" in
                bin|.*|*/*) err "KEEP entry '$c' is not a plain folder name of the install (not bin, no / and no leading dot)" ;;
                *) [[ "$c" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || err "KEEP entry '$c' is not a plain folder name of the install" ;;
            esac
        done
    fi
    for a in amd64 arm64; do
        h=${M[SHA256_$a]:-}
        if [ -n "$h" ] && [[ ! "$h" =~ ^[0-9a-fA-F]{64}$ ]]; then
            err "SHA256_$a is not a 64-digit hexadecimal checksum"
        fi
    done
    [ -z "${M[SHA256_amd64]:-}" ] || [ -n "${M[SHA256_arm64]:-}" ] || err "SHA256_arm64 is missing: SHA256_amd64 is declared and both architectures are required"
    [ -z "${M[SHA256_arm64]:-}" ] || [ -n "${M[SHA256_amd64]:-}" ] || err "SHA256_amd64 is missing: SHA256_arm64 is declared and both architectures are required"
    if [ -f "$dir/install.sh" ] && [ -z "${M[SHA256_amd64]:-}" ] && [ -z "${M[SHA256_arm64]:-}" ] \
        && grep -v '^[[:space:]]*#' "$dir/install.sh" | grep -q 'ADDON_SHA256'; then
        err "install.sh verifies ADDON_SHA256 but the manifest declares no SHA256_amd64 and SHA256_arm64 (record them for the pinned VERSION)"
    fi
    # PREFETCH: the installer can fetch into ADDON_FETCH and install from ADDON_CACHE (the host's addon cache); verified or unverified
    case "${M[PREFETCH]:-}" in
        ""|verified|unverified) ;;
        *) err "PREFETCH must be verified or unverified, found '${M[PREFETCH]}'" ;;
    esac
    # newest.sh: says whether the vendor has a newer release (refresh); only an addon that follows the newest release has one
    if [ -f "$dir/newest.sh" ] && { [ "$update" = self ] || [ "$version" != latest ]; }; then
        err "newest.sh is for a managed addon with VERSION=latest (refresh installs its newest release), not for a pinned or self-updating one"
    fi
    check_agent_dir "$dir"
    if [ ! -f "$dir/install.sh" ]; then
        err "install.sh is missing"
    elif [ ! -x "$dir/install.sh" ]; then
        err "install.sh is not executable"
    else
        lint_install "$dir/install.sh" "$update" "$base"
    fi
}

# validate_level LEVEL DIR: checks every <DIR>/*/ ; prints one block per manifest; sets TOTAL, FAILED. Fills the associative
# arrays OWNER_<level> (command -> addon) and ADDONS_<level> (addon -> 1) for the cross-level notes.
# shellcheck disable=SC2034  # used through the nameref in validate_level
declare -A OWNER_image OWNER_user ADDONS_image ADDONS_user
TOTAL=0
FAILED=0
NOTES=()
# shellcheck disable=SC2034  # addons is a nameref to ADDONS_<level>, read for the image level
validate_level() {
    local level=$1 root=$2 d name c
    # shellcheck disable=SC2034  # namerefs
    local -n owner=OWNER_$level addons=ADDONS_$level
    [ -d "$root" ] || return 0
    for d in "$root"/*/; do
        [ -d "$d" ] || continue
        d=${d%/}
        name=${d##*/}
        TOTAL=$((TOTAL + 1))
        ERRS=()
        if load_manifest "$d"; then
            check_manifest "$d"
            addons["$name"]=1
            for c in ${M[COMMANDS]:-}; do
                if [ -n "${owner[$c]:-}" ] && [ "${owner[$c]}" != "$name" ]; then
                    err "command '$c' is also provided by '${owner[$c]}' at the same level ($level)"
                else
                    owner["$c"]=$name
                fi
            done
            if [ "$level" = user ]; then
                for c in ${M[COMMANDS]:-}; do
                    [ -z "${OWNER_image[$c]:-}" ] || NOTES+=("note: user addon '$name' overrides image addon '${OWNER_image[$c]}' for the command '$c'")
                done
                [ -z "${ADDONS_image[$name]:-}" ] || NOTES+=("note: user addon '$name' overrides the image addon of the same name")
            fi
        else
            err "$LOAD_ERR"
        fi
        if [ "${#ERRS[@]}" -eq 0 ]; then
            printf 'ok    %s/%s  (VERSION=%s, UPDATE=%s)\n' "$level" "$name" "${M[VERSION]}" "${M[UPDATE]:-managed}"
        else
            FAILED=$((FAILED + 1))
            printf 'FAIL  %s/%s\n' "$level" "$name"
            for c in "${ERRS[@]}"; do printf '      - %s\n' "$c"; done
        fi
    done
}

cmd_validate() {
    [ $# -le 1 ] || usage
    local udir
    if [ $# -eq 1 ]; then
        if [ ! -d "$1" ]; then
            echo "swarmbox addon check: $1 is not a folder" >&2
            exit 64
        fi
        validate_level image "$1"
    else
        validate_level image "$IMAGE_ADDONS"
        if udir=$(user_addons_dir); then
            validate_level user "$udir"
        else
            echo "swarmbox addon check: cannot find dirs.sh, the user level was not checked" >&2
        fi
    fi
    local i
    for ((i = 0; i < ${#NOTES[@]}; i++)); do echo "${NOTES[$i]}"; done
    if [ "$TOTAL" -eq 1 ]; then
        echo "swarmbox addon check: 1 manifest checked, $FAILED with errors"
    else
        echo "swarmbox addon check: $TOTAL manifests checked, $FAILED with errors"
    fi
    [ "$FAILED" -eq 0 ]
}

# ---- link ----------------------------------------------------------------------------------------------------
# link_level LEVEL ROOT SHIMS_DIR PORTS_FILE: makes the shims, the index and (PORTS_FILE not empty) addon-ports of one level.
#   shims   <SHIMS_DIR>/<command>, a symlink to $SHIM_PATH, one per COMMANDS entry
#   index   <dirname SHIMS_DIR>/index, one line "command addon", sorted by command (bytewise)
#   ports   PORTS_FILE, one line "addon<TAB>port" per PORTS entry (image level only), sorted by addon then in manifest order
# Everything is decided first and written after: a same-level duplicate command is reported on stderr and the function returns 1
# with nothing written. The write order never leaves a reader without a shim it needs: new links first (each made under a
# temporary name and renamed over, so an existing link is replaced atomically), then the index (temporary file and rename),
# then the stale links. A stale link is a symlink whose target is exactly $SHIM_PATH and whose command is no longer provided;
# anything else in the folder is left alone, and a command name taken by a file that is not such a link is reported and skipped.
SHIM_PATH=/usr/local/lib/swarmbox/bin/swarmbox-shim
link_level() {
    rp_forget
    local level=$1 root=$2 shims=$3 ports_file=$4 d name c p schema dup=0 rc=0
    local -A owner=()
    local -a lines=() plines=()
    if [ -d "$root" ]; then
        for d in "$root"/*/; do
            [ -d "$d" ] || continue
            d=${d%/}
            name=${d##*/}
            if ! load_manifest "$d"; then
                echo "swarmbox-addon: skipping the $level manifest '$name': $LOAD_ERR" >&2
                continue
            fi
            schema=${M[SCHEMA]:-}
            if [[ ! "$schema" =~ ^[0-9]+$ ]] || [ "$schema" -lt 1 ] || [ "$schema" -gt "$SCHEMA_KNOWN" ]; then
                echo "swarmbox-addon: skipping the $level manifest '$name': SCHEMA '$schema' is not one this SwarmBox reads (run validate)" >&2
                continue
            fi
            for c in ${M[COMMANDS]:-}; do
                if [[ ! "$c" =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*$ ]]; then
                    echo "swarmbox-addon: the $level manifest '$name' lists '$c' in COMMANDS, which is not a plain command name: skipped" >&2
                    continue
                fi
                if [ -n "${owner[$c]:-}" ] && [ "${owner[$c]}" != "$name" ]; then
                    echo "swarmbox-addon: command '$c' is provided by both '${owner[$c]}' and '$name' at the $level level: nothing was linked (fix one manifest)" >&2
                    dup=1
                    continue
                fi
                owner[$c]=$name
            done
            for p in ${M[PORTS]:-}; do
                if [[ "$p" =~ ^[0-9]+$ ]]; then
                    plines+=("$name"$'\t'"$p")
                else
                    echo "swarmbox-addon: the $level manifest '$name' lists '$p' in PORTS, which is not a port number: skipped" >&2
                fi
            done
        done
    fi
    [ "$dup" -eq 0 ] || return 1
    local index tmp
    dir_of "$shims"
    index=$DIR_V/index

    if [ -n "$ports_file" ]; then
        dir_of "$ports_file"
        mkdir -p "$DIR_V" || { echo "swarmbox-addon: cannot write $ports_file" >&2; return 1; }
        tmp="$ports_file.tmp.$$"
        # shellcheck disable=SC2015  # the || branch is the cleanup, the intent
        { [ "${#plines[@]}" -eq 0 ] || printf '%s\n' "${plines[@]}"; } >"$tmp" && mv -f "$tmp" "$ports_file" \
            || { rm -f "$tmp"; echo "swarmbox-addon: cannot write $ports_file" >&2; return 1; }
    fi
    mkdir -p "$shims" || { echo "swarmbox-addon: cannot create $shims" >&2; return 1; }
    for c in "${!owner[@]}"; do
        case $c in swarmbox-*) unset 'owner[$c]'; continue ;; esac     # a program of the box itself: `run` and `where` find it, nobody types it
        if [ -L "$shims/$c" ] && [ "$(readlink "$shims/$c")" = "$SHIM_PATH" ]; then
            :
        elif [ -e "$shims/$c" ] || [ -L "$shims/$c" ]; then
            echo "swarmbox-addon: $shims/$c exists and is not a SwarmBox shim: left alone, '$c' is not linked at the $level level" >&2
            unset 'owner[$c]'
        else
            tmp="$shims/.link.$$.$c"
            if ln -s "$SHIM_PATH" "$tmp" && mv -T "$tmp" "$shims/$c"; then
                :
            else
                rm -f "$tmp"
                echo "swarmbox-addon: cannot create $shims/$c" >&2
                rc=1
            fi
        fi
    done
    lines=()
    for c in "${!owner[@]}"; do lines+=("$c ${owner[$c]}"); done
    dir_of "$index"
    mkdir -p "$DIR_V" || return 1
    tmp="$index.tmp.$$"
    # shellcheck disable=SC2015
    { [ "${#lines[@]}" -eq 0 ] || printf '%s\n' "${lines[@]}" | LC_ALL=C sort; } >"$tmp" && mv -f "$tmp" "$index" \
        || { rm -f "$tmp"; echo "swarmbox-addon: cannot write $index" >&2; return 1; }
    local f
    for f in "$shims"/*; do
        [ -L "$f" ] || continue
        c=${f##*/}
        [ -z "${owner[$c]:-}" ] || continue
        [ "$(readlink "$f")" = "$SHIM_PATH" ] && rm -f "$f"
    done
    return "$rc"
}

# user_shims_dir: <workspace>/.local/share/swarmbox/shims (from dirs.sh), or the test override.
user_shims_dir() {
    if [ -n "${SWARMBOX_TEST_USER_SHIMS:-}" ]; then
        printf '%s' "$SWARMBOX_TEST_USER_SHIMS"
        return 0
    fi
    dirs_values || return 1
    printf '%s' "$D_SHIMS"
}

# ---- install, run, list, update ---------------------------------------------------------------
# Layout, under $SB_ADDONS_DIR/<name>/:
#   managed   <version>/   the install (ADDON_PREFIX); complete when <version>/.swarmbox-env exists and every COMMANDS command is in bin/
#             current      relative symlink to <version>, moved with an atomic rename and only after a complete install
#   self      self/        SwarmBox's record only (ADDON_PREFIX for the installer); the program lives in ~/.local/bin/<command>
# "Installed" for UPDATE=self means: the record self/.swarmbox-env exists AND the command resolves to an executable that is not the
# shim. A stale record with a deleted binary, or a binary with no record, counts as not installed and is installed again.

# The locks (docs/addons.md, "Locks, and the order of the start's installs"), files of LOCK_DIR held with flock: addon.<name>,
# one per addon, around everything that changes <addons>/<name> (install, update, use, remove); download.<n>, the slots of the installs
# that download (at most DOWNLOADS at once; an install from the host's addon cache takes none); prepare, around prepare.sh and the
# agent registry after an install. An addon writes only its own tree (and, UPDATE=self, its own files in ~/.local), so two addons
# install side by side; the lock of one addon keeps two installs of it from meeting.
LOCK_FILE=${SWARMBOX_TEST_LOCK:-/tmp/swarmbox/addons.lock}
LOCK_DIR=${LOCK_FILE%.lock}.locks
LOCK_WAIT=${SWARMBOX_TEST_LOCK_WAIT:-900}
DOWNLOADS=${SWARMBOX_ADDONS_DOWNLOADS:-2}
[[ "$DOWNLOADS" =~ ^[1-9][0-9]?$ ]] || DOWNLOADS=2
# The progress of the start's installs (startup, status): PROGRESS_DIR is empty except in startup, where `pset` records into it
ADDONS_STATUS=${SWARMBOX_TEST_ADDONS_STATUS:-${SB_RUN_DIR:-/tmp/swarmbox}/addons.json}
PROGRESS_DIR=""
INSTALL_SOURCE=
NAME_RE='^[a-z0-9][a-z0-9_-]*$'
VERSION_RE='^[A-Za-z0-9][A-Za-z0-9._+-]*$'
COMMAND_RE='^[A-Za-z0-9][A-Za-z0-9._+-]*$'

# version_ok V: a version is a plain folder name; current and self are the names of the links and the record, so they are taken.
version_ok() {
    [[ "$1" =~ $VERSION_RE ]] && [ "$1" != current ] && [ "$1" != self ]
}

# arch_of: amd64 or arm64 (uname -m: x86_64 and amd64 are amd64; aarch64 and arm64 are arm64), or the test override.
# (ARCH_V, set without a subshell; empty with status 1 for another architecture)
arch_of() {
    local m=${SWARMBOX_TEST_ARCH:-}
    [ -n "$m" ] || m=$(uname -m)
    case "$m" in
        x86_64|amd64) ARCH_V=amd64 ;;
        aarch64|arm64) ARCH_V=arm64 ;;
        *) ARCH_V=; return 1 ;;
    esac
}

# find_manifest NAME [LEVELS]: sets MDIR to the manifest folder (user level first, or only the LEVELS given: "image") and MLEVEL to its
# level, and loads M; returns 1 and sets FIND_ERR on failure.
MDIR=
FIND_ERR=
MLEVEL=
find_manifest() {
    local name=$1 udir lvl dir schema c
    MDIR=
    MLEVEL=
    for lvl in ${2:-user image}; do
        if [ "$lvl" = user ]; then
            udir=$(user_addons_dir) || continue
            dir=$udir/$name
        else
            dir=$IMAGE_ADDONS/$name
        fi
        [ -f "$dir/addon.conf" ] || continue
        if ! load_manifest "$dir"; then
            FIND_ERR="the $lvl manifest of '$name' is broken: $LOAD_ERR (run swarmbox addon check)"
            return 1
        fi
        schema=${M[SCHEMA]:-}
        if [[ ! "$schema" =~ ^[0-9]+$ ]] || [ "$schema" -lt 1 ] || [ "$schema" -gt "$SCHEMA_KNOWN" ]; then
            FIND_ERR="the $lvl manifest of '$name' has SCHEMA '$schema', which this SwarmBox does not read (update SwarmBox, or run validate)"
            return 1
        fi
        if [ -z "${M[COMMANDS]:-}" ] || [ -z "${M[VERSION]:-}" ]; then
            FIND_ERR="the $lvl manifest of '$name' lacks COMMANDS or VERSION (run swarmbox addon check)"
            return 1
        fi
        if ! version_ok "${M[VERSION]}"; then
            FIND_ERR="the $lvl manifest of '$name' has VERSION '${M[VERSION]}', which is not a plain version name (run swarmbox addon check)"
            return 1
        fi
        for c in ${M[COMMANDS]}; do
            if [[ ! "$c" =~ $COMMAND_RE ]]; then
                FIND_ERR="the $lvl manifest of '$name' has COMMANDS entry '$c', which is not a plain command name (run swarmbox addon check)"
                return 1
            fi
        done
        if [ ! -x "$dir/install.sh" ]; then
            FIND_ERR="the $lvl manifest of '$name' has no executable install.sh (run swarmbox addon check)"
            return 1
        fi
        MDIR=$dir
        MLEVEL=$lvl
        return 0
    done
    FIND_ERR="no addon named '$name' (swarmbox addon list shows the addons)"
    return 1
}

# home_at ROOT NAME: the HOME an UPDATE=self installer ran with for the install in ROOT: the workspace home, or for the image state
# the addon's own folder <image state>/<name>/home (the workspace home is a bind mount at run time, so it cannot hold an image install).
home_at() {
    if [ "$1" = "$IMAGE_STATE" ]; then printf '%s' "$IMAGE_STATE/$2/home"; else printf '%s' "$HOME"; fi
}

# real_command_at_v ROOT NAME COMMAND: sets RC_PATH to the path of the real program of the install in ROOT, for the manifest in M
# (no subshell). Returns 1 (RC_PATH empty) when there is none, 2 when it resolves to the shim (a loop if exec'd).
# The resolved paths are kept (RP_CACHE) while nothing changes: rp_forget empties it wherever this process takes the lock or
# changes an install, a link or a shim (another process changes them only under the lock).
SHIM_REAL=
declare -A RP_CACHE=()
rp_forget() { RP_CACHE=(); }
real_command_at_v() {
    local root=$1 name=$2 cmd=$3 path real
    RC_PATH=
    if [ "${M[UPDATE]:-managed}" = self ]; then
        if [ "$root" = "$IMAGE_STATE" ]; then path=$IMAGE_STATE/$name/home/.local/bin/$cmd; else path=$HOME/.local/bin/$cmd; fi   # home_at
    else
        path=$root/$name/current/bin/$cmd
    fi
    [ -f "$path" ] && [ -x "$path" ] || return 1
    if [ -n "${RP_CACHE[$path]+set}" ]; then
        real=${RP_CACHE[$path]}
    else
        real=$(realpath -e -- "$path" 2>/dev/null) || return 1
        RP_CACHE[$path]=$real
    fi
    case ${real##*/} in swarmbox-shim | swarmbox-shim.sh) return 2 ;; esac   # .sh: the name in the repository
    [ -n "$SHIM_REAL" ] || SHIM_REAL=$(realpath -m -- "$SHIM_PATH")         # a fixed path: resolved once per process
    [ "$real" != "$SHIM_REAL" ] || return 2
    RC_PATH=$path
}

# is_installed_at ROOT NAME [COMMAND]: with COMMAND only that command has to resolve, else every COMMANDS entry.
is_installed_at() {
    local root=$1 name=$2 only=${3:-} c rec
    if [ "${M[UPDATE]:-managed}" = self ]; then
        rec=$root/$name/self/.swarmbox-env
    else
        rec=$root/$name/current/.swarmbox-env
    fi
    [ -f "$rec" ] || return 1
    if [ -n "$only" ]; then
        real_command_at_v "$root" "$name" "$only"
        return
    fi
    for c in ${M[COMMANDS]}; do
        real_command_at_v "$root" "$name" "$c" || return 1
    done
}

# root_of NAME: sets ROOT_V to the state folder whose install of NAME is used: in image mode the image state; otherwise the workspace
# install when it is complete, else the image install when that is complete, else the workspace (where an install goes). A broken
# workspace install therefore never shadows a good image one.
root_of() {
    if [ "$IMAGE_MODE" -eq 1 ]; then ROOT_V=$TDIR; return 0; fi
    if is_installed_at "$TDIR" "$1" || ! is_installed_at "$IMAGE_STATE" "$1"; then ROOT_V=$TDIR; else ROOT_V=$IMAGE_STATE; fi
}

real_command() { real_command_v "$1" "$2" || return; printf '%s' "$RC_PATH"; }
real_command_v() { root_of "$1"; real_command_at_v "$ROOT_V" "$1" "$2"; }
is_installed() { root_of "$1"; is_installed_at "$ROOT_V" "$1" "${2:-}"; }

# current_node_major, current_libc: the running image's side of the fingerprint; test overrides in the header. The image's own Node
# by its path, never the first `node` on PATH: a project's stack (devenv) puts its own Node first, and an addon started from that
# folder would be reported as installed in a different environment although the image did not change.
current_node_major() {
    if [ "${SWARMBOX_TEST_NODE_MAJOR+set}" = set ]; then
        printf '%s' "$SWARMBOX_TEST_NODE_MAJOR"
        return 0
    fi
    "${SWARMBOX_TEST_NODE_BIN:-/usr/local/bin/node}" -v 2>/dev/null | sed -n 's/^v\([0-9]*\).*/\1/p' | head -n 1 || true
}
current_libc() {
    if [ -n "${SWARMBOX_TEST_LIBC:-}" ]; then
        printf '%s' "$SWARMBOX_TEST_LIBC"
    elif ldd --version 2>&1 | grep -qi musl; then
        printf musl
    else
        printf glibc
    fi
}
# node_of, libc_of: the same into NODE_V and LIBC_V, without a subshell when the test overrides are set.
node_of() {
    if [ "${SWARMBOX_TEST_NODE_MAJOR+set}" = set ]; then NODE_V=$SWARMBOX_TEST_NODE_MAJOR; else NODE_V=$(current_node_major); fi
}
libc_of() {
    if [ -n "${SWARMBOX_TEST_LIBC:-}" ]; then LIBC_V=$SWARMBOX_TEST_LIBC; else LIBC_V=$(current_libc); fi
}

# write_fingerprint FILE ARCH VERSION: the environment record.
write_fingerprint() {
    node_of
    libc_of
    printf 'ARCH=%s\nNODE_MAJOR=%s\nLIBC=%s\nVERSION=%s\n' "$2" "$NODE_V" "$LIBC_V" "$3" >"$1"
}

# run_installer NAME PREFIX VERSION ARCH: runs install.sh in HOME with the contract variables, its stdout sent to stderr, stdin
# closed, the lock descriptor closed, a private TMPDIR. With a usable entry in the host's addon cache (cache_for) it runs with
# ADDON_CACHE, and when that run fails it runs once more without it: a cache never fails an install that a download would not.
# Returns the installer's status.
run_installer() {
    rp_forget
    local name=$1 prefix=$2 version=$3 arch=$4 sha="" t="$WORK/tmp" ihome=""
    mkdir -p "$t"
    sha=${M[SHA256_$arch]:-}
    if [ "$IMAGE_MODE" -eq 1 ]; then
        ihome=$(home_at "$IMAGE_STATE" "$name")
        mkdir -p "$ihome" || return 1
    fi
    CACHE_V=
    [ "$IMAGE_MODE" -eq 1 ] || cache_for "$name" "$version" "$arch"
    if [ -n "$CACHE_V" ]; then
        echo "swarmbox-addon: $name ${CACHE_META[version]} is in the host's addon cache: installing it from there" >&2
        INSTALL_SOURCE=cache
        pset "$name" source cache
        installer_once "$prefix" "$version" "$arch" "$sha" "$t" "$ihome" "$CACHE_V" && return 0
        echo "swarmbox-addon: the install of $name from the addon cache failed: downloading it instead" >&2
    fi
    INSTALL_SOURCE=download
    pset "$name" source download
    local rc=0
    download_slot "$name" || return 1
    installer_once "$prefix" "$version" "$arch" "$sha" "$t" "$ihome" "" || rc=$?
    exec 8>&-
    return "$rc"
}

# download_slot NAME: takes one of the DOWNLOADS slots on descriptor 8 (the caller closes it), waiting up to LOCK_WAIT for one; while it
# waits the start's progress says NAME is queued again. Returns 1 when none came free.
download_slot() {
    local i waited=0 said=0
    mkdir -p "$LOCK_DIR" 2>/dev/null
    while :; do
        for ((i = 1; i <= DOWNLOADS; i++)); do
            exec 8>>"$LOCK_DIR/download.$i" || { echo "swarmbox-addon: cannot open the lock file $LOCK_DIR/download.$i" >&2; return 1; }
            if flock -n 8; then
                [ "$said" -eq 0 ] || pset "$1" state installing
                return 0
            fi
            exec 8>&-
        done
        if [ "$said" -eq 0 ]; then
            echo "swarmbox-addon: $DOWNLOADS other downloads are running (SWARMBOX_ADDONS_DOWNLOADS), $1 waits for one to end..." >&2
            pset "$1" state queued
            said=1
        fi
        if [ "$waited" -ge $((LOCK_WAIT * 2)) ]; then
            echo "swarmbox-addon: gave up waiting for a download slot after ${LOCK_WAIT}s" >&2
            return 1
        fi
        sleep 0.5
        waited=$((waited + 1))
    done
}
# installer_once PREFIX VERSION ARCH SHA TMPDIR IHOME CACHE [FETCH]: one run of MDIR/install.sh (IHOME empty: in HOME; CACHE empty: no
# ADDON_CACHE; FETCH: fetch mode, ADDON_FETCH).
installer_once() {
    (
        cd "${6:-$HOME}" || exit 1
        unset ADDON_SHA256 ADDON_CACHE ADDON_FETCH
        [ -z "$4" ] || export ADDON_SHA256=$4
        [ -z "$7" ] || export ADDON_CACHE=$7
        [ -z "${8:-}" ] || export ADDON_FETCH=$8
        export ADDON_PREFIX=$1 ADDON_VERSION=$2 ADDON_ARCH=$3 TMPDIR=$5
        exec env ${6:+"HOME=$6"} "$MDIR/install.sh"
    ) </dev/null >&2 9>&- 8>&- 7>&- 6>&-
}

# ---- the host's addon cache (docs/addons.md, "The addon cache") ----------------------------------------------------------
# <cache>/<name>/ holds `meta` (KEY=VALUE lines, read, never sourced), `SHA256SUMS` (of every file below files/) and `files/`, what
# the installer wrote in fetch mode (ADDON_FETCH), files/version being the version it resolved. Only an addon whose image manifest
# says PREFETCH takes part. Nothing in it is per box: prefetch runs in a throwaway container, with a scratch HOME and prefix.

# read_cache_meta FILE: fills CACHE_META from FILE; 1 when it cannot be read.
declare -A CACHE_META
read_cache_meta() {
    local line k
    CACHE_META=()
    [ -f "$1" ] && [ -r "$1" ] || return 1
    while IFS= read -r line || [ -n "$line" ]; do
        k=${line%%=*}
        [ "$k" != "$line" ] || continue
        [[ "$k" =~ ^[a-z0-9_]+$ ]] || continue
        CACHE_META[$k]=${line#*=}
    done <"$1"
}

# image_version: the SwarmBox version of this image (VERSION of the support folder) into IMG_VERSION_V, empty when unknown.
image_version() {
    IMG_VERSION_V=
    [ ! -r "$HOST_DIR/VERSION" ] || IFS= read -r IMG_VERSION_V <"$HOST_DIR/VERSION" || true
}

# cache_for NAME VERSION ARCH: sets CACHE_V to the files/ folder of NAME's cache entry when it may serve this install, else empty.
# Silent when the entry does not exist (nothing changes for a box without a cache); one line saying why an entry is not used.
# The checks: the image's manifest (never a user-level one) says PREFETCH; the entry is complete (meta, files/version, SHA256SUMS)
# and was fetched for this addon, architecture and libc; a pinned VERSION must be the one fetched, with the same SHA256_<arch>; a
# latest one must be no older than SWARMBOX_ADDONS_CACHE_MAX_AGE days (default 30; 0: never used); an addon whose vendor publishes no
# checksum (PREFETCH=unverified) must have been fetched by this SwarmBox version; every file must match SHA256SUMS. The installer
# then checks the vendor's own checksum again. A forced install of a latest addon (install --force, Update in the Studio) asks for the
# newest release, so it never takes the cache.
CACHE_V=
INSTALL_FORCE=0
cache_for() {
    local name=$1 version=$2 arch=$3 e=$ADDON_CACHE_ROOT/$1 why="" now age max
    CACHE_V=
    [ "$MLEVEL" = image ] || return 0
    [ -n "${M[PREFETCH]:-}" ] || return 0
    [ -e "$e" ] || return 0
    if ! read_cache_meta "$e/meta"; then
        why="it has no meta file (a prefetch that did not finish)"
    elif [ ! -f "$e/SHA256SUMS" ] || [ ! -f "$e/files/version" ]; then
        why="it is incomplete"
    elif [ "${CACHE_META[addon]:-}" != "$name" ] || [ "${CACHE_META[arch]:-}" != "$arch" ]; then
        why="it was fetched for ${CACHE_META[addon]:-another addon} on ${CACHE_META[arch]:-another architecture}"
    else
        libc_of
        if [ "${CACHE_META[libc]:-}" != "$LIBC_V" ]; then
            why="it was fetched for ${CACHE_META[libc]:-another libc}, not $LIBC_V"
        elif [ "$version" != latest ]; then
            if [ "${CACHE_META[version]:-}" != "$version" ]; then
                why="it holds ${CACHE_META[version]:-another version}, not $version"
            elif [ "${CACHE_META[sha256]:-}" != "${M[SHA256_$arch]:-}" ]; then
                why="its checksum is not the one the manifest records for $version"
            fi
        elif [ "$INSTALL_FORCE" -eq 1 ]; then
            why="a forced install of a latest addon gets the newest release"
        else
            max=${SWARMBOX_ADDONS_CACHE_MAX_AGE:-30}
            [[ "$max" =~ ^[0-9]+$ ]] || max=30
            now=${SWARMBOX_TEST_NOW:-$(date +%s)}
            if [[ ! "${CACHE_META[fetched]:-}" =~ ^[0-9]+$ ]]; then
                why="it has no fetch time"
            else
                age=$((now - CACHE_META[fetched]))
                [ "$age" -le $((max * 86400)) ] || why="it is $((age / 86400)) days old (the limit is $max, addons.cache_max_age)"
            fi
        fi
        if [ -z "$why" ] && [ "${M[PREFETCH]}" != verified ]; then
            image_version
            [ "${CACHE_META[swarmbox]:-}" = "$IMG_VERSION_V" ] \
                || why="its vendor publishes no checksum, and SwarmBox ${CACHE_META[swarmbox]:-unknown} fetched it, not ${IMG_VERSION_V:-this one}"
        fi
        if [ -z "$why" ] && ! (cd "$e/files" && sha256sum --quiet --strict -c ../SHA256SUMS) >/dev/null 2>&1; then
            why="its files do not match its checksums (corrupt or partial)"
        fi
    fi
    if [ -n "$why" ]; then
        echo "swarmbox-addon: the addon cache of $name is not used: $why" >&2
        return 0
    fi
    CACHE_V=$e/files
}

# prefetch_one NAME ROOT: runs NAME's installer in fetch mode into a new entry beside ROOT/NAME and renames it into place when it is
# complete. The installer gets a scratch HOME and ADDON_PREFIX, both thrown away. Returns 1 when it failed (the old entry stays).
prefetch_one() {
    local name=$1 root=$2 arch new scratch v status=0 size
    if ! find_manifest "$name" image; then
        echo "swarmbox-addon: $FIND_ERR" >&2
        return 1
    fi
    if [ -z "${M[PREFETCH]:-}" ]; then
        echo "swarmbox-addon: $name: nothing to prefetch (its installer takes nothing from a cache)" >&2
        return 0
    fi
    arch_of || { echo "swarmbox-addon: this machine's architecture is not supported: only amd64 and arm64" >&2; return 1; }
    arch=$ARCH_V
    libc_of
    image_version
    new=$root/.$name.new.$$
    scratch=$WORK/prefetch-$name
    rm -rf "$new" "$scratch"
    mkdir -p "$new/files" "$scratch/home" "$scratch/prefix" "$scratch/tmp" || return 1
    echo "swarmbox-addon: prefetching $name (${M[VERSION]})" >&2
    installer_once "$scratch/prefix" "${M[VERSION]}" "$arch" "${M[SHA256_$arch]:-}" "$scratch/tmp" "$scratch/home" "" "$new/files" \
        || status=$?
    v=
    [ ! -f "$new/files/version" ] || IFS= read -r v <"$new/files/version" || true
    if [ "$status" -eq 0 ] && ! version_ok "$v"; then
        echo "swarmbox-addon: the installer of $name fetched but wrote no valid files/version" >&2
        status=1
    fi
    if [ "$status" -eq 0 ]; then
        (cd "$new/files" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum) >"$new/SHA256SUMS" || status=1
    fi
    if [ "$status" -ne 0 ]; then
        rm -rf "$new" "$scratch"
        echo "swarmbox-addon: the prefetch of $name failed: the cache keeps what it had" >&2
        return 1
    fi
    printf 'addon=%s\nversion=%s\nrequested=%s\narch=%s\nlibc=%s\nfetched=%s\nswarmbox=%s\nprefetch=%s\nsha256=%s\n' \
        "$name" "$v" "${M[VERSION]}" "$arch" "$LIBC_V" "${SWARMBOX_TEST_NOW:-$(date +%s)}" "$IMG_VERSION_V" "${M[PREFETCH]}" \
        "${M[SHA256_$arch]:-}" >"$new/meta"
    rm -rf "$scratch" "$root/.$name.old.$$"
    if [ -e "$root/$name" ]; then
        mv -T "$root/$name" "$root/.$name.old.$$" || { rm -rf "$new"; return 1; }
    fi
    mv -T "$new" "$root/$name" || { rm -rf "$new"; return 1; }
    rm -rf "$root/.$name.old.$$"
    size=$(du -sm "$root/$name" 2>/dev/null | cut -f1)
    echo "swarmbox-addon: $name $v is in the addon cache (${size:-?} MiB)" >&2
}

# prefetch --to DIR NAME...: every NAME in turn; exit 1 when one failed (the others are still fetched).
cmd_prefetch() {
    local root="" name failed=0
    local -a names=()
    while [ $# -gt 0 ]; do
        case "$1" in
            --to) [ $# -ge 2 ] || usage "prefetch: --to needs a folder"; root=$2; shift 2 ;;
            --with) usage "prefetch: --with is read on the host (swarmbox addon prefetch --with), which names the addons here" ;;
            -*) usage "prefetch: unknown option '$1'" ;;
            *) check_addon_name "$1"; names+=("$1"); shift ;;
        esac
    done
    [ -n "$root" ] || usage "prefetch: --to DIR is required (on the host: swarmbox addon prefetch)"
    [ "${#names[@]}" -gt 0 ] || usage "prefetch: name at least one addon"
    if [ ! -d "$root" ] || [ ! -w "$root" ]; then
        echo "swarmbox-addon: the cache folder $root is not a writable folder" >&2
        exit 1
    fi
    for name in "${names[@]}"; do   # find_manifest makes WORK, the scratch of prefetch_one
        prefetch_one "$name" "$root" || failed=1
    done
    exit "$failed"
}

# install_locked NAME VERSION FORCE ANNOUNCE: the install itself; the caller holds the lock. Returns 0 on success (also when it was
# already installed), 1 on failure with nothing left behind.
install_locked() {
    rp_forget
    local name=$1 version=$2 force=$3 announce=$4 arch update ndir c final tmp status first_new="" probe
    update=${M[UPDATE]:-managed}
    INSTALL_FORCE=$force
    if ! arch_of; then
        echo "swarmbox-addon: this machine's architecture (${SWARMBOX_TEST_ARCH:-$(uname -m)}) is not supported: only amd64 and arm64" >&2
        return 1
    fi
    arch=$ARCH_V
    if [ "$update" = self ]; then
        if [ -z "$version" ]; then
            version=${M[VERSION]}
        fi
        if [ "$force" -eq 0 ] && [ "$version" = "${M[VERSION]}" ] && is_installed "$name"; then
            echo "swarmbox-addon: $name is already installed" >&2
            return 0
        fi
    else
        [ -n "$version" ] || version=${M[VERSION]}
        if [ "$force" -eq 0 ] && [ "$(readlink "$TDIR/$name/current" 2>/dev/null)" = "$version" ] && is_installed "$name"; then
            echo "swarmbox-addon: $name is already installed ($version)" >&2
            return 0
        fi
    fi
    ndir=$TDIR/$name
    # the topmost folder this call will create (none when $ndir exists): undo_dirs removes the empty chain down from it
    probe=$ndir
    while [ ! -e "$probe" ]; do
        first_new=$probe
        dir_of "$probe"
        probe=$DIR_V
    done
    mkdir -p "$ndir" || { echo "swarmbox-addon: cannot create $ndir" >&2; return 1; }
    # undo: remove what this call created and left empty (a failed install leaves the tree as it was)
    undo_dirs() {
        local d=$ndir
        [ -n "$first_new" ] || return 0
        while rmdir "$d" 2>/dev/null; do
            [ "$d" != "$first_new" ] || break
            dir_of "$d"
            d=$DIR_V
        done
    }
    echo "$announce" >&2
    if [ "$update" = self ]; then
        [ "$version" = "${M[VERSION]}" ] || echo "swarmbox-addon: note: $name updates itself, so $version will move on to newer releases unless its updater is turned off (6.7)" >&2
        tmp=$ndir/.staging.$$
        rm -rf "$tmp"
        mkdir -p "$tmp"
        status=0
        run_installer "$name" "$tmp" "$version" "$arch" || status=$?
        if [ "$status" -ne 0 ]; then
            rm -rf "$tmp"
            [ "$IMAGE_MODE" -eq 0 ] || rm -rf "${ndir:?}/home"
            undo_dirs
            echo "swarmbox-addon: the install of $name failed (installer exit $status). Nothing was recorded; the next call retries." >&2
            return 1
        fi
        write_fingerprint "$tmp/.swarmbox-env" "$arch" "$version"
        for c in ${M[COMMANDS]}; do
            status=0
            real_command_at_v "$TDIR" "$name" "$c" || status=$?
            if [ "$status" -ne 0 ]; then
                rm -rf "$tmp"
                [ "$IMAGE_MODE" -eq 0 ] || rm -rf "${ndir:?}/home"
                undo_dirs
                if [ "$status" -eq 2 ]; then
                    echo "swarmbox-addon: after the install of $name, $(home_at "$TDIR" "$name")/.local/bin/$c resolves to swarmbox-shim: refusing to record it (it would call itself forever)" >&2
                else
                    echo "swarmbox-addon: the installer of $name finished but $(home_at "$TDIR" "$name")/.local/bin/$c is missing or not executable. Nothing was recorded; the next call retries." >&2
                fi
                return 1
            fi
        done
        if [ -e "$ndir/self" ]; then
            mv -T "$ndir/self" "$ndir/.old.$$" && mv -T "$tmp" "$ndir/self"
            rm -rf "$ndir/.old.$$"
        else
            mv -T "$tmp" "$ndir/self"
        fi
        rp_forget
        echo "swarmbox-addon: $name installed" >&2
        return 0
    fi
    # managed
    final=$ndir/$version
    local existed=0 build
    build=$final
    # a staging folder left by an install that was cut short (the box stopped): nothing uses it, and this call holds the lock
    rm -rf "$ndir/.$version.new."*
    if [ -d "$final" ] && [ "$force" -eq 0 ]; then
        existed=1
        if [ ! -f "$final/.swarmbox-env" ] || ! version_dir_complete "$final"; then
            rm -rf "$final"
            existed=0
        fi
    elif [ -f "$final/.swarmbox-env" ] && version_dir_complete "$final"; then
        # a forced install over a complete one (refresh, Update in the Studio, install --force) is built beside it and swapped in at the
        # end: a session of the addon that is running keeps its files, and a failed install leaves the old one in use
        build=$ndir/.$version.new.$$
    else
        rm -rf "$final"
    fi
    if [ "$existed" -eq 0 ]; then
        mkdir -p "$build"
        # an update (sync): the data folders of the old version (KEEP) move in first, so the installer finds what it would download
        [ -z "$CARRY_FROM" ] || carry_keep "$CARRY_FROM" "$build"
        status=0
        run_installer "$name" "$build" "$version" "$arch" || status=$?
        if [ "$status" -ne 0 ]; then
            carry_back "$build"
            rm -rf "$build"
            undo_dirs
            if [ "$build" = "$final" ]; then
                echo "swarmbox-addon: the install of $name failed (installer exit $status). Nothing was installed; the next call retries." >&2
            else
                echo "swarmbox-addon: the install of $name failed (installer exit $status). The one it has stays in use." >&2
            fi
            return 1
        fi
        for c in ${M[COMMANDS]}; do
            if [ ! -f "$build/bin/$c" ] || [ ! -x "$build/bin/$c" ]; then
                carry_back "$build"
                rm -rf "$build"
                undo_dirs
                echo "swarmbox-addon: the installer of $name finished but bin/$c is missing or not executable. Nothing was installed; the next call retries." >&2
                return 1
            fi
        done
        write_fingerprint "$build/.swarmbox-env" "$arch" "$version"
        if [ "$build" != "$final" ]; then
            # two renames: between them the version folder is missing for an instant (a call that starts then waits for this lock)
            rm -rf "$ndir/.$version.old.$$"
            if ! mv -T "$final" "$ndir/.$version.old.$$" || ! mv -T "$build" "$final"; then
                [ -e "$final" ] || mv -T "$ndir/.$version.old.$$" "$final" 2>/dev/null || true
                rm -rf "$build"
                echo "swarmbox-addon: cannot move the new install of $name into place: the one it has stays in use" >&2
                return 1
            fi
            rm -rf "$ndir/.$version.old.$$"
        fi
    fi
    tmp=$ndir/.current.$$
    rm -f "$tmp"
    if ln -s "$version" "$tmp" && mv -T "$tmp" "$ndir/current"; then
        rp_forget
        echo "swarmbox-addon: $name $version installed" >&2
        return 0
    fi
    rm -f "$tmp"
    echo "swarmbox-addon: cannot move the current link of $name" >&2
    return 1
}

# ---- update of a pinned addon (sync) -----------------------------------------------------------------------------
# The image names the version of a pinned managed addon (VERSION). After `swarmbox update` it may name another one than the workspace
# holds: the update installs it, moves the KEEP folders of the old version (data such as downloaded models, not program) into the new
# one before its installer runs, so nothing is downloaded again, then deletes the old version. It never runs beside a service of the
# addon: at box start `prepare` leaves an addon that waits for its update alone (no service of it starts on the old files), and `sync`,
# in the background of serve step 12, updates it and then prepares it (with the new version, or the old one when the update failed).

# behind NAME: with M loaded and TDIR set, true when NAME is a pinned managed addon whose workspace install is another version than the
# image names; BEHIND_CUR is that version. A floating (latest) or self-updating addon is never behind: its updates are its own.
BEHIND_CUR=
behind() {
    local cur
    BEHIND_CUR=
    [ "${M[UPDATE]:-managed}" != self ] || return 1
    [ "${M[VERSION]:-latest}" != latest ] || return 1
    cur=$(readlink "$TDIR/$1/current" 2>/dev/null) || return 1
    [ -n "$cur" ] && [ "$cur" != "${M[VERSION]}" ] || return 1
    BEHIND_CUR=$cur
}

# carry_keep OLD NEW: moves every KEEP folder of M from the version folder OLD into NEW (only one NEW does not have yet); CARRIED lists
# them for carry_back.
CARRY_FROM=
CARRIED=()
carry_keep() {
    local k
    CARRIED=()
    for k in ${M[KEEP]:-}; do
        if [ ! -d "$1/$k" ] || [ -L "$1/$k" ]; then continue; fi
        [ ! -e "$2/$k" ] || continue
        if mv -T "$1/$k" "$2/$k"; then
            CARRIED+=("$k")
            echo "swarmbox-addon: kept $k from ${1##*/}" >&2
        fi
    done
}
# carry_back NEW: a failed update gives the moved folders back to the old version (CARRY_FROM), before NEW is deleted.
carry_back() {
    local k
    [ -n "$CARRY_FROM" ] || return 0
    for k in "${CARRIED[@]}"; do
        [ -e "$CARRY_FROM/$k" ] || mv -T "$1/$k" "$CARRY_FROM/$k" || true
    done
    CARRIED=()
}

# prune_versions NAME: deletes the version folders of NAME in TDIR other than `current` (what an update replaced).
prune_versions() {
    local cur d
    cur=$(readlink "$TDIR/$1/current" 2>/dev/null) || return 0
    [ -n "$cur" ] || return 0
    for d in "$TDIR/$1"/*/; do
        d=${d%/}
        [ ! -L "$d" ] || continue                       # the current link itself
        [ "${d##*/}" != "$cur" ] || continue
        [ -f "$d/.swarmbox-env" ] || continue           # only a version folder
        rm -rf "$d" && echo "swarmbox-addon: removed $1 ${d##*/} (replaced by $cur)" >&2
    done
}

# update_locked NAME: with the lock held and M loaded, updates NAME when it is behind the image. 0 when it was updated or is not behind,
# 1 when the update failed (the old version stays in use).
update_locked() {
    local name=$1 old
    behind "$name" || return 0
    old=$BEHIND_CUR
    CARRY_FROM=$TDIR/$name/$old
    # an update cut short (the box stopped) left the new folder incomplete, with the KEEP folders in it: they go back first, so the
    # install that deletes that folder does not delete them
    [ -f "$TDIR/$name/${M[VERSION]}/.swarmbox-env" ] || carry_keep "$TDIR/$name/${M[VERSION]}" "$CARRY_FROM"
    if install_locked "$name" "${M[VERSION]}" 0 "Updating $name from $old to ${M[VERSION]}, the version of the image..."; then
        # the new version was already complete (installed before with --version): what it lacks of KEEP still comes over
        carry_keep "$CARRY_FROM" "$TDIR/$name/${M[VERSION]}"
        CARRY_FROM=
        CARRIED=()
        prune_versions "$name"
        return 0
    fi
    CARRY_FROM=
    echo "swarmbox-addon: $name stays at $old" >&2
    return 1
}

# version_dir_complete DIR: every COMMANDS command of M is executable in DIR/bin.
version_dir_complete() {
    local c
    for c in ${M[COMMANDS]}; do
        [ -f "$1/bin/$c" ] && [ -x "$1/bin/$c" ] || return 1
    done
}

# take_lock NAME: opens the lock of addon NAME on descriptor 9 and waits for it. Returns 1 on failure.
take_lock() {
    rp_forget
    local f=$LOCK_DIR/addon.$1
    mkdir -p "$LOCK_DIR" 2>/dev/null
    if ! exec 9>>"$f"; then
        echo "swarmbox-addon: cannot open the lock file $f" >&2
        return 1
    fi
    if ! flock -n 9; then
        echo "swarmbox-addon: another install of $1 is running, waiting for it..." >&2
        if ! flock -w "$LOCK_WAIT" 9; then
            echo "swarmbox-addon: gave up waiting for the install lock $f after ${LOCK_WAIT}s" >&2
            exec 9>&-
            return 1
        fi
    fi
}
drop_lock() { exec 9>&-; }

# ensure_installed NAME COMMAND ANNOUNCE: the install path shared by run (COMMAND set) and install. Checks without the lock first,
# then again under it (a second shell that waited finds it done). Returns 0 installed, 1 failed.
ensure_installed() {
    local name=$1 cmd=$2 announce=$3 rc=0
    if is_installed "$name" "$cmd"; then return 0; fi
    take_lock "$name" || return 1
    if is_installed "$name" "$cmd"; then
        drop_lock
        return 0
    fi
    install_locked "$name" "" 0 "$announce" || rc=1
    drop_lock
    [ "$rc" -ne 0 ] || prepare_after_install "$name"
    return "$rc"
}

# The state folder of the level in use, or exit 1; the manifest of NAME (sets M and MDIR), or exit 1.
need_tdir() { dirs_values || { echo "swarmbox-addon: cannot find dirs.sh" >&2; exit 1; }; TDIR=$D_ADDONS; }
need_manifest() { find_manifest "$1" || { echo "swarmbox-addon: $FIND_ERR" >&2; exit 1; }; }

check_addon_name() {
    if [[ ! "${1:-}" =~ $NAME_RE ]]; then
        echo "swarmbox-addon: '${1:-}' is not an addon name (lowercase letters, digits, - and _)" >&2
        exit 64
    fi
}

cmd_install() {
    local name version="" force=0
    [ $# -ge 1 ] || usage
    name=$1
    shift
    check_addon_name "$name"
    while [ $# -gt 0 ]; do
        case "$1" in
            --version)
                [ $# -ge 2 ] || usage
                version=$2
                if ! version_ok "$version"; then
                    echo "swarmbox-addon: '$version' is not a version name" >&2
                    exit 64
                fi
                shift 2 ;;
            --force) force=1; shift ;;
            --image) IMAGE_MODE=1; shift ;;
            *) usage ;;
        esac
    done
    need_tdir
    [ "$IMAGE_MODE" -eq 0 ] || TDIR=$IMAGE_STATE
    need_manifest "$name"
    if [ -n "$version" ] && [ -n "${M[SHA256_amd64]:-}" ] && [ "$version" != "${M[VERSION]:-}" ]; then
        echo "swarmbox-addon: $name is pinned to ${M[VERSION]}: its checksum is recorded for that version only, so no other version can be installed" >&2
        exit 1
    fi
    install_one "$name" "$version" "$force" || exit 69
}

# install_one NAME VERSION FORCE: the install of cmd_install and of startup, with M loaded and TDIR set: under NAME's lock, then its
# prepare. INSTALL_SOURCE says where it came from: cache, download, or present (nothing to install). Returns 1 on failure.
install_one() {
    local name=$1 version=$2 force=$3 rc=0
    INSTALL_SOURCE=present
    take_lock "$name" || return 1
    if [ "$IMAGE_MODE" -eq 0 ] && [ -z "$version" ] && [ "$force" -eq 0 ] && behind "$name"; then
        # installed, but the image names another version: this install is its update (the data kept, the old version deleted)
        update_locked "$name" || rc=1
    else
        install_locked "$name" "$version" "$force" "Installing $name..." || rc=1
    fi
    drop_lock
    [ "$rc" -eq 0 ] || return 1
    # at build (--image) prepare.sh does not run: it renders files in the workspace home, which serve step 7 does at start
    [ "$IMAGE_MODE" -eq 1 ] || prepare_after_install "$name"
}

cmd_run() {
    local name cmd real status c found=0 root
    [ $# -ge 2 ] || usage
    name=$1
    cmd=$2
    shift 2
    if [ $# -gt 0 ]; then
        [ "$1" = -- ] || usage
        shift
    fi
    check_addon_name "$name"
    need_tdir
    need_manifest "$name"
    for c in ${M[COMMANDS]}; do [ "$c" != "$cmd" ] || found=1; done
    if [ "$found" -ne 1 ]; then
        echo "swarmbox-addon: '$name' does not provide the command '$cmd'" >&2
        exit 64
    fi
    ensure_installed "$name" "$cmd" "Installing $name (first use)..." || exit 69
    fp_gate "$name" || exit 69
    status=0
    real_command_v "$name" "$cmd" || status=$?
    real=$RC_PATH
    if [ "$status" -ne 0 ]; then
        if [ "$status" -eq 2 ]; then
            echo "swarmbox-addon: '$cmd' of $name resolves to swarmbox-shim: refusing to run it (it would call itself forever)" >&2
        else
            echo "swarmbox-addon: $name is installed but '$cmd' cannot be found" >&2
        fi
        exit 69
    fi
    if [ "${M[UPDATE]:-managed}" != self ]; then
        root_of "$name"
        OUTSIDE_PATH="$ROOT_V/$name/current/bin:$OUTSIDE_PATH"
    fi
    cleanup
    WORK=
    exec 9>&-
    export PATH=$OUTSIDE_PATH
    exec "$real" "$@"
}

# where NAME COMMAND: prints the path of the real program of an install that is complete, without installing anything. Exit 1 when the
# addon is not installed (the shim does not count). For who must know whether an addon is really there (the blocks that wait for theirs).
cmd_where() {
    local name cmd found=0 c
    [ $# -eq 2 ] || usage
    name=$1
    cmd=$2
    check_addon_name "$name"
    need_tdir
    find_manifest "$name" 2>/dev/null || exit 1
    for c in ${M[COMMANDS]}; do [ "$c" != "$cmd" ] || found=1; done
    [ "$found" -eq 1 ] || exit 1
    is_installed "$name" "$cmd" || exit 1
    real_command "$name" "$cmd" || exit 1
    echo
}

cmd_update() {
    local name real status words
    [ $# -eq 1 ] || usage
    name=$1
    check_addon_name "$name"
    need_tdir
    need_manifest "$name"
    if [ "${M[UPDATE]:-managed}" != self ]; then
        if [ "${M[VERSION]:-latest}" = latest ]; then
            echo "swarmbox-addon: $name is a managed addon that follows the newest release: \`swarmbox addon repair\` installs it again." >&2
        else
            echo "swarmbox-addon: $name is pinned: its version comes with the image, and the box start updates it after \`swarmbox update\` (now: \`swarmbox-addon sync $name\`)." >&2
        fi
        exit 1
    fi
    if ! is_installed "$name"; then
        echo "swarmbox-addon: $name is not installed: nothing to update (swarmbox addon install $name)" >&2
        exit 1
    fi
    # shellcheck disable=SC2206  # the manifest's own words, split on blanks on purpose
    words=(${M[UPDATE_CMD]})
    if [ "${#words[@]}" -eq 0 ]; then
        echo "swarmbox-addon: $name has an empty UPDATE_CMD" >&2
        exit 1
    fi
    # the first word is resolved to the real program when the addon provides it (never through the shim)
    status=0
    real_command_v "$name" "${words[0]}" || status=$?
    real=$RC_PATH
    [ "$status" -eq 0 ] && words[0]=$real
    echo "swarmbox-addon: running: ${M[UPDATE_CMD]}" >&2
    "${words[@]}" >&2 </dev/null || exit $?
}

cmd_list() {
    [ $# -eq 0 ] || usage
    need_tdir
    local udir lvl root d name state cur seen=" " rows=()
    printf '%-16s %-8s %-8s %-6s %-22s %s\n' NAME VERSION UPDATE LEVEL STATE DESCRIPTION
    for lvl in user image; do
        if [ "$lvl" = user ]; then root=$(user_addons_dir) || continue; else root=$IMAGE_ADDONS; fi
        [ -d "$root" ] || continue
        for d in "$root"/*/; do
            [ -d "$d" ] || continue
            d=${d%/}
            name=${d##*/}
            case "$seen" in *" $name "*) continue ;; esac   # the user level wins over the image level
            seen="$seen$name "
            if ! load_manifest "$d"; then
                state="manifest broken ($LOAD_ERR)"
                M[VERSION]="?"
                M[DESCRIPTION]=""
                M[UPDATE]="?"
            elif [ "${M[UPDATE]:-managed}" = self ]; then
                if is_installed "$name"; then
                    state="installed (self)"
                elif root_of "$name" && [ -f "$ROOT_V/$name/self/.swarmbox-env" ]; then
                    state="needs reinstall (the command is missing)"
                else
                    state="not installed"
                fi
            else
                root_of "$name"
                cur=$(readlink "$ROOT_V/$name/current" 2>/dev/null || true)
                if [ -z "$cur" ]; then
                    state="not installed"
                elif ! is_installed "$name"; then
                    state="needs reinstall ($cur is incomplete)"
                elif behind "$name"; then
                    state="update pending ($cur)"
                else
                    state="installed ($cur)"
                fi
            fi
            rows+=("$(printf '%-16s %-8s %-8s %-6s %-22s %s' "$name" "${M[VERSION]:-?}" "${M[UPDATE]:-managed}" "$lvl" "$state" "${M[DESCRIPTION]:-}")")
        done
    done
    [ "${#rows[@]}" -eq 0 ] || printf '%s\n' "${rows[@]}" | LC_ALL=C sort
}

# ---- prepare ----------------------------------------------------------------------------------------
# prepare_addon NAME: prepares NAME (find_manifest has set MDIR), in order: an agent's agent/mcp.sh (the box's MCP servers in the
# agent's own format), its agent/settings.json (its default settings, seeded once by the registry: `swarmbox_agents.py seed`), then
# <manifest dir>/prepare.sh. Each runs with bash (no executable bit needed), in $HOME, stdin closed, stdout sent to stderr (stdout
# belongs to the caller), under `timeout` (SWARMBOX_PREPARE_TIMEOUT seconds, default 60; a hang is a failure, never a stop). Exports
# SWARMBOX_ADDON_NAME, SWARMBOX_ADDON_DIR and SWARMBOX_MCP_FILE (the box's list). Each failure prints ONE line on stderr,
# "prepare-failed: <name>: <reason>", which `serve` turns into one health line, and the call returns 1. Nothing to prepare: returns 0
# and prints nothing.
PREPARE_TIMEOUT=${SWARMBOX_PREPARE_TIMEOUT:-60}
prepare_addon() {
    local name=$1 dir=$MDIR status step lib failed=0 what mcp_file aid steps="mcp seed prepare"
    [ "$PREPARE_MCP_ONLY" -eq 0 ] || steps=mcp
    # the box's list of MCP servers (swarmbox-mcp): read from dirs.sh in a subshell of its own, so that the folders the caller set stay.
    # An agent named by a server's `agents` has a list of its own, mcp-agents/<agent id>.json (the servers of every agent and its own).
    if dirs_values; then mcp_file=$D_DATA/mcp-servers.json; else mcp_file=; fi
    if [ -n "$mcp_file" ] && [ -f "$dir/agent/agent.conf" ]; then
        aid=$(sed -n 's/^ID="\{0,1\}\([a-z0-9][a-z0-9_-]*\)"\{0,1\}$/\1/p' "$dir/agent/agent.conf" | head -n 1)
        [ -n "$aid" ] && [ -f "$D_DATA/mcp-agents/$aid.json" ] && mcp_file=$D_DATA/mcp-agents/$aid.json
    fi
    for step in $steps; do
        case $step in
            mcp) [ -f "$dir/agent/mcp.sh" ] || continue; what="agent/mcp.sh" ;;
            seed) [ -f "$dir/agent/settings.json" ] || continue; what="agent/settings.json"
                if ! lib=$(agents_lib) || ! command -v python3 >/dev/null 2>&1; then
                    echo "prepare-failed: $name: its default settings cannot be seeded (python3 or swarmbox_agents.py is missing)" >&2
                    failed=1
                    continue
                fi ;;
            prepare) [ -f "$dir/prepare.sh" ] || continue; what="prepare.sh" ;;
        esac
        status=0
        (
            cd "$HOME" || exit 1
            export SWARMBOX_ADDON_NAME=$name SWARMBOX_ADDON_DIR=$dir SWARMBOX_MCP_FILE=$mcp_file
            case $step in
                mcp) exec timeout -k 2 "$PREPARE_TIMEOUT" bash "$dir/agent/mcp.sh" ;;
                seed) exec timeout -k 2 "$PREPARE_TIMEOUT" python3 -I "$lib" seed "$dir" ;;
                *) exec timeout -k 2 "$PREPARE_TIMEOUT" bash "$dir/prepare.sh" ;;
            esac
        ) </dev/null >&2 9>&- || status=$?
        [ "$status" -eq 0 ] && continue
        failed=1
        if [ "$status" -eq 124 ]; then
            echo "prepare-failed: $name: $what timed out after ${PREPARE_TIMEOUT}s" >&2
        else
            echo "prepare-failed: $name: $what failed (exit $status)" >&2
        fi
    done
    return "$failed"
}

# has_prepare DIR: the addon in DIR has something to prepare (prepare.sh, or an agent's mcp.sh or settings.json)
has_prepare() {
    [ -f "$1/prepare.sh" ] || [ -f "$1/agent/mcp.sh" ] || [ -f "$1/agent/settings.json" ]
}

# declared_with NAME: true when NAME is in SWARMBOX_WITH (separated by commas or blanks).
declared_with() {
    local w
    for w in ${SWARMBOX_WITH//,/ }; do
        [ "$w" != "$1" ] || return 0
    done
    return 1
}

# regen_agents: rewrite <run>/agents.json after an install or a remove (an addon may be an agent). Best effort and silent: the readers of
# the registry compute it from the manifests when the file is stale.
regen_agents() {
    command -v swarmbox-agents >/dev/null 2>&1 || return 0
    swarmbox-agents generate >/dev/null 2>&1 || true
}

# prepare_after_install NAME: after a successful install; a failure is reported, never fatal (the addon is installed). Under the prepare
# lock (descriptor 6), so that installs that end together do not run their prepare.sh or rewrite the registry at the same time.
prepare_after_install() {
    mkdir -p "$LOCK_DIR" 2>/dev/null
    if exec 6>>"$LOCK_DIR/prepare"; then flock -w "$LOCK_WAIT" 6 || true; fi
    regen_agents
    find_manifest "$1" 2>/dev/null && { prepare_addon "$1" || true; }
    exec 6>&-
    return 0
}

cmd_prepare() {
    PREPARE_MCP_ONLY=0
    if [ "${1:-}" = --mcp ]; then PREPARE_MCP_ONLY=1; shift; fi
    [ $# -eq 0 ] || usage
    need_tdir
    local udir="" root d name failed=0 ldir
    udir=$(user_addons_dir) || udir=""
    local -a names
    mapfile -t names < <(
        for root in "$udir" "$IMAGE_ADDONS"; do
            [ -d "$root" ] || continue
            for d in "$root"/*/; do
                [ -f "${d}prepare.sh" ] || [ -f "${d}addon.conf" ] || continue
                d=${d%/}
                printf '%s\n' "${d##*/}"
            done
        done | LC_ALL=C sort -u
    )
    for name in "${names[@]}"; do
        if ! find_manifest "$name" 2>/dev/null; then
            # a broken manifest: only an addon that ships a prepare.sh is a failure
            ldir=$IMAGE_ADDONS/$name
            [ -n "$udir" ] && [ -f "$udir/$name/addon.conf" ] && ldir=$udir/$name
            if [ -f "$ldir/prepare.sh" ]; then
                echo "prepare-failed: $name: its manifest is broken (run swarmbox addon check)" >&2
                failed=1
            fi
            continue
        fi
        has_prepare "$MDIR" || continue
        [ "$PREPARE_MCP_ONLY" -eq 0 ] || [ -f "$MDIR/agent/mcp.sh" ] || continue
        if behind "$name" && [ "$PREPARE_BEHIND" -eq 0 ]; then
            # its update runs in the background (sync, serve step 12), which prepares it after: no service of it on the old files meanwhile
            echo "swarmbox-addon: $name waits for its update ($BEHIND_CUR to ${M[VERSION]}): swarmbox addon update prepares it" >&2
            continue
        fi
        if declared_with "$name" || is_installed "$name"; then
            prepare_addon "$name" || failed=1
        fi
    done
    return "$failed"
}
PREPARE_BEHIND=0
PREPARE_MCP_ONLY=0

# addon_names: the name of every manifest of both levels, once each, sorted.
addon_names() {
    local udir root d
    udir=$(user_addons_dir) || udir=""
    for root in "$udir" "$IMAGE_ADDONS"; do
        [ -d "$root" ] || continue
        for d in "$root"/*/; do
            [ -f "${d}addon.conf" ] || continue
            d=${d%/}
            printf '%s\n' "${d##*/}"
        done
    done | LC_ALL=C sort -u
}

# sync [NAME]: updates every installed pinned addon that is behind the image (or only NAME), one after another, each under the lock, then
# prepares the addons once (an updated one starts its service; one whose update failed starts it with its old version). Exit 0, or 1
# when an update failed; nothing behind is a quiet 0.
cmd_sync() {
    local only="" name failed=0 tried=0
    [ $# -le 1 ] || usage
    if [ $# -eq 1 ]; then only=$1; check_addon_name "$only"; fi
    need_tdir
    local -a names
    if [ -n "$only" ]; then
        need_manifest "$only"
        names=("$only")
    else
        mapfile -t names < <(addon_names)
    fi
    for name in "${names[@]}"; do
        find_manifest "$name" 2>/dev/null || continue
        behind "$name" || continue
        tried=1
        take_lock "$name" || { failed=1; continue; }
        find_manifest "$name" 2>/dev/null && update_locked "$name" || failed=1
        drop_lock
    done
    [ -z "$only" ] || [ "$tried" -eq 1 ] || echo "swarmbox-addon: $only is at the version of the image, nothing to update" >&2
    if [ "$tried" -eq 1 ]; then
        regen_agents
        PREPARE_BEHIND=1
        cmd_prepare || true
    fi
    return "$failed"
}

# ---- refresh of an addon that follows the newest release ------------------------------------------------------------------
# A managed addon with VERSION=latest is installed at the newest release of the moment, and its program's own updater
# cannot write where SwarmBox put it. Its newest.sh says whether its vendor has a newer release: run with ADDON_PREFIX (the install in
# use), a scratch TMPDIR and HOME, it prints one line `INSTALLED NEWEST` (two versions) and exits 0; any other exit, or a line that is
# not two versions, means it cannot tell (offline: nothing happens). When they differ, refresh installs again (a forced install: built
# beside the one in use and swapped in, never from the host's addon cache), then prepares the addon. serve runs it at box start, after
# step 12, and once a day (addons.auto_update).

# newest_of NAME: with M, MDIR and TDIR set, runs MDIR/newest.sh for the install of NAME; NEWEST_CUR and NEWEST_NEW are its two versions.
# Returns 1 when it cannot tell (NEWEST_WHY says why).
NEWEST_TIMEOUT=${SWARMBOX_TEST_NEWEST_TIMEOUT:-120}
newest_of() {
    local name=$1 out status=0 t="$WORK/newest-$1"
    NEWEST_CUR='' NEWEST_NEW='' NEWEST_WHY=''
    rm -rf "$t"
    mkdir -p "$t/home" "$t/tmp" || { NEWEST_WHY="cannot create a scratch folder"; return 1; }
    out=$(
        cd "$t/home" || exit 1
        exec env ADDON_PREFIX="$TDIR/$name/current" TMPDIR="$t/tmp" HOME="$t/home" timeout -k 2 "$NEWEST_TIMEOUT" bash "$MDIR/newest.sh"
    ) </dev/null 9>&- 8>&- 7>&- 6>&- || status=$?
    rm -rf "$t"
    if [ "$status" -ne 0 ]; then
        if [ "$status" -eq 124 ]; then NEWEST_WHY="newest.sh timed out after ${NEWEST_TIMEOUT}s"; else NEWEST_WHY="newest.sh failed (exit $status)"; fi
        return 1
    fi
    read -r NEWEST_CUR NEWEST_NEW _ <<< "$out"
    if ! version_ok "$NEWEST_CUR" || ! version_ok "$NEWEST_NEW"; then
        NEWEST_WHY="newest.sh printed '${out%%$'\n'*}', not two versions"
        NEWEST_CUR='' NEWEST_NEW=''
        return 1
    fi
}

# refresh [NAME]: every installed addon of the workspace that follows the newest release and ships newest.sh (or only NAME), one after
# another. Exit 0, or 1 when an update failed (it keeps the version it had); an addon whose newest release cannot be read is skipped
# with one line on stderr, not a failure (the box may be offline).
cmd_refresh() {
    local only="" name failed=0 rc
    [ $# -le 1 ] || usage
    if [ $# -eq 1 ]; then only=$1; check_addon_name "$only"; fi
    need_tdir
    local -a names
    if [ -n "$only" ]; then
        need_manifest "$only"
        names=("$only")
    else
        mapfile -t names < <(addon_names)
    fi
    for name in "${names[@]}"; do
        find_manifest "$name" 2>/dev/null || continue
        if [ "${M[UPDATE]:-managed}" = self ] || [ "${M[VERSION]:-latest}" != latest ] || [ ! -f "$MDIR/newest.sh" ]; then
            [ -z "$only" ] || echo "swarmbox-addon: $name does not follow the newest release with a newest.sh: nothing to refresh" >&2
            continue
        fi
        # only the workspace's install: an image install (/opt/swarmbox/addons) is part of the image
        root_of "$name"
        if [ "$ROOT_V" != "$TDIR" ] || ! is_installed_at "$TDIR" "$name"; then
            [ -z "$only" ] || echo "swarmbox-addon: $name is not installed in the workspace: nothing to refresh" >&2
            continue
        fi
        if ! newest_of "$name"; then
            echo "swarmbox-addon: cannot tell whether $name has a newer release: $NEWEST_WHY" >&2
            continue
        fi
        if [ "$NEWEST_CUR" = "$NEWEST_NEW" ]; then
            echo "swarmbox-addon: $name $NEWEST_CUR is the newest release" >&2
            continue
        fi
        rc=0
        take_lock "$name" || { failed=1; echo "failed $name"; continue; }
        if find_manifest "$name" 2>/dev/null; then
            install_locked "$name" "" 1 "Updating $name from $NEWEST_CUR to $NEWEST_NEW, its newest release..." || rc=1
        else
            rc=1
        fi
        drop_lock
        if [ "$rc" -ne 0 ]; then
            failed=1
            echo "failed $name"
            continue
        fi
        prepare_after_install "$name"
        echo "updated $name $NEWEST_CUR $NEWEST_NEW"
    done
    return "$failed"
}

# ---- fingerprint, use, remove, new, doctor -------------------------------------------------
# The fingerprint of an install is <prefix>/.swarmbox-env (ARCH, NODE_MAJOR, LIBC, VERSION). fp_check compares it with the running
# image. An empty value on either side (no Node in the image, an old record) is "unknown" and never a difference.

# load_dirs: sources dirs.sh into THIS shell (the SB_* variables); returns 1 when it cannot be found. Only ever in a subshell (dirs_values):
# dirs.sh sets SB_RUN_DIR and the other folders unconditionally, and in the main shell that would change the values the caller exported
# for every program this starts (prepare.sh, installers, swarmbox-agents), pointing a test at the live box's folders.
load_dirs() {
    local lib
    for lib in "$SB_LIB/dirs.sh" "$SELF_DIR/dirs.sh"; do
        if [ -r "$lib" ]; then
            # shellcheck disable=SC1090  # chosen at run time
            . "$lib"
            return 0
        fi
    done
    return 1
}

# dirs_values: D_CONFIG, D_DATA, D_STATE, D_ADDONS and D_SHIMS, the SB_* folders of dirs.sh read in ONE subshell, so that the SB_*
# variables the caller exported stay as they are for the programs this starts; once per process (HOME and the XDG variables do not
# change while it runs). Returns 1 when dirs.sh cannot be found.
DIRS_DONE=0
dirs_values() {
    [ "$DIRS_DONE" -eq 0 ] || return 0
    local out
    out=$(load_dirs || exit 1
          printf '%s\n' "$SB_CONFIG_DIR" "$SB_DATA_DIR" "$SB_STATE_DIR" "$SB_ADDONS_DIR" "$SB_SHIMS_DIR") || return 1
    { IFS= read -r D_CONFIG; IFS= read -r D_DATA; IFS= read -r D_STATE; IFS= read -r D_ADDONS; IFS= read -r D_SHIMS; } <<<"$out"
    DIRS_DONE=1
}

# fp_record_of NAME: sets FP_REC to the path of the fingerprint file of an installed NAME (M must hold its manifest).
fp_record_of() {
    root_of "$1"
    if [ "${M[UPDATE]:-managed}" = self ]; then FP_REC=$ROOT_V/$1/self/.swarmbox-env; else FP_REC=$ROOT_V/$1/current/.swarmbox-env; fi
}
# fp_read_all FILE: FPR_ARCH, FPR_NODE_MAJOR and FPR_LIBC, each the value of the first KEY= line of FILE, read by the shell itself.
fp_read_all() {
    local line got_a=0 got_n=0 got_l=0
    FPR_ARCH='' FPR_NODE_MAJOR='' FPR_LIBC=''
    while IFS= read -r line || [ -n "$line" ]; do
        case $line in
            ARCH=*) [ "$got_a" -eq 1 ] || { FPR_ARCH=${line#ARCH=}; got_a=1; } ;;
            NODE_MAJOR=*) [ "$got_n" -eq 1 ] || { FPR_NODE_MAJOR=${line#NODE_MAJOR=}; got_n=1; } ;;
            LIBC=*) [ "$got_l" -eq 1 ] || { FPR_LIBC=${line#LIBC=}; got_l=1; } ;;
        esac
    done <"$1"
}

# fp_check NAME: sets FP_ARCH (non-empty: "ARCH a -> b", the addon cannot run here) and FP_WARN (non-empty: NODE_MAJOR or LIBC
# differs, the addon may still work). Returns 1 when there is no record.
FP_ARCH=
FP_WARN=
fp_check() {
    local rec ra rn rl arch node libc
    FP_ARCH=
    FP_WARN=
    fp_record_of "$1"
    rec=$FP_REC
    [ -f "$rec" ] || return 1
    fp_read_all "$rec"
    ra=$FPR_ARCH rn=$FPR_NODE_MAJOR rl=$FPR_LIBC
    arch_of || true
    arch=$ARCH_V
    node_of
    node=$NODE_V
    libc_of
    libc=$LIBC_V
    if [ -n "$ra" ] && [ -n "$arch" ] && [ "$ra" != "$arch" ]; then FP_ARCH="ARCH $ra -> $arch"; fi
    if [ -n "$rn" ] && [ -n "$node" ] && [ "$rn" != "$node" ]; then FP_WARN="NODE_MAJOR $rn -> $node"; fi
    if [ -n "$rl" ] && [ -n "$libc" ] && [ "$rl" != "$libc" ]; then FP_WARN="${FP_WARN:+$FP_WARN, }LIBC $rl -> $libc"; fi
    return 0
}

# The per-entry warning markers are <state dir>/addon-warned (link --user clears it at every entry).

# fp_warn_once NAME: prints the NODE_MAJOR/LIBC warning of FP_WARN unless this entry already printed it for NAME.
fp_warn_once() {
    local wd marker
    if dirs_values; then wd=$D_STATE/addon-warned; else wd=""; fi
    marker=$wd/$1
    if [ -n "$wd" ] && [ -e "$marker" ]; then return 0; fi
    echo "swarmbox-addon: warning: $1 was installed in a different environment ($FP_WARN); it may still work. To rebuild it: swarmbox addon repair (shown once per entry)" >&2
    if [ -n "$wd" ]; then
        if mkdir -p "$wd" 2>/dev/null; then : >"$marker" 2>/dev/null || true; fi
    fi
    return 0
}

# fp_gate NAME: at a shim call (run). ARCH differs: refuse (returns 1). NODE_MAJOR or LIBC differs: warn once per entry, return 0.
fp_gate() {
    fp_check "$1" || return 0
    if [ -n "$FP_ARCH" ]; then
        echo "swarmbox-addon: $1 was installed for another CPU architecture ($FP_ARCH) and cannot run here. Reinstall it: swarmbox addon repair" >&2
        return 1
    fi
    [ -z "$FP_WARN" ] || fp_warn_once "$1"
    return 0
}

# fp_scan_entry: at link --user (once per entry): clears the markers, then reports every installed addon whose fingerprint
# differs. Only reports; never fails the link.
fp_scan_entry() {
    local d name wd
    dirs_values || return 0
    TDIR=$D_ADDONS
    rm -rf "$D_STATE/addon-warned"
    [ -d "$TDIR" ] || return 0
    for d in "$TDIR"/*/; do
        [ -d "$d" ] || continue
        d=${d%/}
        name=${d##*/}
        [[ "$name" =~ $NAME_RE ]] || continue
        find_manifest "$name" 2>/dev/null || continue
        fp_check "$name" || continue
        if [ -n "$FP_ARCH" ]; then
            echo "swarmbox-addon: $name was installed for another CPU architecture ($FP_ARCH) and cannot run here, reinstall it: swarmbox addon repair" >&2
        elif [ -n "$FP_WARN" ]; then
            fp_warn_once "$name"
        fi
    done
    return 0
}

# use NAME VERSION: moves `current` of a managed addon to an installed, complete version (atomic rename, under the lock).
cmd_use() {
    rp_forget
    local name version tmp
    [ $# -eq 2 ] || usage
    name=$1
    version=$2
    check_addon_name "$name"
    if ! version_ok "$version"; then
        echo "swarmbox-addon: '$version' is not a version name" >&2
        exit 64
    fi
    need_tdir
    need_manifest "$name"
    if [ "${M[UPDATE]:-managed}" = self ]; then
        echo "swarmbox-addon: $name updates itself (UPDATE=self), so it has no versions to switch between (6.7)" >&2
        exit 1
    fi
    take_lock "$name" || exit 69
    if [ ! -d "$TDIR/$name/$version" ] || [ ! -f "$TDIR/$name/$version/.swarmbox-env" ] || ! version_dir_complete "$TDIR/$name/$version"; then
        drop_lock
        echo "swarmbox-addon: $name $version is not installed (swarmbox addon install $name --version $version)" >&2
        exit 1
    fi
    if [ "$(readlink "$TDIR/$name/current" 2>/dev/null)" = "$version" ]; then
        drop_lock
        echo "swarmbox-addon: $name $version is already the active version" >&2
        exit 0
    fi
    tmp=$TDIR/$name/.current.$$
    rm -f "$tmp"
    if ln -s "$version" "$tmp" && mv -T "$tmp" "$TDIR/$name/current"; then
        drop_lock
        echo "swarmbox-addon: $name now uses $version" >&2
        exit 0
    fi
    rm -f "$tmp"
    drop_lock
    echo "swarmbox-addon: cannot move the current link of $name" >&2
    exit 1
}

# safe_rm PATH: rm -rf of one of an UPDATE=self addon's own paths, unless it is (or contains) a SwarmBox folder.
safe_rm() {
    local p r q
    p=$1
    [ -e "$p" ] || [ -L "$p" ] || return 0
    r=$(realpath -m -- "$p")
    for q in "$D_DATA" "$D_STATE" "$D_CONFIG" "$TDIR" "$HOME"; do
        q=$(realpath -m -- "$q")
        case "$q/" in
            "$r"/*)
                echo "swarmbox-addon: not deleting $p: it holds SwarmBox's own folders" >&2
                return 0
                ;;
        esac
    done
    rm -rf -- "$p"
}

# remove NAME [--purge]: deletes the install of NAME in the workspace. Without --purge the manifests and shims stay, so the next
# call of the command installs it again. --purge also deletes a USER-level manifest and relinks; an image-level one is refused.
cmd_remove() {
    rp_forget
    local name purge=0 have=0 c ushims udir
    [ $# -ge 1 ] || usage
    name=$1
    shift
    check_addon_name "$name"
    while [ $# -gt 0 ]; do
        case "$1" in
            --purge) purge=1; shift ;;
            *) usage ;;
        esac
    done
    need_tdir     # dirs.sh in a subshell: sourced here it would overwrite the SB_* folders the caller exported for swarmbox-agents
    find_manifest "$name" && have=1
    if [ "$have" -eq 0 ] && [ ! -e "$TDIR/$name" ]; then
        echo "swarmbox-addon: $FIND_ERR" >&2
        exit 1
    fi
    if [ "$purge" -eq 1 ] && [ "$have" -eq 1 ] && [ "$MDIR" = "$IMAGE_ADDONS/$name" ]; then
        echo "swarmbox-addon: the manifest of $name is part of the image and cannot be purged (remove it without --purge to delete only the install)" >&2
        exit 1
    fi
    take_lock "$name" || exit 69
    if [ "$have" -eq 1 ] && [ "${M[UPDATE]:-managed}" = self ]; then
        for c in ${M[COMMANDS]}; do
            if [ -f "$HOME/.local/bin/$c" ] || [ -L "$HOME/.local/bin/$c" ]; then rm -f -- "$HOME/.local/bin/$c"; fi
        done
        safe_rm "$HOME/.local/share/$name"
        safe_rm "$HOME/.local/state/$name"
        safe_rm "$HOME/.cache/$name"
    fi
    if [ -e "$TDIR/$name" ]; then
        rm -rf -- "${TDIR:?}/$name"
        echo "swarmbox-addon: removed the install of $name" >&2
    else
        echo "swarmbox-addon: $name is not installed: nothing to remove" >&2
    fi
    if [ "$purge" -eq 1 ] && [ "$have" -eq 1 ]; then
        rm -rf -- "${MDIR:?}"
        udir=$(user_addons_dir) && ushims=$(user_shims_dir) && link_level user "$udir" "$ushims" "" >/dev/null
        echo "swarmbox-addon: purged the user-level manifest of $name and relinked" >&2
    fi
    drop_lock
    regen_agents
    exit 0
}

# provider_of COMMAND: prints the name of the addon that lists COMMAND in COMMANDS at either level (first found); returns 1 when none.
provider_of() {
    local root d c udir
    udir=$(user_addons_dir) || udir=""
    for root in "$udir" "$IMAGE_ADDONS"; do
        if [ -z "$root" ] || [ ! -d "$root" ]; then continue; fi
        for d in "$root"/*/; do
            [ -f "${d}addon.conf" ] || continue
            load_manifest "${d%/}" || continue
            for c in ${M[COMMANDS]:-}; do
                if [ "$c" = "$1" ]; then
                    basename "${d%/}"
                    return 0
                fi
            done
        done
    done
    return 1
}

# new NAME [--repo | --dir DIR]: writes addon.conf and an executable install.sh that passes validate and stops with a message.
cmd_new() {
    local name base="" mode=user prov top udir
    [ $# -ge 1 ] || usage
    name=$1
    shift
    check_addon_name "$name"
    while [ $# -gt 0 ]; do
        case "$1" in
            --repo) [ "$mode" = user ] || usage; mode=repo; shift ;;
            --dir)
                if [ $# -lt 2 ] || [ "$mode" != user ]; then usage; fi
                mode=dir
                base=$2
                shift 2 ;;
            *) usage ;;
        esac
    done
    case "$mode" in
        user) base=$(user_addons_dir) || { echo "swarmbox-addon: cannot find dirs.sh" >&2; exit 1; } ;;
        repo)
            top=$(git rev-parse --show-toplevel 2>/dev/null || true)
            if [ -z "$top" ] || [ ! -d "$top/container/addons" ]; then
                echo "swarmbox-addon: --repo needs the current folder to be inside a SwarmBox checkout (a git repository with container/addons)" >&2
                exit 1
            fi
            base=$top/container/addons ;;
    esac
    udir=$(user_addons_dir 2>/dev/null) || udir=""
    if [ -e "$base/$name" ] || [ -e "$IMAGE_ADDONS/$name" ] || { [ -n "$udir" ] && [ -e "$udir/$name" ]; }; then
        echo "swarmbox-addon: an addon named '$name' already exists (swarmbox addon list)" >&2
        exit 1
    fi
    if prov=$(provider_of "$name"); then
        echo "swarmbox-addon: the command '$name' is already provided by '$prov': pick another name" >&2
        exit 1
    fi
    if ! mkdir -p "$base" || ! mkdir "$base/$name"; then
        echo "swarmbox-addon: cannot create $base/$name" >&2
        exit 1
    fi
    cat >"$base/$name/addon.conf" <<EOF
# Manifest of $name. VERSION is latest (the newest release when SwarmBox installs it) or pinned; UPDATE=self (the program updates itself with UPDATE_CMD) needs VERSION=latest.
SCHEMA=1
NAME=$name
DESCRIPTION="What $name is, in one line"
VERSION=0.0.1
COMMANDS="$name"
EOF
    cat >"$base/$name/install.sh" <<'EOF'
#!/bin/bash
# Installer. It runs with ADDON_PREFIX, ADDON_VERSION and ADDON_ARCH (amd64 or arm64) set, in the home, with
# stdin closed. Write only below $ADDON_PREFIX; put each command of COMMANDS in $ADDON_PREFIX/bin; never use the system package
# manager or root; verify a download against ADDON_SHA256 when the manifest has SHA256_amd64 and SHA256_arm64.
set -euo pipefail
echo "swarmbox-addon: this installer is the skeleton written by 'swarmbox addon new': edit $0 first" >&2
exit 1
EOF
    chmod 755 "$base/$name/install.sh"
    echo "swarmbox-addon: wrote $base/$name (addon.conf, install.sh): edit both, then run swarmbox addon check" >&2
    echo "$base/$name"
}

# doctor_classify NAME: with M loaded, sets DS (ok, needs reinstall, missing) and DD (the reason), and DCUR (the version that is
# active, for a managed addon).
DS=
DD=
DCUR=
doctor_classify() {
    local name=$1 rec
    DS=ok
    DD=
    DCUR=
    fp_record_of "$name"
    rec=$FP_REC
    if [ "${M[UPDATE]:-managed}" = self ]; then
        if [ ! -f "$rec" ]; then
            DS=missing
            return 0
        elif ! is_installed "$name"; then
            DS="needs reinstall"
            DD="the command is missing"
            return 0
        fi
    else
        root_of "$name"
        DCUR=$(readlink "$ROOT_V/$name/current" 2>/dev/null || true)
        if [ -z "$DCUR" ]; then
            DS=missing
            return 0
        elif ! is_installed "$name"; then
            DS="needs reinstall"
            DD="$DCUR is incomplete"
            return 0
        elif behind "$name"; then
            DS="update pending"
            DD="$DCUR, the image names ${M[VERSION]} (swarmbox addon update)"
            return 0
        fi
    fi
    fp_check "$name" || return 0
    if [ -n "$FP_ARCH" ] || [ -n "$FP_WARN" ]; then
        DS="needs reinstall"
        DD="${FP_ARCH}${FP_ARCH:+${FP_WARN:+, }}${FP_WARN}"
    fi
}

# doctor [--fix]: one line per addon: ok, needs reinstall, missing (never installed: normal, it installs on first use) or broken
# (the manifest does not load). Exit 1 when any addon needs a reinstall or is broken. --fix reinstalls those that need it, under
# one lock, with the version that was active. A NODE_MAJOR or LIBC difference is listed as "needs reinstall" here although the shim
# only warns and runs.
cmd_doctor() {
    local fix=0 lvl root d name seen=" " needfix=0 broken=0 failed=0 fixed=0 i
    local -a rows=() todo=() todover=() tosync=()
    while [ $# -gt 0 ]; do
        case "$1" in
            --fix) [ "$fix" -eq 0 ] || usage; fix=1; shift ;;
            *) usage ;;
        esac
    done
    need_tdir
    for lvl in user image; do
        if [ "$lvl" = user ]; then root=$(user_addons_dir) || continue; else root=$IMAGE_ADDONS; fi
        [ -d "$root" ] || continue
        for d in "$root"/*/; do
            [ -d "$d" ] || continue
            d=${d%/}
            name=${d##*/}
            case "$seen" in *" $name "*) continue ;; esac
            seen="$seen$name "
            if ! load_manifest "$d"; then
                DS=broken
                DD=$LOAD_ERR
                DCUR=
                needfix=1
                broken=1
            else
                doctor_classify "$name"
                if [ "$DS" = "needs reinstall" ]; then
                    needfix=1
                    todo+=("$name")
                    todover+=("$DCUR")
                elif [ "$DS" = "update pending" ]; then
                    needfix=1
                    tosync+=("$name")
                fi
            fi
            rows+=("$(printf '%-16s %-16s %s' "$name" "$DS" "$DD")")
        done
    done
    printf '%-16s %-16s %s\n' NAME STATE DETAIL
    [ "${#rows[@]}" -eq 0 ] || printf '%s\n' "${rows[@]}" | LC_ALL=C sort
    if [ "$fix" -eq 1 ] && [ "${#todo[@]}" -gt 0 ]; then
        for i in "${!todo[@]}"; do
            name=${todo[$i]}
            if ! find_manifest "$name"; then
                echo "swarmbox-addon: cannot reinstall $name: $FIND_ERR" >&2
                failed=1
                continue
            fi
            take_lock "$name" || exit 1
            if install_locked "$name" "${todover[$i]}" 1 "Reinstalling $name..."; then
                drop_lock
                fixed=$((fixed + 1))
                prepare_after_install "$name"
            else
                drop_lock
                echo "swarmbox-addon: doctor --fix: $name could not be reinstalled" >&2
                failed=1
            fi
        done
        if [ "${#todo[@]}" -eq 1 ]; then
            echo "swarmbox-addon: doctor --fix: reinstalled $fixed of 1 addon" >&2
        else
            echo "swarmbox-addon: doctor --fix: reinstalled $fixed of ${#todo[@]} addons" >&2
        fi
    fi
    if [ "$fix" -eq 1 ] && [ "${#tosync[@]}" -gt 0 ]; then
        for name in "${tosync[@]}"; do
            cmd_sync "$name" || failed=1
        done
    fi
    if [ "$fix" -eq 1 ] && [ $((${#todo[@]} + ${#tosync[@]})) -gt 0 ]; then
        [ "$failed" -eq 0 ] || exit 1
        exit "$broken"
    fi
    exit "$needfix"
}

# ---- the start's installs: startup, status (docs/design.md, "Step 12 and its record"; docs/addons.md, "Locks, and the order ...") --
# PROGRESS_DIR (FILE.d beside the record FILE) holds one folder per addon and `_` for the whole, one small file per field: state,
# source, started, finished, reason. pset writes a field and renders FILE again, under the lock PROGRESS_DIR/.lock (descriptor 7),
# so the installs that run side by side never write the record over each other. FILE itself is only ever replaced by a rename.

# json_str S: S as a JSON string (sets JSON_V).
json_str() {
    local s=$1
    s=${s//\\/\\\\}
    s=${s//\"/\\\"}
    s=${s//$'\t'/ }
    s=${s//$'\r'/}
    s=${s//$'\n'/ }
    s=${s//[$'\x01'-$'\x1f']/}
    JSON_V="\"$s\""
}

# pget DIR FIELD: the field's value, or nothing (sets PGET_V).
pget() {
    PGET_V=
    [ -f "$1/$2" ] || return 0
    IFS= read -r PGET_V < "$1/$2" || true
}

# pfield DIR FIELD KIND: the field as a JSON value (KIND str or num), null when it is not set (sets PF_V).
pfield() {
    pget "$1" "$2"
    if [ -z "$PGET_V" ]; then PF_V=null
    elif [ "$3" = num ]; then PF_V=$PGET_V
    else json_str "$PGET_V"; PF_V=$JSON_V
    fi
}

# render_status: writes the record from PROGRESS_DIR (the caller holds descriptor 7). Layout: one key per line at the top, one addon
# per line in "addons", so a reader with no JSON parser can still find "state".
render_status() {
    local g=$PROGRESS_DIR/_ out name d first=1 st sec started finished n_ok=0 n_bad=0
    pget "$g" state; st=$PGET_V
    out="{\n  \"schema\": 1,\n  \"state\": \"$st\","
    for name in "${PROGRESS_NAMES[@]}"; do
        pget "$PROGRESS_DIR/$name" state
        case "$PGET_V" in installed) n_ok=$((n_ok + 1)) ;; failed) n_bad=$((n_bad + 1)) ;; esac
    done
    pget "$g" sync
    [ "$PGET_V" != failed ] || n_bad=$((n_bad + 1))
    if [ "$st" = "done" ]; then
        if [ "$n_bad" -eq 0 ]; then out+="\n  \"ok\": true,"; else out+="\n  \"ok\": false,"; fi
    else
        out+="\n  \"ok\": null,"
    fi
    pfield "$g" started num; out+="\n  \"started\": $PF_V,"
    pfield "$g" finished num; out+="\n  \"finished\": $PF_V,"
    pfield "$g" sync str; out+="\n  \"sync\": $PF_V,"
    pfield "$g" downloads num; out+="\n  \"downloads\": $PF_V,"
    json_str "${SERVE_LOG_PATH:-}"; out+="\n  \"log\": $JSON_V,"
    out+="\n  \"addons\": ["
    for name in "${PROGRESS_NAMES[@]}"; do
        d=$PROGRESS_DIR/$name
        [ "$first" -eq 1 ] || out+=","
        first=0
        out+="\n    {\"name\": \"$name\""
        pfield "$d" state str; out+=", \"state\": $PF_V"
        pfield "$d" source str; out+=", \"source\": $PF_V"
        pfield "$d" started num; out+=", \"started\": $PF_V"; pget "$d" started; started=$PGET_V
        pfield "$d" finished num; out+=", \"finished\": $PF_V"; pget "$d" finished; finished=$PGET_V
        sec=null
        [ -z "$started" ] || [ -z "$finished" ] || sec=$((finished - started))
        out+=", \"seconds\": $sec"
        pfield "$d" reason str; out+=", \"reason\": $PF_V}"
    done
    out+="\n  ]\n}\n"
    printf "%b" "$out" > "$ADDONS_STATUS.tmp.$$" && mv -f "$ADDONS_STATUS.tmp.$$" "$ADDONS_STATUS"
}

# pset NAME FIELD VALUE: records one field (NAME `_`: the whole) and renders the record. Nothing outside startup (PROGRESS_DIR empty).
pset() {
    [ -n "$PROGRESS_DIR" ] || return 0
    mkdir -p "$PROGRESS_DIR/$1" 2>/dev/null || return 0
    printf '%s\n' "$3" > "$PROGRESS_DIR/$1/$2.$$" && mv -f "$PROGRESS_DIR/$1/$2.$$" "$PROGRESS_DIR/$1/$2"
    if exec 7>>"$PROGRESS_DIR/.lock"; then
        flock -w 30 7 || true
        render_status
        exec 7>&-
    fi
    return 0
}

# startup_one NAME: one install of the start, in its own subshell with its output in its own log; its end state, time and reason
# (the last line swarmbox-addon said) go into the record.
startup_one() {
    local name=$1 rc=0 line last=""
    pset "$name" started "$(date +%s)"
    pset "$name" state installing
    if [[ ! "$name" =~ $NAME_RE ]]; then
        echo "swarmbox-addon: '$name' is not an addon name" >&2
        rc=1
    elif ! find_manifest "$name"; then
        echo "swarmbox-addon: $FIND_ERR" >&2
        rc=1
    else
        install_one "$name" "" 0 || rc=1
        [ "$rc" -ne 0 ] || [ "$INSTALL_SOURCE" != present ] || pset "$name" source present
    fi
    if [ "$rc" -ne 0 ]; then
        while IFS= read -r line; do
            case "$line" in "swarmbox-addon: "*) last=${line#swarmbox-addon: } ;; esac
        done < "$PROGRESS_DIR/$name/log"
        pset "$name" reason "${last:-the install failed; see serve.log}"
    fi
    pset "$name" finished "$(date +%s)"
    if [ "$rc" -eq 0 ]; then pset "$name" state installed; else pset "$name" state failed; fi
    return "$rc"
}

# startup [--plan] [--status FILE] NAME...: serve step 12. The record first (every NAME queued), then `sync`, then every NAME at once,
# each in its own subshell: an install from the host's addon cache only copies and checks files, so those run side by side; one that
# downloads waits for a slot (DOWNLOADS). Their output goes to stderr one install at a time, in the order of NAME. On stdout:
# `sync-failed` and `failed NAME`, for serve's health lines. Exit 1 when anything failed.
cmd_startup() {
    local plan=0 name failed=0 st i
    local -a pids=()
    PROGRESS_NAMES=()
    while [ $# -gt 0 ]; do
        case "$1" in
            --plan) plan=1; shift ;;
            --status) [ $# -ge 2 ] || usage; ADDONS_STATUS=$2; shift 2 ;;
            --) shift; break ;;
            -*) usage ;;
            *) break ;;
        esac
    done
    for name in "$@"; do
        [ -n "$name" ] || continue
        case " ${PROGRESS_NAMES[*]} " in *" $name "*) continue ;; esac
        PROGRESS_NAMES+=("$name")
    done
    SERVE_LOG_PATH=
    dirs_values 2>/dev/null && SERVE_LOG_PATH=$D_STATE/serve.log
    PROGRESS_DIR=$ADDONS_STATUS.d
    # a fresh record, unless this is the run that follows its --plan (a record that has started is a previous run's)
    if [ "$plan" -eq 1 ] || [ ! -f "$PROGRESS_DIR/_/state" ] || [ -f "$PROGRESS_DIR/_/started" ]; then
        rm -rf "$PROGRESS_DIR"
        mkdir -p "$PROGRESS_DIR/_" || { echo "swarmbox-addon: cannot create $PROGRESS_DIR" >&2; return 1; }
        for name in "${PROGRESS_NAMES[@]}"; do
            mkdir -p "$PROGRESS_DIR/$name"
            printf 'queued\n' > "$PROGRESS_DIR/$name/state"
        done
        printf '%s\n' "$DOWNLOADS" > "$PROGRESS_DIR/_/downloads"
        printf 'queued\n' > "$PROGRESS_DIR/_/sync"
        pset _ state installing
    fi
    [ "$plan" -eq 0 ] || return 0
    need_tdir
    pset _ started "$(date +%s)"
    pset _ sync running
    if (cmd_sync) >&2; then pset _ sync ok; else pset _ sync failed; echo sync-failed; fi
    for name in "${PROGRESS_NAMES[@]}"; do
        startup_one "$name" > "$PROGRESS_DIR/$name/log" 2>&1 &
        pids+=($!)
    done
    for i in "${!PROGRESS_NAMES[@]}"; do
        name=${PROGRESS_NAMES[$i]}
        wait "${pids[$i]}" || true
        echo "swarmbox-addon: ---- the install of $name at box start ----" >&2
        cat "$PROGRESS_DIR/$name/log" >&2
        pget "$PROGRESS_DIR/$name" state; st=$PGET_V
        if [ "$st" != installed ]; then
            failed=1
            echo "failed $name"
        fi
    done
    pget "$PROGRESS_DIR/_" sync
    [ "$PGET_V" != failed ] || failed=1
    pset _ finished "$(date +%s)"
    pset _ state "done"
    return "$failed"
}

# status [--json] [--wait SECS]: the record of the start's installs. 0 done and every one installed, 1 done with a failure, 2 no record
# (the box has not reached step 12, or its image is older than the record), 4 still installing (after SECS, with --wait).
cmd_status() {
    local json=0 wait=0 deadline st line
    while [ $# -gt 0 ]; do
        case "$1" in
            --json) json=1; shift ;;
            --wait)
                if [ $# -lt 2 ] || [[ ! "$2" =~ ^[0-9]+$ ]]; then usage "--wait needs a number of seconds"; fi
                wait=$2
                shift 2 ;;
            --status) [ $# -ge 2 ] || usage; ADDONS_STATUS=$2; shift 2 ;;
            *) usage ;;
        esac
    done
    deadline=$((SECONDS + wait))
    while :; do
        st=
        if [ -f "$ADDONS_STATUS" ]; then
            while IFS= read -r line; do
                case "$line" in '  "state": "'*) st=${line#*: \"}; st=${st%%\"*}; break ;; esac
            done < "$ADDONS_STATUS"
        fi
        [ "$st" != "done" ] || break
        [ "$SECONDS" -lt "$deadline" ] || break
        sleep 0.2
    done
    if [ -z "$st" ]; then
        if [ "$json" -eq 1 ]; then
            printf '{"schema": 1, "state": "none", "err": "no_record", "msg": "no record of the start'"'"'s installs (%s)"}\n' "$ADDONS_STATUS"
        else
            echo "swarmbox-addon: no record of the start's installs ($ADDONS_STATUS): the box has not reached step 12" >&2
        fi
        return 2
    fi
    if [ "$json" -eq 1 ]; then
        cat "$ADDONS_STATUS"
    else
        python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1]))
words = {"cache": "from the host'"'"'s addon cache", "download": "downloaded", "present": "already installed"}
print("installs of WITH at box start: %s%s" % (d["state"], "" if d["state"] != "done" else (", all installed" if d["ok"] else ", with a failure")))
print("  %-14s %-11s %s" % ("sync", d.get("sync") or "-", "the pinned addons brought to the image"))
ahead = {"cache": "from the host'"'"'s addon cache", "download": "will download"}
for a in d["addons"]:
    detail = (words if a["state"] in ("installed", "failed") else ahead).get(a.get("source") or "", "")
    if a.get("seconds") is not None:
        detail = ("%s, %ss" % (detail, a["seconds"])).lstrip(", ")
    if a.get("reason"):
        detail = a["reason"]
    print("  %-14s %-11s %s" % (a["name"], a["state"], detail))
' "$ADDONS_STATUS" || cat "$ADDONS_STATUS"
    fi
    case "$st" in
        done) grep -q '^  "ok": true,' "$ADDONS_STATUS" && return 0; return 1 ;;
        *) return 4 ;;
    esac
}

help_text() {
    cat <<'USAGE'
usage: swarmbox addon <command>       (inside the box: swarmbox-addon <command>)
  list                          the addons and their state
  install NAME [--force]        install an addon now (an addon also installs itself the first time you run it)
  update NAME                   update an addon that updates itself (for example claude)
  sync [NAME]                   bring the pinned addons to the version of the image (box start does it)
  refresh [NAME]                bring the addons that follow the newest release to it (box start and once a day)
  use NAME VERSION              switch to an installed version
  remove NAME [--purge]         remove an install
  doctor [--fix]                check the installs
  new NAME [--repo | --dir DIR] start an addon of your own
  validate [DIR]                check addon manifests
  status [--json] [--wait SECS] the installs of WITH at box start: queued, installing, installed or failed
  prefetch [--with] [NAME...]   on the host: fill its addon cache, so that new boxes install from it (no box needed)
USAGE
}

# usage [MESSAGE]: a usage error, exit 64. With MESSAGE, that one line; without, the command list; then where the help is.
usage() {
    if [ $# -ge 1 ]; then
        echo "swarmbox-addon: $1" >&2
    else
        help_text >&2
    fi
    echo "try: swarmbox-addon --help (on the host: swarmbox addon --help)" >&2
    exit 64
}

# sub_help COMMAND: the line of COMMAND in the command list, or, for the commands the list leaves out (link, run, where,
# prepare), its line in the header of this file.
sub_help() {
    local line found=0
    while IFS= read -r line; do
        if [[ "$line" == "  $1 "* ]]; then echo "$line"; found=1; fi
    done < <(help_text)
    [ "$found" -eq 1 ] && return 0
    while IFS= read -r line; do
        if [[ "$line" == "#   $1 "* ]]; then echo "  ${line#\#   }"; return 0; fi
    done < "$0"
    help_text
}

[ $# -ge 1 ] || usage
cmd=$1
shift
case "${1:-}" in
    -h|--help) sub_help "$cmd"; exit 0 ;;
esac
case "$cmd" in
    validate)
        cmd_validate "$@"
        ;;
    link)
        [ $# -eq 1 ] || usage
        case "$1" in
            --system)
                link_level image "$IMAGE_ADDONS" "$IMAGE_SHIMS" "$HOST_DIR/addon-ports" || exit 1
                echo "swarmbox-addon link --system: linked the image level (shims in $IMAGE_SHIMS, addon-ports in $HOST_DIR)"
                ;;
            --user)
                if ! udir=$(user_addons_dir) || ! ushims=$(user_shims_dir); then
                    echo "swarmbox-addon link --user: cannot find dirs.sh, nothing was linked" >&2
                    exit 1
                fi
                link_level user "$udir" "$ushims" "" || exit 1
                echo "swarmbox-addon link --user: linked the user level (shims in $ushims)"
                fp_scan_entry
                ;;
            *) usage ;;
        esac
        ;;
    install) cmd_install "$@" ;;
    run) cmd_run "$@" ;;
    where) cmd_where "$@" ;;
    list) cmd_list "$@" ;;
    update) cmd_update "$@" ;;
    use) cmd_use "$@" ;;
    remove) cmd_remove "$@" ;;
    new) cmd_new "$@" ;;
    doctor) cmd_doctor "$@" ;;
    prepare) cmd_prepare "$@"; exit $? ;;
    sync) cmd_sync "$@"; exit $? ;;
    refresh) cmd_refresh "$@"; exit $? ;;
    prefetch) cmd_prefetch "$@" ;;
    startup) cmd_startup "$@"; exit $? ;;
    status) cmd_status "$@"; exit $? ;;
    -h|--help|help) help_text ;;
    *) usage "unknown command '$cmd'" ;;
esac
