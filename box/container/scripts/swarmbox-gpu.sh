#!/bin/bash
# swarmbox-gpu: the host's NVIDIA GPU inside the box and in its nested containers (docs/gpu.md).
#
#   setup    run by serve at every start (step 6d), before the nested Podman service. Without SWARMBOX_GPU (the host gave no GPU)
#            it removes what an earlier start wrote and ends. With it:
#              1. the driver files of Windows (/usr/lib/wsl/lib, WSL2) go into the loader cache, so the programs of the box find libcuda;
#              2. /run/opengl-driver/lib holds links to the driver libraries: where the CUDA programs of Nix look for them;
#              3. nvidia-ctk writes the CDI spec of what the box has (/etc/cdi/swarmbox-nvidia.yaml), so a nested
#                 `podman run --device nvidia.com/gpu=all` works; it is written again at every start, so a driver update on the
#                 host never leaves a stale spec. /etc/cdi, not /var/run/cdi: `podman build` (buildah) reads only /etc/cdi, and
#                 with the default device of step 4 every RUN of a nested build would fail on an unresolvable device;
#              4. with SWARMBOX_GPU=auto, a containers.conf drop-in makes nvidia.com/gpu=all a default device of every nested container
#                 (SWARMBOX_GPU=box: only the containers that ask for it).
#            Exit 0, or 1 with one line on stderr per step that failed (serve makes each a W line).
#   status   what the box has, in a few lines.
#
# Test switches: SWARMBOX_TEST_GPU_ROOT (prefix of every path read or written), SWARMBOX_TEST_GPU_SUDO (the command that writes as
# root, `sudo -n` by default; empty runs as the caller), SWARMBOX_TEST_NVIDIA_CTK and SWARMBOX_TEST_LDCONFIG (the two programs).
set -u

R=${SWARMBOX_TEST_GPU_ROOT:-}
SUDO=${SWARMBOX_TEST_GPU_SUDO-sudo -n}
CTK=${SWARMBOX_TEST_NVIDIA_CTK:-nvidia-ctk}
LDCONFIG=${SWARMBOX_TEST_LDCONFIG:-/sbin/ldconfig}
SPEC=$R/etc/cdi/swarmbox-nvidia.yaml
OLDSPEC=$R/var/run/cdi/swarmbox-nvidia.yaml   # where an earlier version wrote it: two specs of one device conflict
DROPIN=$R/etc/containers/containers.conf.d/50-swarmbox-gpu.conf
LDCONF=$R/etc/ld.so.conf.d/swarmbox-gpu.conf
NIXDRV=$R/run/opengl-driver/lib
WSLLIB=$R/usr/lib/wsl/lib

# shellcheck disable=SC2086  # SUDO is a command and its options, or nothing
as_root() { $SUDO "$@"; }

# put_file DEST TEXT: DEST holds TEXT (mode 644, parents made), written as root; nothing is written when it already does.
put_file() {
    local tmp
    if [ -f "$1" ] && [ "$(cat "$1" 2>/dev/null)" = "$2" ]; then return 0; fi
    tmp=$(mktemp "${TMPDIR:-/tmp}/swarmbox-gpu.XXXXXX") || return 1
    printf '%s\n' "$2" > "$tmp" && chmod 644 "$tmp" && as_root mkdir -p "${1%/*}" && as_root cp "$tmp" "$1"
    local rc=$?
    rm -f "$tmp"
    return "$rc"
}

# driver_dir: prints the folder that holds the driver's libcuda.so.1 (the WSL2 folder first), nothing when there is none.
driver_dir() {
    local d
    for d in "$WSLLIB" "$R/usr/lib/x86_64-linux-gnu" "$R/usr/lib/aarch64-linux-gnu" "$R/usr/lib64" "$R/usr/lib"; do
        if [ -e "$d/libcuda.so.1" ] || [ -e "$d/libcuda.so" ]; then printf '%s\n' "$d"; return 0; fi
    done
    return 1
}

# The driver's own libraries in a folder shared with the system's (Linux): the names nvidia-ctk mounts.
is_driver_lib() {
    case $1 in
        libcuda.so*|libcudadebugger.so*|libnvidia-*.so*|libnvcuvid.so*|libnvoptix.so*|libEGL_nvidia.so*|libGLX_nvidia.so*|libGLESv1_CM_nvidia.so*|libGLESv2_nvidia.so*|libvdpau_nvidia.so*) return 0 ;;
    esac
    return 1
}

# nix_links DIR: /run/opengl-driver/lib holds one link per driver library of DIR (every file of the WSL2 folder), and nothing else.
nix_links() {
    local f n want=" "
    as_root mkdir -p "$NIXDRV" || return 1
    for f in "$1"/*; do
        [ -e "$f" ] || continue
        n=${f##*/}
        [ "$1" = "$WSLLIB" ] || is_driver_lib "$n" || continue
        want="$want$n "
        [ "$(readlink "$NIXDRV/$n" 2>/dev/null)" = "${f#"$R"}" ] || as_root ln -sfn "${f#"$R"}" "$NIXDRV/$n" || return 1
    done
    for f in "$NIXDRV"/*; do
        [ -L "$f" ] || continue
        case $want in *" ${f##*/} "*) ;; *) as_root rm -f "$f" ;; esac
    done
}

# clear: what an earlier start wrote, when the box no longer gets a GPU (a reset with GPU=off keeps nothing anyway: this is a restart).
clear_all() {
    local p
    for p in "$DROPIN" "$SPEC" "$OLDSPEC" "$LDCONF"; do
        [ ! -e "$p" ] || as_root rm -f "$p"
    done
    [ ! -d "$NIXDRV" ] || as_root rm -rf "$NIXDRV"
}

setup() {
    local mode=${SWARMBOX_GPU:-} dir rc=0
    case $mode in
        '') clear_all; echo "gpu: the host gave this box no GPU"; return 0 ;;
        auto|box) ;;
        *) echo "gpu: SWARMBOX_GPU is '$mode', not auto or box; nothing was done" >&2; return 1 ;;
    esac
    if ! dir=$(driver_dir); then
        clear_all
        echo "gpu: the host passed a GPU but the box sees no NVIDIA driver library (libcuda); see docs/gpu.md" >&2
        return 1
    fi
    # 1. the loader cache: the WSL2 folder is not one of the system's
    if [ "$dir" = "$WSLLIB" ]; then
        if ! put_file "$LDCONF" "${WSLLIB#"$R"}" || ! as_root "$LDCONFIG"; then
            echo "gpu: could not add ${WSLLIB#"$R"} to the loader cache" >&2
            rc=1
        fi
    fi
    # 2. Nix
    nix_links "$dir" || { echo "gpu: could not write the links of ${NIXDRV#"$R"}" >&2; rc=1; }
    # 3. the CDI spec of the nested Podman
    if ! command -v "$CTK" > /dev/null 2>&1; then
        echo "gpu: $CTK is not in the image; the nested containers get no GPU" >&2
        [ ! -e "$DROPIN" ] || as_root rm -f "$DROPIN"
        return 1
    fi
    [ ! -e "$OLDSPEC" ] || as_root rm -f "$OLDSPEC"
    as_root mkdir -p "${SPEC%/*}" || true
    if ! as_root "$CTK" cdi generate --output="$SPEC" > /dev/null 2>&1 || ! grep -q 'name: *"\{0,1\}all' "$SPEC" 2> /dev/null; then
        echo "gpu: nvidia-ctk could not write the CDI spec of the box; the nested containers get no GPU" >&2
        [ ! -e "$DROPIN" ] || as_root rm -f "$DROPIN"
        return 1
    fi
    # 4. the default device of the nested containers
    if [ "$mode" = auto ]; then
        put_file "$DROPIN" "# Written by swarmbox-gpu at the start of the box (GPU=auto): every nested container gets the GPU. GPU=box turns it off.
[containers]
devices = [\"nvidia.com/gpu=all\"]" || { echo "gpu: could not write ${DROPIN#"$R"}" >&2; rc=1; }
    elif [ -e "$DROPIN" ]; then
        as_root rm -f "$DROPIN"
    fi
    [ "$rc" != 0 ] || echo "gpu: ready ($mode; driver in ${dir#"$R"})"
    return "$rc"
}

status() {
    local dir
    if [ -z "${SWARMBOX_GPU:-}" ]; then
        echo "GPU: none (the host gave this box no GPU; docs/gpu.md says how)"
        return 0
    fi
    echo "GPU setting: ${SWARMBOX_GPU}"
    if dir=$(driver_dir); then echo "driver: ${dir#"$R"}"; else echo "driver: not found (no libcuda)"; fi
    if command -v nvidia-smi > /dev/null 2>&1; then
        nvidia-smi -L 2>&1 | sed 's/^/  /'
    elif [ -x "$WSLLIB/nvidia-smi" ]; then
        "$WSLLIB/nvidia-smi" -L 2>&1 | sed 's/^/  /'
    fi
    if [ -s "$SPEC" ]; then echo "nested containers: --device nvidia.com/gpu=all (CDI spec ${SPEC#"$R"})"; else echo "nested containers: no CDI spec"; fi
    if [ -e "$DROPIN" ]; then echo "default: every nested container gets the GPU unless it passes its own --device list"; else echo "default: only the nested containers that ask for it"; fi
}

USAGE='usage: swarmbox-gpu setup | status
  setup    make the host'"'"'s GPU usable in the box and its nested containers (serve runs it at every start)
  status   what the box has, in a few lines'
case ${1:-} in
    setup) setup ;;
    status) status ;;
    -h | --help | help) echo "$USAGE" ;;
    '') echo "$USAGE" >&2; exit 2 ;;
    *) printf 'swarmbox-gpu: unknown command %s\ntry: swarmbox-gpu --help\n' "$1" >&2; exit 2 ;;
esac
