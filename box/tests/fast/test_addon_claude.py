"""What `swarmbox-addon prepare` does for the claude addon (serve's step 7), and its installer's fetch and cache modes (the host's addon cache): its agent/settings.json seeds the status line of the box (and the classic renderer) in
~/.claude/settings.json, once, without overwriting the user; its agent/mcp.sh copies the box's MCP servers to ~/.claude/mcp-servers.json,
the file the claude function passes with --mcp-config.

A fake HOME in a temporary folder. Run: python3 tests/fast/test_addon_claude.py
"""
import hashlib
import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402
sys.path.insert(0, os.path.join(ROOT, "container", "scripts"))
import swarmbox_agents  # noqa: E402

ADDON = os.path.join(ROOT, "container", "addons", "claude")
MCP_SH = os.path.join(ADDON, "agent", "mcp.sh")
ADDON_SH = os.path.join(ROOT, "container", "scripts", "swarmbox-addon.sh")
LIB = os.path.join(ROOT, "container", "scripts")
STATUSLINE = {"type": "command", "command": "/usr/local/lib/swarmbox/bin/swarmbox-statusline"}
TUI = "default"   # the classic renderer: the whole conversation scrolls, the input with it (not "fullscreen")


class PrepareTest(unittest.TestCase):
    def setUp(self):
        self.base = tempfile.mkdtemp(prefix="claude-prepare-")
        self.addCleanup(shutil.rmtree, self.base, True)
        self.home = os.path.join(self.base, "home")
        os.makedirs(self.home)
        self.settings = os.path.join(self.home, ".claude", "settings.json")

    def run_prepare(self):
        state = os.path.join(self.base, "image-state")
        os.makedirs(state, exist_ok=True)
        e = {"PATH": os.environ["PATH"], "HOME": self.home, "SWARMBOX_BIN_DIR": "/nonexistent", "SWARMBOX_TEST_LIB": LIB, "TMPDIR": self.base, "SWARMBOX_WITH": "claude",
             "SWARMBOX_TEST_IMAGE_ADDONS": os.path.dirname(ADDON), "SWARMBOX_TEST_USER_ADDONS": os.path.join(self.base, "no-user-addons"),
             "SWARMBOX_TEST_IMAGE_STATE": state, "SWARMBOX_TEST_LOCK": os.path.join(self.base, "lock")}
        return subprocess.run(["bash", ADDON_SH, "prepare"], env=e, capture_output=True, text=True, timeout=60, cwd=self.home)

    def seed(self):
        """the step of a prepare that seeds the settings, in this process (test_seeds_only_once... and the broken file run the real prepare)"""
        self.assertEqual(swarmbox_agents.seed_settings(ADDON, {"HOME": self.home})[0], 0)

    def read(self):
        with open(self.settings, encoding="utf-8") as f:
            return json.load(f)

    def write(self, doc):
        os.makedirs(os.path.dirname(self.settings), exist_ok=True)
        with open(self.settings, "w", encoding="utf-8") as f:
            json.dump(doc, f)

    def test_seeds_only_once_with_mode_600_so_a_removed_status_line_stays_removed(self):
        seeded = {"statusLine": STATUSLINE, "tui": TUI, "skipDangerousModePermissionPrompt": True}
        r = self.run_prepare()
        self.assertEqual((r.returncode, r.stdout), (0, ""), r.stderr)
        self.assertEqual(stat.S_IMODE(os.stat(self.settings).st_mode), 0o600)
        self.assertEqual(self.read(), seeded)
        self.write({"theme": "dark"})
        self.seed()
        self.assertEqual(self.read(), {"theme": "dark"})
        os.unlink(self.settings)
        self.seed()
        self.assertEqual(self.read(), seeded)

    def test_keeps_every_key_the_user_has_and_adds_only_what_is_missing(self):
        mine = {"type": "command", "command": "/my/line.sh"}
        self.write({"theme": "dark", "statusLine": mine, "skipDangerousModePermissionPrompt": False})
        self.seed()
        self.assertEqual(self.read(), {"theme": "dark", "statusLine": mine, "skipDangerousModePermissionPrompt": False, "tui": TUI})

    def test_a_broken_settings_file_is_left_untouched_and_reported(self):
        os.makedirs(os.path.dirname(self.settings))
        with open(self.settings, "w", encoding="utf-8") as f:
            f.write("{not json")
        r = self.run_prepare()
        self.assertEqual(r.returncode, 1)
        self.assertIn("not a JSON object", r.stderr)
        with open(self.settings, encoding="utf-8") as f:
            self.assertEqual(f.read(), "{not json")


# The vendor's download server: /latest, /<v>/manifest.json, /<v>/<platform>/claude. Every call is recorded; FAKE_CURL_FAIL fails them all.
FAKE_CURL = r"""#!/bin/sh
echo "curl $*" >> "$FAKE_CALLS"
[ -z "${FAKE_CURL_FAIL:-}" ] || exit 6
out=""
while [ $# -gt 0 ]; do
    case "$1" in -o) out=$2; shift ;; -*) ;; *) url=$1 ;; esac
    shift
done
case "$url" in
    */latest) f="$FAKE_SERVER/latest" ;;
    */manifest.json) f="$FAKE_SERVER/manifest.json" ;;
    */claude) f="$FAKE_SERVER/claude" ;;
    *) exit 22 ;;
esac
if [ -n "$out" ]; then cp "$f" "$out"; else cat "$f"; fi
"""
# The program: `claude install V` writes the launcher, as the real one does; the target it got is recorded.
PROGRAM = '#!/bin/sh\nif [ "$1" = install ]; then echo "install ${2:-none}" >> "$FAKE_CALLS"; mkdir -p "$HOME/.local/bin"; ' \
          'printf "#!/bin/sh\\necho 9.8.7\\n" > "$HOME/.local/bin/claude"; chmod +x "$HOME/.local/bin/claude"; fi\n'


class CacheModeTest(unittest.TestCase):
    """ADDON_FETCH: the program and its manifest, checked, into the folder, nothing installed. ADDON_CACHE: no download, the cached
    program checked again and run as `claude install <its version>` (any other target would download that version)."""
    def setUp(self):
        self.base = tempfile.mkdtemp(prefix="claude-cache-")
        self.addCleanup(shutil.rmtree, self.base, True)
        j = lambda *p: os.path.join(self.base, *p)  # noqa: E731
        self.home, self.server, self.fakebin, self.calls, self.cache = j("home"), j("server"), j("fakebin"), j("calls"), j("cache")
        for d in (self.home, self.server, self.fakebin, self.cache):
            os.makedirs(d)
        open(self.calls, "w").close()
        with open(os.path.join(self.fakebin, "curl"), "w") as f:
            f.write(FAKE_CURL)
        os.chmod(os.path.join(self.fakebin, "curl"), 0o755)
        with open(os.path.join(self.server, "claude"), "w") as f:
            f.write(PROGRAM)
        with open(os.path.join(self.server, "latest"), "w") as f:
            f.write("9.8.7")
        self.manifest(hashlib.sha256(PROGRAM.encode()).hexdigest())

    def manifest(self, sha):
        with open(os.path.join(self.server, "manifest.json"), "w") as f:
            json.dump({"version": "9.8.7", "platforms": {"linux-x64-musl": {"checksum": "0" * 64},
                                                         "linux-x64": {"binary": "claude", "checksum": sha, "size": 1}}}, f, indent=2)

    def run_install(self, **env):
        e = {"PATH": self.fakebin + ":/usr/bin:/bin", "HOME": self.home, "ADDON_PREFIX": os.path.join(self.base, "prefix"),
             "ADDON_VERSION": "latest", "ADDON_ARCH": "amd64", "FAKE_SERVER": self.server, "FAKE_CALLS": self.calls, "TMPDIR": self.base}
        e.update(env)
        return subprocess.run(["bash", os.path.join(ADDON, "install.sh")], env=e, capture_output=True, text=True, timeout=60, cwd=self.home)

    def calls_of(self):
        with open(self.calls) as f:
            return f.read()

    def test_fetch_mode_downloads_and_checks_the_program_and_installs_nothing(self):
        r = self.run_install(ADDON_FETCH=self.cache)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(sorted(os.listdir(self.cache)), ["claude", "manifest.json", "version"])
        with open(os.path.join(self.cache, "version")) as f:
            self.assertEqual(f.read(), "9.8.7\n")
        self.assertIn("/9.8.7/linux-x64/claude", self.calls_of())
        self.assertNotIn("install.sh", self.calls_of())
        self.assertEqual(os.listdir(self.home), [])

    def test_fetch_mode_refuses_a_program_that_does_not_match_the_manifest(self):
        self.manifest("1" * 64)
        r = self.run_install(ADDON_FETCH=self.cache)
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("SHA-256", r.stderr)

    def test_the_cache_installs_with_no_download_and_the_cached_version_as_target(self):
        self.assertEqual(self.run_install(ADDON_FETCH=self.cache).returncode, 0)
        open(self.calls, "w").close()
        r = self.run_install(ADDON_CACHE=self.cache, FAKE_CURL_FAIL="1")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.calls_of(), "install 9.8.7\n")
        self.assertTrue(os.access(os.path.join(self.home, ".local", "bin", "claude"), os.X_OK))

    def test_a_cached_program_that_does_not_match_its_manifest_is_not_run(self):
        self.assertEqual(self.run_install(ADDON_FETCH=self.cache).returncode, 0)
        with open(os.path.join(self.cache, "claude"), "a") as f:
            f.write("# tampered\n")
        open(self.calls, "w").close()
        r = self.run_install(ADDON_CACHE=self.cache, FAKE_CURL_FAIL="1")
        self.assertNotEqual(r.returncode, 0)
        self.assertNotIn("install", self.calls_of())


class McpCopyTest(unittest.TestCase):
    """Claude Code refuses a --mcp-config file that is missing: the copy always exists after a prepare, empty when the box has no list."""

    run_prepare = PrepareTest.run_prepare

    def setUp(self):
        PrepareTest.setUp(self)
        self.src = os.path.join(self.home, ".local", "share", "swarmbox", "mcp-servers.json")
        self.copy = os.path.join(self.home, ".claude", "mcp-servers.json")

    def put_src(self, text):
        os.makedirs(os.path.dirname(self.src), exist_ok=True)
        with open(self.src, "w", encoding="utf-8") as f:
            f.write(text)

    def run_mcp(self):
        """agent/mcp.sh as a prepare runs it (the real prepare is in the tests of the copied list and of the broken one)"""
        r = subprocess.run(["bash", MCP_SH], env={"PATH": os.environ["PATH"], "HOME": self.home, "SWARMBOX_MCP_FILE": self.src}, capture_output=True, text=True, timeout=30)
        self.assertEqual(r.returncode, 0, r.stderr)

    def copied(self):
        with open(self.copy, encoding="utf-8") as f:
            return json.load(f)

    def test_the_box_list_is_copied_and_follows_every_start(self):
        cdp = {"command": "chrome-devtools-mcp", "args": ["--headless"]}
        self.put_src(json.dumps({"mcpServers": {"chrome-devtools": cdp}}))
        self.assertEqual(self.run_prepare().returncode, 0)
        self.assertEqual(self.copied(), {"mcpServers": {"chrome-devtools": cdp}})
        self.assertEqual(stat.S_IMODE(os.stat(self.copy).st_mode), 0o600)
        self.put_src(json.dumps({"mcpServers": {}}))
        self.run_mcp()
        self.assertEqual(self.copied(), {"mcpServers": {}})

    def test_no_list_gives_an_empty_one_and_a_broken_list_is_reported(self):
        self.run_mcp()
        self.assertEqual(self.copied(), {"mcpServers": {}})
        self.put_src("{broken")
        r = self.run_prepare()
        self.assertEqual(r.returncode, 1)
        self.assertIn("prepare-failed: claude: agent/mcp.sh failed", r.stderr)
        self.assertEqual(self.copied(), {"mcpServers": {}})

    def test_the_box_s_layer_of_settings_holds_the_power_hooks_and_the_claude_function_passes_it(self):
        self.run_mcp()
        layer = os.path.join(self.home, ".claude", "swarmbox-settings.json")
        with open(layer, encoding="utf-8") as f:
            hooks = json.load(f)["hooks"]
        self.assertEqual(sorted(hooks), ["PostToolUse", "SessionEnd", "Stop"])
        self.assertEqual({h["command"] for e in hooks.values() for x in e for h in x["hooks"]}, {"swarmbox power hook claude"})
        self.assertEqual(stat.S_IMODE(os.stat(layer).st_mode), 0o600)
        with open(os.path.join(ADDON, "agent", "agent.conf"), encoding="utf-8") as f:
            self.assertIn("--settings {home}/.claude/swarmbox-settings.json", f.read())


class InstallDownloadTest(unittest.TestCase):
    """install.sh with a fake curl that fails: one line names the addon and the step, the vendor installer never runs."""

    def test_a_failed_download_of_the_installer_is_named_and_exits_non_zero(self):
        base = tempfile.mkdtemp(prefix="claude-install-")
        self.addCleanup(shutil.rmtree, base, True)
        fakebin, calls = os.path.join(base, "fakebin"), os.path.join(base, "calls.txt")
        os.makedirs(fakebin)
        with open(os.path.join(fakebin, "curl"), "w") as f:
            f.write('#!/bin/sh\necho "curl $*" >> "$FAKE_CALLS"\necho "curl: (22) The requested URL returned error: 503" >&2\nexit 22\n')
        os.chmod(os.path.join(fakebin, "curl"), 0o755)
        env = {"PATH": fakebin + ":/usr/bin:/bin", "HOME": os.path.join(base, "home"), "ADDON_PREFIX": os.path.join(base, "prefix"),
               "FAKE_CALLS": calls}
        r = subprocess.run(["bash", os.path.join(ADDON, "install.sh")], env=env, capture_output=True, text=True, timeout=30, cwd=base)
        self.assertEqual(r.returncode, 1, r.stderr)
        self.assertIn("claude: could not download the installer from claude.ai (curl exit 22)\n", r.stderr)
        with open(calls) as f:
            self.assertEqual(f.read(), "curl -fsSL --retry 3 --retry-delay 2 https://claude.ai/install.sh\n")
        self.assertFalse(os.path.exists(os.path.join(base, "prefix")))


class StaticTest(unittest.TestCase):
    def test_the_script_is_executable_and_passes_bash_n_and_shellcheck(self):
        self.assertTrue(os.access(MCP_SH, os.X_OK))
        self.assertEqual(subprocess.run(["bash", "-n", MCP_SH]).returncode, 0)
        if shutil.which("shellcheck"):
            r = subprocess.run(["shellcheck", "-s", "bash", MCP_SH], capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stdout)


if __name__ == "__main__":
    unittest.main()
