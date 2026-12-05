"""llama.cpp backend: GGUF models, llama-server, llama-fit-params, pinned Nix store paths + optional GitHub release updates."""
from .. import engine, gguf, plan, probe
from .base import EngineBackend


class LlamaCppBackend(EngineBackend):
    name = "llamacpp"
    label = "llama.cpp"
    formats = (".gguf",)

    def supported(self, gpu_info=None):
        return engine.swarmbox_gpu.supported()

    def info(self, device):
        return engine.info(device)

    def server_bin(self, device):
        return engine.server_bin(device)

    def env(self, device):
        return engine.env(device)

    def install(self, device, log):
        return engine.install(device, log)

    def update(self, device, log=lambda m: None, tag=None, progress_json=False):
        return engine.update(device, log=log, tag=tag, progress_json=progress_json)

    def reset(self, device):
        return engine.reset(device)

    def remove(self, device):
        return engine.remove(device)

    def inspect_layout(self, f, file_size):
        return gguf.read_layout(f, file_size)

    def diagnose_stderr(self, text):
        return probe.diagnose_stderr(text)

    def fitter(self, server_exe):
        return probe.fitter(server_exe)

    def project(self, exe, path, pl, cache=None, strict=False):
        return probe.project(exe, path, pl, cache=cache, strict=strict)

    def search(self, exe, path, base, layout, budget, fixed_context=None, ubatches=None, cache=None, say=None, fixed_kv=None):
        ubs = probe.UBATCHES if ubatches is None else ubatches
        return probe.search(exe, path, base, layout, budget, fixed_context=fixed_context, ubatches=ubs,
                            cache=cache, say=say, fixed_kv=fixed_kv)

    def spawn_spec(self, pl, exe, path, port, alias):
        device = pl.get("device") or "cpu"
        return {"argv": plan.argv(pl, exe, path, port, alias), "env": self.env(device), "cleanup": None}
