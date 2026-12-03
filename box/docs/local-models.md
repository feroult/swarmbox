# Local models

The `local-models` addon runs a language model **in the box**, on the NVIDIA GPU when the box has one ([gpu.md](gpu.md)), and serves it
on `127.0.0.1:17690` with an OpenAI-compatible API. OpenCode uses it with no setting. It is optional: nothing is in the image, and
nothing is downloaded until you install it. The design and its reasons are in [local-models-design.md](local-models-design.md).

```sh
swarmbox addon install local-models     # the engine and one model: several GB, once
swarmbox-models status                  # in the box: engine, models, GPU memory, service
opencode                                # the model is OpenCode's default (local/qwen3-8b or local/qwen3-4b)
```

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
  | `qwen3-8b` | 5.0 GB | about 10 GB | when the GPU has room for it plus 1.5 GB for others |
  | `qwen3-4b` | 2.5 GB | about 7.7 GB | on a smaller GPU, and on the CPU |

  Add another one with `swarmbox-models fetch NAME`, then select it with `models.model`.

On an RTX 5070 Ti (16 GB), `qwen3-8b` loaded in about 4 s, generated 136 tokens per second, and its tool calls worked (OpenCode needs
them). The engine exists for x86-64 only. On a Mac, run Ollama, llama.cpp or MLX on the host, reach it with `HOST_ACCESS=1`, and give
its address to OpenCode with `LOCAL_LLM_URL` and `LOCAL_LLM_MODEL` ([design.md](design.md), section 10).

## How it runs

- **The service** (`swarmbox-models serve`) starts with the box (the addon's `prepare.sh`) and loads nothing.
- **First request:** the request to `/v1/...` starts `llama-server` with the model. On the GPU, the free memory is read first. If it
  cannot hold the model plus 1.5 GB for others (the [voice](voice.md) addon's GPU whisper, for one), the answer is a 503 that says so,
  and nothing is loaded. A game or another model may hold the memory.
- **Idle:** after `models.idle` seconds with no request (default 600), `llama-server` stops and the GPU memory is free again. The next
  request loads the model again. `swarmbox-models stop` unloads it now.
- **The endpoint file:** `/tmp/swarmbox/local-llm.json` holds the URL, the model, its context and the output limit. OpenCode's
  `prepare.sh` reads it when `LOCAL_LLM_URL` is not set. Any other program may write the file instead, for example to point at a
  server on the host.

## Settings

The host keys, applied when the box is created (`swarmbox config set KEY VALUE`, then `swarmbox reset`):

| Key | Default | What it is |
|---|---|---|
| `models.model` | `auto` | a name of the catalogue (`swarmbox-models list`); `auto` is the largest that fits the GPU, else `qwen3-4b` |
| `models.device` | `auto` | `auto` (the GPU when the box has one and its engine is installed, else the CPU), `gpu` or `cpu` |
| `models.context` | `auto` | context window in tokens, 2048 to 131072; `auto` is the model's default (32768). The memory grows with it |
| `models.idle` | `600` | seconds with no request before the model is unloaded; `0` never unloads it |

## Commands (in the box)

```
swarmbox-models status            engine, models, settings, GPU memory, and whether a model is loaded
swarmbox-models list              the catalogue, what is downloaded and what auto chooses
swarmbox-models fetch NAME        download a model of the catalogue
swarmbox-models remove NAME       delete a downloaded model
swarmbox-models stop              unload the model now
swarmbox-models endpoint          what the endpoint file says
```

Logs: `~/.local/state/swarmbox/local-models/serve.log` (loads and unloads) and `llama-server.log` (the engine's own output).

## Security

- The service and `llama-server` listen on loopback only. A request whose `Host` is not `127.0.0.1`, `localhost` or `[::1]` with the
  port is refused, so a web page in the box cannot reach the service through a rebinding name. Nothing goes through the web port or
  the tunnel.
- There is no key. Anything that runs in the box can call the service, and it can already run any command.
- The engine is a pinned store path with a pinned signing key. Each model is checked against its pinned size and SHA-256 before it is
  used.

## Remove it

`swarmbox addon remove local-models` deletes the install with its models. The next `swarmbox-stack gc` frees the engine's store paths.
