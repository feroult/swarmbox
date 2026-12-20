"""Voice addon, Parakeet (parakeet.py, `voice.stt.model parakeet-v3`): where a recording runs, the run of sherpa-onnx-offline and its
answer, the verified download and unpacking, the download the service starts in the background, and the commands.

No network and no model: sherpa-onnx-offline is a small script written per test (it records its argv and prints the JSON line it is
given), the downloads are tiny archives built here whose sizes and checksums are patched into the pins.
Run with: python3 -W error tests/fast/test_voice_parakeet.py
"""
import contextlib
import hashlib
import io
import json
import os
import shutil
import sys
import tarfile
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import voice_support  # noqa: E402,F401  (no test sees the GPU of the machine)

from swarmbox_voice import __main__ as cli  # noqa: E402
from swarmbox_voice import config, gpu, parakeet, stt  # noqa: E402
from swarmbox_voice.server import Service  # noqa: E402

FAKE = """#!/bin/sh
printf '%s\\n' "$*" >> "$SWARMBOX_TEST_PARAKEET_LOG"
echo "Creating recognizer ..." >&2
[ -z "$SWARMBOX_TEST_PARAKEET_SLEEP" ] || { echo start >> "$SWARMBOX_TEST_PARAKEET_LOG.runs"; sleep "$SWARMBOX_TEST_PARAKEET_SLEEP"; echo end >> "$SWARMBOX_TEST_PARAKEET_LOG.runs"; }
[ -z "$SWARMBOX_TEST_PARAKEET_RC" ] || { echo "boom" >&2; exit "$SWARMBOX_TEST_PARAKEET_RC"; }
printf '%s\\n' "$SWARMBOX_TEST_PARAKEET_OUT"
"""
ENV_KEYS = ("SWARMBOX_TEST_PARAKEET", "SWARMBOX_TEST_PARAKEET_LOG", "SWARMBOX_TEST_PARAKEET_OUT", "SWARMBOX_TEST_PARAKEET_RC",
            "SWARMBOX_TEST_PARAKEET_SLEEP", "SWARMBOX_TEST_FREE_MB", "SWARMBOX_TEST_CGROUP",
            "SWARMBOX_TEST_MODELS", "SWARMBOX_TEST_WHISPER", "SWARMBOX_TEST_ARCH", "SWARMBOX_TEST_GPU_FREE_MB",
            "SWARMBOX_TEST_GPU_WHISPER", "SWARMBOX_VOICE_STT_MODEL")


def answer(text, log_probs):
    return json.dumps({"lang": "", "text": text, "tokens": [], "ys_log_probs": log_probs})


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-voice-parakeet.")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        old = {k: os.environ.get(k) for k in ENV_KEYS}
        self.addCleanup(lambda: [os.environ.pop(k, None) if v is None else os.environ.__setitem__(k, v) for k, v in old.items()])
        self.models = os.path.join(self.tmp, "models")
        os.makedirs(self.models)
        open(os.path.join(self.models, "ggml-small.bin"), "w").close()
        self.exe = os.path.join(self.tmp, "sherpa-onnx-offline")
        with open(self.exe, "w") as f:
            f.write(FAKE)
        os.chmod(self.exe, 0o755)
        self.log = os.path.join(self.tmp, "parakeet.log")
        os.environ.update({"SWARMBOX_TEST_PARAKEET": self.exe, "SWARMBOX_TEST_PARAKEET_LOG": self.log,
                           "SWARMBOX_TEST_PARAKEET_OUT": answer(" Faz o commit e dá push.", [0.0, -0.1, -0.2]),
                           "SWARMBOX_TEST_MODELS": self.models, "SWARMBOX_TEST_WHISPER": voice_support.WHISPER_FAKE})
        for k in ("SWARMBOX_TEST_PARAKEET_RC", "SWARMBOX_TEST_PARAKEET_SLEEP", "SWARMBOX_TEST_ARCH", "SWARMBOX_VOICE_STT_MODEL",
                  "SWARMBOX_TEST_CGROUP"):
            os.environ.pop(k, None)
        os.environ["SWARMBOX_TEST_FREE_MB"] = "8000"   # never the memory of the machine that runs the tests
        self.wav = os.path.join(self.tmp, "a.wav")
        with open(self.wav, "wb") as f:
            f.write(voice_support.wav_with("said to whisper"))

    def argv(self):
        with open(self.log) as f:
            return f.read().splitlines()


class WhereAndRun(Base):
    WHISPER = ("cpu", voice_support.WHISPER_FAKE, "small")

    def test_parakeet_runs_on_the_cpu_whatever_the_device_with_whisper_behind_it(self):
        for device in ("auto", "gpu", "cpu"):
            self.assertEqual(stt.attempts("parakeet-v3", device), [("cpu", self.exe, "parakeet-v3"), self.WHISPER], device)
        self.assertEqual(stt.runs_on("parakeet-v3", "gpu"), "cpu")
        os.environ["SWARMBOX_TEST_PARAKEET"] = ""   # not downloaded yet
        self.assertEqual(stt.attempts("parakeet-v3", "auto"), [self.WHISPER])

    def test_the_health_names_the_recognizer_that_takes_a_recording_now(self):
        self.assertEqual(stt.runs_now("parakeet-v3", "auto"), ("cpu", "parakeet"))
        self.assertEqual(Service(config.load({})).health()["recognizer"], "parakeet", "the default")
        os.environ["SWARMBOX_TEST_FREE_MB"] = str(parakeet.NEED_MB - 1)   # too little memory: Whisper takes it, and the page is told
        self.assertEqual(stt.runs_now("parakeet-v3", "auto"), ("cpu", "whisper"))
        os.environ["SWARMBOX_TEST_FREE_MB"] = "8000"
        os.environ["SWARMBOX_TEST_PARAKEET"] = ""   # not downloaded yet: Whisper too
        self.assertEqual(stt.runs_now("parakeet-v3", "auto"), ("cpu", "whisper"))
        self.assertEqual(stt.runs_now("small", "cpu"), ("cpu", "whisper"))

    def test_with_too_little_memory_free_whisper_takes_the_recording_and_the_log_says_why(self):
        os.environ["SWARMBOX_TEST_FREE_MB"] = str(parakeet.NEED_MB - 1)
        self.assertEqual(stt.attempts("parakeet-v3", "auto"), [self.WHISPER])
        lines = []
        self.assertEqual(stt.transcribe(self.wav, "auto", "parakeet-v3", log=lines.append), "said to whisper")
        self.assertEqual(lines, ["too little memory free for Parakeet (%d MB, it needs %d): Whisper small takes this recording"
                                 % (parakeet.NEED_MB - 1, parakeet.NEED_MB)])
        self.assertFalse(os.path.exists(self.log), "Parakeet was not started")
        os.environ["SWARMBOX_TEST_FREE_MB"] = str(parakeet.NEED_MB)
        self.assertEqual(stt.attempts("parakeet-v3", "auto")[0][2], "parakeet-v3")

    def test_the_fallback_is_the_lightest_whisper_downloaded_and_without_any_parakeet_runs_alone(self):
        os.unlink(os.path.join(self.models, "ggml-small.bin"))
        for name in ("medium", "base"):
            open(os.path.join(self.models, "ggml-%s.bin" % name), "w").close()
        self.assertEqual(stt.attempts("parakeet-v3", "auto")[1:], [("cpu", voice_support.WHISPER_FAKE, "base")])
        for name in ("medium", "base"):
            os.unlink(os.path.join(self.models, "ggml-%s.bin" % name))
        os.environ["SWARMBOX_TEST_FREE_MB"] = "100"   # no Whisper to fall back to: Parakeet is tried even so
        self.assertEqual(stt.attempts("parakeet-v3", "auto"), [("cpu", self.exe, "parakeet-v3")])
        os.environ["SWARMBOX_TEST_PARAKEET"] = ""
        with self.assertRaises(stt.SttError) as c:   # nothing downloaded at all: the error names the model
            stt.transcribe(self.wav, "auto", "parakeet-v3")
        self.assertEqual(c.exception.code, "no_model")

    def test_the_free_memory_is_the_room_under_the_box_limit_when_that_is_less(self):
        os.environ.pop("SWARMBOX_TEST_FREE_MB")
        cg = os.path.join(self.tmp, "cgroup")
        os.makedirs(cg)
        os.environ["SWARMBOX_TEST_CGROUP"] = cg
        machine = parakeet.free_mb()
        self.assertGreater(machine, 0)
        for name, value in (("memory.max", "max"), ("memory.current", str(1 << 30))):
            with open(os.path.join(cg, name), "w") as f:
                f.write(value + "\n")
        self.assertAlmostEqual(parakeet.free_mb(), machine, delta=256, msg="no limit: the machine's figure")
        with open(os.path.join(cg, "memory.max"), "w") as f:
            f.write(str((1 << 30) + (1000 << 20)) + "\n")   # 1000 MB left under the limit
        self.assertEqual(parakeet.free_mb(), min(1000, machine))

    def test_two_recordings_at_once_run_parakeet_one_after_the_other(self):
        import threading
        os.environ["SWARMBOX_TEST_PARAKEET_SLEEP"] = "0.3"
        out = []
        ts = [threading.Thread(target=lambda: out.append(stt.transcribe(self.wav, "auto", "parakeet-v3"))) for _ in range(2)]
        for t in ts:
            t.start()
        for t in ts:
            t.join(20)
        self.assertEqual(out, ["Faz o commit e dá push."] * 2)
        with open(self.log + ".runs") as f:
            self.assertEqual(f.read().split(), ["start", "end", "start", "end"])

    def test_a_recording_gives_the_text_and_the_mean_token_probability_without_language_or_vocabulary(self):
        text, conf = stt.transcribe_with_confidence(self.wav, "pt", "parakeet-v3", vocabulary="SwarmBox, Podman", device="auto")
        self.assertEqual(text, "Faz o commit e dá push.")
        self.assertAlmostEqual(conf, round((1 + 2.718281828 ** -0.1 + 2.718281828 ** -0.2) / 3, 4), places=3)
        (args,) = self.argv()
        d = parakeet.folder(self.models)
        for part in ("--encoder=%s/encoder.int8.onnx" % d, "--model-type=nemo_transducer", "--num-threads=%d" % stt.cpu_threads()):
            self.assertIn(part, args)
        self.assertTrue(args.endswith(self.wav))
        self.assertNotIn("SwarmBox", args)
        self.assertEqual(stt.transcribe(self.wav, "auto", "parakeet-v3"), "Faz o commit e dá push.")

    def test_a_failed_run_or_an_answer_without_json_goes_to_whisper_and_no_text_is_no_speech(self):
        lines = []
        os.environ["SWARMBOX_TEST_PARAKEET_RC"] = "137"   # killed (out of memory)
        self.assertEqual(stt.transcribe(self.wav, "auto", "parakeet-v3", log=lines.append), "said to whisper")
        self.assertEqual(lines, ["the cpu recognizer failed (parakeet-v3, failed): trying the cpu (small)"])
        os.environ.pop("SWARMBOX_TEST_PARAKEET_RC")
        os.environ["SWARMBOX_TEST_PARAKEET_OUT"] = "Done!"
        self.assertEqual(stt.transcribe(self.wav, "auto", "parakeet-v3"), "said to whisper")
        os.unlink(os.path.join(self.models, "ggml-small.bin"))   # no Whisper behind it: Parakeet's own error
        with self.assertRaises(stt.SttError) as c:
            stt.transcribe(self.wav, "auto", "parakeet-v3")
        self.assertEqual((c.exception.code, c.exception.message), ("failed", "sherpa-onnx-offline gave no result"))
        os.environ["SWARMBOX_TEST_PARAKEET_OUT"] = answer("  ", [])
        with self.assertRaises(stt.SttError) as c:
            stt.transcribe_with_confidence(self.wav, "auto", "parakeet-v3")
        self.assertEqual(c.exception.code, "no_speech")

    def test_whisper_is_untouched_by_the_choice_of_another_model(self):
        self.assertEqual(stt.attempts("small", "cpu"), [("cpu", voice_support.WHISPER_FAKE, "small")])
        self.assertEqual(stt.transcribe(self.wav, "auto", "small"), "said to whisper")
        self.assertFalse(os.path.exists(self.log), "Parakeet was not started")


def tar_bz2(members):
    """bytes of a .tar.bz2 with (name, bytes or ('link', target)) members"""
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w:bz2") as tf:
        for name, body in members:
            info = tarfile.TarInfo(name)
            if isinstance(body, tuple):
                info.type, info.linkname = tarfile.SYMTYPE, body[1]
                tf.addfile(info)
            else:
                info.size = len(body)
                tf.addfile(info, io.BytesIO(body))
    return buf.getvalue()


class Fetch(Base):
    def setUp(self):
        super().setUp()
        os.environ.pop("SWARMBOX_TEST_PARAKEET")   # the real check of the install folder
        os.environ["SWARMBOX_TEST_ARCH"] = "x86_64"
        self.program = tar_bz2([("sherpa-onnx-v2/bin/sherpa-onnx-offline", b"#!/bin/sh\n"), ("sherpa-onnx-v2/bin/sherpa-onnx", b"x"),
                                ("sherpa-onnx-v2/lib/libonnxruntime.so", b"ort"), ("sherpa-onnx-v2/lib/deep/x.so", b"x"),
                                ("sherpa-onnx-v2/lib/evil.so", ("link", "/etc/passwd")), ("sherpa-onnx-v2/include/c-api.h", b"x"),
                                ("sherpa-onnx-v2/../../escape", b"x")])
        self.model = tar_bz2([("parakeet/%s" % f, f.encode()) for f in parakeet.MODEL_FILES] + [("parakeet/test_wavs/0.wav", b"x")])
        self.urls = []
        self.pin(self.program, self.model)

    def pin(self, program, model, program_size=None):
        for p in (mock.patch.dict(parakeet.PROGRAM, {"amd64": ("https://x/program", program_size or len(program),
                                                               hashlib.sha256(program).hexdigest())}),
                  mock.patch.object(parakeet, "MODEL", ("https://x/model", len(model), hashlib.sha256(model).hexdigest()))):
            p.start()
            self.addCleanup(p.stop)

    def opener(self, url, timeout):
        self.urls.append(url)
        return io.BytesIO({"https://x/program": self.program, "https://x/model": self.model}[url])

    def files(self):
        root = parakeet.folder(self.models)
        return sorted(os.path.relpath(os.path.join(d, f), root) for d, _, fs in os.walk(root) for f in fs)

    def test_fetch_keeps_only_the_program_its_libraries_and_the_model_and_is_then_installed(self):
        self.assertFalse(parakeet.installed(self.models))
        parakeet.fetch(self.models, opener=self.opener)
        self.assertEqual(self.files(), sorted(["bin/sherpa-onnx-offline", "lib/libonnxruntime.so"] + list(parakeet.MODEL_FILES)))
        self.assertTrue(os.access(parakeet.program(self.models), os.X_OK))
        self.assertTrue(parakeet.installed(self.models))
        self.assertFalse(os.path.exists(os.path.join(self.tmp, "escape")))
        self.assertEqual(sorted(os.listdir(self.models)), [".parakeet-v3.state", "ggml-small.bin", "parakeet-v3"], "no part file left")
        parakeet.fetch(self.models, opener=self.opener)
        self.assertEqual(self.urls, ["https://x/program", "https://x/model"], "a second fetch finds the work done")

    def test_a_wrong_checksum_or_a_larger_download_installs_nothing(self):
        self.model = self.model[:-1] + bytes([self.model[-1] ^ 1])   # the same size, another content
        with self.assertRaisesRegex(parakeet.ParakeetError, "checksum mismatch for the Parakeet model"):
            parakeet.fetch(self.models, opener=self.opener)
        self.assertFalse(os.path.exists(parakeet.folder(self.models)))
        self.assertEqual(sorted(os.listdir(self.models)), [".parakeet-v3.state", "ggml-small.bin"])
        self.pin(self.program, self.model, program_size=10)
        with self.assertRaisesRegex(parakeet.ParakeetError, "larger than expected"):
            parakeet.fetch(self.models, opener=self.opener)
        self.assertFalse(os.path.exists(parakeet.folder(self.models)))

    def test_other_machines_are_refused_before_any_download(self):
        os.environ["SWARMBOX_TEST_ARCH"] = "riscv64"
        with self.assertRaisesRegex(parakeet.ParakeetError, "x86-64 and arm64"):
            parakeet.fetch(self.models, opener=self.opener)
        self.assertEqual(self.urls, [])

    def test_the_service_fetches_it_in_the_background_by_default_not_for_whisper_and_not_again_soon_after_a_failure(self):
        lines = []
        self.assertIsNone(cli.parakeet_in_background(config.load({"SWARMBOX_VOICE_STT_MODEL": "auto"}), lines.append), "Whisper chosen")
        with mock.patch.object(parakeet, "fetch", side_effect=parakeet.ParakeetError("no network")):
            cli.parakeet_in_background(config.load({}), lines.append).join(10)   # no setting: Parakeet, the default
        self.assertEqual(lines, ["parakeet: not installed, Whisper is used: no network"])
        self.assertIsNone(cli.parakeet_in_background(config.load({"SWARMBOX_VOICE_STT_MODEL": "parakeet-v3"}), lines.append))
        real = parakeet.fetch
        with mock.patch.object(parakeet, "fetch", lambda folder, log=None: real(folder, opener=self.opener, log=log)):
            t = cli.parakeet_in_background(config.load({"SWARMBOX_VOICE_STT_MODEL": "parakeet-v3"}), lines.append, now=10 ** 12)
            t.join(10)   # long after the failure: tried again
        self.assertEqual(lines[-1], "parakeet: installed, the next recording uses it")
        self.assertTrue(parakeet.installed(self.models))
        self.assertFalse(parakeet.failed_recently(self.models, 10 ** 12 - 1), "the mark of the failure is gone")
        self.assertIsNone(cli.parakeet_in_background(config.load({"SWARMBOX_VOICE_STT_MODEL": "parakeet-v3"}), lines.append),
                          "installed: nothing to do")


class Commands(Base):
    def run_cli(self, *argv):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            rc = cli.main(list(argv))
        return rc, out.getvalue(), err.getvalue()

    def test_model_list_shows_parakeet_and_remove_deletes_only_it(self):
        os.environ["SWARMBOX_TEST_PARAKEET"] = ""
        rc, out, _ = self.run_cli("model", "list")
        self.assertEqual(rc, 0)
        self.assertRegex(out, r"parakeet-v3\s+\d+ MB  -")
        os.makedirs(os.path.join(parakeet.folder(self.models), "bin"))
        self.assertEqual(self.run_cli("model", "remove", "parakeet-v3")[0], 0)
        self.assertFalse(os.path.exists(parakeet.folder(self.models)))
        self.assertEqual(self.run_cli("model", "remove", "small")[0], 2)
        self.assertTrue(os.path.exists(os.path.join(self.models, "ggml-small.bin")))

    def test_the_self_test_of_a_parakeet_setting_checks_whisper_small_the_fallback(self):
        os.environ["SWARMBOX_VOICE_STT_MODEL"] = "parakeet-v3"
        self.assertEqual(self.run_cli("--self-test")[0], 0)
        os.unlink(os.path.join(self.models, "ggml-small.bin"))
        rc, _, err = self.run_cli("--self-test")
        self.assertEqual(rc, 1)
        self.assertIn("the model small is not downloaded", err)

    def test_parakeet_never_fetches_the_gpu_build_even_on_a_gpu_box(self):
        os.environ.update({"SWARMBOX_TEST_GPU_FREE_MB": "12000", "SWARMBOX_TEST_GPU_WHISPER": ""})   # a GPU, its part missing
        with mock.patch.object(gpu, "supported", lambda: True):
            self.assertTrue(cli.gpu_wanted(config.load({"SWARMBOX_VOICE_STT_MODEL": "auto"})), "Whisper chosen: its GPU part")
            self.assertFalse(cli.gpu_wanted(config.load({})), "the default is Parakeet")
            self.assertFalse(cli.gpu_wanted(config.load({"SWARMBOX_VOICE_STT_MODEL": "parakeet-v3"})))
            os.environ["SWARMBOX_VOICE_STT_MODEL"] = "parakeet-v3"
            self.assertEqual(self.run_cli("gpu", "install", "--if-present")[0], 0)

    def test_the_gpu_command_names_whisper_s_gpu_model_under_parakeet(self):
        os.environ.update({"SWARMBOX_TEST_GPU_FREE_MB": "12000", "SWARMBOX_TEST_GPU_WHISPER": ""})
        os.environ.pop("SWARMBOX_VOICE_STT_MODEL", None)   # the default: Parakeet
        rc, out, _ = self.run_cli("gpu", "status")
        self.assertEqual(rc, 0)
        self.assertIn("GPU model       %s (" % gpu.MODEL, out, "what Whisper would use there, never parakeet-v3")


if __name__ == "__main__":
    unittest.main()
