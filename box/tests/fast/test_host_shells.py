"""The `swarmbox` script under several `sh` implementations and shellcheck.

The same scenario (version, config set/get/list/seed, env add/list/rm, the tunnel-token mode rule, a second box, an
error exit) runs with each interpreter named explicitly: dash, `bash --posix` (what bash does under the name `sh`, the closest
thing to macOS /bin/sh available here), busybox sh, the system /bin/sh, and zsh in sh emulation. macOS /bin/sh itself and bash 3.2 are not here: those cases are reported as skipped with a tag and stay
[unverified]. shellcheck -s sh runs as a test and skips with a tag when it is missing.
Run: python3 tests/fast/test_host_shells.py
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
from host_support import run_many  # noqa: E402

HELPER = os.path.join(ROOT, "container", "host", "swarmbox-host")
CANARY = "CANARY-shells-9d1e"


def interpreters():
    """name -> argv prefix, for each interpreter that exists here."""
    out = {}
    if shutil.which("dash"):
        out["dash"] = [shutil.which("dash")]
    if shutil.which("bash"):
        out["bash --posix"] = [shutil.which("bash"), "--posix"]
    if shutil.which("busybox"):
        out["busybox sh"] = [shutil.which("busybox"), "sh"]
    # /bin/sh only when it is not one of the above under another name (Debian: dash; running the same binary twice adds nothing)
    if os.path.exists("/bin/sh") and os.path.realpath("/bin/sh") not in [os.path.realpath(v[0]) for v in out.values() if len(v) == 1]:
        out["/bin/sh"] = ["/bin/sh"]
    if shutil.which("zsh"):
        out["zsh --emulate sh"] = [shutil.which("zsh"), "--emulate", "sh"]
    return out


class Scenario(unittest.TestCase):
    def setUp(self):
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="swarmbox-test-hostshells."))
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def world(self, tag):
        """A folder of its own for one interpreter (its HOME inside)."""
        d = os.path.join(self.tmp, tag)
        os.makedirs(os.path.join(d, "home"))
        return d

    def scenario(self, name, prefix, tmp):
        env = {"PATH": os.environ["PATH"], "HOME": os.path.join(tmp, "home")}
        cfg = os.path.join(tmp, "home", ".config", "swarmbox")
        conf = os.path.join(cfg, "config")
        other = {"SWARMBOX_NAME": "other"}
        with open(os.path.join(ROOT, "container", "host", "VERSION")) as f:
            version = f.read().strip() + "\n"
        # the program as it is started, once
        p = subprocess.run([*prefix, HELPER, "version"], env=env, capture_output=True, text=True, input="", cwd=tmp, timeout=60)
        self.assertEqual((p.returncode, p.stdout), (0, version), p.stderr)
        # ... and the rest from one reading of it by the same shell: (arguments, environment, exit code, output, None for any), or a line of shell
        steps = (
            # remote: no cloudflare-setup.py sits in the support folder (the repository folder here) (exit 3); an unknown subcommand is exit 2
            (["remote", "nope"], {}, 2, ""),
            (["remote", "status"], {}, 3, ""),
            (["config", "get", "WEB_PORT"], {}, 0, "7681\n"),
            (["config", "get", "WITH"], {}, 1, ""),
            (["config", "get", "NOPE"], {}, 2, ""),
            (["config", "set", "WITH", "claude,voice"], {}, 0, None),
            (["config", "set", "WORKSPACE", "/srv/a b=c"], {}, 0, None),
            (["config", "get", "WITH"], {}, 0, "claude,voice\n"),
            (["config", "get", "WORKSPACE"], {}, 0, "/srv/a b=c\n"),
            (["config", "get", "WITH"], {"SWARMBOX_WITH": "x"}, 0, "x\n"),
            (["config", "list"], {}, 0, None),
            (["config", "set", "PORTS", "99999"], {}, 2, ""),
            (["config", "set", "PORTS", "3000,127.0.0.1:8080:80"], {}, 0, None),
            (["env", "add", "ANTHROPIC_API_KEY"], {}, 0, None),
            (["env", "add", "ANTHROPIC_API_KEY"], {}, 0, None),
            (["env", "add", "SWARMBOX_CLOUDFLARE_X"], {}, 2, ""),
            (["env", "list"], {"ANTHROPIC_API_KEY": CANARY}, 0, "ANTHROPIC_API_KEY\tset\n"),
            (["env", "rm", "ANTHROPIC_API_KEY"], {}, 0, None),
            (["env", "list"], {}, 0, ""),
            # the file mode and the token rule
            "cp -p '%s' '%s.kept'; echo CLOUDFLARE_TUNNEL_TOKEN=tok123 >> '%s'" % (conf, conf, conf),
            (["config", "get", "CLOUDFLARE_TUNNEL_TOKEN"], {}, 0, "tok123\n"),
            "chmod 644 '%s'" % conf,
            (["config", "get", "CLOUDFLARE_TUNNEL_TOKEN"], {}, 1, ""),
            "chmod 600 '%s'" % conf,
            # seed on an existing file: one notice
            (["config", "seed", "--with", "other"], {}, 0, ""),
            (["config", "seed", "--with", "other"], {}, 0, ""),
            # a second box in its own folder, and a fresh seed there
            (["config", "seed", "--with", "a", "--workspace", "rel"], other, 0, None),
            (["config", "get", "WORKSPACE"], other, 0, tmp + "/rel\n"),
        )
        calls = [s for s in steps if not isinstance(s, str)]
        done = run_many(HELPER, [s if isinstance(s, str) else s[:2] for s in steps], env, tmp, shell=prefix)
        said = {}
        for (args, extra, code, out), p in zip(calls, done):
            self.assertEqual(p.returncode, code, (name, args, p.stderr))
            if out is not None:
                self.assertEqual(p.stdout, out, (name, args))
            self.assertNotIn(CANARY, p.stdout + p.stderr)
            said.setdefault(" ".join(args), []).append(p)
        self.assertIn("the support files are missing", said["remote status"][0].stderr)
        listed = said["config list"][0].stdout
        self.assertIn("WITH=claude,voice\tfile\n", listed)
        self.assertEqual(len(listed.splitlines()), 42)
        self.assertEqual(oct(os.stat(conf + ".kept").st_mode & 0o777), "0o600")
        self.assertIn("mode is 644", said["config get CLOUDFLARE_TUNNEL_TOKEN"][1].stderr)
        first, second = said["config seed --with other"]
        self.assertEqual((first.stderr.count("the installer asked for"), second.stderr), (1, ""))
        self.assertTrue(os.path.isfile(os.path.join(cfg, "other", "config")))


class ShellMatrix(Scenario):
    def test_matrix(self):
        ran = []
        for i, (name, prefix) in enumerate(interpreters().items()):
            with self.subTest(shell=name):
                self.scenario(name, prefix, self.world("w%d" % i))
                ran.append(name)
        for must in ("dash", "bash --posix"):
            self.assertIn(must, ran)


class ShellcheckTest(unittest.TestCase):
    def test_shellcheck_sh_has_no_findings(self):
        sc = shutil.which("shellcheck")
        if not sc:
            self.skipTest("[skipped: shellcheck missing; static part unverified here]")
        p = subprocess.run([sc, "-s", "sh", HELPER], capture_output=True, text=True)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)


if __name__ == "__main__":
    unittest.main()
