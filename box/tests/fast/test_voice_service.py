"""Voice addon, the service: voice-v1 (contracts/voice-v1), audio in and text out, on its unix socket. Every answer is checked against the contract.

The recognizer is a fake whisper-cli (tests/support/fixtures/voice/whisper-fake: no model, no network, no microphone).
Run with: python3 -W error tests/fast/test_voice_service.py
"""
import http.client
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import voice_support  # noqa: E402
from contract import errors  # noqa: E402
from voice_support import wav_samples, wav_with  # noqa: E402

from swarmbox_voice import config, server, stt  # noqa: E402
from swarmbox_voice.server import HttpError, Service  # noqa: E402

SECRET = "the secret transcript 8d1f"
SHAPES = {"GET /v1": "hello", "POST /v1/transcriptions": "transcription"}


def ask(path, method, where, body=None, headers=None):
    """(status, what it says) of a call at the socket, in the shape of the contract."""
    c = http.client.HTTPConnection("box", timeout=10)
    c.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    c.sock.connect(path)
    try:
        try:
            c.request(method, where, body=body, headers=headers or {})
        except BrokenPipeError:      # a refusal is said before the whole body is taken: what it says is there to read
            pass
        r = c.getresponse()
        o = json.loads(r.read())
        wrong = errors(SHAPES["%s %s" % (method, where)] if r.status == 200 else "error", o, "voice-v1")
        assert not wrong, (wrong, o)
        return r.status, o
    finally:
        c.close()


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="sbvo.")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.log = os.path.join(self.tmp, "whisper.log")
        mine = {"SWARMBOX_TEST_WHISPER": voice_support.WHISPER_FAKE, "SWARMBOX_TEST_MODELS": self.tmp, "SWARMBOX_TEST_WHISPER_LOG": self.log}
        old = {k: os.environ.get(k) for k in mine}
        os.environ.update(mine)
        self.addCleanup(lambda: [os.environ.pop(k, None) if v is None else os.environ.__setitem__(k, v) for k, v in old.items()])
        for name in ("small", "medium"):
            open(os.path.join(self.tmp, "ggml-%s.bin" % name), "w").close()

    def service(self, env=None):
        self.logged = []
        return Service(config.load({"SWARMBOX_VOICE_STT_MODEL": "auto", **(env or {})}), log=self.logged.append)   # Whisper: Parakeet has its own tests

    def whisper_calls(self):
        with open(self.log) as f:
            return [json.loads(x) for x in f.read().splitlines()]


class Words(Base):
    def test_what_was_said_comes_back_and_is_written_nowhere(self):
        svc = self.service()
        self.assertEqual(svc.transcribe(wav_with(SECRET))["text"], SECRET)
        self.assertNotIn(SECRET, "".join(self.logged))

    def test_a_recording_with_no_sound_never_reaches_the_recognizer(self):
        """found with the real Whisper small: a second of digital silence came back as the word 'you', a little noise as '[MUSICA DE FUNDO]' or
        '(water running)', and each of them went to the Sysop"""
        import math
        import random
        random.seed(7)
        quiet = {"silence": [0] * 32000, "noise of a muted microphone": [int(random.gauss(0, 30)) for _ in range(1000)] * 32,
                 "a very quiet hum": [int(60 * math.sin(2 * math.pi * 100 * i / 16000)) for i in range(160)] * 200}
        for name, samples in quiet.items():
            self.assertEqual(self.service().transcribe(wav_samples(samples)), {"text": "", "confidence": None}, name)
        self.assertFalse(os.path.exists(self.log), "the recognizer was not asked (the fake writes its log when it runs)")

    def test_nobody_spoke_is_an_empty_text(self):
        for said in ("SILENCE", "\u200b \u200f\u2060  "):
            self.assertEqual(self.service().transcribe(wav_with(said)), {"text": "", "confidence": None}, repr(said))

    def test_the_text_is_one_clean_line_with_an_end(self):
        self.assertEqual(server.clean("  run\u200b the\ttests \n now\x00 "), "run the tests now")
        self.assertEqual(len(server.clean("x" * (server.MAX_TEXT + 500))), server.MAX_TEXT)

    def test_a_note_of_the_recognizer_about_a_sound_is_not_a_transcript(self):
        for note in ("[BLANK_AUDIO]", "[MÚSICA DE FUNDO]", "[Som de fio]", "(water running)", "(música)", "[MUSIC] [NOISE]", " [Silêncio] "):
            self.assertEqual(stt.clean(note), "", note)
        self.assertEqual(stt.clean("rode os testes [MUSIC]"), "rode os testes")
        self.assertEqual(stt.clean("run the tests (now)"), "run the tests", "a short parenthesized note goes too: speech has no brackets")
        self.assertEqual(stt.clean("a" * 70 + " " + "[" + "x" * 70 + "]"), "a" * 70 + " [" + "x" * 70 + "]", "only short notes")

    def test_the_loudness_of_speech_is_far_above_the_gate_and_a_short_click_is_judged_whole(self):
        import math
        speech = [int(2500 * math.sin(2 * math.pi * 180 * i / 16000) * (1 + math.sin(i / 900.0)) / 2) for i in range(48000)]
        self.assertGreater(stt.loudest(wav_samples(speech)), 5 * stt.MIN_RMS)
        stt.check_speech(wav_samples(speech))
        self.assertGreater(stt.loudest(wav_samples([0] * 40000 + speech[:1600])), stt.MIN_RMS, "a word after a long silence counts: the loudest 100 ms")
        self.assertGreater(stt.loudest(wav_samples([20000] * 40)), stt.MIN_RMS, "shorter than 100 ms: the whole clip")
        with self.assertRaises(stt.SttError) as c:
            stt.check_speech(wav_samples([0] * 16000))
        self.assertEqual(c.exception.code, "no_speech")

    def test_loudest_gives_the_same_answer_as_the_prefix_sum_and_keeps_no_list_of_samples(self):
        import math
        import random
        import tracemalloc
        random.seed(3)
        for n in (10, 799, 800, 1599, 1600, 1601, 2401, 48123):
            samples = [int(random.gauss(0, 3000)) for _ in range(n)]
            win = min(1600, n)
            sq = [x * x for x in samples]
            want = math.sqrt(max(sum(sq[i:i + win]) for i in range(0, n - win + 1, 800)) / win)
            self.assertAlmostEqual(stt.loudest(wav_samples(samples)), want, places=6, msg=n)
        import struct
        chunk = [int(random.gauss(0, 3000)) for _ in range(2000)]
        data = struct.pack("<%dh" % len(chunk), *chunk) * 50   # 100,000 samples, 200 KB (tracemalloc makes each sample slow)
        fmt = struct.pack("<HHIIHH", 1, 1, 16000, 32000, 2, 16)
        big = b"RIFF" + struct.pack("<I", 36 + len(data)) + b"WAVEfmt " + struct.pack("<I", 16) + fmt + b"data" + struct.pack("<I", len(data)) + data
        tracemalloc.start()
        stt.loudest(big)
        peak = tracemalloc.get_traced_memory()[1]
        tracemalloc.stop()
        self.assertLess(peak, 100_000, "a list of 100,000 ints would be 800 KB or more, a copy of the samples 200 KB (peak %d)" % peak)


class Recognizer(Base):
    def test_language_model_and_vocabulary_reach_whisper(self):
        self.service().transcribe(wav_with("hello"))
        svc = self.service({"SWARMBOX_VOICE_LANGUAGE": "pt", "SWARMBOX_VOICE_STT_MODEL": "medium", "SWARMBOX_VOICE_STT_VOCABULARY": "kubectl, Podman"})
        self.assertEqual(svc.transcribe(wav_with("rode os testes"))["text"], "rode os testes")
        first, second = self.whisper_calls()
        said = lambda argv, flag: argv[argv.index(flag) + 1]  # noqa: E731
        self.assertEqual((said(first, "-l"), "--prompt" in first, said(first, "-m")), ("auto", False, os.path.join(self.tmp, "ggml-small.bin")))
        self.assertEqual((said(second, "-l"), said(second, "--prompt"), said(second, "-m")), ("pt", "kubectl, Podman", os.path.join(self.tmp, "ggml-medium.bin")))

    def test_the_audio_is_gone_after_the_call(self):
        self.service().transcribe(wav_with("hello"))
        wav = self.whisper_calls()[0][self.whisper_calls()[0].index("-f") + 1]
        self.assertFalse(os.path.exists(os.path.dirname(wav)))

    def test_a_failure_has_a_code_and_fixed_words(self):
        cases = [(b"not a wav at all, just text" * 3, 400, "bad_audio"), (wav_with("FAIL " + SECRET), 502, "failed")]
        for wav, status, code in cases:
            svc = self.service()
            with self.assertRaises(HttpError) as cm:
                svc.transcribe(wav)
            self.assertEqual((cm.exception.status, cm.exception.code), (status, code))
            self.assertNotIn(SECRET, cm.exception.message + "".join(self.logged))
        os.unlink(os.path.join(self.tmp, "ggml-small.bin"))
        with self.assertRaises(HttpError) as cm:
            self.service().transcribe(wav_with("hello"))
        self.assertEqual(cm.exception.code, "no_model")

    def test_wrong_audio_formats_are_refused_before_whisper(self):
        import struct
        good = bytearray(wav_with("hello"))
        for offset, packed in ((22, struct.pack("<H", 2)), (24, struct.pack("<I", 44100)), (34, struct.pack("<H", 8))):
            bad = bytearray(good)
            bad[offset:offset + len(packed)] = packed
            with self.assertRaises(stt.SttError):
                stt.check_wav(bytes(bad))
        with self.assertRaises(stt.SttError):
            stt.check_wav(bytes(good[:44]))   # no samples
        self.assertFalse(os.path.exists(self.log), "whisper was never started")

    def test_en_models_are_never_used(self):
        for bad in ("small.en", "../small", "Small", ""):
            with self.assertRaises(stt.SttError):
                stt.model_path(bad)

    def test_stt_transcribe_with_confidence_reads_whisper_json_probs(self):
        fake_whisper = os.path.join(self.tmp, "whisper-json")
        with open(fake_whisper, "w", encoding="utf-8") as f:
            f.write(
                "#!/usr/bin/env python3\n"
                "import json, sys\n"
                "of = sys.argv[sys.argv.index('-of') + 1]\n"
                "with open(of + '.json', 'w') as out:\n"
                "    json.dump({'transcription': [{'tokens': [{'text': 'hello', 'p': 0.9}, {'text': 'world', 'p': 0.7}, {'text': '[_BEG_]', 'p': 1.0}]}]}, out)\n"
                "print('hello world')\n"
            )
        os.chmod(fake_whisper, 0o755)
        wav_path = os.path.join(self.tmp, "clip.wav")
        with open(wav_path, "wb") as f:
            f.write(wav_samples([1000] * 1600))
        text, conf = stt.transcribe_with_confidence(wav_path, "en", "small", binary=fake_whisper, models=self.tmp)
        self.assertEqual(text, "hello world")
        self.assertAlmostEqual(conf, 0.8, places=4)


class AtItsSocket(Base):
    def start(self, svc):
        path = os.path.join(self.tmp, "voice", "voice.sock")
        httpd = server.make_server(svc, path)
        thread = threading.Thread(target=httpd.serve_forever, kwargs={"poll_interval": 0.01}, daemon=True)
        thread.start()
        self.addCleanup(lambda: (httpd.shutdown(), httpd.server_close(), thread.join(5)))
        return path

    def test_it_says_what_it_does_and_turns_audio_into_text(self):
        path = self.start(self.service({"SWARMBOX_VOICE_LANGUAGE": "pt", "SWARMBOX_VOICE_STT_VOCABULARY": "herdr"}))
        self.assertEqual(os.stat(path).st_mode & 0o777, 0o600)
        _, o = ask(path, "GET", "/v1")
        self.assertEqual((o["ready"], o["recognizer"], o["runs_on"], o["language"], o["vocabulary"], o["max_seconds"]), (True, "whisper", "cpu", "pt", "herdr", 262))
        status, o = ask(path, "POST", "/v1/transcriptions", wav_with("hello there"), {"Content-Type": "audio/wav"})
        self.assertEqual((status, o["text"]), (200, "hello there"))

    def test_what_it_does_not_take_is_refused(self):
        path = self.start(self.service())
        wav = {"Content-Type": "audio/wav"}
        for want, call in (((404, "not_found"), ("GET", "/v1/other")), ((404, "not_found"), ("GET", "/v1/transcriptions")), ((404, "not_found"), ("POST", "/v1", b"x", wav)),
                           ((415, "bad_audio"), ("POST", "/v1/transcriptions", b"{}", {"Content-Type": "application/json"})),
                           ((413, "too_big"), ("POST", "/v1/transcriptions", None, {**wav, "Content-Length": str(stt.MAX_WAV_BYTES + 1)})),
                           ((400, "bad_audio"), ("POST", "/v1/transcriptions", b"RIFF", wav))):
            status, o = ask(path, *call)
            self.assertEqual((status, o["error"]["code"]), want, call[:2])

    def test_an_internal_error_tells_its_kind_and_nothing_else(self):
        svc = self.service()

        def broken(*_):
            raise RuntimeError(SECRET)
        svc.recognize = broken
        status, o = ask(self.start(svc), "POST", "/v1/transcriptions", wav_with("x"), {"Content-Type": "audio/wav"})
        self.assertEqual((status, o["error"]["code"]), (500, "internal"))
        self.assertNotIn(SECRET, json.dumps(o) + "".join(self.logged))

    def test_without_its_model_it_says_that_it_is_not_ready(self):
        svc = self.service({"SWARMBOX_VOICE_STT_DEVICE": "gpu"})
        _, o = ask(self.start(svc), "GET", "/v1")
        self.assertEqual((o["ready"], o["runs_on"]), (False, None))


class Serve(unittest.TestCase):
    """`swarmbox-voice serve`, the real command."""

    def start(self, tmp, **env):
        path = os.path.join(tmp, "v.sock")
        env = {"PATH": os.environ["PATH"], "HOME": tmp, "PYTHONPATH": os.path.join(voice_support.VOICE, "lib"), **voice_support.NO_DOWNLOADS, **env}
        p = subprocess.Popen([sys.executable, "-B", "-m", "swarmbox_voice", "serve", "--socket", path], env=env, stderr=subprocess.PIPE, text=True)
        self.addCleanup(lambda: (p.kill(), p.wait(), p.stderr.close()))
        self.assertIn("listening on", p.stderr.readline())   # printed after the handler is in place
        return p, path

    def test_sigterm_while_requests_pour_in_stops_it_at_once_with_status_0(self):
        """The handler used to raise KeyboardInterrupt wherever the main thread was: inside Thread.start() it became "release unlocked lock", socketserver
        logged it and served on with SIGTERM already ignored. The race is too narrow to hit on demand: test_voice_soak TwoSigterms pins that the
        handler never raises; this is the real command under load."""
        tmp = tempfile.mkdtemp(prefix="sbvo.")
        self.addCleanup(shutil.rmtree, tmp, True)
        p, path = self.start(tmp)
        stop = threading.Event()

        def pound():
            while not stop.is_set():
                try:
                    with socket.socket(socket.AF_UNIX) as s:
                        s.connect(path)
                except OSError:
                    pass
        threads = [threading.Thread(target=pound, daemon=True) for _ in range(4)]
        for t in threads:
            t.start()
        time.sleep(0.02)   # the main thread of the service is busy accepting and starting a thread per connection
        p.terminate()
        try:
            rc = p.wait(timeout=2)
        finally:
            stop.set()
            for t in threads:
                t.join()
        self.assertEqual(rc, 0)
        self.assertNotIn("Traceback", p.stderr.read())
        self.assertFalse(os.path.exists(path))

    def test_it_ends_when_the_addon_is_removed_and_takes_the_place_of_a_dead_one(self):
        tmp = tempfile.mkdtemp(prefix="sbvo.")
        self.addCleanup(shutil.rmtree, tmp, True)
        lib = os.path.join(tmp, "lib")
        shutil.copytree(os.path.join(voice_support.VOICE, "lib"), lib)
        lib_path = lib + os.pathsep + os.path.join(voice_support.ROOT, "container", "scripts")     # its neighbours of the image
        p, path = self.start(tmp, PYTHONPATH=lib_path)
        p.kill()
        p.wait()
        self.assertTrue(os.path.exists(path))
        p, path = self.start(tmp, PYTHONPATH=lib_path, SWARMBOX_TEST_VOICE_LOOK_S="0.02")
        self.assertEqual(ask(path, "GET", "/v1")[0], 200)
        shutil.rmtree(lib)
        self.assertEqual(p.wait(timeout=5), 0)


if __name__ == "__main__":
    unittest.main()
