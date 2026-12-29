"""Sysop > Connect (connect.py, docs/sysop-design.md, "The hermetic brain"): the brain gets a login of its own from the agent's BRAIN_CONNECT command.
`swarmbox-sysop connect start` runs it detached in a pseudo-terminal with a home of its own, the link it shows is in the session, the code
the user pastes goes to it (its Enter a moment later, alone), and the token it prints is saved (0600) and given to a hermetic brain only
when the host gives none. A refused code, a cancel, a dead runner: the session says why and nothing is saved. The Studio reads the login
and the session (bots-view.mjs) and the panel offers Connect (sysop-layout.js, sysop-chat.js).

Real programs: the sysop's command and its runner, the claude addon's agent.conf from the tree, and a fake `claude setup-token` that
prints the way Claude Code 2.1.337 does (an OSC 8 link, words placed by cursor moves, the token between colour codes) and records what it
got. The Studio's modules under Node.
Run with: python3 -W error tests/fast/test_sysop_connect.py
"""
import json
import os
import shutil
import stat
import subprocess
import sys
import time
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import sysop_support as ss  # noqa: E402
from helpers import ROOT  # noqa: E402

from swarmbox_sysop import brain, connect  # noqa: E402

TOKEN = "sk-ant-oat01-" + "Ab3_-" * 19
URL = "https://claude.ai/oauth/authorize?code=true&state=xyz"
FAKE = r'''#!/usr/bin/env python3
import json, os, sys
rec = os.path.join(os.path.dirname(os.path.realpath(__file__)), "record.json")
got = {"argv": sys.argv[1:], "home": os.environ.get("HOME"), "secret": "CLAUDE_CODE_OAUTH_TOKEN" in os.environ or "ANTHROPIC_API_KEY" in os.environ,
       "cwd": os.getcwd(), "tty": os.isatty(0)}
w = sys.stdout.write
w("\x1b[2GWelcome\x1b[10Gto\x1b[13GClaude\r\n\x1b[2G\xc2\xb7Opening\x1b[11Gbrowser\r\n")
w("\x1b]8;id=1;%(url)s\x07\x1b[38;2;153;153;153m%(url)s\x1b[39m\x1b]8;;\x07\r\n\x1b[2GPaste\x1b[8Gcode\x1b[13Ghere\r\n> ")
sys.stdout.flush()
code = sys.stdin.readline().rstrip("\r\n")
got["code"] = code
open(rec, "w").write(json.dumps(got))
if code == "good#state":
    w("\x1b[2G\x1b[38;2;78;186;101m\xe2\x9c\x94 Long-lived token created\x1b[39m\r\n\r\n\x1b[2G\x1b[38;2;255;193;7m%(token)s\x1b[39m\r\n")
    sys.exit(0)
if code == "hang":
    import time
    time.sleep(60)
w("\x1b[2GInvalid\x1b[10Gcode\r\n")
sys.exit(1)
'''.replace("%(url)s", URL).replace("%(token)s", TOKEN).replace("\\xc2\\xb7", "·").replace("\\xe2\\x9c\\x94", "✔")


class Connect(unittest.TestCase):
    def setUp(self):
        self.e = ss.Env()
        self.addCleanup(self.e.cleanup)
        self.bin = os.path.join(self.e.dir, "bin")
        os.makedirs(self.bin)
        with open(os.path.join(self.bin, "claude"), "w") as f:
            f.write(FAKE)
        os.chmod(os.path.join(self.bin, "claude"), 0o755)
        self.record = os.path.join(self.bin, "record.json")       # beside the fake: the command gets no variable of the test
        self.env = dict(self.e.env, PATH=self.bin + ":/usr/bin:/bin", PYTHONPATH=ss.LIB,
                        SWARMBOX_TEST_IMAGE_ADDONS=os.path.join(ROOT, "container", "addons"), SWARMBOX_TEST_USER_ADDONS="/nonexistent")
        self.pth = self.e.paths
        # whatever a test leaves running, its runner ends with it
        self.addCleanup(lambda: self.sysop("connect", "cancel"))

    def sysop(self, *args, stdin="", env=None):
        r = subprocess.run([sys.executable, "-B", "-m", "swarmbox_sysop"] + list(args), input=stdin, capture_output=True, text=True,
                           env=env or self.env, timeout=30)
        return r.returncode, r.stdout, r.stderr

    def session(self):
        return connect.public(connect.session(self.pth)) or {}

    def wait_state(self, *states):
        self.assertTrue(ss.wait_for(lambda: self.session().get("state") in states, 10), self.session())
        return self.session()

    def opts(self):
        return brain.options("claude")

    def test_the_token_the_command_prints_is_saved_and_a_hermetic_brain_logs_in_with_it(self):
        code, out, _ = self.sysop("connect", "status")
        self.assertEqual(json.loads(out), {"login": {"via": "none", "connect": True}, "session": None})
        code, out, err = self.sysop("connect", "start")
        self.assertEqual(code, 0, err)
        s = self.wait_state("waiting")
        self.assertEqual(s["url"], URL, "the link of its OSC 8 hyperlink")
        code, out, err = self.sysop("connect", "code", stdin="  good#state\n")
        self.assertEqual(code, 0, err)
        s = self.wait_state("done", "failed")
        self.assertEqual(s["state"], "done", s)
        self.assertNotIn(TOKEN, json.dumps(s), "the session never holds the token")
        with open(self.record) as f:
            got = json.load(f)
        # it ran as the user would in a tab, with a home of its own and no login: the code came whole, its Enter apart
        self.assertEqual((got["argv"], got["secret"], got["tty"], got["code"]), (["setup-token"], False, True, "good#state"))
        self.assertEqual(got["home"], os.path.join(self.pth.run, "connect-home"))
        self.assertFalse(os.path.exists(got["home"]), "its home goes with it")
        self.assertFalse(os.path.exists(connect.code_path(self.pth)))
        p = connect.login_path(self.env)
        self.assertEqual(stat.S_IMODE(os.stat(p).st_mode), 0o600)
        with open(p) as f:
            saved = json.load(f)
        self.assertEqual((saved["agent"], saved["env"], saved["token"]), ("claude", "CLAUDE_CODE_OAUTH_TOKEN", TOKEN))

        opts = self.opts()
        home = brain.prepare_home(os.path.join(self.pth.state, "brain"))
        self.assertEqual(brain.environment({}, opts, home, base=self.env).get("CLAUDE_CODE_OAUTH_TOKEN"), TOKEN)
        self.assertNotIn("CLAUDE_CODE_OAUTH_TOKEN", brain.environment({}, opts, None, base=self.env), "a brain that is not hermetic: its own env")
        host = dict(self.env, CLAUDE_CODE_OAUTH_TOKEN="host-token")
        self.assertEqual(brain.environment({}, opts, home, base=host)["CLAUDE_CODE_OAUTH_TOKEN"], "host-token", "the host's token wins")
        self.assertEqual(connect.login_state(opts, host)["via"], "env")
        self.assertEqual(connect.login_state(opts, self.env)["via"], "saved")
        # a resident brain started before the connect is started again (its environment is fixed at its start)
        connected = brain.login_key(opts, self.env)
        self.assertEqual(self.sysop("disconnect")[0], 0)
        self.assertNotEqual(brain.login_key(opts, self.env), connected)
        self.assertNotIn("CLAUDE_CODE_OAUTH_TOKEN", brain.environment({}, opts, home, base=self.env))
        self.assertEqual(self.sysop("disconnect")[0], 1, "nothing left to forget")

    def test_a_refused_code_saves_nothing_and_the_session_says_so(self):
        self.sysop("connect", "start")
        self.wait_state("waiting")
        self.assertEqual(self.sysop("connect", "code", stdin="wrong#code\n")[0], 0)
        s = self.wait_state("failed")
        self.assertEqual(s["error"], "code_rejected")
        self.assertFalse(os.path.exists(connect.login_path(self.env)))
        self.assertEqual(self.sysop("connect", "code", stdin="again#code\n")[0], 1, "no session waits for a code any more")

    def test_cancel_ends_the_session_and_its_command(self):
        self.sysop("connect", "start")
        self.wait_state("waiting")
        self.assertEqual(self.sysop("connect", "code", stdin="hang\n")[0], 0)
        self.wait_state("checking")
        pid = connect.session(self.pth)["pid"]
        code, out, err = self.sysop("connect", "cancel")
        self.assertEqual((code, json.loads(out)["state"], json.loads(out)["error"]), (0, "failed", "cancelled"), err)
        self.assertTrue(ss.wait_for(lambda: not connect._alive(pid), 5), "the runner is gone")
        self.assertFalse(os.path.exists(os.path.join(self.pth.run, "connect-home")))
        self.assertEqual(self.sysop("connect", "cancel")[0], 1, "nothing to cancel")

    def test_a_code_is_one_printable_line_and_a_brain_without_connect_is_refused(self):
        self.assertEqual(self.sysop("connect", "code", stdin="x\x1b[2Jy\n")[0], 2)
        self.assertEqual(self.sysop("connect", "code", stdin="good#state\n")[0], 1, "no session")
        code, _, err = self.sysop("connect", "start", env=dict(self.env, SWARMBOX_SYSOP_BRAIN="sh -c 'exit 1' {mcp_config}"))
        self.assertEqual(code, 2, err)
        self.assertIsNone(connect.session(self.pth))

    def test_the_screen_is_read_as_words_and_links(self):
        raw = "\x1b[2GUse\x1b[6Gthe\x1b[10GURL\r\n\x1b]8;id=a;https://x.test/a?b=1\x07https://x.test/a?b=1\x1b]8;;\x07\r\n"
        self.assertEqual(connect.screen_text(raw)[0].split(), ["Use", "the", "URL", "https://x.test/a?b=1"])
        self.assertEqual(connect.find_link(raw), "https://x.test/a?b=1")
        self.assertEqual(connect.find_link("see http://plain.test and https://ok.test/p\r\n"), "https://ok.test/p", "https only")


PANEL = os.path.join(ROOT, "tests", "support", "bots", "panel.mjs")
APP = os.path.join(ROOT, "container", "web", "herdr", "public", "app")


def node(body, cwd=APP):
    r = subprocess.run(["node", "--input-type=module", "-e", body], cwd=cwd, capture_output=True, text=True, timeout=60)
    if r.returncode != 0:
        raise AssertionError(r.stderr)
    return json.loads(r.stdout.strip().splitlines()[-1])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class StudioReadsTheLogin(unittest.TestCase):
    def setUp(self):
        self.e = ss.Env()
        self.addCleanup(self.e.cleanup)
        self.state = os.path.join(self.e.dir, "state", "sysop")
        self.run_ = os.path.join(self.e.dir, "run", "sysop")
        os.makedirs(self.state)
        os.makedirs(self.run_)

    def read(self, status, up=True):
        self.write("status.json", {"pid": os.getpid() if up else 0, "updated": time.time() - 60, **status})
        return node("import { readSysopSnapshot } from %s;\nconsole.log(JSON.stringify(readSysopSnapshot([], { state: %s, run: %s }).login ?? 'null'));" % (
            json.dumps("file://" + PANEL), json.dumps(os.path.dirname(self.state)), json.dumps(os.path.dirname(self.run_))))

    def write(self, name, obj, where=None):
        with open(os.path.join(where or self.run_, name), "w") as f:
            json.dump(obj, f)

    def test_the_login_and_the_session_as_the_page_may_see_them(self):
        none = {"login": {"via": "none", "connect": True}}
        self.assertEqual(self.read(none, up=False), "null", "a service that is down says nothing")
        self.assertEqual(self.read({}), "null", "one that says nothing of its login neither")
        self.assertEqual(self.read(none), {"via": "none", "connect": True})
        self.assertEqual(self.read({"login": {"via": "env", "connect": True}})["via"], "env")
        self.write("login.json", {"env": "X", "token": "secret"}, where=self.state)
        got = self.read(none)
        self.assertEqual(got["via"], "saved", "the file, before the service writes its status again")
        self.assertNotIn("secret", json.dumps(got))
        now = time.time()
        # a runner that died while it waited; a link that is not https is not a link
        self.write("connect.json", {"id": "abc123", "state": "waiting", "url": "javascript:alert(1)", "pid": 2 ** 22 + 7, "updated": now})
        s = self.read(none)["session"]
        self.assertEqual((s["state"], s["error"], "url" in s), ("failed", "failed", False))
        self.write("connect.json", {"id": "abc124", "state": "waiting", "url": URL, "pid": os.getpid(), "updated": now})
        self.assertEqual(self.read(none)["session"]["url"], URL)
        self.write("connect.json", {"id": "abc125", "state": "done", "updated": now - 3600})
        self.assertNotIn("session", self.read(none), "an old end is not shown")

    def test_a_brain_without_a_login_puts_the_panel_on_connect_and_a_failed_goal_offers_it(self):
        from test_sysop_labels import run_node, RUNS
        got = run_node(self, RUNS + r"""
const { actions } = await import('./state.js');
const { sysopPanelState } = await import('./sysop-layout.js');
const opened = [];
actions.openSysopConnect = (o) => opened.push(o || {});
const failed = { id: 'g1', source: 'web', prompt: 'list my tabs', state: 'failed', running: false, error_code: 'brain_login',
  reply: '', started: now - 60000, ended: now - 50000, actions: [], notes: [] };
const panels = [['none', true], ['none', false], ['env', true], ['saved', true]].map(([via, can]) =>
  sysopPanelState({ up: true, login: { via, connect: can } }, true).name);
const draw = (login) => {
  const sysop = { up: true, settings: {}, turns: [failed], login };
  chat.renderSysopFeed(sysop, sysopPanelState(sysop, true));
};
draw({ via: 'none', connect: true });
const words = feed.querySelectorAll('.turn-resend-btn').map((b) => b.textContent);
const note = feed.querySelectorAll('.sysop-down-note').map((n) => n.textContent);
feed.querySelectorAll('.turn-resend-btn')[0].click();
feed.querySelector('.sysop-down-note .sysop-offline-cta').click();
draw({ via: 'env', connect: true });
const withHost = feed.querySelectorAll('.turn-resend-btn').map((b) => b.textContent);
draw({ via: 'saved', connect: true, saved: now - 10 * 60000 });
const afterOld = feed.querySelectorAll('.turn-resend-btn').map((b) => b.textContent);
draw({ via: 'saved', connect: true, saved: now - 1000 });
const savedSince = feed.querySelectorAll('.turn-resend-btn').map((b) => b.textContent);
console.log(JSON.stringify({ panels, words, note, opened, withHost, afterOld, savedSince }));
""")
        self.assertEqual(got["panels"], ["connect", "running", "running", "running"])
        self.assertEqual(got["words"], ["Connect Sysop", "Try again"])
        self.assertEqual(len(got["note"]), 1)
        self.assertIn("Connect Sysop to your account", got["note"][0])
        self.assertEqual(got["opened"], [{"retry": {"prompt": "list my tabs", "session": "default"}},
                                         {"retry": {"prompt": "list my tabs", "session": "default"}}])
        self.assertEqual(got["withHost"], ["Try again"], "a host token is not Connect's to fix")
        self.assertEqual(got["afterOld"], ["Connect Sysop", "Try again"], "it failed with the saved login: that one was refused")
        self.assertEqual(got["savedSince"], ["Try again"], "connected since it failed: only Try again")


if __name__ == "__main__":
    unittest.main()
