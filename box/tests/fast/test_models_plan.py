"""local-models: where a model goes and how it runs (gguf.read_layout, plan.py, params.py, placement.py, tune.py).

The layout of a GGUF from its tensor table (a hybrid MoE with an MTP head: which layers hold a KV cache, the experts, the embedding);
the plan (the experts of the first layers to RAM before a dense model loses layers, the context grown into what is left, the CPU in f16,
the command line); the parameters kept by model (a bad value refused, a change by hand forgets the tuning); and `swarmbox-models tune`
against a fake llama-server whose speed and GPU memory follow its flags: the fastest that leaves the headroom free is kept, and the
service loads nothing while a tuning holds the GPU.

No GPU, no network. Run: python3 -W error tests/fast/test_models_plan.py
"""
import fcntl
import hashlib
import io
import json
import os
import shutil
import struct
import subprocess
import sys
import tarfile
import tempfile
import threading
import time
import types
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import models_support  # noqa: E402
from models_support import LIB, SCRIPTS  # noqa: E402
from helpers import reserve_port  # noqa: E402

from swarmbox_models import backends, catalogue, config, engine, gguf, hf, params, placement, plan, probe, server, tune  # noqa: E402

MB = 1 << 20


def held_port(case):
    """The number of a loopback port that stays this test's until it ends (reserve_port): the service the test starts binds it
    (SO_REUSEADDR), and until then no other test can take it."""
    port, hold = reserve_port()
    case.addCleanup(hold.close)
    return str(port)


def gguf_with_tensors(kv, tensors, align=32):
    """A GGUF 3 header with key/values `kv` [(key, int, str or list of bool)] and a table of `tensors` [(name, bytes)], laid out one
    after another."""
    def s(x):
        b = x.encode()
        return struct.pack("<Q", len(b)) + b
    out = b"GGUF" + struct.pack("<IQQ", 3, len(tensors), len(kv))
    for key, v in kv:
        if isinstance(v, list):
            out += s(key) + struct.pack("<IIQ", 9, 7, len(v)) + bytes(v)
        else:
            out += s(key) + (struct.pack("<II", 4, v) if isinstance(v, int) else struct.pack("<I", 8) + s(v))
    off = 0
    for name, size in tensors:
        out += s(name) + struct.pack("<I", 1) + struct.pack("<Q", size) + struct.pack("<IQ", 0, off)
        off += size
    start = (len(out) + align - 1) // align * align
    return out, start + off


class Layout(unittest.TestCase):
    def test_a_hybrid_moe_with_an_mtp_head(self):
        # 4 blocks + 1 MTP block: layers 3 and 4 have attention, 0-2 are recurrent (ssm_*), every block has experts
        kv = [("general.architecture", "qwen35moe"), ("qwen35moe.block_count", 5), ("qwen35moe.context_length", 262144),
              ("qwen35moe.embedding_length", 2048), ("qwen35moe.attention.head_count", 16), ("qwen35moe.attention.head_count_kv", 2),
              ("qwen35moe.attention.key_length", 256), ("qwen35moe.nextn_predict_layers", 1), ("qwen35moe.ssm.inner_size", 4096),
              ("qwen35moe.ssm.state_size", 128), ("qwen35moe.ssm.conv_kernel", 4)]
        t = [("token_embd.weight", 3 * MB)]
        for i in range(5):
            t += [("blk.%d.attn_qkv.weight" % i, MB), ("blk.%d.ffn_up_exps.weight" % i, 10 * MB)]
            t += [("blk.%d.attn_k.weight" % i, MB)] if i >= 3 else [("blk.%d.ssm_a" % i, MB)]
        t += [("output.weight", 2 * MB)]
        header, size = gguf_with_tensors(kv, t)
        lay = gguf.read_layout(io.BytesIO(header), size)
        self.assertEqual((lay["layers"], lay["kv_layers"], lay["mtp_layers"], lay["kv_heads"], lay["head_k"]), (5, [3, 4], [4], 2, 256))
        self.assertEqual((lay["expert_mb"], lay["layer_mb"]), ([10.0] * 5, [2.0] * 5))
        self.assertEqual((lay["embd_mb"], lay["rest_mb"]), (3.0, 2.0))
        self.assertAlmostEqual(lay["state_mb"], 3 * (4096 * 3 + 4096 * 128) * 4 / MB, places=1)
        self.assertTrue(plan.is_moe(lay))
        self.assertIsNone(gguf.read_layout(io.BytesIO(header[:200]), size), "a header cut short says nothing")

    def test_a_split_model_counts_the_tensors_of_every_part(self):
        # Qwen4 as Unsloth splits it: the layers in the first part, the n-gram table (per_layer_token_embd) alone in the second
        kv = [("general.architecture", "qwen4moe"), ("qwen4moe.block_count", 2), ("qwen4moe.context_length", 262144),
              ("qwen4moe.attention.head_count", 16), ("qwen4moe.attention.head_count_kv", 2), ("qwen4moe.attention.key_length", 256)]
        t = [("token_embd.weight", MB)] + [x for i in range(2) for x in (("blk.%d.attn_k.weight" % i, MB), ("blk.%d.ffn_up_exps.weight" % i, 4 * MB))]
        first, first_size = gguf_with_tensors(kv + [("split.no", 0), ("split.count", 2)], t)
        second, second_size = gguf_with_tensors([("split.no", 1), ("split.count", 2)], [("per_layer_token_embd.weight", 8 * MB)])
        lay = gguf.read_layout(io.BytesIO(first), first_size, [(io.BytesIO(second), second_size)])
        self.assertEqual((lay["embd_mb"], lay["expert_mb"], lay["rest_mb"], lay["size"]), (9.0, [4.0, 4.0], 0.0, first_size + second_size))
        self.assertIsNone(gguf.read_layout(io.BytesIO(first), first_size, [(io.BytesIO(second[:-8]), second_size)]),
                          "a part whose tensor table does not hold")

    def test_the_sliding_window_layers_come_from_the_files_array_of_booleans(self):
        # inkling2_loop (Inkling 2 Mini) gives attention.sliding_window_pattern as an array of type 7 (bool): it was refused as
        # "an array of type 7 in the header", so the model could not be added
        arch = "inkling2_loop"
        kv = [("general.architecture", arch), ("%s.block_count" % arch, 6), ("%s.context_length" % arch, 1048576),
              ("%s.embedding_length" % arch, 2304), ("%s.attention.head_count" % arch, 24), ("%s.attention.head_count_kv" % arch, 8),
              ("%s.attention.key_length" % arch, 128), ("%s.attention.sliding_window" % arch, 1024),
              ("%s.attention.sliding_window_pattern" % arch, [True, True, False, True, True, False])]
        t = [("token_embd.weight", MB)] + [("blk.%d.attn_k.weight" % i, MB) for i in range(6)]
        header, size = gguf_with_tensors(kv, t)
        lay = gguf.read_layout(io.BytesIO(header), size)
        self.assertEqual((lay["kv_layers"], lay["swa_layers"], lay["swa_window"]), (list(range(6)), [0, 1, 3, 4], 1024))

    def test_per_layer_token_embedding_stays_in_ram_not_gpu_rest(self):
        # Qwen4 / PLE models have a multi-GB per_layer_token_embd.weight kept in RAM alongside token_embd.weight
        arch = "qwen4exp"
        kv = [("general.architecture", arch), ("%s.block_count" % arch, 4), ("%s.context_length" % arch, 131072),
              ("%s.embedding_length" % arch, 2048), ("%s.attention.head_count" % arch, 16), ("%s.attention.head_count_kv" % arch, 2),
              ("%s.attention.key_length" % arch, 256)]
        t = [("token_embd.weight", 256 * MB), ("per_layer_token_embd.weight", 13000 * MB), ("output.weight", 400 * MB)]
        for i in range(4):
            t += [("blk.%d.attn_k.weight" % i, 40 * MB), ("blk.%d.ffn_up_exps.weight" % i, 500 * MB)]
        header, size = gguf_with_tensors(kv, t)
        lay = gguf.read_layout(io.BytesIO(header), size)
        self.assertAlmostEqual(lay["embd_mb"], 13256.0, places=0)
        self.assertAlmostEqual(lay["rest_mb"], 400.0, places=0)
        pl = plan.plan(lay, "gpu", total_mb=16384)
        self.assertIsNone(pl["ngl"], "PLE in RAM does not force partial -ngl offload")
        self.assertTrue(pl["fits"])


def layout(layers=40, moe=0.8, size_mb=13000, trained=262144, kv_layers=None):
    return plan.simple_layout({"layers": layers, "kv_heads": 2, "head_dim": 256, "size": size_mb * MB, "context": 32768,
                               "trained_context": trained, "expert_share": moe, "kv_layers": kv_layers})


class Plan(unittest.TestCase):
    def test_experts_go_to_ram_before_the_context_shrinks_and_the_context_grows_into_what_is_left(self):
        lay = layout(kv_layers=list(range(3, 40, 4)))
        big = plan.plan(lay, "gpu", total_mb=24576)
        self.assertEqual((big["n_cpu_moe"], big["kv"], big["mtp"], big["threads"]), (0, "q8_0", False, None))
        self.assertEqual(big["context"], plan.AUTO_MAX, "the most it grows to")
        small = plan.plan(lay, "gpu", total_mb=12288, cpu_threads=16)
        self.assertGreater(small["n_cpu_moe"], 0)
        self.assertGreaterEqual(small["context"], plan.AUTO_TARGET)
        self.assertLessEqual(small["gpu_mb"], 12288 - plan.DEFAULT_HEADROOM_MB)
        self.assertEqual(small["threads"], plan.GPU_THREADS)
        argv = plan.argv(small, "llama-server", "/m.gguf", 1234, "m")
        for flag, value in (("--n-cpu-moe", str(small["n_cpu_moe"])), ("-ctk", "q8_0"), ("-ngl", "99"), ("--fit", "off"), ("-np", "1"),
                            ("-c", str(small["context"]))):
            self.assertEqual(argv[argv.index(flag) + 1], value, flag)
        fixed = plan.plan(lay, "gpu", total_mb=12288, params={"context": 16384, "n_cpu_moe": 3})
        self.assertEqual((fixed["context"], fixed["n_cpu_moe"]), (16384, 3), "what was chosen is kept")
        self.assertIn("may not load", fixed["note"])

    def test_a_dense_model_loses_layers_last_and_the_cpu_runs_f16_at_32k(self):
        dense = layout(layers=36, moe=0, size_mb=9000, trained=40960)
        pl = plan.plan(dense, "gpu", total_mb=8192)
        self.assertIsNotNone(pl["ngl"])
        self.assertIn("on the CPU: slow", pl["note"])
        self.assertFalse(plan.plan(dense, "gpu", total_mb=2048)["fits"])
        cpu = plan.plan(dense, "cpu", cpu_threads=8, ram_mb=64000)
        self.assertEqual((cpu["context"], cpu["kv"], cpu["threads"], cpu["fits"]), (32768, "f16", 8, True))
        self.assertNotIn("-ctk", plan.argv(cpu, "x", "m", 1, "m"))
        self.assertFalse(plan.plan(dense, "cpu", ram_mb=4000)["fits"])


class Params(unittest.TestCase):
    def test_kept_by_model_a_bad_value_refused_and_a_change_by_hand_forgets_the_tuning(self):
        folder = tempfile.mkdtemp(prefix="swarmbox-test-params.")
        self.addCleanup(shutil.rmtree, folder, True)
        for key, value in (("ubatch", "300"), ("kv", "q2"), ("mtp", "yes"), ("context", "100"), ("speed", "1")):
            with self.assertRaises(params.ParamError, msg=key):
                params.update(folder, "m", {key: value})
        params.update(folder, "m", {"n_cpu_moe": "4", "ubatch": 1024}, tuned={"gen_tps": 50.0})
        self.assertEqual(params.of(folder, "m"), {"n_cpu_moe": 4, "ubatch": 1024, "tuned": {"gen_tps": 50.0}})
        params.update(folder, "m", {"n_cpu_moe": "auto"})
        self.assertEqual(params.of(folder, "m"), {"ubatch": 1024})
        with open(os.path.join(folder, params.PARAMS_FILE), "w") as f:
            json.dump({"headroom_mb": -5, "models": {"m": {"kv": "q9", "context": 8192}}}, f)
        self.assertEqual((params.of(folder, "m"), params.headroom(folder, 2048)), ({"context": 8192}, 2048), "what does not hold is dropped")


class BoxSettings(unittest.TestCase):
    def test_chosen_in_the_box_over_the_host_key_applied_at_the_next_load_and_undone(self):
        tmp = tempfile.mkdtemp(prefix="swarmbox-test-use.")
        self.addCleanup(shutil.rmtree, tmp, True)
        folder = os.path.join(tmp, "models")
        os.makedirs(folder)
        open(catalogue.path("qwen3-4b", folder), "w").close()
        env = {"PATH": os.environ["PATH"], "HOME": tmp, "PYTHONPATH": "%s:%s" % (LIB, SCRIPTS), "SWARMBOX_TEST_LIB": SCRIPTS,
               "SWARMBOX_TEST_MODELS_PREFIX": tmp, "SWARMBOX_TEST_GPU_FREE_MB": "none", "SB_RUN_DIR": os.path.join(tmp, "run"),
               "SWARMBOX_TEST_MODELS_PORT": held_port(self), "SWARMBOX_MODELS_MODEL": "qwen3-8b", "SWARMBOX_MODELS_IDLE": "60"}

        def cli(*args):
            return subprocess.run([sys.executable, "-B", "-m", "swarmbox_models", *args], env=env, capture_output=True, text=True, timeout=60)

        for args, why in ((["--model", "qwen3-8b"], "not downloaded"), (["--model", "nope"], "models.model"), (["--idle", "-1"], "models.idle")):
            p = cli("use", *args)
            self.assertEqual(p.returncode, 2, args)
            self.assertIn(why, p.stderr, args)
        p = cli("use", "--model", "qwen3-4b", "--context", "16384")
        self.assertEqual(p.returncode, 0, p.stderr)
        st = json.loads(cli("status", "--json").stdout)
        self.assertEqual((st["model"], st["settings"]["context"], st["settings"]["idle"]), ("qwen3-4b", 16384, 60))
        self.assertEqual((st["host_settings"]["model"], st["box_settings"]), ("qwen3-8b", {"model": "qwen3-4b", "context": "16384"}))
        # the running service reads it at each load: its own settings are the host's
        old = os.environ.get("SWARMBOX_TEST_MODELS_PREFIX")
        os.environ["SWARMBOX_TEST_MODELS_PREFIX"] = tmp
        self.addCleanup(lambda: os.environ.pop("SWARMBOX_TEST_MODELS_PREFIX") if old is None else os.environ.__setitem__("SWARMBOX_TEST_MODELS_PREFIX", old))
        backend = server.Backend(config.load({"SWARMBOX_MODELS_MODEL": "qwen3-8b"}), lambda m: None)
        self.assertEqual((backend.model(), backend.context("qwen3-4b")), ("qwen3-4b", 16384))
        self.assertEqual(cli("use", "--model", "host", "--context", "host").returncode, 0)
        self.assertEqual(backend.model(), "qwen3-8b", "back to the host key")


class Tune(unittest.TestCase):
    NAME = "qwen3.6-35b-a3b"

    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-tune.")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        os.makedirs(os.path.join(self.tmp, "models"))
        open(catalogue.path(self.NAME, os.path.join(self.tmp, "models")), "w").close()
        self.used = os.path.join(self.tmp, "gpu-used")
        self.env = {"SWARMBOX_TEST_GPU_FREE_MB": "12000", "SWARMBOX_TEST_GPU_TOTAL_MB": "12288", "SWARMBOX_TEST_ARCH": "x86_64",
                    "SWARMBOX_TEST_MODELS_PREFIX": self.tmp, "SWARMBOX_TEST_LLAMA_SERVER": models_support.write_fake(self.tmp),
                    "FAKE_LLAMA_LOG": os.path.join(self.tmp, "llama.log"), "SWARMBOX_TEST_GPU_USED_FILE": self.used,
                    "SB_RUN_DIR": os.path.join(self.tmp, "run"), "SWARMBOX_TEST_MODELS_PORT": held_port(self),
                    "SWARMBOX_TEST_TUNE_TIME": "0.05"}
        old = {k: os.environ.get(k) for k in self.env}
        self.addCleanup(lambda: [os.environ.pop(k, None) if v is None else os.environ.__setitem__(k, v) for k, v in old.items()])
        os.environ.update(self.env)

    def test_the_fastest_that_leaves_the_headroom_free_is_kept(self):
        cfg = config.load({})
        base = placement.plan_for(self.NAME, cfg, device="gpu")
        n0 = base["n_cpu_moe"]
        self.assertGreaterEqual(n0, 2, "the experts of some layers go to RAM on 12 GB")
        budget = 12288 - plan.DEFAULT_HEADROOM_MB
        fake_used = budget + 400 * (n0 - 1) - 2048 // 4   # the fake holds this less 400 MB a layer in RAM, plus ub/4
        configs = tune.candidates(base, placement.layout_of(self.NAME), 12288, plan.DEFAULT_HEADROOM_MB, quick=False)
        fits = [c for c in configs if fake_used - 400 * c["n_cpu_moe"] + c["ubatch"] // 4 <= budget]
        want = max(fits, key=lambda c: (100 - 3 * c["n_cpu_moe"], c["ubatch"]))
        p = subprocess.run([sys.executable, "-B", "-m", "swarmbox_models", "tune", self.NAME], capture_output=True, text=True,
                           timeout=120, env=dict(os.environ, PYTHONPATH="%s:%s" % (LIB, SCRIPTS), SWARMBOX_TEST_LIB=SCRIPTS,
                                                 FAKE_GPU_USED_MB=str(fake_used), FAKE_STREAM_TOKENS="3"))
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertIn("config %d/%d" % (len(configs), len(configs)), p.stderr)
        self.assertIn("leaves less than the headroom", p.stderr, "a faster one that took too much is not kept")
        got = params.of(engine.models_dir(), self.NAME)
        self.assertEqual((got["n_cpu_moe"], got["ubatch"], got["context"]), (want["n_cpu_moe"], want["ubatch"], base["context"]))
        self.assertEqual((got["tuned"]["gen_tps"], got["tuned"]["gpu_total_mb"]), (100.0 - 3 * want["n_cpu_moe"], 12288))
        measured = placement.plan_for(self.NAME, cfg, device="gpu")
        self.assertEqual((measured["gpu_mb"], measured.get("measured")), (got["tuned"]["gpu_mb"], True), "the measure, not the estimate")

    def test_what_llama_cpp_projects_to_fit_is_measured_at_a_context_where_it_fits_and_the_service_loads_it(self):
        # a looped model: its compute buffer grows with the batch times the context, which no expert in RAM gives back. llama.cpp's
        # projection (the fake: 10000 MB less 200 a layer in RAM, KV ctx/32, compute ub*ctx/2048) needs 5 of 40 layers in RAM at the
        # least (8192 tokens, -ub 128); near that (9) only 16384 tokens with -ub 128 fits, with 9
        models_support.write_fit(self.tmp)
        cfg = config.load({})
        base = placement.plan_for(self.NAME, cfg, device="gpu")
        self.assertGreaterEqual(base["context"], 32768)
        p = self.tune("--progress-json", FAKE_GPU_USED_MB="9000", FAKE_STREAM_TOKENS="3")
        _, err = p.communicate(timeout=120)
        self.assertEqual(p.returncode, 0, err)
        last = [json.loads(line.split("@tune ", 1)[1]) for line in err.splitlines() if "@tune " in line][-1]
        self.assertEqual(last["context"], 16384)
        self.assertIn("tuning at 16384 tokens", last["context_note"])
        self.assertEqual([r["context"] for r in last["fit"]][-3:], [32768, 24576, 16384])
        self.assertEqual([(o["ubatch"], o["n_cpu_moe"], o["more_than"]) for o in last["fit"][-1]["options"]],
                         [(2048, None, None), (1024, None, None), (512, None, 9), (256, None, 9), (128, 9, None)])
        self.assertEqual([(c["n_cpu_moe"], c["ubatch"]) for c in last["configs"]], [(9, 128), (10, 128), (11, 128)], "only near the floor")
        self.assertEqual(last["configs"][0]["est_mb"], 10000 - 200 * 9 + 512 + 1024 + probe.CUDA_CONTEXT_MB, "the projection")
        got = params.of(engine.models_dir(), self.NAME)
        self.assertEqual((got["n_cpu_moe"], got["ubatch"], got["context"]), (9, 128, 16384))
        # untuned, the service fits the same way by itself
        params.update(engine.models_dir(), self.NAME, {k: "auto" for k in ("n_cpu_moe", "ubatch", "context")})
        fitted = placement.fitted_plan(self.NAME, cfg, os.path.join(self.tmp, "llama-server"))
        self.assertEqual((fitted["context"], fitted["ubatch"], fitted["n_cpu_moe"], fitted["fits"]), (16384, 128, 9, True))
        self.assertEqual(server.Backend(cfg, lambda m: None).context(self.NAME), 16384, "what the agents are told")

    def test_a_basalt_model_is_tuned_on_basalt_with_the_headroom_as_its_reserve(self):
        # a .basalt pack: llama.cpp never reads it (it is not a GGUF); Basalt is measured once, at the plan's context, after its load
        folder = os.path.join(self.tmp, "models")
        catalogue.add_custom(folder, "pack", {"repo": "u/r", "revision": "a" * 40, "file": "Pack-NVFP4.basalt", "size": 46 * 10 ** 9,
                                              "sha256": "b" * 64, "layers": 1, "kv_heads": 1, "head_dim": 1, "context": 262144,
                                              "trained_context": 262144, "backend": "basalt",
                                              "source": "https://huggingface.co/u/r/blob/x/Pack-NVFP4.basalt"})
        self.addCleanup(catalogue.MODELS.pop, "pack", None)
        open(catalogue.path("pack", folder), "w").close()
        pl = placement.plan_for("pack", config.load({}), device="gpu")
        self.assertEqual((pl["engine"], pl["gpu_mb"]), ("basalt", 12288 - plan.DEFAULT_HEADROOM_MB), "up to the headroom, not an estimate")
        fake = models_support.write_fake_basalt(self.tmp)

        def tune_pack(**env):
            p = subprocess.Popen([sys.executable, "-B", "-m", "swarmbox_models", "tune", "pack"], stdin=subprocess.DEVNULL,
                                 stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True,
                                 env=dict(os.environ, PYTHONPATH="%s:%s" % (LIB, SCRIPTS), SWARMBOX_TEST_LIB=SCRIPTS,
                                          SWARMBOX_TEST_GPU_COMPUTE_CAP="12.0", SWARMBOX_TEST_BASALT_BIN=fake, **env))
            return p, p.communicate(timeout=120)[1]

        # a pack newer than the engine: Basalt's own reason, on its standard output, is what the page shows
        p, err = tune_pack(FAKE_BASALT_ERROR="expert layout: layer 0 blob is 1769488 B but its formats make 2764816")
        self.assertEqual(p.returncode, 1, err)
        self.assertIn("Basalt cannot load pack: expert layout: layer 0 blob is 1769488 B but its formats make 2764816 "
                      "(the engine may need a newer Basalt)", err)
        os.unlink(os.path.join(self.tmp, "llama.log"))
        p, err = tune_pack(FAKE_GPU_USED_MB="10100", FAKE_BASALT_LOAD_S="0.3")
        self.assertEqual(p.returncode, 0, err)
        self.assertIn("config 1/1", err)
        self.assertNotIn("llama.cpp", err)
        with open(os.path.join(self.tmp, "llama.log")) as f:
            started = [json.loads(line) for line in f]
        self.assertEqual(len(started), 1, "Basalt only, once")
        self.assertEqual(started[0]["engine"], {"vram-reserve-mib": plan.DEFAULT_HEADROOM_MB}, "the expert tiers are Basalt's own choice")
        self.assertNotIn("kv", started[0]["models"][0])
        got = params.of(folder, "pack")
        self.assertEqual((got["tuned"]["gen_tps"], got["tuned"]["prefill_tps"], got["context"]), (140.0, 3000, pl["context"]))
        self.assertNotIn("ubatch", got, "a llama.cpp batch means nothing to Basalt")

    def tune(self, *args, **env):
        return subprocess.Popen([sys.executable, "-B", "-m", "swarmbox_models", "tune", self.NAME, *args], stdin=subprocess.DEVNULL,
                                stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True,
                                env=dict(os.environ, PYTHONPATH="%s:%s" % (LIB, SCRIPTS), SWARMBOX_TEST_LIB=SCRIPTS, **env))

    def test_a_configuration_that_fills_the_gpu_or_crawls_is_given_up_on_and_the_page_gets_each_step(self):
        n0 = placement.plan_for(self.NAME, config.load({}), device="gpu")["n_cpu_moe"]
        # quick: n0 crawls (4 tokens/s) with ub 512 and 1024, and with ub 2048 leaves 88 MB free (on WSL2 the rest goes to RAM); n0-1
        # fills the GPU too: nothing is kept (paced, so that a step lasts long enough for the GPU memory to be seen)
        p = self.tune("--quick", "--progress-json", FAKE_GPU_USED_MB=str(11400 + 400 * n0), FAKE_SLOW_MOE=str(n0), FAKE_STREAM_PACED="1")
        _, err = p.communicate(timeout=120)
        self.assertEqual(p.returncode, 1, err)
        self.assertIn("tokens/s: its memory went to RAM, or the CPU does the work", err)
        self.assertIn("the GPU memory filled up", err)
        self.assertIn("no configuration", err)
        states = [json.loads(line.split("@tune ", 1)[1]) for line in err.splitlines() if "@tune " in line]
        self.assertIn("generating", {s["phase"] for s in states}, "the page sees the step")
        self.assertEqual([(c["state"], c["why"]) for c in states[-1]["configs"]], [("slow", "slow"), ("slow", "ram"), ("slow", "slow"), ("slow", "ram")])
        self.assertTrue(all(isinstance(s["elapsed_s"], int) for s in states))
        self.assertNotIn("tuned", params.of(engine.models_dir(), self.NAME))

    def test_cancel_stops_its_llama_server_and_keeps_nothing(self):
        p = self.tune(FAKE_GPU_USED_MB="9000", FAKE_STREAM_TOKENS="100000", FAKE_STREAM_PACED="1")
        for line in p.stderr:
            if "reading the prompt" in line or "generating" in line or "loaded in" in line:
                break
        p.terminate()
        rest = p.communicate(timeout=30)[1]
        self.assertEqual(p.returncode, 130, rest)
        self.assertIn("cancelled: nothing was changed", rest)
        self.assertFalse(placement.tuning(), "the lock is free")
        with open(self.used) as f:
            self.assertEqual(f.read(), "", "its llama-server was stopped (it gives its GPU memory back)")
        self.assertEqual(params.of(engine.models_dir(), self.NAME), {})

    def test_the_next_configuration_waits_for_the_memory_of_the_one_before(self):
        # a driver that gives the memory back late would make the next configuration look as if it filled the GPU
        with open(self.used, "w") as f:
            f.write("9000")
        patcher = mock.patch.object(tune, "POLL_S", 0.05)
        patcher.start()
        self.addCleanup(patcher.stop)
        threading.Timer(0.15, lambda: open(self.used, "w").close()).start()
        said = []
        began = time.monotonic()
        tune.settle(12000, types.SimpleNamespace(say=said.append), wait_s=10)
        self.assertGreaterEqual(time.monotonic() - began, 0.12)
        self.assertEqual(said, [])
        with open(self.used, "w") as f:
            f.write("9000")
        tune.settle(12000, types.SimpleNamespace(say=said.append), wait_s=0.1)
        self.assertIn("9000 less than at the start", said[0], "it goes on, and says why the GPU has less")

    def test_the_service_loads_nothing_while_a_tuning_holds_the_gpu(self):
        os.makedirs(os.path.dirname(placement.tune_lock_path()))
        with open(placement.tune_lock_path(), "w") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            backend = server.Backend(config.load({}), lambda m: None)
            with self.assertRaises(server.LoadError) as cm:
                backend.acquire()
            self.assertEqual(cm.exception.code, "tuning")
        self.assertFalse(placement.tuning())

    def test_diagnose_stderr_and_fatal_probe_or_server_error_stops_immediately(self):
        self.assertEqual(probe.diagnose_stderr("0.00.440.110 E llama_model_load: error loading model vocabulary: unknown pre-tokenizer type: 'qwen4'")["kind"], "unsupported")
        self.assertTrue(probe.diagnose_stderr("error loading model: unknown model architecture: 'foo'")["fatal"])
        self.assertEqual(probe.diagnose_stderr("CUDA error: out of memory")["kind"], "oom_gpu")
        self.assertEqual(probe.diagnose_stderr("std::bad_alloc")["kind"], "oom_ram")
        self.assertEqual(probe.diagnose_stderr("error while handling argument: --spec-type draft-mtp")["flag"], "mtp")
        # fatal error in llama-fit-params stops before launching llama-server
        models_support.write_fit(self.tmp)
        p = self.tune("--progress-json", FAKE_FIT_STDERR="0.00.440.110 E llama_model_load: error loading model vocabulary: unknown pre-tokenizer type: 'qwen4'")
        _, err = p.communicate(timeout=60)
        self.assertEqual(p.returncode, 1)
        self.assertIn("unknown pre-tokenizer type: 'qwen4'", err)
        self.assertNotIn("out of memory?", err)
        self.assertFalse(os.path.exists(self.env["FAKE_LLAMA_LOG"]), "never launched llama-server")
        # without llama-fit-params, a fatal error in llama-server stops on config 1 and skips the rest
        os.unlink(os.path.join(self.tmp, "llama-fit-params"))
        p = self.tune("--progress-json", FAKE_LLAMA_EXIT="1",
                      FAKE_LLAMA_STDERR="llama_model_load: error loading model vocabulary: unknown pre-tokenizer type: 'qwen4'")
        _, err = p.communicate(timeout=60)
        self.assertEqual(p.returncode, 1)
        self.assertIn("unknown pre-tokenizer type: 'qwen4'", err)
        states = [json.loads(line.split("@tune ", 1)[1]) for line in err.splitlines() if "@tune " in line]
        self.assertEqual(states[-1]["configs"][0]["state"], "failed")
        self.assertTrue(all(c["state"] == "skipped" for c in states[-1]["configs"][1:]))

    def test_oom_prunes_heavier_configs_and_backs_off_to_a_fitting_one(self):
        cfg = config.load({})
        base = placement.plan_for(self.NAME, cfg, device="gpu")
        n0 = base["n_cpu_moe"]
        # Every initially planned config (up to n0+4) OOMs on GPU; n0+6 succeeds and fits within budget
        need_moe = min(n0 + 6, 40)
        p = self.tune("--progress-json", FAKE_OOM_BELOW_MOE=str(need_moe),
                      FAKE_GPU_USED_MB=str(9000 + 400 * need_moe), FAKE_STREAM_TOKENS="3")
        _, err = p.communicate(timeout=120)
        self.assertEqual(p.returncode, 0, err)
        states = [json.loads(line.split("@tune ", 1)[1]) for line in err.splitlines() if "@tune " in line]
        self.assertIn("skipped", {c["state"] for c in states[-1]["configs"]}, "heavier configs pruned after OOM")
        self.assertIn("lighter fallback", err)
        got = params.of(engine.models_dir(), self.NAME)
        self.assertGreaterEqual(got["n_cpu_moe"], need_moe)

    def test_probe_search_falls_back_to_q4_kv_and_dense_partial_ngl(self):
        fitter = models_support.write_fit(self.tmp)
        path = catalogue.path(self.NAME, engine.models_dir())
        # 1. q8_0 KV pushes total over budget (6000 + 8192/32 + 128*8192/2048 + 400 = 7168 > 7050), q4_0 fits (7040 <= 7050)
        base = {"device": "gpu", "context": 8192, "n_cpu_moe": 0, "ngl": None, "ubatch": 128, "batch": 2048, "kv": "q8_0", "mtp": False, "threads": None}
        dense_lay = layout(layers=40, moe=0, size_mb=6000, trained=8192)
        with mock.patch.dict(os.environ, {"FAKE_FIT_MODEL_MB": "6000", "FAKE_FIT_COMPUTE_DIV": "2048"}):
            found = probe.search(fitter, path, base, dense_lay, budget=7050, fixed_context=8192, ubatches=(128,))
        self.assertEqual(found["kv"], "q4_0")
        self.assertEqual(len(found["options"]), 1)
        self.assertEqual(found["options"][0]["kv"], "q4_0")
        # 2. Dense model larger than VRAM (20000 MB > 10000 MB budget): binary-searches partial -ngl
        with mock.patch.dict(os.environ, {"FAKE_FIT_MODEL_MB": "20000", "FAKE_FIT_LAYERS": "40", "FAKE_FIT_COMPUTE_DIV": "2048"}):
            found2 = probe.search(fitter, path, base, dense_lay, budget=10000, fixed_context=8192, ubatches=(128,))
        self.assertEqual(len(found2["options"]), 1)
        self.assertIsNotNone(found2["options"][0]["ngl"])
        self.assertLess(found2["options"][0]["ngl"], 40)
        self.assertGreater(found2["options"][0]["ngl"], 10)


def _make_tgz(files):
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w:gz") as tf:
        for name, data, mode in files:
            ti = tarfile.TarInfo(name)
            ti.size = len(data)
            ti.mode = mode
            tf.addfile(ti, io.BytesIO(data))
    return buf.getvalue()


class EngineUpdate(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-engine.")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        os.makedirs(os.path.join(self.tmp, "models"))
        pinned_bin = os.path.join(self.tmp, "engine", "llama-cpp-gpu", "bin")
        os.makedirs(pinned_bin)
        with open(os.path.join(pinned_bin, "llama-server"), "w") as f:
            f.write("#!/bin/sh\necho 'version: 1.1.0'\n")
        os.chmod(os.path.join(pinned_bin, "llama-server"), 0o755)

        main_tgz = _make_tgz([
            ("llama-b12986/llama-server", b"#!/bin/sh\necho 'version: b12986'\n", 0o755),
            ("llama-b12986/llama-fit-params", b"#!/bin/sh\necho 'fit'\n", 0o755),
            ("llama-b12986/libllama.so", b"fake-so", 0o644),
        ])
        cudart_tgz = _make_tgz([("cudart/libcudart.so.12", b"fake-cudart", 0o644)])
        self.bad_sha = False
        self.files = {
            "/dl/llama-b12986-bin-ubuntu-cuda-12.8-x64.tar.gz": main_tgz,
            "/dl/cudart-llama-b12986-bin-ubuntu-cuda-12.8-x64.tar.gz": cudart_tgz,
        }
        test_self = self

        class H(BaseHTTPRequestHandler):
            def log_message(self, *a):
                pass

            def do_GET(self):
                if self.path.startswith("/repos/ggml-org/llama.cpp/releases"):
                    base = "http://127.0.0.1:%d" % self.server.server_address[1]
                    sha1 = "0" * 64 if test_self.bad_sha else hashlib.sha256(main_tgz).hexdigest()
                    sha2 = hashlib.sha256(cudart_tgz).hexdigest()
                    body = json.dumps([
                        {"tag_name": "v1.1.1", "draft": False, "assets": []},   # skipped: no binaries
                        {"tag_name": "b12986", "draft": False, "assets": [
                            {"name": "llama-b12986-bin-ubuntu-cuda-12.8-x64.tar.gz", "size": len(main_tgz),
                             "digest": "sha256:" + sha1, "browser_download_url": base + "/dl/llama-b12986-bin-ubuntu-cuda-12.8-x64.tar.gz"},
                            {"name": "cudart-llama-b12986-bin-ubuntu-cuda-12.8-x64.tar.gz", "size": len(cudart_tgz),
                             "digest": "sha256:" + sha2, "browser_download_url": base + "/dl/cudart-llama-b12986-bin-ubuntu-cuda-12.8-x64.tar.gz"},
                        ]},
                    ]).encode()
                    self.send_response(200)
                    self.send_header("Content-Type", "application/json")
                    self.send_header("Content-Length", str(len(body)))
                    self.end_headers()
                    self.wfile.write(body)
                    return
                if self.path in test_self.files:
                    data = test_self.files[self.path]
                    self.send_response(200)
                    self.send_header("Content-Length", str(len(data)))
                    self.end_headers()
                    self.wfile.write(data)
                    return
                self.send_response(404)
                self.end_headers()

        self.srv = ThreadingHTTPServer(("127.0.0.1", 0), H)
        # a short poll: shutdown() waits for the loop to see it (half a second by default, in every test)
        threading.Thread(target=self.srv.serve_forever, kwargs={"poll_interval": 0.02}, daemon=True).start()
        self.addCleanup(self.srv.shutdown)
        self.addCleanup(self.srv.server_close)
        self.gh_url = "http://127.0.0.1:%d" % self.srv.server_address[1]
        self.env = {"PATH": os.environ["PATH"], "HOME": self.tmp, "PYTHONPATH": "%s:%s" % (LIB, SCRIPTS),
                    "SWARMBOX_TEST_LIB": SCRIPTS, "SWARMBOX_TEST_MODELS_PREFIX": self.tmp,
                    "SWARMBOX_TEST_GPU_FREE_MB": "12000", "SWARMBOX_TEST_GPU_TOTAL_MB": "12288",
                    "SWARMBOX_TEST_ARCH": "x86_64", "SWARMBOX_TEST_GH_URL": self.gh_url,
                    "SB_RUN_DIR": os.path.join(self.tmp, "run"), "SWARMBOX_TEST_MODELS_PORT": held_port(self)}

    def cli(self, *args):
        return subprocess.run([sys.executable, "-B", "-m", "swarmbox_models", *args], env=self.env,
                              capture_output=True, text=True, timeout=60)

    def test_update_verifies_sha256_switches_binary_and_resets_to_pinned(self):
        fit_cache = os.path.join(self.tmp, "models", ".fit-qwen3-8b.json")
        with open(fit_cache, "w") as f:
            f.write("{}")
        p = self.cli("engine", "update", "--progress-json")
        self.assertEqual(p.returncode, 0, p.stderr)
        events = [json.loads(line.split("@engine ", 1)[1]) for line in p.stderr.splitlines() if "@engine " in line]
        self.assertEqual([e["phase"] for e in events][0], "checking")
        self.assertIn("downloading", {e["phase"] for e in events})
        self.assertIn("extracting", {e["phase"] for e in events})
        self.assertIn("verifying", {e["phase"] for e in events})
        self.assertEqual(events[-1]["phase"], "done")
        self.assertEqual(events[-1]["pct"], 100)
        out = json.loads(p.stdout)
        self.assertEqual((out["source"], out["version"]), ("custom", "b12986"))
        self.assertFalse(os.path.exists(fit_cache), "fit cache cleared after engine update")
        st = json.loads(self.cli("status", "--json").stdout)
        self.assertEqual((st["engine_info"]["gpu"]["source"], st["engine_info"]["gpu"]["version"]), ("custom", "b12986"))
        with mock.patch.dict(os.environ, self.env, clear=False):
            os.environ.pop("SWARMBOX_TEST_LLAMA_SERVER", None)
            self.assertIn(".engine/gpu/bin/llama-server", engine.server_bin("gpu"))
            self.assertIn(".engine/gpu/bin", engine.env("gpu").get("LD_LIBRARY_PATH", ""))
            self.assertTrue(os.path.isfile(os.path.join(engine.custom_dir("gpu"), "bin", "libcudart.so.12")))
        p2 = self.cli("engine", "reset")
        self.assertEqual(p2.returncode, 0, p2.stderr)
        out2 = json.loads(p2.stdout)
        self.assertEqual((out2["removed"], out2["source"], out2["version"]), (True, "pinned", engine.PINNED_VERSION))

    def test_bad_sha256_is_refused_and_keeps_pinned_engine(self):
        self.bad_sha = True
        p = self.cli("engine", "update")
        self.assertEqual(p.returncode, 1)
        self.assertIn("SHA-256 mismatch", p.stderr)
        st = json.loads(self.cli("status", "--json").stdout)
        self.assertEqual(st["engine_info"]["gpu"]["source"], "pinned")

    def test_backend_registry_and_spawn_spec_contract(self):
        be = backends.get()
        self.assertEqual(be.name, "llamacpp")
        self.assertIs(backends.for_model("Qwen4.gguf"), be)
        self.assertIs(backends.for_model({"file": "Qwen4.gguf"}), be)
        with self.assertRaisesRegex(backends.UnknownBackend, "unknown engine backend: nonexistent"):
            backends.get("nonexistent")
        pl = {"device": "cpu", "context": 8192, "n_cpu_moe": 0, "ngl": 0, "ubatch": 512, "batch": 2048, "kv": "f16", "mtp": False, "threads": 4}
        spec = be.spawn_spec(pl, "/bin/llama-server", "/m.gguf", 18080, "m")
        self.assertEqual(spec["argv"][0], "/bin/llama-server")
        self.assertEqual(spec["env"], {})
        self.assertIsNone(spec["cleanup"])

    def test_basalt_backend_blackwell_detection_update_spawn_and_remove(self):
        basalt_tgz = _make_tgz([
            ("basalt-v0.6.2-linux-x64/bin/basalt", b"#!/bin/sh\necho 'basalt v0.6.2'\n", 0o755),
            ("basalt-v0.6.2-linux-x64/requirements.txt", b"\n", 0o644),
        ])
        self.files["/dl/basalt-v0.6.2-linux-x64.tar.gz"] = basalt_tgz
        # Serve basalt releases from the same fake GitHub server
        old_do_get = self.srv.RequestHandlerClass.do_GET

        def basalt_do_get(handler):
            if handler.path.startswith("/repos/jesdga95/basalt/releases"):
                base = "http://127.0.0.1:%d" % handler.server.server_address[1]
                sha = hashlib.sha256(basalt_tgz).hexdigest()
                body = json.dumps([{"tag_name": "v0.6.2", "draft": False, "assets": [
                    {"name": "basalt-v0.6.2-linux-x64.tar.gz", "size": len(basalt_tgz),
                     "digest": "sha256:" + sha, "browser_download_url": base + "/dl/basalt-v0.6.2-linux-x64.tar.gz"},
                ]}]).encode()
                handler.send_response(200)
                handler.send_header("Content-Type", "application/json")
                handler.send_header("Content-Length", str(len(body)))
                handler.end_headers()
                handler.wfile.write(body)
                return
            old_do_get(handler)

        self.srv.RequestHandlerClass.do_GET = basalt_do_get
        self.addCleanup(setattr, self.srv.RequestHandlerClass, "do_GET", old_do_get)
        # Format routing & HF ref parsing
        self.assertEqual(backends.for_model("Qwen3.6-35B-A3B.basalt").name, "basalt")
        self.assertEqual(hf.parse_ref("https://huggingface.co/jesdga/Qwen3.6-Basalt/blob/main/Qwen3.6.basalt")[2], "Qwen3.6.basalt")
        self.assertEqual(hf.default_name("Qwen3.6-NVFP4.basalt"), "qwen3.6-nvfp4")
        # Non-Blackwell GPU is refused
        non_bw = dict(self.env, SWARMBOX_TEST_GPU_COMPUTE_CAP="8.9", SWARMBOX_TEST_BASALT_SKIP_VENV="1")
        p_no = subprocess.run([sys.executable, "-B", "-m", "swarmbox_models", "engine", "update", "--backend", "basalt"],
                              env=non_bw, capture_output=True, text=True, timeout=60)
        self.assertEqual(p_no.returncode, 1)
        self.assertIn("Blackwell", p_no.stderr)
        # Blackwell GPU (12.0) installs basalt, emits progress JSON, spawns v2 config with cleanup, and removes cleanly
        bw = dict(self.env, SWARMBOX_TEST_GPU_COMPUTE_CAP="12.0", SWARMBOX_TEST_BASALT_SKIP_VENV="1")
        p_ok = subprocess.run([sys.executable, "-B", "-m", "swarmbox_models", "engine", "update", "--backend", "basalt", "--progress-json"],
                              env=bw, capture_output=True, text=True, timeout=60)
        self.assertEqual(p_ok.returncode, 0, p_ok.stderr)
        out = json.loads(p_ok.stdout)
        self.assertEqual((out["backend"], out["installed"], out["version"]), ("basalt", True, "v0.6.2"))
        st = json.loads(subprocess.run([sys.executable, "-B", "-m", "swarmbox_models", "status", "--json"],
                                       env=bw, capture_output=True, text=True, timeout=60).stdout)
        self.assertEqual((st["basalt"]["installed"], st["basalt"]["version"], st["basalt"]["supported"]), (True, "v0.6.2", True))
        with mock.patch.dict(os.environ, bw, clear=False):
            be = backends.get("basalt")
            spec = be.spawn_spec({"context": 65536, "kv": "q8_0", "kv_set": True, "headroom_mb": 2048}, be.server_bin("gpu"),
                                 "/tmp/m.basalt", 18090, "m")
            cfg_path = spec["argv"][spec["argv"].index("--config") + 1]
            with open(cfg_path) as f:
                cfg_data = json.load(f)
            self.assertEqual((cfg_data["version"], cfg_data["server"]["port"], cfg_data["models"][0]["kv"],
                              cfg_data["engine"]["vram-reserve-mib"]), (2, 18090, "int8", 2048))
            spec["cleanup"]()
            self.assertFalse(os.path.exists(cfg_path))
            # a KV left on auto is the model's own (each model takes its own formats), and a reserve below Basalt's floor is raised
            spec = be.spawn_spec({"context": 65536, "kv": "q8_0", "kv_set": False, "headroom_mb": 0}, be.server_bin("gpu"),
                                 "/tmp/m.basalt", 18090, "m")
            cfg_path = spec["argv"][spec["argv"].index("--config") + 1]
            with open(cfg_path) as f:
                cfg_data = json.load(f)
            spec["cleanup"]()
            self.assertEqual(("kv" in cfg_data["models"][0], cfg_data["engine"]["vram-reserve-mib"]), (False, 256))
        p_rm = subprocess.run([sys.executable, "-B", "-m", "swarmbox_models", "engine", "reset", "--backend", "basalt"],
                              env=bw, capture_output=True, text=True, timeout=60)
        self.assertEqual(p_rm.returncode, 0, p_rm.stderr)
        self.assertTrue(json.loads(p_rm.stdout)["removed"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
