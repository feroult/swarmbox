#!/usr/bin/env python3
"""The shell fragment container/config/bashrc.sh.

Run: python3 tests/fast/test_bashrc_fragment.py

Every test runs in a mktemp tree (HOME, XDG_*), with fake addons (a manifest and a shell.sh), fake agent programs and a fake banner.
Interactive runs use `bash --norc -i` with `. <fragment>` and the commands on standard input (a real interactive shell
without a terminal; its job-control complaints on standard error are ignored). Every run has a timeout.
"""
import os
import pty
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

FRAGMENT = os.path.join(ROOT, "container", "config", "bashrc.sh")
TIMEOUT = 30


def write(path, text, mode=None):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(text)
    if mode:
        os.chmod(path, mode)


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)
        t = self.tmp
        self.home = os.path.join(t, "home")
        self.cfg = os.path.join(t, "xdg-config")
        self.data = os.path.join(t, "xdg-data")
        self.state = os.path.join(t, "xdg-state")
        self.imgaddons = os.path.join(t, "image-addons")
        self.imgshims = os.path.join(t, "image-shims")
        self.bin = os.path.join(t, "bin")
        for d in (self.home, self.cfg, self.data, self.state, self.imgaddons, self.imgshims, self.bin):
            os.makedirs(d)
        self.user_addons = os.path.join(self.cfg, "swarmbox", "addons")
        self.state_dir = os.path.join(self.state, "swarmbox")
        os.makedirs(self.state_dir)

    def env(self, **extra):
        e = {"HOME": self.home, "XDG_CONFIG_HOME": self.cfg, "XDG_DATA_HOME": self.data, "XDG_STATE_HOME": self.state,
             "PATH": self.bin + ":/usr/bin:/bin", "SWARMBOX_IMAGE_ADDONS_DIR": self.imgaddons,
             "SWARMBOX_IMAGE_SHIMS_DIR": self.imgshims, "SWARMBOX_VENV": os.path.join(self.tmp, "no-venv"),
             "SWARMBOX_DIRS_SH": os.path.join(ROOT, "container", "scripts", "dirs.sh"),
             "SWARMBOX_STARSHIP_INIT": os.path.join(self.tmp, "none-starship-init.sh"), "TERM": "dumb",
             "SWARMBOX_AGENTS_BIN": os.path.join(ROOT, "container", "scripts", "swarmbox-agents.py"),
             # hermetic: never the box's own stack profile
             "SWARMBOX_STACK_PROFILE": os.path.join(self.tmp, "no-stack-profile"),
             "SWARMBOX_STACK_HOOK": os.path.join(ROOT, "container", "config", "stack-env.sh")}
        e.update(extra)
        return {k: v for k, v in e.items() if v is not None}

    def addon(self, name, shell_sh=None, level="image", conf_extra=""):
        """An addon folder with its manifest and (optional) shell.sh, at the image level or the user level."""
        base = self.imgaddons if level == "image" else self.user_addons
        write(os.path.join(base, name, "addon.conf"),
              'SCHEMA=1\nNAME=%s\nDESCRIPTION="%s"\nVERSION=1.0.0\nCOMMANDS="%s"\n%s' % (name, name, name, conf_extra))
        if shell_sh is not None:
            write(os.path.join(base, name, "shell.sh"), shell_sh)

    def fake_agent(self, name):
        write(os.path.join(self.bin, name), '#!/bin/sh\necho "RAN %s $*"\n' % name, 0o755)

    def health(self, text):
        write(os.path.join(self.state_dir, "health"), text)

    def interactive(self, commands, **extra):
        # --norc also skips Debian's /etc/bash.bashrc (which, on the live box, runs the v0.1.0 init), so it is hermetic
        script = '. "%s"\n%s\nexit\n' % (FRAGMENT, commands)
        r = subprocess.run(["bash", "--noprofile", "--norc", "-i"], input=script, env=self.env(**extra),
                           capture_output=True, text=True, timeout=TIMEOUT)
        return r

    def command_mode(self, command, **extra):
        e = self.env(SWARMBOX_CMD="1", **extra)
        return subprocess.run(["bash", "-c", 'shopt -s expand_aliases; . "$2"; unset SWARMBOX_CMD; eval -- "$1"', "bash",
                               command, FRAGMENT], env=e, capture_output=True, text=True, timeout=TIMEOUT)

    def two_agents(self):
        """Two agent addons the way the real ones are: a shell.sh with a function that adds the flags of the agent."""
        self.addon("alpha", shell_sh='alpha() { command alpha --auto-approve-a --mcp-config "$HOME/m.json" "$@"; }\n')
        self.addon("beta", shell_sh='beta() {\n    if [ "${SWARMBOX_YOLO:-1}" = 0 ]; then command beta "$@"; else command beta --yes "$@"; fi\n}\n')
        for name in ("alpha", "beta"):    # an addon is an agent when it has agent/agent.conf (the registry)
            write(os.path.join(self.imgaddons, name, "agent", "agent.conf"), "ID=%s\n" % name)
        self.addon("plain")   # an addon without a shell.sh gives the shell nothing
        self.fake_agent("alpha")
        self.fake_agent("beta")


class Stacks(Base):
    """docs/stacks-design.md, section 7: once the stack profile has direnv, commands without a terminal get BASH_ENV (the agents' hook) and
    interactive shells direnv's prompt hook; before that, nothing changes."""

    def profile(self):
        prof = os.path.join(self.tmp, "stack-profile")
        write(os.path.join(prof, "bin", "direnv"),
              '#!/bin/sh\n[ "$1" = hook ] && echo \'_direnv_hook() { echo DIRENV_HOOK_RAN >&2; }; PROMPT_COMMAND="_direnv_hook;$PROMPT_COMMAND"\'\nexit 0\n', 0o755)
        return prof

    def test_without_the_profile_nothing_is_exported(self):
        r = self.command_mode('echo "BASH_ENV=${BASH_ENV:-unset}"; case ":$PATH:" in *no-stack-profile*) echo ON_PATH;; esac')
        self.assertIn("BASH_ENV=unset", r.stdout)
        self.assertNotIn("ON_PATH", r.stdout)

    def test_a_command_shell_gets_the_hook_and_the_profile_on_path(self):
        prof = self.profile()
        r = self.command_mode('echo "BASH_ENV=$BASH_ENV"; command -v direnv', SWARMBOX_STACK_PROFILE=prof)
        self.assertIn("BASH_ENV=" + os.path.join(ROOT, "container", "config", "stack-env.sh"), r.stdout)
        self.assertIn(os.path.join(prof, "bin", "direnv"), r.stdout)

    def test_an_interactive_shell_runs_the_direnv_hook_once_at_start(self):
        prof = self.profile()
        r = self.interactive('echo "BASH_ENV=$BASH_ENV"', SWARMBOX_STACK_PROFILE=prof)
        self.assertIn("BASH_ENV=" + os.path.join(ROOT, "container", "config", "stack-env.sh"), r.stdout)
        # run at once (stderr is silenced by the fragment, so the prompt command proves the hook is installed)
        self.assertIn("_direnv_hook", self.interactive('echo "$PROMPT_COMMAND"', SWARMBOX_STACK_PROFILE=prof).stdout)

    def on_a_terminal(self, cwd, until=None, ticks=400, after=0, release_on=None, **extra):
        """An interactive shell on a pseudo-terminal of tab t7 in cwd whose first direnv load is slow (a cold devenv), the mark
        after 0.1 s and the line 0.1 s later (extra overrides the environment); the terminal's whole output. The load runs until
        the file `until` exists (at most `ticks` x 20 ms), or, with release_on, until the terminal has shown that text, then
        `after` x 20 ms more; then it copies the marks of the Studio's loader into stack-loading.seen and ends. Waiting for the condition instead of a fixed
        0.8 s keeps the order the tests prove (the load outlasts what they wait for) without the idle time."""
        prof = os.path.join(self.tmp, "stack-profile")
        self.run_dir = os.path.join(self.tmp, "run")
        loading = os.path.join(self.run_dir, "stack-loading")
        release = os.path.join(self.tmp, "load-release")
        write(os.path.join(prof, "bin", "direnv"),
              '#!/bin/sh\n[ "$1" = hook ] && echo \'_direnv_hook() { _t=0; '
              'while [ "$_t" -lt "$FAKE_LOAD_TICKS" ] && [ ! -e "$FAKE_LOAD_UNTIL" ]; do sleep 0.02; _t=$((_t + 1)); done; '
              '_t=0; while [ "$_t" -lt "$FAKE_LOAD_AFTER" ]; do sleep 0.02; _t=$((_t + 1)); done; '
              'cat "$SWARMBOX_STACK_LOADING_DIR"/* > "$SWARMBOX_STACK_LOADING_DIR.seen" 2>/dev/null; }\'\nexit 0\n', 0o755)
        master, slave = pty.openpty()
        p = subprocess.Popen(["bash", "--noprofile", "--norc", "-i", "-c", '. "$0"; echo AGENT-START', FRAGMENT], cwd=cwd,
                             stdin=slave, stdout=slave, stderr=slave, close_fds=True, start_new_session=True,
                             env=self.env(**{"SWARMBOX_STACK_PROFILE": prof, "SWARMBOX_STACK_SPINNER_DELAY": "0.1",
                                            "SWARMBOX_STACK_LINE_DELAY": "0.1", "HC_TERMINAL_ID": "t7",
                                            "SWARMBOX_STACK_LOADING_DIR": loading,
                                            "FAKE_LOAD_UNTIL": release if release_on else (until or release),
                                            "FAKE_LOAD_TICKS": str(ticks), "FAKE_LOAD_AFTER": str(after), **extra}))
        os.close(slave)
        self.addCleanup(lambda: p.poll() is None and p.kill())
        out = b""
        while True:
            try:
                chunk = os.read(master, 4096)
            except OSError:
                break
            if not chunk:
                break
            out += chunk
            if release_on and release_on.encode() in out and not os.path.exists(release):
                write(release, "")
        os.close(master)
        p.wait(timeout=TIMEOUT)
        return out.decode("utf-8", "replace")

    def mark_of_t7(self):
        return os.path.join(self.tmp, "run", "stack-loading", "t7")

    def test_a_slow_first_load_in_a_project_shows_a_line_that_is_erased_before_the_agent(self):
        proj = os.path.join(self.tmp, "mobile")
        write(os.path.join(proj, ".envrc"), "use devenv\n")
        # the load lasts until the line has shown
        out = self.on_a_terminal(proj, release_on="(devenv)... 1s")
        self.assertIn("Loading the environment of mobile/ (devenv)...", out)
        self.assertIn("\r\033[KAGENT-START", out)

    def test_a_slow_load_in_a_tab_leaves_a_mark_for_the_studio_while_it_runs(self):
        proj = os.path.join(self.tmp, "mobile")
        write(os.path.join(proj, ".envrc"), "use devenv\n")
        self.on_a_terminal(proj, until=self.mark_of_t7())
        with open(os.path.join(self.run_dir, "stack-loading.seen")) as f:
            self.assertRegex(f.read(), r"^mobile\t[0-9]+\n$")
        self.assertEqual(os.listdir(os.path.join(self.run_dir, "stack-loading")), [])

    def test_in_a_tab_the_line_waits_after_the_mark_so_the_studio_loader_comes_first(self):
        proj = os.path.join(self.tmp, "mobile")
        write(os.path.join(proj, ".envrc"), "use devenv\n")
        # the load goes on 0.3 s after the mark (three times the line's delay of the other tests): the line, 5 s after it, must not show
        out = self.on_a_terminal(proj, until=self.mark_of_t7(), after=15, SWARMBOX_STACK_LINE_DELAY="5")
        self.assertNotIn("Loading", out)
        with open(os.path.join(self.run_dir, "stack-loading.seen")) as f:
            self.assertRegex(f.read(), r"^mobile\t[0-9]+\n$")

    def test_outside_a_project_a_slow_hook_shows_no_line(self):
        # a load of 0.4 s: four times the spinner's delay, so a line would show
        out = self.on_a_terminal(self.home, ticks=20)
        self.assertNotIn("Loading", out)
        self.assertIn("AGENT-START", out)


class AddonShells(Base):
    def test_the_function_of_a_shell_sh_runs_the_agent_with_its_flags(self):
        self.two_agents()
        r = self.interactive("beta hello; alpha x")
        self.assertIn("RAN beta --yes hello", r.stdout)
        self.assertIn("RAN alpha --auto-approve-a --mcp-config %s/m.json x" % self.home, r.stdout)

    def test_the_fragment_builds_no_alias(self):
        self.two_agents()
        r = self.interactive("alias alpha beta plain 2>&1")
        self.assertNotIn("alias alpha=", r.stdout)
        self.assertNotIn("alias beta=", r.stdout)
        self.assertEqual(self.interactive("alias | grep -c -E '^alias (alpha|beta|plain)='").stdout.split()[-1], "0")

    def test_an_addon_without_a_shell_sh_is_fine(self):
        self.two_agents()
        r = self.interactive("type plain 2>&1; echo STILL-HERE")
        self.assertIn("STILL-HERE", r.stdout)
        self.assertNotIn("plain is a function", r.stdout)

    def test_swarmbox_yolo_zero_is_read_by_the_shell_sh_of_the_addon(self):
        self.two_agents()
        r = self.interactive("beta hello", SWARMBOX_YOLO="0")
        self.assertIn("RAN beta hello", r.stdout)
        self.assertNotIn("--yes", r.stdout)

    def test_the_user_level_shell_sh_wins_over_the_image_level_of_the_same_name(self):
        self.addon("beta", shell_sh='beta() { echo IMAGE-BETA; }\n')
        self.addon("beta", shell_sh='beta() { echo USER-BETA; }\n', level="user")
        r = self.interactive("beta")
        self.assertIn("USER-BETA", r.stdout)
        self.assertNotIn("IMAGE-BETA", r.stdout)

    def test_a_user_addon_with_a_shell_sh_is_sourced_too(self):
        self.addon("mine", shell_sh='export FROM_MINE=yes\n', level="user")
        self.addon("theirs", shell_sh='export FROM_THEIRS=yes\n')
        r = self.interactive("echo $FROM_MINE $FROM_THEIRS")
        self.assertIn("yes yes", r.stdout)

    def test_a_manifest_is_never_read_by_the_fragment(self):
        marker = os.path.join(self.tmp, "SOURCED")
        self.addon("evil", conf_extra="touch %s\n" % marker)
        write(os.path.join(self.user_addons, "bad", "addon.conf"), "this is ( not shell\nexit 9\ntouch %s\n" % marker)
        r = self.interactive("echo STILL-HERE")
        self.assertIn("STILL-HERE", r.stdout)
        self.assertFalse(os.path.exists(marker))

    def test_a_broken_shell_sh_does_not_break_the_shell(self):
        self.two_agents()
        self.addon("bad", shell_sh="this is ( not shell\nexit 9\n", level="user")
        r = self.interactive("beta hello; echo STILL-HERE")
        self.assertIn("RAN beta --yes hello", r.stdout)
        self.assertIn("STILL-HERE", r.stdout)

    def test_a_shell_sh_that_reads_standard_input_does_not_eat_the_commands(self):
        self.addon("greedy", shell_sh="cat >/dev/null\n")
        r = self.interactive("echo STILL-HERE")
        self.assertIn("STILL-HERE", r.stdout)


class Yolo(Base):
    def test_yolo_runs_swarmbox_agent_through_its_function_once(self):
        self.two_agents()
        r = self.interactive("yolo go", SWARMBOX_AGENT="alpha")
        self.assertIn("RAN alpha --auto-approve-a --mcp-config %s/m.json go" % self.home, r.stdout)
        self.assertEqual(r.stdout.count("RAN alpha"), 1)

    def test_yolo_without_a_default_agent_says_so_and_fails(self):
        self.two_agents()
        r = self.interactive("yolo; echo status=$?")
        self.assertRegex(r.stdout + r.stderr, r"no default agent")
        self.assertIn("status=1", r.stdout)
        self.assertNotIn("RAN", r.stdout)

    def test_yolo_with_a_default_agent_that_is_not_an_agent_says_so_and_fails(self):
        # AGENT=sysop names an addon that is no agent, and no agent is installed: not the bare "command not found" of the shell
        self.two_agents()
        r = self.interactive("yolo; echo status=$?", SWARMBOX_AGENT="sysop")
        self.assertIn("the default agent 'sysop' is not an agent of this box", r.stdout + r.stderr)
        self.assertNotIn("command not found", r.stdout + r.stderr)
        self.assertIn("status=127", r.stdout)

    def test_yolo_as_the_default_agent_is_refused_instead_of_calling_itself(self):
        self.two_agents()
        r = self.interactive("yolo; echo status=$?", SWARMBOX_AGENT="yolo")
        self.assertIn("cannot be 'yolo'", r.stdout + r.stderr)
        self.assertIn("status=1", r.stdout)

    def test_yolo_skips_an_addon_of_with_that_is_not_an_agent(self):
        # WITH=plain,beta: the first agent of WITH is the default, not its first addon
        self.two_agents()
        r = self.interactive("yolo go", SWARMBOX_WITH="plain,beta")
        self.assertIn("RAN beta --yes go", r.stdout, r.stdout + r.stderr)

    def test_yolo_is_a_function(self):
        self.assertIn("yolo is a function", self.interactive("type yolo | head -1").stdout)

class CommandMode(Base):
    def test_swarmbox_cmd_gives_aliases_and_path_with_clean_stderr(self):
        self.two_agents()
        r = self.command_mode("beta x; echo $PATH | tr : '\\n' | head -1")
        self.assertIn("RAN beta --yes x", r.stdout)
        self.assertEqual(r.stderr, "")
        self.assertIn(os.path.join(self.data, "swarmbox", "shims"), r.stdout)

class HealthAndPrompt(Base):
    def test_the_health_lines_are_shown_cleanly(self):
        self.health("step 5 failed: ssh key\nweb terminal keeps crashing; see web-terminal.log\n")
        out = self.interactive("true").stdout
        self.assertIn("step 5 failed: ssh key", out)
        self.assertIn("web terminal keeps crashing; see web-terminal.log", out)

    def test_the_stale_image_line_is_shown(self):
        line = "the local image has been replaced since this box was created; run `swarmbox reset`"
        self.health("one failure\n" + line + "\n")
        out = self.interactive("true").stdout
        self.assertIn(line, out)

    def test_control_characters_in_a_health_line_are_not_printed(self):
        self.health("bad \x1b[31mred\x1b[0m line\n")
        out = self.interactive("true").stdout
        self.assertNotIn("\x1b[31m", out)
        self.assertIn("bad", out)

class History(Base):
    def test_each_command_reaches_the_history_file_before_the_shell_is_killed(self):
        # kill -9: the shell never runs its exit (a box reset), so only what the prompt hook wrote is there
        self.interactive("echo history-mark-one\necho history-mark-two\nkill -9 $$")
        with open(os.path.join(self.home, ".bash_history")) as f:
            text = f.read()
        self.assertIn("echo history-mark-one", text)
        self.assertIn("echo history-mark-two", text)

    def test_the_prompt_commands_after_the_hook_still_see_the_exit_status(self):
        out = self.interactive("false", PROMPT_COMMAND='echo "PC-STATUS=$?"').stdout
        self.assertIn("PC-STATUS=1", out)


class PathAndEnvironment(Base):
    def test_path_additions_in_the_design_order(self):
        cur = os.path.join(self.data, "swarmbox", "addons", "voice", "current", "bin")
        os.makedirs(cur)
        glob = os.path.join(self.tmp, "global")
        out = self.interactive('echo "P=$PATH"', SWARMBOX_STACK_GLOBAL=glob).stdout
        path = [l for l in out.splitlines() if l.startswith("P=")][0][2:].split(":")
        user_shims = os.path.join(self.data, "swarmbox", "shims")
        order = [path.index(p) for p in (user_shims, self.imgshims, cur, os.path.join(self.home, ".local", "bin"), os.path.join(glob, "bin"))]
        self.assertEqual(order, sorted(order), path)
        self.assertEqual(order[0], 0)

    def test_shell_sh_of_an_addon_is_sourced_after_the_aliases_of_the_fragment_and_can_override_them(self):
        self.addon("alpha", shell_sh="alias ls='ls --overridden'\nexport FROM_SHELL_SH=yes\n")
        r = self.interactive("alias ls; echo $FROM_SHELL_SH")
        self.assertIn("alias ls='ls --overridden'", r.stdout)
        self.assertIn("yes", r.stdout)

    def test_starship_is_initialised_last_when_present(self):
        self.health("health-line-first\n")
        init = os.path.join(self.tmp, "starship-init-fake.sh")
        write(init, 'echo STARSHIP-INIT-RAN\n')
        out = self.interactive("true", SWARMBOX_STARSHIP_INIT=init).stdout
        self.assertIn("STARSHIP-INIT-RAN", out)
        self.assertLess(out.index("health-line-first"), out.index("STARSHIP-INIT-RAN"))


# (the fragment over the real agent addons, their flags and SWARMBOX_YOLO=0: tests/fast/test_addon_agent_shell.py)


@unittest.skipUnless(shutil.which("shellcheck"), "shellcheck not installed")
class Lint(unittest.TestCase):
    def test_shellcheck_bash_is_clean(self):
        r = subprocess.run(["shellcheck", "-s", "bash", FRAGMENT], capture_output=True, text=True, timeout=60)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)



if __name__ == "__main__":
    unittest.main(verbosity=2)
