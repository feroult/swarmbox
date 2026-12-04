"""local-models: a .gguf of Hugging Face added by its address (swarmbox-models add, hf.py, gguf.py).

The reference forms and what is refused before any request; the header of a GGUF (and one cut short, as the first megabytes of a
download are); then the command against a stand-in for the Hub (its revision and tree API, files served with Range): pinned to the
commit, its header read before the download, downloaded and checked, recorded, accepted by models.model, listed, and removed whole;
a model split in parts added from the address of any part, each part pinned and kept under the names llama.cpp looks for, a part
that is missing downloaded again alone; a gated repository, a file that is not the one the Hub described, a split model with a part
missing on the Hub and a name of the catalogue leave nothing behind. Downloads: a dropped connection told as one and resumed with a
Range (the checksum still over the whole file), a server that ignores the Range, a .part too long or not the file, the free space
checked first and a full disk, each network failure as one sentence, and SIGTERM keeping the .part.

No network, no GPU. Run: python3 -W error tests/fast/test_models_add.py
"""
import errno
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
import time
import unittest
import urllib.error
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import models_support  # noqa: E402
from models_support import LIB, SCRIPTS  # noqa: E402

from swarmbox_models import catalogue, gguf, hf, search  # noqa: E402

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


class Download(unittest.TestCase):
    """catalogue.fetch against a stand-in for the Hub that can drop the connection halfway, ignore a Range, refuse with a status, or
    stall: a download resumes from its .part with the checksum over the whole file, a short read is told as one, the space is checked
    first, and each network failure is one plain sentence."""

    SIZE = 300000

    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-models-dl.")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.folder = os.path.join(self.tmp, "models")
        self.data = bytes(range(256)) * (self.SIZE // 256) + b"z" * (self.SIZE % 256)
        self.mode = "whole"   # whole | drop (half, then the connection ends) | stall (half, then nothing) | norange | <HTTP status>
        self.ranges, self.release = [], threading.Event()
        self.addCleanup(self.release.set)
        test = self

        class Hub(http.server.BaseHTTPRequestHandler):
            def log_message(self, *a):
                pass

            def do_GET(self):
                rng = self.headers.get("Range")
                if not self.path.startswith(("/o/", "/api/")):   # a stray probe of another test on this port
                    self.send_error(404)
                    return
                test.ranges.append(rng)
                if test.mode.isdigit():
                    self.send_response(int(test.mode))
                    self.send_header("Content-Length", "0")
                    self.end_headers()
                    return
                body, start = test.data, 0
                if rng and test.mode != "norange":
                    start = int(rng.split("=")[1].split("-")[0])
                    self.send_response(206)
                    self.send_header("Content-Range", "bytes %d-%d/%d" % (start, len(body) - 1, len(body)))
                else:
                    self.send_response(200)
                self.send_header("Content-Length", str(len(body) - start))
                self.end_headers()
                if test.mode in ("drop", "stall") and not rng:
                    self.wfile.write(body[:len(body) // 2])
                    self.wfile.flush()
                    if test.mode == "stall":
                        test.release.wait(20)
                    return
                self.wfile.write(body[start:])

        httpd = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Hub)
        httpd.daemon_threads = True
        threading.Thread(target=httpd.serve_forever, kwargs={"poll_interval": 0.02}, daemon=True).start()
        self.addCleanup(lambda: (httpd.shutdown(), httpd.server_close()))
        self.hub = "http://127.0.0.1:%d" % httpd.server_address[1]
        self.entry = {"repo": "o/tiny-GGUF", "revision": COMMIT, "file": "Tiny.gguf", "size": self.SIZE,
                      "sha256": hashlib.sha256(self.data).hexdigest(), "layers": 1, "kv_heads": 1, "head_dim": 1, "context": 4096,
                      "source": "https://huggingface.co/o/tiny-GGUF/blob/%s/Tiny.gguf" % COMMIT}
        patcher = mock.patch.dict(catalogue.MODELS, {"tiny": dict(self.entry, custom=True)})
        patcher.start()
        self.addCleanup(patcher.stop)
        env = mock.patch.dict(os.environ, {"SWARMBOX_TEST_HF_URL": self.hub})
        env.start()
        self.addCleanup(env.stop)
        self.dest = os.path.join(self.folder, "user-tiny.gguf")
        self.part = self.dest + ".part"

    def fetch(self):
        catalogue.fetch("tiny", self.folder)

    def failure(self):
        with self.assertRaises(catalogue.ModelError) as cm:
            self.fetch()
        return str(cm.exception)

    def test_a_dropped_connection_is_told_as_one_and_the_next_run_resumes_with_a_range(self):
        self.mode = "drop"
        msg = self.failure()
        self.assertIn("the connection to Hugging Face was lost at", msg)
        self.assertIn("run it again to resume", msg)
        self.assertNotIn("pinned", msg)
        self.assertEqual(os.path.getsize(self.part), self.SIZE // 2, "the bytes received are kept")
        self.fetch()
        self.assertEqual(self.ranges, [None, "bytes=%d-" % (self.SIZE // 2)])
        with open(self.dest, "rb") as f:
            self.assertEqual(f.read(), self.data)
        self.assertFalse(os.path.exists(self.part))

    def test_a_server_that_ignores_the_range_starts_over_cleanly(self):
        os.makedirs(self.folder)
        with open(self.part, "wb") as f:
            f.write(b"\xff" * 1000)   # not the start of the file: the whole file comes again and replaces it
        self.mode = "norange"
        self.fetch()
        self.assertEqual(self.ranges, ["bytes=1000-"])
        with open(self.dest, "rb") as f:
            self.assertEqual(f.read(), self.data)

    def test_a_part_longer_than_the_file_is_discarded(self):
        os.makedirs(self.folder)
        with open(self.part, "wb") as f:
            f.write(b"\0" * (self.SIZE + 1))
        self.fetch()
        self.assertEqual(self.ranges, [None], "asked whole, no range")
        with open(self.dest, "rb") as f:
            self.assertEqual(f.read(), self.data)

    def test_a_part_that_is_not_the_file_fails_the_checksum_over_the_whole_file_and_is_deleted(self):
        os.makedirs(self.folder)
        with open(self.part, "wb") as f:
            f.write(b"\xff" * 1000)
        msg = self.failure()
        self.assertIn("is not the pinned file", msg)
        self.assertEqual(os.listdir(self.folder), [])

    def test_the_free_space_is_checked_before_the_first_byte_and_a_full_disk_says_the_same(self):
        os.makedirs(self.folder)
        with mock.patch.object(catalogue.shutil, "disk_usage", return_value=shutil._ntuple_diskusage(10 ** 9, 10 ** 9, 1000)):
            msg = self.failure()
        self.assertIn("needs 0.3 MB, 0.0 MB free in %s" % self.folder, msg)
        self.assertEqual((self.ranges, os.listdir(self.folder)), ([], []), "nothing asked, nothing written")

        real_open = open

        def full(path, mode="r", *a, **kw):
            f = real_open(path, mode, *a, **kw)
            if path == self.part and mode in ("wb", "ab"):
                def write(_):
                    raise OSError(errno.ENOSPC, os.strerror(errno.ENOSPC))
                f.write = write
            return f
        with mock.patch.object(catalogue, "open", full, create=True):
            msg = self.failure()
        self.assertIn("free in %s" % self.folder, msg)
        self.assertNotIn("Errno", msg)

    def test_each_network_failure_is_one_plain_sentence(self):
        closed = free_port()
        cases = [
            ("refused", {"hub": "http://127.0.0.1:%d" % closed}, "Hugging Face is not reachable (connection refused)"),
            ("dns", {"raise": urllib.error.URLError(socket.gaierror(-2, "Name or service not known"))}, "its name does not resolve"),
            ("timeout", {"raise": urllib.error.URLError(socket.timeout("timed out"))}, "did not answer in time"),
            ("timeout-read", {"raise": socket.timeout("timed out")}, "did not answer in time"),
            ("401", {"mode": "401"}, "needs a Hugging Face login"),
            ("403", {"mode": "403"}, "needs a Hugging Face login"),
            ("404", {"mode": "404"}, "on Hugging Face"),
            ("429", {"mode": "429"}, "Hugging Face is rate-limiting: try again in a minute"),
            ("503", {"mode": "503"}, "try again later"),
        ]
        calls = {"fetch": (self.fetch, catalogue.ModelError), "hf": (lambda: hf.resolve("o/tiny-GGUF", "main", "Tiny.gguf"), hf.HfError),
                 "search": (lambda: search.search("tiny"), search.SearchError)}
        for name, how, words in cases:
            for call, (fn, error) in calls.items():
                with self.subTest(case=name, call=call):
                    self.mode = how.get("mode", "whole")
                    env = {"SWARMBOX_TEST_HF_URL": how.get("hub", self.hub)}
                    patch = mock.patch("urllib.request.urlopen", side_effect=how["raise"]) if "raise" in how else mock.patch.dict({})
                    with mock.patch.dict(os.environ, env), patch, self.assertRaises(error) as cm:
                        fn()
                    msg = str(cm.exception)
                    self.assertIn(words, msg)
                    for raw in ("urlopen error", "Errno", "HTTP Error", "<"):
                        self.assertNotIn(raw, msg)
                    self.assertEqual(msg.count("\n"), 0)

    def test_sigterm_stops_a_download_cleanly_and_keeps_what_it_received(self):
        prefix = os.path.join(self.tmp, "prefix")
        models = os.path.join(prefix, "models")
        os.makedirs(models)
        with open(os.path.join(models, "user-models.json"), "w") as f:
            json.dump({"tiny": self.entry}, f)
        env = {"PATH": os.environ["PATH"], "HOME": self.tmp, "PYTHONPATH": "%s:%s" % (LIB, SCRIPTS), "SWARMBOX_TEST_LIB": SCRIPTS,
               "SWARMBOX_TEST_MODELS_PREFIX": prefix, "SWARMBOX_TEST_HF_URL": self.hub, "SWARMBOX_TEST_GPU_FREE_MB": "none",
               "SWARMBOX_TEST_MODELS_PORT": str(free_port()), "SB_RUN_DIR": os.path.join(self.tmp, "run")}
        part = os.path.join(models, "user-tiny.gguf.part")
        self.mode = "stall"
        p = subprocess.Popen([sys.executable, "-B", "-m", "swarmbox_models", "fetch", "tiny"], env=env, cwd=self.tmp,
                             stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        self.addCleanup(lambda: p.poll() is None and (p.kill(), p.communicate()))
        deadline = time.monotonic() + 20
        while not (os.path.exists(part) and os.path.getsize(part) == self.SIZE // 2) and time.monotonic() < deadline:
            time.sleep(0.02)
        self.assertEqual(os.path.getsize(part), self.SIZE // 2)
        p.terminate()
        out, err = p.communicate(timeout=20)
        self.assertEqual(p.returncode, 130, err)
        self.assertNotIn("Traceback", err)
        self.assertIn("run it again to resume", err)
        self.assertEqual(os.path.getsize(part), self.SIZE // 2, "the .part stays for the next run")
        self.release.set()
        self.mode = "whole"
        r = subprocess.run([sys.executable, "-B", "-m", "swarmbox_models", "fetch", "tiny"], env=env, cwd=self.tmp, capture_output=True,
                           text=True, timeout=60)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.ranges[-1], "bytes=%d-" % (self.SIZE // 2), (self.ranges, r.stderr))
        self.assertEqual(sorted(os.listdir(models)), ["user-models.json", "user-tiny.gguf"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
