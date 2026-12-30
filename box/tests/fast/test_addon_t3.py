"""The `t3` addon: install.sh with a fake curl and a small archive, and prepare.sh. No network.

Run: python3 tests/fast/test_addon_t3.py
"""
import hashlib
import io
import os
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

ADDON = os.path.join(ROOT, "container", "addons", "t3")
CURL = '#!/bin/sh\nfor a; do case "$last" in -o) out=$a;; esac; case "$a" in http*) echo "$a" >> "$FAKE/urls";; esac; last=$a; done\ncp "$FAKE/archive" "$out"\n'


def rd(path):
    with open(path) as f:
        return f.read()


class Addon(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp(prefix="sbt-", dir="/tmp")
        self.addCleanup(shutil.rmtree, self.dir, True)
        self.version = re.search(r"^VERSION=(.+)$", rd(os.path.join(ADDON, "addon.conf")), re.M).group(1)
        self.bin = os.path.join(self.dir, "bin")
        os.mkdir(self.bin)
        self.program("curl", CURL)
        program = ('#!/bin/sh\n[ "$1" != --version ] || { echo "t3 v%s"; exit; }\necho "$T3CODE_HOME $*"\n' % self.version).encode()
        with tarfile.open(os.path.join(self.dir, "archive"), "w:gz") as t:
            for name, data, mode in (("top/t3", program, 0o755), ("top/client/index.html", b"page", 0o644)):
                i = tarfile.TarInfo(name)
                i.size, i.mode = len(data), mode
                t.addfile(i, io.BytesIO(data))
        with open(os.path.join(self.dir, "archive"), "rb") as f:
            self.sum = hashlib.sha256(f.read()).hexdigest()
        self.env = {"PATH": self.bin + ":" + os.environ["PATH"], "HOME": os.path.join(self.dir, "home"), "FAKE": self.dir, "TMPDIR": self.dir,
                    "ADDON_PREFIX": os.path.join(self.dir, "prefix"), "ADDON_VERSION": self.version, "ADDON_ARCH": "amd64", "SB_RUN_DIR": self.dir}

    def program(self, name, text):
        with open(os.path.join(self.bin, name), "w") as f:
            f.write(text)
        os.chmod(f.name, 0o755)

    def install(self, sums=True, **env):
        script = os.path.join(self.dir, "install.sh")
        with open(script, "w") as f:
            shutil.copy(os.path.join(ADDON, "launcher.sh"), self.dir)
            f.write(re.sub(r"(?m)^(SHA256_\w+)=\w+$", r"\g<1>=" + self.sum, rd(os.path.join(ADDON, "install.sh"))) if sums else rd(os.path.join(ADDON, "install.sh")))
        return subprocess.run(["bash", script], env=dict(self.env, **env), capture_output=True, text=True, timeout=30)

    def test_the_program_of_the_release_is_installed_with_the_state_of_the_box(self):
        r = self.install()
        self.assertEqual((r.returncode, r.stdout), (0, ""), r.stderr)
        self.assertEqual(rd(os.path.join(self.dir, "urls")).split(), ["https://github.com/pingdotgg/t3code/releases/download/v%s/t3-%s-linux-x64.tar.gz" % (self.version, self.version)])
        self.assertTrue(os.path.exists(os.path.join(self.dir, "prefix", "t3", "client", "index.html")))
        out = subprocess.run([os.path.join(self.dir, "prefix", "bin", "t3"), "thread", "list"], env=self.env, capture_output=True, text=True, timeout=10).stdout
        self.assertEqual(out, self.dir + "/home/.local/state/swarmbox/t3/home thread list\n")
        self.assertFalse([n for n in os.listdir(self.dir) if n.startswith("t3-install")])

    def test_what_would_start_another_server_is_the_command_of_the_box(self):
        self.install()
        t3 = os.path.join(self.dir, "prefix", "bin", "t3")
        call = lambda *a, **env: subprocess.run([t3] + list(a), env=dict(self.env, **env), capture_output=True, text=True, timeout=10).stdout.split()  # noqa: E731
        self.assertEqual(call("pair")[1:], ["pair"], "outside a box there is only T3's own")
        self.program("swarmbox", '#!/bin/sh\necho "box $*"\n')
        for argv, word in (([], "status"), (["serve"], "status"), (["up"], "status"), (["--port", "80"], "status"), ([self.dir], "status"), (["pair"], "pair")):
            self.assertEqual(call(*argv), ["box", "t3", word], argv)
        for argv in (["thread", "list"], ["serve", "--help"], ["--version"], ["project", "add", self.dir]):
            self.assertNotEqual(call(*argv)[:1], ["box"], argv)
        for argv in (["connect"], ["connect", "--for", "a@example.com"]):
            r = subprocess.run([t3] + argv, env=self.env, capture_output=True, text=True, timeout=10)
            self.assertEqual((r.returncode, r.stdout, "t3 connect link" in r.stderr), (1, "", True), argv)
        self.assertEqual(call("connect", "status")[1:], ["connect", "status"])
        self.assertEqual(call("serve", SWARMBOX_T3_ITSELF="1")[1:], ["serve"])

    def test_an_install_of_before_gets_the_launcher_of_this_box(self):
        old = os.path.join(self.dir, "old-t3")
        self.program("swarmbox-addon", "#!/bin/sh\necho %s\n" % old)
        with open(old, "w") as f:
            f.write("#!/bin/sh\n")
        self.assertEqual(subprocess.run(["bash", os.path.join(ADDON, "prepare.sh")], env=self.env, timeout=10).returncode, 0)
        self.assertEqual(rd(old), rd(os.path.join(ADDON, "launcher.sh")))
        self.assertTrue(os.access(old, os.X_OK))

    def test_an_archive_that_is_not_the_pinned_one_is_not_opened(self):
        r = self.install(sums=False)
        self.assertEqual(r.returncode, 1)
        self.assertIn("checksum mismatch", r.stderr)
        self.assertFalse(os.path.exists(os.path.join(self.dir, "prefix")))

    def test_another_version_or_another_machine_is_refused_before_the_download(self):
        for env in ({"ADDON_VERSION": "0.2.0"}, {"ADDON_ARCH": "riscv64"}):
            self.assertEqual(self.install(**env).returncode, 1)
        self.assertFalse(os.path.exists(os.path.join(self.dir, "urls")))

    def test_the_supervisor_is_told_of_a_new_program_and_only_of_that(self):
        self.program("swarmbox-addon", "#!/bin/sh\necho /new/t3\n")
        self.program("swarmbox-t3", '#!/bin/sh\necho "$*" >> "$FAKE/restarts"\n')
        prepare = lambda: self.assertEqual(subprocess.run(["bash", os.path.join(ADDON, "prepare.sh")], env=self.env, timeout=10).returncode, 0)  # noqa: E731
        prepare()   # the box is starting: no supervisor yet
        self.assertFalse(os.path.exists(os.path.join(self.dir, "restarts")))
        open(os.path.join(self.dir, "t3-supervisor.pid"), "w").close()
        prepare()
        os.mkdir(os.path.join(self.dir, "t3"))
        with open(os.path.join(self.dir, "t3", "program"), "w") as f:
            f.write("/new/t3")
        prepare()
        self.assertEqual(rd(os.path.join(self.dir, "restarts")), "restart\n")


if __name__ == "__main__":
    unittest.main()
