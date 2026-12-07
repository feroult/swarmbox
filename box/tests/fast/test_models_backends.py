"""local-models engine backends (backends/: llama.cpp for GGUF, Basalt for .basalt packs) and the service's Unload (POST /admin/unload).

Which backend a model gets (by its format, an unknown one is a clear error), Basalt's status (not installed, installed with the tag of its
release.json, an unsupported GPU), when Basalt is supported (compute capability 12.0 and newer, faked with SWARMBOX_TEST_GPU_COMPUTE_CAP),
an install that refuses an archive whose SHA-256 is not the release's and leaves nothing behind (the release is a local file:// asset:
no network), remove; and Unload with a model loaded and with none. A Basalt update that works, its refusal below 12.0, and llama.cpp's
pinned vs GitHub release status are in test_models_plan.py (EngineUpdate), through the CLI.

Run with: python3 -W error tests/fast/test_models_backends.py
"""
import hashlib
import http.client
import io
import json
import os
import shutil
import struct
import sys
import tarfile
import tempfile
import threading
import unittest
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import models_support  # noqa: E402

from swarmbox_models import backends, catalogue, config, engine, placement, server  # noqa: E402

ENV_KEYS = ("SWARMBOX_TEST_GPU_FREE_MB", "SWARMBOX_TEST_GPU_COMPUTE_CAP", "SWARMBOX_TEST_ARCH", "SWARMBOX_TEST_LLAMA_SERVER",
            "SWARMBOX_TEST_BASALT_BIN", "SWARMBOX_TEST_BASALT_SKIP_VENV", "SWARMBOX_TEST_MODELS_PREFIX", "FAKE_LLAMA_LOG")


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-backends.")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        old = {k: os.environ.get(k) for k in ENV_KEYS}
        self.addCleanup(lambda: [os.environ.pop(k, None) if v is None else os.environ.__setitem__(k, v) for k, v in old.items()])
        for k in ENV_KEYS:
            os.environ.pop(k, None)
        os.environ.update({"SWARMBOX_TEST_GPU_FREE_MB": "none", "SWARMBOX_TEST_ARCH": "x86_64", "SWARMBOX_TEST_MODELS_PREFIX": self.tmp})
        os.makedirs(engine.models_dir())

    @staticmethod
    def executable(path):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as f:
            f.write("#!/bin/sh\nexit 0\n")
        os.chmod(path, 0o755)


class Selection(Base):
    def test_gguf_runs_on_llamacpp_and_basalt_packs_on_basalt(self):
        self.assertEqual(backends.for_model({"file": "Qwen3-8B-Q4_K_M.gguf"}).name, "llamacpp")
        self.assertEqual(backends.for_model("/models/user-big.BASALT").name, "basalt")
        self.assertEqual(backends.for_model({"file": "x.gguf", "backend": "basalt"}).name, "basalt", "the entry's backend comes first")
        self.assertEqual(backends.for_model(None).name, "llamacpp", "no model yet: the default engine")

    def test_an_unknown_format_or_backend_is_a_clear_error(self):
        for what in ("model.safetensors", {"file": "x.gguf", "backend": "vllm"}):
            with self.assertRaisesRegex(backends.UnknownBackend, r"^(no engine reads model\.safetensors|unknown engine backend: vllm)"):
                backends.for_model(what)


class Basalt(Base):
    be = backends.BASALT

    def install(self, tag):
        self.executable(os.path.join(self.be.install_dir(), "bin", "basalt"))
        with open(os.path.join(self.be.install_dir(), "release.json"), "w") as f:
            json.dump({"tag": tag, "source": "github"}, f)

    def test_supported_from_compute_capability_12_on_a_known_cpu(self):
        for cap, arch, want in (("12.0", "x86_64", True), ("12.1", "aarch64", True), ("8.9", "x86_64", False), ("none", "x86_64", False),
                                ("12.0", "riscv64", False)):
            os.environ.update({"SWARMBOX_TEST_GPU_COMPUTE_CAP": cap, "SWARMBOX_TEST_ARCH": arch})
            self.assertIs(self.be.supported(), want, (cap, arch))

    def test_status_not_installed_installed_and_unsupported(self):
        os.environ["SWARMBOX_TEST_GPU_COMPUTE_CAP"] = "12.0"
        self.assertEqual(self.be.info("gpu"), {"installed": False, "source": None, "version": None, "supported": True})
        self.install("v0.4.2")
        self.assertEqual(self.be.info("gpu"), {"installed": True, "source": "github", "version": "v0.4.2", "supported": True})
        os.environ["SWARMBOX_TEST_GPU_COMPUTE_CAP"] = "8.9"
        self.assertFalse(self.be.info("gpu")["supported"], "installed on a GPU it cannot run on: says so")

    def test_install_refuses_an_archive_whose_sha256_differs_and_leaves_nothing(self):
        os.environ.update({"SWARMBOX_TEST_GPU_COMPUTE_CAP": "12.0", "SWARMBOX_TEST_BASALT_SKIP_VENV": "1"})
        data = io.BytesIO()
        with tarfile.open(fileobj=data, mode="w:gz") as tar:
            body = b"#!/bin/sh\nexit 0\n"
            ti = tarfile.TarInfo("basalt-v0.5.0-linux-x64/bin/basalt")
            ti.size, ti.mode = len(body), 0o755
            tar.addfile(ti, io.BytesIO(body))
        archive = os.path.join(self.tmp, "basalt-v0.5.0-linux-x64.tar.gz")
        with open(archive, "wb") as f:
            f.write(data.getvalue())
        wrong = hashlib.sha256(b"something else").hexdigest()
        release = [{"tag_name": "v0.5.0", "assets": [{"name": os.path.basename(archive), "browser_download_url": "file://" + archive,
                                                       "size": len(data.getvalue()), "digest": "sha256:" + wrong}]}]
        with mock.patch.object(engine, "_gh_json", return_value=release):
            with self.assertRaisesRegex(engine.GpuError, "SHA-256 mismatch"):
                self.be.install("gpu")
        self.assertFalse(os.path.exists(self.be.install_dir()))
        left = [e for e in os.listdir(os.path.join(engine.models_dir(), ".engine")) if e != ".lock"]
        self.assertEqual(left, [], "no stage folder or partial archive is left")

    def test_remove_leaves_no_files_and_twice_is_harmless(self):
        self.install("v0.4.2")
        self.assertTrue(self.be.remove("gpu"))
        self.assertFalse(os.path.exists(self.be.install_dir()))
        self.assertFalse(self.be.remove("gpu"))


class Vision(Base):
    """models.vision: a .basalt pack with its vision projector (the vision/mmproj section of its header) loads with `vision: dynamic`
    and the endpoint file says "images"; off, or a pack without a projector, loads for text (Basalt refuses vision without one)."""

    def pack(self, name, sections):
        catalogue.add_custom(engine.models_dir(), name, {
            "repo": "u/r", "revision": "a" * 40, "file": "%s.basalt" % name, "size": 1, "sha256": "b" * 64, "layers": 1, "kv_heads": 1,
            "head_dim": 1, "context": 262144, "trained_context": 262144, "backend": "basalt",
            "source": "https://huggingface.co/u/r/blob/x/%s.basalt" % name})
        self.addCleanup(catalogue.MODELS.pop, name, None)
        head = bytearray(64 << 10)
        struct.pack_into("<8sIIQ40s", head, 0, b"BASALTMF", 2, len(sections), len(head), b"")
        for i, sec in enumerate(sections):
            struct.pack_into("<64sQQ32s16s", head, 64 + 128 * i, sec.encode(), 0, 0, b"", b"")
        with open(catalogue.path(name, engine.models_dir()), "wb") as f:
            f.write(head)

    def loads(self, name, **env):
        cfg = config.load(dict({"SWARMBOX_MODELS_MODEL": name}, **env))
        pl = placement.plan_for(name, cfg, device="gpu")
        spec = backends.BASALT.spawn_spec(pl, "basalt", catalogue.path(name, engine.models_dir()), 1234, name)
        self.addCleanup(spec["cleanup"])
        with open(spec["argv"][-1]) as f:
            entry = json.load(f)["models"][0]
        return entry.get("vision"), server.endpoint(cfg, 17690, server.Backend(cfg, lambda m: None))

    def test_a_pack_with_a_projector_reads_images_unless_vision_is_off(self):
        self.pack("seeing", ["tokenizer/vocab.json", "dense", "vision/mmproj", "meta"])
        mode, ep = self.loads("seeing")
        self.assertEqual((mode, ep["engine"], ep.get("images")), ("dynamic", "Basalt", True))
        mode, ep = self.loads("seeing", SWARMBOX_MODELS_VISION="off")
        self.assertEqual((mode, ep.get("images")), (None, None))

    def test_a_pack_without_a_projector_or_a_file_that_is_no_pack_loads_for_text(self):
        self.pack("blind", ["tokenizer/vocab.json", "dense", "meta"])
        self.assertEqual(self.loads("blind")[0], None, "Basalt would refuse vision on it")
        self.assertFalse(backends.BASALT.reads_images(os.path.join(self.tmp, "missing.basalt")))
        with open(os.path.join(self.tmp, "x.basalt"), "wb") as f:
            f.write(b"GGUF" + bytes(100))
        self.assertFalse(backends.BASALT.reads_images(os.path.join(self.tmp, "x.basalt")))


class Unload(Base):
    def setUp(self):
        super().setUp()
        self.log = os.path.join(self.tmp, "llama.log")
        os.environ.update({"SWARMBOX_TEST_LLAMA_SERVER": models_support.write_fake(self.tmp), "FAKE_LLAMA_LOG": self.log})
        for name in catalogue.MODELS:
            open(catalogue.path(name, engine.models_dir()), "w").close()
        self.logged = []
        self.backend = server.Backend(config.load({}), self.logged.append)
        httpd = server.Server(("127.0.0.1", 0), server.make_handler(self.backend, 0))
        self.port = httpd.server_address[1]
        httpd.RequestHandlerClass = server.make_handler(self.backend, self.port)
        t = threading.Thread(target=httpd.serve_forever, kwargs={"poll_interval": 0.02}, daemon=True)
        t.start()
        self.addCleanup(lambda: (httpd.shutdown(), httpd.server_close(), self.backend.stop("test end"), t.join(5)))

    def call(self, method, path, body=None):
        c = http.client.HTTPConnection("127.0.0.1", self.port, timeout=30)
        c.request(method, path, body=json.dumps(body).encode() if body is not None else None,
                  headers={"Host": "127.0.0.1:%d" % self.port, "Content-Type": "application/json"})
        r = c.getresponse()
        out = json.loads(r.read() or b"{}")
        c.close()
        return r.status, out

    def test_unload_stops_the_loaded_model(self):
        self.assertEqual(self.call("POST", "/v1/chat/completions", {})[0], 200)
        proc = self.backend.proc
        self.assertTrue(self.call("GET", "/health")[1]["loaded"])
        self.assertEqual(self.call("POST", "/admin/unload"), (200, {"ok": True}))
        self.assertIsNotNone(proc.poll(), "llama-server ended")
        self.assertFalse(self.call("GET", "/health")[1]["loaded"])
        self.assertTrue(any(m.startswith("unloaded %s " % catalogue.CPU_MODEL) for m in self.logged), self.logged)

    def test_unload_with_nothing_loaded_is_harmless(self):
        self.assertEqual(self.call("POST", "/admin/unload"), (200, {"ok": True}))
        self.assertFalse(self.call("GET", "/health")[1]["loaded"])
        self.assertEqual(self.logged, [])

    def test_a_model_of_an_unknown_backend_is_a_503_with_a_sentence(self):
        name = catalogue.CPU_MODEL
        self.addCleanup(catalogue.MODELS.__setitem__, name, catalogue.MODELS[name])
        catalogue.MODELS[name] = dict(catalogue.MODELS[name], backend="vllm")
        status, body = self.call("POST", "/v1/chat/completions", {})
        self.assertEqual((status, body["error"]["code"]), (503, "no_engine"))
        self.assertIn("unknown engine backend: vllm", body["error"]["message"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
