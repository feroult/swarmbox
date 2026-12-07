"""Basalt backend (jesdga95/basalt): local inference engine optimized for NVIDIA Blackwell (sm_120 / sm_121).

- Model format: `.basalt` packs (NVFP4 + resident MoE experts in RAM + native drafters).
- Distribution: official GitHub releases (`basalt-vX.Y.Z-linux-x64.tar.gz`, SHA-256 verified), installed into
  `models/.engine/basalt/` (inside `KEEP="models"`, surviving `addon sync` and `swarmbox reset`).
- Runtime: creates a self-contained `.venv` inside `models/.engine/basalt/.venv` with `requirements.txt` and CUDA 13
  runtime wheels (`nvidia-cuda-runtime`, `nvidia-cublas`), so nothing is installed into the system Python.
- Serving: generates a temporary `basalt_config.json` (version 2) and launches `bin/basalt serve --config <cfg>`; its VRAM reserve is
  the box's headroom, and the experts the GPU cannot hold stay in RAM (the engine's default).
  Speaks both OpenAI (`/v1/chat/completions`) and Anthropic (`/v1/messages`) APIs.
"""
import glob
import json
import os
import platform
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import urllib.parse

from .. import engine, probe
from .base import EngineBackend

GH_REPO = "jesdga95/basalt"
CUDA13_WHEELS = ("nvidia-cuda-runtime", "nvidia-cublas")
# KV formats of the settings in Basalt's names; each model takes its own (an `int8` it does not have stops the start), so a format is
# sent only when it was chosen by hand: else the engine keeps the model's own default
KV_MAP = {"f16": "fp16", "q8_0": "int8", "q4_0": "nvfp4"}
MIN_RESERVE_MB = 256   # Basalt refuses a smaller VRAM reserve on WSL2 and Windows
# The .basalt header (as Basalt's own model_file.py reads it): magic, version, section count, file size, then 128-byte entries named in 64 bytes.
# A pack reads images when it holds the vision projector; `vision` on a pack without one stops the start ("drop --vision").
PACK_MAGIC = b"BASALTMF"
PACK_HEADER = struct.Struct("<8sIIQ40s")
PACK_ENTRY = struct.Struct("<64sQQ32s16s")
PACK_HEADER_BYTES = 64 << 10
VISION_SECTION = "vision/mmproj"
VISION_MODE = "dynamic"   # the encoder runs inside the engine on the main GPU: no VRAM at rest, and the only mode some models take


def pack_sections(path):
    """The section names of the .basalt file at `path`, or an empty set when it cannot be read or is not one."""
    try:
        with open(path, "rb") as f:
            head = f.read(PACK_HEADER_BYTES)
        magic, _version, n, _size, _ = PACK_HEADER.unpack_from(head, 0)
        if magic != PACK_MAGIC or n > (len(head) - PACK_HEADER.size) // PACK_ENTRY.size:
            return set()
        return {PACK_ENTRY.unpack_from(head, PACK_HEADER.size + i * PACK_ENTRY.size)[0].rstrip(b"\0").decode("utf-8", "replace")
                for i in range(n)}
    except (OSError, struct.error):
        return set()


def _arch():
    m = os.environ.get("SWARMBOX_TEST_ARCH") or platform.machine().lower()
    if m in ("x86_64", "amd64"):
        return "x64"
    if m in ("aarch64", "arm64"):
        return "arm64"
    return ""


def _cuda_lib_dirs(root):
    """Find bundled NVIDIA CUDA 13 shared-library folders inside the basalt .venv."""
    dirs = []
    for pat in (os.path.join(root, ".venv", "lib", "python*", "site-packages", "nvidia", "*", "lib"),
                os.path.join(root, "lib"), os.path.join(root, "bin")):
        for d in sorted(glob.glob(pat)):
            if os.path.isdir(d):
                dirs.append(d)
    return dirs


class BasaltBackend(EngineBackend):
    name = "basalt"
    label = "Basalt"
    formats = (".basalt",)

    def install_dir(self):
        return os.path.join(engine.models_dir(), ".engine", "basalt")

    def supported(self, gpu_info=None):
        """True when this box has an NVIDIA Blackwell GPU (compute capability >= 12.0) on Linux x64 or arm64."""
        if not _arch():
            return False
        cap = engine.swarmbox_gpu.compute_cap()
        return cap is not None and cap[0] >= 12

    def server_bin(self, device="gpu"):
        if device == "cpu":
            return None
        test = os.environ.get("SWARMBOX_TEST_BASALT_BIN")
        if test is not None:
            return test or None
        exe = os.path.join(self.install_dir(), "bin", "basalt")
        return exe if os.access(exe, os.X_OK) else None

    def info(self, device="gpu"):
        if device == "cpu":
            return {"installed": False, "source": None, "version": None, "supported": False}
        exe = self.server_bin("gpu")
        if exe:
            tag = None
            try:
                with open(os.path.join(self.install_dir(), "release.json")) as f:
                    tag = json.load(f).get("tag")
            except (OSError, ValueError, AttributeError):
                pass
            return {"installed": True, "source": "github", "version": tag or "installed", "supported": self.supported()}
        return {"installed": False, "source": None, "version": None, "supported": self.supported()}

    def env(self, device="gpu"):
        out = dict(engine.swarmbox_gpu.env())
        extra = _cuda_lib_dirs(self.install_dir())
        if extra:
            cur = out.get("LD_LIBRARY_PATH") or os.environ.get("LD_LIBRARY_PATH", "")
            joined = ":".join(extra)
            out["LD_LIBRARY_PATH"] = "%s:%s" % (joined, cur) if cur else joined
        return out

    def _pick_asset(self, release):
        arch = _arch()
        if not arch:
            return None
        assets = release.get("assets") if isinstance(release, dict) else None
        if not isinstance(assets, list):
            return None
        pat = r"^basalt-.+-linux-%s\.tar\.gz$" % re.escape(arch)
        return next((a for a in assets if re.match(pat, a.get("name") or "")), None)

    def _find_release(self, tag=None):
        if tag is not None:
            if not engine.TAG_RE.match(tag):
                raise engine.GpuError("'%s' is not a valid basalt release tag" % tag)
            rel = engine._gh_json("/repos/%s/releases/tags/%s" % (GH_REPO, urllib.parse.quote(tag, safe="")))
            asset = self._pick_asset(rel)
            if not asset:
                raise engine.GpuError("basalt release %s has no linux-%s archive" % (tag, _arch() or "unknown"))
            return rel.get("tag_name") or tag, asset
        rels = engine._gh_json("/repos/%s/releases?per_page=10" % GH_REPO)
        if not isinstance(rels, list):
            raise engine.GpuError("unexpected GitHub releases response")
        for rel in rels:
            if not isinstance(rel, dict) or rel.get("draft"):
                continue
            asset = self._pick_asset(rel)
            if asset:
                return rel.get("tag_name") or "latest", asset
        raise engine.GpuError("no recent basalt release has a linux-%s archive" % (_arch() or "unknown"))

    def install(self, device="gpu", log=lambda m: None):
        return self.update(device=device, log=log)

    def update(self, device="gpu", log=lambda m: None, tag=None, progress_json=False):
        """Download and install an official jesdga95/basalt GitHub release into models/.engine/basalt/,
        verified by SHA-256, with an isolated .venv (requirements.txt + CUDA 13 runtime) and smoke-tested."""
        if not self.supported():
            raise engine.GpuError("basalt requires an NVIDIA Blackwell GPU (compute capability 12.0+, RTX 50xx or DGX Spark)")

        def emit(**kv):
            if progress_json:
                log("@engine " + json.dumps(kv, separators=(",", ":")))

        emit(phase="checking", tag=tag or "", pct=2, note="checking basalt releases on GitHub")
        log("checking basalt releases on GitHub (%s)" % (tag or "latest"))
        resolved_tag, asset = self._find_release(tag)
        base_dir = os.path.join(engine.models_dir(), ".engine")
        os.makedirs(base_dir, exist_ok=True)
        with engine.swarmbox_gpu.Lock(base_dir):
            stage = tempfile.mkdtemp(prefix=".stage-basalt.", dir=base_dir)
            try:
                tgz = os.path.join(stage, os.path.basename(asset["name"]))

                def on_dl(got, size, mbps):
                    pct = int(5 + 55 * (got / size)) if size > 0 else 30
                    emit(phase="downloading", tag=resolved_tag, step=1, steps=1, asset=asset["name"],
                         pct=min(pct, 60), got_mb=round(got / 1e6, 1), total_mb=round(size / 1e6, 1), mbps=round(mbps, 1))

                sha = engine._download_asset(asset, tgz, log, on_progress=on_dl)
                emit(phase="extracting", tag=resolved_tag, step=1, steps=1, asset=asset["name"], pct=65)
                log("extracting %s" % asset["name"])
                raw_dir = os.path.join(stage, "raw")
                os.makedirs(raw_dir)
                engine._extract_safe(tgz, raw_dir)
                os.unlink(tgz)
                # Archives contain a single top-level directory basalt-vX.Y.Z-linux-x64/
                entries = [e for e in os.listdir(raw_dir) if not e.startswith(".")]
                out_dir = os.path.join(raw_dir, entries[0]) if len(entries) == 1 and os.path.isdir(os.path.join(raw_dir, entries[0])) else raw_dir
                exe = os.path.join(out_dir, "bin", "basalt")
                if not os.path.isfile(exe):
                    raise engine.GpuError("basalt release %s archive has no bin/basalt binary" % resolved_tag)
                os.chmod(exe, 0o755)
                # Build isolated .venv (requirements.txt + CUDA 13 runtime wheels) unless skipped by hermetic tests
                if not os.environ.get("SWARMBOX_TEST_BASALT_SKIP_VENV"):
                    emit(phase="verifying", tag=resolved_tag, pct=75, note="installing basalt Python environment and CUDA 13 runtime")
                    log("installing basalt Python environment and CUDA 13 runtime (once)")
                    venv = os.path.join(out_dir, ".venv")
                    py = sys.executable or "python3"
                    r = subprocess.run([py, "-m", "venv", venv], stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=120)
                    if r.returncode != 0:
                        raise engine.GpuError("failed to create basalt .venv: %s" % ((r.stderr or r.stdout).strip().splitlines() or ["error"])[-1])
                    pip = os.path.join(venv, "bin", "pip")
                    req_file = os.path.join(out_dir, "requirements.txt")
                    pip_args = [pip, "install", "--quiet", "--disable-pip-version-check"]
                    if os.path.isfile(req_file):
                        pip_args += ["-r", req_file]
                    pip_args += list(CUDA13_WHEELS)
                    r2 = subprocess.run(pip_args, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=600)
                    if r2.returncode != 0:
                        raise engine.GpuError("failed to install basalt dependencies: %s" % ((r2.stderr or r2.stdout).strip().splitlines() or ["error"])[-1])
                emit(phase="verifying", tag=resolved_tag, pct=95, note="testing basalt --help")
                log("verifying basalt %s" % resolved_tag)
                run_env = dict(os.environ, **engine.swarmbox_gpu.env())
                extra = _cuda_lib_dirs(out_dir)
                if extra:
                    cur = run_env.get("LD_LIBRARY_PATH", "")
                    run_env["LD_LIBRARY_PATH"] = "%s:%s" % (":".join(extra), cur) if cur else ":".join(extra)
                try:
                    p = subprocess.run([exe, "--help"], stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=15, env=run_env)
                except (OSError, subprocess.TimeoutExpired) as e:
                    raise engine.GpuError("downloaded basalt %s failed to start: %s" % (resolved_tag, e)) from None
                if p.returncode != 0:
                    err_line = ((p.stderr or p.stdout or "").strip().splitlines() or ["exit %d" % p.returncode])[-1]
                    raise engine.GpuError("downloaded basalt %s failed self-check: %s" % (resolved_tag, err_line))
                with open(os.path.join(out_dir, "release.json"), "w") as f:
                    json.dump({"tag": resolved_tag, "source": "github", "installed_at": time.strftime("%Y-%m-%d"),
                               "assets": [{"name": asset["name"], "sha256": sha}]}, f, indent=1)
                dest = self.install_dir()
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
                log("installed basalt %s" % resolved_tag)
                return self.info("gpu")
            finally:
                shutil.rmtree(stage, ignore_errors=True)

    def reset(self, device="gpu"):
        return self.remove(device)

    def remove(self, device="gpu"):
        dest = self.install_dir()
        if not os.path.exists(dest):
            return False
        shutil.rmtree(dest)
        return True

    def inspect_layout(self, f, file_size):
        # .basalt files manage VRAM/RAM expert placement natively; return a lightweight layout
        return {"source": "basalt", "arch": "basalt", "layers": 1, "trained_context": 262144, "n_embd": 0,
                "kv_heads": 1, "head_k": 1, "head_v": 1, "kv_layers": [0], "swa_layers": [], "swa_window": 0,
                "mtp_layers": [], "layer_mb": [0.0], "expert_mb": [0.0], "embd_mb": 0.0, "rest_mb": 0.0,
                "state_mb": 0.0, "size": file_size}

    def reads_images(self, path):
        return VISION_SECTION in pack_sections(path)

    def diagnose_stderr(self, text):
        """Basalt checks a model and its settings before it loads and stops with one `[server] error: ...` line (or a
        `basalt crash: error: ...`); that line is the reason. A refused file, layout or value is fatal (no other run of the same
        engine reads it: a pack newer than the engine needs its update); running out of memory is not."""
        said = [m.group(1).strip() for m in re.finditer(r"(?:\[server\] error|basalt crash: error):\s*(.+)", text or "")]
        if not said:
            return probe.diagnose_stderr(text)
        diag = probe.diagnose_stderr(said[-1])
        if diag["kind"] in ("oom_gpu", "oom_ram"):
            return diag
        return {"kind": "unsupported", "detail": said[-1], "fatal": True, "flag": None}

    def spawn_spec(self, pl, exe, path, port, alias):
        model_entry = {"model": os.path.abspath(path), "alias": alias}
        if pl.get("kv_set") and KV_MAP.get(pl.get("kv")):
            model_entry["kv"] = KV_MAP[pl["kv"]]
        if pl.get("context"):
            model_entry["max-context"] = int(pl["context"])
        if pl.get("vision"):
            model_entry["vision"] = VISION_MODE
        # Basalt fills the GPU with experts up to its VRAM reserve: the reserve is the headroom the box keeps free
        reserve = max(MIN_RESERVE_MB, int(pl.get("headroom_mb") or 0))
        # the expert tiers are the engine's own choice: `resident-experts` asked for by hand needs a shipped expert profile, which
        # a model newer than the profiles of the engine does not have ("expert profile not found")
        cfg = {
            "version": 2,
            "models": [model_entry],
            "engine": {"vram-reserve-mib": reserve},
            "server": {"host": "127.0.0.1", "port": int(port)},
        }
        fd, cfg_path = tempfile.mkstemp(prefix="basalt-cfg-", suffix=".json")
        with os.fdopen(fd, "w") as f:
            json.dump(cfg, f, indent=1)

        def cleanup():
            try:
                os.unlink(cfg_path)
            except OSError:
                pass

        return {"argv": [exe, "serve", "--config", cfg_path], "env": self.env("gpu"), "cleanup": cleanup}
