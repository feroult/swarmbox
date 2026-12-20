"""Speech to text: Whisper (whisper.cpp) or Parakeet (parakeet.py, `voice.stt.model parakeet-v3`), through ONE function.

transcribe(wav_path, language, model, vocabulary, ..., device=...) -> text   raises SttError

Where it runs: attempts() (the GPU build of gpu.py when device and the GPU allow it, else the CPU build of the install), with the model
of model_for() (`auto` is a model per place) and, on the CPU, cpu_threads() threads.

This is the only place that knows about the recognizers. Parakeet runs on the CPU only, ignores the language (it detects it) and the
vocabulary. A recording goes to Whisper's CPU model instead (fallback_model) until the service has downloaded it (parakeet_in_background
in __main__.py), when too little memory is free for it (parakeet.has_room), and again when its run fails (killed for memory, say).
One Parakeet runs at a time (PARAKEET_ONE): two at once would double its peak; the second waits a second or two. The audio is a
16 kHz mono 16-bit WAV (check_wav): the browser makes it, so no decoder (ffmpeg) is needed in the box.

whisper-cli is told the language explicitly: its own default is English, so "auto" is passed as `-l auto` (detection).
`--prompt` is passed only when a vocabulary is set. Only multilingual models are used, never the `.en` ones.
Paths: <addon prefix>/libexec/whisper-cli and <addon prefix>/models/ggml-<model>.bin. Tests replace the binary with
SWARMBOX_TEST_WHISPER (a fake that prints a transcript) and the models folder with SWARMBOX_TEST_MODELS.
"""
import array
import json
import math
import os
import re
import struct
import subprocess
import sys
import tempfile
import threading

from . import gpu, models as wmodels, parakeet

MAX_WAV_BYTES = 8 * 1024 * 1024          # about four minutes of 16 kHz mono
SAMPLE_RATE = 16000
# what Whisper writes for a sound that is not speech, in the language it was asked for: [BLANK_AUDIO], [MUSIC], (water running), [Som de fio], [MUSICA DE FUNDO]. A short
# bracketed or parenthesized note is never what the person said; speech comes out of Whisper without brackets.
NOISE = re.compile(r"\[[^\[\]]{1,60}\]|\([^()]{1,60}\)")
MIN_RMS = 120        # of 32768: a recording whose loudest 100 ms is quieter than this has no speech in it (speech is some 500 to 3000; noise-suppressed silence is under 30)
WINDOW = 1600        # 100 ms at 16 kHz
STEP = 800


class SttError(RuntimeError):
    def __init__(self, code, message):
        RuntimeError.__init__(self, message)
        self.code = code
        self.message = message


def prefix():
    return os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def models_dir():
    return os.environ.get("SWARMBOX_TEST_MODELS") or os.path.join(prefix(), "models")


def whisper_bin():
    return os.environ.get("SWARMBOX_TEST_WHISPER") or os.path.join(prefix(), "libexec", "whisper-cli")


def model_path(model, folder=None):
    if not re.fullmatch(r"[a-z0-9][a-z0-9._-]*", model or "") or model.endswith(".en"):
        raise SttError("bad_model", "the model must be a multilingual model name (never *.en)")
    return os.path.join(folder or models_dir(), "ggml-%s.bin" % model)


def _parse(data):
    """(fmt, start, size) of a WAV: the fmt chunk fields, and where the samples are in `data` and how many bytes (the declared size, cut at the end of the data)"""
    if len(data) > MAX_WAV_BYTES:
        raise SttError("too_large", "the audio is larger than %d bytes" % MAX_WAV_BYTES)
    if len(data) < 44 or data[:4] != b"RIFF" or data[8:12] != b"WAVE":
        raise SttError("bad_audio", "the audio must be a WAV file")
    pos, fmt, start, size = 12, None, 0, 0
    while pos + 8 <= len(data):
        cid, clen = data[pos:pos + 4], struct.unpack("<I", data[pos + 4:pos + 8])[0]
        if cid == b"fmt " and clen >= 16:
            fmt = struct.unpack("<HHIIHH", data[pos + 8:pos + 24])
        elif cid == b"data":
            start, size = pos + 8, min(clen, len(data) - pos - 8)
            break
        pos += 8 + clen + (clen & 1)
    return fmt, start, size


def check_wav(data):
    """Raise SttError unless data is a PCM WAV, 16 kHz, mono, 16-bit, with some audio in it."""
    fmt, _, size = _parse(data)
    if fmt is None:
        raise SttError("bad_audio", "the WAV file has no fmt chunk")
    if fmt[0] != 1 or fmt[1] != 1 or fmt[2] != SAMPLE_RATE or fmt[5] != 16:
        raise SttError("bad_audio", "the WAV must be 16 kHz, mono, 16-bit PCM")
    if size <= 0:
        raise SttError("bad_audio", "the WAV file has no audio")


def loudest(data):
    """The RMS (of 32768) of the loudest 100 ms of a checked WAV, or of the whole clip when it is shorter than that."""
    _, start, size = _parse(data)
    n = size // 2
    if n <= 0:
        return 0.0
    # Constant memory: the energy of each STEP block (an array of n / STEP numbers, not of n samples), a window is the sum of its blocks.
    # A clip shorter than a window is one window. (A window is a whole number of blocks: WINDOW is 2 * STEP.)
    def energy(lo, hi):
        part = array.array("h")
        part.frombytes(data[start + lo * 2:start + hi * 2])
        if sys.byteorder == "big":
            part.byteswap()
        return sum(x * x for x in part)
    win = min(WINDOW, n)
    if win < WINDOW:
        best = energy(0, n)
    else:
        blocks = [energy(i, i + STEP) for i in range(0, n - STEP + 1, STEP)]
        per = WINDOW // STEP
        best = max(sum(blocks[k:k + per]) for k in range(0, (n - WINDOW) // STEP + 1))
    return math.sqrt(best / win)


def check_speech(data):
    """Raise no_speech when the recording has no sound in it. Whisper does not say 'nothing': given silence or a little noise it writes a word of its own
    ('you', a bracketed note such as [MUSICA DE FUNDO], 'Thank you.'), and that would become a goal on the bus. The page and the microphone are not trusted to send
    only speech (a button pressed and released, a muted or noise-suppressed microphone), so the quiet recording is stopped here, before the recognizer."""
    if loudest(data) < MIN_RMS:
        raise SttError("no_speech", "the recording has no sound in it")


def clean(text):
    return " ".join(NOISE.sub(" ", text).split())


def estimate_confidence(text, raw_text=None):
    """Fallback confidence in [0.0, 1.0] when whisper-cli JSON token probabilities are unavailable."""
    cleaned = clean(text or "")
    if not cleaned:
        return 0.0
    words = cleaned.split()
    base = 0.92 if len(words) >= 3 else (0.85 if len(words) == 2 else 0.72)
    if raw_text is not None and NOISE.search(raw_text):
        base -= 0.15
    return round(max(0.0, min(1.0, base)), 4)


def _confidence_from_whisper_json(json_path):
    """Extract mean token probability in [0.0, 1.0] from whisper-cli `-ojf` output, or None if absent/unusable."""
    try:
        with open(json_path, "r", encoding="utf-8", errors="replace") as f:
            data = json.load(f)
    except (OSError, ValueError):
        return None
    if not isinstance(data, dict):
        return None
    probs = []
    for seg in data.get("transcription") or []:
        if not isinstance(seg, dict):
            continue
        for tok in seg.get("tokens") or []:
            if not isinstance(tok, dict):
                continue
            txt = str(tok.get("text") or "").strip()
            if not txt or (txt.startswith("[_") and txt.endswith("]")):
                continue
            p = tok.get("p")
            if isinstance(p, (int, float)) and math.isfinite(p) and 0.0 <= p <= 1.0:
                probs.append(float(p))
    if not probs:
        return None
    return round(max(0.0, min(1.0, sum(probs) / len(probs))), 4)


CPU_MODEL = "small"      # the model `auto` means on the CPU (gpu.MODEL on the GPU)
PARAKEET_ONE = threading.Lock()
# the Whisper model a Parakeet recording falls back to: small (installed beside Parakeet), else the lightest one downloaded, else none
FALLBACK_ORDER = ("small", "base", "tiny", "large-v3-turbo-q5_0", "medium", "large-v3-turbo", "large-v3")
GPU_THREADS = 4          # the CPU threads of a GPU run (it only feeds the GPU)
GPU_TIMEOUT = 60         # a GPU run takes about a second: one that hangs this long goes to the CPU (auto)


def fallback_model(models=None):
    have = set(wmodels.installed(models or models_dir()))
    return next((m for m in FALLBACK_ORDER if m in have), None)


def model_for(model, where):
    """The model a recording uses on `where` (gpu or cpu): `auto` is gpu.MODEL or CPU_MODEL, any other name is itself."""
    if model == "auto":
        return gpu.MODEL if where == "gpu" else CPU_MODEL
    return model


def cpu_threads():
    """Half the CPUs this process may use, at most 8: in the benchmark of 2026-12-02 (16 cores, 32 threads) 8 threads took 3.7 s where
    whisper-cli's own default of 4 took 5.3 s, and more than 8 gained little; half leaves the rest of the box its share."""
    try:
        n = len(os.sched_getaffinity(0))
    except (AttributeError, OSError):
        n = os.cpu_count() or 2
    return max(1, min(8, n // 2))


def attempts(model, device, models=None, binary=None):
    """Where to run a recording, in order: a list of (where, whisper-cli, model). device is auto, gpu or cpu (config.DEVICES).
    auto uses the GPU only when its build is installed, its model is downloaded and the GPU has the memory free right now (a game may
    hold it), and then keeps the CPU as the next try; gpu has no CPU try. An explicit binary (tests, the old callers) is the CPU."""
    if model == parakeet.NAME and not binary:
        back = fallback_model(models)
        whisper = [("cpu", whisper_bin(), back)] if back else []
        if parakeet.installed(models or models_dir()) and (parakeet.has_room() or not whisper):
            return [("cpu", parakeet.program(models or models_dir()), parakeet.NAME)] + whisper
        return whisper or [("cpu", whisper_bin(), CPU_MODEL)]   # nothing to run yet: the error names the missing model
    cpu = ("cpu", binary or whisper_bin(), model_for(model, "cpu"))
    if binary or device == "cpu":
        return [cpu]
    exe, gmodel = gpu.whisper_bin(), model_for(model, "gpu")
    if device == "gpu":
        if exe is None:
            raise SttError("no_gpu", "the GPU part is not installed (run `swarmbox-voice gpu install`)")
        return [("gpu", exe, gmodel)]
    if exe and os.path.isfile(model_path(gmodel, models)) and gpu.has_room(gmodel):
        return [("gpu", exe, gmodel), cpu]
    return [cpu]


def runs_now(model, device, models=None):
    """(where, recognizer) of a recording right now, the first of attempts(): where is `gpu` or `cpu`, recognizer `parakeet` or `whisper`
    (Whisper also while Parakeet is not downloaded or has too little memory free); ('', '') when it cannot run (device gpu without its
    part). The page asks it through /voice/health to choose between the box and the browser's own recognition: Parakeet and Whisper on
    a GPU are fast, Whisper on the CPU is slow."""
    try:
        where, _, name = attempts(model, device, models)[0]
    except SttError:
        return "", ""
    return where, ("parakeet" if name == parakeet.NAME else "whisper")


def runs_on(model, device, models=None):
    """Where a recording would run right now: `gpu`, `cpu` or '' (runs_now)."""
    return runs_now(model, device, models)[0]


def _env():
    env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "LANG": "C.UTF-8"}
    env.update({k: v for k, v in os.environ.items() if k.startswith("SWARMBOX_TEST_")})
    return env


def _run_parakeet(wav_path, models, timeout):
    try:
        with PARAKEET_ONE:
            return parakeet.run(models or models_dir(), wav_path, cpu_threads(), timeout, _env())
    except subprocess.TimeoutExpired:
        raise SttError("timeout", "the recognizer took longer than %gs" % timeout) from None
    except OSError as e:
        raise SttError("no_model", "cannot start Parakeet: %s" % e) from None
    except parakeet.ParakeetError as e:
        raise SttError("failed", str(e)) from None


def _run(where, exe, model, wav_path, language, vocabulary, models, timeout, json_base):
    """(raw text, confidence or None) of one attempt."""
    if model == parakeet.NAME:
        return _run_parakeet(wav_path, models, timeout)
    mpath = model_path(model, models)
    if not os.access(exe, os.X_OK):
        raise SttError("no_whisper", "whisper-cli is not installed (run `swarmbox addon install voice`)")
    if not os.path.isfile(mpath):
        raise SttError("no_model", "the model %s is missing (run `swarmbox-voice model fetch %s`)" % (model, model))
    threads = GPU_THREADS if where == "gpu" else cpu_threads()
    cmd = [exe, "-m", mpath, "-f", wav_path, "-l", language or "auto", "-nt", "-np", "-t", str(threads)]
    if json_base:
        cmd += ["-ojf", "-of", json_base]
    if vocabulary:
        cmd += ["--prompt", vocabulary]
    env = _env()
    if where == "gpu":
        env.update(gpu.env())
        env.update({k: v for k, v in os.environ.items() if k.startswith("SWARMBOX_TEST_")})
        timeout = min(timeout, GPU_TIMEOUT)
    try:
        p = subprocess.run(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env,
                           timeout=timeout)
    except subprocess.TimeoutExpired:
        raise SttError("timeout", "the recognizer took longer than %gs" % timeout) from None
    except OSError as e:
        raise SttError("no_whisper", "cannot start whisper-cli: %s" % e) from None
    if p.returncode != 0:
        raise SttError("failed", "whisper-cli exited with %d: %s" % (p.returncode, p.stderr.decode("utf-8", "replace").strip()[-200:]))
    return p.stdout.decode("utf-8", "replace"), (_confidence_from_whisper_json(json_base + ".json") if json_base else None)


def _recognize(wav_path, language, model, vocabulary, binary, models, timeout, device, log, json_base):
    """(raw output, confidence or None) of the first attempt that runs. A GPU attempt that fails (driver, memory taken meanwhile) passes
    to the next."""
    tries = attempts(model, device, models, binary)
    if log and model == parakeet.NAME and tries[0][2] != parakeet.NAME and parakeet.installed(models or models_dir()):
        log("too little memory free for Parakeet (%s MB, it needs %d): Whisper %s takes this recording"
            % (parakeet.free_mb(), parakeet.NEED_MB, tries[0][2]))
    for n, (where, exe, name) in enumerate(tries):
        try:
            return _run(where, exe, name, wav_path, language, vocabulary, models, timeout, json_base)
        except SttError as e:
            if n + 1 == len(tries) or e.code not in ("failed", "timeout", "no_whisper", "no_model"):
                raise
            if log:
                log("the %s recognizer failed (%s, %s): trying the %s (%s)" % (where, name, e.code, tries[n + 1][0], tries[n + 1][2]))


def transcribe_with_confidence(wav_path, language, model, vocabulary="", binary=None, models=None, timeout=180, device="cpu", log=None):
    """Like transcribe(), but also returns a confidence float in [0.0, 1.0] (from the recognizer's token probabilities when available)."""
    with tempfile.TemporaryDirectory(prefix="swarmbox-whisper-json-") as jdir:
        out_base = os.path.join(jdir, "out")
        raw, conf = _recognize(wav_path, language, model, vocabulary, binary, models, timeout, device, log, out_base)
        text = clean(raw)
        if not text:
            raise SttError("no_speech", "no speech was recognized")
        if conf is None:
            conf = estimate_confidence(text, raw)
        return text[:2000], conf


def transcribe(wav_path, language, model, vocabulary="", binary=None, models=None, timeout=180, device="cpu", log=None):
    text = clean(_recognize(wav_path, language, model, vocabulary, binary, models, timeout, device, log, None)[0])
    if not text:
        raise SttError("no_speech", "no speech was recognized")
    return text[:2000]
