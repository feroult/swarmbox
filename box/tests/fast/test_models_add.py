"""local-models: a .gguf of Hugging Face added by its address (swarmbox-models add, hf.py, gguf.py).

The reference forms and what is refused before any request; the header of a GGUF (and one cut short, as the first megabytes of a
download are); then the command against a stand-in for the Hub (its revision and tree API, files served with Range): pinned to the
commit, its header read before the download, downloaded and checked, recorded, accepted by models.model, listed, and removed whole;
a model split in parts added from the address of any part, each part pinned and kept under the names llama.cpp looks for, a part
that is missing downloaded again alone; a gated repository, a file that is not the one the Hub described, a split model with a part
missing on the Hub and a name of the catalogue leave nothing behind.

No network, no GPU. Run: python3 -W error tests/fast/test_models_add.py
"""
import hashlib
import http.server
import io
import json
import os
import shutil
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import models_support  # noqa: E402
from models_support import LIB, SCRIPTS  # noqa: E402

from swarmbox_models import catalogue, gguf, hf  # noqa: E402

COMMIT = "a" * 40


def gguf_file(kv, pad=0):
    """A GGUF 3 header with the key/values `kv` [(key, value)]: an int is a u32, a str a string, a list of str a string array."""
    def s(x):
        b = x.encode()
        return struct.pack("<Q", len(b)) + b
    out = b"GGUF" + struct.pack("<IQQ", 3, 0, len(kv))
    for key, v in kv:
        out += s(key)
        if isinstance(v, int):
            out += struct.pack("<II", 4, v)
        elif isinstance(v, str):
            out += struct.pack("<I", 8) + s(v)
        else:
            out += struct.pack("<IIQ", 9, 8, len(v)) + b"".join(s(x) for x in v)
    return out + b"\0" * pad


QWEN = [("general.architecture", "qwen3"), ("general.name", "Tiny"), ("tokenizer.ggml.tokens", ["a", "bb", "ccc"] * 1000),
        ("qwen3.block_count", 28), ("qwen3.context_length", 40960), ("qwen3.embedding_length", 1024),
        ("qwen3.attention.head_count", 16), ("qwen3.attention.head_count_kv", 8), ("qwen3.attention.key_length", 128)]


class Reference(unittest.TestCase):
    def test_the_forms_of_an_address_and_what_is_refused_before_any_request(self):
        want = ("o/r-GGUF", "main", "m-Q4_K_M.gguf")
        for ref in ("https://huggingface.co/o/r-GGUF/blob/main/m-Q4_K_M.gguf", "huggingface.co/o/r-GGUF/resolve/main/m-Q4_K_M.gguf?download=true",
                    "https://hf.co/o/r-GGUF/blob/main/m-Q4_K_M.gguf", "o/r-GGUF/m-Q4_K_M.gguf"):
            self.assertEqual(hf.parse_ref(ref), want, ref)
        self.assertEqual(hf.parse_ref("https://huggingface.co/o/r/blob/v1.0/sub/x.gguf"), ("o/r", "v1.0", "sub/x.gguf"))
        for ref, why in (("https://huggingface.co/o/r", "not of a repository"), ("https://huggingface.co/o/r/blob/main/x.safetensors", "GGUF only"),
                         ("o/r/x-00001-of-00001.gguf", "split model the box takes"), ("o/r/../x.gguf", "is not a name"),
                         ("https://huggingface.co/datasets/o/r/blob/main/x.gguf", "not a dataset"), ("o/r/a b.gguf", "address")):
            with self.assertRaises(hf.HfError, msg=ref) as cm:
                hf.parse_ref(ref)
            self.assertIn(why, str(cm.exception), ref)
        self.assertEqual(hf.parse_ref("o/r/Q4/x-00002-of-00003.gguf"), ("o/r", "main", "Q4/x-00001-of-00003.gguf"), "any part names the model")
        self.assertEqual(hf.default_name("sub/Qwen3-0.6B-Q8_0.gguf"), "qwen3-0.6b-q8_0")
        self.assertEqual(hf.default_name("Q4/Big-Q4_K_M-00001-of-00002.gguf"), "big-q4_k_m")


class Header(unittest.TestCase):
    def test_the_shape_from_the_header_and_from_a_header_cut_short(self):
        data = gguf_file(QWEN)
        self.assertEqual(gguf.shape(gguf.read_meta(io.BytesIO(data))),
                         {"arch": "qwen3", "layers": 28, "kv_heads": 8, "head_dim": 128, "trained_context": 40960})
        cut = data[:data.index(b"qwen3.attention.head_count")]
        self.assertIsNone(gguf.shape(gguf.read_meta(io.BytesIO(cut))), "a cut header gives what it has, not a guess")
        no_key_length = [kv for kv in QWEN if kv[0] != "qwen3.attention.key_length"]
        self.assertEqual(gguf.shape(gguf.read_meta(io.BytesIO(gguf_file(no_key_length))))["head_dim"], 1024 // 16)
        for bad in (b"PK\x03\x04" + b"\0" * 40, b"GGUF" + struct.pack("<I", 9) + b"\0" * 40):
            with self.assertRaises(gguf.GgufError):
                gguf.read_meta(io.BytesIO(bad))


def free_port():
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    port = s.getsockname()[1]
    s.close()
    return port


class Add(unittest.TestCase):
    """swarmbox-models add against a stand-in Hub: REPOS maps a repository to (gated, {path: (bytes served, bytes described)})."""

    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-models-add.")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.prefix = os.path.join(self.tmp, "prefix")
        os.makedirs(os.path.join(self.prefix, "models"))
        good = gguf_file(QWEN, pad=3000)
        second = gguf_file([("split.no", 1), ("split.count", 2)], pad=2000)
        self.repos = {"o/tiny-GGUF": (False, {"Tiny-Q8_0.gguf": (good, good), "sub/Bad.gguf": (good + b"x", good),
                                              "Q4/Tiny-Q4-00001-of-00002.gguf": (good, good), "Q4/Tiny-Q4-00002-of-00002.gguf": (second, second),
                                              "Q2/Gap-00001-of-00003.gguf": (good, good), "Q2/Gap-00003-of-00003.gguf": (second, second)}),
                      "o/locked": ("manual", {"L.gguf": (good, good)})}
        self.requests = []
        test = self

        class Hub(http.server.BaseHTTPRequestHandler):
            def log_message(self, *a):
                pass

            def send(self, code, body, ctype="application/json"):
                self.send_response(code)
                self.send_header("Content-Type", ctype)
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

            def do_GET(self):
                test.requests.append(self.path)
                p = self.path.split("?")[0].strip("/").split("/")
                if p[:2] == ["api", "models"]:
                    repo = "/".join(p[2:4])
                    if repo not in test.repos:
                        return self.send(404, b"{}")
                    gated, files = test.repos[repo]
                    if p[4] == "revision":
                        return self.send(200, json.dumps({"sha": COMMIT, "gated": gated, "private": False}).encode())
                    folder = "/".join(p[6:])
                    tree = [{"type": "file", "path": f, "size": len(d), "lfs": {"oid": hashlib.sha256(d).hexdigest(), "size": len(d)}}
                            for f, (_, d) in files.items() if (f.rsplit("/", 1)[0] if "/" in f else "") == folder]
                    return self.send(200, json.dumps(tree).encode())
                repo, path = "/".join(p[:2]), "/".join(p[4:])
                gated, files = test.repos.get(repo, (False, {}))
                if gated:
                    return self.send(401, b"{}")
                if path not in files:
                    return self.send(404, b"")
                body = files[path][0]
                rng = self.headers.get("Range")
                if rng:
                    a, b = rng.split("=")[1].split("-")
                    body = body[int(a):int(b) + 1]
                    self.send_response(206)
                else:
                    self.send_response(200)
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

        httpd = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Hub)
        threading.Thread(target=httpd.serve_forever, kwargs={"poll_interval": 0.02}, daemon=True).start()
        self.addCleanup(lambda: (httpd.shutdown(), httpd.server_close()))
        self.env = {"PATH": os.environ["PATH"], "HOME": self.tmp, "PYTHONPATH": "%s:%s" % (LIB, SCRIPTS), "SWARMBOX_TEST_LIB": SCRIPTS,
                    "SWARMBOX_TEST_MODELS_PREFIX": self.prefix, "SWARMBOX_TEST_HF_URL": "http://127.0.0.1:%d" % httpd.server_address[1],
                    "SWARMBOX_TEST_GPU_FREE_MB": "none", "SWARMBOX_TEST_MODELS_PORT": str(free_port()), "SB_RUN_DIR": os.path.join(self.tmp, "run")}

    def cli(self, *args, **env):
        return subprocess.run([sys.executable, "-B", "-m", "swarmbox_models", *args], env=dict(self.env, **env), capture_output=True,
                              text=True, timeout=60, cwd=self.tmp)

    def left(self):
        return sorted(os.listdir(os.path.join(self.prefix, "models")))

    def test_added_pinned_checked_listed_chosen_and_removed_whole(self):
        p = self.cli("add", "https://huggingface.co/o/tiny-GGUF/blob/main/Tiny-Q8_0.gguf")
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertIn("qwen3", p.stderr)
        self.assertTrue(any("Range" not in r and "/resolve/" + COMMIT in r for r in self.requests), "downloaded at the pinned commit")
        self.assertEqual(self.left(), ["user-models.json", "user-tiny-q8_0.gguf"])
        with open(os.path.join(self.prefix, "models", "user-models.json")) as f:
            entry = json.load(f)["tiny-q8_0"]
        self.assertEqual((entry["revision"], entry["layers"], entry["kv_heads"], entry["head_dim"], entry["context"]), (COMMIT, 28, 8, 128, 40960))
        st = json.loads(self.cli("status", "--json", SWARMBOX_MODELS_MODEL="tiny-q8_0").stdout)
        self.assertEqual(st["model"], "tiny-q8_0", "models.model accepts the user's model")
        [mine] = [m for m in st["models"] if m["custom"]]
        self.assertEqual((mine["name"], mine["downloaded"]), ("tiny-q8_0", True))
        self.assertIn("(added: https://huggingface.co/o/tiny-GGUF/blob/%s/Tiny-Q8_0.gguf)" % COMMIT, self.cli("list").stdout)
        self.assertEqual(self.cli("add", "o/tiny-GGUF/Tiny-Q8_0.gguf").returncode, 0, "added already: nothing to do")
        self.assertEqual(self.cli("remove", "tiny-q8_0").returncode, 0)
        self.assertEqual(self.left(), ["user-models.json"])
        self.assertNotIn("tiny-q8_0", self.cli("list").stdout)

    def test_a_split_model_added_from_any_part_kept_whole_resumed_by_part_and_removed_whole(self):
        p = self.cli("add", "https://huggingface.co/o/tiny-GGUF/blob/main/Q4/Tiny-Q4-00002-of-00002.gguf")
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertIn("in 2 parts", p.stderr)
        self.assertEqual(self.left(), ["user-models.json", "user-tiny-q4-00001-of-00002.gguf", "user-tiny-q4-00002-of-00002.gguf"])
        with open(os.path.join(self.prefix, "models", "user-models.json")) as f:
            entry = json.load(f)["tiny-q4"]
        self.assertEqual(entry["file"], "Q4/Tiny-Q4-00001-of-00002.gguf")
        self.assertEqual([x["file"] for x in entry["parts"]], ["Q4/Tiny-Q4-00001-of-00002.gguf", "Q4/Tiny-Q4-00002-of-00002.gguf"])
        self.assertEqual(entry["size"], sum(x["size"] for x in entry["parts"]))
        [mine] = [m for m in json.loads(self.cli("status", "--json").stdout)["models"] if m["custom"]]
        self.assertEqual((mine["name"], mine["downloaded"], mine["size"]), ("tiny-q4", True, entry["size"]))
        os.unlink(os.path.join(self.prefix, "models", "user-tiny-q4-00002-of-00002.gguf"))
        self.assertFalse(json.loads(self.cli("status", "--json").stdout)["models"][-1]["downloaded"], "a part missing: not downloaded")
        self.requests.clear()
        self.assertEqual(self.cli("fetch", "tiny-q4").returncode, 0)
        self.assertEqual([r.rsplit("/", 1)[-1] for r in self.requests], ["Tiny-Q4-00002-of-00002.gguf"], "only the missing part")
        self.assertEqual(self.cli("remove", "tiny-q4").returncode, 0)
        self.assertEqual(self.left(), ["user-models.json"])

    def test_what_is_refused_leaves_nothing(self):
        for args, why in ((["o/locked/L.gguf"], "needs a Hugging Face login"),
                          (["https://huggingface.co/o/tiny-GGUF/blob/main/sub/Bad.gguf"], "not the pinned file"),
                          (["o/tiny-GGUF/Tiny-Q8_0.gguf", "--name", "qwen3-8b"], "a model of the catalogue"),
                          (["o/tiny-GGUF/Nope.gguf"], "has no file"),
                          (["o/tiny-GGUF/Q2/Gap-00001-of-00003.gguf"], "every part of a split model must be in the same folder")):
            p = self.cli("add", *args)
            self.assertEqual(p.returncode, 1, args)
            self.assertIn(why, p.stderr, args)
            self.assertEqual(self.left(), [], args)
        # an entry written by hand that does not hold (a link that is not the Hub's, a name of the catalogue) is not a model
        entry = {"repo": "o/r", "revision": COMMIT, "file": "x.gguf", "size": 1, "sha256": "b" * 64, "layers": 1, "kv_heads": 1,
                 "head_dim": 1, "context": 1, "source": "javascript:alert(1)"}
        with open(os.path.join(self.prefix, "models", "user-models.json"), "w") as f:
            json.dump({"evil": entry, "qwen3-8b": dict(entry, source="https://huggingface.co/o/r")}, f)
        names = [m["name"] for m in json.loads(self.cli("status", "--json").stdout)["models"]]
        self.assertEqual(names, sorted(catalogue.BUILTIN))


if __name__ == "__main__":
    unittest.main(verbosity=2)
