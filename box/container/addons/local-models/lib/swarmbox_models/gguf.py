"""The header of a GGUF file: what a model added from Hugging Face needs to be placed (its GPU memory, catalogue.need_mb), read without
loading it. A GGUF starts with b"GGUF", a version (2 or 3), the tensor count, the key/value count and the key/values; the keys used here
are general.architecture and, under that name, block_count, attention.head_count(_kv), attention.key_length, embedding_length and
context_length.

The bytes come from the internet: every length is bounded, an array is skipped (only a short array of numbers or booleans is kept:
some architectures give head_count_kv per layer, or which layers have a sliding window), and a header that ends early (the first
megabytes of a download) gives what was read.

read_layout also reads the tensor table that follows the key/values (name, shape, type, offset of each weight) and gives what a
placement needs (plan.py): the bytes of each layer apart from its MoE experts, the bytes of its experts, the layers that hold a KV cache
(a recurrent layer of a hybrid such as Qwen3.5/3.6 has none: it has ssm_* tensors), the sliding-window layers (the file's
attention.sliding_window_pattern, else SWA_PATTERN), the MTP layers (nextn_predict_layers, the last blocks), the token embedding (it
stays in RAM), the per-layer token embedding table (per_layer_token_embd: Gemma 3n's, Qwen4's n-gram "engram" table of some 11 GB;
the plan keeps it in RAM too, with -ot) and the rest (output). A tensor's size is the distance to the next offset, so a type this file
does not know costs nothing. A model split in parts (gguf-split) has the key/values in its first part and a tensor table in each:
read_layout is given the other parts too, and their tensors count where their names put them.
"""
import struct

MAX_KEYS = 100000
MAX_STRING = 1 << 20          # a key or a string value
MAX_ARRAY = 1 << 24           # the elements of one array (a tokenizer has some 150000)
SCALARS = {0: "<B", 1: "<b", 2: "<H", 3: "<h", 4: "<I", 5: "<i", 6: "<f", 7: "<?", 10: "<Q", 11: "<q", 12: "<d"}
STRING, ARRAY = 8, 9


class GgufError(ValueError):
    pass


class _Truncated(Exception):
    pass


class _Reader:
    def __init__(self, f):
        self.f = f

    def take(self, n):
        b = self.f.read(n)
        if len(b) != n:
            raise _Truncated()
        return b

    def num(self, fmt):
        return struct.unpack(fmt, self.take(struct.calcsize(fmt)))[0]

    def string(self):
        n = self.num("<Q")
        if n > MAX_STRING:
            raise GgufError("a string of %d bytes in the header" % n)
        return self.take(n).decode("utf-8", "replace")

    def value(self, kind, keep):
        if kind in SCALARS:
            return self.num(SCALARS[kind])
        if kind == STRING:
            return self.string()
        if kind == ARRAY:
            sub, n = self.num("<I"), self.num("<Q")
            if n > MAX_ARRAY:
                raise GgufError("an array of %d elements in the header" % n)
            if sub in SCALARS:
                size = struct.calcsize(SCALARS[sub])
                if keep and n <= 4096:
                    return list(struct.unpack("<%d%s" % (n, SCALARS[sub][1]), self.take(size * n)))
                self.skip(size * n)
                return None
            if sub == STRING:
                for _ in range(n):
                    m = self.num("<Q")
                    if m > MAX_STRING:
                        raise GgufError("a string of %d bytes in the header" % m)
                    self.skip(m)
                return None
            raise GgufError("an array of type %d in the header" % sub)
        raise GgufError("a value of type %d in the header" % kind)

    def skip(self, n):
        while n > 0:
            got = len(self.f.read(min(n, 1 << 20)))
            if not got:
                raise _Truncated()
            n -= got


def read_meta(f, _tensors=None):
    """The key/values of the header of the open binary file `f` that a placement may need (numbers and short strings; the arrays of
    numbers when short). Raises GgufError when `f` is not a GGUF. A header cut short gives what came before the cut."""
    r = _Reader(f)
    meta = {}
    try:
        if r.take(4) != b"GGUF":
            raise GgufError("not a GGUF file")
        version = r.num("<I")
        if version not in (2, 3):
            raise GgufError("GGUF version %d (the engine reads 2 and 3)" % version)
        tensor_count = r.num("<Q")
        if tensor_count > 1 << 20:
            raise GgufError("%d tensors in the header" % tensor_count)
        count = r.num("<Q")
        if count > MAX_KEYS:
            raise GgufError("%d keys in the header" % count)
        for _ in range(count):
            key = r.string()
            kind = r.num("<I")
            keep = key == "general.architecture" or key.split(".", 1)[-1] in WANTED or key in EXTRA
            val = r.value(kind, keep)
            if keep and val is not None:
                meta[key] = val
        if _tensors is not None:
            for _ in range(tensor_count):
                name = r.string()
                dims = r.num("<I")
                if dims > 8:
                    raise GgufError("a tensor of %d dimensions" % dims)
                dimsv = [r.num("<Q") for _ in range(dims)]
                r.num("<I")
                _tensors.append((name, dimsv, r.num("<Q")))
            _tensors.append(("", None, f.tell()))   # where the table ends
    except _Truncated:
        pass
    except struct.error as e:
        raise GgufError("a broken header: %s" % e) from None
    return meta


EXTRA = {"general.alignment"}
WANTED = {"block_count", "nextn_predict_layers", "attention.value_length", "attention.sliding_window", "attention.sliding_window_pattern",
          "attention.kv_lora_rank",
          "expert_count", "ssm.state_size", "ssm.inner_size", "ssm.conv_kernel", "attention.head_count", "attention.head_count_kv", "attention.key_length", "embedding_length", "context_length"}


def shape(meta):
    """{layers, kv_heads, head_dim, context (its trained context)} from read_meta, or None when a number is missing."""
    arch = meta.get("general.architecture")
    if not isinstance(arch, str) or not arch:
        return None

    def num(key):
        v = meta.get("%s.%s" % (arch, key))
        if isinstance(v, list):
            v = max(v) if v else None
        return v if isinstance(v, int) and not isinstance(v, bool) and v > 0 else None

    layers, heads, ctx = num("block_count"), num("attention.head_count"), num("context_length")
    kv = num("attention.head_count_kv") or heads
    head_dim = num("attention.key_length") or (num("embedding_length") // heads if heads and num("embedding_length") else None)
    if not (layers and kv and head_dim and ctx):
        return None
    return {"arch": arch, "layers": layers, "kv_heads": kv, "head_dim": head_dim, "trained_context": ctx}


PLE_TENSOR = "per_layer_token_embd"
SWA_PATTERN = {"gemma2": 2, "gemma3": 6, "cohere2": 4, "gpt-oss": 2}   # 1 layer in N is global, the others a sliding window
MB = 1 << 20


def _sizes(meta, tensors, file_size, size):
    """Add the bytes of each tensor of one file (read_meta's table, its end last) to `size`; False when the table does not hold."""
    if not tensors or tensors[-1][0] != "":
        return False
    table_end = tensors.pop()[2]
    align = meta.get("general.alignment") if isinstance(meta.get("general.alignment"), int) and meta.get("general.alignment") > 0 else 32
    data_start = (table_end + align - 1) // align * align
    order = sorted(tensors, key=lambda t: t[2])
    for i, (name, _, off) in enumerate(order):
        end = order[i + 1][2] if i + 1 < len(order) else file_size - data_start
        if end < off:
            return False
        size[name] = size.get(name, 0) + end - off
    return True


def read_layout(f, file_size, others=()):
    """The layout of a GGUF (see the module's docstring), or None when its header does not say enough. `f` is an open binary file or
    the first bytes of one, `file_size` the size of the whole file; `others` the other parts of a split model, [(open file, size)]."""
    tensors = []
    meta = read_meta(f, tensors)
    base = shape(meta)
    size = {}
    if not base or not _sizes(meta, tensors, file_size, size):
        return None
    for g, g_size in others:
        more = []
        if not _sizes(read_meta(g, more), more, g_size, size):
            return None
        file_size += g_size
    arch = base["arch"]
    n = base["layers"]
    layer_mb, expert_mb = [0.0] * n, [0.0] * n
    kv, ssm, embd_mb, ple_mb, rest_mb = set(), set(), 0.0, 0.0, 0.0
    names_by_layer = [set() for _ in range(n)]
    for name, b in size.items():
        if name.startswith("blk."):
            idx, _, sub = name[4:].partition(".")
            if not idx.isdigit() or int(idx) >= n:
                rest_mb += b / MB
                continue
            i = int(idx)
            names_by_layer[i].add(sub)
            if "_exps" in sub:
                expert_mb[i] += b / MB
            else:
                layer_mb[i] += b / MB
        elif name.startswith("token_embd"):
            embd_mb += b / MB
        elif name.startswith(PLE_TENSOR):
            ple_mb += b / MB
        else:
            rest_mb += b / MB
    for i, subs in enumerate(names_by_layer):
        has_ssm = any(x.startswith("ssm_") for x in subs)
        if has_ssm:
            ssm.add(i)
        if any(x.startswith(("attn_k.", "attn_k_b.", "attn_kv_a_mqa.")) for x in subs) or ("attn_qkv.weight" in subs and not has_ssm):
            kv.add(i)
    if not kv:
        return None
    def num(key, default=0):
        v = meta.get("%s.%s" % (arch, key))
        return v if isinstance(v, int) and not isinstance(v, bool) and v >= 0 else default
    nextn = min(num("nextn_predict_layers"), n - 1)
    window = num("attention.sliding_window")
    swa = []
    pattern = meta.get("%s.attention.sliding_window_pattern" % arch)
    if window and isinstance(pattern, list) and len(pattern) == n and all(isinstance(x, bool) for x in pattern):
        swa = [i for i in sorted(kv) if pattern[i]]   # the file says which layers have a window (inkling2_loop: 5 in 6)
    elif window and arch in SWA_PATTERN:
        swa = [i for i in sorted(kv) if (i + 1) % SWA_PATTERN[arch]]
    lora = num("attention.kv_lora_rank")
    head_k = base["head_dim"]
    head_v = num("attention.value_length", head_k)
    if lora and any("attn_kv_a_mqa." in x or "attn_k_b." in x for x in set().union(*names_by_layer)):
        head_k, head_v, kv_heads = lora + num("rope.dimension_count", 64), 0, 1   # MLA: one compressed latent per token
    else:
        kv_heads = base["kv_heads"]
    state_mb = 0.0
    if ssm:   # the recurrent state of one sequence: conv state and the state matrix of each recurrent layer, in f32
        inner, state, conv = num("ssm.inner_size"), num("ssm.state_size"), num("ssm.conv_kernel", 4)
        state_mb = len(ssm) * (inner * max(conv - 1, 1) + inner * state) * 4 / MB
    return {"source": "gguf", "arch": arch, "layers": n, "trained_context": base["trained_context"],
            "n_embd": meta.get("%s.embedding_length" % arch) or 0, "kv_heads": kv_heads, "head_k": head_k, "head_v": head_v,
            "kv_layers": sorted(kv), "swa_layers": swa, "swa_window": window if swa else 0,
            "mtp_layers": list(range(n - nextn, n)) if nextn else [],
            "layer_mb": [round(x, 2) for x in layer_mb], "expert_mb": [round(x, 2) for x in expert_mb],
            "embd_mb": round(embd_mb, 2), "ple_mb": round(ple_mb, 2), "rest_mb": round(rest_mb, 2), "state_mb": round(state_mb, 2), "size": file_size}
