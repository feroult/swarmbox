"""The installs of serve step 12 (`swarmbox-addon startup`) and their record, <run>/addons.json (docs/design.md, "Step 12 and its
record"), read back by `swarmbox-addon status`. A fake installer stands for the vendor's: it writes when it started and ended, sleeps
FAKE_SLEEP, fails when its addon is named in FAKE_FAIL_NAMES, and takes the host's addon cache (ADDON_CACHE) when it is given one.
Run: python3 tests/fast/test_addon_startup.py
"""
import fcntl
import json
import os
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from addon_support import ADDON, Base, make_addon  # noqa: E402

INSTALLER = r"""#!/bin/bash
set -eu
name=${ADDON_PREFIX%/*}; name=${name##*/}
if [ -n "${ADDON_FETCH:-}" ]; then
    echo payload > "$ADDON_FETCH/blob"
    echo 1.0.0 > "$ADDON_FETCH/version"
    exit 0
fi
echo "$(date +%s.%N) start $name ${ADDON_CACHE:+cache}" >> "$FAKE_REC"
if [ -n "${FAKE_BARRIER_DIR:-}" ] && [ -n "${FAKE_BARRIER_N:-}" ]; then
    mkdir -p "$FAKE_BARRIER_DIR"
    : > "$FAKE_BARRIER_DIR/$name"
    _w=0
    while [ "$(set -- "$FAKE_BARRIER_DIR"/*; echo $#)" -lt "$FAKE_BARRIER_N" ] && [ "$_w" -lt 250 ]; do
        sleep 0.01
        _w=$((_w + 1))
    done
fi
if [ -n "${FAKE_HOLD:-}" ] && mkdir "$FAKE_HOLD.first" 2>/dev/null; then      # the first one holds its slot until another has said that it waits
    _w=0
    until grep -qs "waits for one to end" "$FAKE_HOLD"/*/log || [ "$_w" -ge 1000 ]; do sleep 0.01; _w=$((_w + 1)); done
fi
[ -z "${FAKE_SLEEP:-}" ] || sleep "$FAKE_SLEEP"
case " ${FAKE_FAIL_NAMES:-} " in *" $name "*) echo "curl: could not resolve host" >&2; exit 6 ;; esac
mkdir -p "$ADDON_PREFIX/bin"
printf '#!/bin/sh\necho %s\n' "$name" > "$ADDON_PREFIX/bin/$name"
chmod +x "$ADDON_PREFIX/bin/$name"
echo "$(date +%s.%N) end $name" >> "$FAKE_REC"
"""


class StartupBase(Base):
    def setUp(self):
        super().setUp()
        os.makedirs(os.path.join(self.base, "run"))
        self.record = os.path.join(self.base, "run", "addons.json")
        os.makedirs(os.path.join(self.base, "host"))
        with open(os.path.join(self.base, "host", "VERSION"), "w") as f:
            f.write("1.0\n")
        for n in ("aa", "bb"):
            make_addon(self.image, n, install=INSTALLER, COMMANDS='"%s"' % n, VERSION="latest", PREFETCH="verified")

    def env(self, **extra):
        e = super().env(**extra)
        e.setdefault("SWARMBOX_TEST_POLL", "0.02")
        return e

    def load(self):
        with open(self.record) as f:
            return json.load(f)

    def by_name(self):
        return {a["name"]: a for a in self.load()["addons"]}

    def spans(self):
        """name -> (start, end) of each install, from the fake installer's lines."""
        out = {}
        with open(self.rec) as f:
            for line in f:
                t, what, name = line.split()[:3]
                out.setdefault(name, [None, None])[0 if what == "start" else 1] = float(t)
        return out

    def prefetch(self, *names):
        os.makedirs(os.path.join(self.base, "addon-cache"), exist_ok=True)
        r = self.addon("prefetch", "--to", os.path.join(self.base, "addon-cache"), *names)
        self.assertEqual(r.returncode, 0, r.stderr)


class Record(StartupBase):
    def status(self, *args):
        return self.addon("status", *args)

    def test_every_addon_installed_gives_a_done_record_that_says_ok_and_where_each_came_from(self):
        self.prefetch("aa")          # in the host's cache; bb is downloaded
        r = self.addon("startup", "aa", "bb")
        self.assertEqual((r.returncode, r.stdout), (0, ""), r.stderr)
        d = self.load()
        self.assertEqual((d["schema"], d["state"], d["ok"], d["sync"]), (1, "done", True, "ok"))
        self.assertIsInstance(d["finished"], int)
        self.assertEqual([(a["name"], a["state"], a["source"], a["reason"]) for a in d["addons"]],
                         [("aa", "installed", "cache", None), ("bb", "installed", "download", None)])
        r = self.status("--json")
        self.assertEqual((r.returncode, json.loads(r.stdout)["state"]), (0, "done"))
        # the next start: nothing is installed again
        os.unlink(self.rec)
        self.assertEqual(self.addon("startup", "aa").returncode, 0)
        self.assertEqual(self.by_name()["aa"]["source"], "present")
        self.assertFalse(os.path.exists(self.rec), "nothing ran the installer")

    def test_a_failed_install_is_failed_with_its_reason_and_the_others_still_install(self):
        r = self.addon("startup", "aa", "bb", "nope", FAKE_FAIL_NAMES="bb")
        self.assertEqual(r.returncode, 1)
        self.assertEqual(r.stdout.split("\n"), ["failed bb", "failed nope", ""])
        d, a = self.load(), self.by_name()
        self.assertEqual((d["state"], d["ok"]), ("done", False))
        self.assertEqual(a["aa"]["state"], "installed")
        self.assertEqual(a["bb"]["state"], "failed")
        self.assertIn("the install of bb failed", a["bb"]["reason"])
        self.assertIn("no addon named 'nope'", a["nope"]["reason"])
        self.assertIn("curl: could not resolve host", r.stderr, "the installer's own words go to serve.log")
        r = self.status()
        self.assertEqual(r.returncode, 1)
        self.assertIn("nope", r.stdout)

    def test_plan_writes_every_addon_queued_and_installs_nothing(self):
        r = self.addon("startup", "--plan", "aa", "bb", "aa")
        self.assertEqual(r.returncode, 0, r.stderr)
        d = self.load()
        self.assertEqual((d["state"], d["ok"], d["sync"], d["started"]), ("installing", None, "queued", None))
        self.assertEqual([(a["name"], a["state"]) for a in d["addons"]], [("aa", "queued"), ("bb", "queued")])
        self.assertFalse(os.path.exists(self.rec))
        self.assertEqual(self.status().returncode, 4, "still installing")

    def test_status_without_a_record_is_2(self):
        r = self.status("--json")
        self.assertEqual(r.returncode, 2)
        self.assertEqual(json.loads(r.stdout)["err"], "no_record")

    def test_status_wait_returns_when_the_installs_end(self):
        self.addon("startup", "--plan", "aa")
        p = subprocess.Popen(["bash", ADDON, "startup", "aa"], env=self.env(FAKE_SLEEP="0.04"), cwd=self.base,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.addCleanup(p.wait)
        r = self.status("--wait", "30")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("aa", r.stdout)

    def test_a_failed_sync_is_in_the_record_and_on_stdout(self):
        make_addon(self.image, "pinned", install="#!/bin/sh\nexit 1\n", COMMANDS='"pinned"', VERSION="2.0")
        pdir = os.path.join(self.addons, "pinned", "1.0", "bin")
        os.makedirs(pdir)
        with open(os.path.join(pdir, "pinned"), "w") as f:
            f.write("#!/bin/sh\n")
        os.chmod(os.path.join(pdir, "pinned"), 0o755)
        with open(os.path.join(self.addons, "pinned", "1.0", ".swarmbox-env"), "w") as f:
            f.write("ARCH=amd64\nVERSION=1.0\n")
        os.symlink("1.0", os.path.join(self.addons, "pinned", "current"))
        r = self.addon("startup", "aa")
        self.assertEqual((r.returncode, r.stdout), (1, "sync-failed\n"), r.stderr)
        d = self.load()
        self.assertEqual((d["sync"], d["ok"]), ("failed", False))


class Parallel(StartupBase):
    def overlap(self, a, b):
        s = self.spans()
        return s[a][0] < s[b][1] and s[b][0] < s[a][1]

    def test_installs_from_the_cache_run_side_by_side(self):
        self.prefetch("aa", "bb")
        r = self.addon("startup", "aa", "bb",
                       FAKE_BARRIER_DIR=os.path.join(self.base, "barrier-cache"), FAKE_BARRIER_N="2",
                       SWARMBOX_ADDONS_DOWNLOADS="1")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue(self.overlap("aa", "bb"), self.spans())

    def test_downloads_take_at_most_the_slots_of_swarmbox_addons_downloads(self):
        r = self.addon("startup", "aa", "bb", FAKE_HOLD=self.record + ".d", SWARMBOX_ADDONS_DOWNLOADS="1")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertFalse(self.overlap("aa", "bb"), self.spans())
        self.assertIn("waits for one to end", r.stderr)
        self.assertEqual(self.load()["downloads"], 1)

    def test_with_two_slots_two_downloads_run_side_by_side(self):
        r = self.addon("startup", "aa", "bb",
                       FAKE_BARRIER_DIR=os.path.join(self.base, "barrier-dl"), FAKE_BARRIER_N="2",
                       SWARMBOX_ADDONS_DOWNLOADS="2")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue(self.overlap("aa", "bb"), self.spans())

    def test_the_lock_of_one_addon_does_not_hold_up_another(self):
        os.makedirs(self.lock[:-len(".lock")] + ".locks")
        with open(self.lock[:-len(".lock")] + ".locks/addon.aa", "a") as f:
            fcntl.flock(f, fcntl.LOCK_EX)
            r = self.addon("install", "bb")
            self.assertEqual(r.returncode, 0, r.stderr)
            r = self.addon("install", "aa", SWARMBOX_TEST_LOCK_WAIT="0.05")
        self.assertEqual(r.returncode, 69)
        self.assertIn("another install of aa is running", r.stderr)


if __name__ == "__main__":
    unittest.main()
