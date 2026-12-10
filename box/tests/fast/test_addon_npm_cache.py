"""The fetch and cache modes of the npm installers (codex, opencode, grok, copilot) for the host's addon cache (docs/addons-design.md, "The addon
cache"): ADDON_FETCH makes the folder's npm/ npm's cache and records the version npm installed; ADDON_CACHE installs that version
--offline from a scratch copy of it, so the read-only cache is never written. A fake npm records how it was called.
Run: python3 tests/fast/test_addon_npm_cache.py
"""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

ADDONS = os.path.join(ROOT, "container", "addons")
PACKAGES = {"codex": "@openai/codex", "opencode": "@opencode/cli", "grok": "@xai-official/grok", "copilot": "@github/copilot"}
# grok's installer wants the native program its package's postinstall puts beside the entry, with bin/<cmd> leading to it
NATIVE = {"grok"}

# `npm install -g [--offline] --prefix P PKG@V`: writes the package (its package.json with FAKE_VERSION) and a launcher, and a file in
# its cache; records the arguments, the cache folder and what that folder held before.
FAKE_NPM = r"""#!/bin/bash
echo "args=$*" >> "$FAKE_CALLS"
echo "cache=$npm_config_cache" >> "$FAKE_CALLS"
echo "held=$(cd "$npm_config_cache" 2>/dev/null && find . -type f | sort | tr '\n' ' ')" >> "$FAKE_CALLS"
shift
while [ $# -gt 0 ]; do
    case "$1" in --prefix) prefix=$2; shift 2 ;; -*) shift ;; *) pkg=$1; shift ;; esac
done
name=${pkg%@*}
mkdir -p "$prefix/lib/node_modules/$name" "$prefix/bin" "$npm_config_cache/_cacache" "$npm_config_cache/_logs"
echo tarball > "$npm_config_cache/_cacache/blob"
echo log > "$npm_config_cache/_logs/debug.log"
printf '{"name": "%s", "version": "%s"}\n' "$name" "${FAKE_VERSION:-3.2.1}" > "$prefix/lib/node_modules/$name/package.json"
if [ "$name" = "@github/copilot" ]; then
    # copilot: a Node launcher, and the native program of the platform that unpacks the package of its version at its first run
    native="$prefix/lib/node_modules/$name/node_modules/@github/copilot-linux-x64/copilot"
    mkdir -p "$(dirname "$native")"
    ln -s ../lib/node_modules/$name/package.json "$prefix/bin/copilot"
    printf '#!/bin/sh\necho fake\n[ -f "${COPILOT_CLI_DIST_DIR:-/none}/index.js" ] && exit 0\nd=${COPILOT_CACHE_HOME:-$HOME/.cache/copilot}/pkg/linux-x64/%s\nmkdir -p "$d" && echo js > "$d/index.js"\n' "${FAKE_VERSION:-3.2.1}" > "$native"
    chmod +x "$native"
elif [ -n "${FAKE_NATIVE:-}" ]; then
    mkdir -p "$prefix/lib/node_modules/$name/bin"
    printf '#!/bin/sh\necho fake\n' > "$prefix/lib/node_modules/$name/bin/${FAKE_CMD}-native"
    chmod +x "$prefix/lib/node_modules/$name/bin/${FAKE_CMD}-native"
    ln -s "${FAKE_CMD}-native" "$prefix/lib/node_modules/$name/bin/${FAKE_CMD}"
    ln -s "../lib/node_modules/$name/bin/${FAKE_CMD}" "$prefix/bin/${FAKE_CMD}"
else
    printf '#!/bin/sh\necho fake\n' > "$prefix/bin/${FAKE_CMD}"
    chmod +x "$prefix/bin/${FAKE_CMD}"
fi
"""


class NpmCacheTest(unittest.TestCase):
    def setUp(self):
        self.base = tempfile.mkdtemp(prefix="npm-cache-")
        self.addCleanup(shutil.rmtree, self.base, ignore_errors=True)
        j = lambda *p: os.path.join(self.base, *p)  # noqa: E731
        self.fakebin, self.calls, self.home = j("fakebin"), j("calls"), j("home")
        for d in (self.fakebin, self.home):
            os.makedirs(d)
        with open(os.path.join(self.fakebin, "npm"), "w") as f:
            f.write(FAKE_NPM)
        os.chmod(os.path.join(self.fakebin, "npm"), 0o755)
        node = shutil.which("node")
        if node is None:
            self.skipTest("node is not installed")
        os.symlink(node, os.path.join(self.fakebin, "node"))

    def run_install(self, name, prefix, **env):
        open(self.calls, "w").close()
        e = {"PATH": self.fakebin + ":/usr/bin:/bin", "HOME": self.home, "ADDON_PREFIX": prefix, "ADDON_VERSION": "latest",
             "ADDON_ARCH": "amd64", "FAKE_CALLS": self.calls, "FAKE_CMD": name, "TMPDIR": self.base}
        if name in NATIVE:
            e["FAKE_NATIVE"] = "1"
        e.update(env)
        return subprocess.run(["bash", os.path.join(ADDONS, name, "install.sh")], env=e, capture_output=True, text=True, timeout=60,
                              cwd=self.home)

    def recorded(self):
        with open(self.calls) as f:
            return dict(line.rstrip("\n").split("=", 1) for line in f)

    def test_fetch_then_install_from_the_cache_offline(self):
        for name, package in PACKAGES.items():
            with self.subTest(name):
                fetch = os.path.join(self.base, name + "-fetch")
                os.makedirs(fetch)
                r = self.run_install(name, os.path.join(self.base, name + "-scratch"), ADDON_FETCH=fetch, FAKE_VERSION="3.2.1")
                self.assertEqual(r.returncode, 0, r.stderr)
                rec = self.recorded()
                self.assertEqual(rec["cache"], os.path.join(fetch, "npm"))
                self.assertNotIn("--offline", rec["args"])
                with open(os.path.join(fetch, "version")) as f:
                    self.assertEqual(f.read(), "3.2.1\n")
                self.assertEqual(sorted(os.listdir(os.path.join(fetch, "npm"))), ["_cacache"], "npm's logs are not kept")

                os.chmod(fetch, 0o555)   # read-only, as the box sees it
                self.addCleanup(os.chmod, fetch, 0o755)
                prefix = os.path.join(self.base, name + "-prefix")
                r = self.run_install(name, prefix, ADDON_CACHE=fetch, FAKE_VERSION="3.2.1")
                self.assertEqual(r.returncode, 0, r.stderr)
                rec = self.recorded()
                self.assertIn("--offline", rec["args"].split())
                self.assertEqual(rec["args"].split()[-1], package + "@3.2.1")
                self.assertNotEqual(rec["cache"], os.path.join(fetch, "npm"))
                self.assertEqual(rec["held"], "./_cacache/blob ")
                self.assertTrue(os.access(os.path.join(prefix, "bin", name), os.X_OK))
                self.assertFalse(os.path.exists(rec["cache"]), "the scratch copy is removed")


if __name__ == "__main__":
    unittest.main()
