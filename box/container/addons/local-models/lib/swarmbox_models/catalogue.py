"""The models the addon knows: each a pinned GGUF file of Hugging Face (repository, revision, file, size, SHA-256) and what its memory
depends on. Only a listed name can be fetched or loaded.

The memory a model needs on the GPU is its file, plus its KV cache (2 bytes, f16, for a key and a value per layer, KV head and head
dimension, per token of context), plus OVERHEAD_MB for the CUDA context and the compute buffers. Measured on 2026-12-02 on an RTX 5070 Ti
(16 GB), llama-server 1.1.0 with -fa on: qwen3-8b at 32768 tokens took 9451 MB (the formula says 10103), 136 tokens per second, and made
OpenCode-style tool calls (--jinja).

`auto` (models.model) is the largest model whose need, plus RESERVE_MB for others (the voice addon's GPU whisper), fits the TOTAL memory of
the GPU; without a GPU it is CPU_MODEL. Test-only variable: SWARMBOX_TEST_HF_URL (the base URL instead of https://huggingface.co).
"""
import hashlib
import os
import urllib.request

HF_URL = "https://huggingface.co"
OVERHEAD_MB = 700
RESERVE_MB = 1500
CPU_MODEL = "qwen3-4b"
AUTO_ORDER = ("qwen3-8b", "qwen3-4b")   # the models `auto` may choose on the GPU, largest first

MODELS = {
    "qwen3-4b": {"repo": "Qwen/Qwen3-4B-GGUF", "revision": "bc640142c66e1fdd12af0bd68f40445458f3869b", "file": "Qwen3-4B-Q4_K_M.gguf",
                 "size": 2497280256, "sha256": "7485fe6f11af29433bc51cab58009521f205840f5b4ae3a32fa7f92e8534fdf5",
                 "layers": 36, "kv_heads": 8, "head_dim": 128, "context": 32768},
    "qwen3-8b": {"repo": "Qwen/Qwen3-8B-GGUF", "revision": "7c41481f57cb95916b40956ab2f0b139b296d974", "file": "Qwen3-8B-Q4_K_M.gguf",
                 "size": 5027783488, "sha256": "d98cdcbd03e17ce47681435b5150e34c1417f50b5c0019dd560e4882c5745785",
                 "layers": 36, "kv_heads": 8, "head_dim": 128, "context": 32768},
}
OUTPUT = 8192   # the output limit OpenCode is told (tokens)


class ModelError(RuntimeError):
    pass


def kv_mb(name, context):
    m = MODELS[name]
    return 2 * 2 * m["layers"] * m["kv_heads"] * m["head_dim"] * context // (1 << 20)


def need_mb(name, context=None):
    """MB of GPU memory `name` takes with `context` tokens (its default when None)."""
    m = MODELS[name]
    return m["size"] // (1 << 20) + kv_mb(name, context or m["context"]) + OVERHEAD_MB


def auto(total_mb):
    """The model `auto` means with a GPU of `total_mb` (None: no GPU)."""
    if total_mb is not None:
        for name in AUTO_ORDER:
            if need_mb(name) + RESERVE_MB <= total_mb:
                return name
    return CPU_MODEL


def path(name, folder):
    return os.path.join(folder, MODELS[name]["file"])


def installed(folder):
    return sorted(n for n in MODELS if os.path.isfile(path(n, folder)))


def url(name):
    m = MODELS[name]
    return "%s/%s/resolve/%s/%s" % (os.environ.get("SWARMBOX_TEST_HF_URL") or HF_URL, m["repo"], m["revision"], m["file"])


def fetch(name, folder, log=lambda m: None):
    """Download `name` into `folder`, check its size and SHA-256, then move it in place. Raises ModelError."""
    if name not in MODELS:
        raise ModelError("unknown model '%s'; known: %s" % (name, ", ".join(sorted(MODELS))))
    m = MODELS[name]
    os.makedirs(folder, exist_ok=True)
    part = path(name, folder) + ".part"
    digest, got, shown = hashlib.sha256(), 0, -1
    try:
        with urllib.request.urlopen(url(name), timeout=60) as r, open(part, "wb") as f:
            while True:
                chunk = r.read(1 << 20)
                if not chunk:
                    break
                f.write(chunk)
                digest.update(chunk)
                got += len(chunk)
                tenth = got * 10 // m["size"]
                if tenth != shown and tenth < 10:
                    shown = tenth
                    log("%s: %d%% of %.1f GB" % (name, tenth * 10, m["size"] / 1e9))
        if got != m["size"] or digest.hexdigest() != m["sha256"]:
            raise ModelError("the download of %s is not the pinned file (size %d, want %d; or the checksum differs)" % (name, got, m["size"]))
        os.replace(part, path(name, folder))
    except (OSError, ValueError) as e:
        raise ModelError("the download of %s failed: %s" % (name, e)) from None
    finally:
        if os.path.exists(part):
            os.unlink(part)


def remove(name, folder):
    try:
        os.unlink(path(name, folder))
        return True
    except FileNotFoundError:
        return False
