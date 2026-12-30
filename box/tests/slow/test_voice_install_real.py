"""Real install of the `voice` addon: downloads and builds whisper.cpp from source with the tiny model.

Slow, needs network and a compiler, and is opt-in: SWARMBOX_REAL_VOICE_INSTALL=1 (run by the weekly `real-addons` CI job).
The fast tests with fake curl/python/cmake live in tests/fast/test_addon_voice.py.
Run with: SWARMBOX_REAL_VOICE_INSTALL=1 python3 -W error tests/slow/test_voice_install_real.py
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

ADDON = os.path.join(ROOT, "container", "addons", "voice")
SCRIPTS = os.path.join(ROOT, "container", "scripts")


@unittest.skipUnless(os.environ.get("SWARMBOX_REAL_VOICE_INSTALL") == "1", "set SWARMBOX_REAL_VOICE_INSTALL=1 (network, a compiler, minutes)")
class RealInstall(unittest.TestCase):
    def test_real_install_with_the_tiny_model(self):
        tmp = tempfile.mkdtemp(prefix="swarmbox-test-voicereal.")
        self.addCleanup(shutil.rmtree, tmp, True)
        prefix = os.path.join(tmp, "prefix")
        os.mkdir(prefix)
        env = {"PATH": os.environ["PATH"], "HOME": tmp, "TMPDIR": tmp, "ADDON_PREFIX": prefix, "ADDON_VERSION": "1.9.5",
               "ADDON_ARCH": "arm64" if os.uname().machine in ("aarch64", "arm64") else "amd64", "SWARMBOX_VOICE_STT_MODEL": "tiny",
               "SWARMBOX_TEST_LIB": SCRIPTS}
        p = subprocess.run(["bash", os.path.join(ADDON, "install.sh")], env=env, capture_output=True, text=True, timeout=3600)
        self.assertEqual(p.returncode, 0, p.stderr[-2000:])
        self.assertTrue(os.access(os.path.join(prefix, "libexec", "whisper-cli"), os.X_OK))


if __name__ == "__main__":
    unittest.main()
