"""voice-v1 (contracts/voice-v1): audio in, text out. Stdlib only, on a unix socket that only the box's own user opens; the gateway of the box brings it
what comes from a page or a device.

  GET  /v1                    what this box does with speech
  POST /v1/transcriptions     body: WAV, 16 kHz, mono, 16 bits (Content-Type audio/wav) -> {"text", "confidence"}

The text goes back to who asked and nowhere else: it is not logged, and an error never has it. The audio is not kept: it lives in a private temporary
folder while the recognizer runs.
"""
import json
import os
import socketserver
import sys
import tempfile
import threading
import time
import unicodedata
from http.server import BaseHTTPRequestHandler

from . import config as vconfig
from . import stt

VERSION = "1.0"
MAX_TEXT = 20000          # characters of one transcript; a longer one is cut
MAX_PARALLEL = 2          # recognizer processes at a time: each one loads the model (some 0.5 GB for small, 3 GB for large, in RAM or GPU memory), so a burst of recordings must wait its turn
QUEUE_WAIT = 25.0         # seconds a recording waits for a free place before the answer is "busy"
AUDIO_TYPES = ("audio/wav", "audio/x-wav", "audio/wave")
# error of the recognizer -> (HTTP status, code, message, whether the same recording may work later). The message is fixed: the recognizer's own could hold words of
# the recording.
ERRORS = {"busy": (503, "busy", "the speech recognizer is busy", True), "bad_audio": (400, "bad_audio", "the audio could not be read: WAV, 16 kHz, mono, 16 bits", False),
          "too_large": (413, "too_big", "the recording is too long", False), "no_whisper": (502, "no_recognizer", "the speech recognizer is not installed", False),
          "no_model": (502, "no_model", "the model of the speech recognizer is missing", False), "no_gpu": (502, "no_recognizer", "the speech recognizer of the GPU is not installed", False),
          "timeout": (504, "too_slow", "the speech recognizer took too long", True), "failed": (502, "failed", "the speech recognizer failed", True)}


class HttpError(Exception):
    def __init__(self, status, code, message, retryable=False):
        Exception.__init__(self, message)
        self.status, self.code, self.message, self.retryable = status, code, message, retryable


def clean(text):
    """One line, without the invisible characters (zero width, direction marks) that a transcript often has."""
    text = "".join(" " if unicodedata.category(c) == "Cc" else c for c in str(text or "") if unicodedata.category(c) != "Cf")
    return " ".join(text.split())[:MAX_TEXT]


class Service:
    """The logic, without HTTP. `recognize`: (path, language, model, vocabulary) -> (text, confidence), for a test."""

    def __init__(self, cfg=None, recognize=None, log=None):
        self.cfg = cfg or vconfig.load(os.environ)
        self.log = log or (lambda text: print("swarmbox-voice: " + text, file=sys.stderr, flush=True))
        self.recognize = recognize or (lambda *a: stt.transcribe_with_confidence(*a, device=self.cfg.stt_device, log=self.log))
        self.places = threading.BoundedSemaphore(MAX_PARALLEL)

    def hello(self):
        where, recognizer = stt.runs_now(self.cfg.stt_model, self.cfg.stt_device)
        return {"api": "voice-v1", "version": VERSION, "draft": True, "ready": bool(where), "recognizer": recognizer or None, "runs_on": where or None,
                "language": self.cfg.language, "vocabulary": self.cfg.stt_vocabulary, "max_seconds": stt.MAX_WAV_BYTES // 32000,
                "now": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())}

    def transcribe(self, wav):
        try:
            stt.check_wav(wav)
            stt.check_speech(wav)
            if not self.places.acquire(timeout=QUEUE_WAIT):
                raise stt.SttError("busy", "no free place")
            try:
                with tempfile.TemporaryDirectory(prefix="swarmbox-voice-") as folder:
                    path = os.path.join(folder, "audio.wav")
                    with open(os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "wb") as f:
                        f.write(wav)
                    text, confidence = self.recognize(path, self.cfg.language, self.cfg.stt_model, self.cfg.stt_vocabulary)
            finally:
                self.places.release()
        except stt.SttError as e:
            if e.code == "no_speech":
                return {"text": "", "confidence": None}
            self.log("a recording was not transcribed (%s)" % e.code)
            raise HttpError(*ERRORS.get(e.code, ERRORS["failed"])) from None
        text = clean(text)
        return {"text": text, "confidence": None if confidence is None or not text else round(max(0.0, min(1.0, float(confidence))), 4)}


def make_handler(service):
    class Handler(BaseHTTPRequestHandler):
        server_version = "swarmbox-voice"
        sys_version = ""
        protocol_version = "HTTP/1.0"   # one request per connection

        def log_message(self, fmt, *args):
            pass

        def address_string(self):   # a unix socket has none
            return "box"

        def _send(self, status, obj):
            body = json.dumps(obj).encode("utf-8")
            self.send_response(status)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            self.wfile.write(body)

        def _wav(self):
            if (self.headers.get("Content-Type") or "").split(";")[0].strip().lower() not in AUDIO_TYPES:
                raise HttpError(415, "bad_audio", "the body is audio/wav")
            try:
                length = int(self.headers.get("Content-Length", ""))
            except ValueError:
                raise HttpError(411, "bad_request", "Content-Length is required") from None
            if length < 0 or length > stt.MAX_WAV_BYTES:
                raise HttpError(*ERRORS["too_large"])
            data = self.rfile.read(length)
            if len(data) != length:
                raise HttpError(400, "bad_request", "the body is not whole")
            return data

        def _handle(self):
            try:
                call = "%s %s" % (self.command, self.path.split("?")[0])
                if call == "GET /v1":
                    self._send(200, service.hello())
                elif call == "POST /v1/transcriptions":
                    self._send(200, service.transcribe(self._wav()))
                else:
                    raise HttpError(404, "not_found", "no such address")
            except HttpError as e:
                self._send(e.status, {"error": {"code": e.code, "message": e.message, "retryable": e.retryable, "request_id": None}})
            except (BrokenPipeError, ConnectionResetError):
                pass
            except Exception as e:   # its text could hold words of the recording: only its kind is told
                service.log("internal error: %s" % type(e).__name__)
                self._send(500, {"error": {"code": "internal", "message": "internal error", "retryable": False, "request_id": None}})

        do_GET = do_POST = do_PUT = do_PATCH = do_DELETE = _handle

    return Handler


class _Server(socketserver.ThreadingMixIn, socketserver.UnixStreamServer):
    daemon_threads = True
    request_queue_size = 32

    def handle_error(self, request, client_address):
        """Who gives up while the recognizer runs leaves a broken connection: that is not an error worth a traceback."""
        if not isinstance(sys.exc_info()[1], (BrokenPipeError, ConnectionResetError)):
            super().handle_error(request, client_address)


def make_server(service, path):
    """A bound (not yet serving) server on the unix socket `path`, in the place of one a dead service left."""
    os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
    old = os.umask(0o177)
    try:
        if os.path.exists(path):
            os.unlink(path)
        return _Server(path, make_handler(service))
    finally:
        os.umask(old)
