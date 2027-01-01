"""swarmbox-t3 as the box runs it: the launcher, main.mjs and a program that stands for T3 Code. The bridge itself is in test_t3_box.mjs and
test_t3_bots.mjs; this is that it starts when T3 is installed, and lets go of it. That a T3 which falls is started again is in test_t3_rules.mjs.

Run: python3 tests/fast/test_t3_service.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from api_support import launcher  # noqa: E402
from helpers import ROOT  # noqa: E402
from waiting import wait_until  # noqa: E402

# the core and the bots of the box, as much as the bridge asks before it starts T3
BLOCKS = r"""
import fs from 'node:fs';
import http from 'node:http';
import { accept } from '%s/container/api/ws.mjs';
for (const [name, first] of [['core/box', { agents: [{ id: 'a', name: 'A', installed: true, views: ['chat'] }], journal: { head: 'x:0' } }], ['bots/bots', { bots: [], main: null, journal: { head: 'x:0' } }]]) {
  fs.mkdirSync(`${process.argv[2]}/${name.split('/')[0]}`, { recursive: true });
  const s = http.createServer((req, res) => {
    if (req.method === 'POST') req.on('data', (d) => { const { action, target, args } = JSON.parse(d); fs.appendFileSync(`${process.env.FAKE}/t3.txt`, `${req.url} ${action} ${target} ${args.name}\n`); });
    res.end(JSON.stringify(req.url === '/v1' ? first : { sessions: [], next: null, result: { urls: { public: ['https://t3.example.com/'], local: [] } } }));
  });
  s.on('upgrade', (req, sock) => accept(req, sock));
  s.listen(`${process.argv[2]}/${name}.sock`);
}
""" % ROOT
T3 = r"""#!/bin/sh
echo "$$ $T3CODE_HOME $*" >> "$FAKE/t3.txt"
case "$1" in
    serve) echo "the pairing link is SECRET"; trap 'exit 0' TERM; while :; do sleep 0.05; done ;;
    auth) echo '{"pairUrl":"https://t3.example.com/pair#token=T"}' ;;
esac
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Service(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp(prefix="sbt-", dir="/tmp")
        self.addCleanup(shutil.rmtree, self.dir, True)
        self.run_dir = os.path.join(self.dir, "run")
        self.t3 = os.path.join(self.dir, "t3")
        bin_dir = os.path.join(self.dir, "bin")
        os.mkdir(bin_dir)
        self.program("t3", T3, self.dir)
        self.program("swarmbox-addon", '#!/bin/sh\n[ "$*" = "where t3 t3" ] && [ -x "$FAKE/t3" ] && printf "%s\\n" "$FAKE/t3"\n', bin_dir)
        self.env = dict(os.environ, HOME=self.dir, FAKE=self.dir, PATH=bin_dir + ":" + os.environ["PATH"], XDG_STATE_HOME=os.path.join(self.dir, "state"), SWARMBOX_TEST_LIB=os.path.join(ROOT, "container", "scripts"),
                        SWARMBOX_TEST_BLOCKS_DIR=os.path.join(ROOT, "container"), SWARMBOX_TEST_RUN_DIR=self.run_dir, SWARMBOX_TEST_T3_LOOK_MS="50", SWARMBOX_T3_PORT="1")  # nobody is there: the T3 of the box we are in has the usual one
        for k in ("SB_STATE_DIR", "T3CODE_HOME"):
            self.env.pop(k, None)
        self.cmd = launcher(self, "t3")
        with open(os.path.join(self.dir, "blocks.mjs"), "w") as f:
            f.write(BLOCKS)
        self.start(["node", f.name, self.run_dir])

    def program(self, name, text, folder):
        with open(os.path.join(folder, name), "w") as f:
            f.write(text)
        os.chmod(f.name, 0o755)

    def start(self, args):
        with open(os.path.join(self.dir, "log"), "a") as f:
            p = subprocess.Popen(args, env=self.env, stdin=subprocess.DEVNULL, stdout=f, stderr=f)
        self.addCleanup(p.wait)
        self.addCleanup(p.kill)
        return p

    def read(self, name):
        try:
            with open(os.path.join(self.dir, name)) as f:
                return f.read()
        except OSError:
            return ""

    def servers(self):
        return [line.split() for line in self.read("t3.txt").splitlines() if " serve " in line]

    def wait(self, test):
        self.assertTrue(wait_until(test, 10), self.read("log") + self.read("t3.txt"))

    def test_t3_runs_beside_the_bridge_and_the_next_bridge_ends_the_one_left_behind(self):
        p = self.start(["bash", self.cmd, "run"])
        self.wait(lambda: self.servers())
        home = os.path.join(self.dir, "state", "swarmbox", "t3", "home")
        self.assertEqual(self.servers()[0][1:], [home, "serve", "--host", "127.0.0.1", "--port", "1"])
        with open(os.path.join(home, "userdata", "settings.json")) as f:
            self.assertIn("swarmbox", json.load(f)["providerInstances"])
        other = subprocess.run(["bash", self.cmd, "run"], env=self.env, stdin=subprocess.DEVNULL, capture_output=True, timeout=20)
        self.assertEqual(other.returncode, 3, other.stderr)

        # the bridge is killed: the next one ends the T3 that was left behind, and has its own
        left = int(self.servers()[0][0])
        p.kill()
        p.wait()
        p = self.start(["bash", self.cmd, "run"])
        self.wait(lambda: len(self.servers()) == 2 and not self.lives(left))
        last = int(self.servers()[1][0])
        p.terminate()
        self.assertEqual(p.wait(10), 0)
        self.assertFalse(self.lives(last))
        self.assertNotIn("SECRET", self.read("log"))

    def test_it_waits_while_t3_is_not_installed_and_leaves_when_it_is_removed(self):
        os.rename(self.t3, self.t3 + ".away")
        p = self.start(["bash", self.cmd, "run"])
        self.wait(lambda: self.command_of(p.pid) == ["sleep", "infinity"])
        p.kill()
        os.rename(self.t3 + ".away", self.t3)
        p = self.start(["bash", self.cmd, "run"])
        self.wait(lambda: self.servers())
        runs = os.path.join(self.run_dir, "t3", "program")  # what prepare.sh of the addon goes by
        self.assertTrue(os.path.exists(runs))
        os.unlink(self.t3)
        self.assertEqual(p.wait(10), 0)
        p = self.start(["bash", self.cmd, "run"])
        self.wait(lambda: self.command_of(p.pid) == ["sleep", "infinity"])
        self.assertFalse(os.path.exists(runs), "the same version installed again would not start")

    def lives(self, pid):
        try:
            with open("/proc/%d/stat" % pid) as f:
                return f.read().rpartition(")")[2].split()[0] != "Z"
        except OSError:
            return False

    def command_of(self, pid):
        with open("/proc/%d/cmdline" % pid) as f:
            return f.read().split("\0")[:-1]

    def test_the_link_is_made_with_the_things_of_the_box(self):
        link = lambda: subprocess.run(["bash", self.cmd, "link", "https://t3.example.com", "15m"], env=self.env, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=20)  # noqa: E731
        r = link()
        self.assertEqual((r.returncode, r.stdout), (0, '{"link":"https://t3.example.com/pair#token=T"}\n'), r.stderr)
        self.assertRegex(self.read("t3.txt"), r"state/swarmbox/t3/home auth pairing create .*--base-url https://t3\.example\.com --json")
        os.unlink(self.t3)
        r = link()
        self.assertEqual((r.returncode, r.stderr), (1, "swarmbox-t3: T3 Code is not installed: swarmbox addon install t3\n"))


if __name__ == "__main__":
    unittest.main()
