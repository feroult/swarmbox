"""The box's language for agents: container/web/herdr/agent-language.mjs (the setting, the prompts of the Studio's buttons in en-US and
pt-BR, PATCH /api/language) and swarmbox_sysop/language.py (the same setting, read by the sysop at each goal).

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

    def test_each_prompt_says_swarmbox_sent_it_and_ends_with_the_conventions_and_the_reply_language(self):
        cat = self.node("console.log(JSON.stringify(L.promptCatalog()));")
        for loc in ("en-US", "pt-BR"):
            tail = "%s %s" % (cat[loc]["conventions"], cat[loc]["reply"])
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

    def test_the_setting_chooses_the_default_language_of_the_prompts(self):
        out = self.node(
            "const before = L.buildCommitPrompt('main');\n"
            "L.writeLanguagePrefs({ detected: ['es-ES', 'pt-PT', 'en'] });\n"
            "const detected = L.buildCommitPrompt('main');\n"
            "const snap1 = L.languageSnapshot();\n"
            "L.writeLanguagePrefs({ agent: 'en-US' });\n"
            "const chosen = L.buildCommitPrompt('main');\n"
            "let refused = '';\n"
            "try { L.writeLanguagePrefs({ agent: 'fr-FR' }); } catch (e) { refused = e.message; }\n"
            "console.log(JSON.stringify({ before, detected, snap1, chosen, refused, after: L.readLanguagePrefs() }));\n")
        self.assertIn("conversation's current language", out["before"])
        self.assertIn("português", out["detected"])
        self.assertEqual(out["snap1"], {"ui": "auto", "agent": "auto", "detected": "pt-BR", "resolved": "pt-BR", "supported": ["en-US", "pt-BR"]})
        self.assertIn("otherwise, reply in English.", out["chosen"])
        self.assertTrue(out["refused"])
        self.assertEqual(out["after"], {"ui": "auto", "agent": "en-US", "detected": "pt-BR"})
        path = os.path.join(self.home, "config", "swarmbox", "language.json")
        self.assertEqual(oct(os.stat(path).st_mode & 0o777), "0o600")

    def test_agents_follow_the_interface_until_they_have_their_own_choice(self):
        out = self.node(
            "L.writeLanguagePrefs({ detected: ['en-US'] });\n"
            "const r = () => L.resolveAgentLocale();\n"
            "const browser = r();\n"
            "L.writeLanguagePrefs({ ui: 'pt-BR' });\n"
            "const ui = r();\n"
            "L.writeLanguagePrefs({ agent: 'en-US' });\n"
            "const own = r();\n"
            "let refused = '';\n"
            "try { L.writeLanguagePrefs({ ui: 'fr-FR' }); } catch (e) { refused = e.message; }\n"
            "console.log(JSON.stringify({ browser, ui, own, refused, after: L.readLanguagePrefs() }));\n")
        self.assertEqual((out["browser"], out["ui"], out["own"]), ("en-US", "pt-BR", "en-US"))
        self.assertIn("ui must be one of", out["refused"])
        self.assertEqual(out["after"], {"ui": "pt-BR", "agent": "en-US", "detected": "en-US"})


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class LanguageRoute(unittest.TestCase):
    def test_the_page_reports_its_browser_and_the_user_chooses(self):
        home = tempfile.mkdtemp(prefix="swarmbox-test-lang.")
        self.addCleanup(shutil.rmtree, home, True)
        env = dict(os.environ, HOME=home, XDG_CONFIG_HOME=os.path.join(home, "config"))
        js = r"""
import http from 'node:http';
import { handleSystemRoutes, formatSysopGoalPayload } from %s;
import { resolveAgentLocale } from %s;
const hub = { buildSnapshot: () => ({}), broadcast: () => {}, eventClients: new Set() };
const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://x');
  if (!(await handleSystemRoutes(req, res, url, url.pathname, { hub, hc: { listSnapshot: () => [] } }))) { res.statusCode = 404; res.end(); }
});
await new Promise((ok) => server.listen(0, '127.0.0.1', ok));
const base = `http://127.0.0.1:${server.address().port}/api/language`;
const patch = async (b) => { const r = await fetch(base, { method: 'PATCH', body: JSON.stringify(b), headers: { 'Content-Type': 'application/json' } }); return [r.status, await r.json()]; };
const out = {};
out.first = await (await fetch(base)).json();
out.reported = await patch({ detected: ['pt-BR', 'en-US'] });
out.ui = await patch({ ui: 'en-US' });
out.chosen = await patch({ agent: 'en-US' });
out.bad = (await patch({ agent: 'xx' }))[0];
out.header = formatSysopGoalPayload({ goal: 'g', source: 'ui', label: 'Merge', lang: 'pt-BR' }, resolveAgentLocale()).text.split('\n')[0];
server.close();
console.log(JSON.stringify(out));
""" % (json.dumps(ROUTES_MJS), json.dumps(LANG_MJS))
        r = subprocess.run(["node", "--input-type=module", "-e", js], capture_output=True, text=True, env=env, timeout=30)
        self.assertEqual(r.returncode, 0, r.stderr)
        out = json.loads(r.stdout)
        self.assertEqual((out["first"]["agent"], out["first"]["resolved"]), ("auto", None))
        self.assertEqual(out["reported"][0], 200)
        self.assertEqual(out["reported"][1]["resolved"], "pt-BR")
        self.assertEqual((out["ui"][1]["ui"], out["ui"][1]["agent"], out["ui"][1]["resolved"]), ("en-US", "auto", "en-US"))
        self.assertEqual((out["chosen"][1]["agent"], out["chosen"][1]["resolved"]), ("en-US", "en-US"))
        self.assertEqual(out["bad"], 400)
        self.assertEqual(out["header"], "[ui-action lang=en-US: Merge]", "the box's choice wins over the browser of the button")


class SysopLanguage(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.mkdtemp(prefix="swarmbox-test-lang.")
        self.addCleanup(shutil.rmtree, self.home, True)
        self.env = {"HOME": self.home, "XDG_CONFIG_HOME": os.path.join(self.home, "config"),
                    "SB_STATE_DIR": os.path.join(self.home, "state"), "SB_RUN_DIR": os.path.join(self.home, "run")}

    def put(self, text):
        p = language.path(self.env)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "w", encoding="utf-8") as f:
            f.write(text)

    def test_the_choice_wins_over_the_detected_language(self):
        self.assertIsNone(language.resolve(self.env))
        self.put(json.dumps({"agent": "auto", "detected": "pt-BR"}))
        self.assertEqual(language.resolve(self.env), "pt-BR")
        self.put(json.dumps({"agent": "en-US", "detected": "pt-BR"}))
        self.assertEqual(language.resolve(self.env), "en-US")
        self.put(json.dumps({"ui": "en-US", "agent": "auto", "detected": "pt-BR"}))
        self.assertEqual(language.resolve(self.env), "en-US", "auto agents speak the interface's chosen language")
        for bad in ("{", "[]", json.dumps({"agent": "fr-FR", "detected": "pt-BR"})):
            self.put(bad)
            self.assertIsNone(language.resolve(self.env), bad)

    def test_each_goal_starts_with_the_box_s_language(self):
        host = types.SimpleNamespace(paths=paths.Paths(self.env).make())
        self.assertNotIn("[language of this box", service.Service.memory_block(host))
        self.put(json.dumps({"agent": "pt-BR", "detected": None}))
        self.assertIn("[language of this box: Brazilian Portuguese (pt-BR).", service.Service.memory_block(host))


if __name__ == "__main__":
    unittest.main()
