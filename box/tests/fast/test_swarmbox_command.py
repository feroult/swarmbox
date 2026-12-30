"""The `swarmbox` command: which words the script handles itself and which go to the box, and how they are forwarded.

The real script (container/host/swarmbox-host) runs as a program, with no shell function around it, against the shared FakePodman. The
box is a fake one that is already running and matches the configuration, so `up` takes its fast path and the test sees the
`podman exec` the script ends with. Nothing here starts a real container; tests/slow/smoke_image.py does.
Run: python3 tests/fast/test_swarmbox_command.py
"""
import concurrent.futures
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import DEFAULT_NAME, ROOT, FakePodman, pty_run  # noqa: E402
from host_support import DEFAULTS_SRC, HELPER_SRC, IMAGE, UpBase, VERSION_SRC, env_hash, fingerprint, line  # noqa: E402

ENTRY = "/usr/local/lib/swarmbox/bin/swarmbox-entrypoint"
_EMPTY_ENV_HASH = env_hash([])

# (arguments, what `podman exec` runs in the box: `attach ...` of the entry point, or the command of the box for one of its groups)
ROUTING = [
    ([], ["attach"]),
    (["--plain", "ls", "-la"], ["attach", "--plain", "ls", "-la"]),
    (["claude"], ["attach", "claude"]),
    (["attach"], ["attach"]),                       # a leading `attach` is a prefix, not an argument
    (["attach", "make", "all"], ["attach", "make", "all"]),
    (["addon", "list"], ["addon", "list"]),         # forwarded as they are
    (["session", "send", "work", "a b"], ["session", "send", "work", "a b"]),
    (["usage", "--since", "7d"], ["usage", "--since", "7d"]),
    (["worktree", "list", "--json"], ["worktree", "list", "--json"]),
    (["frobnicate", "up"], ["attach", "frobnicate", "up"]),     # only the FIRST word decides: a host word later on is an argument
]
AWKWARD = ["a b", "it's", 'say "hi"', "$HOME", "*", "x\ny", "", "--x=y z", "`id`", "~", "-n", "\\", "tab\there", "é", ";", "&", "!"]


class Base(UpBase):
    @classmethod
    def setUpClass(cls):
        cls._shared_dir = os.path.realpath(tempfile.mkdtemp(prefix="swarmbox-test-cmd-sh."))
        cls.addClassCleanup(shutil.rmtree, cls._shared_dir, True)
        hdir = os.path.join(cls._shared_dir, "helper")
        os.makedirs(hdir)
        shutil.copy(HELPER_SRC, os.path.join(hdir, "swarmbox-host"))
        os.chmod(os.path.join(hdir, "swarmbox-host"), 0o755)
        shutil.copy(VERSION_SRC, os.path.join(hdir, "VERSION"))
        shutil.copy(DEFAULTS_SRC, os.path.join(hdir, "DEFAULTS"))
        with open(os.path.join(hdir, "addon-ports"), "w") as f:
            f.write("")
        for n, c in (("localtime", ""), ("tun", ""), ("proc-version", "Linux version 6.1.0 (debian)\n")):
            with open(os.path.join(cls._shared_dir, n), "w") as f:
                f.write(c)

    def setUp(self):
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="swarmbox-test-up."))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.home = os.path.join(self.tmp, "home")
        os.mkdir(self.home)
        self.ws = os.path.join(self.tmp, "ws")
        os.mkdir(self.ws)
        self.state = os.path.join(self.home, ".local", "state", "swarmbox")
        self.hdir = os.path.join(self._shared_dir, "helper")
        self.helper = os.path.join(self.hdir, "swarmbox-host")
        self.fp = None
        self.podman()
        self.fp.configure(self.conf(lookup={"stdout": self.matching_line()}, exec={}))

    def env(self, **extra):
        e = super().env(
            SWARMBOX_LOCALTIME_FILE=os.path.join(self._shared_dir, "localtime"),
            SWARMBOX_TEST_PROC_VERSION=os.path.join(self._shared_dir, "proc-version"),
            SWARMBOX_TEST_TUN=os.path.join(self._shared_dir, "tun"),
            SWARMBOX_TEST_NAP="0.001",
            SWARMBOX_TEST_LOCK_TRIES="60000",   # 60 s of waiting at that nap: the ten runs share one lock, and a slow machine takes its turn
        )
        e.update(extra)
        return e

    def matching_line(self, env_extra=None, **kw):
        if env_extra:
            return super().matching_line(env_extra, **kw)
        fp_lines = [
            "AGENT=", "BROWSER_URL=", "ENV_KEYS=", "HOSTNAME=" + NAME, "HOST_ACCESS=0",
            "IMAGE=" + IMAGE, "INIT=0", "NAME=" + NAME, "PORTS=",
            "TZ=local", "WEB=1", "WEB_PORT=7681", "WITH=", "WORKSPACE=" + self.ws, "YOLO=1",
        ]
        d = dict(ports="", env_hash=_EMPTY_ENV_HASH, fp=fingerprint(fp_lines, _EMPTY_ENV_HASH), ws=self.ws, image=IMAGE)
        d.update(kw)
        return line(**d)

    def exec_calls(self, fp=None):
        calls = (fp or self.fp).calls()
        return [c for c in calls if c[:1] == ["exec"] and {ENTRY, "swarmbox"} & set(c)]

    def swarmbox(self, *args, env=None):
        return self.run_h(*args, env=env)

    def entry(self, *words, tty="-i", name=None):
        return ["exec", tty, "-e", "TERM", "-e", "COLORTERM", name or NAME, ENTRY if words[0] == "attach" else "swarmbox", *words]


NAME = DEFAULT_NAME


class RoutingTest(Base):
    def test_every_other_word_goes_to_the_box_after_up(self):
        log, jobs = self.fp.log_path, []
        for i, (args, _) in enumerate(ROUTING):
            jobs += [(args, {}), "cp '%s' '%s.%d'; : > '%s'" % (log, log, i, log)]     # the calls of each, apart
        for i, ((args, words), r) in enumerate(zip(ROUTING, self.many(*jobs))):
            with self.subTest(args=args):
                self.assertEqual((r.returncode, r.stdout, r.stderr), (0, "", ""))
                self.fp.log_path = "%s.%d" % (log, i)
                self.assertEqual(self.exec_calls(), [self.entry(*words)])
                # up came first: the lookup of the box is before the exec
                names = [" ".join(c[:2]) for c in self.calls()]
                self.assertLess(names.index("container inspect"), names.index("exec -i"))

    def test_arguments_with_awkward_characters_reach_podman_exec_as_single_words(self):
        r = self.swarmbox("printf", *AWKWARD)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.exec_calls(), [self.entry("attach", "printf", *AWKWARD)])
        self.assertEqual(r.stdout, "")

    def test_the_name_of_the_box_comes_from_the_config(self):
        r = self.swarmbox("ls", env=self.env(SWARMBOX_NAME="other"))
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.exec_calls(), [self.entry("attach", "ls", name="other")])

    def test_the_exit_code_of_the_box_command_is_the_exit_code_of_swarmbox(self):
        for rc, args in ((2, ["sh", "-c", "exit 2"]), (137, ["session"]), (130, [])):
            with self.subTest(rc=rc):
                self.fp.configure(self.conf(lookup={"stdout": self.matching_line()}, exec={"exit": rc}))
                self.assertEqual(self.swarmbox(*args).returncode, rc)

    def test_a_failing_up_stops_before_podman_exec(self):
        self.fp.configure(self.conf(lookup={"exit": 1, "stderr": "Error: boom\n"}))
        r = self.swarmbox("claude")
        self.assertNotEqual(r.returncode, 0)
        self.assertEqual(self.exec_calls(), [])
        self.assertTrue(r.stderr)


class HostWordsTest(Base):
    def test_every_group_of_the_command_of_the_box_is_known_here(self):
        """A group is forwarded, or is a word of this command too (power, doctor); `open` is for who is in the box."""
        sys.path[:0] = [os.path.join(ROOT, "container", "cli"), os.path.join(ROOT, "container", "scripts")]
        from swarmbox_cli import main
        with open(HELPER_SRC, encoding="utf-8") as f:
            forwarded = re.search(r"\n +([a-z0-9|]+)\)\n +exec podman exec .* swarmbox \"\$@\" ;;", f.read()).group(1).split("|")
        self.assertEqual(set(main.groups({})) - {"open", "power", "doctor"}, set(forwarded))

    def test_help_words_print_the_list_with_no_podman_call(self):
        words = ("help", "--help", "-h")
        for word, r in zip(words, self.many(*(([w], {}) for w in words))):
            with self.subTest(word=word):
                self.assertEqual(r.returncode, 0, r.stderr)
                self.assertTrue(r.stdout.startswith("usage: swarmbox"), r.stdout)
                self.assertEqual(r.stderr, "")
        self.assertEqual(self.calls(), [])

    def test_version_and_config_never_reach_the_box(self):
        argss = (["version"], ["config", "get", "NAME"], ["config", "list"], ["env", "list"], ["url"])
        for args, r in zip(argss, self.many(*((a, {}) for a in argss))):
            with self.subTest(args=args):
                self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.calls(), [])

    def test_up_and_stop_are_handled_by_the_script_and_do_not_exec(self):
        for word in ("up", "stop"):
            with self.subTest(word=word):
                open(self.fp.log_path, "w").close()
                r = self.swarmbox(word)
                self.assertEqual(r.returncode, 0, r.stderr)
                self.assertEqual(self.exec_calls(), [])
                self.assertTrue(self.calls())


class TerminalTest(Base):
    def pty(self, *args, stdin_tty=True, stdout_tty=True):
        return pty_run([self.helper, *args], self.env(), self.tmp, stdin_tty, stdout_tty)

    def test_a_terminal_on_both_ends_adds_t_to_every_exec_form(self):
        for args, words in (([], ["attach"]), (["session"], ["session"])):
            with self.subTest(args=args):
                open(self.fp.log_path, "w").close()
                rc, out, err = self.pty(*args)
                self.assertEqual(rc, 0, err)
                self.assertEqual(self.exec_calls(), [self.entry(*words, tty="-it")])

    # (without a terminal at all the Routing tests already see `exec -i` and no -t)
    def test_one_end_that_is_not_a_terminal_is_enough_to_leave_t_out(self):
        for stdin_tty, stdout_tty in ((True, False), (False, True)):
            with self.subTest(stdin_tty=stdin_tty, stdout_tty=stdout_tty):
                open(self.fp.log_path, "w").close()
                rc, out, err = self.pty("ls", stdin_tty=stdin_tty, stdout_tty=stdout_tty)
                self.assertEqual(rc, 0, err)
                self.assertEqual(self.exec_calls(), [self.entry("attach", "ls")])


class ShellTest(Base):
    def test_it_brings_the_box_up_and_enters_it_under_the_other_posix_shell_too(self):
        # the shell that is not /bin/sh here (what does not need a box, under every shell: test_host_shells.py)
        others = [sh for sh in map(shutil.which, ("dash", "bash")) if sh and os.path.realpath(sh) != os.path.realpath("/bin/sh")]
        if not others:
            self.skipTest("only one of dash and bash is here")
        for sh in others:
            with self.subTest(sh=sh):
                open(self.fp.log_path, "w").close()
                r = subprocess.run([sh, *(["--posix"] if sh.endswith("bash") else []), self.helper, "ls"], env=self.env(), capture_output=True, text=True,
                                   input="", cwd=self.tmp)
                self.assertEqual(r.returncode, 0, r.stderr)
                self.assertEqual(self.exec_calls(), [self.entry("attach", "ls")])


if __name__ == "__main__":
    unittest.main()
