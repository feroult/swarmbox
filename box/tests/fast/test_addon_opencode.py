"""The opencode addon.

install.sh runs against a FAKE npm that builds a fake package tree (the layout measured for @opencode/cli 2.2.6 in spike:
several platform builds, bin/opencode.exe hard-linked to one of them). prepare.sh runs in a mktemp tree. The real npm and the
real package are NOT used here (that is tests/slow/test_addon_real.py). Run with: python3 -W error tests/fast/test_addon_opencode.py   (needs bash, jq)
"""
import importlib.util
import json
import os
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

ADDONDIR = os.path.join(ROOT, "container", "addons", "opencode")
ADDON = os.path.join(ROOT, "container", "scripts", "swarmbox-addon.sh")
LIB = os.path.join(ROOT, "container", "scripts")
FRAGMENT = os.path.join(ROOT, "container", "config", "bashrc.sh")
REAL_ADDONS = os.path.join(ROOT, "container", "addons")

# A fake npm: `npm install -g --prefix P PKG@V` builds the package tree; every call and the cache it was given are recorded.
# FAKE_BUILDS: space separated build names; FAKE_LINK: the one bin/opencode.exe is hard-linked to ("none": a plain copy).
FAKE_NPM = r"""#!/bin/bash
echo "npm $*" >> "$FAKE_CALLS"
echo "cwd=$PWD" >> "$FAKE_CALLS"
# npm 11 warns of an npm_config_* it does not know ("Unknown env config"), and npm 12 will refuse it: node-gyp's devdir is one
[ -z "${npm_config_devdir:-}" ] || echo 'npm warn Unknown env config "devdir"' >&2
echo "cache=${npm_config_cache:-unset}|${NPM_CONFIG_CACHE:-unset}" >> "$FAKE_CALLS"
# like the real postinstall (measured in 4b.7) it writes a log, and like node-gyp it unpacks headers: into the home unless redirected
data=${XDG_DATA_HOME:-$HOME/.local/share}; mkdir -p "$data/opencode/log"; echo l > "$data/opencode/log/opencode.log"
gyp=${XDG_CACHE_HOME:-$HOME/.cache}/node-gyp; mkdir -p "$gyp/24.0.0"; echo hdr > "$gyp/24.0.0/node.h"
[ "$1" = install ] || exit 2
[ -z "${FAKE_NPM_FAIL:-}" ] || { echo "npm ERR! network" >&2; exit 1; }
shift
prefix=""
while [ $# -gt 0 ]; do
    case "$1" in --prefix) prefix=$2; shift 2 ;; -g) shift ;; *) pkg=$1; shift ;; esac
done
pkgdir="$prefix/lib/node_modules/${pkg%@*}"
rm -rf "$pkgdir"
mkdir -p "$pkgdir/bin" "$prefix/bin"
for b in $FAKE_BUILDS; do
    mkdir -p "$pkgdir/node_modules/@opencode/$b/bin"
    printf '#!/bin/sh\n%s\necho "opencode fake from %s"\n' "${FAKE_BREAK:+exit 1}" "$b" > "$pkgdir/node_modules/@opencode/$b/bin/opencode"
    chmod +x "$pkgdir/node_modules/@opencode/$b/bin/opencode"
    dd if=/dev/zero of="$pkgdir/node_modules/@opencode/$b/blob" bs=1k count=64 2>/dev/null
done
if [ "$FAKE_LINK" = none ]; then
    printf '#!/bin/sh\necho "opencode fake copy"\n' > "$pkgdir/bin/opencode.exe"; chmod +x "$pkgdir/bin/opencode.exe"
else
    ln "$pkgdir/node_modules/@opencode/$FAKE_LINK/bin/opencode" "$pkgdir/bin/opencode.exe"
fi
ln -sf "../lib/node_modules/${pkg%@*}/bin/opencode.exe" "$prefix/bin/opencode"
"""

ALL_BUILDS = "cli-linux-x64 cli-linux-x64-musl cli-linux-arm64 cli-darwin-arm64"


def write(path, text, mode=None):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(text)
    if mode:
        os.chmod(path, mode)


def read(path):
    with open(path) as f:
        return f.read()


class InstallTest(unittest.TestCase):
    def setUp(self):
        self.base = tempfile.mkdtemp(prefix="opencode-install-")
        self.addCleanup(shutil.rmtree, self.base, ignore_errors=True)
        self.prefix = os.path.join(self.base, "prefix")
        self.home = os.path.join(self.base, "home")
        self.fakebin = os.path.join(self.base, "fakebin")
        self.calls = os.path.join(self.base, "calls.txt")
        os.makedirs(self.prefix)
        os.makedirs(self.home)
        write(os.path.join(self.fakebin, "npm"), FAKE_NPM, 0o755)

    def install(self, arch="amd64", version="latest", builds=ALL_BUILDS, link="cli-linux-x64", script=None, **extra):
        env = {"PATH": self.fakebin + ":/usr/bin:/bin", "HOME": self.home, "ADDON_PREFIX": self.prefix, "ADDON_VERSION": version,
               "ADDON_ARCH": arch, "FAKE_CALLS": self.calls, "FAKE_BUILDS": builds, "FAKE_LINK": link}
        env.update(extra)
        return subprocess.run(["bash", script or os.path.join(ADDONDIR, "install.sh")], env=env, capture_output=True, text=True,
                              timeout=60, cwd=self.home)

    def pkgdir(self):
        return os.path.join(self.prefix, "lib", "node_modules", "@opencode", "cli")

    def builds(self):
        d = os.path.join(self.pkgdir(), "node_modules", "@opencode")
        return sorted(os.listdir(d)) if os.path.isdir(d) else []

    def test_installs_the_package_under_the_prefix_and_leaves_the_shared_npm_cache_alone(self):
        # opencode and codex both install with npm: each gets a cache of its own in its scratch folder and never cleans the box's one
        for addon, pkg in (("opencode", "@opencode/cli"), ("codex", "@openai/codex")):
            with self.subTest(addon=addon):
                if os.path.exists(self.calls):
                    os.remove(self.calls)
                if addon == "codex":
                    write(os.path.join(self.prefix, "bin", "codex"), '#!/bin/sh\necho "codex fake"\n', 0o755)
                r = self.install(script=os.path.join(REAL_ADDONS, addon, "install.sh"), TMPDIR=self.base, NPM_CONFIG_CACHE="/opt/npm-cache")
                self.assertEqual(r.returncode, 0, r.stderr)
                calls = read(self.calls).splitlines()
                self.assertIn("npm install -g --prefix %s %s@latest" % (self.prefix, pkg), calls)
                self.assertFalse([c for c in calls if c.startswith("npm cache")], calls)
                (cache,) = [c for c in calls if c.startswith("cache=")]
                self.assertRegex(cache, r"^cache=%s/%s-install\.[^/|]+/npm\|unset$" % (re.escape(self.base), addon))
                self.assertEqual(r.stdout, "")   # stdout belongs to the addon
                self.assertNotIn("Unknown env config", r.stderr)
                self.assertFalse(os.path.exists(cache[len("cache="):-len("|unset")]), "the scratch cache is removed")

    def test_writes_nothing_outside_the_prefix(self):
        r = self.install(TMPDIR=self.base)
        self.assertEqual(r.returncode, 0, r.stderr)
        made = []
        for root, dirs, files in os.walk(self.base):
            for f in files + dirs:
                p = os.path.join(root, f)
                if not (p.startswith(self.prefix) or p.startswith(self.fakebin) or p == self.calls or p == self.home):
                    made.append(os.path.relpath(p, self.base))
        self.assertEqual(made, [])

    def test_amd64_prunes_the_other_builds_and_keeps_the_linked_one(self):
        r = self.install(arch="amd64")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.builds(), ["cli-linux-x64"])
        out = subprocess.run([os.path.join(self.prefix, "bin", "opencode"), "--version"], capture_output=True, text=True)
        self.assertEqual(out.returncode, 0)
        self.assertIn("cli-linux-x64", out.stdout)

    def test_a_program_that_does_not_run_after_the_prune_fails_the_install(self):
        r = self.install(FAKE_BREAK="1")
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("does not run", r.stderr)

    def test_the_whole_thing_through_swarmbox_addon_install(self):
        # the real manifest, the real install.sh, the fake npm: a complete managed install with the version folder and link
        image = os.path.join(self.base, "image")
        shutil.copytree(ADDONDIR, os.path.join(image, "opencode"))
        env = {"PATH": self.fakebin + ":/usr/bin:/bin", "HOME": self.home, "SWARMBOX_BIN_DIR": "/nonexistent", "SWARMBOX_TEST_LIB": LIB,
               "SWARMBOX_TEST_IMAGE_ADDONS": image, "SWARMBOX_TEST_USER_ADDONS": os.path.join(self.base, "user"),
               "SWARMBOX_TEST_HOST_DIR": os.path.join(self.base, "host"), "SWARMBOX_TEST_ARCH": "amd64",
               "SWARMBOX_TEST_LOCK": os.path.join(self.base, "lock"),
               "SWARMBOX_TEST_ADDON_CACHE": os.path.join(self.base, "no-addon-cache"),   # never the box's own /run/swarmbox-addon-cache
               "FAKE_CALLS": self.calls, "FAKE_BUILDS": ALL_BUILDS,
               "FAKE_LINK": "cli-linux-x64", "SWARMBOX_TEST_RUN_DIR": os.path.join(self.base, "run"), "TMPDIR": self.base}
        r = subprocess.run(["bash", ADDON, "install", "opencode"], env=env, capture_output=True, text=True, timeout=60, cwd=self.base)
        self.assertEqual(r.returncode, 0, r.stderr)
        addons = os.path.join(self.home, ".local", "share", "swarmbox", "addons", "opencode")
        version = re.search(r"(?m)^VERSION=(\S+)$", read(os.path.join(ADDONDIR, "addon.conf"))).group(1)
        self.assertEqual(version, "latest")   # it follows the newest release, installed by SwarmBox (managed)
        self.assertEqual(os.readlink(os.path.join(addons, "current")), version)
        self.assertIn("@opencode/cli@" + version, read(self.calls))
        self.assertTrue(os.access(os.path.join(addons, "current", "bin", "opencode"), os.X_OK))
        # and the prepare.sh that ran after the install rendered the configuration
        self.assertTrue(os.path.exists(os.path.join(self.base, "run", "opencode.json")), r.stderr)


class PrepareRenderTest(unittest.TestCase):
    def setUp(self):
        self.base = tempfile.mkdtemp(prefix="opencode-prepare-")
        self.addCleanup(shutil.rmtree, self.base, ignore_errors=True)
        self.home = os.path.join(self.base, "home")
        self.run_dir = os.path.join(self.base, "run", "swarmbox")
        # the box's list of MCP servers (swarmbox-mcp), which `swarmbox-addon prepare` names in SWARMBOX_MCP_FILE; read from its default
        # place, <data>/swarmbox/mcp-servers.json, when the variable is not set
        os.makedirs(os.path.join(self.home, ".local", "share", "swarmbox"))
        self.out = os.path.join(self.run_dir, "opencode.json")
        self.src = os.path.join(self.home, ".local", "share", "swarmbox", "mcp-servers.json")

    def prepare(self, **env):
        e = {"PATH": os.environ["PATH"], "HOME": self.home, "SWARMBOX_BIN_DIR": "/nonexistent", "SWARMBOX_TEST_LIB": LIB, "SWARMBOX_TEST_RUN_DIR": self.run_dir,
             "LANG": "C.UTF-8"}
        e.update(env)
        return subprocess.run(["bash", os.path.join(ADDONDIR, "prepare.sh")], env=e, capture_output=True, text=True, timeout=30,
                              cwd=self.home)

    def data(self):
        return json.loads(read(self.out))

    def test_unset_gives_no_local_provider_and_autoupdate_false(self):
        r = self.prepare()
        self.assertEqual(r.returncode, 0, r.stderr)
        d = self.data()
        self.assertNotIn("provider", d)
        self.assertNotIn("model", d)
        self.assertIs(d["autoupdate"], False)
        self.assertEqual(d["$schema"], "https://opencode.ai/config.json")

    def test_set_gives_the_local_provider(self):
        r = self.prepare(LOCAL_LLM_URL="http://127.0.0.1:8000/v1", LOCAL_LLM_MODEL="qwen-test", LOCAL_LLM_KEY="sk-x",
                         LOCAL_LLM_CONTEXT="32768", LOCAL_LLM_OUTPUT="4096")
        self.assertEqual(r.returncode, 0, r.stderr)
        d = self.data()
        p = d["provider"]["local"]
        self.assertEqual(p["options"], {"baseURL": "http://127.0.0.1:8000/v1", "apiKey": "sk-x"})
        self.assertEqual(p["models"], {"qwen-test": {"name": "qwen-test", "limit": {"context": 32768, "output": 4096}}})
        self.assertEqual(p["npm"], "@ai-sdk/openai-compatible")
        self.assertEqual(d["model"], "local/qwen-test")
        self.assertIs(d["autoupdate"], False)

    def test_the_endpoint_file_gives_the_local_provider_when_the_variables_are_unset_and_they_win_over_it(self):
        os.makedirs(self.run_dir)
        write(os.path.join(self.run_dir, "local-llm.json"),
              json.dumps({"url": "http://127.0.0.1:17690/v1", "model": "qwen3-8b", "context": 32768, "output": 8192}))
        r = self.prepare()
        self.assertEqual(r.returncode, 0, r.stderr)
        p = self.data()["provider"]["local"]
        self.assertEqual(p["options"]["baseURL"], "http://127.0.0.1:17690/v1")
        self.assertEqual(p["models"], {"qwen3-8b": {"name": "qwen3-8b", "limit": {"context": 32768, "output": 8192},
                                                    "attachment": False, "modalities": {"input": ["text"], "output": ["text"]}}})
        self.assertEqual(self.data()["model"], "local/qwen3-8b")
        r = self.prepare(LOCAL_LLM_URL="http://h/v1", LOCAL_LLM_MODEL="mine")
        self.assertEqual(self.data()["model"], "local/mine")
        write(os.path.join(self.run_dir, "local-llm.json"), "not json")
        r = self.prepare()
        self.assertEqual(r.returncode, 1)
        self.assertIn("not a usable endpoint file", r.stderr)
        self.assertNotIn("provider", self.data())

    def test_the_provider_is_named_after_the_engine_of_the_endpoint_file(self):
        os.makedirs(self.run_dir)
        ep = {"url": "http://127.0.0.1:17690/v1", "model": "qwen4-nvfp4", "context": 32768, "output": 8192}
        write(os.path.join(self.run_dir, "local-llm.json"), json.dumps(dict(ep, engine="Basalt")))
        self.assertEqual(self.prepare().returncode, 0)
        self.assertEqual(self.data()["provider"]["local"]["name"], "Basalt local")
        write(os.path.join(self.run_dir, "local-llm.json"), json.dumps(ep))
        self.assertEqual(self.prepare().returncode, 0)
        self.assertEqual(self.data()["provider"]["local"]["name"], "Local models")

    def test_a_model_that_reads_images_is_given_them(self):
        os.makedirs(self.run_dir)
        ep = {"url": "http://127.0.0.1:17690/v1", "model": "m", "context": 32768, "output": 8192}
        write(os.path.join(self.run_dir, "local-llm.json"), json.dumps(dict(ep, images=True)))
        self.assertEqual(self.prepare().returncode, 0)
        m = self.data()["provider"]["local"]["models"]["m"]
        self.assertEqual((m["attachment"], m["modalities"]), (True, {"input": ["text", "image"], "output": ["text"]}))
        write(os.path.join(self.run_dir, "local-llm.json"), json.dumps(ep))
        self.assertEqual(self.prepare().returncode, 0)
        m = self.data()["provider"]["local"]["models"]["m"]
        # said, not left out: OpenCode then tells the model that there was a picture, and no request with one spoils the conversation
        self.assertEqual((m["attachment"], m["modalities"]), (False, {"input": ["text"], "output": ["text"]}))
        # what the variables name can be any model: nothing is said about it
        self.assertEqual(self.prepare(LOCAL_LLM_URL="http://h/v1", LOCAL_LLM_MODEL="mine").returncode, 0)
        self.assertNotIn("modalities", self.data()["provider"]["local"]["models"]["mine"])

    def test_the_file_is_private_with_the_mcp_mirror_too_whatever_the_umask(self):
        # the configuration can hold LOCAL_LLM_KEY: the file that is moved into place (the mirror step writes a second one) is mode 600
        write(self.src, json.dumps({"mcpServers": {"srv": {"command": "x"}}}))
        r = subprocess.run(["bash", "-c", "umask 022; exec bash %s" % os.path.join(ADDONDIR, "prepare.sh")],
                           env={"PATH": os.environ["PATH"], "HOME": self.home, "SWARMBOX_BIN_DIR": "/nonexistent", "SWARMBOX_TEST_LIB": LIB, "SWARMBOX_TEST_RUN_DIR": self.run_dir,
                                "LOCAL_LLM_URL": "http://h/v1", "LOCAL_LLM_MODEL": "m", "LOCAL_LLM_KEY": "sekret", "LANG": "C.UTF-8"},
                           capture_output=True, text=True, timeout=30, cwd=self.home)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("srv", self.data()["mcp"]["servers"])
        self.assertEqual(stat.S_IMODE(os.stat(self.out).st_mode), 0o600)

    def test_mirror_mapping(self):
        write(self.src, json.dumps({"mcpServers": {
            "chrome-devtools": {"command": "chrome-devtools-mcp", "args": ["--executablePath=/usr/bin/chromium"]},
            "withenv": {"command": "srv", "env": {"K": "v"}},
            "noargs": {"command": "bare"}}}))
        r = self.prepare()
        self.assertEqual(r.returncode, 0, r.stderr)
        # the 2.x layout (.mcp.servers): OpenCode 2.x ignores servers straight under .mcp, without a word (found in the nested e2e)
        self.assertEqual(self.data()["mcp"], {"servers": {
            "chrome-devtools": {"type": "local", "command": ["chrome-devtools-mcp", "--executablePath=/usr/bin/chromium"]},
            "withenv": {"type": "local", "command": ["srv"], "environment": {"K": "v"}},
            "noargs": {"type": "local", "command": ["bare"]}}})


class ScreenTest(unittest.TestCase):
    """agent/screen.py on screens of OpenCode 2.7.0: one that has just opened takes a text and ignores the Enter, so whether it left the box must be read."""
    FOOT = "╹" + "▀" * 40

    @classmethod
    def setUpClass(cls):
        spec = importlib.util.spec_from_file_location("opencode_screen", os.path.join(ADDONDIR, "agent", "screen.py"))
        cls.screen = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(cls.screen)

    def test_a_text_is_in_its_box_until_it_is_among_the_messages(self):
        pad = " " * 63
        opened = [" ▀▀▀▀ █▀▀▀", "", pad + "┃", pad + "┃  typed and", pad + "┃  not sent", pad + "┃", pad + "┃  Build auto · Big Pickle", pad + self.FOOT, pad + "~/lab"]
        self.assertEqual(self.screen.input_box(opened), "typed and\nnot sent")
        self.assertIs(self.screen.submitted(opened, "not sent"), False)
        sent = ["  ┃", "  ┃  typed and", "  ┃  not sent", "  ┃", "", "     ok", "", "  ┃", "  ┃" + " " * 45 + "Context", "  ┃", "  ┃  Build auto · Big Pickle", "  " + self.FOOT, "  ~/lab"]
        self.assertEqual(self.screen.input_box(sent), "")
        self.assertIs(self.screen.submitted(sent, "not sent"), True)
        self.assertEqual([self.screen.state(sent), self.screen.state(sent[:-1] + ["   ■■⬝⬝ esc interrupt"])], ["idle", "busy"])

    def test_it_is_ready_once_it_shows_the_model(self):
        def opened(line):
            return ["  ┃", '  ┃  Ask anything… "Fix a TODO"', "  ┃", "  ┃  " + line, "  " + self.FOOT, "  ~/lab"]
        self.assertEqual([self.screen.ready(opened(x)) for x in ("", "Build auto · No provider selected Connect a provider", "Build auto · Big Pickle")], [False, False, True])
        self.assertIsNone(self.screen.ready(["  ┃  Permission required"]))

    def test_a_long_text_shows_as_a_paste_and_a_screen_without_the_box_says_nothing(self):
        pasted = ["  ┃", "  ┃  [Pasted ~40 lines]", "  ┃", "  ┃  Build auto · Big Pickle", "  " + self.FOOT]
        self.assertIs(self.screen.submitted(pasted, "the end"), False)
        other = ["  ┃  Permission required", "  ┃  Allow once"]
        self.assertEqual([self.screen.submitted(other, "x"), self.screen.state(other)], [None, "unknown"])


if __name__ == "__main__":
    unittest.main()
