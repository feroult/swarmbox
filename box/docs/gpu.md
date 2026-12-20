# GPU: the host's NVIDIA GPU in the box and in its containers

When the host has an NVIDIA GPU that containers can use, the box gets it, and so does every container started inside the box,
with no flag. Nothing is installed in the box and nothing is configured: `swarmbox` finds the GPU when it creates the box.

```
host (Linux or WSL2, NVIDIA driver) ──> the box: nvidia-smi, CUDA, PyTorch, Nix ──> nested `podman run`: the same GPU
```

## What you do

| Host | What it needs | What you run |
|---|---|---|
| WSL2, with `nvidia-smi` working in WSL | nothing more: the Windows driver is enough | nothing |
| WSL2 or Linux with the NVIDIA Container Toolkit | its CDI spec (`/etc/cdi/*.yaml` or `/var/run/cdi/`) | `sudo nvidia-ctk cdi generate --output=/etc/cdi/nvidia.yaml` once |
| Linux with an NVIDIA driver only | install the [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html), then the line above | `swarmbox` says so when it creates the box |
| macOS | no NVIDIA, and Metal does not reach a Linux VM | run the GPU work on the Mac (Ollama, llama.cpp, MLX) and reach it from the box with `HOST_ACCESS=1` |

Recent versions of the NVIDIA Container Toolkit keep the CDI spec up to date by themselves after a driver update (the `nvidia-cdi-refresh` service); with an
older one, run the `generate` line again.

A box created before the host had a GPU (or before this version) gets it with `swarmbox reset`, the step `swarmbox update` already
asks for; until then `swarmbox` says at every entry that a setting changed. The workspace and the volumes are kept.

## The setting

`GPU` (`swarmbox config set GPU <value>`), applied when the box is created:

| Value | The box | Nested containers |
|---|---|---|
| `auto` (default) | the GPU, when the host has one | every one gets it, with no flag |
| `box` | the GPU | only those run with `--device nvidia.com/gpu=all` |
| `off` | no GPU | none |

The [voice addon](voice.md) uses the GPU when its recognizer is Whisper: it downloads a CUDA build of whisper.cpp from Nix and transcribes
there while the GPU has the memory free, and only while a recording is transcribed ("The GPU" in voice.md). Parakeet, its default
recognizer, runs on the CPU only, so a box that keeps the default does not use the GPU for voice. The [local-models addon](local-models.md) runs language models
there the same way: a CUDA build of llama.cpp from Nix, a model loaded on the first request and unloaded when idle. Both use the box's
`swarmbox_gpu.py` (NVML, the driver's libraries, the pinned Nix build).

## Check it

```sh
swarmbox-gpu status                                            # what the box has
nvidia-smi                                                     # in the box
podman run --rm docker.io/nvidia/cuda:12.9.1-base-ubuntu24.04 nvidia-smi   # in a nested container
```

`serve.log` (`~/.local/state/swarmbox/serve.log` in the box) has the lines of `swarmbox-gpu setup`, and a part that failed is
also a warning of the box (`swarmbox` prints it).

## How it works

**On the host**, `swarmbox` looks when it creates the box (`detect_gpu` in the host script):

- a CDI spec of the host names `nvidia.com/gpu` (the NVIDIA Container Toolkit made it): the box gets `--device nvidia.com/gpu=all`, the
  standard way to give a GPU to Podman, rootless, with no extra privilege;
- otherwise, on WSL2, `/dev/dxg` exists and `/usr/lib/wsl/lib` has the NVIDIA `libcuda`: the box gets `--device /dev/dxg` and `/usr/lib/wsl` read-only, which
  is all CUDA needs on WSL2 (the driver is the one of Windows);
- otherwise no GPU. A host with an NVIDIA driver and no spec gets one line with the command above.

The box gets `SWARMBOX_GPU=auto|box`, and the fingerprint of the box records the GPU only when it gets one, so a box without a GPU is
not reset by this change.

**In the box**, `swarmbox-gpu setup` runs at every start (serve step 6d, before the nested Podman service):

1. on WSL2, `/usr/lib/wsl/lib` goes into the loader cache, so every program of the box finds `libcuda`;
2. `/run/opengl-driver/lib` holds links to the driver's libraries: that is where the CUDA packages of Nix look for them, so the
   [stacks](stacks.md) work with no `nixGL`;
3. `nvidia-ctk` (in the image) writes the CDI spec of what the box has, `/etc/cdi/swarmbox-nvidia.yaml`. It is written again at
   every start, so a driver update of the host never leaves a stale spec. It is in `/etc/cdi` because `podman build` (buildah)
   reads no other folder: with the default device of step 4, a spec only in `/var/run/cdi` made every `RUN` of a nested build fail;
4. with `GPU=auto`, the drop-in `/etc/containers/containers.conf.d/50-swarmbox-gpu.conf` makes `nvidia.com/gpu=all` a default
   device of every nested container. It is written only when the spec was: a default device that cannot be resolved would make
   every nested `podman run` fail.

## Limits

- **NVIDIA only** for now. AMD (ROCm, `/dev/kfd` and `/dev/dri`) and Intel (`/dev/dri`) need the `render` group of the host,
  `--group-add keep-groups` and `crun`, at both levels; they are not passed.
- A nested container run with its **own `--device` list** gets that list instead of the default one: add
  `--device nvidia.com/gpu=all` to it.
- The default device comes from the box's `containers.conf`, which the `podman` command reads. A client of the nested
  Docker-compatible API (`docker compose` through the socket) asks for its devices itself.
- SELinux hosts (Fedora, RHEL) may need `sudo setsebool -P container_use_devices on` for a container to open the device.
