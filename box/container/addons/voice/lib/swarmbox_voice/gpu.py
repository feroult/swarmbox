"""The GPU part of the voice addon: a CUDA build of whisper.cpp from Nix, used only when the box has an NVIDIA GPU.

Nothing of it is in the image or in the CPU install. `install()` realises ONE pinned store path, the whisper-cpp of nixpkgs built with
CUDA, from the CUDA binary cache of NixOS (cache.nixos-cuda.org, signed with the pinned key; `--max-jobs 0`, so nothing is ever compiled
in the box), with an out-link in the addon's install folder, which is also its garbage-collector root: `swarmbox-stack gc` keeps it
until `remove()` deletes the link. It also fetches the GPU model (models.py). CUDA is not free software: it is downloaded only here.

Nothing of it runs between recordings: whisper-cli is started for a recording and exits with it, so the GPU memory is back to what it
was. Before a recording uses the GPU, the free memory is read through NVML (a read, it takes nothing): with too little free (a game
holds it), the recording goes to the CPU instead (stt.attempts).

The store path is the whisper-cpp of nixpkgs 478c8314389e (the version of addon.conf, a test checks it) evaluated with
`config.allowUnfree = true; config.cudaSupport = true;` on x86_64-linux; to move it, evaluate `whisper-cpp.outPath` of a newer nixpkgs
the same way and check that the cache has it (`nix path-info --store https://cache.nixos-cuda.org PATH`). Test-only variables:
SWARMBOX_TEST_GPU_WHISPER (a fake GPU whisper-cli), SWARMBOX_TEST_GPU_FREE_MB (the free GPU memory, `none` for no GPU),
SWARMBOX_TEST_GPU_NIX (the nix program), SWARMBOX_TEST_ARCH (the machine, as for swarmbox-addon).
"""
import ctypes
import fcntl
import os
import platform
import shutil
import subprocess

from . import models

STORE_PATH = "/nix/store/gag80xv1v8ajxgpjxbj1idcxkd6xck2r-whisper-cpp-1.9.5"
SUBSTITUTER = "https://cache.nixos-cuda.org"
PUBLIC_KEY = "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M="
# where `swarmbox-gpu setup` links the driver's libraries (docs/gpu.md). The Nix build finds libcuda there by itself, but on WSL2
# libcuda opens libdxcore by name, which only this folder has for a program linked against the glibc of Nix.
DRIVER_LIB = "/run/opengl-driver/lib"
NIX_PROFILE_NIX = "/nix/var/swarmbox/profile/bin/nix"
MODEL = "large-v3-turbo-q5_0"     # the model `auto` means on the GPU
# MB of free GPU memory a recording needs before it is given to the GPU: what whisper-cli took in the benchmark of 2026-12-02 on an
# RTX 5070 Ti (CUDA context and buffers included), plus some room. A model not listed needs the most.
NEED_MB = {"tiny": 800, "base": 900, "small": 1500, "medium": 2800, "large-v3-turbo-q5_0": 1500,
           "large-v3-turbo": 2600, "large-v3": 4700}
NEED_MB_OTHER = 4700


class GpuError(RuntimeError):
    pass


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


def env():
    """What the GPU whisper-cli needs in its environment."""
    return {"LD_LIBRARY_PATH": DRIVER_LIB}


class _Mem(ctypes.Structure):
    _fields_ = [("total", ctypes.c_ulonglong), ("free", ctypes.c_ulonglong), ("used", ctypes.c_ulonglong)]


def free_mb():
    """Free memory of the first NVIDIA GPU in MB, or None when there is no GPU the driver can show (no NVML, no device)."""
    test = os.environ.get("SWARMBOX_TEST_GPU_FREE_MB")
    if test is not None:
        return None if test == "none" else int(test)
    for name in (os.path.join(DRIVER_LIB, "libnvidia-ml.so.1"), "libnvidia-ml.so.1"):
        try:
            nv = ctypes.CDLL(name)
            break
        except OSError:
            continue
    else:
        return None
    try:
        if nv.nvmlInit_v2() != 0:
            return None
        try:
            handle = ctypes.c_void_p()
            if nv.nvmlDeviceGetHandleByIndex_v2(0, ctypes.byref(handle)) != 0:
                return None
            mem = _Mem()
            if nv.nvmlDeviceGetMemoryInfo(handle, ctypes.byref(mem)) != 0:
                return None
            return mem.free // (1 << 20)
        finally:
            nv.nvmlShutdown()
    except (AttributeError, OSError):
        return None


def present():
    return free_mb() is not None


def has_room(model):
    free = free_mb()
    return free is not None and free >= NEED_MB.get(model, NEED_MB_OTHER)


def supported():
    return (os.environ.get("SWARMBOX_TEST_ARCH") or platform.machine()) in ("x86_64", "amd64")


def _nix():
    test = os.environ.get("SWARMBOX_TEST_GPU_NIX")
    if test:
        return test
    if os.access(NIX_PROFILE_NIX, os.X_OK):
        return NIX_PROFILE_NIX
    return shutil.which("nix")


def install(log, models_dir, model=MODEL):
    """Realise the GPU build and fetch `model` (the GPU model of the setting). Raises GpuError. Safe to call twice at once: the second
    waits for the first, then finds the work done."""
    if not os.path.isfile(os.path.join(prefix(), "bin", "swarmbox-voice")):   # the source tree (a test) is not an install: no Nix there
        raise GpuError("%s is not an install of the voice addon" % prefix())
    if not supported():
        raise GpuError("the GPU part exists for x86-64 only")
    if not present():
        raise GpuError("the box has no NVIDIA GPU (docs/gpu.md: GPU=auto, then swarmbox reset)")
    os.makedirs(os.path.dirname(link()), exist_ok=True)
    with open(os.path.join(os.path.dirname(link()), ".lock"), "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if whisper_bin() is None:
            nix = _nix()
            if not nix:
                log("installing Nix first (swarmbox-stack setup)")
                if subprocess.run(["swarmbox-stack", "setup"], stdin=subprocess.DEVNULL).returncode != 0:
                    raise GpuError("Nix is not available: swarmbox-stack setup failed")
                nix = _nix()
                if not nix:
                    raise GpuError("Nix is not available after swarmbox-stack setup")
            log("downloading whisper.cpp with CUDA from %s (about 2.2 GB, once)" % SUBSTITUTER)
            cmd = [nix, "build", "--out-link", link(), STORE_PATH, "--extra-substituters", SUBSTITUTER,
                   "--extra-trusted-public-keys", PUBLIC_KEY, "--max-jobs", "0"]
            if subprocess.run(cmd, stdin=subprocess.DEVNULL).returncode != 0 or whisper_bin() is None:
                raise GpuError("the download of the GPU build failed (network, or the cache no longer has %s)" % STORE_PATH)
        if model in models.MODELS and model not in models.installed(models_dir):
            log("downloading the model %s" % model)
            try:
                models.fetch(model, models_dir)
            except models.ModelError as e:
                raise GpuError(str(e)) from None
    log("the GPU part is installed")


RETRY_AFTER = 6 * 3600   # seconds: a background install that failed is not tried again by the service before this (the command can)


def failed_recently(now):
    try:
        return now - os.path.getmtime(os.path.join(os.path.dirname(link()), ".failed")) < RETRY_AFTER
    except OSError:
        return False


def mark_failed(failed):
    path = os.path.join(os.path.dirname(link()), ".failed")
    try:
        if failed:
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w"):
                pass
        elif os.path.exists(path):
            os.unlink(path)
    except OSError:
        pass


def remove():
    """Delete the out-link: the next `swarmbox-stack gc` frees the store paths. The model file is kept (models.py)."""
    try:
        os.unlink(link())
        return True
    except FileNotFoundError:
        return False
