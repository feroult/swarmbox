"""The Web Studio's words in the interface language: web/app/i18n.js (t(), plurals, errorText, data-i18n, the boot that settles the
locale from the box's settings) and the catalogs in web/app/i18n/<ns>.js.

Real programs: the page modules under node, with a stub page (location, fetch, document) where the boot needs one. The catalog checks
read the sources: every locale has the same keys and placeholders, every key the code names exists, and every key is
named somewhere. Run with: python3 -W error tests/fast/test_ui_i18n.py
"""
import json
import os
import re
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "box", "tests", "support"))
import repo_scan  # noqa: E402
from helpers import ROOT, WEB  # noqa: E402

PUBLIC = WEB
I18N_JS = os.path.join(PUBLIC, "app", "i18n.js")
CATALOG_DIR = os.path.join(PUBLIC, "app", "i18n")
LOCALES = ["en-US", "pt-BR"]


def run_node(test, body, timeout=30):
    r = subprocess.run(["node", "--input-type=module", "-e", body], capture_output=True, text=True, timeout=timeout)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout)


def sources():
    """The page's sources, by path: every .js under public/ (but the catalogs and vendor files) and the two HTML pages."""
    out = {}
    for base, dirs, files in os.walk(PUBLIC):
        dirs[:] = [d for d in dirs if d not in ("dist", "vendor", "i18n")]
        for name in files:
            if name.endswith((".js", ".html")):
                p = os.path.join(base, name)
                with open(p, encoding="utf-8") as f:
                    out[os.path.relpath(p, PUBLIC)] = f.read()
    return out


KEY_RE = r"[a-z]+\.[a-z0-9_]+"
USED_RE = re.compile(r"""\btr?\(\s*['"](%s)['"]|data-i18n(?:-[a-z-]+)?=["'](%s)["']|['"](%s)['"]""" % (KEY_RE, KEY_RE, KEY_RE))
# A key built at run time: `ns.prefix_${...}`. It vouches for the keys under its prefix only when the prefix has a word of its own after
# the dot (`palette.kw_`): a bare `palette.${key}` would exempt the whole namespace. A call like that lists the values it can take in a
# `// i18n-keys: a b c` comment (which may go on over the comment lines below it) ending at most three lines above the call or on its
# line, and each prefix + value is a key it names.
DYNAMIC_RE = re.compile(r"`([a-z]+\.[a-z0-9_]*)\$\{")
LIST_RE = re.compile(r"//\s*i18n-keys:(.*)$")


def dynamic_keys(text):
    """The prefixes the dynamic calls of one source vouch for, and the keys its `// i18n-keys:` lists name (prefix + value)."""
    prefixes, listed = set(), set()
    pending = None   # (the values, the last line the list may serve)
    lines = text.split("\n")
    i = 0
    while i < len(lines):
        m = LIST_RE.search(lines[i])
        if m:
            values = m.group(1).split()
            while i + 1 < len(lines) and lines[i + 1].strip().startswith("//") and not LIST_RE.search(lines[i + 1]):
                i += 1
                values += lines[i].strip()[2:].split()
            pending = (values, i + 3)
        if pending and i > pending[1]:
            pending = None
        for prefix in DYNAMIC_RE.findall(lines[i]):
            if pending:
                listed.update(prefix + v for v in pending[0])
                pending = None
            elif not prefix.endswith("."):
                prefixes.add(prefix)
        i += 1
    return prefixes, listed


class DynamicKeys(unittest.TestCase):
    def test_a_bare_prefix_vouches_for_nothing_and_a_list_names_its_keys(self):
        text = "\n".join([
            "t(`palette.${key}`);",                          # bare: no exemption
            "t(`usage.kind_${k}`);",                         # a prefix of its own: exempt
            "// i18n-keys: a b",
            "// c",
            "",
            "t(`ns.${x}`);",                                 # served by the list above
            "t(`ns.${y}`);",                                 # the list is used up
            "// i18n-keys: far",
            "", "", "", "",
            "t(`far.${z}`);",                                # too far below its list
        ])
        self.assertEqual(dynamic_keys(text), ({"usage.kind_"}, {"ns.a", "ns.b", "ns.c"}))


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Catalogs(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        r = subprocess.run(["node", "--input-type=module", "-e",
                            "import C from %s; console.log(JSON.stringify(C));" % json.dumps("file://" + os.path.join(CATALOG_DIR, "index.js"))],
                           capture_output=True, text=True, timeout=30)
        if r.returncode:
            raise AssertionError(r.stderr)
        cls.catalogs = json.loads(r.stdout)

    def test_every_catalog_file_is_listed(self):
        files = sorted(n[:-3] for n in os.listdir(CATALOG_DIR) if n.endswith(".js") and n != "index.js")
        self.assertEqual(sorted(self.catalogs), files)

    def test_every_locale_has_every_key_with_the_same_placeholders_and_plural_forms(self):
        holes = lambda s: sorted(set(re.findall(r"\{(\w+)\}", s)))  # noqa: E731
        for ns, tables in self.catalogs.items():
            self.assertEqual(sorted(tables), LOCALES, ns)
            en = tables["en-US"]
            for loc in LOCALES:
                self.assertEqual(sorted(tables[loc]), sorted(en), "%s %s: keys differ from en-US" % (ns, loc))
                for key, value in tables[loc].items():
                    where = "%s.%s (%s)" % (ns, key, loc)
                    ref = en[key]
                    if isinstance(ref, dict):
                        # Each language has the plural forms it needs (pt-BR says "0 arquivo" without a `zero`); every form names
                        # only placeholders of `other`, which has the same ones in every language (a `zero` may leave {n} out).
                        self.assertIsInstance(value, dict, where)
                        self.assertIn("other", value, where)
                        self.assertLessEqual(set(value), {"zero", "one", "two", "few", "many", "other"}, where)
                        self.assertEqual(holes(value["other"]), holes(ref["other"]), where)
                        for form, text in value.items():
                            self.assertLessEqual(set(holes(text)), set(holes(ref["other"])), "%s %s" % (where, form))
                    else:
                        self.assertIsInstance(value, str, where)
                        self.assertTrue(value.strip(), where + " is empty")
                        self.assertEqual(holes(value), holes(ref), where)

    def test_pt_br_follows_the_glossary(self):
        # The glossary at the top of i18n/index.js: "a box" (feminine) everywhere, and English jargon that pt-BR has words for stays
        # out, except inside `code`, {placeholders} and <placeholders>.
        masculine = re.compile(r"\b(?:o|do|no|pelo|ao|um|este|neste|deste|esse|nesse|desse)\s+box\b", re.I)
        english = re.compile(r"\b(?:rebuild\w*|buildar|buildando|buildada|scrollback|gateway|runtime|launcher|toast|popover|buffer|"
                             r"daemon|offline|online|dirty|failed|loading|mergead[oa]s?|commitad[oa]s?|commitar|the|and)\b", re.I)
        bad = []
        for ns, tables in self.catalogs.items():
            for key, value in tables["pt-BR"].items():
                for text in (value.values() if isinstance(value, dict) else [value]):
                    prose = re.sub(r"`[^`]*`|\{\w+\}|<[^>]*>", " ", text)
                    if masculine.search(prose) or english.search(prose):
                        bad.append("%s.%s: %s" % (ns, key, text))
        self.assertEqual(bad, [])

    def test_every_key_the_page_names_exists_and_every_key_is_named(self):
        known = {"%s.%s" % (ns, k) for ns, tables in self.catalogs.items() for k in tables["en-US"]}
        used, prefixes, missing = set(), set(), []
        for path, text in sources().items():
            # i18n.js names no literal keys, but its errorText reads `errors.${code}`: its list names every errors key
            found, listed = dynamic_keys(text)
            prefixes.update(p for p in found if p.split(".")[0] in self.catalogs)
            missing.extend("%s: %s (i18n-keys)" % (path, k) for k in sorted(listed - known))
            used.update(listed)
            if path == os.path.join("app", "i18n.js"):
                continue
            for m in USED_RE.finditer(text):
                key = m.group(1) or m.group(2)
                if key:
                    if key not in known:
                        missing.append("%s: %s" % (path, key))
                    used.add(key)
                elif m.group(3) in known:
                    used.add(m.group(3))
        self.assertEqual(missing, [], "keys the page names that no catalog has")
        unused = sorted(k for k in known - used if not any(k.startswith(p) for p in prefixes))
        self.assertEqual(unused, [], "catalog keys no source names")


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Words(unittest.TestCase):
    def test_t_translates_falls_back_and_chooses_plural_forms(self):
        out = run_node(self, """
import * as I from %s;
const C = (await import(%s)).default;
C.common['en-US'].__probe = { one: '{n} file', other: '{n} files' };
C.common['pt-BR'].__probe = { zero: 'nenhum arquivo', one: '{n} arquivo', other: '{n} arquivos' };
C.common['pt-BR'].__probe2 = { one: '{n} aba', other: '{n} abas' };
C.common['en-US'].__only_en = 'Only {what}';
const out = { start: I.locale() };
const words = () => [0, 1, 2].map((n) => I.t('common.__probe', { n }));
out.en = words();
I.setLocale('pt-BR');
out.pt = words();
out.ptZero = I.t('common.__probe2', { n: 0 });
out.rel = [I.relativeTime(1000 - 8, 1000 * 1000), I.relativeTime(1000 - 3 * 86400, 1000 * 1000)];
out.fallback = I.t('common.__only_en', { what: 'English' });
out.missing = I.t('common.__nope');
out.hole = I.t('common.__only_en');
out.err = [I.errorText({ error: 'zz_unknown', message: 'raw' }, 'fb'), I.errorText({}, 'fb'), I.errorText(null, 'fb')];
C.errors['pt-BR'].__probe = 'Conflitos ({detail}): resolva.';
out.detail = [I.errorText({ error: '__probe', message: 'merge conflict with main in: a.js, b.js' }), I.errorText({ error: '__probe' })];
I.setLocale('fr-FR');
out.unsupported = I.locale();
out.resolve = [I.resolveUiLocale('auto', ['es', 'pt-PT']), I.resolveUiLocale('auto', ['es']), I.resolveUiLocale('en-US', ['pt-BR'])];
console.log(JSON.stringify(out));
""" % (json.dumps("file://" + I18N_JS), json.dumps("file://" + os.path.join(CATALOG_DIR, "index.js"))))
        self.assertEqual(out["start"], "en-US", "off a page the words stay English")
        self.assertEqual(out["en"], ["0 files", "1 file", "2 files"])
        self.assertEqual(out["pt"], ["nenhum arquivo", "1 arquivo", "2 arquivos"])
        self.assertEqual(out["rel"], ["há 8 segundos", "há 3 dias"], "git's English '8 seconds ago' in the page's language")
        self.assertEqual(out["ptZero"], "0 abas", "zero without its own form takes `other`, not CLDR's Portuguese `one`")
        self.assertEqual(out["fallback"], "Only English")
        self.assertEqual(out["missing"], "common.__nope")
        self.assertEqual(out["hole"], "Only {what}")
        self.assertEqual(out["err"], ["raw", "fb", "fb"])
        self.assertEqual(out["detail"], ["Conflitos (a.js, b.js): resolva.", "Conflitos: resolva."], "a translation keeps the server's detail")
        self.assertEqual(out["unsupported"], "en-US")
        self.assertEqual(out["resolve"], ["pt-BR", "en-US", "en-US"])

    CASES = {
        "chosen": ({"ui": "pt-BR", "agent": "auto", "detected": "en-US", "resolved": "pt-BR", "supported": LOCALES}, ["en-US"], None),
        "auto_pt": ({"ui": "auto", "agent": "auto", "detected": "en-US", "resolved": "en-US", "supported": LOCALES}, ["pt-PT", "en"], None),
        "auto_es": ({"ui": "auto", "agent": "auto", "detected": "en-US", "resolved": "en-US", "supported": LOCALES}, ["es-ES"], None),
        "offline_cached": (None, ["pt-BR"], "en-US"),
        "offline": (None, ["pt-BR"], None),
    }

    def boot(self, name):
        """i18n.js loaded on a stub page (a fresh module per case): the box's settings answers the case's snapshot (None: the call
        fails), the browser says its languages, and localStorage holds this browser's last choice. One node for every case."""
        if not hasattr(Words, "_boots"):
            Words._boots = run_node(self, """
const cases = %s;
const out = {};
for (const [name, [server, languages, cache]] of Object.entries(cases)) {
  const nodes = [
    { dataset: { i18n: 'settings.language_group' }, attrs: {}, textContent: 'Language', setAttribute(k, v) { this.attrs[k] = v; } },
    { dataset: { i18nTitle: 'settings.language_ui_title' }, attrs: {}, textContent: '', setAttribute(k, v) { this.attrs[k] = v; } },
  ];
  const store = new Map(cache === null ? [] : [['swarmbox.ui-language', cache]]);
  globalThis.localStorage = { getItem: (k) => (store.has(k) ? store.get(k) : null), setItem: (k, v) => store.set(k, v) };
  globalThis.location = { protocol: 'http:' };
  Object.defineProperty(globalThis, 'navigator', { value: { languages }, configurable: true });
  globalThis.document = { documentElement: { lang: 'en' }, querySelectorAll: () => nodes };
  globalThis.fetch = async (url) => {
    if (url !== '/box/v1/settings' || !server) throw new Error('offline');
    return { ok: true, json: async () => ({ state: { items: [{ id: 'language.people', value: server.ui }, { id: 'language.agents', value: server.agent }, { id: 'language.seen', value: server.detected }] } }) };
  };
  const I = await import(%s + '?case=' + name);
  out[name] = { locale: I.locale(), lang: document.documentElement.lang, text: nodes[0].textContent, title: nodes[1].attrs.title,
    cache: store.get('swarmbox.ui-language') || null, boot: I.bootLanguage };
}
console.log(JSON.stringify(out));
""" % (json.dumps(self.CASES), json.dumps("file://" + I18N_JS)))
        return Words._boots[name]

    def test_the_page_settles_its_language_before_the_first_render(self):
        out = self.boot("chosen")
        self.assertEqual((out["locale"], out["lang"]), ("pt-BR", "pt-BR"), "the box's choice wins over the browser")
        self.assertEqual(out["text"], "Idioma")
        self.assertEqual(out["title"], "Interface")
        self.assertEqual(out["cache"], "pt-BR")
        self.assertEqual(out["boot"], {k: v for k, v in self.CASES["chosen"][0].items() if k != "supported"})

    def test_auto_shows_each_browser_its_own_language(self):
        self.assertEqual(self.boot("auto_pt")["locale"], "pt-BR")
        self.assertEqual(self.boot("auto_es")["locale"], "en-US")

    def test_without_the_server_the_last_choice_of_this_browser_holds(self):
        out = self.boot("offline_cached")
        self.assertEqual((out["locale"], out["boot"]), ("en-US", None))
        self.assertEqual(self.boot("offline")["locale"], "pt-BR")


SERVER_DIR = os.path.join(ROOT, "container", "gateway")


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class ServerErrors(unittest.TestCase):
    def test_every_error_code_the_server_and_the_core_send_has_words_or_a_reason(self):
        sent = set()
        for name in os.listdir(SERVER_DIR):
            if name.endswith(".mjs"):
                with open(os.path.join(SERVER_DIR, name), encoding="utf-8") as f:
                    sent.update(re.findall(r"\berror:\s*'([a-z_]+)'", f.read()))
        chat = os.path.join(ROOT, "container", "chat")
        for name in os.listdir(chat):
            with open(os.path.join(chat, name), encoding="utf-8") as f:
                sent.update(re.findall(r"new ChatError\((?:[^,']*\? )?'([a-z_]+)'", f.read()))
        core = os.path.join(ROOT, "container", "core")
        for path in [os.path.join(core, n) for n in ("jobs.mjs", "settings.mjs")] + [os.path.join(core, "groups", n) for n in os.listdir(os.path.join(core, "groups"))]:
            with open(path, encoding="utf-8") as f:
                text = f.read()
            sent.update(re.findall(r"(?:\brefuse\(\d+, |new Refusal\(|problem: \{ code: )'([a-z_]+)'", text))
            sent.update(re.findall(r"'([a-z]+(?:_[a-z]+)*_(?:failed|unavailable))'", text))
        out = run_node(self, "import C, { UNWORDED } from %s; console.log(JSON.stringify({ C, U: UNWORDED }));"
                       % json.dumps("file://" + os.path.join(CATALOG_DIR, "errors.js")))
        worded = set(out["C"]["en-US"])
        self.assertEqual(sorted(sent - worded - set(out["U"])), [], "error codes with no words in errors.js (nor a reason in UNWORDED)")
        self.assertEqual(sorted(set(out["U"]) & worded), [], "a code both worded and unworded")
        said = set()
        files = dict(repo_scan.texts(), **repo_scan.web_texts())
        for path, text in files.items():
            if path.startswith(("container/", "web/")) and path.endswith((".mjs", ".js", ".py", ".sh")) and not path.endswith(("i18n/errors.js", "app/i18n.js")):
                said.update(re.findall(r"[a-z0-9_]+", text))
        self.assertEqual(sorted((worded | set(out["U"])) - said), [], "words in errors.js for a code nothing sends")


# Words for people written straight into the page instead of through t(): a literal that starts like English prose, given to a property
# or call that shows it. Names and keys are not words to translate; a line may say why it is an exception with an `i18n-ok` comment
# (text typed to an agent follows the agents' language, not the interface's).
SHOWN_JS_RE = re.compile(
    r"""(?:\b(?:text|title|placeholder|label|desc|tip|hint|sub|ariaLabel|'aria-label')\s*:\s*"""
    r"""|\.(?:textContent|innerText|title|placeholder)\s*=\s*"""
    r"""|setAttribute\(\s*'(?:title|aria-label|placeholder)'\s*,\s*"""
    r"""|\b(?:showTermToast|confirm|alert)\(\s*)"""
    r"""([`'"])([A-Z][a-z]{2,}[^`'"]*)\1""")
SHOWN_HTML_TEXT_RE = re.compile(r"<(\w+)([^>]*)>([^<]*[A-Za-z]{3,}[^<]*)<")
SHOWN_HTML_ATTR_RE = re.compile(r'\b(title|placeholder|aria-label)="([A-Z][^"]*)"')
NAMES = re.compile(r"^(?:SwarmBox|SWARMBOX|Sysop|SYSOP|GitHub|JetBrains Mono|Catppuccin|Purple Glow|Tokyo Night|Nord|Rosé Pine|Esc|Tab|Enter|Shell|Alt\+\w)\b")


class NoLiteralWords(unittest.TestCase):
    def test_the_page_shows_no_words_outside_the_catalogs(self):
        found = []
        for path, text in sources().items():
            if path in (os.path.join("app", "i18n.js"), "chat-catalog.js"):   # the catalogue's samples are what people and agents write
                continue
            for n, line in enumerate(text.splitlines(), 1):
                if "i18n-ok" in line:
                    continue
                if path.endswith(".js"):
                    hits = [m.group(2) for m in SHOWN_JS_RE.finditer(line)]
                else:
                    hits = [m.group(2) for m in SHOWN_HTML_ATTR_RE.finditer(line) if "data-i18n-%s" % m.group(1) not in line]
                    hits += [m.group(3).strip() for m in SHOWN_HTML_TEXT_RE.finditer(line)
                             if m.group(1) not in ("script", "style", "title") and "data-i18n=" not in m.group(2)]
                found += ["%s:%d: %s" % (path, n, h) for h in hits if not NAMES.match(h)]
        self.assertEqual(found, [], "words for people outside web/app/i18n/ (use t('ns.key') or data-i18n)")


if __name__ == "__main__":
    unittest.main()
