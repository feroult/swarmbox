"""The GPU part of the voice addon: a CUDA build of whisper.cpp from Nix, used only when the box has an NVIDIA GPU.

Nothing of it is in the image or in the CPU install. `install()` realises ONE pinned store path, the whisper-cpp of nixpkgs built with
CUDA, from the CUDA binary cache of NixOS (cache.nixos-cuda.org, signed with the pinned key; `--max-jobs 0`, so nothing is ever compiled
in the box), with an out-link in the addon's install folder, which is also its garbage-collector root: `swarmbox-stack gc` keeps it
until `remove()` deletes the link. It also fetches the GPU model (models.py). CUDA is not free software: it is downloaded only here.

Nothing of it runs between recordings: whisper-cli is started for a recording and exits with it, so the GPU memory is back to what it
was. Before a recording uses the GPU, the free memory is read through NVML (a read, it takes nothing): with too little free (a game
holds it), the recording goes to the CPU instead (stt.attempts).

The generic part (NVML, the driver's library path, realising a pinned store path) is the image's swarmbox_gpu.py, shared with other
addons. The store path is the whisper-cpp of nixpkgs 478c8314389e (the version of addon.conf, a test checks it) evaluated with
`config.allowUnfree = true; config.cudaSupport = true;` on x86_64-linux; to move it, evaluate `whisper-cpp.outPath` of a newer nixpkgs
the same way and check that the cache has it (`nix path-info --store https://cache.nixos-cuda.org PATH`). Test-only variables:
SWARMBOX_TEST_GPU_WHISPER (a fake GPU whisper-cli), SWARMBOX_TEST_GPU_FREE_MB (the free GPU memory, `none` for no GPU),
SWARMBOX_TEST_GPU_NIX (the nix program), SWARMBOX_TEST_ARCH (the machine, as for swarmbox-addon).
"""
import os
import sys

from . import models

# The shared GPU code (swarmbox_gpu.py): in the image (an install is refreshed from the image at every start, prepare.sh, so the two
# match), or next to this addon in the repository (container/scripts); SWARMBOX_TEST_LIB (a test) comes first.
for _d in (os.environ.get("SWARMBOX_TEST_LIB") or "/nonexistent",
           os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "..", "scripts"), "/usr/local/lib/swarmbox"):
    if os.path.isfile(os.path.join(_d, "swarmbox_gpu.py")):
        sys.path.insert(0, os.path.abspath(_d))
        break
import swarmbox_gpu  # noqa: E402
from swarmbox_gpu import DRIVER_LIB, PUBLIC_KEY, RETRY_AFTER, SUBSTITUTER, GpuError, env, free_mb, present  # noqa: E402,F401

STORE_PATH = "/nix/store/gag80xv1v8ajxgpjxbj1idcxkd6xck2r-whisper-cpp-1.9.5"
MODEL = "large-v3-turbo-q5_0"     # the model `auto` means on the GPU
# MB of free GPU memory a recording needs before it is given to the GPU: what whisper-cli took in the benchmark of 2026-12-02 on an
# RTX 5070 Ti (CUDA context and buffers included), plus some room. A model not listed needs the most.
NEED_MB = {"tiny": 800, "base": 900, "small": 1500, "medium": 2800, "large-v3-turbo-q5_0": 1500,
           "large-v3-turbo": 2600, "large-v3": 4700}
NEED_MB_OTHER = 4700


def prefix():
    return os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def link():
    return os.path.join(prefix(), "gpu", "whisper-cpp")


def whisper_bin():
    """The GPU whisper-cli when it is installed, else None."""
    test = os.environ.get("SWARMBOX_TEST_GPU_WHISPER")
    if test is not None:
        return test or None
    exe = os.path.join(link(), "bin", "whisper-cli")
    return exe if os.access(exe, os.X_OK) else None


def supported():
    return swarmbox_gpu.supported()


def has_room(model):
    free = free_mb()
    return free is not None and free >= NEED_MB.get(model, NEED_MB_OTHER)


def install(log, models_dir, model=MODEL):
    """Realise the GPU build and fetch `model` (the GPU model of the setting). Raises GpuError. Safe to call twice at once: the second
    waits for the first, then finds the work done."""
    if not os.path.isfile(os.path.join(prefix(), "bin", "swarmbox-voice")):   # the source tree (a test) is not an install: no Nix there
        raise GpuError("%s is not an install of the voice addon" % prefix())
    if not supported():
        raise GpuError("the GPU part exists for x86-64 only")
    if not present():
        raise GpuError("the box has no NVIDIA GPU (docs/gpu.md: GPU=auto, then swarmbox reset)")
    with swarmbox_gpu.Lock(os.path.dirname(link())):
        if whisper_bin() is None:
            swarmbox_gpu.nix_or_setup(log)   # Nix first, then the download (it says so in this order)
            log("downloading whisper.cpp with CUDA from %s (about 2.2 GB, once)" % SUBSTITUTER)
            swarmbox_gpu.realise(STORE_PATH, link(), "the GPU build", log)
            if whisper_bin() is None:
                raise GpuError("the download of the GPU build failed (network, or the cache no longer has %s)" % STORE_PATH)
        if model in models.MODELS and model not in models.installed(models_dir):
            log("downloading the model %s" % model)
            try:
                models.fetch(model, models_dir)
            except models.ModelError as e:
                raise GpuError(str(e)) from None
    log("the GPU part is installed")


def failed_recently(now):
    return swarmbox_gpu.failed_recently(os.path.dirname(link()), now)


def mark_failed(failed):
    swarmbox_gpu.mark_failed(os.path.dirname(link()), failed)


def remove():
    """Delete the out-link: the next `swarmbox-stack gc` frees the store paths. The model file is kept (models.py)."""
    return swarmbox_gpu.unlink(link())
