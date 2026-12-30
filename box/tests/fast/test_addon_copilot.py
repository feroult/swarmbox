"""The copilot addon: agent/mcp.sh (the box's MCP servers as a copilot plugin of SwarmBox's own, passed with --plugin-dir: docs/mcp.md),
install.sh (npm under the prefix, the program's package unpacked once into the prefix, bin/copilot a launcher of SwarmBox's own) and the
scripts' checks.

Runs in mktemp folders; a fake npm stands for the registry and a fake program for copilot's native one.
Run with: python3 -W error tests/fast/test_addon_copilot.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

ADDON = os.path.join(ROOT, "container", "addons", "copilot")
MCP_SH = os.path.join(ADDON, "agent", "mcp.sh")
INSTALL = os.path.join(ADDON, "install.sh")
NEWEST = os.path.join(ADDON, "newest.sh")


class CopilotMcp(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.mkdtemp(prefix="copilot-mcp-")
        self.addCleanup(shutil.rmtree, self.home, ignore_errors=True)
        self.src = os.path.join(self.home, "mcp-servers.json")
        self.plugin = os.path.join(self.home, ".copilot", "swarmbox-plugin")

    def run_sh(self, servers=None):
        if servers is not None:
            with open(self.src, "w") as f:
                json.dump({"mcpServers": servers}, f)
        e = {"PATH": "/usr/bin:/bin", "HOME": self.home, "SWARMBOX_MCP_FILE": self.src}
        return subprocess.run(["bash", MCP_SH], env=e, capture_output=True, text=True, timeout=30)

    def servers(self):
        with open(os.path.join(self.plugin, ".mcp.json")) as f:
            return json.load(f)["mcpServers"]

    def test_the_servers_become_the_plugin(self):
        servers = {"cdp": {"command": "swarmbox-mcp-lazy", "args": ["chrome-devtools-mcp", "--headless"], "env": {"A": 'x "q" é'}},
                   "no command": {"url": "https://example.invalid/mcp"}}
        r = self.run_sh(servers)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.servers(), {"cdp": servers["cdp"]})
        with open(os.path.join(self.plugin, "plugin.json")) as f:
            self.assertEqual(json.load(f)["name"], "swarmbox")
        self.assertEqual(os.stat(os.path.join(self.plugin, ".mcp.json")).st_mode & 0o777, 0o600)
        self.assertEqual(sorted(os.listdir(os.path.join(self.home, ".copilot"))), ["swarmbox-plugin"], "nothing of copilot's own")

    def test_every_start_writes_the_list_again(self):
        self.assertEqual(self.run_sh({"a": {"command": "x"}, "b": {"command": "y"}}).returncode, 0)
        self.assertEqual(self.run_sh({"b": {"command": "y"}}).returncode, 0)
        self.assertEqual(list(self.servers()), ["b"], "a server removed from the box goes away")
        self.assertEqual(self.run_sh({}).returncode, 0)
        self.assertEqual(self.servers(), {})

    def test_a_missing_list_writes_nothing(self):
        r = self.run_sh()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertFalse(os.path.exists(os.path.join(self.home, ".copilot")))

    def test_a_list_that_is_not_usable_fails_and_leaves_the_plugin(self):
        self.assertEqual(self.run_sh({"a": {"command": "x"}}).returncode, 0)
        with open(self.src, "w") as f:
            f.write("[]")
        r = self.run_sh()
        self.assertEqual(r.returncode, 1)
        self.assertIn("not a usable MCP file", r.stderr)
        self.assertEqual(list(self.servers()), ["a"])


# `npm install -g --prefix P PKG@V` as @github/copilot leaves it: the Node launcher as bin/copilot and the native program in the
# platform package. The fake program, like the real one, unpacks its package into ${COPILOT_CACHE_HOME:-~/.cache/copilot}/pkg/linux-x64/
# <version> unless COPILOT_CLI_DIST_DIR names one; `env` prints what it runs with. FAKE_IGNORE_DIST=1: a program that always unpacks;
# FAKE_UNPACK_AS: the version folder it unpacks to.
FAKE_NPM = r"""#!/bin/bash
echo "args=$*" >> "$FAKE_CALLS"
# npm 11 warns of an npm_config_* it does not know, as the real install showed ("Unknown env config "devdir""); npm 12 will refuse it
[ -z "${npm_config_devdir:-}" ] || echo 'npm warn Unknown env config "devdir"' >&2
shift
while [ $# -gt 0 ]; do
    case "$1" in --prefix) prefix=$2; shift 2 ;; -*) shift ;; *) pkg=$1; shift ;; esac
done
pkgdir="$prefix/lib/node_modules/@github/copilot"
native="$pkgdir/node_modules/@github/copilot-linux-x64/copilot"
mkdir -p "$(dirname "$native")" "$prefix/bin"
printf '{"name": "@github/copilot", "version": "1.0.124"}\n' > "$pkgdir/package.json"
printf '#!/usr/bin/env node\n' > "$pkgdir/npm-loader.js"
chmod +x "$pkgdir/npm-loader.js"
ln -s ../lib/node_modules/@github/copilot/npm-loader.js "$prefix/bin/copilot"
cat > "$native" <<'EOF'
#!/bin/bash
if [ -z "${FAKE_IGNORE_DIST:-}" ] && [ -f "${COPILOT_CLI_DIST_DIR:-/none}/index.js" ]; then
    dist=$COPILOT_CLI_DIST_DIR
else
    dist=${COPILOT_CACHE_HOME:-$HOME/.cache/copilot}/pkg/linux-x64/${FAKE_UNPACK_AS:-1.0.124}
    mkdir -p "$dist" && echo js > "$dist/index.js"
fi
case "$1" in
    --version) echo "GitHub Copilot CLI 1.0.124."; [ -z "${FAKE_VERSION_PAUSE:-}" ] || sleep "$FAKE_VERSION_PAUSE"
               echo "Run 'copilot update' to check for updates." ;;
    env) echo "dist=$dist auto_update=${COPILOT_AUTO_UPDATE-unset} args=${*:2}" ;;
esac
EOF
chmod +x "$native"
"""


class CopilotInstall(unittest.TestCase):
    def setUp(self):
        self.base = tempfile.mkdtemp(prefix="copilot-install-")
        self.addCleanup(shutil.rmtree, self.base, ignore_errors=True)
        j = lambda *p: os.path.join(self.base, *p)  # noqa: E731
        self.fakebin, self.calls, self.home, self.prefix = j("fakebin"), j("calls"), j("home"), j("prefix")
        for d in (self.fakebin, self.home):
            os.makedirs(d)
        with open(os.path.join(self.fakebin, "npm"), "w") as f:
            f.write(FAKE_NPM)
        os.chmod(os.path.join(self.fakebin, "npm"), 0o755)
        node = shutil.which("node")
        if node is None:
            self.skipTest("node is not installed")
        os.symlink(node, os.path.join(self.fakebin, "node"))

    def env(self, **extra):
        e = {"PATH": self.fakebin + ":/usr/bin:/bin", "HOME": self.home, "FAKE_CALLS": self.calls, "TMPDIR": self.base}
        e.update(extra)
        return e

    def install(self, **extra):
        open(self.calls, "w").close()
        e = self.env(ADDON_PREFIX=self.prefix, ADDON_VERSION="latest", ADDON_ARCH="amd64", **extra)
        return subprocess.run(["bash", INSTALL], env=e, capture_output=True, text=True, timeout=60, cwd=self.home)

    def run_copilot(self, program=None, **extra):
        r = subprocess.run([program or os.path.join(self.prefix, "bin", "copilot"), "env", "--allow-all"], env=self.env(**extra),
                           capture_output=True, text=True, timeout=30, cwd=self.home)
        self.assertEqual(r.returncode, 0, r.stderr)
        return r.stdout.strip()

    def test_the_package_is_unpacked_into_the_prefix_and_nothing_outside(self):
        r = self.install()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stdout, "", "stdout belongs to the addon being run")
        self.assertIn("copilot: installed GitHub Copilot CLI 1.0.124.", r.stderr)
        self.assertNotIn("Unknown env config", r.stderr)
        with open(self.calls) as f:
            self.assertEqual(f.read(), "args=install -g --prefix %s @github/copilot@latest\n" % self.prefix)
        dist = os.path.join(self.prefix, "lib", "copilot-dist")
        self.assertTrue(os.path.isfile(os.path.join(dist, "index.js")))
        self.assertEqual(os.listdir(self.home), [], "the first run unpacked into a scratch home")
        self.assertEqual(sorted(os.listdir(self.base)), ["calls", "fakebin", "home", "prefix"], "the scratch folder is removed")

    def test_the_launcher_runs_the_program_on_that_package_with_the_updater_off(self):
        self.assertEqual(self.install().returncode, 0)
        dist = os.path.join(self.prefix, "lib", "copilot-dist")
        self.assertEqual(self.run_copilot(), "dist=%s auto_update=false args=--allow-all" % dist)
        self.assertFalse(os.path.exists(os.path.join(self.home, ".cache")), "no workspace gets a copy of the package")
        self.assertEqual(self.run_copilot(COPILOT_AUTO_UPDATE="true"), "dist=%s auto_update=true args=--allow-all" % dist,
                         "the user's value wins")
        moved = os.path.join(self.base, "moved")
        os.rename(self.prefix, moved)   # swarmbox-addon refresh swaps a new install in
        os.symlink(os.path.join(moved, "bin", "copilot"), os.path.join(self.fakebin, "copilot"))
        self.assertEqual(self.run_copilot(os.path.join(self.fakebin, "copilot")), "dist=%s auto_update=false args=--allow-all"
                         % os.path.join(moved, "lib", "copilot-dist"), "found from its own place, through a link too")

    def test_a_version_whose_second_line_comes_after_a_pause_still_installs(self):
        # `--version | head -n 1` under pipefail: head had left, the second line got SIGPIPE, and the install failed (CI, 0.4.10)
        r = self.install(FAKE_VERSION_PAUSE="0.05")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("copilot: installed GitHub Copilot CLI 1.0.124.", r.stderr)

    def test_a_program_that_unpacks_elsewhere_or_ignores_the_package_is_refused(self):
        for extra, msg in (({"FAKE_UNPACK_AS": "9.9.9"}, "did not unpack its package where it used to"),
                           ({"FAKE_IGNORE_DIST": "1"}, "ignored the unpacked package")):
            with self.subTest(extra=extra):
                shutil.rmtree(self.prefix, ignore_errors=True)
                r = self.install(**extra)
                self.assertEqual(r.returncode, 1, r.stderr)
                self.assertIn(msg, r.stderr)


class CopilotStatic(unittest.TestCase):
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
