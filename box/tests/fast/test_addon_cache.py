"""The host's addon cache (docs/addons.md, "The addon cache"): `swarmbox-addon prefetch` fills it with what an installer fetches
(ADDON_FETCH), and `install` takes it (ADDON_CACHE) only when it matches; a stale, corrupt, partial or mismatched entry, or an install
from it that fails, falls back to the normal download; no cache behaves as before. A fake installer stands for the vendor's: it fails
its download when FAKE_OFFLINE is set, so an install that succeeds offline came from the cache.
Run: python3 tests/fast/test_addon_cache.py
"""
import os
import shutil
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from addon_support import Base, make_addon  # noqa: E402

INSTALLER = r"""#!/bin/bash
set -eu
echo "$ADDON_VERSION|${ADDON_CACHE:-}|${ADDON_FETCH:-}|$HOME" >> "$FAKE_REC"
if [ -n "${ADDON_FETCH:-}" ]; then
    [ -z "${FAKE_FETCH_FAIL:-}" ] || { echo "curl: could not resolve host" >&2; exit 6; }
    echo payload > "$ADDON_FETCH/blob"
    mkdir -p "$ADDON_FETCH/sub" && echo more > "$ADDON_FETCH/sub/part"
    echo "${FAKE_FETCH_VERSION:-1.0.0}" > "$ADDON_FETCH/version"
    exit 0
fi
if [ -n "${ADDON_CACHE:-}" ]; then
    [ -z "${FAKE_CACHE_INSTALL_FAIL:-}" ] || { echo "the vendor checksum does not match" >&2; exit 1; }
    src="cache $(cat "$ADDON_CACHE/version")"
else
    [ -z "${FAKE_OFFLINE:-}" ] || { echo "curl: could not resolve host" >&2; exit 6; }
    src=network
fi
mkdir -p "$ADDON_PREFIX/bin"
printf '#!/bin/sh\necho "%s"\n' "$src" > "$ADDON_PREFIX/bin/cached"
chmod +x "$ADDON_PREFIX/bin/cached"
"""
DAY = 86400
NOW = 1_800_000_000
SHA_A, SHA_B = "a" * 64, "b" * 64


class CacheBase(Base):
    def setUp(self):
        super().setUp()
        self.cache = os.path.join(self.base, "addon-cache")
        os.makedirs(self.cache)
        self.hostdir = os.path.join(self.base, "host")
        self.image_version("1.0")
        self.conf(VERSION="latest")

    def image_version(self, v):
        os.makedirs(self.hostdir, exist_ok=True)
        with open(os.path.join(self.hostdir, "VERSION"), "w") as f:
            f.write(v + "\n")

    def conf(self, level=None, **over):
        c = dict(COMMANDS='"cached"', PREFETCH="verified")
        c.update(over)
        c = {k: v for k, v in c.items() if v is not None}
        return make_addon(level or self.image, "cached", install=INSTALLER, **c)

    def run_addon(self, *args, **env):
        env.setdefault("SWARMBOX_TEST_NOW", str(NOW))
        return self.addon(*args, **env)

    def prefetch(self, **env):
        r = self.run_addon("prefetch", "--to", self.cache, "cached", **env)
        self.assertEqual(r.returncode, 0, r.stderr)
        return r

    def install(self, *args, **env):
        env.setdefault("FAKE_OFFLINE", "1")
        shutil.rmtree(os.path.join(self.addons, "cached"), ignore_errors=True)
        r = self.run_addon("install", "cached", *args, **env)
        return r, self.program()

    def program(self):
        p = os.path.join(self.addons, "cached", "current", "bin", "cached")
        if not os.path.exists(p):
            return None
        with open(p) as f:
            return f.read().split('"')[1]

    @staticmethod
    def write(path, text):
        with open(path, "w") as f:
            f.write(text)

    def meta(self):
        with open(os.path.join(self.cache, "cached", "meta")) as f:
            return dict(line.rstrip("\n").split("=", 1) for line in f if "=" in line)

    def assertFromCache(self, r, prog, version="1.0.0"):
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(prog, "cache " + version, r.stderr)

    def assertDownloaded(self, r, prog, reason):
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(prog, "network", r.stderr)
        self.assertIn(reason, r.stderr)


class Prefetch(CacheBase):
    def test_prefetch_writes_a_complete_entry_and_nothing_in_the_home(self):
        self.prefetch()
        e = os.path.join(self.cache, "cached")
        self.assertEqual(sorted(os.listdir(e)), ["SHA256SUMS", "files", "meta"])
        self.assertEqual(self.meta(), {"addon": "cached", "version": "1.0.0", "requested": "latest", "arch": "amd64",
                                       "libc": self.meta()["libc"], "fetched": str(NOW), "swarmbox": "1.0",
                                       "prefetch": "verified", "sha256": ""})
        with open(os.path.join(e, "SHA256SUMS")) as f:
            self.assertEqual([line.split()[1] for line in f], ["./blob", "./sub/part", "./version"])
        self.assertEqual(os.listdir(self.home), [], "a prefetch writes nothing per box")
        fetch_home = self.records()[0][3]
        self.assertNotEqual(fetch_home, self.home)
        self.assertFalse(os.path.exists(fetch_home), "its scratch HOME is thrown away")

    def test_a_failed_prefetch_keeps_the_entry_it_had(self):
        self.prefetch()
        before = self.meta()
        r = self.run_addon("prefetch", "--to", self.cache, "cached", FAKE_FETCH_FAIL="1", SWARMBOX_TEST_NOW=str(NOW + DAY))
        self.assertEqual(r.returncode, 1)
        self.assertEqual(self.meta(), before)
        self.assertEqual(sorted(os.listdir(self.cache)), ["cached"], "no half-written entry is left beside it")

    def test_an_addon_without_prefetch_has_nothing_to_fetch(self):
        self.conf(PREFETCH=None)
        r = self.prefetch()
        self.assertIn("nothing to prefetch", r.stderr)
        self.assertEqual(os.listdir(self.cache), [])

    def test_only_the_image_manifest_is_prefetched(self):
        self.conf(level=self.user, VERSION="latest")
        shutil.rmtree(os.path.join(self.image, "cached"))
        r = self.run_addon("prefetch", "--to", self.cache, "cached")
        self.assertEqual(r.returncode, 1)
        self.assertEqual(os.listdir(self.cache), [])

    def test_prefetch_needs_a_folder_and_a_name(self):
        for args in (("cached",), ("--to", self.cache)):
            with self.subTest(args=args):
                self.assertEqual(self.run_addon("prefetch", *args).returncode, 64)


class Install(CacheBase):
    def test_a_warm_cache_installs_with_no_network(self):
        self.prefetch()
        r, prog = self.install()
        self.assertFromCache(r, prog)
        self.assertEqual(self.records()[-1][1], os.path.join(self.cache, "cached", "files"))

    def test_no_cache_behaves_as_before(self):
        shutil.rmtree(self.cache)
        r, prog = self.install(FAKE_OFFLINE="")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(prog, "network")
        self.assertNotIn("addon cache", r.stderr)
        self.assertEqual([rec[1] for rec in self.records()], [""])

    def test_a_latest_entry_older_than_the_limit_is_downloaded_again(self):
        self.prefetch()
        later = str(NOW + 31 * DAY)
        self.assertDownloaded(*self.install(FAKE_OFFLINE="", SWARMBOX_TEST_NOW=later), "31 days old")
        self.assertFromCache(*self.install(SWARMBOX_TEST_NOW=later, SWARMBOX_ADDONS_CACHE_MAX_AGE="60"))
        self.assertDownloaded(*self.install(FAKE_OFFLINE="", SWARMBOX_ADDONS_CACHE_MAX_AGE="0", SWARMBOX_TEST_NOW=str(NOW + 1)),
                              "days old")

    def test_a_corrupt_or_partial_entry_falls_back_to_the_download(self):
        e = os.path.join(self.cache, "cached")
        cases = (
            ("corrupt", lambda: self.write(os.path.join(e, "files", "blob"), "tampered\n"), "do not match"),
            ("a file missing", lambda: os.remove(os.path.join(e, "files", "sub", "part")), "do not match"),
            ("no meta", lambda: os.remove(os.path.join(e, "meta")), "no meta"),
            ("no sums", lambda: os.remove(os.path.join(e, "SHA256SUMS")), "incomplete"),
            ("no files", lambda: shutil.rmtree(os.path.join(e, "files")), "incomplete"),
        )
        self.prefetch()
        good = shutil.copytree(e, os.path.join(self.base, "good-entry"))
        for name, spoil, reason in cases:
            with self.subTest(name):
                shutil.rmtree(e, ignore_errors=True)
                shutil.copytree(good, e)
                spoil()
                self.assertDownloaded(*self.install(FAKE_OFFLINE=""), reason)

    def test_a_forced_install_of_a_latest_addon_downloads_the_newest(self):
        self.prefetch()
        self.assertDownloaded(*self.install("--force", FAKE_OFFLINE=""), "newest release")

    def test_an_entry_of_another_machine_is_not_used(self):
        self.prefetch()
        for env, reason in (({"SWARMBOX_TEST_ARCH": "arm64"}, "amd64"), ({"SWARMBOX_TEST_LIBC": "musl"}, "musl")):
            with self.subTest(env=env):
                self.assertDownloaded(*self.install(FAKE_OFFLINE="", **env), reason)

    def test_an_install_from_the_cache_that_fails_is_downloaded_instead(self):
        self.prefetch()
        r, prog = self.install(FAKE_OFFLINE="", FAKE_CACHE_INSTALL_FAIL="1")
        self.assertDownloaded(r, prog, "downloading it instead")
        self.assertEqual([bool(rec[1]) for rec in self.records()[1:]], [True, False])

    def test_a_user_level_manifest_never_takes_the_cache(self):
        self.prefetch()
        self.conf(level=self.user, VERSION="latest")
        r, prog = self.install(FAKE_OFFLINE="")
        self.assertEqual(prog, "network", r.stderr)


class Pinned(CacheBase):
    def setUp(self):
        super().setUp()
        self.conf(VERSION="1.0.0", SHA256_amd64=SHA_A, SHA256_arm64=SHA_A)
        self.prefetch()

    def test_the_same_version_and_checksum_install_from_the_cache_at_any_age_and_forced(self):
        self.assertEqual(self.meta()["sha256"], SHA_A)
        self.assertFromCache(*self.install(SWARMBOX_TEST_NOW=str(NOW + 400 * DAY)))
        self.assertFromCache(*self.install("--force"))

    def test_another_version_or_checksum_is_downloaded(self):
        for over, reason in (({"VERSION": "1.0.1"}, "not 1.0.1"), ({"SHA256_amd64": SHA_B, "SHA256_arm64": SHA_B}, "checksum")):
            with self.subTest(over=over):
                self.conf(**dict({"VERSION": "1.0.0", "SHA256_amd64": SHA_A, "SHA256_arm64": SHA_A}, **over))
                self.assertDownloaded(*self.install(FAKE_OFFLINE=""), reason)


class Unverified(CacheBase):
    def test_without_a_vendor_checksum_only_the_same_swarmbox_version_uses_it(self):
        self.conf(VERSION="latest", PREFETCH="unverified")
        self.prefetch()
        self.assertFromCache(*self.install())
        self.image_version("1.1")
        self.assertDownloaded(*self.install(FAKE_OFFLINE=""), "publishes no checksum")


class Manifest(CacheBase):
    def test_prefetch_takes_verified_or_unverified_only(self):
        self.conf(PREFETCH="maybe")
        r = self.run_addon("validate", self.image)
        self.assertEqual(r.returncode, 1)
        self.assertIn("PREFETCH must be verified or unverified", r.stdout + r.stderr)


if __name__ == "__main__":
    unittest.main()
