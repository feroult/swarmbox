"""`swarmbox-gpu setup` (container/scripts/swarmbox-gpu.sh): the host's GPU inside the box and in its nested containers (docs/gpu.md).

Every path it reads or writes sits under a mktemp root (SWARMBOX_TEST_GPU_ROOT); it writes without sudo (SWARMBOX_TEST_GPU_SUDO empty);
nvidia-ctk and ldconfig are fakes that record their calls. Nothing touches /etc, /run or /var/run of the machine.
Run: python3 tests/fast/test_gpu.py
"""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

SCRIPT = os.path.join(ROOT, "container", "scripts", "swarmbox-gpu.sh")
SPEC = "etc/cdi/swarmbox-nvidia.yaml"   # podman build (buildah) reads only /etc/cdi
OLDSPEC = "var/run/cdi/swarmbox-nvidia.yaml"
DROPIN = "etc/containers/containers.conf.d/50-swarmbox-gpu.conf"
LDCONF = "etc/ld.so.conf.d/swarmbox-gpu.conf"
NIXDRV = "run/opengl-driver/lib"

# writes the spec where --output says, as nvidia-ctk does; FAKE_CTK_FAIL=1 fails
FAKE_CTK = """#!/bin/sh
echo "$*" >> "$FAKE_LOG"
[ "${FAKE_CTK_FAIL:-0}" = 0 ] || exit 1
for a in "$@"; do case $a in --output=*) o=${a#--output=} ;; esac; done
printf 'cdiVersion: 0.5.0\\nkind: nvidia.com/gpu\\ndevices:\\n- name: all\\n' > "$o"
"""


class GpuSetupTest(unittest.TestCase):
    def setUp(self):
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="swarmbox-test-gpu."))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.root = os.path.join(self.tmp, "root")
        self.bin = os.path.join(self.tmp, "bin")
        os.makedirs(self.bin)
        self.log = os.path.join(self.tmp, "calls")
        for name, text in (("nvidia-ctk", FAKE_CTK), ("ldconfig", '#!/bin/sh\necho ldconfig >> "$FAKE_LOG"\n')):
            with open(os.path.join(self.bin, name), "w") as f:
                f.write(text)
            os.chmod(os.path.join(self.bin, name), 0o755)

    def read(self, path):
        with open(path) as f:
            return f.read()

    def p(self, rel):
        return os.path.join(self.root, rel)

    def files(self, *rels):
        for rel in rels:
            os.makedirs(os.path.dirname(self.p(rel)), exist_ok=True)
            open(self.p(rel), "w").close()

    def setup(self, gpu="auto", ctk=True, **extra):
        env = {"PATH": self.bin + os.pathsep + os.environ["PATH"], "HOME": self.tmp, "SWARMBOX_TEST_GPU_ROOT": self.root,
               "SWARMBOX_TEST_GPU_SUDO": "", "SWARMBOX_TEST_LDCONFIG": os.path.join(self.bin, "ldconfig"),
               "SWARMBOX_TEST_NVIDIA_CTK": os.path.join(self.bin, "nvidia-ctk") if ctk else "swarmbox-test-no-ctk",
               "FAKE_LOG": self.log, "TMPDIR": self.tmp}
        if gpu is not None:
            env["SWARMBOX_GPU"] = gpu
        env.update(extra)
        return subprocess.run(["bash", SCRIPT, "setup"], env=env, capture_output=True, text=True, timeout=30)

    def calls(self):
        return self.read(self.log).splitlines() if os.path.exists(self.log) else []

    def links(self):
        d = self.p(NIXDRV)
        return {n: os.readlink(os.path.join(d, n)) for n in sorted(os.listdir(d))} if os.path.isdir(d) else {}

    def test_wsl_puts_the_driver_in_the_loader_cache_links_it_for_nix_and_gives_the_nested_containers_the_gpu(self):
        self.files("usr/lib/wsl/lib/libcuda.so.1", "usr/lib/wsl/lib/libdxcore.so")
        r = self.setup()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.read(self.p(LDCONF)), "/usr/lib/wsl/lib\n")
        self.assertIn("ldconfig", self.calls())
        self.assertEqual(self.links(), {"libcuda.so.1": "/usr/lib/wsl/lib/libcuda.so.1", "libdxcore.so": "/usr/lib/wsl/lib/libdxcore.so"})
        self.assertIn("cdi generate --output=" + self.p(SPEC), self.calls())
        self.assertIn('devices = ["nvidia.com/gpu=all"]', self.read(self.p(DROPIN)))

    def test_on_linux_only_the_driver_libraries_of_the_shared_folder_are_linked_and_the_cache_is_left_alone(self):
        self.files(*("usr/lib/x86_64-linux-gnu/" + n for n in ("libcuda.so.1", "libnvidia-ml.so.1", "libc.so.6", "libstdc++.so.6")))
        r = self.setup()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(sorted(self.links()), ["libcuda.so.1", "libnvidia-ml.so.1"])
        self.assertFalse(os.path.exists(self.p(LDCONF)))
        self.assertNotIn("ldconfig", self.calls())

    def test_a_driver_update_drops_the_links_of_the_libraries_that_are_gone(self):
        self.files("usr/lib/x86_64-linux-gnu/libcuda.so.1", "usr/lib/x86_64-linux-gnu/libnvidia-old.so.1")
        self.assertEqual(self.setup().returncode, 0)
        os.remove(self.p("usr/lib/x86_64-linux-gnu/libnvidia-old.so.1"))
        self.assertEqual(self.setup().returncode, 0)
        self.assertEqual(sorted(self.links()), ["libcuda.so.1"])

    def test_the_spec_an_earlier_version_left_in_var_run_cdi_is_removed_so_the_device_is_defined_once(self):
        self.files("usr/lib/wsl/lib/libcuda.so.1", OLDSPEC)
        r = self.setup()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue(os.path.exists(self.p(SPEC)))
        self.assertFalse(os.path.exists(self.p(OLDSPEC)))

    def test_gpu_box_writes_the_spec_but_no_default_device(self):
        self.files("usr/lib/wsl/lib/libcuda.so.1")
        self.assertEqual(self.setup("auto").returncode, 0)
        r = self.setup("box")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue(os.path.exists(self.p(SPEC)))
        self.assertFalse(os.path.exists(self.p(DROPIN)))

    def test_without_a_spec_there_is_no_default_device_that_would_break_every_nested_run(self):
        self.files("usr/lib/wsl/lib/libcuda.so.1")
        self.assertEqual(self.setup().returncode, 0)
        for extra in ({"FAKE_CTK_FAIL": "1"}, {"ctk": False}):
            ctk = extra.pop("ctk", True)
            r = self.setup(ctk=ctk, **extra)
            self.assertEqual(r.returncode, 1)
            self.assertIn("the nested containers get no GPU", r.stderr)
            self.assertFalse(os.path.exists(self.p(DROPIN)))
            self.assertEqual(sorted(self.links()), ["libcuda.so.1"])   # the box itself keeps its GPU

    def test_a_gpu_without_a_driver_library_is_one_line_and_leaves_nothing(self):
        r = self.setup()
        self.assertEqual(r.returncode, 1)
        self.assertEqual(len(r.stderr.splitlines()), 1)
        self.assertIn("no NVIDIA driver library", r.stderr)
        self.assertFalse(os.path.exists(self.p(DROPIN)))
        self.assertEqual(self.calls(), [])

    def test_a_box_without_a_gpu_removes_what_an_earlier_start_wrote(self):
        self.files("usr/lib/wsl/lib/libcuda.so.1")
        self.assertEqual(self.setup().returncode, 0)
        r = self.setup(gpu=None)
        self.assertEqual(r.returncode, 0, r.stderr)
        for rel in (SPEC, DROPIN, LDCONF, NIXDRV):
            self.assertFalse(os.path.exists(self.p(rel)), rel)

    def test_an_unknown_setting_does_nothing(self):
        r = self.setup("on")
        self.assertEqual(r.returncode, 1)
        self.assertIn("not auto or box", r.stderr)
        self.assertFalse(os.path.exists(self.root))


if __name__ == "__main__":
    unittest.main()
