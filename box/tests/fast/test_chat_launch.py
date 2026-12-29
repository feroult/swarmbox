"""A chat and a tab start an agent by the same rules: the words and the variables chat/launch.mjs is given are the ones the shell function
of the agent gives the program in a tab (auto-approve, MCP servers, saved credential, repository context, trust), for every agent
that has a Chat. The program is a fake that writes down what it got; HOME and the state are temporary."""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from contexts_fake import Contexts  # noqa: E402
from helpers import ROOT  # noqa: E402

sys.path.insert(0, os.path.join(ROOT, "container", "scripts"))
import swarmbox_agents  # noqa: E402

LAUNCH = os.path.join(ROOT, "container", "chat", "launch.mjs")
AGENTS_CLI = os.path.join(ROOT, "container", "scripts", "swarmbox-agents.py")
FAKE = '#!/bin/sh\nfor a in "$@"; do printf "%s\\0" "$a"; done > "$HOME/argv"\nenv -0 > "$HOME/env"\n'


def chat_agents():
    env = {"SWARMBOX_TEST_IMAGE_ADDONS": os.path.join(ROOT, "container", "addons"), "SWARMBOX_TEST_USER_ADDONS": "/nonexistent", "HOME": "/nonexistent"}
    return [a for a in swarmbox_agents.agents(env) if a["hooks"]["chat"]]


@unittest.skipUnless(shutil.which("node") and shutil.which("bash"), "needs node and bash")
class Launch(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.mkdtemp(prefix="sbc-launch-")
        self.addCleanup(shutil.rmtree, self.home, True)
        self.bin = os.path.join(self.home, "bin")
        self.work = os.path.join(self.home, "work")
        for d in (self.bin, self.work):
            os.makedirs(d)
        self.write("bin/swarmbox-agents", '#!/bin/sh\nexec python3 %s "$@"\n' % AGENTS_CLI)
        os.symlink(os.path.join(ROOT, "container", "scripts", "swarmbox-context.py"), os.path.join(self.bin, "swarmbox-context"))
        self.write("notes.md", "the box's notes\n")
        subprocess.run(["git", "init", "-q", self.work], check=True)
        subprocess.run(["git", "-C", self.work, "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "--allow-empty", "-m", "x"], check=True)
        self.head = subprocess.run(["git", "-C", self.work, "rev-parse", "HEAD"], stdout=subprocess.PIPE, universal_newlines=True, check=True).stdout.strip()
        self.write("digests/%s.md" % self.head, "the digest\n")
        bots = Contexts(os.path.join(self.home, "run"), lambda commit: os.path.join(self.home, "digests", commit + ".md"))
        self.addCleanup(bots.stop)

    def write(self, name, text):
        path = os.path.join(self.home, name)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as f:
            f.write(text)
        os.chmod(path, 0o755)

    def env(self, yolo):
        return {"PATH": self.bin + ":" + os.environ.get("PATH", "/usr/bin:/bin"), "HOME": self.home, "LANG": "C.UTF-8", "TERM": "dumb",
                "SWARMBOX_TEST_IMAGE_ADDONS": os.path.join(ROOT, "container", "addons"), "SWARMBOX_TEST_USER_ADDONS": "/nonexistent",
                "SWARMBOX_AGENT_NOTES": os.path.join(self.home, "notes.md"), "SB_RUN_DIR": os.path.join(self.home, "run"),
                "SB_STATE_DIR": os.path.join(self.home, "state", "swarmbox"), "SB_DATA_DIR": os.path.join(self.home, "data"), "SWARMBOX_YOLO": yolo}

    def in_a_tab(self, agent, yolo):
        shell = os.path.join(os.path.dirname(agent["dir"]), "shell.sh")
        script = 'eval "$(swarmbox-agents sh)" && ' + ('source "$2" && ' if agent["hooks"]["shell"] and os.path.isfile(shell) else '') + '"$1"'
        subprocess.run(["bash", "-c", script, "tab", agent["cmd"], shell], cwd=self.work, env=self.env(yolo), check=True)
        with open(os.path.join(self.home, "argv")) as f:
            argv = f.read().split("\0")[:-1]
        with open(os.path.join(self.home, "env")) as f:
            env = dict(x.split("=", 1) for x in f.read().split("\0") if "=" in x)
        return argv, env

    def in_a_chat(self, agent, yolo):
        js = "import { launchOf } from %s; const [cmd, dir, cwd, yolo] = process.argv.slice(2); console.log(JSON.stringify(await launchOf({ cmd, dir }, { cwd, yolo: yolo === '1', chat: 'c1' })));" % json.dumps(LAUNCH)
        p = subprocess.run(["node", "--input-type=module", "-", agent["cmd"], agent["dir"], self.work, yolo], input=js, env=self.env(yolo), stdout=subprocess.PIPE,
                           stderr=subprocess.PIPE, universal_newlines=True)
        self.assertEqual(p.returncode, 0, p.stderr)
        return json.loads(p.stdout)

    def test_the_same_words_and_variables(self):
        agents = chat_agents()
        self.assertGreaterEqual(len(agents), 2)
        for a in agents:
            self.write("bin/%s" % a["cmd"], FAKE)
            secret = "SAVED_KEY"
            self.write("state/swarmbox/agent-auth/%s.env" % a["id"], "%s\nsaved-key\n" % secret)
            for yolo in ("1", "0"):
                with self.subTest(agent=a["id"], yolo=yolo):
                    argv, env = self.in_a_tab(a, yolo)
                    got = self.in_a_chat(a, yolo)
                    self.assertEqual(got["cmd"], a["cmd"])
                    if a["hooks"]["shell"]:
                        for w in got["yolo"]:
                            self.assertIn(w, argv)
                    else:
                        self.assertEqual(got["yolo"] + got["mcp"] + got["context"], argv)
                        self.assertEqual(got["yolo"], a["yolo_args"] if yolo == "1" else [])
                        if a["context_args"]:
                            self.assertTrue(got["context"], "no context")
                    self.assertEqual(got["env"].get(secret), "saved-key")
                    self.assertEqual({k: env[k] for k in got["env"]}, got["env"])

    def test_the_folder_is_trusted_as_in_a_tab(self):
        for a in chat_agents():
            if not a["hooks"]["trust"]:
                continue
            with self.subTest(agent=a["id"]):
                self.write("bin/%s" % a["cmd"], FAKE)
                before = self.said_of_the_folder()
                self.in_a_chat(a, "0")
                self.assertEqual(self.said_of_the_folder(), before, "trusted without auto-approve")
                self.in_a_chat(a, "1")
                self.assertGreater(self.said_of_the_folder(), before)

    def said_of_the_folder(self):
        n = 0
        for d, _, files in os.walk(self.home):
            if os.path.basename(d) in ("bin", "work") or ".git" in d:
                continue
            for f in files:
                if f in ("argv", "env", "bots.sock"):
                    continue
                with open(os.path.join(d, f), errors="replace") as h:
                    n += h.read().count(self.work)
        return n


if __name__ == "__main__":
    unittest.main()
