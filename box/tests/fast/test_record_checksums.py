"""The maintainer script dev/record-checksums.sh.

It runs against a FAKE curl that serves small tarballs; no network is used (the real run is a
maintainer's act, once per version bump). Run with: python3 -W error tests/fast/test_record_checksums.py   (needs bash, sha256sum)
"""
import hashlib
import io
import json
import os
import shutil
import subprocess
import sys
import tarfile
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

SCRIPT = os.path.join(ROOT, "dev", "record-checksums.sh")
GCLOUD = "https://dl.google.com/dl/cloudsdk/channels/rapid/downloads/google-cloud-cli-%s-linux-%s.tar.gz"

# fake curl: `curl ... [-o FILE] URL`; the URL is looked up in the file $FAKE_MAP (lines "URL<TAB>PATH"); unknown URL = HTTP failure (22)
FAKE_CURL = r"""#!/bin/bash
echo "curl $*" >> "$FAKE_CALLS"
out=""; url=""
while [ $# -gt 0 ]; do case "$1" in -o) out=$2; shift 2 ;; -*) shift ;; *) url=$1; shift ;; esac; done
src=$(awk -F'\t' -v u="$url" '$1==u {print $2; exit}' "$FAKE_MAP")
[ -n "$src" ] || { echo "curl: (22) 404 $url" >&2; exit 22; }
if [ -n "$out" ]; then cp "$src" "$out"; else cat "$src"; fi
"""


def tarball(path, top, names):
    with tarfile.open(path, "w:gz") as t:
        for n in names:
            data = ("fake %s\n" % n).encode()
            ti = tarfile.TarInfo("%s/%s" % (top, n))
            ti.size = len(data)
            ti.mode = 0o755
            t.addfile(ti, io.BytesIO(data))


def slurp(path):
    with open(path) as f:
        return f.read()


def sha(path):
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


class Base(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp(prefix="rc-")
        self.addCleanup(shutil.rmtree, self.d, ignore_errors=True)
        self.fakebin = os.path.join(self.d, "fakebin")
        os.makedirs(self.fakebin)
        with open(os.path.join(self.fakebin, "curl"), "w") as f:
            f.write(FAKE_CURL)
        os.chmod(os.path.join(self.fakebin, "curl"), 0o755)
        self.map = os.path.join(self.d, "map")
        self.calls = os.path.join(self.d, "calls")
        self.served = {}
        self.conf = os.path.join(self.d, "addon.conf")

    def serve(self, url, path):
        self.served[url] = path
        with open(self.map, "w") as f:
            for u, p in self.served.items():
                f.write("%s\t%s\n" % (u, p))

    def run_script(self, *args):
        env = {"PATH": self.fakebin + ":/usr/bin:/bin", "HOME": self.d, "TMPDIR": self.d, "FAKE_MAP": self.map, "FAKE_CALLS": self.calls}
        return subprocess.run(["bash", SCRIPT] + list(args), env=env, capture_output=True, text=True, timeout=60, cwd=self.d)

    def write_conf(self, text):
        with open(self.conf, "w") as f:
            f.write(text)

    def conf_text(self):
        with open(self.conf) as f:
            return f.read()

    def leftovers(self):
        return sorted(x for x in os.listdir(self.d) if x not in ("fakebin", "map", "calls", "addon.conf") and not x.endswith(".json")
                      and not x.endswith(".tgz"))


CONF = ("# comment kept as is\nSCHEMA=1\nNAME=%s\nDESCRIPTION=\"d\"\nCOMMANDS=\"%s\"\nVERSION=%s\n")


class GcloudTest(Base):
    def setUp(self):
        super().setUp()
        self.x86 = os.path.join(self.d, "g-x86.tgz")
        self.arm = os.path.join(self.d, "g-arm.tgz")
        tarball(self.x86, "google-cloud-sdk", ["bin/gcloud", "bin/gsutil", "bin/bq"])
        tarball(self.arm, "google-cloud-sdk", ["bin/gcloud", "bin/gsutil", "bin/bq", "arm"])
        self.write_conf(CONF % ("gcloud", "gcloud gsutil bq", "592.0.0"))
        self.serve(GCLOUD % ("592.0.0", "x86_64"), self.x86)
        self.serve(GCLOUD % ("592.0.0", "arm"), self.arm)

    def test_computes_and_records_both_checksums(self):
        r = self.run_script("gcloud", self.conf)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.conf_text(), CONF % ("gcloud", "gcloud gsutil bq", "592.0.0") + "SHA256_amd64=%s\nSHA256_arm64=%s\n"
                         % (sha(self.x86), sha(self.arm)))
        calls = slurp(self.calls)
        self.assertIn("-linux-x86_64.tar.gz", calls)
        self.assertIn("-linux-arm.tar.gz", calls)
        self.assertNotIn("components-2.json", calls)
        for line in calls.splitlines():   # the pinned URL, never the unversioned one
            self.assertIn("google-cloud-cli-592.0.0-linux-", line)

    def test_a_failed_download_leaves_the_conf_untouched(self):
        del self.served[GCLOUD % ("592.0.0", "arm")]
        self.serve("https://x/unused", self.x86)
        before = self.conf_text()
        self.assertNotEqual(self.run_script("gcloud", self.conf).returncode, 0)
        self.assertEqual(self.conf_text(), before)

class UsageTest(Base):
    def test_usage_errors(self):
        self.write_conf(CONF % ("gcloud", "gcloud", "1.0.0"))
        self.assertEqual(self.run_script().returncode, 64)
        self.assertEqual(self.run_script("go", self.conf).returncode, 64, "go is no addon any more (a project's stack gives Go)")
        self.assertEqual(self.run_script("gcloud", os.path.join(self.d, "missing.conf")).returncode, 64)

if __name__ == "__main__":
    unittest.main()
