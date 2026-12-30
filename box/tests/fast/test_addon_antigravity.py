"""The antigravity addon (command agy): its installer with a fake vendor server, and its manifest.

The real install (the vendor's release server) is in tests/slow/test_addon_real.py. Run with: python3 -W error tests/fast/test_addon_antigravity.py
"""
import hashlib
import json
import os
import shutil
import stat
import subprocess
import sys
import tarfile
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402
sys.path.insert(0, os.path.join(ROOT, "container", "scripts"))
import swarmbox_agents  # noqa: E402

ADDON = os.path.join(ROOT, "container", "addons", "antigravity")
INSTALL = os.path.join(ADDON, "install.sh")
MCP_SH = os.path.join(ADDON, "agent", "mcp.sh")
TRUST_SH = os.path.join(ADDON, "agent", "trust.sh")
ADDON_SH = os.path.join(ROOT, "container", "scripts", "swarmbox-addon.sh")
LIB = os.path.join(ROOT, "container", "scripts")

# the fake vendor server: the manifest names the tarball by a path under FAKE_SERVER; every call is recorded
FAKE_CURL = r"""#!/bin/sh
echo "curl $*" >> "$FAKE_CALLS"
out=""
while [ $# -gt 0 ]; do
    case "$1" in -o) out=$2; shift ;; -*) ;; *) url=$1 ;; esac
    shift
done
[ -z "${FAKE_CURL_FAIL:-}" ] || exit 22
case "$url" in *"${FAKE_CURL_FAIL_ON:-//never//}"*) echo "curl: (22) The requested URL returned error: 404" >&2; exit 22 ;; esac
case "$url" in
    */manifests/*) f="$FAKE_SERVER/manifest.json" ;;
    *) f="$FAKE_SERVER/payload.tar.gz" ;;
esac
if [ -n "$out" ]; then cp "$f" "$out"; else cat "$f"; fi
"""
AGY = '#!/bin/sh\necho "1.2.3"\necho "$HOME" >> "$FAKE_CALLS"\n'


class InstallTest(unittest.TestCase):
    def setUp(self):
        self.base = tempfile.mkdtemp(prefix="agy-install-")
        self.addCleanup(shutil.rmtree, self.base, ignore_errors=True)
        self.home = os.path.join(self.base, "home")
        self.prefix = os.path.join(self.base, "prefix")
        self.server = os.path.join(self.base, "server")
        self.fakebin = os.path.join(self.base, "fakebin")
        self.calls = os.path.join(self.base, "calls.txt")
        for d in (self.home, self.server, self.fakebin):
            os.makedirs(d)
        with open(self.calls, "w"):
            pass
        with open(os.path.join(self.fakebin, "curl"), "w") as f:
            f.write(FAKE_CURL)
        os.chmod(os.path.join(self.fakebin, "curl"), 0o755)
        self.publish()

    def publish(self, sha=None, url="https://example.invalid/agy/cli_linux_x64.tar.gz", member="antigravity", upper=False):
        src = os.path.join(self.server, "antigravity")
        with open(src, "w") as f:
            f.write(AGY)
        os.chmod(src, 0o755)
        tgz = os.path.join(self.server, "payload.tar.gz")
        with tarfile.open(tgz, "w:gz") as t:
            t.add(src, arcname=member)
        with open(tgz, "rb") as f:
            digest = hashlib.sha512(f.read()).hexdigest()
        if upper:
            digest = digest.upper()
        with open(os.path.join(self.server, "manifest.json"), "w") as f:
            f.write('{\n  "version": "1.2.3",\n  "url": "%s",\n  "sha512": "%s"\n}\n' % (url, sha or digest))

    def install(self, version="latest", arch="amd64", **env):
        e = {"PATH": self.fakebin + ":/usr/bin:/bin", "HOME": self.home, "ADDON_PREFIX": self.prefix, "ADDON_ARCH": arch,
             "FAKE_SERVER": self.server, "FAKE_CALLS": self.calls, "TMPDIR": self.base}
        if version is not None:
            e["ADDON_VERSION"] = version
        e.update(env)
        return subprocess.run(["bash", INSTALL], env=e, capture_output=True, text=True, timeout=60, cwd=self.base)

    def test_installs_agy_into_the_local_bin_and_records_it(self):
        r = self.install()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stdout, "")  # stdout belongs to the addon
        agy = os.path.join(self.home, ".local", "bin", "agy")
        self.assertTrue(os.access(agy, os.X_OK))
        with open(os.path.join(self.prefix, "installed")) as f:
            self.assertEqual(f.read(), "requested=latest\nreported=1.2.3\narch=amd64\n")

    def test_the_manifest_asked_for_is_the_one_of_the_platform(self):
        self.assertEqual(self.install(arch="arm64").returncode, 0)
        with open(self.calls) as f:
            self.assertIn("/manifests/linux_arm64.json", f.read())

    def test_the_vendor_installer_is_never_run_and_nothing_else_is_written(self):
        self.assertEqual(self.install().returncode, 0)
        found = []
        for root, dirs, files in os.walk(self.base):
            if root.startswith((self.prefix, self.fakebin, self.server)):
                continue
            found += [os.path.relpath(os.path.join(root, n), self.base) for n in files + dirs]
        self.assertEqual(sorted(f for f in found if f not in ("home", "prefix", "fakebin", "server", "calls.txt")),
                         [os.path.join("home", ".local"), os.path.join("home", ".local", "bin"), os.path.join("home", ".local", "bin", "agy")])
        with open(self.calls) as f:
            self.assertNotIn("install.sh", f.read())

    def test_the_version_check_does_not_touch_the_home_of_the_user(self):
        self.assertEqual(self.install().returncode, 0)
        with open(self.calls) as f:
            homes = [line.strip() for line in f if line.startswith("/")]
        self.assertTrue(homes)
        self.assertNotIn(self.home, homes)

    def test_a_download_that_does_not_match_the_checksum_installs_nothing(self):
        self.publish(sha="0" * 128)
        r = self.install()
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("SHA-512", r.stderr)
        self.assertFalse(os.path.exists(os.path.join(self.home, ".local", "bin", "agy")))
        self.assertFalse(os.path.exists(os.path.join(self.prefix, "installed")))

    def test_fetch_mode_keeps_the_verified_release_and_installs_nothing(self):
        fetch = os.path.join(self.base, "fetch")
        os.makedirs(fetch)
        r = self.install(ADDON_FETCH=fetch)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(sorted(os.listdir(fetch)), ["manifest.json", "payload", "version"])
        with open(os.path.join(fetch, "version")) as f:
            self.assertEqual(f.read(), "1.2.3\n")
        self.assertFalse(os.path.exists(os.path.join(self.home, ".local")))
        self.assertFalse(os.path.exists(os.path.join(self.prefix, "installed")))

    def test_the_cache_installs_with_no_network_and_is_checked_against_its_manifest(self):
        cache = os.path.join(self.base, "cache")
        os.makedirs(cache)
        self.assertEqual(self.install(ADDON_FETCH=cache).returncode, 0)
        open(self.calls, "w").close()
        r = self.install(ADDON_CACHE=cache, FAKE_CURL_FAIL="1")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue(os.access(os.path.join(self.home, ".local", "bin", "agy"), os.X_OK))
        with open(self.calls) as f:
            self.assertNotIn("curl", f.read())
        with open(os.path.join(cache, "payload"), "ab") as f:
            f.write(b"x")
        r = self.install(ADDON_CACHE=cache, FAKE_CURL_FAIL="1")
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("SHA-512", r.stderr)

    def test_a_url_that_is_not_https_is_refused(self):
        self.publish(url="http://example.invalid/agy.tar.gz")
        r = self.install()
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("https", r.stderr)

    def test_a_failing_download_names_the_step_and_installs_nothing(self):
        for fail_on, line in (("/manifests/", "antigravity: could not download the release manifest from the vendor (curl exit 22)"),
                              ("/agy/", "antigravity: could not download the release from https://example.invalid/agy/cli_linux_x64.tar.gz "
                                        "(curl exit 22)")):
            with self.subTest(step=fail_on):
                r = self.install(FAKE_CURL_FAIL_ON=fail_on)
                self.assertEqual(r.returncode, 1)
                self.assertIn(line + "\n", r.stderr)
                self.assertFalse(os.path.exists(os.path.join(self.prefix, "installed")))
        with open(self.calls) as f:
            self.assertTrue(all("--retry 3 --retry-delay 2" in c for c in f if c.startswith("curl ")))

    def test_the_program_is_found_with_or_without_a_leading_dot_and_a_hash_in_capitals_matches(self):
        self.publish(member="./antigravity", upper=True)
        r = self.install()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue(os.access(os.path.join(self.home, ".local", "bin", "agy"), os.X_OK))

    def test_an_archive_without_the_program_says_so_and_installs_nothing(self):
        self.publish(member="other")
        r = self.install()
        self.assertEqual(r.returncode, 1)
        self.assertIn("antigravity: the download has no antigravity program\n", r.stderr)
        self.assertFalse(os.path.exists(os.path.join(self.home, ".local", "bin")) and os.listdir(os.path.join(self.home, ".local", "bin")))

    def test_a_failed_rename_leaves_no_temporary_copy(self):
        write_mv = os.path.join(self.fakebin, "mv")
        with open(write_mv, "w") as f:
            f.write("#!/bin/sh\necho 'mv: cannot move' >&2\nexit 1\n")
        os.chmod(write_mv, 0o755)
        r = self.install()
        self.assertNotEqual(r.returncode, 0)
        self.assertEqual(os.listdir(os.path.join(self.home, ".local", "bin")), [])

    def test_a_pinned_version_is_refused_because_the_vendor_offers_only_the_newest(self):
        r = self.install(version="1.0.0")
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("newest", r.stderr)
        self.assertFalse(os.path.exists(os.path.join(self.home, ".local", "bin", "agy")))

    def test_a_missing_version_falls_back_to_latest(self):
        self.assertEqual(self.install(version=None).returncode, 0)

    def test_an_unsupported_architecture_is_refused(self):
        self.assertNotEqual(self.install(arch="riscv64").returncode, 0)

    def test_a_running_agy_is_replaced_by_a_rename_and_not_overwritten(self):
        self.assertEqual(self.install().returncode, 0)
        agy = os.path.join(self.home, ".local", "bin", "agy")
        before = os.stat(agy).st_ino
        os.remove(self.calls)
        open(self.calls, "w").close()
        self.assertEqual(self.install().returncode, 0)
        self.assertNotEqual(os.stat(agy).st_ino, before)
        self.assertEqual([n for n in os.listdir(os.path.dirname(agy))], ["agy"])  # no temporary file is left


@unittest.skipUnless(shutil.which("jq"), "needs jq")
class PrepareTest(unittest.TestCase):
    def setUp(self):
        self.base = tempfile.mkdtemp(prefix="agy-prepare-")
        self.addCleanup(shutil.rmtree, self.base, ignore_errors=True)
        self.home = os.path.join(self.base, "home")
        os.makedirs(self.home)
        self.settings = os.path.join(self.home, ".gemini", "antigravity-cli", "settings.json")

    def run_prepare(self):
        """what serve's step 7 runs for the addon: `swarmbox-addon prepare` (its agent/mcp.sh, then its agent/settings.json seeded)"""
        state = os.path.join(self.base, "image-state")
        os.makedirs(state, exist_ok=True)
        e = {"PATH": os.environ["PATH"], "HOME": self.home, "SWARMBOX_BIN_DIR": "/nonexistent", "SWARMBOX_TEST_LIB": LIB, "TMPDIR": self.base, "SWARMBOX_WITH": "antigravity",
             "SWARMBOX_TEST_IMAGE_ADDONS": os.path.dirname(ADDON), "SWARMBOX_TEST_USER_ADDONS": os.path.join(self.base, "no-user-addons"),
             "SWARMBOX_TEST_IMAGE_STATE": state, "SWARMBOX_TEST_LOCK": os.path.join(self.base, "lock")}
        return subprocess.run(["bash", ADDON_SH, "prepare"], env=e, capture_output=True, text=True, timeout=60, cwd=self.home)

    def seed(self):
        """the step of a prepare that seeds the settings, in this process: (exit code, message). The real prepare is in test_seeds_default_settings..."""
        return swarmbox_agents.seed_settings(ADDON, {"HOME": self.home})

    def read_settings(self):
        with open(self.settings, encoding="utf-8") as f:
            return json.load(f)

    def test_seeds_default_settings_once_with_mode_600_so_a_reset_to_agys_default_is_respected(self):
        r = self.run_prepare()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stdout, "")
        self.assertTrue(os.path.isfile(self.settings))
        self.assertEqual(stat.S_IMODE(os.stat(self.settings).st_mode), 0o600)
        cfg = self.read_settings()
        self.assertEqual(cfg["statusLine"], {"type": "command", "command": "/usr/local/lib/swarmbox/bin/swarmbox-statusline"})
        self.assertEqual(cfg["altScreenMode"], "never")   # the whole conversation scrolls, the input with it
        self.assertEqual(cfg["colorScheme"], "tokyo night")
        self.assertIs(cfg["showFeedbackSurvey"], False)
        self.assertIs(cfg["allowNonWorkspaceAccess"], True)
        # Never touches Claude Code's folder
        self.assertFalse(os.path.exists(os.path.join(self.home, ".claude")))
        self.assertFalse(os.path.exists(os.path.join(self.home, ".gemini", "config", "plugins")), "no list of MCP servers: no plugin")
        # Simulate user running `/statusline delete` or resetting colorScheme to terminal (agy removes keys matching its defaults)
        with open(self.settings, "w", encoding="utf-8") as f:
            json.dump({"model": "Gemini 4 Neon (High)"}, f)
        self.assertEqual(self.seed()[0], 0)
        self.assertEqual(self.read_settings(), {"model": "Gemini 4 Neon (High)"})
        # Deleting the file completely re-seeds SwarmBox defaults
        os.unlink(self.settings)
        self.assertEqual(self.seed()[0], 0)
        self.assertEqual(self.read_settings()["statusLine"]["command"], "/usr/local/lib/swarmbox/bin/swarmbox-statusline")

    def test_merges_missing_defaults_without_overwriting_existing_user_keys(self):
        os.makedirs(os.path.dirname(self.settings), exist_ok=True)
        existing = {
            "colorScheme": "dark",
            "model": "Gemini 4 Neon (High)",
            "trustedWorkspaces": ["/home/agent/proj"],
            "statusLine": {"type": "command", "command": "/my/custom.sh"},
        }
        with open(self.settings, "w", encoding="utf-8") as f:
            json.dump(existing, f)
        self.assertEqual(self.seed()[0], 0)
        cfg = self.read_settings()
        self.assertEqual(cfg["colorScheme"], "dark")
        self.assertEqual(cfg["model"], "Gemini 4 Neon (High)")
        self.assertEqual(cfg["trustedWorkspaces"], ["/home/agent/proj"])
        self.assertEqual(cfg["statusLine"], {"type": "command", "command": "/my/custom.sh"})
        self.assertIs(cfg["showFeedbackSurvey"], False)
        self.assertIs(cfg["allowNonWorkspaceAccess"], True)

    def test_broken_settings_json_is_left_untouched_and_reports_error(self):
        os.makedirs(os.path.dirname(self.settings), exist_ok=True)
        with open(self.settings, "w", encoding="utf-8") as f:
            f.write("{not valid json")
        rc, message = self.seed()      # what a prepare makes of it: the same test of test_addon_claude.py
        self.assertEqual(rc, 1)
        self.assertIn("not a JSON object", message)
        with open(self.settings, encoding="utf-8") as f:
            self.assertEqual(f.read(), "{not valid json")


class PrepareMcpTest(unittest.TestCase):
    """agy gets the MCP servers of the box through a plugin of SwarmBox's own, rewritten at every start."""

    run_prepare = PrepareTest.run_prepare

    def setUp(self):
        PrepareTest.setUp(self)
        self.plugin = os.path.join(self.home, ".gemini", "config", "plugins", "swarmbox")
        self.src = os.path.join(self.home, ".local", "share", "swarmbox", "mcp-servers.json")   # the box's list (swarmbox-mcp)
        os.makedirs(os.path.dirname(self.src))

    def write_src(self, text):
        with open(self.src, "w", encoding="utf-8") as f:
            f.write(text)

    def run_mcp(self):
        """agent/mcp.sh as a prepare runs it"""
        return subprocess.run(["bash", MCP_SH], env={"PATH": os.environ["PATH"], "HOME": self.home, "SWARMBOX_MCP_FILE": self.src}, capture_output=True, text=True, timeout=30)

    def servers(self):
        with open(os.path.join(self.plugin, "mcp_config.json"), encoding="utf-8") as f:
            return json.load(f)["mcpServers"]

    def test_the_box_mcp_servers_become_a_plugin_and_follow_every_start(self):
        cdp = {"command": "chrome-devtools-mcp", "args": ["--browserUrl=http://127.0.0.1:9222"], "env": {}}
        self.write_src(json.dumps({"mcpServers": {"chrome-devtools": cdp}}))
        self.assertEqual(self.run_prepare().returncode, 0)
        self.assertEqual(self.servers(), {"chrome-devtools": cdp})
        with open(os.path.join(self.plugin, "plugin.json"), encoding="utf-8") as f:
            self.assertEqual(json.load(f)["name"], "swarmbox")
        self.assertEqual(stat.S_IMODE(os.stat(os.path.join(self.plugin, "mcp_config.json")).st_mode), 0o600)
        self.assertFalse(os.path.exists(os.path.join(self.home, ".gemini", "config", "mcp_config.json")), "the user's own file is not touched")
        # Settings are seeded once, but the servers follow the box at every start
        self.write_src(json.dumps({"mcpServers": {}}))
        self.assertEqual(self.run_mcp().returncode, 0)
        self.assertEqual(self.servers(), {})

    def test_a_broken_source_keeps_the_plugin(self):
        self.write_src(json.dumps({"mcpServers": {"a": {"command": "a"}}}))
        self.assertEqual(self.run_mcp().returncode, 0)
        self.write_src("{broken")
        r = self.run_mcp()
        self.assertEqual(r.returncode, 1)
        self.assertIn("not a usable MCP file", r.stderr)
        self.assertEqual(self.servers(), {"a": {"command": "a"}})


@unittest.skipUnless(shutil.which("jq"), "needs jq")
class TrustTest(unittest.TestCase):
    """agy asks whether it trusts every folder not in its trustedWorkspaces; trust.sh adds the folder a session starts in."""

    def setUp(self):
        self.home = tempfile.mkdtemp(prefix="agy-trust-")
        self.addCleanup(shutil.rmtree, self.home, ignore_errors=True)
        self.settings = os.path.join(self.home, ".gemini", "antigravity-cli", "settings.json")
        self.wt = os.path.join(self.home, ".local", "share", "swarmbox", "worktrees", "repo")
        os.makedirs(os.path.join(self.wt, "alive"))

    def trust(self, folder):
        r = subprocess.run(["bash", TRUST_SH, folder], env={"PATH": "/usr/bin:/bin", "HOME": self.home}, capture_output=True, text=True, timeout=30)
        self.assertEqual((r.returncode, r.stdout, r.stderr), (0, "", ""))

    def write(self, text):
        os.makedirs(os.path.dirname(self.settings), exist_ok=True)
        with open(self.settings, "w", encoding="utf-8") as f:
            f.write(text)

    def read(self):
        with open(self.settings, encoding="utf-8") as f:
            return json.load(f)

    def test_adds_the_folder_and_its_real_path_keeps_the_users_keys_and_drops_worktrees_that_are_gone(self):
        os.symlink(os.path.join(self.wt, "alive"), os.path.join(self.home, "link"))
        link, alive, dead = os.path.join(self.home, "link"), os.path.join(self.wt, "alive"), os.path.join(self.wt, "dead")
        self.trust(link)
        self.assertEqual(self.read(), {"trustedWorkspaces": [link, alive]})
        self.assertEqual(stat.S_IMODE(os.stat(self.settings).st_mode), 0o600)
        self.write(json.dumps({"model": "m", "trustedWorkspaces": ["/elsewhere/gone", dead, alive]}))
        self.trust(self.home)
        self.assertEqual(self.read(), {"model": "m", "trustedWorkspaces": ["/elsewhere/gone", alive, self.home]})
        self.assertEqual(sorted(os.listdir(os.path.dirname(self.settings))), ["settings.json"])

    def test_a_settings_file_that_is_not_an_object_is_left_untouched(self):
        for text in ("[1]", "{broken", json.dumps({"trustedWorkspaces": "x"})):
            with self.subTest(text=text):
                self.write(text)
                self.trust(self.home)
                with open(self.settings, encoding="utf-8") as f:
                    self.assertEqual(f.read(), text)


class StaticTest(unittest.TestCase):
    def test_the_scripts_pass_bash_n_and_shellcheck(self):
        for f in (INSTALL, MCP_SH, TRUST_SH):
            self.assertTrue(os.access(f, os.X_OK), f)
            self.assertEqual(subprocess.run(["bash", "-n", f]).returncode, 0, f)
        for f in (INSTALL, MCP_SH, TRUST_SH):
            if shutil.which("shellcheck"):
                r = subprocess.run(["shellcheck", "-s", "bash", f], capture_output=True, text=True)
                self.assertEqual(r.returncode, 0, r.stdout)

    def test_the_manifest_is_a_self_updating_addon_named_antigravity_that_provides_agy(self):
        with open(os.path.join(ADDON, "addon.conf")) as f:
            text = f.read()
        for line in ("NAME=antigravity", 'COMMANDS="agy"', "VERSION=latest", "UPDATE=self", 'UPDATE_CMD="agy update"'):
            self.assertIn(line + "\n", text)


if __name__ == "__main__":
    unittest.main()
