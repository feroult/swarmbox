"""local-models: finding a GGUF on Hugging Face (swarmbox-models search and files, search.py) against a stand-in for the Hub.

search: the Hub's GGUF repositories for a query, ranked by the score (relevance, popularity, trust), a gated one at 0, and the
query sent as the Hub's search with the gguf filter. files: the models of one repository, a split model's parts as one model (a
model with a part missing, mmproj, imatrix and an MTP head left out), each with its address for `add` and how it fits this box, and
the recommended one.

No network, no GPU. Run: python3 -W error tests/fast/test_models_search.py
"""
import http.server
import json
import os
import sys
import threading
import unittest
import urllib.parse

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import models_support  # noqa: E402,F401

from swarmbox_models import search  # noqa: E402

GB = 10 ** 9
MODELS = [
    {"id": "nobody/qwen-thing-GGUF", "downloads": 50, "likes": 0, "tags": [], "author": "nobody"},
    {"id": "unsloth/Big-7B-GGUF", "downloads": 200000, "likes": 300, "trendingScore": 20, "author": "unsloth",
     "tags": ["gguf", "base_model:Lab/Big-7B"]},
    {"id": "someone/Big-7B-GGUF", "downloads": 300000, "likes": 5, "author": "someone", "cardData": {"base_model": "Lab/Big-7B"}},
    {"id": "Lab/Big-7B-GGUF", "downloads": 0, "likes": 900, "trendingScore": 60, "author": "Lab", "gated": "manual",
     "tags": ["base_model:Lab/Big-7B"]},
]
TREE = [
    {"type": "directory", "path": "Q4"},
    {"type": "file", "path": "Q4/Big-Q4_K_M-00001-of-00002.gguf", "size": 9 * GB},
    {"type": "file", "path": "Q4/Big-Q4_K_M-00002-of-00002.gguf", "size": 3 * GB},
    {"type": "file", "path": "Big-IQ3_XXS.gguf", "size": 7 * GB},
    {"type": "file", "path": "Big-Q2_K.gguf", "size": 4 * GB},
    {"type": "file", "path": "Big-BF16.gguf", "size": 90 * GB},
    {"type": "file", "path": "Q8/Big-Q8_0-00001-of-00003.gguf", "size": 10 * GB},   # parts 2 and 3 missing
    {"type": "file", "path": "mmproj-F16.gguf", "size": GB},
    {"type": "file", "path": "imatrix_unsloth.gguf", "size": GB},
    {"type": "file", "path": "MTP/mtp-Big-Q8_0.gguf", "size": GB},
    {"type": "file", "path": "README.md", "size": 10},
]


class Hub(unittest.TestCase):
    def setUp(self):
        self.asked = []
        test = self

        class H(http.server.BaseHTTPRequestHandler):
            def log_message(self, *a):
                pass

            def do_GET(self):
                test.asked.append(self.path)
                u = urllib.parse.urlsplit(self.path)
                body = json.dumps(MODELS if u.path == "/api/models" else TREE if u.path == "/api/models/unsloth/Big-7B-GGUF/tree/main" else {})
                self.send_response(200 if body != "{}" else 404)
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body.encode())

        httpd = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
        threading.Thread(target=httpd.serve_forever, daemon=True).start()
        self.addCleanup(lambda: (httpd.shutdown(), httpd.server_close()))
        old = os.environ.get("SWARMBOX_TEST_HF_URL")
        os.environ["SWARMBOX_TEST_HF_URL"] = "http://127.0.0.1:%d" % httpd.server_address[1]
        self.addCleanup(lambda: os.environ.pop("SWARMBOX_TEST_HF_URL") if old is None else os.environ.update(SWARMBOX_TEST_HF_URL=old))

    def test_ranked_by_relevance_popularity_and_trust_and_a_gated_one_scores_zero(self):
        rows = search.search("big 7b")
        self.assertEqual([r["repo"] for r in rows], ["unsloth/Big-7B-GGUF", "someone/Big-7B-GGUF", "nobody/qwen-thing-GGUF", "Lab/Big-7B-GGUF"])
        top, other, _, gated = rows
        self.assertEqual((top["trust_why"], other["trust_why"], top["relevance"]), ("known", "named_base", 1.0))
        self.assertGreater(top["score"], other["score"], "more downloads do not outweigh who published it and the likes")
        self.assertEqual((gated["gated"], gated["score"]), (True, 0), "the box cannot download a gated repository")
        q = urllib.parse.parse_qs(urllib.parse.urlsplit(self.asked[0]).query)
        self.assertEqual((q["search"], q["filter"]), (["big 7b"], ["gguf"]))
        with self.assertRaises(search.SearchError):
            search.search("  ")

    def test_the_models_of_a_repository_a_split_one_as_one_and_how_each_fits_here(self):
        out = search.files("unsloth/Big-7B-GGUF", gpu_total_mb=16303, headroom_mb=2048, ram_mb=50000)
        got = {m["quant"]: (m["size"] // GB, m["parts"], m["fit"]) for m in out["models"]}
        self.assertEqual(got, {"Q2_K": (4, 1, "gpu"), "IQ3_XXS": (7, 1, "gpu"), "Q4_K_M": (12, 2, "gpu"), "BF16": (90, 1, "too_big")})
        q4 = next(m for m in out["models"] if m["quant"] == "Q4_K_M")
        self.assertEqual((q4["ref"], q4["name"]), ("https://huggingface.co/unsloth/Big-7B-GGUF/blob/main/Q4/Big-Q4_K_M-00001-of-00002.gguf", "big-q4_k_m"))
        self.assertEqual(out["recommended"], q4["ref"], "the largest that fits the GPU")
        small = search.files("unsloth/Big-7B-GGUF", gpu_total_mb=8192, headroom_mb=2048, ram_mb=30000)
        self.assertEqual({m["quant"]: m["fit"] for m in small["models"]}["Q4_K_M"], "offload")
        self.assertEqual(small["recommended"], next(m["ref"] for m in small["models"] if m["quant"] == "Q2_K"),
                         "the largest that fits the GPU, over a larger one partly in RAM")
        cpu = search.files("unsloth/Big-7B-GGUF", gpu_total_mb=None, headroom_mb=2048, ram_mb=30000)
        self.assertEqual(cpu["recommended"], q4["ref"], "no GPU: the largest that takes at most half the RAM")
        with self.assertRaises(search.SearchError):
            search.files("not a repo")


if __name__ == "__main__":
    unittest.main(verbosity=2)
