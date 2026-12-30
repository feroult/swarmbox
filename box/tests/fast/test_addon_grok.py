"""The grok addon: agent/mcp.sh (the box's MCP servers as a grok plugin of SwarmBox's own, enabled in config.toml with the smallest
edit: docs/mcp.md), install.sh (npm under the prefix, the package's postinstall kept in a scratch GROK_HOME) and the scripts' checks.

Runs in mktemp folders; a fake npm stands for the registry. Run with: python3 -W error tests/fast/test_addon_grok.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import tomllib
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

ADDON = os.path.join(ROOT, "container", "addons", "grok")
MCP_SH = os.path.join(ADDON, "agent", "mcp.sh")
INSTALL = os.path.join(ADDON, "install.sh")
NEWEST = os.path.join(ADDON, "newest.sh")


class GrokMcp(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.mkdtemp(prefix="grok-mcp-")
        self.addCleanup(shutil.rmtree, self.home, ignore_errors=True)
        self.src = os.path.join(self.home, "mcp-servers.json")
        self.grok = os.path.join(self.home, ".grok")
        self.conf = os.path.join(self.grok, "config.toml")
        self.mcp = os.path.join(self.grok, "plugins", "swarmbox", ".mcp.json")

    def run_sh(self, servers=None, conf=None, **env):
        if servers is not None:
            with open(self.src, "w") as f:
                json.dump({"mcpServers": servers}, f)
        if conf is not None:
            os.makedirs(self.grok, exist_ok=True)
            with open(self.conf, "w") as f:
                f.write(conf)
        e = {"PATH": "/usr/bin:/bin", "HOME": self.home, "SWARMBOX_MCP_FILE": self.src}
        e.update(env)
        return subprocess.run(["bash", MCP_SH], env=e, capture_output=True, text=True, timeout=30)

    def servers(self, path=None):
        with open(path or self.mcp) as f:
            return json.load(f)["mcpServers"]

    def config(self):
        with open(self.conf, "rb") as f:
            return tomllib.load(f)

    def test_the_servers_become_an_enabled_plugin_and_the_updater_is_off(self):
        servers = {"cdp": {"command": "swarmbox-mcp-lazy", "args": ["chrome-devtools-mcp", "--headless"], "env": {"A": 'x "q" é'}},
                   "no command": {"url": "https://example.invalid/mcp"}}
        r = self.run_sh(servers)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.servers(), {"cdp": servers["cdp"]})
        with open(os.path.join(self.grok, "plugins", "swarmbox", "plugin.json")) as f:
            self.assertEqual(json.load(f)["name"], "swarmbox")
        self.assertEqual(os.stat(self.mcp).st_mode & 0o777, 0o600)
        self.assertEqual(self.config(), {"plugins": {"enabled": ["swarmbox"]}, "cli": {"auto_update": False}})

    def test_the_users_config_gets_only_the_missing_keys(self):
        users = ('[cli]\ninstaller = "npm"\n\n[marketplace]\nx = 1\n\n[[marketplace.sources]]\nname = "xAI"\n\n'
                 '[plugins]\nenabled = ["gdrive"] # mine\n')
        r = self.run_sh({}, conf=users)
        self.assertEqual(r.returncode, 0, r.stderr)
        doc = self.config()
        self.assertEqual(doc["cli"], {"installer": "npm", "auto_update": False})
        self.assertEqual(doc["plugins"]["enabled"], ["swarmbox", "gdrive"])
        self.assertEqual(doc["marketplace"], {"x": 1, "sources": [{"name": "xAI"}]})
        with open(self.conf) as f:
            once = f.read()
        self.assertEqual(self.run_sh({}).returncode, 0)
        with open(self.conf) as f:
            self.assertEqual(f.read(), once, "a second start changes nothing")

    def test_the_users_choices_stay(self):
        users = '[cli]\nauto_update = true\n\n[plugins]\ndisabled = ["swarmbox"]\n'
        r = self.run_sh({"a": {"command": "x"}}, conf=users)
        self.assertEqual(r.returncode, 0, r.stderr)
        with open(self.conf) as f:
            self.assertEqual(f.read(), users)
        self.assertEqual(self.servers(), {"a": {"command": "x"}}, "the plugin is still written, the user turns it on again")

    def test_a_config_it_cannot_change_safely_is_left_alone(self):
        for users in ('[plugins]\nenabled = [\n  "gdrive",\n]\n', "plugins = { enabled = [] }\n", "not toml ["):
            with self.subTest(users=users):
                r = self.run_sh({"a": {"command": "x"}}, conf=users)
                self.assertEqual(r.returncode, 1)
                self.assertIn("swarmbox to [plugins] enabled", r.stderr)
                with open(self.conf) as f:
                    self.assertEqual(f.read(), users)

    def test_every_start_writes_the_list_again(self):
        self.assertEqual(self.run_sh({"a": {"command": "x"}, "b": {"command": "y"}}).returncode, 0)
        self.assertEqual(self.run_sh({"b": {"command": "y"}}).returncode, 0)
        self.assertEqual(list(self.servers()), ["b"], "a server removed from the box goes away")
        self.assertEqual(self.run_sh({}).returncode, 0)
        self.assertEqual(self.servers(), {})

    def test_a_missing_list_writes_nothing(self):
        r = self.run_sh()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertFalse(os.path.exists(self.grok))

    def test_a_list_that_is_not_usable_fails_and_leaves_the_plugin(self):
        self.assertEqual(self.run_sh({"a": {"command": "x"}}).returncode, 0)
        with open(self.src, "w") as f:
            f.write("[]")
        r = self.run_sh()
        self.assertEqual(r.returncode, 1)
        self.assertIn("not a usable MCP file", r.stderr)
        self.assertEqual(list(self.servers()), ["a"])

    def test_grok_home_is_honoured(self):
        other = os.path.join(self.home, "elsewhere")
        r = self.run_sh({"a": {"command": "x"}}, GROK_HOME=other)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertFalse(os.path.exists(self.grok))
        self.assertEqual(self.servers(os.path.join(other, "plugins", "swarmbox", ".mcp.json")), {"a": {"command": "x"}})


# `npm install -g --prefix P PKG@V`, as @xai-official/grok's postinstall leaves it: the native program beside the package's entry
# (bin/grok -> grok-native), the compressed copy in the platform package, a copy of the program in $GROK_HOME/bin and its config.toml.
# FAKE_POSTINSTALL=0 leaves the Node launcher as bin/grok instead (a postinstall that did not run). Records GROK_HOME and the arguments.
FAKE_NPM = r"""#!/bin/bash
echo "args=$*" >> "$FAKE_CALLS"
# npm 11 warns of an npm_config_* it does not know, as the real install showed ("Unknown env config "devdir""); npm 12 will refuse it
[ -z "${npm_config_devdir:-}" ] || echo 'npm warn Unknown env config "devdir"' >&2
echo "grok_home=${GROK_HOME:-unset}" >> "$FAKE_CALLS"
shift
while [ $# -gt 0 ]; do
    case "$1" in --prefix) prefix=$2; shift 2 ;; -*) shift ;; *) pkg=$1; shift ;; esac
done
pkgdir="$prefix/lib/node_modules/@xai-official/grok"
mkdir -p "$pkgdir/bin" "$pkgdir/node_modules/@xai-official/grok-linux-x64/bin" "$prefix/bin"
printf '{"name": "@xai-official/grok", "version": "1.0.106"}\n' > "$pkgdir/package.json"
echo compressed > "$pkgdir/node_modules/@xai-official/grok-linux-x64/bin/grok.br"
printf '#!/bin/sh\necho "grok 1.0.106 (fake)"\n[ -z "${FAKE_VERSION_PAUSE:-}" ] || { sleep "$FAKE_VERSION_PAUSE"; echo "a second line"; }\n' > "$pkgdir/bin/grok-bootstrap.js"
chmod +x "$pkgdir/bin/grok-bootstrap.js"
if [ "${FAKE_POSTINSTALL:-1}" = 1 ]; then
    cp "$pkgdir/bin/grok-bootstrap.js" "$pkgdir/bin/grok-native"
    ln -s ./grok-native "$pkgdir/bin/grok"
    mkdir -p "$GROK_HOME/bin" && echo program > "$GROK_HOME/bin/grok-1.0.106" && printf '[cli]\ninstaller = "npm"\n' > "$GROK_HOME/config.toml"
else
    ln -s ./grok-bootstrap.js "$pkgdir/bin/grok"
fi
ln -s ../lib/node_modules/@xai-official/grok/bin/grok "$prefix/bin/grok"
"""


class GrokInstall(unittest.TestCase):
    def setUp(self):
        self.base = tempfile.mkdtemp(prefix="grok-install-")
        self.addCleanup(shutil.rmtree, self.base, ignore_errors=True)
        j = lambda *p: os.path.join(self.base, *p)  # noqa: E731
        self.fakebin, self.calls, self.home, self.prefix = j("fakebin"), j("calls"), j("home"), j("prefix")
        for d in (self.fakebin, self.home):
            os.makedirs(d)
        with open(os.path.join(self.fakebin, "npm"), "w") as f:
            f.write(FAKE_NPM)
        os.chmod(os.path.join(self.fakebin, "npm"), 0o755)

    def install(self, **env):
        open(self.calls, "w").close()
        e = {"PATH": self.fakebin + ":/usr/bin:/bin", "HOME": self.home, "ADDON_PREFIX": self.prefix, "ADDON_VERSION": "latest",
             "ADDON_ARCH": "amd64", "FAKE_CALLS": self.calls, "TMPDIR": self.base, "GROK_HOME": os.path.join(self.home, ".grok")}
        e.update(env)
        return subprocess.run(["bash", INSTALL], env=e, capture_output=True, text=True, timeout=60, cwd=self.home)

    def recorded(self):
        with open(self.calls) as f:
            return dict(line.rstrip("\n").split("=", 1) for line in f)

    def test_installs_the_native_program_and_writes_nothing_outside_the_prefix(self):
        r = self.install()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stdout, "", "stdout belongs to the addon being run")
        self.assertIn("grok: installed grok 1.0.106 (fake)", r.stderr)
        self.assertNotIn("Unknown env config", r.stderr)
        rec = self.recorded()
        self.assertEqual(rec["args"], "install -g --prefix %s @xai-official/grok@latest" % self.prefix)
        self.assertTrue(rec["grok_home"].startswith(os.path.join(self.base, "grok-install.")), "the postinstall's copy goes to a scratch home")
        self.assertFalse(os.path.exists(rec["grok_home"]), "and the scratch home is removed")
        self.assertEqual(os.listdir(self.home), [], "the user's ~/.grok is not touched")
        pkg = os.path.join(self.prefix, "lib", "node_modules", "@xai-official", "grok")
        self.assertEqual(os.path.realpath(os.path.join(self.prefix, "bin", "grok")), os.path.join(pkg, "bin", "grok-native"))
        self.assertFalse(os.path.exists(os.path.join(pkg, "node_modules", "@xai-official", "grok-linux-x64", "bin", "grok.br")),
                         "the compressed copy is not used again")

    def test_a_version_whose_second_line_comes_after_a_pause_still_installs(self):
        # `--version | head -n 1` under pipefail: head had left, the second line got SIGPIPE, and the install failed
        r = self.install(FAKE_VERSION_PAUSE="0.05")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("grok: installed grok 1.0.106 (fake)", r.stderr)

    def test_a_package_left_with_its_node_launcher_is_refused(self):
        # the launcher would copy the program into ~/.grok/bin of the workspace at its first run
        r = self.install(FAKE_POSTINSTALL="0")
        self.assertEqual(r.returncode, 1)
        self.assertIn("did not put its native program in place", r.stderr)


class GrokStatic(unittest.TestCase):
    def test_scripts_are_executable_and_parse(self):
        for path in (INSTALL, MCP_SH, NEWEST):
            with self.subTest(path=path):
                self.assertTrue(os.access(path, os.X_OK))
                r = subprocess.run(["bash", "-n", path], capture_output=True, text=True, timeout=30)
                self.assertEqual(r.returncode, 0, r.stderr)

    @unittest.skipUnless(shutil.which("shellcheck"), "needs shellcheck")
    def test_shellcheck(self):
        r = subprocess.run(["shellcheck", "-S", "warning", INSTALL, MCP_SH, NEWEST], capture_output=True, text=True, timeout=60)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)


if __name__ == "__main__":
    unittest.main()
