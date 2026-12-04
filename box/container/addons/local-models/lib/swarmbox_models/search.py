"""Finding a GGUF on Hugging Face (swarmbox-models search, files): repositories ranked by a score, then the models of one repository with
the address `swarmbox-models add` takes and how each would sit on this box.

search: GET /api/models?search=QUERY&filter=gguf (the Hub's own match, the most downloaded first, CANDIDATES of them), then each is
scored here from 0 to 100 as SCORE_WEIGHTS of three parts, each from 0 to 1, shown beside the total so the ranking can be judged:

- relevance: the words of the query found in the repository's name (a word that is the model's name without -GGUF counts in full);
- popularity: downloads of the last month (log scale, 1 at a million), likes (1 at 3000) and the Hub's trending score (1 at 50), the best
  of them weighed most: a model out today has no downloads counted yet, but it has likes and is trending;
- trust: who published it. A publisher of KNOWN (the labs that publish their own GGUFs, and the quantizers who publish them for
  llama.cpp at scale) is 1; the publisher of the base model it names (anyone's own fine-tune) 0.7; a repository that names its base
  model 0.5; one that does not, 0.2. It says who, not that a file is good: a file is checked by its SHA-256 against what the Hub says,
  whoever made it.

A gated or private repository cannot be added (the box keeps no token): it is listed with gated set and scored 0.

files: the tree of one repository (GET /api/models/REPO/tree/main?recursive=true), its .gguf files with the parts of a split model
(gguf-split's -00001-of-0000N) as one model, without the files that are not a model (mmproj, imatrix, an MTP head alone). Each has its
quantization (from its name), its size, and `fit`: gpu when the file and FIT_EXTRA_MB fit the GPU's memory less the headroom, offload
when what is over that fits in the RAM available (a MoE keeps experts in RAM; a dense model loses layers, slower), else too_big. That
is a guess from the size: the plan of a downloaded model comes from its tensors. `recommended` is the largest file that fits the GPU,
else the largest whose overflow takes at most half the RAM available (the rest stays for the box), else none.
"""
import http.client
import json
import math
import re
import urllib.error
import urllib.parse
import urllib.request

from . import catalogue, hf

CANDIDATES = 50
TIMEOUT = 30
SCORE_WEIGHTS = {"relevance": 0.40, "popularity": 0.35, "trust": 0.25}
KNOWN = frozenset({"ggml-org", "unsloth", "bartowski", "lmstudio-community", "mradermacher",   # quantizers
                   "qwen", "google", "meta-llama", "mistralai", "microsoft", "deepseek-ai", "ibm-granite", "nvidia", "openai",
                   "huggingfacetb", "allenai", "liquidai", "tiiuae"})   # labs, lower case
FIT_EXTRA_MB = 1500   # the compute buffers and a short context's KV cache, over the weights
NOT_MODELS = re.compile(r"(^|[/_.-])(mmproj|imatrix)|^(.*/)?mtp-", re.I)
PART = re.compile(r"-(\d{5})-of-(\d{5})\.gguf$", re.I)
QUANT = re.compile(r"(?:^|[-_.])((?:UD-)?(?:I?Q\d(?:_[A-Z0-9]+)*|BF16|F16|F32|MXFP4(?:_MOE)?|TQ\d_\d))(?=[-_.]|$)", re.I)
REPO = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,95}/[A-Za-z0-9][A-Za-z0-9._-]{0,95}$")


class SearchError(RuntimeError):
    pass


def _get(path):
    url = catalogue.hf_url() + path
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers={"Accept": "application/json"}), timeout=TIMEOUT) as r:
            return json.loads(r.read(16 << 20))
    except urllib.error.HTTPError as e:
        e.close()   # its connection
        if e.code == 404:
            raise SearchError("not on Hugging Face (look at the name)") from None
        if e.code in (401, 403):
            raise SearchError("this needs a Hugging Face login (private or gated), or it does not exist: the box keeps no token") from None
        raise SearchError(catalogue.net_error(e)) from None
    except ValueError:
        raise SearchError("Hugging Face gave an answer that is not JSON: try again later") from None
    except (OSError, http.client.HTTPException) as e:
        raise SearchError(catalogue.net_error(e)) from None


def words(text):
    return [w for w in re.split(r"[^a-z0-9.]+", (text or "").lower()) if w]


def relevance(query, repo):
    """The share of the query's words in the repository's name; the name being the query (less -GGUF) is 1."""
    q = words(query)
    if not q:
        return 0.0
    name = repo.split("/", 1)[-1].lower()
    bare = re.sub(r"[-_.]?gguf$", "", name)
    if bare.replace("_", "-") == "-".join(q) or bare == "".join(q):
        return 1.0
    hay = repo.lower()
    found = sum(1 for w in q if w in hay)
    return round(0.9 * found / len(q), 3)


def popularity(downloads, likes, trending):
    parts = sorted([min(1.0, math.log10(max(downloads or 0, 0) + 1) / 6), min(1.0, math.log10(max(likes or 0, 0) + 1) / math.log10(3001)),
                    min(1.0, max(trending or 0, 0) / 50)], reverse=True)
    return round(0.6 * parts[0] + 0.25 * parts[1] + 0.15 * parts[2], 3)


def base_models(m):
    """The base models a repository names (its card's base_model, or its base_model: tags)."""
    card = (m.get("cardData") or {}).get("base_model")
    out = [card] if isinstance(card, str) else [x for x in card if isinstance(x, str)] if isinstance(card, list) else []
    for tag in m.get("tags") or []:
        if isinstance(tag, str) and tag.startswith("base_model:"):
            out.append(tag.rsplit(":", 1)[-1])
    return sorted(set(x for x in out if "/" in x))


def trust(m):
    """(score, why): a known publisher, the base model's own publisher, a repository that names its base model, or none of them."""
    author = (m.get("author") or m["id"].split("/", 1)[0]).lower()
    bases = base_models(m)
    if author in KNOWN:
        return 1.0, "known"
    if any(b.split("/", 1)[0].lower() == author for b in bases):
        return 0.7, "own_base"
    if bases:
        return 0.5, "named_base"
    return 0.2, "unknown"


def score(query, m):
    """The row of one repository of the Hub's search."""
    rel = relevance(query, m["id"])
    pop = popularity(m.get("downloads"), m.get("likes"), m.get("trendingScore"))
    tr, why = trust(m)
    gated = bool(m.get("gated")) or bool(m.get("private"))
    total = 0 if gated else round(100 * (SCORE_WEIGHTS["relevance"] * rel + SCORE_WEIGHTS["popularity"] * pop + SCORE_WEIGHTS["trust"] * tr))
    return {"repo": m["id"], "score": total, "relevance": rel, "popularity": pop, "trust": tr, "trust_why": why,
            "downloads": m.get("downloads") or 0, "likes": m.get("likes") or 0, "trending": m.get("trendingScore") or 0,
            "updated": m.get("lastModified") or "", "base_models": base_models(m), "gated": gated,
            "url": "https://huggingface.co/%s" % m["id"]}


def search(query, limit=15):
    """The GGUF repositories of the Hub for `query`, best score first (at most `limit`). Raises SearchError."""
    query = (query or "").strip()
    if not query or len(query) > 100:
        raise SearchError("give what to search for (a model's name, such as qwen3 8b)")
    fields = ("downloads", "likes", "trendingScore", "lastModified", "gated", "private", "tags", "author", "cardData")
    qs = urllib.parse.urlencode([("search", query), ("filter", "gguf"), ("sort", "downloads"), ("direction", "-1"),
                                 ("limit", str(CANDIDATES))] + [("expand[]", f) for f in fields])
    found = _get("/api/models?" + qs)
    if not isinstance(found, list):
        raise SearchError("Hugging Face gave no list of models")
    rows = [score(query, m) for m in found if isinstance(m, dict) and isinstance(m.get("id"), str) and REPO.match(m["id"])]
    rows.sort(key=lambda r: (-r["score"], -r["downloads"], r["repo"]))
    return rows[:max(1, limit)]


def quant(file):
    m = QUANT.search(PART.sub(".gguf", file.rsplit("/", 1)[-1])[:-len(".gguf")])
    return m.group(1).upper() if m else ""


def fit(size, gpu_total_mb, headroom_mb, ram_mb):
    """gpu, offload or too_big (see the module's docstring); None when nothing is known of the box."""
    need = size / (1 << 20) + FIT_EXTRA_MB
    budget = (gpu_total_mb or 0) - headroom_mb if gpu_total_mb else 0
    if budget > 0 and need <= budget:
        return "gpu"
    if ram_mb is None:
        return None
    return "offload" if need - max(budget, 0) + 2048 <= ram_mb else "too_big"


def files(repo, gpu_total_mb=None, headroom_mb=2048, ram_mb=None):
    """{repo, models: [{file, ref, name, quant, size, parts, fit}], recommended: ref or None} of one repository. Raises SearchError."""
    if not REPO.match(repo or ""):
        raise SearchError("give a repository of Hugging Face as OWNER/NAME")
    tree = _get("/api/models/%s/tree/main?recursive=true" % repo)
    if not isinstance(tree, list):
        raise SearchError("Hugging Face gave no files for %s" % repo)
    sizes = {e["path"]: e.get("size") or 0 for e in tree if isinstance(e, dict) and isinstance(e.get("path"), str)
             and e.get("type", "file") == "file" and e["path"].lower().endswith(".gguf")}
    models = []
    for path, size in sorted(sizes.items()):
        if NOT_MODELS.search(path):
            continue
        split = PART.search(path)
        parts = 1
        if split:
            if int(split.group(1)) != 1:
                continue
            parts = int(split.group(2))
            names = [path[:split.start()] + "-%05d-of-%s.gguf" % (i, split.group(2)) for i in range(1, parts + 1)]
            if any(n not in sizes for n in names) or parts > catalogue.MAX_PARTS:
                continue   # a part is missing: it cannot be added
            size = sum(sizes[n] for n in names)
        models.append({"file": path, "ref": "https://huggingface.co/%s/blob/main/%s" % (repo, urllib.parse.quote(path)),
                       "name": hf.default_name(path), "quant": quant(path), "size": size, "parts": parts,
                       "fit": fit(size, gpu_total_mb, headroom_mb, ram_mb)})
    models.sort(key=lambda m: m["size"])
    return {"repo": repo, "models": models, "recommended": recommended(models, gpu_total_mb, headroom_mb, ram_mb)}


def recommended(models, gpu_total_mb, headroom_mb, ram_mb):
    on_gpu = [m for m in models if m["fit"] == "gpu"]
    if on_gpu:
        return max(on_gpu, key=lambda m: m["size"])["ref"]
    budget = max((gpu_total_mb or 0) - headroom_mb, 0)
    some = [m for m in models if m["fit"] == "offload" and ram_mb and m["size"] / (1 << 20) + FIT_EXTRA_MB - budget <= ram_mb / 2]
    return max(some, key=lambda m: m["size"])["ref"] if some else None
