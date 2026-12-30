"""local-models: the manifest, install.sh (the engine of the box from a fake nix, the model from a local stand-in for Hugging Face, checked
against its pin) and prepare.sh (the library refreshed from the image, the endpoint file, the service started once).

No GPU, no Nix, no network. Run with: python3 -W error tests/fast/test_addon_models.py
"""
import contextlib
import hashlib
import http.server
import io
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import models_support  # noqa: E402
from models_support import ADDON, SCRIPTS  # noqa: E402
from addon_support import compiled  # noqa: E402
from helpers import reserve_port  # noqa: E402

from swarmbox_models import __main__ as cli, catalogue, engine  # noqa: E402

GGUF = b"fake gguf model"

# A nix: records its arguments, then makes the out-link ($3) like nix does, a link to a folder with bin/llama-server; FAKE_NIX_FAIL fails.
FAKE_NIX = """#!/bin/sh
printf '%s\\n' "$*" >> "$FAKE_DIR/nix.log"
[ -z "$FAKE_NIX_FAIL" ] || exit 1
mkdir -p "$FAKE_DIR/store/bin" && cp "$FAKE_LLAMA" "$FAKE_DIR/store/bin/llama-server" && ln -sfn "$FAKE_DIR/store" "$3"
"""


def write_exec(path, text):
    with open(path, "w") as f:
        f.write(text)
    os.chmod(path, 0o755)


class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a):
        pass


class Manifest(unittest.TestCase):
    def test_the_manifest_names_its_command_and_no_port(self):
        # (the real validator over every addon of the image: test_addon_manifest.py::RealClaudeManifest)
        with open(os.path.join(ADDON, "addon.conf")) as f:
            text = f.read()
        self.assertIn('COMMANDS="swarmbox-models"', text.splitlines())
        self.assertNotIn("PORTS=", text, "the service is loopback only")


class Install(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-models-inst.")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        # the addon with the CPU model pinned to GGUF (and the 8B one to the same bytes), so that the stand-in serves a valid file
        self.addon = os.path.join(self.tmp, "addon")
        shutil.copytree(ADDON, self.addon, ignore=shutil.ignore_patterns("__pycache__"))
        cat = os.path.join(self.addon, "lib", "swarmbox_models", "catalogue.py")
        with open(cat) as f:
            text = f.read()
        text = re.sub(r'"size": \d+', '"size": %d' % len(GGUF), text)
        text = re.sub(r'"sha256": "[0-9a-f]{64}"', '"sha256": "%s"' % hashlib.sha256(GGUF).hexdigest(), text)
        with open(cat, "w") as f:
            f.write(text)
        self.hf = os.path.join(self.tmp, "hf")
        for m in catalogue.MODELS.values():
            folder = os.path.join(self.hf, m["repo"], "resolve", m["revision"])
            os.makedirs(folder, exist_ok=True)
            with open(os.path.join(folder, m["file"]), "wb") as f:
                f.write(GGUF)
        hf = self.hf

        class Files(Quiet):
            def __init__(self, *a, **k):
                super().__init__(*a, directory=hf, **k)

        httpd = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Files)
        threading.Thread(target=httpd.serve_forever, kwargs={"poll_interval": 0.02}, daemon=True).start()
        self.addCleanup(lambda: (httpd.shutdown(), httpd.server_close()))
        self.hf_url = "http://127.0.0.1:%d" % httpd.server_address[1]
        self.prefix = os.path.join(self.tmp, "prefix")
        os.makedirs(self.prefix)
        self.nix = os.path.join(self.tmp, "nix")
        write_exec(self.nix, FAKE_NIX)

    def install(self, arch="amd64", **extra):
        env = {"PATH": os.environ["PATH"], "HOME": self.tmp, "TMPDIR": self.tmp, "ADDON_PREFIX": self.prefix, "ADDON_VERSION": "1.1.0",
               "ADDON_ARCH": arch, "SWARMBOX_TEST_LIB": SCRIPTS, "SWARMBOX_TEST_GPU_NIX": self.nix, "SWARMBOX_TEST_GPU_FREE_MB": "none",
               "SWARMBOX_TEST_HF_URL": self.hf_url, "FAKE_DIR": self.tmp, "FAKE_LLAMA": models_support.write_fake(self.tmp)}
        env.update(extra)
        return subprocess.run(["bash", os.path.join(self.addon, "install.sh")], env=env, capture_output=True, text=True,
                              stdin=subprocess.DEVNULL, timeout=120)

    def models_install(self, *args, **extra):
        """The step of install.sh that fetches (`swarmbox-models install`), or `args`, in this process: the install folder has only its launcher"""
        os.makedirs(os.path.join(self.prefix, "bin"), exist_ok=True)
        write_exec(os.path.join(self.prefix, "bin", "swarmbox-models"), "#!/bin/sh\nexit 1\n")
        env = {"PATH": os.environ["PATH"], "HOME": self.tmp, "TMPDIR": self.tmp, "SWARMBOX_TEST_MODELS_PREFIX": self.prefix,
               "SWARMBOX_TEST_GPU_NIX": self.nix, "SWARMBOX_TEST_HF_URL": self.hf_url, "SWARMBOX_TEST_RAM_MB": "65536",
               "FAKE_DIR": self.tmp, "FAKE_LLAMA": models_support.write_fake(self.tmp), **extra}
        pinned = {name: dict(m, size=len(GGUF), sha256=hashlib.sha256(GGUF).hexdigest()) for name, m in catalogue.MODELS.items()}
        out, err = io.StringIO(), io.StringIO()
        with mock.patch.dict(os.environ, env, clear=True), mock.patch.dict(catalogue.MODELS, pinned), \
                mock.patch.object(cli.config, "PORT", int(held_port(self))), contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            rc = cli.main(list(args) or ["install"])
        return subprocess.CompletedProcess(args, rc, out.getvalue(), err.getvalue())

    def nix_calls(self):
        with open(os.path.join(self.tmp, "nix.log")) as f:
            return f.read().splitlines()

    def models(self):
        return sorted(os.listdir(os.path.join(self.prefix, "models")))

    def test_without_a_gpu_it_installs_the_cpu_engine_from_the_default_cache_and_the_cpu_model(self):
        p = self.install()
        self.assertEqual(p.returncode, 0, p.stderr)
        [call] = self.nix_calls()
        self.assertEqual(call.split()[:4], ["build", "--out-link", os.path.join(self.prefix, "engine", "llama-cpp-cpu"), engine.STORE["cpu"]])
        self.assertNotIn("--extra-substituters", call)
        self.assertIn("--max-jobs 0", call, "nothing is compiled in the box")
        self.assertEqual(self.models(), [catalogue.MODELS[catalogue.CPU_MODEL]["file"]])
        self.assertIn("swarmbox-models: ok (", p.stderr, "install.sh runs the self-test")
        self.assertFalse([d for d, _, _ in os.walk(self.prefix) if d.endswith("__pycache__")], "no bytecode in the install")

    def test_with_a_gpu_it_installs_the_cuda_engine_from_the_cuda_cache_and_the_model_that_fits(self):
        gpu = {"SWARMBOX_TEST_GPU_FREE_MB": "14000", "SWARMBOX_TEST_GPU_TOTAL_MB": "16303", "SWARMBOX_TEST_ARCH": "x86_64"}
        p = self.models_install(**gpu)
        self.assertEqual(p.returncode, 0, p.stderr)
        [call] = self.nix_calls()
        self.assertIn(engine.STORE["gpu"], call)
        self.assertIn("--extra-substituters https://cache.nixos-cuda.org --extra-trusted-public-keys cache.nixos-cuda.org:", call)
        self.assertEqual(self.models(), [catalogue.MODELS["qwen3-8b"]["file"]])
        self.assertIn("qwen3-8b on the GPU", p.stderr)
        # what Settings > Local models reads: the GPU, the engine, the catalogue with what is downloaded, no service (a free port)
        r = self.models_install("status", "--json", **gpu)
        self.assertEqual(r.returncode, 0, r.stderr)
        st = json.loads(r.stdout)
        self.assertEqual((st["device"], st["model"], st["auto"], st["gpu"]["total_mb"]), ("gpu", "qwen3-8b", "qwen3-8b", 16303))
        self.assertEqual({m["name"]: m["downloaded"] for m in st["models"]}, {"qwen3-4b": False, "qwen3-8b": True, "qwen3.6-35b-a3b": False})
        self.assertFalse(st["service"]["running"])

    def test_a_gpu_engine_that_cannot_be_fetched_falls_back_to_the_cpu_under_auto_and_fails_under_gpu(self):
        gpu = {"SWARMBOX_TEST_GPU_FREE_MB": "14000", "SWARMBOX_TEST_ARCH": "x86_64"}
        p = self.models_install(FAKE_NIX_FAIL="1", **gpu)
        self.assertNotEqual(p.returncode, 0)
        self.assertEqual(len(self.nix_calls()), 2, "the GPU engine, then the CPU one")
        self.assertIn("the CPU engine is used instead", p.stderr)
        p = self.models_install(FAKE_NIX_FAIL="1", SWARMBOX_MODELS_DEVICE="gpu", **gpu)
        self.assertNotEqual(p.returncode, 0)
        self.assertEqual(len(self.nix_calls()), 3, "gpu: no CPU try")

    def test_a_model_that_is_not_the_pinned_file_is_refused_and_nothing_is_left(self):
        m = catalogue.MODELS[catalogue.CPU_MODEL]
        with open(os.path.join(self.hf, m["repo"], "resolve", m["revision"], m["file"]), "wb") as f:
            f.write(b"X" * len(GGUF))   # the size is right, the bytes are not
        p = self.install()      # the whole install.sh: a fetch that fails is an install that fails
        self.assertNotEqual(p.returncode, 0)
        self.assertIn("not the pinned file", p.stderr)
        self.assertEqual(self.models(), [], "no model and no .part")

    def test_only_x86_64_is_installed(self):
        p = self.install(arch="arm64")
        self.assertNotEqual(p.returncode, 0)
        self.assertIn("x86-64 only", p.stderr)
        self.assertFalse(os.path.exists(os.path.join(self.tmp, "nix.log")))


class Prepare(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-models-prep.")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.prefix = os.path.join(self.tmp, "prefix")
        self.run_dir = os.path.join(self.tmp, "run")
        self.fake = os.path.join(self.tmp, "fake")
        os.makedirs(os.path.join(self.prefix, "bin"))
        os.makedirs(self.fake)
        shutil.copytree(os.path.join(ADDON, "lib"), os.path.join(self.prefix, "lib"), ignore=shutil.ignore_patterns("__pycache__"))
        with open(os.path.join(ADDON, "install.sh")) as f:
            launcher = f.read().split("<< 'LAUNCHER'\n")[1].split("LAUNCHER\n")[0]
        write_exec(os.path.join(self.prefix, "bin", "swarmbox-models"), launcher)
        write_exec(os.path.join(self.fake, "sleep"), "#!/bin/sh\nexec /bin/sleep 0.02\n")      # between two looks at the new service: 0.1 s
        write_exec(os.path.join(self.fake, "swarmbox-addon"), '#!/bin/sh\n[ "$1 $2" = "where local-models" ] && echo "%s/bin/swarmbox-models"\n'
                   % self.prefix)
        self.port = held_port(self)
        self.addCleanup(self.stop_service)

    def stop_service(self):
        try:
            with open(os.path.join(self.run_dir, "local-models", "serve.pid")) as f:
                pid = int(f.read())
        except (OSError, ValueError):
            return
        try:
            os.kill(pid, signal.SIGTERM)
        except ProcessLookupError:
            return
        for _ in range(500):
            try:   # gone, or a zombie (under the runner's subreaper nobody reaps the detached service)
                with open("/proc/%d/stat" % pid) as f:
                    if f.read().rsplit(")", 1)[1].split()[0] == "Z":
                        return
            except OSError:
                return
            time.sleep(0.01)

    def prepare(self, **extra):
        env = {"PATH": self.fake + ":/usr/bin:/bin", "HOME": self.tmp, "SB_RUN_DIR": self.run_dir, "SB_STATE_DIR": os.path.join(self.tmp, "state"),
               "SWARMBOX_ADDON_DIR": ADDON, "SWARMBOX_TEST_LIB": SCRIPTS, "SWARMBOX_TEST_MODELS_PORT": self.port,
               "SWARMBOX_TEST_GPU_FREE_MB": "none", "SWARMBOX_TEST_MODELS_PREFIX": self.prefix}
        env.update(extra)
        return subprocess.run(["bash", os.path.join(ADDON, "prepare.sh")], env=env, capture_output=True, text=True, timeout=60)

    def test_it_writes_the_endpoint_and_starts_the_service_once(self):
        package = os.path.join("lib", "swarmbox_models")
        compiled(os.path.join(ADDON, package), os.path.join(self.prefix, package))
        r = self.prepare()
        self.assertEqual((r.returncode, "refreshed" in r.stderr), (0, False), r.stderr)
        with open(os.path.join(self.run_dir, "local-llm.json")) as f:
            ep = json.load(f)
        self.assertEqual(ep["url"], "http://127.0.0.1:%s/v1" % self.port)
        with open(os.path.join(self.run_dir, "local-models", "serve.pid")) as f:
            first = int(f.read())
        r = self.prepare()
        self.assertEqual((r.returncode, "refreshed" in r.stderr), (0, False), r.stderr)
        with open(os.path.join(self.run_dir, "local-models", "serve.pid")) as f:
            self.assertEqual(int(f.read()), first, "a running service is left alone")

    def test_it_refreshes_the_library_and_a_refused_setting_leaves_no_endpoint_and_says_so(self):
        with open(os.path.join(self.prefix, "lib", "swarmbox_models", "server.py"), "a") as f:
            f.write("# old\n")
        r = self.prepare(SWARMBOX_MODELS_DEVICE="tpu")
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("no endpoint file", r.stderr)
        self.assertFalse(os.path.exists(os.path.join(self.run_dir, "local-llm.json")))
        self.assertIn("refreshed lib", r.stderr)
        same = subprocess.run(["diff", "-rq", "-x", "__pycache__", os.path.join(ADDON, "lib"), os.path.join(self.prefix, "lib")],
                              capture_output=True, text=True)
        self.assertEqual(same.stdout, "")

    def test_not_installed_means_nothing_happens(self):
        write_exec(os.path.join(self.fake, "swarmbox-addon"), "#!/bin/sh\nexit 1\n")
        r = self.prepare()
        self.assertEqual((r.returncode, r.stderr), (0, ""))
        self.assertFalse(os.path.exists(self.run_dir))


def held_port(case):
    """The number of a loopback port that stays this test's until it ends (reserve_port): the service the test starts binds it
    (SO_REUSEADDR), and until then no other test can take it."""
    port, hold = reserve_port()
    case.addCleanup(hold.close)
    return str(port)


if __name__ == "__main__":
    unittest.main()
