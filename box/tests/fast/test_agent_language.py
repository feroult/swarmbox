"""The box's language for agents: container/web/herdr/agent-language.mjs (the setting, the prompts of the Studio's buttons in en-US and
pt-BR, GET /api/language) and swarmbox_sysop/language.py (the same settings, read by the sysop at each goal).

Real programs: the modules under node with a mktemp HOME and XDG_CONFIG_HOME, the real HTTP handler on 127.0.0.1 at a random port, and
the sysop's Python. Run with: python3 -W error tests/fast/test_agent_language.py
"""
import json
import os
import re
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

    def prompts(self, locale_js):
        return self.node(
            "const loc = %s;\n"
            "console.log(JSON.stringify({\n"
            "  commitMain: L.buildCommitPrompt('main', loc),\n"
            "  commitWt: L.buildCommitPrompt('worktree', loc),\n"
            "  resolve: L.buildResolveConflictPrompt('develop', loc),\n"
            "  verifyPush: L.buildVerifyHandoffPrompt({ mergedBranches: ['sb/wt-1'], base: 'develop', push: true }, 'npm test', loc),\n"
            "  verifyLocal: L.buildVerifyHandoffPrompt({ push: false, files: Array.from({ length: 10 }, (_, i) => 'f' + i) }, '', loc),\n"
            "  fixPushHook: L.buildFixPushPrompt({ branch: 'develop', reason: 'tests failed', hook: '.githooks/pre-push' }, loc),\n"
            "  fixPush: L.buildFixPushPrompt({ branch: 'develop', reason: 'rejected' }, loc),\n"
            "}));\n" % locale_js)

    def test_every_locale_has_every_key_with_the_same_placeholders(self):
        cat = self.node("console.log(JSON.stringify(L.promptCatalog()));")
        self.assertEqual(sorted(cat), ["en-US", "pt-BR"])
        holes = lambda s: sorted(set(re.findall(r"\{(\w+)\}", s)))  # noqa: E731
        for loc, table in cat.items():
            self.assertEqual(sorted(table), sorted(cat["en-US"]), loc)
            for key, text in table.items():
                self.assertEqual(holes(text), holes(cat["en-US"][key]), "%s %s" % (loc, key))

    def test_each_prompt_says_swarmbox_sent_it_and_ends_with_the_reply_language(self):
        cat = self.node("console.log(JSON.stringify(L.promptCatalog()));")
        for loc in ("en-US", "pt-BR"):
            tail = cat[loc]["reply"]
            for key, text in self.prompts(json.dumps(loc)).items():
                self.assertTrue(text.startswith(cat[loc]["origin"] + " "), "%s %s: %s" % (loc, key, text))
                self.assertTrue(text.endswith(tail), "%s %s: %s" % (loc, key, text))
                self.assertNotIn("{", text.replace("`", ""), "%s %s: a placeholder left" % (loc, key))

    def test_a_portuguese_box_types_portuguese_prompts(self):
        en, pt = self.prompts("'en-US'"), self.prompts("'pt-BR'")
        for key in en:
            self.assertNotEqual(en[key], pt[key], key)
        self.assertIn("git merge develop", pt["resolve"])
        self.assertIn("`npm test`", pt["verifyPush"])
        self.assertIn("sb/wt-1", pt["verifyPush"])
        self.assertIn("(+2 outros)", pt["verifyLocal"])

    def test_an_unknown_language_keeps_the_conversation_s_language(self):
        out = self.prompts("null")
        for key, text in out.items():
            self.assertTrue(text.endswith("Respond in the conversation's current language."), key)

    def test_the_settings_choose_the_language_the_browser_s_then_the_interface_s_then_the_agents_own(self):
        ask = "const p = L.readLanguagePrefs(); console.log(JSON.stringify([L.resolveAgentLocale(), L.buildCommitPrompt('main'), p.ui]));"
        self.assertEqual(self.node(ask)[0::2], [None, "auto"])
        for chosen, want, words in (({"language.seen": "pt-BR"}, "pt-BR", "português"), ({"language.people": "en-US"}, "en-US", "otherwise, reply in English."),
                                    ({"language.agents": "pt-BR"}, "pt-BR", "português")):
            choose(self.env, chosen)
            got = self.node(ask)
            self.assertEqual(got[0], want, chosen)
            self.assertIn(words, got[1])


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
