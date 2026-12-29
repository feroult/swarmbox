"""The box's language for agents: container/web/herdr/agent-language.mjs (the settings,
GET /api/language) and swarmbox_sysop/language.py (the same settings, read by the sysop at each goal).

Real programs: the modules under node with a mktemp HOME and XDG_CONFIG_HOME, the real HTTP handler on 127.0.0.1 at a random port, and
the sysop's Python. Run with: python3 -W error tests/fast/test_agent_language.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import types
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402
from settings_file import choose  # noqa: E402
import sysop_support  # noqa: E402,F401  (puts the sysop package on sys.path)

from swarmbox_sysop import language, paths, service  # noqa: E402

LANG_MJS = "file://" + os.path.join(ROOT, "container", "web", "herdr", "agent-language.mjs")
ROUTES_MJS = "file://" + os.path.join(ROOT, "container", "web", "herdr", "routes-system.mjs")


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Prompts(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.mkdtemp(prefix="swarmbox-test-lang.")
        self.addCleanup(shutil.rmtree, self.home, True)
        self.env = dict(os.environ, HOME=self.home, XDG_CONFIG_HOME=os.path.join(self.home, "config"))

    def node(self, body):
        script = "import * as L from %s;\n%s" % (json.dumps(LANG_MJS), body)
        r = subprocess.run(["node", "--input-type=module", "-e", script], capture_output=True, text=True, env=self.env, timeout=30)
        self.assertEqual(r.returncode, 0, r.stderr)
        return json.loads(r.stdout)

    def test_the_settings_choose_the_language_the_browser_s_then_the_interface_s_then_the_agents_own(self):
        ask = "const p = L.readLanguagePrefs(); console.log(JSON.stringify([L.resolveAgentLocale(), p.ui]));"
        self.assertEqual(self.node(ask), [None, "auto"])
        for chosen, want in (({"language.seen": "pt-BR"}, "pt-BR"), ({"language.people": "en-US"}, "en-US"),
                                    ({"language.agents": "pt-BR"}, "pt-BR")):
            choose(self.env, chosen)
            got = self.node(ask)
            self.assertEqual(got[0], want, chosen)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class LanguageRoute(unittest.TestCase):
    def test_the_page_hears_what_was_chosen_and_the_box_s_choice_wins_over_the_button_s_browser(self):
        home = tempfile.mkdtemp(prefix="swarmbox-test-lang.")
        self.addCleanup(shutil.rmtree, home, True)
        env = dict(os.environ, HOME=home, XDG_CONFIG_HOME=os.path.join(home, "config"))
        choose(env, {"language.agents": "en-US", "language.seen": "pt-BR"})
        js = r"""
import http from 'node:http';
import { handleSystemRoutes } from %s;
import { resolveAgentLocale } from %s;
import { messageOf } from %s;
const hub = { buildSnapshot: () => ({}), broadcast: () => {}, eventClients: new Set() };
const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://x');
  if (!(await handleSystemRoutes(req, res, url, url.pathname, { hub, hc: { listSnapshot: () => [] } }))) { res.statusCode = 404; res.end(); }
});
await new Promise((ok) => server.listen(0, '127.0.0.1', ok));
const base = `http://127.0.0.1:${server.address().port}/api/language`;
const out = {};
out.first = await (await fetch(base)).json();
out.command = messageOf({ goal: 'g', source: 'ui', label: 'Merge', lang: 'pt-BR' }, resolveAgentLocale()).command;
server.close();
console.log(JSON.stringify(out));
""" % (json.dumps(ROUTES_MJS), json.dumps(LANG_MJS), json.dumps(ROUTES_MJS.replace("routes-system", "routes-bot")))
        r = subprocess.run(["node", "--input-type=module", "-e", js], capture_output=True, text=True, env=env, timeout=30)
        self.assertEqual(r.returncode, 0, r.stderr)
        out = json.loads(r.stdout)
        self.assertEqual({k: out["first"][k] for k in ("ui", "agent", "detected", "resolved")}, {"ui": "auto", "agent": "en-US", "detected": "pt-BR", "resolved": "en-US"})
        self.assertEqual(out["command"], {"label": "Merge", "language": "en-US"}, "the box's choice wins over the browser of the button")


class SysopLanguage(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.mkdtemp(prefix="swarmbox-test-lang.")
        self.addCleanup(shutil.rmtree, self.home, True)
        self.env = {"HOME": self.home, "XDG_CONFIG_HOME": os.path.join(self.home, "config"),
                    "SB_STATE_DIR": os.path.join(self.home, "state"), "SB_RUN_DIR": os.path.join(self.home, "run")}

    def test_the_agents_choice_wins_then_the_interface_s_then_the_language_seen(self):
        self.assertIsNone(language.resolve(self.env))
        for chosen, want in (({"language.seen": "pt-BR"}, "pt-BR"), ({"language.people": "en-US"}, "en-US"), ({"language.agents": "pt-BR"}, "pt-BR")):
            choose(self.env, chosen)
            self.assertEqual(language.resolve(self.env), want)
        for bad in ("{", "[]", '{"values": 3}'):
            with open(language.path(self.env), "w") as f:
                f.write(bad)
            self.assertIsNone(language.resolve(self.env), bad)

    def test_each_goal_starts_with_the_box_s_language(self):
        host = types.SimpleNamespace(paths=paths.Paths(self.env).make())
        self.assertNotIn("[language of this box", service.Service.memory_block(host))
        choose(self.env, {"language.agents": "pt-BR"})
        self.assertIn("[language of this box: Brazilian Portuguese (pt-BR).", service.Service.memory_block(host))


if __name__ == "__main__":
    unittest.main()
