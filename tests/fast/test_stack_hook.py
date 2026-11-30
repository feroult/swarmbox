#!/usr/bin/env python3
"""The agents' stack hook, container/config/stack-env.sh (docs/stacks-design.md, section 7.2): one test per rule.

Every run is a real `bash -c` with BASH_ENV pointing at the hook, in a mktemp tree (HOME, XDG_*), with a fake `direnv` that loads a
project only when its folder holds an `allowed` file, records every call it gets, and evaluates `.envrc` the way the real one does: with a
bash of its own, which would read BASH_ENV again (the recursion that froze a WSL2 VM during the spike). Every run has a timeout and a cap
on depth (the fake direnv stops a recursion at depth 3 and logs it).

Run: python3 tests/fast/test_stack_hook.py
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

HOOK = os.path.join(ROOT, "container", "config", "stack-env.sh")
TIMEOUT = 20

# `export bash` like direnv: the nearest .envrc up from $PWD; loaded when its folder has `allowed`; a bash of its own runs .envrc (so a hook
# that leaks BASH_ENV into it would run again); with nothing to load and a DIRENV_DIR inherited, it unloads.
FAKE_DIRENV = r'''#!/bin/bash
# a recursion through this fake stops at depth 3 and is logged, so a regression fails a test instead of forking without end
depth=${FAKE_DEPTH:-0}
if [ "$depth" -ge 3 ]; then echo "call recursion depth=$depth" >> "$FAKE_LOG"; exit 0; fi
export FAKE_DEPTH=$((depth + 1))
echo "call $1 in=${_SB_STACK_IN:-} bash_env=${BASH_ENV:-} pwd=$PWD" >> "$FAKE_LOG"
[ "$1" = export ] || exit 0
d=$PWD
while [ -n "$d" ] && [ ! -e "$d/.envrc" ]; do d=${d%/*}; done
if [ -n "$d" ] && [ -e "$d/allowed" ]; then
    bash -c ". '$d/.envrc'" > /dev/null 2>&1
    printf 'export DIRENV_DIR=%q; export STACK_LOADED=%q; export PATH=%q:"$PATH";\n' "-$d" "$d" "$d/bin"
elif [ -n "${DIRENV_DIR:-}" ]; then
    echo 'unset DIRENV_DIR STACK_LOADED;'
fi
'''


def write(path, text, mode=None):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(text)
    if mode:
        os.chmod(path, mode)


class Hook(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)
        self.bin = os.path.join(self.tmp, "bin")
        self.log = os.path.join(self.tmp, "direnv.log")
        write(os.path.join(self.bin, "direnv"), FAKE_DIRENV, 0o755)
        open(self.log, "w").close()
        self.proj = os.path.join(self.tmp, "home", "proj")
        self.other = os.path.join(self.tmp, "home", "other")
        os.makedirs(self.other)
        write(os.path.join(self.proj, ".envrc"), "use devenv\n")
        write(os.path.join(self.proj, "devenv.nix"), "{ }\n")
        os.makedirs(os.path.join(self.proj, "src", "deep"))

    def trust(self, d=None):
        open(os.path.join(d or self.proj, "allowed"), "w").close()

    def run_cmd(self, command, cwd, **extra):
        env = {"HOME": os.path.join(self.tmp, "home"), "XDG_CACHE_HOME": os.path.join(self.tmp, "cache"),
               "XDG_DATA_HOME": os.path.join(self.tmp, "data"), "PATH": self.bin + ":/usr/bin:/bin",
               "BASH_ENV": HOOK, "FAKE_LOG": self.log,
               # as under an agent: a nested shell level and no network stdin. A top-level bash (SHLVL<2) whose stdin is a socket takes
               # the rshd/sshd path, reads ~/.bashrc and skips BASH_ENV (docs/stacks-design.md, section 7.2)
               "SHLVL": "1"}
        env.update(extra)
        env = {k: v for k, v in env.items() if v is not None}
        return subprocess.run(["bash", "-c", command], cwd=cwd, env=env, capture_output=True, stdin=subprocess.DEVNULL,
                              text=True, timeout=TIMEOUT)

    def calls(self):
        with open(self.log) as f:
            lines = f.read().splitlines()
        self.assertFalse([l for l in lines if l.startswith("call recursion")], "the hook recursed through direnv")
        return [l for l in lines if l.startswith("call export")]

    def loaded(self, cwd, **extra):
        return self.run_cmd('echo "LOADED=${STACK_LOADED:-none}"', cwd, **extra).stdout.strip()

    # -- rules ------------------------------------------------------------------------------------------------------------

    def test_outside_any_project_direnv_is_never_run(self):
        self.assertEqual(self.loaded(self.other), "LOADED=none")
        self.assertEqual(self.calls(), [])

    def test_a_trusted_project_loads_from_its_root_and_from_a_subfolder(self):
        self.trust()
        self.assertEqual(self.loaded(self.proj), "LOADED=" + self.proj)
        self.assertEqual(self.loaded(os.path.join(self.proj, "src", "deep")), "LOADED=" + self.proj)

    def test_an_untrusted_project_loads_nothing_and_nothing_is_cached(self):
        self.assertEqual(self.loaded(self.proj), "LOADED=none")
        self.assertEqual(self.loaded(self.proj), "LOADED=none")
        self.assertEqual(len(self.calls()), 2, "an untrusted answer is never cached")

    def test_the_second_command_is_served_from_the_cache(self):
        self.trust()
        for _ in range(3):
            self.assertEqual(self.loaded(self.proj), "LOADED=" + self.proj)
        self.assertEqual(len(self.calls()), 1)

    def test_a_change_to_the_environment_files_is_seen(self):
        self.trust()
        self.loaded(self.proj)
        st = os.stat(os.path.join(self.proj, "devenv.nix"))
        os.utime(os.path.join(self.proj, "devenv.nix"), (st.st_atime, st.st_mtime + 5))
        self.loaded(self.proj)
        self.assertEqual(len(self.calls()), 2)

    def test_direnv_runs_with_the_guard_and_without_bash_env_so_it_cannot_recurse(self):
        self.trust()
        r = self.run_cmd("true", self.proj)
        self.assertEqual(r.returncode, 0)
        calls = self.calls()
        self.assertEqual(len(calls), 1, "the bash direnv starts for .envrc must not run the hook again: %s" % calls)
        self.assertIn("in=1 bash_env= ", calls[0] + " ")

    def test_nested_bashes_inside_a_project_command_do_not_multiply(self):
        self.trust()
        r = self.run_cmd('bash -c "bash -c \\"echo depth3 \\$STACK_LOADED\\""', self.proj)
        self.assertIn("depth3 " + self.proj, r.stdout)
        self.assertLessEqual(len(self.calls()), 3)

    def test_the_guard_variable_turns_the_hook_off(self):
        self.trust()
        self.assertEqual(self.loaded(self.proj, _SB_STACK_IN="1"), "LOADED=none")
        self.assertEqual(self.calls(), [])

    def test_an_environment_inherited_from_a_project_is_unloaded_outside_it(self):
        self.trust()
        r = self.run_cmd('echo "LOADED=${STACK_LOADED:-none}"', self.other, DIRENV_DIR="-" + self.proj, STACK_LOADED=self.proj)
        self.assertEqual(r.stdout.strip(), "LOADED=none")

    def test_without_direnv_the_hook_does_nothing(self):
        self.trust()
        r = self.run_cmd('echo "LOADED=${STACK_LOADED:-none}"', self.proj, PATH="/usr/bin:/bin")
        self.assertEqual(r.stdout.strip(), "LOADED=none")

    def test_an_interactive_shell_is_left_to_the_prompt_hook(self):
        self.trust()
        env = {"HOME": os.path.join(self.tmp, "home"), "PATH": self.bin + ":/usr/bin:/bin", "BASH_ENV": HOOK, "FAKE_LOG": self.log}
        # BASH_ENV is not read by an interactive shell; sourcing the hook there must not run direnv either
        r = subprocess.run(["bash", "--norc", "--noprofile", "-i"], input='. "%s"; echo "LOADED=${STACK_LOADED:-none}"\nexit\n' % HOOK,
                           cwd=self.proj, env=env, capture_output=True, text=True, timeout=TIMEOUT)
        self.assertIn("LOADED=none", r.stdout)
        self.assertEqual(self.calls(), [])

    def test_the_hook_leaves_no_variable_of_its_own_behind(self):
        self.trust()
        r = self.run_cmd("set | grep -c '^_sb_' || true", self.proj)
        self.assertEqual(r.stdout.strip(), "0")


if __name__ == "__main__":
    unittest.main()
