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

A model split in parts (NAME-00001-of-00003.gguf on the Hub, as llama.cpp's gguf-split writes them) has "parts": [{file, size,
sha256}, ...] in its entry, in order; its "file" and "sha256" are those of the first part and its "size" the sum. Each part is kept
as user-NAME-0000i-of-0000N.gguf, the names llama.cpp looks for beside the first one it is given (-m), and is checked on its own.
A part already in place was checked when it was moved there, so a download that stopped resumes at the next part. A file cut short
(a lost connection, SIGTERM) stays as DEST.part and the next download asks for the rest with a Range request; its SHA-256 is still
checked over the whole file. The free space of the folder is checked before the first byte.
"""
import errno
import hashlib
import http.client
import json
import os
import re
import shutil
import socket
import ssl
import urllib.error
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
TIMEOUT = 60   # seconds a request of a download may wait for the Hub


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


def _parts(m):
    """[(file on the Hub, size, sha256)] of an entry: one for a model in one file."""
    return [(p["file"], p["size"], p["sha256"]) for p in m["parts"]] if m.get("parts") else [(m["file"], m["size"], m["sha256"])]


def paths(name, folder):
    """The files of `name` in `folder`, in order: the first is the one llama.cpp is given."""
    m = MODELS[name]
    if not m.get("custom"):
        return [os.path.join(folder, m["file"])]
    n = len(_parts(m))
    ext = ".basalt" if (m.get("file", "").lower().endswith(".basalt") or m.get("backend") == "basalt") else ".gguf"
    if n == 1:
        return [os.path.join(folder, "user-%s%s" % (name, ext))]
    return [os.path.join(folder, "user-%s-%05d-of-%05d%s" % (name, i, n, ext)) for i in range(1, n + 1)]


def path(name, folder):
    return paths(name, folder)[0]


def downloaded(name, folder):
    return name in MODELS and all(os.path.isfile(p) for p in paths(name, folder))


def file_key(name, folder):
    """[total size, newest mtime] of the files of `name`, or None when one is missing (what a cache of its layout depends on)."""
    try:
        st = [os.stat(p) for p in paths(name, folder)]
    except OSError:
        return None
    return [sum(x.st_size for x in st), max(int(x.st_mtime) for x in st)]


def installed(folder):
    return sorted(n for n in MODELS if downloaded(n, folder))


def hf_url():
    return os.environ.get("SWARMBOX_TEST_HF_URL") or HF_URL


def url(name, file=None):
    m = MODELS[name]
    return "%s/%s/resolve/%s/%s" % (hf_url(), m["repo"], m["revision"], urllib.parse.quote(file or m["file"]))


def net_error(e):
    """One plain sentence for a failed request to Hugging Face (an HTTP status, refused, no DNS, a timeout, a lost connection), never
    urllib's own text."""
    if isinstance(e, urllib.error.HTTPError):
        e.close()
        if e.code in (401, 403):
            return "this model needs a Hugging Face login (or it does not exist): the box keeps no token"
        if e.code == 404:
            return "not found on Hugging Face"
        if e.code == 429:
            return "Hugging Face is rate-limiting: try again in a minute"
        if e.code >= 500:
            return "Hugging Face has a problem (it answered %d): try again later" % e.code
        return "Hugging Face answered %d" % e.code
    reason = e.reason if isinstance(e, urllib.error.URLError) and not isinstance(e.reason, str) else e
    if isinstance(reason, (socket.timeout, TimeoutError)):
        return "Hugging Face did not answer in time (timeout): try again later"
    if isinstance(reason, ConnectionRefusedError):
        return "Hugging Face is not reachable (connection refused)"
    if isinstance(reason, socket.gaierror):
        return "Hugging Face is not reachable (its name does not resolve: no network, or no DNS)"
    if isinstance(reason, ssl.SSLError):
        return "the secure connection to Hugging Face failed (%s)" % (getattr(reason, "reason", None) or "TLS")
    if isinstance(reason, (ConnectionError, http.client.HTTPException)):
        return "the connection to Hugging Face was lost: try again"
    detail = getattr(reason, "strerror", None) or (reason if isinstance(reason, str) else None)
    return "Hugging Face is not reachable (%s)" % detail if detail else "Hugging Face is not reachable"


def _gb(n):
    return "%.1f GB" % (n / 1e9) if n >= 1e8 else "%.1f MB" % (n / 1e6)


def _space_error(need, folder):
    try:
        free = shutil.disk_usage(folder).free
    except OSError:
        free = 0
    return ModelError("the download needs %s, %s free in %s" % (_gb(need), _gb(free), folder))


def _partial(tmp, size):
    """The bytes of an interrupted download kept in `tmp`: 0 when there is none, or when it is longer than the file (then deleted)."""
    try:
        have = os.path.getsize(tmp)
    except OSError:
        return 0
    if have > size:
        os.unlink(tmp)
        return 0
    return have


def _open(u, have):
    """The response for the file from byte `have` on (a Range request), and whether it resumes (206); a server that ignores the range
    (200) gives the whole file, and a range it refuses (416) is asked again whole."""
    if have:
        try:
            r = urllib.request.urlopen(urllib.request.Request(u, headers={"Range": "bytes=%d-" % have}), timeout=TIMEOUT)
        except urllib.error.HTTPError as e:
            e.close()   # its connection
            if e.code != 416:
                raise
        else:
            return r, r.status == 206
    return urllib.request.urlopen(u, timeout=TIMEOUT), False


def fetch(name, folder, log=lambda m: None):
    """Download `name` into `folder`: each file (each part of a split model) checked by its size and SHA-256, then moved in place; a
    part already in place is kept. An interrupted download stays in DEST.part and the next one resumes it with a Range request; the
    SHA-256 is still of the whole file. The space left is checked before the first byte. Raises ModelError."""
    if name not in MODELS:
        raise ModelError("unknown model '%s'; known: %s" % (name, ", ".join(sorted(MODELS))))
    m = MODELS[name]
    os.makedirs(folder, exist_ok=True)
    parts = _parts(m)
    dests = paths(name, folder)
    total = sum(p[1] for p in parts) or 1
    todo = [(i, p, d) for i, (p, d) in enumerate(zip(parts, dests), 1) if not (os.path.isfile(d) and os.path.getsize(d) == p[1])]
    need = sum(size - _partial(dest + ".part", size) for _, (_, size, _), dest in todo)
    if need > shutil.disk_usage(folder).free:
        raise _space_error(need, folder)
    done = total - sum(p[1] for _, p, _ in todo)
    shown = -1
    for n, (i, (file, size, sha), dest) in enumerate(todo):
        label = name if len(parts) == 1 else "%s (part %d of %d)" % (name, i, len(parts))
        later = sum(p[1] for _, p, _ in todo[n + 1:])
        tmp = dest + ".part"
        digest, got = hashlib.sha256(), _partial(tmp, size)
        if got:
            with open(tmp, "rb") as f:   # the bytes kept count in the checksum: it is of the whole file
                for chunk in iter(lambda: f.read(1 << 20), b""):
                    digest.update(chunk)
        try:
            if got < size:
                r, resumed = _open(url(name, file), got)
                if got and not resumed:
                    digest, got = hashlib.sha256(), 0
                if got:
                    log("%s: resuming at %s of %s" % (label, _gb(got), _gb(size)))
                with r, open(tmp, "ab" if got else "wb") as f:
                    while True:
                        try:
                            chunk = r.read1(1 << 20)   # what has come: a stalled connection still leaves its bytes in .part
                        except (OSError, http.client.HTTPException):
                            break   # the connection ended early: told below, the bytes kept for the next run
                        if not chunk:
                            break
                        try:
                            f.write(chunk)
                        except OSError as e:
                            if e.errno == errno.ENOSPC:
                                raise _space_error(size - got + later, folder) from None
                            raise
                        digest.update(chunk)
                        got += len(chunk)
                        step = (done + got) * 20 // total   # a line every 5 % (Settings > Models shows the last one while it installs)
                        if step != shown and step < 20:
                            shown = step
                            log("%s: %d%% of %.1f GB" % (label, step * 5, total / 1e9))
        except (urllib.error.URLError, http.client.HTTPException, socket.timeout, ConnectionError) as e:
            raise ModelError("cannot download %s: %s" % (label, net_error(e))) from None
        except OSError as e:
            if e.errno == errno.ENOSPC:
                raise _space_error(size - got + later, folder) from None
            raise ModelError("the download of %s failed: %s" % (label, e.strerror or e)) from None
        if got < size:
            raise ModelError("%s: the connection to Hugging Face was lost at %s of %s; run it again to resume"
                             % (label, _gb(got), _gb(size)))
        if got != size or digest.hexdigest() != sha:
            os.unlink(tmp)
            raise ModelError("the download of %s is not the pinned file (size %d, want %d; or the checksum differs)" % (label, got, size))
        os.replace(tmp, dest)
        done += size


def remove(name, folder):
    """Delete the file of `name`; a user's model leaves the list too. True when there was something to delete."""
    custom = MODELS.get(name, {}).get("custom")
    gone = False
    for p in paths(name, folder) if name in MODELS else []:
        try:
            os.unlink(p)
            gone = True
        except FileNotFoundError:
            pass
    if custom:
        users = _read_user(folder)
        if users.pop(name, None) is not None:
            _write_user(folder, users)
            gone = True
        MODELS.pop(name, None)
    return gone


USER_KEYS = {"repo": str, "revision": str, "file": str, "size": int, "sha256": str, "layers": int, "kv_heads": int, "head_dim": int,
             "context": int, "source": str}
USER_OPTIONAL = {"trained_context": int, "parts": list, "backend": str}
MAX_PARTS = 64


def _valid_parts(m):
    """The parts of an entry, when it has them: 2 to MAX_PARTS files of the Hub, each pinned, the first the entry's file, sizes adding up."""
    parts = m.get("parts")
    if parts is None:
        return True
    if not (isinstance(parts, list) and 2 <= len(parts) <= MAX_PARTS):
        return False
    for p in parts:
        if not (isinstance(p, dict) and isinstance(p.get("file"), str) and ".." not in p["file"].split("/")
                and isinstance(p.get("size"), int) and not isinstance(p["size"], bool) and p["size"] > 0
                and isinstance(p.get("sha256"), str) and re.match(r"^[0-9a-f]{64}$", p["sha256"])):
            return False
    return parts[0]["file"] == m["file"] and parts[0]["sha256"] == m["sha256"] and sum(p["size"] for p in parts) == m["size"]


def _valid_user(name, m):
    if not (isinstance(name, str) and NAME_RE.match(name) and name not in BUILTIN and isinstance(m, dict)):
        return False
    if any(not isinstance(m.get(k), t) or isinstance(m.get(k), bool) for k, t in USER_KEYS.items()):
        return False
    return (re.match(r"^[0-9a-f]{40}$", m["revision"]) and re.match(r"^[0-9a-f]{64}$", m["sha256"]) and m["size"] > 0
            and m["source"].startswith("https://huggingface.co/") and ".." not in m["file"].split("/")
            and all(m[k] > 0 for k in ("layers", "kv_heads", "head_dim", "context")) and _valid_parts(m))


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
