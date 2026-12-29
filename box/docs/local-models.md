# Local models

The `local-models` addon runs a language model **in the box**, on the NVIDIA GPU when the box has one ([gpu.md](gpu.md)), and serves it
on `127.0.0.1:17690` with an OpenAI-compatible API. OpenCode uses it with no setting. It is optional: nothing is in the image, and
nothing is downloaded until you install it. Why it is built this way is at the end.

```sh
swarmbox addon install local-models     # the engine and one model: several GB, once
swarmbox-models status                  # in the box: engine, models, GPU memory, service
opencode                                # the model is OpenCode's default (local/qwen3-8b or local/qwen3-4b)
```

The Web Studio does the same in **Settings › Local models**: install the addon, see where the model runs (the GPU and its free
memory, or the CPU) and whether it is loaded, download or delete a model of the catalogue (with the download's progress), and choose
the model and the other settings below, **Unload** the model in memory, and update the engine (below). A failure there says in one
sentence what went wrong and what to do next. The model the settings use cannot be deleted there.
A download that stops (a lost connection, Cancel, the time limit) keeps what it got: run it again and it resumes, checked whole.
Before the first byte it checks the folder's free space, and stops with "needs X GB, Y GB free in FOLDER" when the model doesn't fit.

OpenCode reads the endpoint when the box starts. Right after an install, run `swarmbox-addon prepare` (or restart the box) so that it
sees the endpoint.

## What it installs

- **The engine:** llama.cpp's `llama-server` 1.1.0, one pinned store path of nixpkgs fetched with Nix from a binary cache, so nothing is
  compiled in the box. On a box with an NVIDIA GPU it is the CUDA build from `cache.nixos-cuda.org` (about 1.4 GB with its CUDA
  libraries). Otherwise it is the CPU build from `cache.nixos.org` (about 230 MB). If the CUDA build cannot be fetched, the CPU one is
  installed instead. Nix is installed first when the box has none (`swarmbox-stack setup`).
- **One model** from the catalogue, a pinned GGUF file checked against its SHA-256:

  | Name | File | GPU memory at 32768 tokens | Chosen by `auto` |
  |---|---|---|---|
  | `qwen3-8b` | 5.0 GB | about 8.4 GB | when the GPU has room for it plus the headroom (2 GB) |
  | `qwen3-4b` | 2.5 GB | about 6 GB | on a smaller GPU, and on the CPU |
  | `qwen3.6-35b-a3b` | 13.2 GB | about 13 GB at 64k tokens, some experts in RAM on a smaller GPU | never: choose it |

  Add another one with `swarmbox-models fetch NAME`, then select it with `models.model`. `qwen3.6-35b-a3b` is a mixture of experts
  (35B weights, 3B active per token) in the IQ3_XXS quantization: on a 16 GB card it runs all on the GPU with a context of about
  100k tokens; it needs RAM for the experts that do not fit a smaller card.

### Engines

The box carries only the pin of llama.cpp (`engine.py`); the engine itself is the Nix store path above, fetched at install. **Update llama.cpp** in Settings › Local models (or `swarmbox-models engine update`,
`--version TAG` for one release) installs a newer official release of llama.cpp from GitHub instead, for the device in use (`--device
gpu|cpu`), without waiting for a new image: each file is checked by its SHA-256, the engine is tested (`llama-server --version`) before
the box switches to it, and a failed or cancelled update leaves the engine in use as it was. It is kept in the models folder
(`models/.engine/<device>`). The page then says "release from GitHub", and **Use pinned** (`swarmbox-models engine reset`) goes back
to the build pinned with the box. `swarmbox-models engine status` says which one runs.

**Basalt** (`jesdga95/basalt`) is an optional second engine, for `.basalt` models, on an NVIDIA RTX 50-series GPU (Blackwell,
compute capability 12.0 or newer). On such a box the page offers **Install Basalt**, then **Update Basalt** and **Remove** (`swarmbox-models
engine update --backend basalt`, `engine reset --backend basalt`). It comes from the official GitHub release, checked by its SHA-256, with
its own Python environment and CUDA 13 runtime in `models/.engine/basalt/`, so nothing is installed in the box's system. On an older
NVIDIA GPU the page says what Basalt needs and what GPU the box has. A `.basalt` file of Hugging Face is added like a GGUF
(`swarmbox-models add`, below) and runs on Basalt; the plan, Parameters and Tune below are llama.cpp's.

On an RTX 5070 Ti (16 GB), `qwen3-8b` loaded in about 4 s, generated 136 tokens per second, and its tool calls worked (OpenCode needs
them). The engine exists for x86-64 only. On a Mac, run Ollama, llama.cpp or MLX on the host, reach it with `HOST_ACCESS=1`, and give
its address to OpenCode with `LOCAL_LLM_URL` and `LOCAL_LLM_MODEL` ([design.md](design.md), section 10).

## How it runs

- **The service** (`swarmbox-models serve`) starts with the box (the addon's `prepare.sh`) and loads nothing.
- **First request:** the request to `/v1/...` starts `llama-server` with the model and its plan (below). On the GPU, the free memory
  is read first. If it cannot hold what the plan takes, the answer is a 503 that says so, and nothing is loaded. A game or another
  model may hold the memory.
- **Idle:** after `models.idle` seconds with no request (default 600), `llama-server` stops and the GPU memory is free again. The next
  request loads the model again. **Unload** in Settings › Local models (shown while a model is loaded) or `swarmbox-models stop`
unloads it now.
- **The endpoint file:** `/tmp/swarmbox/local-llm.json` holds the URL, the model, its context, the output limit and the engine that
  serves the model (`engine`: `Basalt` or `llama.cpp`; OpenCode names its provider after it, `Basalt local`). OpenCode's
  `prepare.sh` reads it when `LOCAL_LLM_URL` is not set. Any other program may write the file instead, for example to point at a
  server on the host.

## Settings

Settings › Local models applies them at once, in the box: the model in memory is unloaded, and the next request loads what was
chosen. The addons are prepared again, so OpenCode's config names the new model. An OpenCode session that is already open keeps the
old model until it is started again. The same from a terminal in the box: `swarmbox-models use --model NAME` (also `--device`,
`--context`, `--idle` and `--vision`; `host` undoes one). These choices are kept in `models/params.json` and win over the host keys. The host
keys (`swarmbox config set KEY VALUE`, then `swarmbox reset`) stay the defaults of a new box:

| Key | Default | What it is |
|---|---|---|
| `models.model` | `auto` | a name of the catalogue (`swarmbox-models list`); `auto` is the largest that fits the GPU, else `qwen3-4b` |
| `models.device` | `auto` | `auto` (the GPU when the box has one and its engine is installed, else the CPU), `gpu` or `cpu` |
| `models.context` | `auto` | context window in tokens, 2048 to 131072, for every model; `auto` is the largest that fits (below). A model's own `context` parameter wins |
| `models.idle` | `600` | seconds with no request before the model is unloaded; `0` never unloads it |
| `models.vision` | `on` | `on`: a model that can read images gets them (see Images below); `off` loads it for text only |

## Images

With `models.vision` on (the default), a model that can read images loads with its vision projector, and the endpoint file says
`"images": true`: OpenCode then accepts images (pasted or attached) and sends them to it. Without it OpenCode is told that the model reads text only. Settings › Local models shows it as Images.

- **Basalt:** a `.basalt` pack holds its projector (the `vision/mmproj` section). The service reads the pack's header and starts the
  engine with `vision: dynamic` (the encoder runs inside the engine on the GPU: no memory at rest). A pack without a projector loads
  for text, as with `off`.
- **llama.cpp:** not yet. Its projector is a separate `mmproj-*.gguf` that the addon does not download, so a GGUF model loads for text.

Besides the catalogue, you can add any **GGUF model of a public repository**. In Settings › Local models, search for it (below) or
paste its address. In the box:

```sh
swarmbox-models search "qwen3 8b"                     # ranked GGUF repositories of the Hub
swarmbox-models files unsloth/Qwen3-8B-GGUF           # its models: address, quantization, size, how each fits this box
swarmbox-models add https://huggingface.co/Qwen/Qwen3-0.6B-GGUF/blob/main/Qwen3-0.6B-Q8_0.gguf   # --name NAME to choose its name
```

The box asks the Hub for the file's commit, size and SHA-256 and pins them, reads the file's header before downloading it (so that a
file that is not a GGUF the engine reads costs nothing, and the GPU memory it needs is known), downloads it with the same checks as
the catalogue, and lists it as yours. Choose it with `models.model NAME`. Its plan comes from the file's tensor table, like a model
of the catalogue once it is downloaded, and it can be tuned. `swarmbox-models remove NAME` deletes it and takes it out of the list.

**A model split in parts** (`NAME-00001-of-00002.gguf`, as llama.cpp's `gguf-split` writes a large one, and as Unsloth publishes
every quantization of Qwen4) is added from the address of any of its parts. Every part must be in the same folder of the
repository. Each part is pinned and checked by its own SHA-256, and kept as `user-NAME-0000i-of-0000N.gguf`, the names llama.cpp
looks for beside the first part. A download that stops keeps the parts already checked: `swarmbox-models fetch NAME` downloads only
the missing ones. The plan reads the tensors of every part.

Not accepted: a repository that needs a login (gated, such as Meta's Llama repositories, or private; look for an ungated GGUF copy),
a split model with a part missing, and other formats (safetensors: look for a `-GGUF` repository of the model). A model added this
way is not tested with OpenCode: some make tool calls poorly, and `auto` never chooses one.

### Search

**Search Hugging Face** asks the Hub for GGUF repositories that match (its own search, the most downloaded 50) and ranks them by a
score from 0 to 100 shown on each row, with what it is made of:

- **Relevance, 40 %:** the words of the query in the repository's name. A name that is the query, less `-GGUF`, counts in full.
- **Popularity, 35 %:** downloads of the last month (1 at a million, on a log scale), likes (1 at 3000) and the Hub's trending score
  (1 at 50). The best of the three weighs most: a model out today has no downloads counted yet, but it has likes and is trending.
- **Trust, 25 %:** who published it. A known publisher is 1: the labs that publish their own GGUFs (Qwen, Google, Meta, Mistral...)
  and the quantizers who publish them for llama.cpp at scale (ggml-org, Unsloth, bartowski, LM Studio, mradermacher). The
  publisher of the base model it names (someone's own fine-tune) is 0.7. A repository that names its base model is 0.5, and one
  that does not is 0.2. Trust says who made it, not that a file is good: every file is checked by its SHA-256 against what the Hub
  says, whoever made it.

A gated or private repository is listed with **needs a login** and scores 0: the box keeps no token, so it cannot download it.

**Models** opens a repository: its `.gguf` models, with a split model's parts as one, and without the files that are not a model
(`mmproj`, `imatrix`, an MTP head alone). Each shows its quantization, its size and how it fits this box:

- **fits the GPU:** the file plus 1.5 GB fits the GPU's memory less the headroom;
- **some in RAM:** what is over that fits in the RAM available (a MoE keeps experts in RAM and loses little speed; a dense model
  loses layers and is slower);
- **too big:** neither.

That is a guess from the size: once a model is downloaded, its plan comes from its tensors. **Recommended** marks the largest that
fits the GPU, else the largest whose overflow takes at most half the RAM available. **Add & download** adds it as above.

## Parameters and tuning

Each model runs with a **plan** for this box, which Settings › Local models shows on the model's row and in its **Parameters**:

- **The KV cache in `q8_0`** on the GPU: half of `f16`, at the same speed. On the CPU it stays `f16` (`q8_0` made a long prompt four
  times slower there).
- **The context:** the largest that fits, up to 131072 tokens and never more than the model was trained with. Only the layers that
  hold a KV cache count: in a hybrid model such as Qwen3.6, three layers in four are recurrent and take a fixed state, which is why a
  35B model can have a long context on 16 GB. On the CPU the context is 32768 (a long prompt there takes minutes).
- **Experts in RAM:** a mixture-of-experts model that does not fit keeps the experts of its first layers on the CPU
  (`--n-cpu-moe`). Each layer in RAM frees its experts' memory and costs a little speed, so the plan takes the fewest. A dense model
  that does not fit loses whole layers to the CPU, which is slow, so the plan says so.
- **The batch:** `-ub 2048` reads a long prompt (an agent's) about twice as fast as 512; `-ub 1024` frees about 0.5 GB and is tried
  before more experts go to RAM.
- **MTP** (multi-token prediction, about 25 % faster) when the file has its head and nothing is offloaded by layer.
- **The headroom:** every plan leaves this much GPU memory free, 2048 MB by default, for the desktop, a game or the voice addon.

The plan of a downloaded model comes from its file (each tensor's size, which layers have a KV cache, the experts, the MTP head).
Before the download, it comes from the catalogue's numbers. Either way it is an estimate.

**Checked by llama.cpp.** Before it loads a downloaded model on the GPU, the service asks llama.cpp (`llama-fit-params`, which comes
with the engine) what the plan really takes. That takes a second and allocates nothing. Some architectures need much more than the
estimate. A looped model such as Inkling 2 runs some layers several times. Its attention needs a compute buffer that grows with the
batch times the context: 16 GB at 80k tokens with `-ub 1024`. Moving experts to RAM does not give that memory back. When the
estimate does not fit, the service takes what llama.cpp says fits: the same search as Tune (below), so a smaller batch, more
layers of experts in RAM, and if it must, a shorter context. It takes about 10 seconds the first time. When the estimate fits, the service takes the fewest layers of experts in RAM that llama.cpp says fit. A
parameter set by hand is kept. The plan line then says "by llama.cpp's projection". The result is kept beside the model until its
file, its parameters or the headroom change.

**Parameters** sets any of these by hand for one model: context, experts in RAM, batch, KV type and MTP. Each one is `auto` or a
value. They are kept in the box (`models/params.json`), not as host keys: the next load uses them, with no `swarmbox reset`.

**Tune** (or `swarmbox-models tune NAME`) measures instead of estimating. It unloads the model. Then it asks llama.cpp what fits
on the GPU. First it finds the floor: the fewest layers of experts in RAM at all, at a short context and `-ub 128`. Each layer
above the floor costs speed. Inkling 2 Mini on an RTX 5070 Ti makes 52 tokens/s with 6 layers in RAM, 47 with 7, 38 with 9 and 20
with 19. So tune looks for the longest context, from the plan's down, where some batch (`-ub` 2048 to 128) fits within two layers
of the floor (a tenth of the layers in a large model). A smaller batch frees much of a looped model's compute buffer, and it reads
the prompt slower: 708 tokens/s at `-ub 256` and 440 at 128. Settings lists what fits at each context, and says so when it tunes at
a shorter context than the plan's. A context set in Parameters is kept. Then tune starts the configurations near the floor: for
each batch, its fewest layers in RAM and one or two more, with MTP on and off. Before each one it waits for the GPU's memory to come
back from the one before, so a driver that frees it late cannot make it look full. Without `llama-fit-params`
it starts configurations near the plan: a few more or fewer layers of experts in RAM, `-ub` 2048 or 1024, MTP on or off. For each one it sends
the same long prompt twice and reads the engine's speed. It also records the GPU memory the configuration really took. It keeps the
fastest one that leaves the headroom free. The service loads nothing while a tuning runs. Tuning takes a few minutes. Stop anything
else that uses the GPU first (a game), or the memory it measures is wrong. A change by hand forgets the tuning.

While it runs, Settings shows where it is: a progress bar, the elapsed time and about how long is left, the configuration that runs
and its step (loading, reading the prompt, generating with its speed live), and the GPU memory free. Each configuration gets its
result, the fastest one is marked, and a skipped one says why. The command says the same, a line per step, and one at least every
5 seconds while a step lasts.

A configuration is skipped as soon as it shows it cannot be the one:

- **The GPU memory fills up** (under 200 MB free). On WSL2 the driver then moves memory to RAM and a model drops to about 5 tokens
  per second.
- **It generates far too slowly:** under 5 tokens per second, or a quarter of the best so far, after 4 seconds of output.
- **Reading the prompt takes more than 3 minutes.**

**Cancel** (or Ctrl-C) stops a tuning at once. The configuration that runs is stopped, and the model's parameters stay as they were.

## Commands (in the box)

```
swarmbox-models status            engine, models, settings, GPU memory, and whether a model is loaded
swarmbox-models status --json     the same as one JSON object (what Settings › Local models reads)
swarmbox-models list              the catalogue, what is downloaded and what auto chooses
swarmbox-models fetch NAME        download a model of the catalogue
swarmbox-models remove NAME       delete a downloaded model (one you added also leaves the list)
swarmbox-models add REF           add a .gguf of Hugging Face by its address and download it (--name NAME); any part of a split model
swarmbox-models search QUERY      GGUF repositories of the Hub ranked by relevance, popularity and trust (--limit N, --json)
swarmbox-models files REPO        the models of one repository: address, quantization, size, how each fits this box (--json)
swarmbox-models use --model NAME  choose the model in the box, now (--device, --context, --idle too; host undoes one)
swarmbox-models params NAME       a model's parameters and its plan (JSON); --set KEY=VALUE (auto unsets), --reset, --headroom MB
swarmbox-models tune NAME         measure configurations on the GPU and keep the fastest that fits (--quick: four of them;
                                  --progress-json: its state as `@tune {json}` lines too, for Settings)
swarmbox-models stop              unload the model now
swarmbox-models engine [status|update|reset]
                                  the engine: update to an official GitHub release (--version TAG), back to the pinned one;
                                  --backend basalt for Basalt (update installs it, reset removes it), --device gpu|cpu
swarmbox-models endpoint          what the endpoint file says
```

Logs: `~/.local/state/swarmbox/local-models/serve.log` (loads and unloads) and `llama-server.log` (the engine's own output).

## Why it is built this way

- **Separate from voice.** Voice is an input (a goal on the bus) that holds a model only while a recording is transcribed; this addon
  is a provider (an endpoint other programs call) whose model stays in memory while in use. Merged, voice would need a multi-gigabyte
  install to hear a sentence. The two never name each other; they share only the box's `swarmbox_gpu.py` and the GPU's free memory.
- **llama.cpp, not Ollama.** Ollama manages models more comfortably, but it adds a second daemon with its own registry and storage and
  a binary outside Nix whose updates are not pinned. llama.cpp is fetched and pinned the way the rest of the box is (a Nix store path,
  checked models), and it has an OpenAI-compatible server of its own.
- **The endpoint file is the contract.** The addon writes `local-llm.json` in the run folder; OpenCode's `prepare.sh` reads it when
  `LOCAL_LLM_URL` is not set. Neither names the other, as a topic name links voice and the sysop: any program can write the file, any
  agent can read it.
- **The headroom covers voice.** The default 2048 MB left free on the GPU is more than the GPU Whisper needs (about 1.5 GB), so a
  recording still runs on the GPU while a model is loaded; when it is not there, voice falls back to the CPU, which costs speed, not a
  failure.
- **Estimate, then ask llama.cpp.** The plan (`plan.py`) is an estimate from the file's tensors. The compute buffer is the part it cannot
  know: a looped model runs some layers several times, and its buffer grows with the batch times the context, beyond what moving experts
  to RAM gives back. So the service asks `llama-fit-params` (`probe.py`, which adds the CUDA context, `CUDA_CONTEXT_MB`) before a load,
  and searches the batch, the experts in RAM and the context with it (Tune uses the same search).

## Security

- The service and `llama-server` listen on loopback only. A request whose `Host` is not `127.0.0.1`, `localhost` or `[::1]` with the
  port is refused, so a web page in the box cannot reach the service through a rebinding name. Nothing goes through the web port or
  the tunnel.
- There is no key. Anything that runs in the box can call the service, and it can already run any command.
- The engine is a pinned store path with a pinned signing key. Each model is checked against its pinned size and SHA-256 before it is
  used.

## Remove it

`swarmbox addon remove local-models` deletes the install with its models. The next `swarmbox-stack gc` frees the engine's store paths.
