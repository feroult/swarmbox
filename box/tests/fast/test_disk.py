"""swarmbox-disk and claude/prepare.sh (docs/storage.md).

Tests `swarmbox-disk status [--json]`, all `clean` targets (containers, nix, worktrees, agents, caches, safe),
Claude Code old-version retention (active + 1 newest previous) in both `swarmbox-disk` and `addons/claude/prepare.sh`,
disk threshold levels (ok, warn, critical), missing-program graceful degradation, and CLI help / usage errors.

Everything runs in a temporary HOME with fake companion programs via SWARMBOX_DISK_*_BIN and SWARMBOX_TEST_STATVFS.
Run: python3 tests/fast/test_disk.py
"""
import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import clean_env  # noqa: E402,F401

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SCRIPT = os.path.join(ROOT, "container", "scripts", "swarmbox-disk.py")
CLAUDE_PREPARE = os.path.join(ROOT, "container", "addons", "claude", "prepare.sh")
GIB = 1 << 30


def write_exec(path, text):
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
    os.chmod(path, 0o755)


def write_bytes(path, size, mtime=None):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(b"x" * size)
    if mtime is not None:
        os.utime(path, (mtime, mtime))


class DiskBase(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-disk-")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.home = os.path.join(self.tmp, "home")
        self.fakebin = os.path.join(self.tmp, "fakebin")
        os.makedirs(self.home)
        os.makedirs(self.fakebin)
        self.calls_log = os.path.join(self.tmp, "calls.log")
        self.podman_state = os.path.join(self.tmp, "podman.json")
        self.wt_state = os.path.join(self.tmp, "wt.json")
        self.nix_state = os.path.join(self.tmp, "nix.json")

        self.podman_bin = os.path.join(self.fakebin, "swarmbox-podman")
        self.stack_bin = os.path.join(self.fakebin, "swarmbox-stack")
        self.wt_bin = os.path.join(self.fakebin, "swarmbox-worktree")
        self.nix_bin = os.path.join(self.fakebin, "nix")
        self.pnpm_bin = os.path.join(self.fakebin, "pnpm")

        self._write_fakes()
        self.set_podman_state(img_size=2000, img_rec=1500, cnt_size=300, cnt_rec=200, vol_size=500, vol_rec=500,
                              img_total=3, cnt_total=2, vol_total=1)
        self.set_nix_state([1000, 2500])
        self.set_wt_state(candidates=2, reclaimable=4000, items=[
            {"kind": "worktree", "size": 2500, "candidate": True},
            {"kind": "worktree", "size": 1500, "candidate": True},
            {"kind": "worktree", "size": 1000, "candidate": False},
        ])

    def _write_fakes(self):
        write_exec(self.podman_bin, r'''#!/usr/bin/env python3
import json, os, sys
log = os.environ["FAKE_CALLS_LOG"]
with open(log, "a") as f:
    f.write("podman " + " ".join(sys.argv[1:]) + "\n")
st_path = os.environ["FAKE_PODMAN_STATE"]
st = json.load(open(st_path))
if sys.argv[1:] == ["status", "--json"]:
    print(json.dumps(st))
    sys.exit(0)
if sys.argv[1:2] == ["prune"]:
    what = sys.argv[2]
    if what == "all":
        sp = st["space"]
        sp["images"]["size"] -= sp["images"]["reclaimable"]
        sp["images"]["reclaimable"] = 0
        sp["containers"]["size"] -= sp["containers"]["reclaimable"]
        sp["containers"]["reclaimable"] = 0
        json.dump(st, open(st_path, "w"))
        print("swarmbox-podman: pruned all", file=sys.stderr)
        sys.exit(0)
    if what == "dangling":
        dangling = st.pop("dangling_bytes", 0)
        st["space"]["images"]["size"] = max(0, st["space"]["images"]["size"] - dangling)
        st["space"]["images"]["reclaimable"] = max(0, st["space"]["images"]["reclaimable"] - dangling)
        json.dump(st, open(st_path, "w"))
        print("swarmbox-podman: pruned dangling", file=sys.stderr)
        sys.exit(0)
sys.exit(2)
''')
        write_exec(self.nix_bin, r'''#!/usr/bin/env python3
import json, os, sys
with open(os.environ["FAKE_CALLS_LOG"], "a") as f:
    f.write("nix " + " ".join(sys.argv[1:]) + "\n")
if sys.argv[1:] == ["path-info", "--all", "--json"]:
    print(open(os.environ["FAKE_NIX_STATE"]).read())
    sys.exit(0)
sys.exit(2)
''')
        write_exec(self.stack_bin, r'''#!/usr/bin/env python3
import json, os, sys
with open(os.environ["FAKE_CALLS_LOG"], "a") as f:
    f.write("stack " + " ".join(sys.argv[1:]) + "\n")
if sys.argv[1:] == ["gc"]:
    p = os.environ["FAKE_NIX_STATE"]
    data = json.load(open(p))
    # drop first store path to simulate GC freeing space
    if isinstance(data, dict) and data:
        first = next(iter(data))
        del data[first]
        json.dump(data, open(p, "w"))
    print("swarmbox-stack: freed 0.1 GB", file=sys.stderr)
    sys.exit(0)
sys.exit(2)
''')
        write_exec(self.wt_bin, r'''#!/usr/bin/env python3
import json, os, sys
with open(os.environ["FAKE_CALLS_LOG"], "a") as f:
    f.write("worktree " + " ".join(sys.argv[1:]) + "\n")
p = os.environ["FAKE_WT_STATE"]
st = json.load(open(p))
if sys.argv[1:] == ["cleanup"]:
    print(json.dumps(st))
    sys.exit(0)
if sys.argv[1:] == ["cleanup", "--yes"]:
    st["items"] = [it for it in st.get("items", []) if not it.get("candidate")]
    st["candidates"] = 0
    st["reclaimable"] = 0
    st["dry_run"] = False
    json.dump(st, open(p, "w"))
    print(json.dumps(st))
    sys.exit(0)
sys.exit(2)
''')
        write_exec(self.pnpm_bin, r'''#!/usr/bin/env python3
import os, shutil, sys
with open(os.environ["FAKE_CALLS_LOG"], "a") as f:
    f.write("pnpm " + " ".join(sys.argv[1:]) + "\n")
if sys.argv[1:] == ["store", "prune"]:
    store = os.path.join(os.environ["HOME"], ".local", "share", "pnpm", "store")
    unreferenced = os.path.join(store, "unref.bin")
    if os.path.exists(unreferenced):
        os.unlink(unreferenced)
    sys.exit(0)
sys.exit(2)
''')

    def set_podman_state(self, img_size=0, img_rec=0, cnt_size=0, cnt_rec=0, vol_size=0, vol_rec=0,
                         img_total=0, cnt_total=0, vol_total=0, dangling_bytes=0, available=True):
        if not available:
            doc = {"available": False, "reason": "no podman in this box"}
        else:
            doc = {
                "available": True,
                "dangling_bytes": dangling_bytes,
                "space": {
                    "images": {"total": img_total, "active": 1, "size": img_size, "reclaimable": img_rec},
                    "containers": {"total": cnt_total, "active": 1, "size": cnt_size, "reclaimable": cnt_rec},
                    "volumes": {"total": vol_total, "active": 0, "size": vol_size, "reclaimable": vol_rec},
                },
            }
        with open(self.podman_state, "w", encoding="utf-8") as f:
            json.dump(doc, f)

    def set_nix_state(self, sizes):
        doc = {"/nix/store/%d-pkg" % i: {"narSize": s} for i, s in enumerate(sizes)}
        with open(self.nix_state, "w", encoding="utf-8") as f:
            json.dump(doc, f)

    def set_wt_state(self, candidates=0, reclaimable=0, items=None):
        doc = {"ok": True, "dry_run": True, "candidates": candidates, "reclaimable": reclaimable, "items": items or []}
        with open(self.wt_state, "w", encoding="utf-8") as f:
            json.dump(doc, f)

    def env(self, statvfs=None, **extra):
        sv = statvfs if statvfs is not None else {"total": 60 * GIB, "used": 30 * GIB, "free": 30 * GIB}
        e = {
            "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
            "HOME": self.home,
            "LANG": "C.UTF-8",
            "SWARMBOX_TEST_HOME": self.home,
            "SWARMBOX_TEST_STATVFS": json.dumps(sv),
            "SWARMBOX_DISK_PODMAN_BIN": self.podman_bin,
            "SWARMBOX_DISK_STACK_BIN": self.stack_bin,
            "SWARMBOX_DISK_WORKTREE_BIN": self.wt_bin,
            "SWARMBOX_DISK_NIX_BIN": self.nix_bin,
            "SWARMBOX_DISK_PNPM_BIN": self.pnpm_bin,
            "FAKE_CALLS_LOG": self.calls_log,
            "FAKE_PODMAN_STATE": self.podman_state,
            "FAKE_NIX_STATE": self.nix_state,
            "FAKE_WT_STATE": self.wt_state,
        }
        e.update(extra)
        return e

    def run_disk(self, *args, statvfs=None, **extra):
        return subprocess.run([sys.executable, SCRIPT, *args], env=self.env(statvfs=statvfs, **extra),
                              capture_output=True, text=True, timeout=30)

    def calls(self):
        if not os.path.exists(self.calls_log):
            return []
        with open(self.calls_log, encoding="utf-8") as f:
            return [ln.strip() for ln in f if ln.strip()]

    def setup_claude_versions(self):
        vdir = os.path.join(self.home, ".local", "share", "claude", "versions")
        bdir = os.path.join(self.home, ".local", "bin")
        os.makedirs(vdir, exist_ok=True)
        os.makedirs(bdir, exist_ok=True)
        # 1.0 (oldest, 1000B), 2.0 (active! middle mtime, 2000B), 3.0 (newest mtime, 3000B), 0.9 (very old, 500B)
        write_bytes(os.path.join(vdir, "0.9.0"), 500, mtime=1000)
        write_bytes(os.path.join(vdir, "1.0.0"), 1000, mtime=2000)
        write_bytes(os.path.join(vdir, "2.0.0"), 2000, mtime=3000)
        write_bytes(os.path.join(vdir, "3.0.0"), 3000, mtime=4000)
        # directory and symlink inside versions/ must never be touched
        os.makedirs(os.path.join(vdir, "keep-dir"), exist_ok=True)
        write_bytes(os.path.join(vdir, "keep-dir", "inside"), 100, mtime=500)
        os.symlink(os.path.join(vdir, "2.0.0"), os.path.join(vdir, "current-link"))
        # active launcher points to 2.0.0 (not the newest mtime!)
        os.symlink(os.path.join(vdir, "2.0.0"), os.path.join(bdir, "claude"))
        return vdir


class StatusContractTest(DiskBase):
    def test_status_json_matches_strict_contract(self):
        self.setup_claude_versions()
        write_bytes(os.path.join(self.home, ".local", "share", "swarmbox", "addons", "codex", "bin"), 700)
        write_bytes(os.path.join(self.home, ".cache", "npm", "a.tgz"), 400)
        write_bytes(os.path.join(self.home, ".local", "share", "pnpm", "store", "pkg.bin"), 600)

        r = self.run_disk("status", "--json")
        self.assertEqual((r.returncode, r.stderr), (0, ""), r.stderr)
        data = json.loads(r.stdout)

        self.assertEqual(set(data.keys()), {"disk", "buckets", "actions"})
        d = data["disk"]
        self.assertEqual(d["path"], self.home)
        self.assertEqual((d["total"], d["used"], d["free"]), (60 * GIB, 30 * GIB, 30 * GIB))
        self.assertEqual(d["percent"], 50.0)
        self.assertEqual(d["level"], "ok")

        b = data["buckets"]
        self.assertEqual(set(b.keys()), {"containers", "nix", "worktrees", "addons", "agents", "caches", "system"})
        # containers: size includes volumes (2000+300+500=2800), reclaimable excludes volumes (1500+200=1700)
        self.assertEqual(b["containers"]["size"], 2800)
        self.assertEqual(b["containers"]["reclaimable"], 1700)
        self.assertIs(b["containers"]["available"], True)
        self.assertIn("3 images", b["containers"]["detail"])

        self.assertEqual(b["nix"], {"size": 3500, "available": True})
        self.assertEqual(b["worktrees"], {"size": 5000, "reclaimable": 4000, "count": 2, "available": True})
        self.assertEqual(b["addons"], {"size": 700})
        # agents: 0.9.0(500) + 1.0.0(1000) + 2.0.0(2000 active) + 3.0.0(3000 newest other) = 6500; reclaimable = 1500 (2 old)
        self.assertEqual(b["agents"], {"size": 6500, "reclaimable": 1500, "old_versions": 2})
        self.assertEqual(b["caches"], {"size": 1000, "reclaimable": 1000})

        tracked = 2800 + 3500 + 5000 + 700 + 6500 + 1000
        self.assertEqual(b["system"], {"size": 30 * GIB - tracked})

        self.assertEqual(data["actions"], [
            {"id": "containers", "reclaimable": 1700, "available": True, "safe": False},
            {"id": "nix", "reclaimable": None, "available": True, "safe": False},
            {"id": "worktrees", "reclaimable": 4000, "available": True, "safe": False},
            {"id": "agents", "reclaimable": 1500, "available": True, "safe": True},
            {"id": "caches", "reclaimable": 1000, "available": True, "safe": True},
        ])

    def test_status_human_output_prints_buckets(self):
        r = self.run_disk("status")
        self.assertEqual((r.returncode, r.stderr), (0, ""), r.stderr)
        for label in ("disk", "containers", "nix", "worktrees", "addons", "agents", "caches", "system"):
            self.assertIn(label, r.stdout)

    def test_threshold_levels_ok_warn_critical(self):
        cases = (
            ({"total": 60 * GIB, "used": 30 * GIB, "free": 30 * GIB}, "ok"),
            ({"total": 60 * GIB, "used": 48 * GIB, "free": 12 * GIB}, "warn"),      # 80.0%
            ({"total": 10 * GIB, "used": 6 * GIB, "free": 4 * GIB}, "warn"),       # < 5 GiB free (60%)
            ({"total": 60 * GIB, "used": 56 * GIB, "free": 4 * GIB}, "critical"),  # 93.3% >= 92%
            ({"total": 10 * GIB, "used": 9 * GIB, "free": 1 * GIB}, "critical"),   # < 2 GiB free
        )
        for sv, want in cases:
            with self.subTest(sv=sv, want=want):
                r = self.run_disk("status", "--json", statvfs=sv)
                self.assertEqual(r.returncode, 0, r.stderr)
                self.assertEqual(json.loads(r.stdout)["disk"]["level"], want)

    def test_missing_programs_degrade_gracefully(self):
        r = self.run_disk("status", "--json", SWARMBOX_DISK_PODMAN_BIN="", SWARMBOX_DISK_NIX_BIN="",
                          SWARMBOX_DISK_WORKTREE_BIN="", SWARMBOX_DISK_STACK_BIN="")
        self.assertEqual((r.returncode, r.stderr), (0, ""), r.stderr)
        data = json.loads(r.stdout)
        self.assertIs(data["buckets"]["containers"]["available"], False)
        self.assertIs(data["buckets"]["nix"]["available"], False)
        self.assertIs(data["buckets"]["worktrees"]["available"], False)
        actions = {a["id"]: a for a in data["actions"]}
        self.assertIs(actions["containers"]["available"], False)
        self.assertIs(actions["nix"]["available"], False)
        self.assertIs(actions["worktrees"]["available"], False)
        self.assertIs(actions["agents"]["available"], True)
        self.assertIs(actions["caches"]["available"], True)


class CleanTest(DiskBase):
    def test_clean_containers_calls_prune_all_never_volumes(self):
        r = self.run_disk("clean", "containers")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("podman prune all", self.calls())
        self.assertNotIn("podman prune volumes", self.calls())
        self.assertIn("swarmbox-disk: freed 1.7 kB", r.stderr)

    def test_clean_nix_calls_stack_gc(self):
        r = self.run_disk("clean", "nix")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("stack gc", self.calls())
        self.assertIn("swarmbox-disk: freed 1.0 kB", r.stderr)

    def test_clean_worktrees_calls_cleanup_yes_and_keeps_stdout_clean(self):
        r = self.run_disk("clean", "worktrees")
        self.assertEqual((r.returncode, r.stdout), (0, ""), r.stderr)
        self.assertIn("worktree cleanup --yes", self.calls())
        self.assertIn("swarmbox-disk: freed 4.0 kB", r.stderr)

    def test_clean_agents_keeps_active_and_newest_other_only(self):
        vdir = self.setup_claude_versions()
        r = self.run_disk("clean", "agents")
        self.assertEqual((r.returncode, r.stdout), (0, ""), r.stderr)
        self.assertIn("swarmbox-disk: freed 1.5 kB", r.stderr)
        remaining = sorted(os.listdir(vdir))
        self.assertEqual(remaining, ["2.0.0", "3.0.0", "current-link", "keep-dir"])
        self.assertTrue(os.path.isfile(os.path.join(vdir, "keep-dir", "inside")))

    def test_clean_caches_clears_xdg_caches_and_runs_pnpm_prune(self):
        write_bytes(os.path.join(self.home, ".cache", "npm", "tarball"), 500)
        write_bytes(os.path.join(self.home, ".cache", "pip", "wheel"), 300)
        write_bytes(os.path.join(self.home, ".cache", "node", "v24"), 200)
        write_bytes(os.path.join(self.home, ".local", "share", "pnpm", "store", "unref.bin"), 800)
        write_bytes(os.path.join(self.home, ".local", "share", "pnpm", "store", "kept.bin"), 400)
        # symlink inside cache must not traverse outside
        outside = os.path.join(self.tmp, "outside-secret")
        os.makedirs(outside)
        write_bytes(os.path.join(outside, "keep"), 999)
        os.symlink(outside, os.path.join(self.home, ".cache", "pnpm"))

        r = self.run_disk("clean", "caches")
        self.assertEqual((r.returncode, r.stdout), (0, ""), r.stderr)
        self.assertIn("pnpm store prune", self.calls())
        self.assertIn("swarmbox-disk: freed 1.8 kB", r.stderr)
        self.assertEqual(os.listdir(os.path.join(self.home, ".cache", "npm")), [])
        self.assertFalse(os.path.exists(os.path.join(self.home, ".local", "share", "pnpm", "store", "unref.bin")))
        self.assertTrue(os.path.exists(os.path.join(self.home, ".local", "share", "pnpm", "store", "kept.bin")))
        self.assertTrue(os.path.exists(os.path.join(outside, "keep")))

    def test_clean_caches_without_pnpm_clears_store_safely(self):
        write_bytes(os.path.join(self.home, ".local", "share", "pnpm", "store", "pkg.bin"), 900)
        r = self.run_disk("clean", "caches", SWARMBOX_DISK_PNPM_BIN="")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(os.listdir(os.path.join(self.home, ".local", "share", "pnpm", "store")), [])
        self.assertIn("swarmbox-disk: freed 900 B", r.stderr)

    def test_clean_safe_runs_agents_and_dangling_podman_only(self):
        vdir = self.setup_claude_versions()
        self.set_podman_state(img_size=2000, img_rec=1500, dangling_bytes=600, img_total=2)
        r = self.run_disk("clean", "safe")
        self.assertEqual((r.returncode, r.stdout), (0, ""), r.stderr)
        self.assertEqual(sorted(os.listdir(vdir)), ["2.0.0", "3.0.0", "current-link", "keep-dir"])
        self.assertIn("podman prune dangling --older-than 24h", self.calls())
        self.assertNotIn("podman prune all", self.calls())
        self.assertIn("swarmbox-disk: freed 2.1 kB", r.stderr)

    def test_clean_safe_when_nothing_freed_and_no_podman(self):
        r = self.run_disk("clean", "safe", SWARMBOX_DISK_PODMAN_BIN="")
        self.assertEqual((r.returncode, r.stdout), (0, ""), r.stderr)
        self.assertEqual(r.stderr.strip(), "swarmbox-disk: freed 0 B")

    def test_clean_missing_program_exits_3(self):
        for target, key in (("containers", "SWARMBOX_DISK_PODMAN_BIN"),
                            ("nix", "SWARMBOX_DISK_STACK_BIN"),
                            ("worktrees", "SWARMBOX_DISK_WORKTREE_BIN")):
            with self.subTest(target=target):
                r = self.run_disk("clean", target, **{key: ""})
                self.assertEqual(r.returncode, 3)


class CliTest(DiskBase):
    def test_help_and_usage_errors(self):
        for word in ("-h", "--help", "help"):
            r = self.run_disk(word)
            self.assertEqual((r.returncode, r.stderr), (0, ""))
            self.assertIn("swarmbox-disk status", r.stdout)
        for sub in ("status", "clean"):
            r = self.run_disk(sub, "--help")
            self.assertEqual((r.returncode, r.stderr), (0, ""))
            self.assertIn(sub, r.stdout)
        for bad in ((), ("bogus",), ("status", "--bogus"), ("clean",), ("clean", "volumes"), ("clean", "safe", "extra")):
            with self.subTest(bad=bad):
                r = self.run_disk(*bad)
                self.assertEqual((r.returncode, r.stdout), (2, ""))
                self.assertIn("try: swarmbox-disk --help", r.stderr)


class ClaudePrepareTest(DiskBase):
    def run_prepare(self):
        return subprocess.run(["bash", CLAUDE_PREPARE], env={"PATH": os.environ["PATH"], "HOME": self.home},
                              capture_output=True, text=True, timeout=30)

    def test_prepare_prunes_old_versions_keeping_active_and_newest_other(self):
        vdir = self.setup_claude_versions()
        r = self.run_prepare()
        self.assertEqual((r.returncode, r.stdout), (0, ""), r.stderr)
        self.assertEqual(sorted(os.listdir(vdir)), ["2.0.0", "3.0.0", "current-link", "keep-dir"])
        self.assertIn("removed 2 old versions", r.stderr)

        # second run is a silent no-op
        r2 = self.run_prepare()
        self.assertEqual((r2.returncode, r2.stdout, r2.stderr), (0, "", ""))

    def test_prepare_ignores_symlinked_versions_dir(self):
        outside = os.path.join(self.tmp, "outside-versions")
        os.makedirs(outside)
        for i in range(4):
            write_bytes(os.path.join(outside, "1.0.%d" % i), 100, mtime=1000 + i)
        os.makedirs(os.path.join(self.home, ".local", "share", "claude"))
        os.symlink(outside, os.path.join(self.home, ".local", "share", "claude", "versions"))
        r = self.run_prepare()
        self.assertEqual((r.returncode, r.stdout, r.stderr), (0, "", ""))
        self.assertEqual(len(os.listdir(outside)), 4)

    def test_prepare_is_executable_and_shellcheck_clean(self):
        self.assertTrue(os.access(CLAUDE_PREPARE, os.X_OK))
        self.assertEqual(subprocess.run(["bash", "-n", CLAUDE_PREPARE]).returncode, 0)
        if shutil.which("shellcheck"):
            r = subprocess.run(["shellcheck", "-s", "bash", CLAUDE_PREPARE], capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stdout)


if __name__ == "__main__":
    unittest.main()
