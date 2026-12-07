"""Engine backend contract for local-models (llama.cpp, and future engines such as Basalt).

Each backend encapsulates one inference engine and its model file format:
- detection & hardware requirements (`supported`)
- binary lifecycle (`info`, `server_bin`, `env`, `install`, `update`, `reset`, `remove`)
- model layout inspection (`inspect_layout`)
- memory projection & stderr diagnosis (`fitter`, `project`, `search`, `diagnose_stderr`)
- process launch specification (`spawn_spec`, returning argv, env, and optional cleanup callback for temp config files)

The shared service (`server.py`: lazy-load, NVML VRAM check, idle reaper, /admin/unload) and tuning harness (`tune.py`: NVML
monitoring, streaming warmup, OOM pruning/backoff, @tune progress) talk to engines through this interface.
"""


class EngineBackend:
    """Base contract every inference engine backend implements."""

    name = ""
    label = ""     # the engine's name in a sentence: "llama.cpp", "Basalt"
    formats = ()   # e.g. (".gguf",) or (".basalt",)

    def handles_file(self, path_or_name):
        low = (path_or_name or "").lower()
        return any(low.endswith(ext) for ext in self.formats)

    def supported(self, gpu_info=None):
        raise NotImplementedError

    def info(self, device):
        raise NotImplementedError

    def server_bin(self, device):
        raise NotImplementedError

    def env(self, device):
        raise NotImplementedError

    def install(self, device, log):
        raise NotImplementedError

    def update(self, device, log=lambda m: None, tag=None, progress_json=False):
        raise NotImplementedError

    def reset(self, device):
        raise NotImplementedError

    def remove(self, device):
        raise NotImplementedError

    def inspect_layout(self, f, file_size):
        raise NotImplementedError

    def diagnose_stderr(self, text):
        raise NotImplementedError

    def reads_images(self, path):
        """True when the model file at `path` can read images with this engine (its vision projector is there)."""
        return False

    def fitter(self, server_exe):
        return None

    def project(self, exe, path, pl, cache=None, strict=False):
        return None

    def search(self, exe, path, base, layout, budget, fixed_context=None, ubatches=None, cache=None, say=None, fixed_kv=None):
        return None

    def spawn_spec(self, pl, exe, path, port, alias):
        """Return {'argv': [...], 'env': {...}, 'cleanup': callable_or_None} to launch the backend server on 127.0.0.1:port."""
        raise NotImplementedError
