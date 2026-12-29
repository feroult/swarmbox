"""swarmbox_voice: the library of the `voice` addon (stdlib only, Python 3.9+): speech in, text out (contracts/voice-v1, docs/voice.md).

    stt.transcribe / stt.SttError / stt.check_wav          the ONE recognizer function (Parakeet, whisper.cpp)
    server.Service / server.make_server                    voice-v1 on a unix socket
    models.fetch / models.MODELS                           pinned multilingual Whisper models
    config.load / config.Config / config.ConfigError

Who asked gets the text and decides what it is for. Nothing here uses the network, a model or a microphone by itself.
"""

__all__ = ["config", "models", "server", "stt"]
