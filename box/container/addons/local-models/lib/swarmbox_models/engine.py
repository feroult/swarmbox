"""The engine: llama.cpp's llama-server, ONE pinned store path of nixpkgs per device, realised from a binary cache only (nothing is compiled
in the box), with an out-link in the install folder as its garbage-collector root (the image's swarmbox_gpu.py does the Nix part).

  gpu  the llama-cpp of nixpkgs 478c8314389e evaluated with `config.allowUnfree = true; config.cudaSupport = true;` on x86_64-linux, from
       cache.nixos-cuda.org (about 1.4 GB with its CUDA libraries); it runs with the driver's libraries (swarmbox_gpu.env()).
  cpu  the same llama-cpp evaluated without CUDA, from cache.nixos.org (about 230 MB); it picks the CPU variant it can use at run time.

To move them, evaluate `llama-cpp.outPath` of a newer nixpkgs both ways, check that the caches have them (`nix path-info --store
https://cache.nixos-cuda.org PATH`, and cache.nixos.org for the CPU one) and change VERSION in addon.conf (a test compares them).

Where a model runs (place): `cpu` uses the CPU engine; `gpu` needs a GPU and its engine; `auto` takes the GPU when the box has one and its
engine is installed, else the CPU. Test-only variables: SWARMBOX_TEST_MODELS_PREFIX (the install folder), SWARMBOX_TEST_LLAMA_SERVER (a fake
llama-server for both devices), plus those of swarmbox_gpu.py.
"""
import os
import sys

# The shared GPU code (swarmbox_gpu.py): in the image (an install is refreshed from the image at every start, prepare.sh, so the two
# match), or next to this addon in the repository (container/scripts); SWARMBOX_TEST_LIB (a test) comes first.
for _d in (os.environ.get("SWARMBOX_TEST_LIB") or "/nonexistent",
           os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "..", "scripts"), "/usr/local/lib/swarmbox"):
    if os.path.isfile(os.path.join(_d, "swarmbox_gpu.py")):
        sys.path.insert(0, os.path.abspath(_d))
        break
import swarmbox_gpu  # noqa: E402
from swarmbox_gpu import GpuError  # noqa: E402,F401

STORE = {"gpu": "/nix/store/5vlcsw6pvj9d46460dg2ny2rw5q1briz-llama-cpp-1.1.0",
         "cpu": "/nix/store/s6yshaagn0k96zdf6d2x8hq2a200n2yl-llama-cpp-1.1.0"}
SIZE = {"gpu": "about 1.4 GB", "cpu": "about 230 MB"}


def prefix():
    test = os.environ.get("SWARMBOX_TEST_MODELS_PREFIX")
    if test:
        return test
    return os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def models_dir():
    return os.path.join(prefix(), "models")


def link(device):
    return os.path.join(prefix(), "engine", "llama-cpp-" + device)


def server_bin(device):
    """The llama-server of `device` (gpu or cpu) when it is installed, else None."""
    test = os.environ.get("SWARMBOX_TEST_LLAMA_SERVER")
    if test is not None:
        return test or None
    exe = os.path.join(link(device), "bin", "llama-server")
    return exe if os.access(exe, os.X_OK) else None


def gpu_usable():
    """The box has an NVIDIA GPU the GPU engine can use (it exists for x86-64 only)."""
    return swarmbox_gpu.supported() and swarmbox_gpu.present()


def wanted(device_setting):
    """The engine an install fetches for models.device: gpu when the box has a usable GPU and the setting allows it, else cpu."""
    if device_setting == "cpu":
        return "cpu"
    if device_setting == "gpu" or gpu_usable():
        return "gpu"
    return "cpu"


def place(device_setting):
    """Where a model runs now: (device, llama-server) or raises GpuError with a sentence."""
    if device_setting in ("auto", "gpu") and gpu_usable() and server_bin("gpu"):
        return "gpu", server_bin("gpu")
    if device_setting == "gpu":
        if not gpu_usable():
            raise GpuError("models.device is gpu but the box has no NVIDIA GPU (docs/gpu.md)")
        raise GpuError("models.device is gpu but the GPU engine is not installed: run `swarmbox-models install`")
    if server_bin("cpu"):
        return "cpu", server_bin("cpu")
    raise GpuError("no engine is installed: run `swarmbox-models install`")


def install(device, log):
    """Realise the engine of `device`. Raises GpuError. Two installs at once wait for each other."""
    if not os.path.isfile(os.path.join(prefix(), "bin", "swarmbox-models")):   # the source tree (a test) is not an install: no Nix there
        raise GpuError("%s is not an install of the local-models addon" % prefix())
    if not swarmbox_gpu.supported():
        raise GpuError("the engine is pinned for x86-64 only")
    if device == "gpu" and not swarmbox_gpu.present():
        raise GpuError("the box has no NVIDIA GPU (docs/gpu.md: GPU=auto, then swarmbox reset)")
    with swarmbox_gpu.Lock(os.path.dirname(link(device))):
        if server_bin(device) is None:
            swarmbox_gpu.nix_or_setup(log)   # Nix first, then the download (it says so in this order)
            log("downloading llama.cpp for the %s (%s, once)" % (device.upper(), SIZE[device]))
            swarmbox_gpu.realise(STORE[device], link(device), "the %s engine" % device.upper(), log, cuda=device == "gpu")
            if server_bin(device) is None:
                raise GpuError("the %s engine has no bin/llama-server" % device.upper())


def remove(device):
    return swarmbox_gpu.unlink(link(device))


def env(device):
    return swarmbox_gpu.env() if device == "gpu" else {}
