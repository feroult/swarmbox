"""Parakeet TDT 0.6B v3 (NVIDIA, CC-BY-4.0), the second recognizer of the voice addon: `voice.stt.model parakeet-v3`.

Why: on the CPU it is far faster than Whisper at the same or better accuracy in Portuguese and English. In the benchmark of 2026-12-19
(40 people reading Portuguese and 40 reading English from FLEURS, 4 threads of a Ryzen 9 9950X) a recording of about 12 s took 0.25 s
to decode once loaded and some 2 s with the load, where Whisper small took 4 to 5.5 s; wrong words 6.1 % (pt) and 6.5 % (en) against
7.8 % and 6.5 % for Whisper small. It detects the language itself and takes no vocabulary (Whisper's --prompt has no equivalent here).

What it is: the int8 export of sherpa-onnx (k2-fsa) and its prebuilt `sherpa-onnx-offline` (the shared build: the program, ONNX
Runtime and the sherpa libraries, found through its own rpath $ORIGIN/../lib). Nothing is compiled. Both archives are pinned by size
and SHA-256 and verified before they are opened. fetch() keeps only the files a recording needs, in <models>/parakeet-v3/ (the models
folder moves to the next version of the addon, addon.conf KEEP, so it is not downloaded again):
  bin/sherpa-onnx-offline, lib/*.so, encoder.int8.onnx, decoder.int8.onnx, joiner.int8.onnx, tokens.txt   (about 700 MB)

It runs as whisper-cli does: one process per recording, which loads the model (some 1.6 s, 1.3 GB of RAM) and exits with it, on the CPU
(voice.stt.device does not apply). Nothing of it stays in memory between recordings. Its answer is one JSON line on stdout: the text and
a log-probability per token, the confidence.

Memory: a recording is given to Parakeet only when NEED_MB are free right now (free_mb: the room left under the box's own memory limit,
its cgroup, or what the machine has available, whichever is less), and one at a time (stt.py), so its peak never pushes the box into
swap or the kernel's OOM killer; with less, or when it is killed anyway, the recording goes to Whisper's CPU model (0.75 GB).

Test-only: SWARMBOX_TEST_PARAKEET (a fake sherpa-onnx-offline: the install is then taken as present), SWARMBOX_TEST_ARCH (the machine),
SWARMBOX_TEST_FREE_MB (the free memory in MB), SWARMBOX_TEST_CGROUP (the cgroup folder read for the limit).
"""
import json
import math
import os
import platform
import shutil
import subprocess
import tarfile
import urllib.request

from . import gpu

NAME = "parakeet-v3"
SHERPA_VERSION = "2.0.4"
_REL = "https://github.com/k2-fsa/sherpa-onnx/releases/download/"
# arch -> (url, bytes, sha256) of the prebuilt shared build
PROGRAM = {
    "amd64": (_REL + "v2.0.4/sherpa-onnx-v2.0.4-linux-x64-shared-no-tts.tar.bz2", 41877951,
              "cfcec5d93bf52bd3d4653fe766a6cf6018ca2986563a4245617b9353c1eb1327"),
    "arm64": (_REL + "v2.0.4/sherpa-onnx-v2.0.4-linux-aarch64-shared-cpu.tar.bz2", 43867763,
              "e17a7c8a8871863f7d6ea5521d33b1ac9700dbf5ee131772834fbe17a1eced4e"),
}
MODEL = (_REL + "asr-models/sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8.tar.bz2", 488251891,
         "a2bc508667e1016024d4a335627c1f3d866a0b9e70a2279fed299b18e756e3d1")
MODEL_FILES = ("encoder.int8.onnx", "decoder.int8.onnx", "joiner.int8.onnx", "tokens.txt")
DOWNLOAD_MB = (PROGRAM["amd64"][1] + MODEL[1]) // 1000000
# MB that must be free before a recording goes to Parakeet: its peak (1.3 GB resident in the benchmark of 2026-12-19, 8 threads) plus room
NEED_MB = 1600


class ParakeetError(RuntimeError):
    pass


def arch():
    m = os.environ.get("SWARMBOX_TEST_ARCH") or platform.machine()
    return {"x86_64": "amd64", "amd64": "amd64", "aarch64": "arm64", "arm64": "arm64"}.get(m)


def folder(models_dir):
    return os.path.join(models_dir, NAME)


def state(models_dir):
    """The folder of the lock of fetch() and of the mark of a background fetch that failed (failed_recently)."""
    return os.path.join(models_dir, ".%s.state" % NAME)


def failed_recently(models_dir, now):
    return gpu.swarmbox_gpu.failed_recently(state(models_dir), now)


def mark_failed(models_dir, failed):
    gpu.swarmbox_gpu.mark_failed(state(models_dir), failed)


def program(models_dir):
    test = os.environ.get("SWARMBOX_TEST_PARAKEET")
    if test is not None:
        return test
    return os.path.join(folder(models_dir), "bin", "sherpa-onnx-offline")


def installed(models_dir):
    if os.environ.get("SWARMBOX_TEST_PARAKEET") is not None:
        return bool(os.environ["SWARMBOX_TEST_PARAKEET"])
    d = folder(models_dir)
    return os.access(program(models_dir), os.X_OK) and all(os.path.isfile(os.path.join(d, f)) for f in MODEL_FILES)


def _read_int(path):
    try:
        with open(path) as f:
            v = f.read().strip()
    except OSError:
        return None
    return int(v) if v.isdigit() else None


def free_mb():
    """MB of memory a new process can take now without swapping: the machine's MemAvailable, or less when the box's cgroup (v2) has a
    limit and less room than that under it. None when nothing can be read (not Linux)."""
    test = os.environ.get("SWARMBOX_TEST_FREE_MB")
    if test is not None:
        return int(test) if test.isdigit() else None
    avail = None
    try:
        with open("/proc/meminfo") as f:
            for line in f:
                if line.startswith("MemAvailable:"):
                    avail = int(line.split()[1]) // 1024
                    break
    except (OSError, ValueError, IndexError):
        pass
    cg = os.environ.get("SWARMBOX_TEST_CGROUP") or "/sys/fs/cgroup"
    limit, used = _read_int(os.path.join(cg, "memory.max")), _read_int(os.path.join(cg, "memory.current"))
    if limit is not None and used is not None:   # "max" (no limit) is not a number: the machine's figure stands
        room = max(0, limit - used) // (1024 * 1024)
        avail = room if avail is None else min(avail, room)
    return avail


def has_room():
    free = free_mb()
    return free is None or free >= NEED_MB


def _download(url, size, sha, dest, opener, progress, label):
    import hashlib
    h = hashlib.sha256()
    done = 0
    with opener(url, timeout=60) as src, open(dest, "wb") as out:
        while True:
            chunk = src.read(1 << 20)
            if not chunk:
                break
            done += len(chunk)
            if done > size:
                raise ParakeetError("the download of %s is larger than expected" % label)
            out.write(chunk)
            h.update(chunk)
            if progress:
                progress(label, done, size)
    if h.hexdigest() != sha:
        raise ParakeetError("checksum mismatch for %s: expected %s, got %s. Nothing was installed." % (label, sha, h.hexdigest()))


def _extract(archive, dest, wanted):
    """Copy the members of a verified archive for which wanted(path inside the archive's top folder) gives a path under dest.
    Regular files only (a link or a device in the archive is skipped), so nothing is written outside dest."""
    n = 0
    with tarfile.open(archive, "r:bz2") as tar:
        for m in tar:
            rel = m.name.split("/", 1)[1] if "/" in m.name else ""
            target = wanted(rel) if m.isfile() else None
            if not target:
                continue
            out = os.path.join(dest, target)
            os.makedirs(os.path.dirname(out), exist_ok=True)
            with tar.extractfile(m) as src, open(out, "wb") as f:
                shutil.copyfileobj(src, f, 1 << 20)
            os.chmod(out, 0o755 if target.startswith("bin/") else 0o644)
            n += 1
    return n


def _program_files(rel):
    if rel == "bin/sherpa-onnx-offline":
        return rel
    if rel.startswith("lib/") and rel.endswith(".so") and "/" not in rel[4:]:
        return rel
    return None


def fetch(models_dir, opener=urllib.request.urlopen, progress=None, log=None):
    """Download, verify and unpack Parakeet into <models_dir>/parakeet-v3 (replacing nothing until all of it is there). Returns the
    folder. Raises ParakeetError. Two at once (the service and the command) wait for each other; the second finds the work done."""
    a = arch()
    if a not in PROGRAM:
        raise ParakeetError("Parakeet exists for x86-64 and arm64 Linux only")
    os.makedirs(models_dir, exist_ok=True)
    with gpu.swarmbox_gpu.Lock(state(models_dir)):
        if installed(models_dir):
            return folder(models_dir)
        work = os.path.join(models_dir, ".%s.part" % NAME)
        shutil.rmtree(work, ignore_errors=True)
        os.makedirs(work)
        try:
            url, size, sha = PROGRAM[a]
            if log:
                log("downloading sherpa-onnx %s (%d MB)" % (SHERPA_VERSION, size // 1000000))
            _download(url, size, sha, os.path.join(work, "program.tar.bz2"), opener, progress, "sherpa-onnx")
            url, size, sha = MODEL
            if log:
                log("downloading the Parakeet model (%d MB)" % (size // 1000000))
            _download(url, size, sha, os.path.join(work, "model.tar.bz2"), opener, progress, "the Parakeet model")
            tree = os.path.join(work, NAME)
            if not _extract(os.path.join(work, "program.tar.bz2"), tree, _program_files):
                raise ParakeetError("the sherpa-onnx archive has no sherpa-onnx-offline")
            _extract(os.path.join(work, "model.tar.bz2"), tree, lambda rel: rel if rel in MODEL_FILES else None)
            missing = [f for f in MODEL_FILES if not os.path.isfile(os.path.join(tree, f))]
            if missing:
                raise ParakeetError("the model archive lacks %s" % ", ".join(missing))
            final = folder(models_dir)
            shutil.rmtree(final, ignore_errors=True)
            os.replace(tree, final)
        except OSError as e:
            raise ParakeetError("cannot install Parakeet: %s" % e) from None
        finally:
            shutil.rmtree(work, ignore_errors=True)
    return folder(models_dir)


def remove(models_dir):
    d = folder(models_dir)
    if not os.path.isdir(d):
        return False
    shutil.rmtree(d)
    return True


def command(models_dir, wav_path, threads):
    d = folder(models_dir)
    return [program(models_dir), "--tokens=" + os.path.join(d, "tokens.txt"), "--encoder=" + os.path.join(d, "encoder.int8.onnx"),
            "--decoder=" + os.path.join(d, "decoder.int8.onnx"), "--joiner=" + os.path.join(d, "joiner.int8.onnx"),
            "--model-type=nemo_transducer", "--num-threads=%d" % threads, wav_path]


def parse(stdout):
    """(text, confidence or None) from the output of sherpa-onnx-offline: its last JSON line. The confidence is the mean probability
    of the tokens (exp of their log-probabilities). Raises ParakeetError when there is no JSON answer."""
    for line in reversed(stdout.splitlines()):
        line = line.strip()
        if line.startswith("{"):
            try:
                o = json.loads(line)
            except ValueError:
                continue
            probs = [math.exp(p) for p in o.get("ys_log_probs") or [] if isinstance(p, (int, float)) and math.isfinite(p) and p <= 0]
            conf = round(sum(probs) / len(probs), 4) if probs else None
            return str(o.get("text") or ""), conf
    raise ParakeetError("sherpa-onnx-offline gave no result")


def run(models_dir, wav_path, threads, timeout, env):
    """Transcribe one WAV: (text, confidence or None). Raises subprocess.TimeoutExpired, OSError, ParakeetError."""
    p = subprocess.run(command(models_dir, wav_path, threads), stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                       env=env, timeout=timeout)
    if p.returncode != 0:
        raise ParakeetError("sherpa-onnx-offline exited with %d: %s" % (p.returncode, p.stderr.decode("utf-8", "replace").strip()[-200:]))
    return parse(p.stdout.decode("utf-8", "replace"))
