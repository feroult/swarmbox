"""The shell functions of the agent addons (claude, antigravity, opencode): how each starts in auto-approve mode.

The auto-approve words are not in bashrc.sh: each agent addon declares them in its agent/agent.conf, and `swarmbox-agents sh` turns
them into one function per agent, which the box evaluates in every interactive shell; an addon whose agent needs more than the
declaration has its own shell.sh (OpenCode). These tests run the REAL generated functions and the REAL shell.sh in a mktemp tree with a
fake agent program that prints every argument as [arg], in every shell that exists here (bash always, zsh when installed), and also
through the real bashrc.sh fragment (what `yolo` runs). SWARMBOX_YOLO=0 turns auto-approve off everywhere.
Run with: python3 -W error tests/fast/test_addon_agent_shell.py   (needs bash; zsh is optional)
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

REAL_ADDONS = os.path.join(ROOT, "container", "addons")
FRAGMENT = os.path.join(ROOT, "container", "config", "bashrc.sh")
LIB = os.path.join(ROOT, "container", "scripts")
SHELLS = [s for s in ("bash", "zsh") if shutil.which(s)]
AGENTS = ("claude", "opencode", "agy", "grok", "copilot")
ADDON_OF = {"agy": "antigravity"}  # the command agy comes from the addon antigravity


_GENERATED = []    # the output of `swarmbox-agents sh`, made once per process: it depends on the manifests only, not on HOME


def generated(test):
    if not _GENERATED:
        gen = subprocess.run([sys.executable, "-I", os.path.join(LIB, "swarmbox-agents.py"), "sh"], capture_output=True, text=True, timeout=30,
                             env={"PATH": "/usr/bin:/bin", "HOME": test.d, "SWARMBOX_TEST_IMAGE_ADDONS": REAL_ADDONS})
        test.assertEqual(gen.returncode, 0, gen.stderr)
        _GENERATED.append(gen.stdout)
    return _GENERATED[0]


def write(path, text, mode=None):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(text)
    if mode:
        os.chmod(path, mode)


class Base(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp(prefix="agent-shell-")
        self.addCleanup(shutil.rmtree, self.d, ignore_errors=True)
        for name in AGENTS:
            write(os.path.join(self.d, "bin", name), '#!/bin/sh\nprintf "%s:" "$(basename "$0")"; for a in "$@"; do printf "[%s]" "$a"; done; echo\n', 0o755)

    def env(self, yolo=None, extra=None):
        e = {"PATH": os.path.join(self.d, "bin") + ":/usr/bin:/bin", "SWARMBOX_AGENT_NOTES": os.devnull, "HOME": self.d, "TERM": "dumb"}
        if yolo is not None:
            e["SWARMBOX_YOLO"] = yolo
        e.update(extra or {})
        return e

    def run_in(self, shell, agent, args, yolo=None, extra=None):
        """Define the function of `agent` in `shell` (its addon's shell.sh, else the registry's generated one) and run `agent args`;
        the fake program prints what it received."""
        own = os.path.join(REAL_ADDONS, ADDON_OF.get(agent, agent), "shell.sh")
        if os.path.exists(own):
            script = ". %s; %s %s" % (own, agent, args)
        else:
            text = generated(self)
            self.assertIn("%s() {" % agent, text)
            path = os.path.join(self.d, "agents.sh")
            if not os.path.exists(path):
                write(path, text)
            script = ". %s; %s %s" % (path, agent, args)
        r = subprocess.run([shell, "-c", script], env=self.env(yolo, extra), capture_output=True, text=True, timeout=30, cwd=self.d)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stderr, "")
        return r.stdout.strip()


class ClaudeShell(Base):
    MCP = "[--mcp-config][%(d)s/.claude/mcp-servers.json][--settings][%(d)s/.claude/swarmbox-settings.json]"

    def want(self, rest=""):
        return "claude:[--dangerously-skip-permissions]" + self.MCP % {"d": self.d} + rest

    def test_the_prompt_forms_get_auto_approve_and_the_mcp_config(self):
        for sh in SHELLS:
            with self.subTest(shell=sh):
                self.assertEqual(self.run_in(sh, "claude", ""), self.want())
                self.assertEqual(self.run_in(sh, "claude", "-p hello"), self.want("[-p][hello]"))
                self.assertEqual(self.run_in(sh, "claude", "'fix the build'"), self.want("[fix the build]"))
                self.assertEqual(self.run_in(sh, "claude", "--model haiku"), self.want("[--model][haiku]"))

    def test_subcommands_do_not_receive_the_flags(self):
        for sh in SHELLS:
            for args in ("update", "mcp list", "mcp add x -- y", "doctor", "auth login", "install", "agents"):
                with self.subTest(shell=sh, args=args):
                    self.assertEqual(self.run_in(sh, "claude", args), "claude:" + "".join("[%s]" % a for a in args.split()))

    def test_swarmbox_yolo_zero_turns_auto_approve_off_and_keeps_the_mcp_config(self):
        for sh in SHELLS:
            with self.subTest(shell=sh):
                for args in ("", "-p hello"):
                    got = self.run_in(sh, "claude", args, yolo="0")
                    self.assertNotIn("--dangerously-skip-permissions", got)
                    self.assertIn(self.MCP % {"d": self.d}, got, "the MCP servers of the box are not a permission")
                self.assertIn("--dangerously-skip-permissions", self.run_in(sh, "claude", "", yolo="1"))

    def test_yolo_env_is_set_only_in_auto_approve_and_the_users_value_wins(self):
        # Claude's own agent.conf declares no YOLO_ENV (the variable it had printed a warning at every start): a copy of the addon does
        addons = os.path.join(self.d, "addons")
        shutil.copytree(os.path.join(REAL_ADDONS, "claude"), os.path.join(addons, "claude"))
        with open(os.path.join(addons, "claude", "agent", "agent.conf"), "a") as f:
            f.write('YOLO_ENV="SB_TEST_YOLO_VAR=1"\n')
        gen = subprocess.run([sys.executable, "-I", os.path.join(LIB, "swarmbox-agents.py"), "sh"], capture_output=True, text=True, timeout=30,
                             env={"PATH": "/usr/bin:/bin", "HOME": self.d, "SWARMBOX_TEST_IMAGE_ADDONS": addons})
        self.assertEqual(gen.returncode, 0, gen.stderr)
        write(os.path.join(self.d, "agents.sh"), gen.stdout)
        write(os.path.join(self.d, "bin", "claude"), '#!/bin/sh\necho "claude:${SB_TEST_YOLO_VAR-unset}"\n', 0o755)
        for sh in SHELLS:
            with self.subTest(shell=sh):
                self.assertEqual(self.run_in(sh, "claude", ""), "claude:1")
                self.assertEqual(self.run_in(sh, "claude", "", yolo="0"), "claude:unset")
                self.assertEqual(self.run_in(sh, "claude", "", extra={"SB_TEST_YOLO_VAR": "0"}), "claude:0", "the user's value wins")
                self.assertEqual(self.run_in(sh, "claude", "update"), "claude:unset", "a subcommand gets nothing")

class AntigravityShell(Base):
    def test_agy_starts_with_dangerously_skip_permissions(self):
        for sh in SHELLS:
            with self.subTest(shell=sh):
                self.assertEqual(self.run_in(sh, "agy", ""), "agy:[--dangerously-skip-permissions]")
                self.assertEqual(self.run_in(sh, "agy", "-p 'say hi'"), "agy:[--dangerously-skip-permissions][-p][say hi]")
                self.assertEqual(self.run_in(sh, "agy", "--model x"), "agy:[--dangerously-skip-permissions][--model][x]")

    def test_subcommands_do_not_receive_the_flag(self):
        for sh in SHELLS:
            for args in ("update", "mcp list", "mcp add x", "models", "install", "agents", "help"):
                with self.subTest(shell=sh, args=args):
                    self.assertEqual(self.run_in(sh, "agy", args), "agy:" + "".join("[%s]" % a for a in args.split()))

    def test_swarmbox_yolo_zero_turns_it_off(self):
        for sh in SHELLS:
            with self.subTest(shell=sh):
                self.assertEqual(self.run_in(sh, "agy", "-p x", yolo="0"), "agy:[-p][x]")

    @unittest.skipUnless(shutil.which("jq"), "needs jq")
    def test_a_session_trusts_its_folder_in_auto_approve_mode_only(self):
        """agy asks whether it trusts every new folder (each worktree), even with --dangerously-skip-permissions: agent/trust.sh"""
        settings = os.path.join(self.d, ".gemini", "antigravity-cli", "settings.json")
        for sh in SHELLS:
            with self.subTest(shell=sh):
                self.run_in(sh, "agy", "-p x", yolo="0")
                self.assertFalse(os.path.exists(settings))
                self.run_in(sh, "agy", "")
                with open(settings, encoding="utf-8") as f:
                    self.assertIn(self.d, json.load(f)["trustedWorkspaces"])
                os.remove(settings)


class GrokShell(Base):
    def test_sessions_get_always_approve_and_a_folder_trust_off(self):
        write(os.path.join(self.d, "bin", "grok"), '#!/bin/sh\nprintf "grok:%s:" "${GROK_FOLDER_TRUST-unset}"; for a in "$@"; do printf "[%s]" "$a"; done; echo\n', 0o755)
        for sh in SHELLS:
            with self.subTest(shell=sh):
                self.assertEqual(self.run_in(sh, "grok", ""), "grok:0:[--always-approve]")
                self.assertEqual(self.run_in(sh, "grok", "-p 'say hi'"), "grok:0:[--always-approve][-p][say hi]")
                self.assertEqual(self.run_in(sh, "grok", "dashboard"), "grok:0:[--always-approve][dashboard]", "dashboard opens the TUI")
                self.assertEqual(self.run_in(sh, "grok", "-p x", yolo="0"), "grok:unset:[-p][x]")
                self.assertEqual(self.run_in(sh, "grok", "", extra={"GROK_FOLDER_TRUST": "1"}), "grok:1:[--always-approve]", "the user's value wins")

    def test_subcommands_do_not_receive_the_flag(self):
        for sh in SHELLS:
            for args in ("update", "login --device-auth", "mcp list", "models", "sessions list", "inspect --json", "usage", "version"):
                with self.subTest(shell=sh, args=args):
                    self.assertEqual(self.run_in(sh, "grok", args), "grok:" + "".join("[%s]" % a for a in args.split()))


class CopilotShell(Base):
    def test_sessions_allow_all_and_get_the_plugin_of_the_box(self):
        write(os.path.join(self.d, "bin", "copilot"), '#!/bin/sh\nprintf "copilot:%s:" "${COPILOT_ALLOW_ALL-unset}"; for a in "$@"; do printf "[%s]" "$a"; done; echo\n', 0o755)
        plugin = "[--plugin-dir][%s/.copilot/swarmbox-plugin]" % self.d
        for sh in SHELLS:
            with self.subTest(shell=sh):
                self.assertEqual(self.run_in(sh, "copilot", ""), "copilot:true:[--allow-all]" + plugin)
                self.assertEqual(self.run_in(sh, "copilot", "-p 'say hi'"), "copilot:true:[--allow-all]" + plugin + "[-p][say hi]")
                self.assertEqual(self.run_in(sh, "copilot", "-p x", yolo="0"), "copilot:unset:" + plugin + "[-p][x]")
                self.assertEqual(self.run_in(sh, "copilot", "", extra={"COPILOT_ALLOW_ALL": "false"}), "copilot:false:[--allow-all]" + plugin,
                                 "the user's value wins")

    def test_subcommands_do_not_receive_the_flags(self):
        for sh in SHELLS:
            for args in ("login --device-code", "mcp list", "plugin list", "update", "version", "help"):
                with self.subTest(shell=sh, args=args):
                    self.assertEqual(self.run_in(sh, "copilot", args), "copilot:" + "".join("[%s]" % a for a in args.split()))


class OpencodeShell(Base):
    def test_auto_goes_to_opencode_and_opencode_run_only(self):
        for sh in SHELLS:
            with self.subTest(shell=sh):
                self.assertEqual(self.run_in(sh, "opencode", ""), "opencode:[--auto]")
                self.assertEqual(self.run_in(sh, "opencode", "run 'do it'"), "opencode:[run][--auto][do it]")
                self.assertEqual(self.run_in(sh, "opencode", "--model local/x"), "opencode:[--auto][--model][local/x]")

    def test_other_subcommands_are_refused_the_flag_so_they_do_not_get_it(self):
        for sh in SHELLS:
            for args in ("mcp list", "auth login", "models", "upgrade", "--version", "--help"):
                with self.subTest(shell=sh, args=args):
                    self.assertEqual(self.run_in(sh, "opencode", args), "opencode:" + "".join("[%s]" % a for a in args.split()))

    def test_a_subcommand_wins_over_a_folder_of_the_same_name(self):
        for sh in SHELLS:
            for name in ("mcp", "auth", "models", "stats", "export", "web", "agent"):
                with self.subTest(shell=sh, name=name):
                    os.makedirs(os.path.join(self.d, name), exist_ok=True)
                    self.assertEqual(self.run_in(sh, "opencode", name + " list"), "opencode:[%s][list]" % name)

    def test_a_project_folder_gets_the_flag(self):
        for sh in SHELLS:
            with self.subTest(shell=sh):
                os.makedirs(os.path.join(self.d, "proj"), exist_ok=True)
                self.assertEqual(self.run_in(sh, "opencode", "proj"), "opencode:[--auto][proj]")

    def test_swarmbox_yolo_zero_turns_it_off(self):
        for sh in SHELLS:
            with self.subTest(shell=sh):
                self.assertEqual(self.run_in(sh, "opencode", "run x", yolo="0"), "opencode:[run][x]")
                self.assertEqual(self.run_in(sh, "opencode", "", yolo="0"), "opencode:")

    def test_the_configuration_file_of_the_box_is_exported(self):
        for sh in SHELLS:
            with self.subTest(shell=sh):
                r = subprocess.run([sh, "-c", '. %s; echo "$OPENCODE_CONFIG"' % os.path.join(REAL_ADDONS, "opencode", "shell.sh")],
                                   env=self.env(), capture_output=True, text=True, timeout=30, cwd=self.d)
                self.assertEqual(r.stdout.strip(), "/tmp/swarmbox/opencode.json")

    def test_no_notice_of_a_new_version_covers_the_input_box_and_what_the_person_set_stays(self):
        for sh in SHELLS:
            for own, want in (("", '{"highlights":false}'), ('{"tabs":{"mode":"on"}}', '{"tabs":{"mode":"on"}}')):
                with self.subTest(shell=sh, own=own):
                    r = subprocess.run([sh, "-c", '. %s; printenv OPENCODE_CLI_CONFIG_CONTENT' % os.path.join(REAL_ADDONS, "opencode", "shell.sh")],
                                       env={**self.env(), "OPENCODE_CLI_CONFIG_CONTENT": own}, capture_output=True, text=True, timeout=30, cwd=self.d)
                    self.assertEqual(r.stdout.strip(), want)


class ThroughTheFragment(Base):
    """The real bashrc.sh over the real addons: the functions are there, `yolo` runs the default agent, and no alias is built."""

    def frag(self, commands, **extra):
        d = self.d
        env = {"PATH": os.path.join(d, "bin") + ":/usr/bin:/bin", "SWARMBOX_AGENT_NOTES": os.devnull, "HOME": d, "XDG_CONFIG_HOME": os.path.join(d, "c"),
               "XDG_DATA_HOME": os.path.join(d, "d"), "XDG_STATE_HOME": os.path.join(d, "s"),
               "SWARMBOX_IMAGE_ADDONS_DIR": REAL_ADDONS, "SWARMBOX_IMAGE_SHIMS_DIR": os.path.join(d, "shims"),
               "SWARMBOX_VENV": os.path.join(d, "no-venv"), "SWARMBOX_BIN_DIR": "/nonexistent", "SWARMBOX_DIRS_SH": os.path.join(LIB, "dirs.sh"),
               "SWARMBOX_STARSHIP_INIT": os.path.join(d, "none"),
               "SWARMBOX_AGENTS_BIN": os.path.join(LIB, "swarmbox-agents.py"),
               "TERM": "dumb"}
        env.update(extra)
        os.makedirs(os.path.join(d, "s", "swarmbox"), exist_ok=True)
        return subprocess.run(["bash", "--noprofile", "--norc", "-i"], input='. %s\n%s\nexit\n' % (FRAGMENT, commands), env=env,
                              capture_output=True, text=True, timeout=30, cwd=d)

    def test_every_agent_is_a_function_and_none_is_an_alias(self):
        r = self.frag("type %s\necho @@END@@\nalias %s 2>&1" % (" ".join(AGENTS), " ".join(AGENTS)))
        types, aliases = r.stdout.split("@@END@@\n")
        for name in AGENTS:
            self.assertIn("%s is a function" % name, types, r.stdout + r.stderr)
        self.assertNotIn("aliased", types)
        self.assertEqual(aliases.count("alias "), 0)

    def test_yolo_runs_the_default_agent_in_auto_approve_mode(self):
        for agent, want in (("claude", "claude:[--dangerously-skip-permissions]"),
                            ("opencode", "opencode:[run][--auto][go]")):
            with self.subTest(agent=agent):
                args = {"claude": "-p go", "opencode": "run go"}[agent]
                r = self.frag("yolo %s" % args, SWARMBOX_AGENT=agent)
                self.assertIn(want, r.stdout, r.stdout + r.stderr)
                self.assertEqual(r.stdout.count("%s:" % agent), 1)

    def test_yolo_runs_agy_when_the_default_agent_is_the_addon_antigravity(self):
        # the host records the first addon of WITH, and the addon antigravity provides the command agy
        for agent in ("antigravity", "agy"):
            with self.subTest(agent=agent):
                r = self.frag("yolo -p go", SWARMBOX_AGENT=agent)
                self.assertIn("agy:[--dangerously-skip-permissions][-p][go]", r.stdout, r.stdout + r.stderr)


class DeclaredOnly(Base):
    """An agent addon with only agent/agent.conf: the registry gives it a function in every shell, through the real fragment."""

    def test_a_declared_agent_gets_a_function_with_its_words(self):
        addon = os.path.join(self.d, "c", "swarmbox", "addons", "robo")
        write(os.path.join(addon, "addon.conf"), 'SCHEMA=1\nNAME=robo\nDESCRIPTION="x"\nVERSION=1\nCOMMANDS="robo"\n')
        write(os.path.join(addon, "agent", "agent.conf"),
              'ID=robo\nYOLO_ARGS="--yes --fast"\nMCP_ARGS="--mcp {home}/m.json"\nPRINT_FLAGS="-q"\nPASSTHROUGH="login logout"\n')
        write(os.path.join(self.d, "bin", "robo"), '#!/bin/sh\nprintf "robo:"; for a in "$@"; do printf "[%s]" "$a"; done; echo\n', 0o755)
        guard = '_sb_worktree_guard() { echo "GUARD $*"; }; '
        env = {"PATH": os.path.join(self.d, "bin") + ":/usr/bin:/bin", "SWARMBOX_AGENT_NOTES": os.devnull, "HOME": self.d, "XDG_CONFIG_HOME": os.path.join(self.d, "c"),
               "XDG_DATA_HOME": os.path.join(self.d, "d"), "XDG_STATE_HOME": os.path.join(self.d, "s"),
               "SWARMBOX_IMAGE_ADDONS_DIR": REAL_ADDONS, "SWARMBOX_IMAGE_SHIMS_DIR": os.path.join(self.d, "shims"),
               "SWARMBOX_VENV": os.path.join(self.d, "no-venv"), "SWARMBOX_BIN_DIR": "/nonexistent", "SWARMBOX_DIRS_SH": os.path.join(LIB, "dirs.sh"),
               "SWARMBOX_STARSHIP_INIT": os.path.join(self.d, "none"), "SWARMBOX_AGENTS_BIN": os.path.join(LIB, "swarmbox-agents.py"),
               "TERM": "dumb"}
        os.makedirs(os.path.join(self.d, "s", "swarmbox"), exist_ok=True)

        def run(cmds, **extra):
            r = subprocess.run(["bash", "--noprofile", "--norc", "-i"], input=". %s\n%s%s\nexit\n" % (FRAGMENT, guard, cmds),
                               env=dict(env, **extra), capture_output=True, text=True, timeout=30, cwd=self.d)
            return r.stdout

        def runs(*cmds, **extra):
            """several commands in one shell (one start of the fragment), the output of each on its own"""
            out = run("".join("%s\necho @@END@@\n" % c for c in cmds), **extra)
            parts = out.split("@@END@@\n")
            self.assertEqual(len(parts), len(cmds) + 1, out)
            return parts[:-1]

        m = "[--mcp][%s/m.json]" % self.d
        # an agent whose addon has a shell.sh keeps its own function (OpenCode: --auto only where it is accepted)
        go, once, login, oc = runs("robo go", "robo -q x", "robo login me", "opencode")
        self.assertIn("GUARD robo go\nrobo:[--yes][--fast]%s[go]" % m, go)
        self.assertIn("robo:[--yes][--fast]%s[-q][x]" % m, once)
        self.assertNotIn("GUARD", once, "a one-shot call (PRINT_FLAGS) is not guarded")
        self.assertIn("robo:[login][me]", login)
        self.assertIn("opencode:[--auto]", oc)
        off, yolo = runs("robo go", "yolo go", SWARMBOX_YOLO="0", SWARMBOX_AGENT="robo")
        self.assertIn("robo:%s[go]" % m, off)
        self.assertIn("robo:[--yes][--fast]%s[go]" % m, yolo)


if __name__ == "__main__":
    unittest.main()
