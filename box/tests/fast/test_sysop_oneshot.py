"""One question to a model, one answer (oneshot.py): the names of tabs, digests and summaries. No conversation; shut in as a closed agent is.
Run with: python3 -W error tests/fast/test_sysop_oneshot.py"""
import os
import sys
import unittest
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import sysop_support as ss  # noqa: E402
from swarmbox_sysop import connect, model, oneshot  # noqa: E402

WRITES = "import sys\nfor p in sys.argv[1:]:\n    try:\n        open(p, 'w').write('x'); print('ok')\n    except OSError as e:\n        print(type(e).__name__)\n"


class OneShot(unittest.TestCase):
    def setUp(self):
        self.e = ss.Env()
        self.addCleanup(self.e.cleanup)
        self.home = os.path.join(self.e.dir, "oneshot")
        self.env = {k: v for k, v in self.e.env.items() if k != "SWARMBOX_TEST_ENCLOSE_DIRS"}
        self.outside = os.path.join(self.e.dir, "outside.txt")

    def ask(self, *argv, **kw):
        return oneshot.ask([sys.executable, "-IS", *argv], home=self.home, env=dict(self.env, **kw.pop("more", {})), **kw)

    @unittest.skipUnless(model.can_enclose(), "Landlock is not available in this kernel or container")
    def test_it_writes_in_its_home_and_nowhere_else_unless_a_person_did_without(self):
        inside = os.path.join(self.home, "tmp", "x")
        self.assertEqual(self.ask("-c", WRITES, self.outside, inside).split(), ["PermissionError", "ok"])
        self.assertEqual(self.ask("-c", WRITES, self.outside, more={"SWARMBOX_SYSOP_SANDBOX": "0"}), "ok")

    def test_where_it_cannot_be_shut_in_nothing_runs(self):
        with self.assertRaisesRegex(oneshot.OneShotError, "no walls here"):
            with mock.patch.object(oneshot, "ENCLOSE", os.path.join(self.e.dir, "refuses.py")):
                with open(oneshot.ENCLOSE, "w") as f:
                    f.write("import sys\nsys.exit('no walls here')\n")
                self.ask("-c", WRITES, self.outside)
        self.assertFalse(os.path.exists(self.outside))

    def test_its_environment_is_built_and_not_inherited(self):
        got = self.ask("-c", "import os; print(' '.join(sorted(os.environ))); print(os.environ['HOME'], os.getcwd())", more={"GH_TOKEN": "t", "ANTHROPIC_API_KEY": "k"})
        names, where = got.splitlines()
        self.assertFalse({"GH_TOKEN", "ANTHROPIC_API_KEY", "SB_RUN_DIR"} & set(names.split()), "a program that is no agent has no login")
        self.assertEqual(where, "%s %s/work" % (self.home, self.home))
        opts = {"agent": "claude", "secrets": ["MY_TOKEN"]}
        env = oneshot.environment(opts, {"root": "/b", "tmp": "/b/tmp"}, base={"PATH": "/bin", "MY_TOKEN": "t", "AWS_SECRET": "no", "LANG": "pt_BR.UTF-8", "HOME": "/home/u"})
        self.assertEqual(env, {"PATH": "/bin", "LANG": "pt_BR.UTF-8", "MY_TOKEN": "t", "HOME": "/b", "TMPDIR": "/b/tmp"})

    def test_an_agent_that_says_where_its_sign_in_is_gets_a_copy_when_there_is_no_key(self):
        opts = oneshot.agent_opts("agy")
        own = os.path.join(self.env["HOME"], opts["sign_in"])
        os.makedirs(os.path.dirname(own))
        with open(own, "w") as f:
            f.write("mine")
        home = oneshot.prepare_home(self.home)
        copy = os.path.join(home["root"], opts["sign_in"])
        oneshot.environment(opts, home, base=dict(self.env, GEMINI_API_KEY="k"))
        self.assertFalse(os.path.exists(copy), "the key is its login")
        self.assertEqual(connect.login_state(opts, self.env)["via"], "agent")
        oneshot.environment(opts, home, base=self.env)
        with open(copy) as f:
            self.assertEqual(f.read(), "mine")
        self.assertEqual(os.stat(copy).st_mode & 0o777, 0o600)

    def test_the_login_of_a_tab_is_lent_when_a_person_says_so(self):
        see = ("-c", "import os; print(os.environ['HOME'])")
        self.assertEqual(self.ask(*see), self.home)
        self.assertEqual(self.ask(*see, more={"SWARMBOX_SYSOP_FAST_USE_TAB_LOGIN": "1"}), self.env["HOME"])

    def test_each_failure_has_one_line(self):
        for argv, words, kw in ((("-c", "import time; time.sleep(9)"), "timed out", {"timeout": 0.05}), (("-c", "raise SystemExit('a\\nthe last')"), "the last$", {}),
                                (("-c", "raise SystemExit(4)"), "exit 4", {})):
            with self.assertRaisesRegex(oneshot.OneShotError, words):
                self.ask(*argv, **kw)
        with self.assertRaisesRegex(oneshot.OneShotError, "no-such-program is not installed"):
            oneshot.ask(["no-such-program"], home=self.home, env=self.env)

    def test_the_command_of_an_addon_is_installed_and_found_first(self):
        d = os.path.join(self.e.dir, "bin")
        os.mkdir(d)
        for name, body in (("swarmbox-shim", "exit 69"), ("swarmbox-addon", 'echo "$*" >> %s/calls\n[ "$1" = install ] && touch %s/there\n[ "$1" = where ] && [ -e %s/there ] && echo /usr/bin/env' % (d, d, d))):
            with open(os.path.join(d, name), "w") as f:
                f.write("#!/bin/sh\n%s\n" % body)
            os.chmod(f.name, 0o755)
        os.symlink("swarmbox-shim", os.path.join(d, "claude"))
        with mock.patch.dict(os.environ, {"PATH": d + ":" + os.environ["PATH"]}):
            self.assertEqual(oneshot.real_program(os.path.join(d, "claude"), {"addon": "claude"}), "/usr/bin/env")
        with open(os.path.join(d, "calls")) as f:
            self.assertEqual(f.read().splitlines(), ["where claude claude", "install claude", "where claude claude"])
        self.assertEqual(oneshot.real_program("/usr/bin/env", {"addon": "claude"}), "/usr/bin/env", "one that is no shim runs as it is")


if __name__ == "__main__":
    unittest.main()
