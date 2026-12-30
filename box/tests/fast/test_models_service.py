"""local-models: the settings, the catalogue, where a model runs, and the service (load on demand, forward, stream, unload when idle, the
GPU memory check, the Host check), with a fake llama-server and a fake GPU (SWARMBOX_TEST_GPU_FREE_MB). No GPU, no Nix, no network.

Run with: python3 -W error tests/fast/test_models_service.py
"""
import http.client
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

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import models_support  # noqa: E402

from swarmbox_models import catalogue, config, engine, placement, plan, server  # noqa: E402

ENV_KEYS = ("SWARMBOX_TEST_GPU_FREE_MB", "SWARMBOX_TEST_GPU_TOTAL_MB", "SWARMBOX_TEST_ARCH", "SWARMBOX_TEST_LLAMA_SERVER",
            "SWARMBOX_TEST_MODELS_PREFIX", "FAKE_LLAMA_LOG", "FAKE_LLAMA_EXIT")


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-models.")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        old = {k: os.environ.get(k) for k in ENV_KEYS}
        self.addCleanup(lambda: [os.environ.pop(k, None) if v is None else os.environ.__setitem__(k, v) for k, v in old.items()])
        self.log = os.path.join(self.tmp, "llama.log")
        os.environ.update({"SWARMBOX_TEST_GPU_FREE_MB": "none", "SWARMBOX_TEST_ARCH": "x86_64", "SWARMBOX_TEST_MODELS_PREFIX": self.tmp,
                           "SWARMBOX_TEST_LLAMA_SERVER": models_support.write_fake(self.tmp), "FAKE_LLAMA_LOG": self.log})
        os.environ.pop("FAKE_LLAMA_EXIT", None)
        os.makedirs(engine.models_dir())
        for name in catalogue.MODELS:
            open(catalogue.path(name, engine.models_dir()), "w").close()

    def starts(self):
        if not os.path.exists(self.log):
            return []
        with open(self.log) as f:
            return [json.loads(x) for x in f.read().splitlines()]

    def start(self, **env):
        """The service in this process on a free port, as serve() builds it."""
        cfg = config.load({"SWARMBOX_MODELS_" + k.upper(): str(v) for k, v in env.items()})
        self.logged = []
        self.backend = server.Backend(cfg, self.logged.append)
        httpd = server.Server(("127.0.0.1", 0), server.make_handler(self.backend, 0))
        self.port = httpd.server_address[1]
        httpd.RequestHandlerClass = server.make_handler(self.backend, self.port)
        t = threading.Thread(target=httpd.serve_forever, kwargs={"poll_interval": 0.02}, daemon=True)
        t.start()
        self.addCleanup(lambda: (httpd.shutdown(), httpd.server_close(), self.backend.stop("test end"), t.join(5)))
        return self.backend

    def call(self, method, path, body=None, host=None):
        c = http.client.HTTPConnection("127.0.0.1", self.port, timeout=30)
        data = json.dumps(body).encode() if body is not None else None
        c.request(method, path, body=data, headers={"Host": host or "127.0.0.1:%d" % self.port, "Content-Type": "application/json"})
        r = c.getresponse()
        out = r.read()
        c.close()
        return r.status, json.loads(out) if out.startswith(b"{") else out

    @staticmethod
    def arg(argv, flag):
        return argv[argv.index(flag) + 1]


class Settings(Base):
    def test_defaults_and_values(self):
        self.assertEqual(config.load({}), config.Config("auto", "auto", "auto", 600, "on"))
        cfg = config.load({"SWARMBOX_MODELS_MODEL": "qwen3-4b", "SWARMBOX_MODELS_DEVICE": "cpu", "SWARMBOX_MODELS_CONTEXT": "8192",
                           "SWARMBOX_MODELS_IDLE": "0", "SWARMBOX_MODELS_VISION": "off"})
        self.assertEqual(cfg, config.Config("qwen3-4b", "cpu", 8192, 0, "off"))

    def test_a_wrong_value_is_refused_with_its_key(self):
        for key, value in (("MODEL", "gpt-5"), ("DEVICE", "tpu"), ("CONTEXT", "1024"), ("CONTEXT", "lots"), ("IDLE", "-1"),
                           ("IDLE", "100000"), ("VISION", "yes")):
            with self.assertRaisesRegex(config.ConfigError, "models.%s" % key.lower()):
                config.load({"SWARMBOX_MODELS_" + key: value})


class Catalogue(Base):
    def test_every_model_is_pinned(self):
        for name, m in catalogue.MODELS.items():
            self.assertRegex(m["revision"], r"^[0-9a-f]{40}$", name)
            self.assertRegex(m["sha256"], r"^[0-9a-f]{64}$", name)
            self.assertTrue(m["file"].endswith(".gguf"), name)
            self.assertEqual(catalogue.url(name), "https://huggingface.co/%s/resolve/%s/%s" % (m["repo"], m["revision"], m["file"]))
        self.assertIn(catalogue.CPU_MODEL, catalogue.MODELS)
        self.assertTrue(set(catalogue.AUTO_ORDER) <= set(catalogue.MODELS))

    def test_the_need_is_the_file_the_kv_cache_and_the_overhead_and_auto_fits_the_gpu(self):
        # qwen3-8b at 32768 tokens: 4794 MB of file, 36 layers x 8 KV heads x 128 x 2 (key, value) x 34/32 bytes (q8_0) x 32768 = 2448 MB
        self.assertAlmostEqual(catalogue.need_mb("qwen3-8b"), 4794 + 2448 + plan.overhead_mb(2048), delta=1)
        self.assertAlmostEqual(catalogue.need_mb("qwen3-8b", 16384), 4794 + 1224 + plan.overhead_mb(2048), delta=1)
        need8 = catalogue.need_mb("qwen3-8b") + plan.DEFAULT_HEADROOM_MB
        self.assertEqual(catalogue.auto(16303), "qwen3-8b", "an RTX 5070 Ti (16 GB)")
        self.assertEqual(catalogue.auto(need8), "qwen3-8b")
        self.assertEqual(catalogue.auto(need8 - 1), "qwen3-4b")
        self.assertEqual(catalogue.auto(4000), catalogue.CPU_MODEL)
        self.assertEqual(catalogue.auto(None), catalogue.CPU_MODEL)


class Place(Base):
    def test_the_store_paths_are_the_version_of_the_addon(self):
        with open(os.path.join(models_support.ADDON, "addon.conf")) as f:
            version = re.search(r"(?m)^VERSION=(\S+)$", f.read()).group(1)
        for device, path in engine.STORE.items():
            self.assertRegex(path, r"^/nix/store/[0-9a-z]{32}-llama-cpp-%s$" % re.escape(version), device)
        self.assertNotEqual(engine.STORE["gpu"], engine.STORE["cpu"])

    def test_auto_takes_the_gpu_when_there_is_one_cpu_never_and_gpu_says_what_is_missing(self):
        self.assertEqual(engine.place("auto")[0], "cpu")
        with self.assertRaisesRegex(engine.GpuError, "no NVIDIA GPU"):
            engine.place("gpu")
        os.environ["SWARMBOX_TEST_GPU_FREE_MB"] = "12000"
        self.assertEqual(engine.place("auto")[0], "gpu")
        self.assertEqual(engine.place("cpu")[0], "cpu")
        self.assertEqual(engine.wanted("auto"), "gpu")
        self.assertEqual(engine.wanted("cpu"), "cpu")
        os.environ["SWARMBOX_TEST_ARCH"] = "aarch64"
        self.assertEqual(engine.place("auto")[0], "cpu", "no GPU engine for arm64")
        os.environ["SWARMBOX_TEST_LLAMA_SERVER"] = ""
        with self.assertRaisesRegex(engine.GpuError, "no engine is installed"):
            engine.place("auto")


class Service(Base):
    def test_nothing_is_loaded_until_a_request_needs_it_then_it_stays_loaded(self):
        self.start()
        status, health = self.call("GET", "/health")
        self.assertEqual((status, health["loaded"], health["model"]), (200, False, catalogue.CPU_MODEL))
        status, models = self.call("GET", "/v1/models")
        self.assertEqual(models["data"][0]["id"], catalogue.CPU_MODEL)
        self.assertEqual(self.starts(), [], "health and the model list load nothing")
        status, body = self.call("POST", "/v1/chat/completions", {"messages": [{"role": "user", "content": "hi"}]})
        self.assertEqual((status, body["path"], body["got"]["messages"][0]["content"]), (200, "/v1/chat/completions", "hi"))
        self.call("POST", "/v1/chat/completions", {"messages": []})
        [start] = self.starts()
        argv = start["argv"]
        self.assertEqual(self.arg(argv, "-m"), catalogue.path(catalogue.CPU_MODEL, engine.models_dir()))
        self.assertEqual((self.arg(argv, "-ngl"), self.arg(argv, "-c"), self.arg(argv, "--alias")), ("0", "32768", catalogue.CPU_MODEL))
        self.assertEqual(self.arg(argv, "-t"), str(server.threads()))
        self.assertIn("--jinja", argv, "tool calls need the chat template")
        self.assertEqual(self.arg(argv, "--host"), "127.0.0.1")
        self.assertEqual(self.call("GET", "/health")[1]["device"], "cpu")

    def test_on_the_gpu_it_runs_the_auto_model_with_the_driver_libraries_when_the_memory_is_free(self):
        os.environ["SWARMBOX_TEST_GPU_FREE_MB"] = "14000"
        self.start()
        self.assertEqual(self.call("POST", "/v1/chat/completions", {})[0], 200)
        [start] = self.starts()
        self.assertEqual((self.arg(start["argv"], "-ngl"), self.arg(start["argv"], "--alias")), ("99", "qwen3-8b"))
        self.assertNotIn("-t", start["argv"])
        self.assertEqual(start["ld"], engine.swarmbox_gpu.DRIVER_LIB)

    def test_a_busy_gpu_is_a_503_that_says_so_and_loads_nothing(self):
        os.environ["SWARMBOX_TEST_GPU_FREE_MB"] = "1"
        self.start()
        need = placement.plan_for("qwen3-8b", self.backend.cfg, device="gpu")["gpu_mb"] + server.LOAD_MARGIN_MB
        os.environ["SWARMBOX_TEST_GPU_FREE_MB"] = str(need - 1)
        status, body = self.call("POST", "/v1/chat/completions", {})
        self.assertEqual((status, body["error"]["code"]), (503, "gpu_busy"))
        self.assertIn("set models.device to cpu", body["error"]["message"])
        self.assertEqual(self.starts(), [])
        os.environ["SWARMBOX_TEST_GPU_FREE_MB"] = str(need)
        self.assertEqual(self.call("POST", "/v1/chat/completions", {})[0], 200, "exactly the need is enough")

    def test_a_missing_model_or_engine_or_a_failed_load_is_an_error_with_a_sentence(self):
        self.start(model="qwen3-8b")
        os.unlink(catalogue.path("qwen3-8b", engine.models_dir()))
        status, body = self.call("POST", "/v1/chat/completions", {})
        self.assertEqual((status, body["error"]["code"]), (503, "no_model"))
        self.assertIn("swarmbox model fetch qwen3-8b", body["error"]["message"])
        open(catalogue.path("qwen3-8b", engine.models_dir()), "w").close()
        os.environ["FAKE_LLAMA_EXIT"] = "1"
        status, body = self.call("POST", "/v1/chat/completions", {})
        self.assertEqual((status, body["error"]["code"]), (502, "load_failed"))
        os.environ["SWARMBOX_TEST_LLAMA_SERVER"] = ""
        self.assertEqual(self.call("POST", "/v1/chat/completions", {})[1]["error"]["code"], "no_engine")

    def test_an_idle_model_is_unloaded_and_the_next_request_loads_it_again(self):
        backend = self.start(idle=60)
        self.call("POST", "/v1/chat/completions", {})
        proc = backend.proc
        self.assertFalse(backend.reap(), "not idle yet")
        self.assertTrue(backend.reap(now=time.monotonic() + 61))
        self.assertIsNotNone(proc.poll(), "llama-server is stopped")
        self.assertFalse(self.call("GET", "/health")[1]["loaded"])
        self.call("POST", "/v1/chat/completions", {})
        self.assertEqual(len(self.starts()), 2)
        backend.cfg = backend.cfg._replace(idle=0)
        self.assertFalse(backend.reap(now=time.monotonic() + 10 ** 6), "idle 0 never unloads")
        self.assertEqual(self.call("POST", "/admin/unload")[0], 200)
        self.assertFalse(backend.loaded())

    def test_a_running_request_keeps_the_model_loaded(self):
        backend, gate = self.start(idle=1), os.path.join(self.tmp, "gate")
        self.addCleanup(lambda: open(gate, "w").close())
        self.call("POST", "/v1/chat/completions", {})
        t = threading.Thread(target=self.call, args=("POST", "/v1/chat/completions", {"until": gate}))
        t.start()
        deadline = time.monotonic() + 10
        while backend.active == 0 and time.monotonic() < deadline:
            time.sleep(0.002)
        self.assertEqual(backend.active, 1)
        self.assertFalse(backend.reap(now=time.monotonic() + 100), "a request is running")
        open(gate, "w").close()
        t.join(10)
        self.assertFalse(t.is_alive())

    def test_a_stream_comes_back_as_it_is_written(self):
        self.start()
        gate = os.path.join(self.tmp, "gate")       # the fake writes the rest once the first event was read here
        c = http.client.HTTPConnection("127.0.0.1", self.port, timeout=30)
        c.request("POST", "/v1/chat/completions", body=json.dumps({"stream": True, "until": gate}),
                  headers={"Host": "127.0.0.1:%d" % self.port, "Content-Type": "application/json"})
        r = c.getresponse()
        self.assertEqual(r.getheader("Content-Type"), "text/event-stream")
        began, first = time.monotonic(), r.readline()
        self.assertLess(time.monotonic() - began, 15, "it waited for the whole answer")
        open(gate, "w").close()
        events = [line for line in (first + r.read()).decode().splitlines() if line]
        c.close()
        self.assertEqual(events, ['data: {"delta": "hel"}', 'data: {"delta": "lo"}', "data: [DONE]"])

    def test_only_loopback_hosts_and_v1_paths_are_served(self):
        self.start()
        for host in ("evil.example:%d" % self.port, "127.0.0.1:1", "localhost"):
            self.assertEqual(self.call("GET", "/health", host=host)[0], 403, host)
        self.assertEqual(self.call("GET", "/health", host="localhost:%d" % self.port)[0], 200)
        self.assertEqual(self.call("GET", "/", None)[0], 404)
        self.assertEqual(self.call("OPTIONS", "/v1/chat/completions")[0], 405)
        self.assertEqual(self.starts(), [])


class ServeProcess(Base):
    def test_serve_writes_the_endpoint_file_runs_once_and_stops_llama_server_on_sigterm(self):
        run = os.path.join(self.tmp, "run")
        env = dict(os.environ, PYTHONPATH=models_support.LIB, SB_RUN_DIR=run, SB_STATE_DIR=os.path.join(self.tmp, "state"),
                   SWARMBOX_TEST_LIB=models_support.SCRIPTS)
        port = server.free_port()
        p = subprocess.Popen([sys.executable, "-B", "-m", "swarmbox_models", "serve", "--listen", "127.0.0.1:%d" % port, "--log"], env=env,
                             stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        self.addCleanup(lambda: (p.poll() is None and p.kill(), p.wait(), p.stderr.close()))
        self.port = port
        for _ in range(1000):
            try:
                if self.call("GET", "/health")[0] == 200:
                    break
            except OSError:
                time.sleep(0.01)
        second = subprocess.run([sys.executable, "-B", "-m", "swarmbox_models", "serve", "--listen", "127.0.0.1:%d" % port], env=env,
                                capture_output=True, text=True, timeout=30)
        self.assertEqual((second.returncode, "a service runs already" in second.stderr), (0, True), second.stderr)
        self.assertFalse(os.path.exists(os.path.join(run, "local-llm.json")), "only the service on the default port writes the endpoint")
        self.assertEqual(self.call("POST", "/v1/chat/completions", {})[0], 200)
        with open(os.path.join(run, "local-models", "llama-server.pid")) as f:
            child = int(f.read())
        p.send_signal(signal.SIGTERM)
        p.wait(15)
        for _ in range(1000):
            try:
                os.kill(child, 0)
                with open("/proc/%d/stat" % child) as f:
                    if f.read().split(")")[-1].split()[0] == "Z":
                        break
            except OSError:
                break
            time.sleep(0.01)
        else:
            self.fail("llama-server still runs after the service stopped")
        with open(os.path.join(self.tmp, "state", "local-models", "serve.log")) as f:
            self.assertIn("unloaded", f.read())

    def test_the_endpoint_command_says_the_url_model_context_and_output(self):
        env = dict(os.environ, SWARMBOX_MODELS_CONTEXT="16384")
        p = models_support.run(["endpoint"], env)
        self.assertEqual(json.loads(p.stdout), {"url": "http://127.0.0.1:%d/v1" % config.PORT, "model": catalogue.CPU_MODEL,
                                                "context": 16384, "output": catalogue.OUTPUT, "engine": "llama.cpp"})
        p = models_support.run(["status"], dict(env, SWARMBOX_MODELS_DEVICE="tpu"))
        self.assertEqual(p.returncode, 2)
        self.assertIn("models.device must be", p.stderr)


if __name__ == "__main__":
    unittest.main()
