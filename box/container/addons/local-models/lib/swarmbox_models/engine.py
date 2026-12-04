"""The engine: llama.cpp's llama-server, ONE pinned store path of nixpkgs per device, realised from a binary cache only (nothing is compiled
in the box), with an out-link in the install folder as its garbage-collector root (the image's swarmbox_gpu.py does the Nix part).

  gpu  the llama-cpp of nixpkgs 478c8314389e evaluated with `config.allowUnfree = true; config.cudaSupport = true;` on x86_64-linux, from
       cache.nixos-cuda.org (about 1.4 GB with its CUDA libraries); it runs with the driver's libraries (swarmbox_gpu.env()).
  cpu  the same llama-cpp evaluated without CUDA, from cache.nixos.org (about 230 MB); it picks the CPU variant it can use at run time.

To move them, evaluate `llama-cpp.outPath` of a newer nixpkgs both ways, check that the caches have them (`nix path-info --store
https://cache.nixos-cuda.org PATH`, and cache.nixos.org for the CPU one) and change VERSION in addon.conf (a test compares them).

Where a model runs (place): `cpu` uses the CPU engine; `gpu` needs a GPU and its engine; `auto` takes the GPU when the box has one and its
engine is installed, else the CPU. Test-only variables: SWARMBOX_TEST_MODELS_PREFIX (the install folder), SWARMBOX_TEST_LLAMA_SERVER (a fake
llama-server for both devices), plus those of swarmbox_gpu.py.
"""
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

# The shared GPU code (swarmbox_gpu.py): in the image (an install is refreshed from the image at every start, prepare.sh, so the two
# match), or next to this addon in the repository (container/scripts); SWARMBOX_TEST_LIB (a test) comes first.
for _d in (os.environ.get("SWARMBOX_TEST_LIB") or "/nonexistent",
           os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "..", "scripts"), "/usr/local/lib/swarmbox"):
    if os.path.isfile(os.path.join(_d, "swarmbox_gpu.py")):
        sys.path.insert(0, os.path.abspath(_d))
        break
import swarmbox_gpu  # noqa: E402
from swarmbox_gpu import GpuError  # noqa: E402,F401

STORE = {"gpu": "/nix/store/5vlcsw6pvj9d46460dg2ny2rw5q1briz-llama-cpp-1.1.0",
         "cpu": "/nix/store/s6yshaagn0k96zdf6d2x8hq2a200n2yl-llama-cpp-1.1.0"}
SIZE = {"gpu": "about 1.4 GB", "cpu": "about 230 MB"}
PINNED_VERSION = STORE["gpu"].rsplit("-llama-cpp-", 1)[-1]
GH_API = "https://api.github.com"
GH_REPO = "ggml-org/llama.cpp"
TAG_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,39}$")
HTTP_TIMEOUT = 30
DOWNLOAD_TIMEOUT = 120


def prefix():
    test = os.environ.get("SWARMBOX_TEST_MODELS_PREFIX")
    if test:
        return test
    return os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def models_dir():
    return os.path.join(prefix(), "models")


def link(device):
    return os.path.join(prefix(), "engine", "llama-cpp-" + device)


def custom_dir(device):
    """Where an independently updated llama.cpp release lives (inside models/, so KEEP preserves it across addon sync/reset)."""
    return os.path.join(models_dir(), ".engine", device)


def custom_bin(device):
    exe = os.path.join(custom_dir(device), "bin", "llama-server")
    return exe if os.access(exe, os.X_OK) else None


def pinned_bin(device):
    exe = os.path.join(link(device), "bin", "llama-server")
    return exe if os.access(exe, os.X_OK) else None


def server_bin(device):
    """The llama-server of `device` (gpu or cpu) when it is installed (updated custom release first, else pinned Nix), else None."""
    test = os.environ.get("SWARMBOX_TEST_LLAMA_SERVER")
    if test is not None:
        return test or None
    return custom_bin(device) or pinned_bin(device)


def info(device):
    """{installed, source ('custom'|'pinned'|None), version, pinned_version} of `device`."""
    if os.environ.get("SWARMBOX_TEST_LLAMA_SERVER") is None and custom_bin(device):
        tag = None
        try:
            with open(os.path.join(custom_dir(device), "release.json")) as f:
                tag = json.load(f).get("tag")
        except (OSError, ValueError, AttributeError):
            pass
        return {"installed": True, "source": "custom", "version": tag or "custom", "pinned_version": PINNED_VERSION}
    if server_bin(device):
        return {"installed": True, "source": "pinned", "version": PINNED_VERSION, "pinned_version": PINNED_VERSION}
    return {"installed": False, "source": None, "version": None, "pinned_version": PINNED_VERSION}


def gpu_usable():
    """The box has an NVIDIA GPU the GPU engine can use (it exists for x86-64 only)."""
    return swarmbox_gpu.supported() and swarmbox_gpu.present()


def wanted(device_setting):
    """The engine an install fetches for models.device: gpu when the box has a usable GPU and the setting allows it, else cpu."""
    if device_setting == "cpu":
        return "cpu"
    if device_setting == "gpu" or gpu_usable():
        return "gpu"
    return "cpu"


def place(device_setting):
    """Where a model runs now: (device, llama-server) or raises GpuError with a sentence."""
    if device_setting in ("auto", "gpu") and gpu_usable() and server_bin("gpu"):
        return "gpu", server_bin("gpu")
    if device_setting == "gpu":
        if not gpu_usable():
            raise GpuError("models.device is gpu but the box has no NVIDIA GPU (docs/gpu.md)")
        raise GpuError("models.device is gpu but the GPU engine is not installed: run `swarmbox-models install`")
    if server_bin("cpu"):
        return "cpu", server_bin("cpu")
    raise GpuError("no engine is installed: run `swarmbox-models install`")


def install(device, log):
    """Realise the engine of `device`. Raises GpuError. Two installs at once wait for each other."""
    if not os.path.isfile(os.path.join(prefix(), "bin", "swarmbox-models")):   # the source tree (a test) is not an install: no Nix there
        raise GpuError("%s is not an install of the local-models addon" % prefix())
    if not swarmbox_gpu.supported():
        raise GpuError("the engine is pinned for x86-64 only")
    if device == "gpu" and not swarmbox_gpu.present():
        raise GpuError("the box has no NVIDIA GPU (docs/gpu.md: GPU=auto, then swarmbox reset)")
    with swarmbox_gpu.Lock(os.path.dirname(link(device))):
        if server_bin(device) is None:
            swarmbox_gpu.nix_or_setup(log)   # Nix first, then the download (it says so in this order)
            log("downloading llama.cpp for the %s (%s, once)" % (device.upper(), SIZE[device]))
            swarmbox_gpu.realise(STORE[device], link(device), "the %s engine" % device.upper(), log, cuda=device == "gpu")
            if server_bin(device) is None:
                raise GpuError("the %s engine has no bin/llama-server" % device.upper())


def remove(device):
    return swarmbox_gpu.unlink(link(device))


def _custom_ld_path(root):
    parts = [d for d in (os.path.join(root, "lib"), os.path.join(root, "bin")) if os.path.isdir(d)]
    return ":".join(parts)


def env(device):
    out = dict(swarmbox_gpu.env()) if device == "gpu" else {}
    if os.environ.get("SWARMBOX_TEST_LLAMA_SERVER") is None and custom_bin(device):
        extra = _custom_ld_path(custom_dir(device))
        if extra:
            cur = out.get("LD_LIBRARY_PATH") or os.environ.get("LD_LIBRARY_PATH", "")
            out["LD_LIBRARY_PATH"] = "%s:%s" % (extra, cur) if cur else extra
    return out


def _gh_base():
    return (os.environ.get("SWARMBOX_TEST_GH_URL") or GH_API).rstrip("/")


def _gh_json(path):
    url = "%s%s" % (_gh_base(), path)
    req = urllib.request.Request(url, headers={"Accept": "application/vnd.github+json", "User-Agent": "swarmbox-models"})
    try:
        with urllib.request.urlopen(req, timeout=HTTP_TIMEOUT) as r:
            return json.loads(r.read(8 << 20))
    except urllib.error.HTTPError as e:
        if e.code == 404:
            raise GpuError("llama.cpp release not found (%s)" % path) from None
        raise GpuError("GitHub answered %d while checking llama.cpp releases" % e.code) from None
    except (OSError, ValueError) as e:
        raise GpuError("cannot reach GitHub for llama.cpp releases: %s" % e) from None


def _pick_assets(release, device):
    """Select the tar.gz asset(s) of `release` for `device` ('gpu'|'cpu'), or None when the release has none."""
    assets = release.get("assets") if isinstance(release, dict) else None
    if not isinstance(assets, list):
        return None
    if device == "cpu":
        for a in assets:
            name = (a.get("name") or "")
            if name.startswith("llama-") and name.endswith("-bin-ubuntu-x64.tar.gz"):
                return [a]
        return None
    # GPU: prefer CUDA 12.8 x64 (widest driver compatibility on Linux/WSL2), else any CUDA 12.x x64
    main = None
    for pat in (r"^llama-.+-bin-ubuntu-cuda-12\.8-x64\.tar\.gz$", r"^llama-.+-bin-ubuntu-cuda-12\.\d+-x64\.tar\.gz$"):
        main = next((a for a in assets if re.match(pat, a.get("name") or "")), None)
        if main:
            break
    if not main:
        return None
    suffix = main["name"].split("-bin-", 1)[1]
    cudart = next((a for a in assets if (a.get("name") or "").startswith("cudart-llama-") and (a.get("name") or "").endswith("-bin-" + suffix)), None)
    return [main, cudart] if cudart else [main]


def _find_release(device, tag=None):
    """Return (tag, assets) for `tag` (or the latest GitHub release carrying binaries for `device`)."""
    if tag is not None:
        if not TAG_RE.match(tag):
            raise GpuError("'%s' is not a valid llama.cpp release tag" % tag)
        rel = _gh_json("/repos/%s/releases/tags/%s" % (GH_REPO, urllib.parse.quote(tag, safe="")))
        assets = _pick_assets(rel, device)
        if not assets:
            raise GpuError("llama.cpp release %s has no %s x64 Ubuntu binaries" % (tag, device.upper()))
        return rel.get("tag_name") or tag, assets
    rels = _gh_json("/repos/%s/releases?per_page=15" % GH_REPO)
    if not isinstance(rels, list):
        raise GpuError("unexpected GitHub releases response")
    for rel in rels:
        if not isinstance(rel, dict) or rel.get("draft"):
            continue
        assets = _pick_assets(rel, device)
        if assets:
            return rel.get("tag_name") or "latest", assets
    raise GpuError("no recent llama.cpp release has %s x64 Ubuntu binaries" % device.upper())


def _download_asset(asset, dest, log, on_progress=None):
    url = asset.get("browser_download_url")
    name = asset.get("name") or "asset"
    want_size = asset.get("size") or 0
    digest = asset.get("digest") or ""
    want_sha = digest.split("sha256:", 1)[1].lower() if isinstance(digest, str) and digest.startswith("sha256:") else None
    if not url:
        raise GpuError("release asset %s has no download URL" % name)
    log("downloading %s (%.1f MB)" % (name, want_size / 1e6) if want_size else "downloading %s" % name)
    req = urllib.request.Request(url, headers={"User-Agent": "swarmbox-models"})
    h, got, shown = hashlib.sha256(), 0, -1
    began = time.monotonic()
    last_emit = 0.0
    if on_progress:
        on_progress(0, want_size, 0.0)
    try:
        with urllib.request.urlopen(req, timeout=DOWNLOAD_TIMEOUT) as r, open(dest, "wb") as f:
            while True:
                chunk = r.read(1 << 18)
                if not chunk:
                    break
                f.write(chunk)
                h.update(chunk)
                got += len(chunk)
                now = time.monotonic()
                if on_progress and now - last_emit >= 0.5:
                    last_emit = now
                    elapsed = max(now - began, 0.01)
                    on_progress(got, want_size, got / 1e6 / elapsed)
                if want_size > 0:
                    step = got * 20 // want_size
                    if step != shown and 0 < step < 20:
                        shown = step
                        log("%s: %d%% of %.1f MB" % (name, step * 5, want_size / 1e6))
    except OSError as e:
        raise GpuError("failed to download %s: %s" % (name, e)) from None
    if want_size and got != want_size:
        raise GpuError("download of %s is incomplete (got %d bytes, want %d)" % (name, got, want_size))
    if want_sha and h.hexdigest() != want_sha:
        raise GpuError("SHA-256 mismatch for %s (refusing corrupt or tampered archive)" % name)
    if on_progress:
        elapsed = max(time.monotonic() - began, 0.01)
        on_progress(got, want_size or got, got / 1e6 / elapsed)
    return h.hexdigest()


def _extract_safe(archive, dest):
    """Extract a tar.gz archive safely into `dest`, rejecting path traversal and unsafe links."""
    root = os.path.realpath(dest)
    with tarfile.open(archive, "r:*") as tf:
        for m in tf.getmembers():
            if m.name.startswith("/") or ".." in m.name.split("/"):
                raise GpuError("refusing unsafe archive path: %s" % m.name)
            target = os.path.realpath(os.path.join(root, m.name))
            if target != root and not target.startswith(root + os.sep):
                raise GpuError("refusing archive path outside target: %s" % m.name)
            if m.issym():
                link_target = os.path.realpath(os.path.join(os.path.dirname(target), m.linkname))
                if link_target != root and not link_target.startswith(root + os.sep):
                    raise GpuError("refusing unsafe symlink in archive: %s -> %s" % (m.name, m.linkname))
                os.makedirs(os.path.dirname(target), exist_ok=True)
                if os.path.lexists(target):
                    os.unlink(target)
                os.symlink(m.linkname, target)
            elif m.isreg():
                os.makedirs(os.path.dirname(target), exist_ok=True)
                src = tf.extractfile(m)
                if src is None:
                    continue
                with src, open(target, "wb") as out:
                    shutil.copyfileobj(src, out)
                os.chmod(target, m.mode & 0o777 or 0o644)
            elif m.isdir():
                os.makedirs(target, exist_ok=True)


def _normalize_engine(raw_dir, out_dir):
    """Place llama-* binaries into out_dir/bin and shared libraries (*.so*) into out_dir/lib."""
    bin_dir = os.path.join(out_dir, "bin")
    lib_dir = os.path.join(out_dir, "lib")
    os.makedirs(bin_dir, exist_ok=True)
    os.makedirs(lib_dir, exist_ok=True)
    for cur, _, files in os.walk(raw_dir):
        for name in files:
            src = os.path.join(cur, name)
            is_so = name.endswith(".so") or ".so." in name
            is_bin = name in ("llama-server", "llama-fit-params")
            if not (is_so or is_bin):
                continue
            dst = os.path.join(lib_dir if is_so else bin_dir, name)
            if os.path.lexists(dst):
                os.unlink(dst)
            if os.path.islink(src):
                os.symlink(os.path.basename(os.readlink(src)), dst)
            else:
                shutil.move(src, dst)
                if is_bin:
                    os.chmod(dst, 0o755)


def update(device, log=lambda m: None, tag=None, progress_json=False):
    """Download and install an official llama.cpp GitHub release for `device` ('gpu'|'cpu') into models/.engine/<device>,
    verified by SHA-256 and smoke-tested before switching. Raises GpuError."""
    if device not in ("gpu", "cpu"):
        raise GpuError("device must be gpu or cpu")
    if not swarmbox_gpu.supported():
        raise GpuError("the engine is supported on x86-64 only")
    if device == "gpu" and not swarmbox_gpu.present():
        raise GpuError("the box has no NVIDIA GPU (docs/gpu.md: GPU=auto, then swarmbox reset)")

    def emit(**kv):
        if progress_json:
            log("@engine " + json.dumps(kv, separators=(",", ":")))

    emit(phase="checking", tag=tag or "", pct=2, note="checking llama.cpp releases on GitHub")
    log("checking llama.cpp releases on GitHub (%s)" % (tag or "latest"))
    resolved_tag, assets = _find_release(device, tag)
    total_bytes = sum((a.get("size") or 0) for a in assets)
    base_dir = os.path.join(models_dir(), ".engine")
    os.makedirs(base_dir, exist_ok=True)
    with swarmbox_gpu.Lock(base_dir):
        stage = tempfile.mkdtemp(prefix=".stage-%s." % device, dir=base_dir)
        try:
            raw_dir = os.path.join(stage, "raw")
            out_dir = os.path.join(stage, "out")
            os.makedirs(raw_dir)
            os.makedirs(out_dir)
            recorded = []
            done_bytes = 0
            for idx, asset in enumerate(assets, 1):
                tgz = os.path.join(stage, os.path.basename(asset["name"]))

                def on_dl(got, size, mbps, _idx=idx, _name=asset["name"], _done=done_bytes):
                    overall = int(5 + 75 * ((_done + got) / total_bytes)) if total_bytes > 0 else 5 + int(75 * (_idx - 0.5) / len(assets))
                    emit(phase="downloading", tag=resolved_tag, step=_idx, steps=len(assets), asset=_name,
                         pct=min(overall, 80), got_mb=round(got / 1e6, 1), total_mb=round(size / 1e6, 1), mbps=round(mbps, 1))

                sha = _download_asset(asset, tgz, log, on_progress=on_dl)
                done_bytes += asset.get("size") or 0
                emit(phase="extracting", tag=resolved_tag, step=idx, steps=len(assets), asset=asset["name"],
                     pct=min(80 + int(12 * idx / len(assets)), 92))
                log("extracting %s" % asset["name"])
                _extract_safe(tgz, raw_dir)
                os.unlink(tgz)
                recorded.append({"name": asset["name"], "sha256": sha})
            _normalize_engine(raw_dir, out_dir)
            exe = os.path.join(out_dir, "bin", "llama-server")
            if not os.access(exe, os.X_OK):
                raise GpuError("llama.cpp release %s archive has no llama-server binary" % resolved_tag)
            emit(phase="verifying", tag=resolved_tag, pct=95, note="testing llama-server --version")
            log("verifying llama.cpp %s" % resolved_tag)
            # Smoke-test the binary with its own libraries before switching
            run_env = dict(os.environ)
            if device == "gpu":
                run_env.update(swarmbox_gpu.env())
            extra = _custom_ld_path(out_dir)
            if extra:
                cur = run_env.get("LD_LIBRARY_PATH", "")
                run_env["LD_LIBRARY_PATH"] = "%s:%s" % (extra, cur) if cur else extra
            try:
                p = subprocess.run([exe, "--version"], stdin=subprocess.DEVNULL, capture_output=True, text=True,
                                   timeout=15, env=run_env)
            except (OSError, subprocess.TimeoutExpired) as e:
                raise GpuError("downloaded llama-server %s failed to start: %s" % (resolved_tag, e)) from None
            if p.returncode != 0:
                err_line = ((p.stderr or p.stdout or "").strip().splitlines() or ["exit %d" % p.returncode])[-1]
                raise GpuError("downloaded llama-server %s failed self-check: %s" % (resolved_tag, err_line))
            with open(os.path.join(out_dir, "release.json"), "w") as f:
                json.dump({"tag": resolved_tag, "device": device, "source": "github",
                           "installed_at": time.strftime("%Y-%m-%d"), "assets": recorded}, f, indent=1)
            dest = custom_dir(device)
            old = dest + ".old.%d" % os.getpid()
            if os.path.exists(dest):
                os.replace(dest, old)
            try:
                os.replace(out_dir, dest)
            except OSError:
                if os.path.exists(old) and not os.path.exists(dest):
                    os.replace(old, dest)
                raise
            shutil.rmtree(old, ignore_errors=True)
            emit(phase="done", tag=resolved_tag, pct=100)
            log("updated %s engine to llama.cpp %s" % (device.upper(), resolved_tag))
            return info(device)
        finally:
            shutil.rmtree(stage, ignore_errors=True)


def reset(device):
    """Remove any updated custom engine for `device` so the pinned Nix engine is used again. True when removed."""
    dest = custom_dir(device)
    if not os.path.exists(dest):
        return False
    shutil.rmtree(dest)
    return True
