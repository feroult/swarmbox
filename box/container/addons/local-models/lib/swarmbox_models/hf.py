"""A model added from Hugging Face (swarmbox-models add): the reference the user pastes, pinned to a commit with the size and SHA-256 the
Hub gives for the file, and the header of the file read before the download (is it a GGUF the engine reads, what memory it needs).

A reference is the address of one .gguf file of a public repository:
  https://huggingface.co/OWNER/REPO/blob/REV/PATH.gguf   (or /resolve/, with or without https://, hf.co for huggingface.co)
  OWNER/REPO/PATH.gguf                                   (the main branch)
A model split in parts (NAME-00001-of-00003.gguf, llama.cpp's gguf-split) is added whole from the address of any of its parts: every
part must be in the same folder, each pinned with its own size and SHA-256 (catalogue.py keeps them as "parts"). A repository that
needs a login (gated or private) is refused: the box keeps no Hugging Face token. The Hub's API: GET /api/models/REPO/revision/REV
(its commit, whether it is gated), then GET /api/models/REPO/tree/COMMIT/DIR (each file's size and, for a file in LFS, its SHA-256).
SWARMBOX_TEST_HF_URL replaces the Hub.
"""
import http.client
import io
import json
import re
import urllib.error
import urllib.parse
import urllib.request

from . import catalogue, gguf

PART = re.compile(r"-(\d{5})-of-(\d{5})\.gguf$", re.I)
SEGMENT = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,95}$")
HEAD_BYTES = 16 << 20   # the header of a GGUF (its tokenizer included) is a few MB: read before the download
TIMEOUT = 30


class HfError(RuntimeError):
    pass


def base():
    return catalogue.hf_url()


def parse_ref(text):
    """(repo, revision, path) of a reference, or raises HfError with a sentence."""
    ref = (text or "").strip()
    if not ref or len(ref) > 600 or any(c.isspace() for c in ref):
        raise HfError("give the address of one .gguf file of Hugging Face")
    ref = re.sub(r"^https?://", "", ref)
    ref = ref.split("?", 1)[0].split("#", 1)[0]
    m = re.match(r"^(?:www\.)?(?:huggingface\.co|hf\.co)/(.+)$", ref)
    parts = [urllib.parse.unquote(p) for p in (m.group(1) if m else ref).split("/") if p]
    if m and len(parts) >= 5 and parts[2] in ("blob", "resolve"):
        repo, rev, path = parts[:2], parts[3], parts[4:]
    elif len(parts) >= 3 and parts[2] not in ("blob", "resolve", "tree"):
        repo, rev, path = parts[:2], "main", parts[2:]
    else:
        raise HfError("give the address of one .gguf file (https://huggingface.co/OWNER/REPO/blob/main/FILE.gguf), not of a repository")
    if parts[0] in ("datasets", "spaces"):
        raise HfError("a model, not a dataset or a space")
    for seg in repo + [rev] + path:
        if not SEGMENT.match(seg) or seg in (".", ".."):
            raise HfError("'%s' is not a name Hugging Face gives (letters, digits, . _ -)" % seg)
    name = path[-1]
    if not name.lower().endswith((".gguf", ".basalt")):
        raise HfError("%s is not a .gguf file: the engine (llama.cpp) reads GGUF only; look for a -GGUF repository of the model" % name)
    split = PART.search(name)
    if split:
        i, n = int(split.group(1)), int(split.group(2))
        if not (1 <= i <= n <= catalogue.MAX_PARTS) or n < 2:
            raise HfError("%s is not a part of a split model the box takes (2 to %d parts)" % (name, catalogue.MAX_PARTS))
        path[-1] = name[:split.start()] + "-00001-of-%05d.gguf" % n   # any part names the model: its first part is the file
    return "/".join(repo), rev, "/".join(path)


def _get_json(url):
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers={"Accept": "application/json"}), timeout=TIMEOUT) as r:
            return json.loads(r.read(4 << 20))
    except urllib.error.HTTPError as e:
        e.close()   # its connection
        repo = url.split("/api/models/", 1)[-1].split("/revision/", 1)[0].split("/tree/", 1)[0]
        if e.code == 404:
            raise HfError("%s is not on Hugging Face (look at the address)" % repo) from None
        if e.code in (401, 403):
            raise HfError("%s needs a Hugging Face login (private or gated), or it does not exist: the box keeps no token" % repo) from None
        raise HfError(catalogue.net_error(e)) from None
    except ValueError:
        raise HfError("Hugging Face gave an answer that is not JSON: try again later") from None
    except (OSError, http.client.HTTPException) as e:
        raise HfError(catalogue.net_error(e)) from None


def resolve(repo, rev, path):
    """{repo, revision (the commit), file, size, sha256} of the file, or raises HfError."""
    q = urllib.parse.quote
    info = _get_json("%s/api/models/%s/revision/%s" % (base(), repo, q(rev, safe="")))
    if info.get("gated") or info.get("private"):
        raise HfError("%s needs a Hugging Face login (its licence must be accepted): the box keeps no token; "
                      "look for an ungated copy of the model" % repo)
    commit = info.get("sha")
    if not isinstance(commit, str) or not re.match(r"^[0-9a-f]{40}$", commit):
        raise HfError("Hugging Face gave no commit for %s@%s" % (repo, rev))
    folder = path.rsplit("/", 1)[0] if "/" in path else ""
    tree = _get_json("%s/api/models/%s/tree/%s%s" % (base(), repo, commit, "/" + q(folder) if folder else ""))
    split = PART.search(path)
    wanted = [path] if not split else [path[:split.start()] + "-%05d-of-%s.gguf" % (i, split.group(2))
                                       for i in range(1, int(split.group(2)) + 1)]
    parts = []
    for want in wanted:
        entry = next((e for e in tree if isinstance(e, dict) and e.get("path") == want), None) if isinstance(tree, list) else None
        if entry is None:
            raise HfError("%s has no file %s at %s" % (repo, want, rev) if not split else
                          "%s has no part %s at %s: every part of a split model must be in the same folder" % (repo, want, rev))
        lfs = entry.get("lfs") or {}
        sha, size = lfs.get("oid"), lfs.get("size")
        if not (isinstance(sha, str) and re.match(r"^[0-9a-f]{64}$", sha) and isinstance(size, int) and size > 0):
            raise HfError("Hugging Face gives no SHA-256 for %s (not a file in LFS)" % want)
        parts.append({"file": want, "size": size, "sha256": sha})
    out = {"repo": repo, "revision": commit, "file": path, "size": sum(p["size"] for p in parts), "sha256": parts[0]["sha256"]}
    if len(parts) > 1:
        out["parts"] = parts
    return out


def head_meta(entry):
    """The header of the file (gguf.read_meta of its first HEAD_BYTES, by a range request), or raises HfError (not a GGUF)."""
    url = "%s/%s/resolve/%s/%s" % (base(), entry["repo"], entry["revision"], urllib.parse.quote(entry["file"]))
    req = urllib.request.Request(url, headers={"Range": "bytes=0-%d" % (HEAD_BYTES - 1)})
    try:
        with urllib.request.urlopen(req, timeout=TIMEOUT) as r:
            data = r.read(HEAD_BYTES)
    except urllib.error.HTTPError as e:
        e.close()   # its connection
        if e.code in (401, 403):
            raise HfError("%s needs a Hugging Face login: the box keeps no token" % entry["repo"]) from None
        raise HfError("the file cannot be read: %s" % catalogue.net_error(e)) from None
    except (OSError, http.client.HTTPException) as e:
        raise HfError(catalogue.net_error(e)) from None
    try:
        return gguf.read_meta(io.BytesIO(data))
    except gguf.GgufError as e:
        raise HfError("%s: %s" % (entry["file"], e)) from None


def default_name(path):
    """A name for models.model from the file name: lower case, letters, digits and . _ -, at most 41 characters."""
    base = path.rsplit("/", 1)[-1]
    if base.lower().endswith(".basalt"):
        stem = base[:-len(".basalt")].lower()
    else:
        stem = PART.sub(".gguf", base)[:-len(".gguf")].lower()
    stem = re.sub(r"[^a-z0-9._-]+", "-", stem).strip("-._")
    return (stem[:41].rstrip("-._") or "model")
