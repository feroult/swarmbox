"""Voice addon, the GPU: where a recording runs (stt.attempts), the fall back to the CPU, the threads, and the GPU part (gpu.py: the
pinned Nix store path, its install with a fake nix, the install the service starts in the background).

No GPU, no Nix, no network: the GPU is SWARMBOX_TEST_GPU_FREE_MB (free MB, or `none`), its whisper-cli a small script written per test
that records its argv and environment, the CPU one the fake of the other voice tests. Run with: python3 -W error tests/fast/test_voice_gpu.py
"""
import json
import os
import re
import shutil
import sys
import tempfile
import time
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import voice_support  # noqa: E402
from voice_support import wav_with  # noqa: E402

from swarmbox_voice import __main__ as cli  # noqa: E402
from swarmbox_voice import config, gpu, models, stt  # noqa: E402
from swarmbox_voice.server import HttpError, Service  # noqa: E402

GPU_FAKE = """#!/bin/sh
# a GPU whisper-cli: records its argv and LD_LIBRARY_PATH, then answers like the CPU fake (or fails when GPU_FAIL is set)
printf '%s\\n' "gpu $LD_LIBRARY_PATH $*" >> "$SWARMBOX_TEST_WHISPER_LOG.gpu"
[ -z "$SWARMBOX_TEST_GPU_FAIL" ] || { echo "out of memory" >&2; exit 2; }
exec "$SWARMBOX_TEST_WHISPER" "$@"
"""

ENV_KEYS = ("SWARMBOX_TEST_WHISPER", "SWARMBOX_TEST_MODELS", "SWARMBOX_TEST_WHISPER_LOG", "SWARMBOX_TEST_GPU_WHISPER",
            "SWARMBOX_TEST_GPU_FREE_MB", "SWARMBOX_TEST_GPU_FAIL", "SWARMBOX_TEST_GPU_NIX", "SWARMBOX_VOICE_STT_MODEL",
            "SWARMBOX_TEST_PARAKEET", "SWARMBOX_TEST_FREE_MB")
WHISPER = {"SWARMBOX_VOICE_STT_MODEL": "auto"}   # the GPU is Whisper's: Parakeet, the default, runs on the CPU only (test_voice_parakeet)


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-voice-gpu.")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        old = {k: os.environ.get(k) for k in ENV_KEYS}
        self.addCleanup(lambda: [os.environ.pop(k, None) if v is None else os.environ.__setitem__(k, v) for k, v in old.items()])
        for k in ENV_KEYS:
            os.environ.pop(k, None)
        self.log = os.path.join(self.tmp, "whisper.log")
        self.gpu_exe = os.path.join(self.tmp, "gpu-whisper-cli")
        with open(self.gpu_exe, "w") as f:
            f.write(GPU_FAKE)
        os.chmod(self.gpu_exe, 0o755)
        os.environ.update({"SWARMBOX_TEST_WHISPER": voice_support.WHISPER_FAKE, "SWARMBOX_TEST_MODELS": self.tmp,
                           "SWARMBOX_TEST_WHISPER_LOG": self.log, "SWARMBOX_TEST_GPU_WHISPER": self.gpu_exe,
                           "SWARMBOX_TEST_GPU_FREE_MB": "12000"}, **WHISPER)
        os.makedirs(os.path.join(self.tmp, "bin"))
        open(os.path.join(self.tmp, "bin", "swarmbox-voice"), "w").close()   # the test folder is an install (gpu.install checks)
        for name in ("small", "medium", gpu.MODEL):
            open(os.path.join(self.tmp, "ggml-%s.bin" % name), "w").close()
        for p in (mock.patch.object(gpu, "prefix", lambda: self.tmp),   # the GPU link and its marks live in the test folder
                  mock.patch.object(gpu, "supported", lambda: True)):   # an x86-64 machine (the macOS job runs on arm64)
            p.start()
            self.addCleanup(p.stop)

    def service(self, **env):
        self.logged = []
        return Service(config.load(dict(WHISPER, **{"SWARMBOX_VOICE_" + k.upper(): v for k, v in env.items()})), publish=lambda text: "sent",
                       log=self.logged.append)

    def calls(self, which):
        path = self.log + (".gpu" if which == "gpu" else "")
        if not os.path.exists(path):
            return []
        with open(path) as f:
            lines = f.read().splitlines()
        return lines if which == "gpu" else [json.loads(x) for x in lines]

    @staticmethod
    def arg(argv, flag):
        argv = argv.split() if isinstance(argv, str) else argv
        return argv[argv.index(flag) + 1]


class WhereARecordingRuns(Base):
    def test_on_a_gpu_box_the_default_is_parakeet_on_the_cpu_and_whisper_chosen_runs_on_the_gpu(self):
        os.environ.update({"SWARMBOX_TEST_PARAKEET": self.gpu_exe, "SWARMBOX_TEST_FREE_MB": "8000"})   # Parakeet downloaded, memory free
        default = config.load({})
        self.assertEqual(default.stt_model, "parakeet-v3")
        self.assertEqual([(w, m) for w, _, m in stt.attempts(default.stt_model, default.stt_device)], [("cpu", "parakeet-v3"), ("cpu", "small")])
        self.assertFalse(cli.gpu_wanted(default), "the GPU build is not fetched for the default")
        whisper = config.load(WHISPER)   # Settings › Voice › Recognizer › Whisper
        self.assertEqual([(w, m) for w, _, m in stt.attempts(whisper.stt_model, whisper.stt_device)], [("gpu", gpu.MODEL), ("cpu", "small")])
        self.assertEqual(stt.runs_now(default.stt_model, default.stt_device), ("cpu", "parakeet"), "what the page is told")
        self.assertEqual(stt.runs_now(whisper.stt_model, whisper.stt_device), ("gpu", "whisper"))

    def test_auto_with_a_free_gpu_runs_the_gpu_model_on_the_gpu_with_the_driver_libraries(self):
        self.assertEqual(self.service().transcribe(wav_with("roda os testes")), "roda os testes")
        [line] = self.calls("gpu")
        self.assertTrue(line.startswith("gpu %s " % gpu.DRIVER_LIB), line)
        self.assertTrue(self.arg(line, "-m").endswith("ggml-large-v3-turbo-q5_0.bin"))
        self.assertEqual(self.arg(line, "-t"), str(stt.GPU_THREADS))
        self.assertEqual(len(self.calls("cpu")), 1, "the CPU fake is what the GPU fake runs: once")

    def test_auto_goes_to_the_cpu_when_the_gpu_memory_is_taken_or_there_is_no_gpu(self):
        need = gpu.NEED_MB[gpu.MODEL]
        for free in (str(need - 1), "none"):
            os.environ["SWARMBOX_TEST_GPU_FREE_MB"] = free
            self.service().transcribe(wav_with("hello"))
        self.assertEqual(self.calls("gpu"), [])
        for argv in self.calls("cpu"):
            self.assertTrue(self.arg(argv, "-m").endswith("ggml-small.bin"))
            self.assertEqual(self.arg(argv, "-t"), str(stt.cpu_threads()))
        os.environ["SWARMBOX_TEST_GPU_FREE_MB"] = str(need)
        self.service().transcribe(wav_with("hello"))
        self.assertEqual(len(self.calls("gpu")), 1, "exactly the memory the model needs is enough")

    def test_auto_without_the_gpu_part_or_its_model_uses_the_cpu(self):
        os.environ["SWARMBOX_TEST_GPU_WHISPER"] = ""
        self.service().transcribe(wav_with("hello"))
        os.environ["SWARMBOX_TEST_GPU_WHISPER"] = self.gpu_exe
        os.unlink(os.path.join(self.tmp, "ggml-%s.bin" % gpu.MODEL))
        self.service().transcribe(wav_with("hello"))
        self.assertEqual(self.calls("gpu"), [])
        self.assertEqual(len(self.calls("cpu")), 2)

    def test_a_failing_gpu_run_is_done_again_on_the_cpu_under_auto_and_is_an_error_under_gpu(self):
        os.environ["SWARMBOX_TEST_GPU_FAIL"] = "1"
        self.assertEqual(self.service().transcribe(wav_with("hello")), "hello")
        self.assertEqual(len(self.calls("gpu")), 1)
        self.assertTrue(self.arg(self.calls("cpu")[0], "-m").endswith("ggml-small.bin"))
        self.assertTrue(any("gpu recognizer failed" in m for m in self.logged), self.logged)
        with self.assertRaises(HttpError) as cm:
            self.service(stt_device="gpu").transcribe(wav_with("hello"))
        self.assertEqual(cm.exception.code, "stt_failed")
        self.assertEqual(len(self.calls("cpu")), 1, "gpu has no CPU try")

    def test_gpu_without_the_gpu_part_is_a_502_and_cpu_never_touches_the_gpu(self):
        os.environ["SWARMBOX_TEST_GPU_WHISPER"] = ""
        with self.assertRaises(HttpError) as cm:
            self.service(stt_device="gpu").transcribe(wav_with("hello"))
        self.assertEqual((cm.exception.status, cm.exception.code), (502, "stt_no_gpu"))
        os.environ["SWARMBOX_TEST_GPU_WHISPER"] = self.gpu_exe
        self.service(stt_device="cpu").transcribe(wav_with("hello"))
        self.assertEqual(self.calls("gpu"), [])

    def test_an_explicit_model_is_the_model_of_both_places(self):
        self.service(stt_model="medium").transcribe(wav_with("hello"))
        os.environ["SWARMBOX_TEST_GPU_FREE_MB"] = "none"
        self.service(stt_model="medium").transcribe(wav_with("hello"))
        self.assertTrue(self.arg(self.calls("gpu")[0], "-m").endswith("ggml-medium.bin"))
        self.assertTrue(all(self.arg(a, "-m").endswith("ggml-medium.bin") for a in self.calls("cpu")))

    def test_the_preview_follows_the_same_choice(self):
        status, body = self.service().preview(wav_with("hello there friend"))
        self.assertEqual((status, body["text"]), (200, "hello there friend"))
        self.assertEqual(len(self.calls("gpu")), 1)

    def test_the_health_says_where_a_recording_would_run_now(self):
        self.assertEqual(self.service().health()["runs_on"], "gpu")
        os.environ["SWARMBOX_TEST_GPU_FREE_MB"] = "none"
        self.assertEqual(self.service().health()["runs_on"], "cpu", "a GPU without the memory free is the CPU")
        self.assertEqual(self.service(stt_device="cpu").health()["runs_on"], "cpu")
        os.environ["SWARMBOX_TEST_GPU_WHISPER"] = ""
        self.assertEqual(self.service(stt_device="gpu").health()["runs_on"], "", "gpu without its part cannot run")

    def test_the_cpu_threads_are_half_the_cpus_at_least_one_at_most_eight(self):
        for cpus, want in ((1, 1), (2, 1), (6, 3), (16, 8), (32, 8), (128, 8)):
            with mock.patch.object(os, "sched_getaffinity", lambda _pid, n=cpus: set(range(n)), create=True):
                self.assertEqual(stt.cpu_threads(), want, cpus)


class GpuPart(Base):
    def fake_nix(self, ok=True):
        path = os.path.join(self.tmp, "nix")
        with open(path, "w") as f:
            f.write('#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s/nix.log"\n' % self.tmp)
            if ok:   # makes the out-link like nix does: a link to a folder with bin/whisper-cli
                f.write('mkdir -p "%s/store/bin" && cp "%s" "%s/store/bin/whisper-cli" && ln -sfn "%s/store" "$3"\n'
                        % (self.tmp, self.gpu_exe, self.tmp, self.tmp))
            f.write("exit %d\n" % (0 if ok else 1))
        os.chmod(path, 0o755)
        os.environ["SWARMBOX_TEST_GPU_NIX"] = path
        os.environ.pop("SWARMBOX_TEST_GPU_WHISPER")
        os.unlink(os.path.join(self.tmp, "ggml-%s.bin" % gpu.MODEL))

    def nix_calls(self):
        with open(os.path.join(self.tmp, "nix.log")) as f:
            return f.read().splitlines()

    def test_the_store_path_is_the_whisper_version_of_the_addon_and_the_key_is_pinned(self):
        with open(os.path.join(voice_support.VOICE, "addon.conf")) as f:
            version = re.search(r"(?m)^VERSION=(\S+)$", f.read()).group(1)
        self.assertRegex(gpu.STORE_PATH, r"^/nix/store/[0-9a-z]{32}-whisper-cpp-%s$" % re.escape(version))
        self.assertRegex(gpu.PUBLIC_KEY, r"^cache\.nixos-cuda\.org:[A-Za-z0-9+/]{43}=$")
        self.assertIn(gpu.MODEL, models.MODELS)
        self.assertEqual(stt.model_for("auto", "gpu"), gpu.MODEL)
        self.assertEqual(stt.model_for("auto", "cpu"), "small")

    def test_install_realises_the_pinned_path_from_the_cache_only_with_its_gc_root_in_the_install(self):
        self.fake_nix()
        fetched = []
        with mock.patch.object(models, "fetch", lambda name, folder: fetched.append(name)):
            gpu.install(lambda m: None, self.tmp)
        [call] = self.nix_calls()
        self.assertEqual(call.split()[:4], ["build", "--out-link", gpu.link(), gpu.STORE_PATH])
        self.assertIn("--extra-substituters %s --extra-trusted-public-keys %s --max-jobs 0" % (gpu.SUBSTITUTER, gpu.PUBLIC_KEY), call)
        self.assertEqual(gpu.link(), os.path.join(self.tmp, "gpu", "whisper-cpp"))
        self.assertEqual(gpu.whisper_bin(), os.path.join(gpu.link(), "bin", "whisper-cli"))
        self.assertEqual(fetched, [gpu.MODEL])
        open(os.path.join(self.tmp, "ggml-%s.bin" % gpu.MODEL), "w").close()
        gpu.install(lambda m: None, self.tmp)
        self.assertEqual(len(self.nix_calls()), 1, "installed: the second call downloads nothing")
        self.assertTrue(gpu.remove())
        self.assertIsNone(gpu.whisper_bin())
        self.assertFalse(gpu.remove())

    def test_install_refuses_outside_an_install_or_without_a_gpu_and_reports_a_failed_download(self):
        self.fake_nix(ok=False)
        os.unlink(os.path.join(self.tmp, "bin", "swarmbox-voice"))
        with self.assertRaisesRegex(gpu.GpuError, "is not an install of the voice addon"):
            gpu.install(lambda m: None, self.tmp)
        open(os.path.join(self.tmp, "bin", "swarmbox-voice"), "w").close()
        os.environ["SWARMBOX_TEST_GPU_FREE_MB"] = "none"
        with self.assertRaisesRegex(gpu.GpuError, "no NVIDIA GPU"):
            gpu.install(lambda m: None, self.tmp)
        self.assertFalse(os.path.exists(os.path.join(self.tmp, "nix.log")))
        os.environ["SWARMBOX_TEST_GPU_FREE_MB"] = "8000"
        with self.assertRaisesRegex(gpu.GpuError, "download of the GPU build failed"):
            gpu.install(lambda m: None, self.tmp)

    def test_the_service_installs_in_the_background_once_and_not_again_soon_after_a_failure(self):
        self.fake_nix(ok=False)
        cfg = config.load(WHISPER)
        logged = []
        t = cli.gpu_in_background(cfg, logged.append)
        t.join(10)
        self.assertTrue(any("not installed, the CPU is used" in m for m in logged), logged)
        self.assertIsNone(cli.gpu_in_background(cfg, logged.append), "a failure is not tried again at once")
        again = cli.gpu_in_background(cfg, logged.append, now=time.time() + gpu.RETRY_AFTER + 1)
        self.assertIsNotNone(again, "tried again after RETRY_AFTER")
        again.join(10)
        self.assertIsNone(cli.gpu_in_background(config.load(dict(WHISPER, SWARMBOX_VOICE_STT_DEVICE="cpu")), logged.append, now=time.time() + 10 ** 6))
        os.environ["SWARMBOX_TEST_GPU_FREE_MB"] = "none"
        self.assertIsNone(cli.gpu_in_background(cfg, logged.append, now=time.time() + 10 ** 6), "no GPU: nothing to fetch")

    def test_the_gpu_command_installs_when_present_and_says_where_a_recording_runs(self):
        self.fake_nix()
        os.environ["SWARMBOX_TEST_GPU_FREE_MB"] = "none"
        self.assertEqual(cli.main(["gpu", "install", "--if-present"]), 0)
        self.assertFalse(os.path.exists(os.path.join(self.tmp, "nix.log")), "--if-present without a GPU does nothing")
        os.environ["SWARMBOX_TEST_GPU_FREE_MB"] = "9000"
        with mock.patch.object(models, "fetch", lambda name, folder: open(os.path.join(folder, "ggml-%s.bin" % name), "w").close()):
            self.assertEqual(cli.main(["gpu", "install"]), 0)
        with mock.patch("sys.stdout") as out:
            self.assertEqual(cli.main(["gpu", "status"]), 0)
        text = "".join(c.args[0] for c in out.write.call_args_list)
        self.assertIn("NVIDIA, 9000 MB free", text)
        self.assertIn("now a recording gpu (large-v3-turbo-q5_0) then cpu (small)", text)


if __name__ == "__main__":
    unittest.main()
