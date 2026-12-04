"""The GPU code addons share (docs/gpu.md): the free memory of the NVIDIA GPU, the driver's library path, and a pinned CUDA build from Nix.

Installed in the image as /usr/local/lib/swarmbox/swarmbox_gpu.py (an addon imports it from there, swarmbox_voice/gpu.py and
swarmbox_models/gpu.py); in the repository it is container/scripts/swarmbox_gpu.py. Standard library only: NVML is read through ctypes
from the host's driver. Nothing heavy is here: the CUDA builds and the models are fetched by the addons, into their own install folders.

A pinned build is ONE store path of nixpkgs evaluated with `config.allowUnfree = true; config.cudaSupport = true;` on x86_64-linux,
realised from the CUDA binary cache of NixOS (signed with the pinned key; `--max-jobs 0`, so nothing is ever compiled in the box), with an
out-link that is also its garbage-collector root: `swarmbox-stack gc` keeps it until the link is deleted.

Test-only variables: SWARMBOX_TEST_GPU_FREE_MB (the free GPU memory in MB, `none` for no GPU), SWARMBOX_TEST_GPU_TOTAL_MB (its total,
default 16384, read only with the first), SWARMBOX_TEST_GPU_USED_FILE (MB a fake program says it holds: taken from the free memory),
SWARMBOX_TEST_GPU_NIX (the nix program),
SWARMBOX_TEST_ARCH (the machine, as for swarmbox-addon).
"""
import ctypes
import fcntl
import os
import platform
import shutil
import subprocess

SUBSTITUTER = "https://cache.nixos-cuda.org"
PUBLIC_KEY = "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M="
# where `swarmbox-gpu setup` links the driver's libraries (docs/gpu.md). A Nix CUDA build finds libcuda there by itself, but on WSL2
# libcuda opens libdxcore by name, which only this folder has for a program linked against the glibc of Nix.
DRIVER_LIB = "/run/opengl-driver/lib"
NIX_PROFILE_NIX = "/nix/var/swarmbox/profile/bin/nix"
RETRY_AFTER = 6 * 3600   # seconds: a background install that failed is not tried again before this (a command can)


class GpuError(RuntimeError):
    pass


def env():
    """What a Nix CUDA program needs in its environment."""
    return {"LD_LIBRARY_PATH": DRIVER_LIB}


class _Mem(ctypes.Structure):
    _fields_ = [("total", ctypes.c_ulonglong), ("free", ctypes.c_ulonglong), ("used", ctypes.c_ulonglong)]


def _memory():
    """(total, free) of the first NVIDIA GPU in MB, or None when there is no GPU the driver can show (no NVML, no device)."""
    test = os.environ.get("SWARMBOX_TEST_GPU_FREE_MB")
    if test is not None:
        if test == "none":
            return None
        used = 0
        try:
            with open(os.environ.get("SWARMBOX_TEST_GPU_USED_FILE") or "/nonexistent") as f:
                used = int(f.read().strip() or 0)
        except (OSError, ValueError):
            pass
        return int(os.environ.get("SWARMBOX_TEST_GPU_TOTAL_MB") or 16384), int(test) - used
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
            return mem.total // (1 << 20), mem.free // (1 << 20)
        finally:
            nv.nvmlShutdown()
    except (AttributeError, OSError):
        return None


def free_mb():
    """Free memory of the first NVIDIA GPU in MB (a read through NVML: it takes nothing), or None without a GPU."""
    mem = _memory()
    return None if mem is None else mem[1]


def total_mb():
    """Total memory of the first NVIDIA GPU in MB, or None without a GPU."""
    mem = _memory()
    return None if mem is None else mem[0]


def compute_cap():
    """(major, minor) CUDA compute capability of the first NVIDIA GPU (e.g. (12, 0) for Blackwell), or None without a GPU."""
    test = os.environ.get("SWARMBOX_TEST_GPU_COMPUTE_CAP")
    if test is not None:
        if test in ("", "none"):
            return None
        try:
            a, _, b = test.partition(".")
            return int(a), int(b or 0)
        except ValueError:
            return None
    if os.environ.get("SWARMBOX_TEST_GPU_FREE_MB") is not None:
        return None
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
            major, minor = ctypes.c_int(), ctypes.c_int()
            if nv.nvmlDeviceGetCudaComputeCapability(handle, ctypes.byref(major), ctypes.byref(minor)) != 0:
                return None
            return int(major.value), int(minor.value)
        finally:
            nv.nvmlShutdown()
    except (AttributeError, OSError):
        return None


def present():
    return free_mb() is not None


def supported():
    """The pinned CUDA builds exist for x86-64 only."""
    return (os.environ.get("SWARMBOX_TEST_ARCH") or platform.machine()) in ("x86_64", "amd64")


def nix():
    """The nix program, or None."""
    test = os.environ.get("SWARMBOX_TEST_GPU_NIX")
    if test:
        return test
    if os.access(NIX_PROFILE_NIX, os.X_OK):
        return NIX_PROFILE_NIX
    return shutil.which("nix")


def nix_or_setup(log):
    """The nix program, installing Nix first (swarmbox-stack setup) when the box has none. Raises GpuError."""
    found = nix()
    if found:
        return found
    log("installing Nix first (swarmbox-stack setup)")
    if subprocess.run(["swarmbox-stack", "setup"], stdin=subprocess.DEVNULL).returncode != 0:
        raise GpuError("Nix is not available: swarmbox-stack setup failed")
    found = nix()
    if not found:
        raise GpuError("Nix is not available after swarmbox-stack setup")
    return found


def realise(store_path, out_link, name, log, cuda=True):
    """Realise `store_path` from the binary cache only, with `out_link` as its GC root. `cuda` adds the CUDA cache of NixOS and its key
    (a CPU build comes from the default cache). `name` (such as "the GPU build") is for the error. Raises GpuError."""
    nix_bin = nix_or_setup(log)
    cmd = [nix_bin, "build", "--out-link", out_link, store_path]
    if cuda:
        cmd += ["--extra-substituters", SUBSTITUTER, "--extra-trusted-public-keys", PUBLIC_KEY]
    cmd += ["--max-jobs", "0"]
    if subprocess.run(cmd, stdin=subprocess.DEVNULL).returncode != 0 or not os.path.exists(out_link):
        raise GpuError("the download of %s failed (network, or the cache no longer has %s)" % (name, store_path))


class Lock:
    """An exclusive lock on `folder`/.lock, so two installs at once wait for each other."""

    def __init__(self, folder):
        self.folder = folder

    def __enter__(self):
        os.makedirs(self.folder, exist_ok=True)
        self.f = open(os.path.join(self.folder, ".lock"), "w")
        fcntl.flock(self.f, fcntl.LOCK_EX)
        return self

    def __exit__(self, *exc):
        self.f.close()


def failed_recently(folder, now):
    """A background install into `folder` failed less than RETRY_AFTER ago."""
    try:
        return now - os.path.getmtime(os.path.join(folder, ".failed")) < RETRY_AFTER
    except OSError:
        return False


def mark_failed(folder, failed):
    path = os.path.join(folder, ".failed")
    try:
        if failed:
            os.makedirs(folder, exist_ok=True)
            with open(path, "w"):
                pass
        elif os.path.exists(path):
            os.unlink(path)
    except OSError:
        pass


def unlink(out_link):
    """Delete an out-link: the next `swarmbox-stack gc` frees its store paths. False when there was none."""
    try:
        os.unlink(out_link)
        return True
    except FileNotFoundError:
        return False
