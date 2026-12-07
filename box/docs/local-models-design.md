# Local models (design)

Status: **built** (steps 1 to 3 below); how to use it is in [local-models.md](local-models.md). It builds on the GPU of the box ([gpu.md](gpu.md)) and on what the voice addon proved there
([voice.md](voice.md), "The GPU"). The addon model, the bus and the roles are in [addons-design.md](addons-design.md).

## Purpose

Let an agent that can talk to an OpenAI-compatible server (OpenCode first) use a model that runs **in the box**, on the NVIDIA GPU when
there is one, with no account, no key and no network after the download. It is an **option** of the framework, not a part of it: nothing is
in the image, and nothing is downloaded or started until `swarmbox addon install local-models`.

## The name, and why it is not part of voice

**`local-models`**, not `llm`. The addon holds engines and model files that run in the box and serves them on loopback. A language model is
the first kind; a speech model (Whisper) or an embedding model could be others later, and `llm` would not fit them. The command is
`swarmbox-models`, the settings are `models.*`.

**Separate from voice, on purpose.** The two have different roles:

| | `voice` | `local-models` |
|---|---|---|
| Role | an *input*: microphone, text, a goal on the bus | a *provider*: an inference endpoint other programs call |
| Who uses it | whoever listens on the topic | whoever is pointed at the endpoint (OpenCode) |
| Model in memory | only while a recording is transcribed (about 1.2 GB) | resident while in use (5 to 15 GB), unloaded when idle |
| Without the other | works (whisper.cpp of its own, on the CPU or the GPU) | works |

Merging them would make voice depend on a multi-gigabyte install to hear a sentence, and make a model server depend on the microphone code.
Following the rule of addons-design.md, the two never name each other. What they really share is:

1. **Code**: fetching a pinned CUDA build from Nix, reading the free GPU memory through NVML, the driver's library path. Today this is in
   `swarmbox_voice/gpu.py`; step 1 below moves the generic part into the image, next to `swarmbox-gpu`, for both.
2. **The GPU memory.** Each one reads the free memory before it loads; see "Sharing the GPU".

Whether voice should one day transcribe through `local-models` (one owner of the GPU memory) is an open question, decided by measurement
and not by tidiness.

## What it is

```
OpenCode ──HTTP (OpenAI API)──> 127.0.0.1:17690  swarmbox-models serve  ──starts on demand──> llama-server (CUDA, or CPU)
                                                     │                                              │
                                                     └── stops it after models.idle with no request ┘   model: <install>/models/*.gguf
```

- **The engine: `llama-server` of llama.cpp.** Same family as whisper.cpp (ggml, GGUF files), an OpenAI-compatible API of its own. Fetched
  exactly as the GPU whisper is: one pinned store path of nixpkgs built with `cudaSupport`, from `cache.nixos-cuda.org` with the pinned key,
  `--max-jobs 0` (nothing compiled in the box), an out-link in the install as its GC root. The CPU build is the ordinary nixpkgs package from
  the default cache. CUDA is unfree: it is downloaded only by this addon, only on a box with the GPU.
- **Ollama was considered.** It manages models more comfortably, but it adds a second daemon with its own registry and storage and a binary
  outside Nix, and its updates are not pinned. llama.cpp keeps one way of fetching and pinning things across the box. If an agent turns out
  to speak only Ollama's API, the proxy can add that route later.
- **The catalogue.** A short list of models in `catalogue.py`, each a pinned URL (Hugging Face) and a SHA-256, with the GPU memory it needs at
  the default context, as voice does with Whisper. Chosen by a benchmark on the owner's GPU (an RTX 5070 Ti, 16 GB), recorded in the docs:
  speed in tokens per second, memory, and whether OpenCode's tool calls work with it. Only one model is fetched at install (the default for
  what the box has); `swarmbox-models fetch NAME` adds others.
- **The proxy: `swarmbox-models serve`.** A small Python service, started by the addon's `prepare.sh` at every start of the box (services
  are the addon's business, addons-design.md), listening on `127.0.0.1:17690`. It loads nothing at start. On the first request it checks the
  free GPU memory, starts `llama-server` on another loopback port with the model of the setting, waits for it to be ready and forwards; with
  no request for `models.idle` it stops it, which gives the GPU memory back. One model is loaded at a time; a request for another model
  name is answered with an error that says which one is loaded (switching models on demand is a later step).

## How OpenCode finds it

OpenCode already has a local provider: its `prepare.sh` renders it from `LOCAL_LLM_URL` and `LOCAL_LLM_MODEL` (design.md, section 9).
Today those come from the host's environment (`ENV_KEYS`), and the user runs the server.

Proposal: a **well-known file** as the link, the way a topic name links voice and the sysop. `local-models` writes
`$SB_RUN_DIR/local-llm.json` (`{"url": "http://127.0.0.1:17690/v1", "model": "...", "context": N, "output": N, "engine": "Basalt"}`) when it is installed, and
removes it when it is removed. OpenCode's `prepare.sh` uses `LOCAL_LLM_*` when they are set, else that file when it exists, else no local
provider. Neither names the other: any program can write the file (a script pointing at Ollama on the host), and any agent can read it.
The proxy writes the file without loading anything, since the port is fixed and the server starts on the first request.

The order at start is right: `swarmbox-addon prepare` runs the addons in the order of their names, so `local-models` writes the file before
OpenCode reads it. Right after an install, OpenCode sees it at the next `swarmbox-addon prepare` or box start.

## Sharing the GPU

The model is the large tenant: up to 15 GB on a 16 GB card, held while it is in use.

- Before loading, the proxy reads the free memory through NVML (the shared code). With too little free (a game, another model, a nested
  container), it answers 503 with a sentence that says so, instead of loading half the model on the CPU, which is slow enough to look hung.
- Every plan leaves a headroom free (2048 MB by default, a setting kept in the box: `params.json`), which covers the GPU whisper's
  1500 MB, so a recording still goes to the GPU while a model is loaded. Voice already falls back to the CPU when the memory is not
  there, so a wrong guess costs speed (0.8 s becomes 3.7 s), not a failure.
- On WSL2, a model that outgrows the GPU memory is paged to RAM by the driver and drops to about 5 tokens per second. That is why the
  plan (plan.py) keeps a headroom, and why tuning measures the memory a configuration really takes.

## The plan and tuning

`plan.py` turns a model's layout into a llama-server command line. The layout comes from the GGUF's tensor table (`gguf.read_layout`,
cached next to the file) or from the catalogue's numbers before the download. The rules come from measurements with llama.cpp on an RTX
5070 Ti (16 GB, WSL2) for coding agents:

- the KV cache in `q8_0` on the GPU, `f16` on the CPU;
- the experts of the first N layers in RAM before a dense layer leaves the GPU;
- `-ub 2048 -b 4096`, then 1024;
- `-np 1` and `--fit off`;
- `-t 12` when weights are on the CPU;
- MTP when there is a head and no layer offload.

The context grows into what is left, up to 131072 tokens. Only KV layers count. A sliding-window layer holds its window, and MLA holds
one latent. `params.json` holds the per-model overrides and the headroom. `tune.py` starts each configuration near the plan as its own
llama-server, under a lock that makes the service refuse to load (503 `tuning`). It measures the generation and prefill speed from
llama-server's timings, and the GPU memory as free-before minus the least free seen. The fastest configuration that leaves the headroom
is saved with a record. A plan with that record uses the measured memory instead of the estimate. While it measures, it streams the warm-up answer.
A configuration that fills the GPU (under 200 MB free), generates far too slowly or reads the prompt for minutes is skipped there and
then. Its state goes to Settings as `@tune {json}` lines: the job keeps the last one as its `detail`, and the progress line stays the
human one. Cancel is `POST /api/jobs/<id>/cancel`: the job's AbortSignal sends SIGTERM, and tune stops its llama-server, frees its lock
and keeps nothing.
- `models.idle` (default 10 minutes) bounds how long an unused model holds the GPU.

`probe.py` asks llama.cpp for the truth that `plan.py` estimates. `llama-fit-params` runs with the plan's flags and `-fitt 0 -v`. It
builds the model, its KV cache and its compute graph without allocating anything, then prints a row for each GPU: model, context
and compute (about 0.4 s). The CUDA context comes on top, about 350 MB on the RTX 5070 Ti (`CUDA_CONTEXT_MB` = 400).

The compute buffer is the part the estimate cannot know. In Inkling 2 (`inkling2_loop`) the loop is unrolled to 48 layers. Its
compute buffer grows with ub × ctx: 3.7 GB at 8k tokens with `-ub 1024`, and 16.2 GB at 80k. Op-offload also makes the buffer
grow as experts leave the GPU, so the total stops falling after a few layers.

The projection never grows as `--n-cpu-moe` grows, so `least_experts` finds the fewest layers of experts in RAM with a binary
search. `search` first finds the floor at the shortest context and `-ub 128`. Then, at each context from the plan's down, it checks
each batch side by side. One projection says whether the batch fits within `tolerance()` of the floor (two layers, or a tenth of
them). A batch that fits only far above it gets one more projection, to say whether it fits at all; its exact n is not searched.
The search stops at the first context with a batch near the floor. For Inkling 2 Mini that takes 50 projections, about 10 s, where
an exact n for every batch took 83 projections and 38 s. Measured on an RTX 5070 Ti:

| context | `-ub` | layers in RAM | generation | prefill |
|---|---|---|---|---|
| 16384 | 256 | 6 | 51.9 tokens/s | 708 tokens/s |
| 16384 | 128 | 5 | 53.8 | 489 |
| 32768 | 128 | 6 | 51.6 | 441 |
| 32768 | 64 | 6 | 51.6 | 257 |
| 16384 | 256 to 1024 | 19 to 23 | 19 to 20 | 520 to 670 |

`-ub 64` is left out: the prompt is read too slowly. `best_option` takes the largest batch within one layer of the fewest. `placement.fitted_plan` uses the projection at each GPU load and keeps the result in `.fit-NAME.json`. The cache key is made
of the file, the parameters, the headroom and the estimate. `tune.py` uses `search` to choose the context and what it measures.

## On a box without the GPU

`models.device` is `auto` (the GPU when it is there, else the CPU), `gpu` or `cpu`. On the CPU only a small model is usable, so the
default model there is a small one and the docs say what to expect. On macOS the GPU does not reach the VM ([gpu.md](gpu.md)): the
better way there is Ollama, llama.cpp or MLX on the Mac, reached with `HOST_ACCESS=1` and `LOCAL_LLM_URL`, without this addon.

## Settings

Host keys, passed as `SWARMBOX_MODELS_*` only when they differ from the default, like `voice.*` (design.md, section 9):

| Key | Default | What it is |
|---|---|---|
| `models.model` | `auto` | a name of the catalogue; `auto` is the default for the GPU or the CPU |
| `models.device` | `auto` | `auto`, `gpu` or `cpu` |
| `models.context` | `auto` | context window in tokens for every model; `auto` is the largest that fits (plan.py) |
| `models.idle` | `600` | seconds with no request before the model is unloaded |
| `models.vision` | `on` | `on` or `off`: image input for a model that can read images |

Settings › Local models applies them in the box instead (`swarmbox-models use`): the box cannot write the host's config, so the
choice is kept in `models/params.json` ("settings"). It wins over the host keys (`config.effective`), and the service reads it at
each load. Changing the model then unloads the one in memory, writes the endpoint file again and runs `swarmbox-addon prepare`, which
renders OpenCode's config again. The host keys stay the defaults of a new box.

## Security

- The proxy and `llama-server` listen on loopback only. Nothing goes through the voice front or the tunnel; the endpoint is not
  reachable from the phone or the host.
- No key: anything that runs in the box can call it, which adds nothing to what a program in the box can already do.
- The model files are checked against the pinned SHA-256 before use; the engine is a pinned store path with a pinned signing key.

## Install and disk

- `swarmbox addon install local-models`: the engine (CUDA about 1.4 GB, CPU about 230 MB) and one model (2.5 or 5 GB). It is a heavy job, like a first stack build: one at a time on WSL2.
- `swarmbox-models list | fetch NAME | remove NAME | status`; `status` says the engine, the models, what is loaded and the free GPU memory.
- `swarmbox addon remove local-models` deletes the out-links and the model files; the next `swarmbox-stack gc` frees the store paths.

## What it does not do

- It does not serve Claude Code, Codex or Antigravity: they use their own providers. It is for agents that accept an OpenAI-compatible
  endpoint (OpenCode).
- It does not train or fine-tune, and it has no model store beyond the catalogue and the user's own models. A user's model is a
  GGUF of a public Hugging Face repository added by its address (`swarmbox-models add`, Settings › Local models, which can also search
  the Hub and rank what it finds: `swarmbox-models search`, `files`). It is one `.gguf` file, or a model split in parts
  (`-00001-of-0000N.gguf`) added whole from the address of any part, each part pinned on its own. It is pinned like a catalogue
  entry (the commit, size and SHA-256 the Hub gives when it is added), its header is read before the download (a GGUF the engine
  reads, and its layout once downloaded, from the tensors of every part), and it is kept in `models/user-models.json`. It is not
  benchmarked with OpenCode, so `auto` never chooses it. Gated or private repositories are refused: the box keeps no Hugging Face
  token.
- It does not replace the main agent: a model that fits 16 GB is useful for OpenCode and small tasks, not as an equal of a frontier model.

## Steps

1. **Shared GPU code.** Move the generic part of `swarmbox_voice/gpu.py` (pinned Nix fetch, NVML free memory, driver library path) into the
   image next to `swarmbox-gpu`; voice uses it, its tests stay green. No user-visible change. Only that Python module (a few KB, standard
   library and `ctypes`; NVML comes from the host's driver) goes into the image: the CUDA builds and the models stay out of it, fetched by
   Nix when an addon is installed on a box with the GPU. A copy in each addon would drift, and addons have no dependencies on each other.
2. **The addon.** Engine, catalogue with one benchmarked model, proxy with on-demand load and idle unload, `swarmbox-models`, the settings,
   docs (`docs/local-models.md`) and a changelog fragment.
3. **OpenCode.** Its `prepare.sh` reads `$SB_RUN_DIR/local-llm.json` when `LOCAL_LLM_*` are unset; proven end to end with a real OpenCode
   doing a tool call on the local model.

## Tests

As for voice: unit tests with a fake `llama-server` and a fake free memory (`SWARMBOX_TEST_GPU_FREE_MB`), never the machine's GPU or the
real Nix; the proxy's load, forward, idle unload, 503 without memory and the endpoint file; OpenCode's `prepare.sh` with and without the
file. An end-to-end run on the real GPU was done by hand in a nested test box (see the commit that added the addon).

## Open questions

- Which models make the catalogue, and whether OpenCode's tool calls work well enough with them: answered by the benchmark of step 2.
- Switching models on demand (several names, one loaded at a time) or keeping a single model.
- Whether voice transcribes through `local-models` one day, so that one service owns the GPU memory; only if the two are seen fighting for it.
- An Ollama-compatible route in the proxy, if an agent needs it.
