"""The models the addon knows: each a pinned GGUF file of Hugging Face (repository, revision, file, size, SHA-256) and what its memory
depends on. Only a listed name can be fetched or loaded.

Where a model goes and with which context is plan.py's (from the layout of its file once it is downloaded; from the numbers here before:
layers, KV heads, head size, the layers with a KV cache, the share of the file in MoE experts). Measured on 2026-12-02 on an RTX 5070 Ti
(16 GB), llama-server 1.1.0 with -fa on and an f16 KV cache: qwen3-8b at 32768 tokens took 9451 MB, 136 tokens per second, and made
OpenCode-style tool calls (--jinja). qwen3.6-35b-a3b (MoE, 3B active, a hybrid with a KV cache in 1 layer of 4) was measured by its author
with llama.cpp on the same card, IQ3_XXS fully on the GPU: ~149 tokens/s at 140k of context with ~1.1 GB free, 13/16 on a coding test (the
same as IQ4_XS with MTP); its tool calls beyond a simple one were not evaluated, so `auto` does not choose it.

`auto` (models.model) is the largest model of AUTO_ORDER whose need at its context, plus the default headroom, fits the TOTAL memory of the
GPU; without a GPU it is CPU_MODEL. RESERVE_MB is what a load leaves free at least (the voice addon's GPU whisper). Test-only variable: SWARMBOX_TEST_HF_URL (the base URL instead of https://huggingface.co).

The user's models (swarmbox-models add, hf.py) are entries of the same shape with "custom": true and the address they came from, kept in
USER_FILE next to the downloads and joined to MODELS by load_custom at every start of the program. They are pinned the same way (the
commit, the size and the SHA-256 the Hub gave when they were added), their file is user-NAME.gguf, and `auto` never chooses one.
"""
import hashlib
import json
import os
import re
import urllib.parse
import urllib.request

from . import plan

HF_URL = "https://huggingface.co"
RESERVE_MB = 1500
CPU_MODEL = "qwen3-4b"
AUTO_ORDER = ("qwen3-8b", "qwen3-4b")   # the models `auto` may choose on the GPU, largest first

MODELS = {
    "qwen3-4b": {"repo": "Qwen/Qwen3-4B-GGUF", "revision": "bc640142c66e1fdd12af0bd68f40445458f3869b", "file": "Qwen3-4B-Q4_K_M.gguf",
                 "size": 2497280256, "sha256": "7485fe6f11af29433bc51cab58009521f205840f5b4ae3a32fa7f92e8534fdf5",
                 "layers": 36, "kv_heads": 8, "head_dim": 128, "context": 32768, "trained_context": 40960},
    "qwen3-8b": {"repo": "Qwen/Qwen3-8B-GGUF", "revision": "7c41481f57cb95916b40956ab2f0b139b296d974", "file": "Qwen3-8B-Q4_K_M.gguf",
                 "size": 5027783488, "sha256": "d98cdcbd03e17ce47681435b5150e34c1417f50b5c0019dd560e4882c5745785",
                 "layers": 36, "kv_heads": 8, "head_dim": 128, "context": 32768, "trained_context": 40960},
    "qwen3.6-35b-a3b": {"repo": "unsloth/Qwen3.6-35B-A3B-GGUF", "revision": "a483e9e6cbd595906af30beda3187c2663a1118c",
                        "file": "Qwen3.6-35B-A3B-UD-IQ3_XXS.gguf", "size": 13211155424,
                        "sha256": "9c964e657212fea1f24905dd7b0a89b82fd807d19fab0b41da14251b07b88fbe",
                        "layers": 40, "kv_heads": 2, "head_dim": 256, "context": 65536, "trained_context": 262144,
                        "kv_layers": list(range(3, 40, 4)), "expert_share": 0.841, "state_mb": 61},
}
BUILTIN = frozenset(MODELS)   # the names of the catalogue: a user's model never takes one
OUTPUT = 8192   # the output limit OpenCode is told (tokens)
USER_FILE = "user-models.json"
NAME_RE = re.compile(r"^[a-z0-9][a-z0-9._-]{0,40}$")


class ModelError(RuntimeError):
    pass


def need_mb(name, context=None):
    """MB of GPU memory `name` takes fully on the GPU with `context` tokens (its default when None), a q8_0 KV cache and -ub 2048,
    from the catalogue's numbers (plan.py places a downloaded model from its file)."""
    m = MODELS[name]
    return round(plan.gpu_mb(plan.simple_layout(m), context or m["context"], "q8_0", 2048, 0, None, False))


def auto(total_mb):
    """The model `auto` means with a GPU of `total_mb` (None: no GPU)."""
    if total_mb is not None:
        for name in AUTO_ORDER:
            if need_mb(name) + plan.DEFAULT_HEADROOM_MB <= total_mb:
                return name
    return CPU_MODEL


def path(name, folder):
    m = MODELS[name]
    return os.path.join(folder, "user-%s.gguf" % name if m.get("custom") else m["file"])


def installed(folder):
    return sorted(n for n in MODELS if os.path.isfile(path(n, folder)))


def hf_url():
    return os.environ.get("SWARMBOX_TEST_HF_URL") or HF_URL


def url(name):
    m = MODELS[name]
    return "%s/%s/resolve/%s/%s" % (hf_url(), m["repo"], m["revision"], urllib.parse.quote(m["file"]))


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
                step = got * 20 // m["size"]   # a line every 5 % (Settings > Models shows the last one while it installs)
                if step != shown and step < 20:
                    shown = step
                    log("%s: %d%% of %.1f GB" % (name, step * 5, m["size"] / 1e9))
        if got != m["size"] or digest.hexdigest() != m["sha256"]:
            raise ModelError("the download of %s is not the pinned file (size %d, want %d; or the checksum differs)" % (name, got, m["size"]))
        os.replace(part, path(name, folder))
    except (OSError, ValueError) as e:
        raise ModelError("the download of %s failed: %s" % (name, e)) from None
    finally:
        if os.path.exists(part):
            os.unlink(part)


def remove(name, folder):
    """Delete the file of `name`; a user's model leaves the list too. True when there was something to delete."""
    custom = MODELS.get(name, {}).get("custom")
    try:
        os.unlink(path(name, folder))
        gone = True
    except FileNotFoundError:
        gone = False
    if custom:
        users = _read_user(folder)
        if users.pop(name, None) is not None:
            _write_user(folder, users)
            gone = True
        MODELS.pop(name, None)
    return gone


USER_KEYS = {"repo": str, "revision": str, "file": str, "size": int, "sha256": str, "layers": int, "kv_heads": int, "head_dim": int,
             "context": int, "source": str}
USER_OPTIONAL = {"trained_context": int}


def _valid_user(name, m):
    if not (isinstance(name, str) and NAME_RE.match(name) and name not in BUILTIN and isinstance(m, dict)):
        return False
    if any(not isinstance(m.get(k), t) or isinstance(m.get(k), bool) for k, t in USER_KEYS.items()):
        return False
    return (re.match(r"^[0-9a-f]{40}$", m["revision"]) and re.match(r"^[0-9a-f]{64}$", m["sha256"]) and m["size"] > 0
            and m["source"].startswith("https://huggingface.co/") and ".." not in m["file"].split("/")
            and all(m[k] > 0 for k in ("layers", "kv_heads", "head_dim", "context")))


def _read_user(folder):
    try:
        with open(os.path.join(folder, USER_FILE)) as f:
            data = json.load(f)
    except (OSError, ValueError):
        return {}
    return {n: m for n, m in data.items() if _valid_user(n, m)} if isinstance(data, dict) else {}


def _write_user(folder, users):
    os.makedirs(folder, exist_ok=True)
    tmp = os.path.join(folder, ".%s.%d" % (USER_FILE, os.getpid()))
    with open(tmp, "w") as f:
        json.dump(users, f, indent=1, sort_keys=True)
    os.replace(tmp, os.path.join(folder, USER_FILE))


def load_custom(folder):
    """Join the user's models of `folder` to MODELS (an entry that is not valid is left out; a name of the catalogue is never replaced)."""
    for name, m in _read_user(folder).items():
        MODELS[name] = dict(m, custom=True)


def add_custom(folder, name, entry):
    """Record the user's model `name` (after its download) and join it to MODELS."""
    users = _read_user(folder)
    users[name] = {k: entry[k] for k in USER_KEYS}
    users[name].update({k: entry[k] for k, t in USER_OPTIONAL.items() if isinstance(entry.get(k), t)})
    _write_user(folder, users)
    MODELS[name] = dict(users[name], custom=True)
