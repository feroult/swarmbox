#!/bin/bash
# Local-models installer. Copies the addon's own files (the Python library) into $ADDON_PREFIX, writes the launcher, then runs
# `swarmbox-models install`: the engine of the box (llama.cpp with CUDA when the box has an NVIDIA GPU and $SWARMBOX_MODELS_DEVICE is not
# cpu, else the CPU build; one pinned Nix store path each, from a binary cache only, with its GC root in engine/) and the model of
# $SWARMBOX_MODELS_MODEL (auto: the largest of the catalogue that fits the GPU, or the CPU model), checked against its pinned SHA-256.
#
# Called by `swarmbox-addon install local-models` with ADDON_PREFIX, ADDON_VERSION (the llama.cpp version of the store paths) and
# ADDON_ARCH. Progress goes to stderr only. Needs the network and Nix (installed first by `swarmbox-stack setup` when missing). It is a
# heavy job: several GB (docs/local-models.md). Result: bin/swarmbox-models, lib/, engine/llama-cpp-{gpu,cpu}, models/*.gguf.
set -euo pipefail

: "${ADDON_PREFIX:?ADDON_PREFIX is not set}"
: "${ADDON_VERSION:?ADDON_VERSION is not set (local-models is pinned)}"
: "${ADDON_ARCH:?ADDON_ARCH is not set}"
case "$ADDON_VERSION" in latest | "" | *[!0-9A-Za-z._-]*) echo "local-models: refusing the version '$ADDON_VERSION'" >&2; exit 1 ;; esac
case "$ADDON_ARCH" in
    amd64) ;;
    *) echo "local-models: the engine is pinned for x86-64 only (on a Mac, run Ollama or llama.cpp on the host: docs/local-models.md)" >&2; exit 1 ;;
esac

here=$(cd "$(dirname "$0")" && pwd)
[ -d "$here/lib" ] || { echo "local-models: $here/lib is missing" >&2; exit 1; }
mkdir -p "$ADDON_PREFIX/bin"
rm -rf "$ADDON_PREFIX/lib"
cp -R "$here/lib" "$ADDON_PREFIX/lib"
find "$ADDON_PREFIX/lib" -name __pycache__ -prune -exec rm -rf {} +

cat > "$ADDON_PREFIX/bin/swarmbox-models" << 'LAUNCHER'
#!/bin/sh
# swarmbox-models: the local-models addon (installed by `swarmbox addon install local-models`). The system python3, the library of this prefix.
prefix=$(cd "$(dirname "$0")/.." && pwd -P)
py=/usr/bin/python3
[ -x "$py" ] || py=python3
PYTHONPATH="$prefix/lib" exec "$py" -B -m swarmbox_models "$@"
LAUNCHER
chmod 755 "$ADDON_PREFIX/bin/swarmbox-models"

"$ADDON_PREFIX/bin/swarmbox-models" --self-test >&2 || { echo "local-models: swarmbox-models --self-test failed" >&2; exit 1; }
"$ADDON_PREFIX/bin/swarmbox-models" install >&2
echo "local-models: installed llama.cpp $ADDON_VERSION; OpenCode finds it at the next box start (or now: swarmbox-addon prepare)" >&2
