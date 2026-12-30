"""The Web Studio's keyboard shortcuts: the one table of web/app/shortcuts.js that matches the Alt keys (app.js), draws the cheat
sheet of Settings › System and the status hint, and fills the {keys_<id>} placeholders of the catalogs, printed per platform.

Real programs: the page modules under node, with no page. Run with: python3 -W error tests/fast/test_shortcuts.py
"""
import json
import os
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "box", "tests", "support"))
from helpers import WEB  # noqa: E402
from _node_runner import run_node_script  # noqa: E402

APP = os.path.join(WEB, "app")


def run_node(test, body):
    r = run_node_script(body, cwd=APP, timeout=30)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Shortcuts(unittest.TestCase):
    def test_every_alt_key_maps_to_its_action_and_every_action_is_in_a_cheat_sheet_group(self):
        got = run_node(self, r"""
import { SHORTCUTS, SHORTCUT_GROUPS, matchShortcut } from './shortcuts.js';
const ev = (code, key, extra = {}) => matchShortcut({ altKey: true, code, key, ...extra });
const out = {
  keys: {
    tab3: ev('Digit3', '3'), pad9: ev('Numpad9', '9'), tabByKey: ev('', '2'),
    shell: ev('KeyN', 'n'), agent: ev('KeyA', 'a'), rename: ev('KeyR', 'r'), sidebar: ev('KeyB', 'b'),
    sysop: ev('KeyS', 's'), sysopFocus: ev('KeyS', 'S', { shiftKey: true }), shellShift: ev('KeyN', 'N', { shiftKey: true }),
    goal: ev('KeyG', 'g'), theme: ev('KeyT', 't'), palette: ev('KeyK', 'k'), settings: ev('Comma', ','),
    usage: ev('KeyU', 'u'), previews: ev('KeyP', 'p'), macLayout: ev('KeyU', '¨'),
    larger: ev('Equal', '='), plus: ev('', '+'), smaller: ev('Minus', '-'), reset: ev('Digit0', '0'),
    none: ev('KeyZ', 'z'), ctrl: ev('KeyN', 'n', { ctrlKey: true }), meta: ev('KeyN', 'n', { metaKey: true }),
  },
  groups: SHORTCUT_GROUPS.map(([g]) => g),
  table: SHORTCUTS.map((s) => ({ id: s.id, group: s.group, results: s.match.map((m) => m.result) })),
};
console.log(JSON.stringify(out));
""")
        k = got["keys"]
        self.assertEqual([k["tab3"], k["pad9"], k["tabByKey"]], [{"action": "tab", "idx": 2}, {"action": "tab", "idx": 8}, {"action": "tab", "idx": 1}])
        self.assertEqual(k["sysop"], {"action": "sysop"})
        self.assertEqual(k["sysopFocus"], {"action": "sysop-focus"}, "Alt+Shift+S is not taken by Alt+S")
        self.assertEqual(k["shellShift"], {"action": "new-shell"}, "Shift does not change the other keys")
        self.assertEqual([k["usage"], k["previews"], k["macLayout"]], [{"action": "panel", "name": "usage"}, {"action": "panel", "name": "previews"},
                                                                        {"action": "panel", "name": "usage"}])
        self.assertEqual([k["larger"], k["plus"], k["smaller"], k["reset"]],
                         [{"action": "font", "delta": d} for d in (1, 1, -1, 0)])
        self.assertEqual([k["none"], k["ctrl"], k["meta"]], [None, None, None])
        actions = {"shell": "new-shell", "agent": "new-agent", "rename": "rename", "sidebar": "sidebar", "goal": "goal", "theme": "theme",
                   "palette": "palette", "settings": "settings"}
        self.assertEqual({name: k[name] for name in actions}, {name: {"action": a} for name, a in actions.items()})
        # every action the keys give has its row in the table, and every row is in a group of the cheat sheet
        rows = {json.dumps(r, sort_keys=True): s["id"] for s in got["table"] for r in s["results"]}
        for name, sc in k.items():
            if sc and sc["action"] != "tab":
                self.assertIn(json.dumps(sc, sort_keys=True), rows, name)
        self.assertIn("tab", [s["id"] for s in got["table"]])
        self.assertEqual(sorted({s["group"] for s in got["table"]}), sorted(got["groups"]))

    def test_keys_read_with_mac_symbols_on_a_mac_and_alt_ctrl_elsewhere_in_every_placeholder(self):
        got = run_node(self, r"""
import { formatShortcut, isMacPlatform, shortcutVars } from './shortcuts.js';
import { t } from './i18n.js';
import C from './i18n/index.js';
const vars = shortcutVars();
const holes = new Set();
for (const tables of Object.values(C)) for (const table of Object.values(tables)) for (const v of Object.values(table)) {
  for (const s of typeof v === 'string' ? [v] : Object.values(v)) for (const m of s.matchAll(/\{(keys_\w+)\}/g)) holes.add(m[1]);
}
console.log(JSON.stringify({
  mac: [formatShortcut('palette', true), formatShortcut('usage', true), formatShortcut('sysop_focus', true), formatShortcut('tab', true)],
  other: [formatShortcut('palette', false), formatShortcut('usage', false), formatShortcut('sysop_focus', false), formatShortcut('tab', false)],
  platforms: [isMacPlatform({ platform: 'MacIntel' }), isMacPlatform({ userAgentData: { platform: 'macOS' }, platform: '' }),
              isMacPlatform({ platform: 'iPad' }), isMacPlatform({ platform: 'Linux x86_64' }), isMacPlatform({ platform: 'Win32' })],
  title: t('page.collapse_sidebar_title'), sidebar: formatShortcut('sidebar'),
  unknown: [...holes].filter((h) => !(h in vars)),
}));
""")
        self.assertEqual(got["mac"], ["⌘K · ⌥K", "⌥U", "⌥⇧S", "⌥1..9"])
        self.assertEqual(got["other"], ["Ctrl+K · Alt+K", "Alt+U", "Alt+Shift+S", "Alt+1..9"])
        self.assertEqual(got["platforms"], [True, True, True, False, False])
        self.assertEqual(got["title"], "Collapse sidebar (%s)" % got["sidebar"], "t() fills the keys of the platform")
        self.assertEqual(got["unknown"], [], "a {keys_...} placeholder of a catalog that no shortcut fills")

    def test_in_a_terminal_alt_b_and_alt_f_reach_the_shell_and_alt_b_is_the_sidebar_elsewhere(self):
        got = run_node(self, r"""
import { matchShortcut } from './shortcuts.js';
const box = (cls) => ({ classList: { contains: (c) => c === cls } });
const term = box('xterm-helper-textarea');
const ev = (code, key, target) => matchShortcut({ altKey: true, code, key, target });
console.log(JSON.stringify({
  inTerminal: [ev('KeyB', 'b', term), ev('KeyF', 'f', term)],
  studioStillTakes: ev('KeyN', 'n', term),
  elsewhere: ev('KeyB', 'b', box('agent-card')),
}));
""")
        self.assertEqual(got["inTerminal"], [None, None], "the Studio does not consume the shell's word keys")
        self.assertEqual(got["studioStillTakes"], {"action": "new-shell"})
        self.assertEqual(got["elsewhere"], {"action": "sidebar"})

    def test_every_row_and_group_of_the_cheat_sheet_has_words_in_both_languages_and_mac_keys(self):
        got = run_node(self, r"""
import { SHORTCUTS, SHORTCUT_GROUPS, formatShortcut } from './shortcuts.js';
import C from './i18n/index.js';
const has = (loc, key) => { const [ns, k] = key.split('.'); return Boolean(C[ns] && C[ns][loc] && C[ns][loc][k]); };
const keys = [...SHORTCUTS.map((s) => s.label), ...SHORTCUT_GROUPS.map(([, k]) => k)];
console.log(JSON.stringify({
  missing: ['en-US', 'pt-BR'].flatMap((loc) => keys.filter((k) => !has(loc, k)).map((k) => `${loc} ${k}`)),
  mac: ['copy', 'paste_image', 'row_close', 'goal_escape'].map((id) => formatShortcut(id, true)),
  other: ['copy', 'paste_image', 'row_close', 'goal_escape'].map((id) => formatShortcut(id, false)),
}));
""")
        self.assertEqual(got["missing"], [])
        self.assertEqual(got["mac"], ["⌘C · ⌘⇧C", "⌘⇧V", "⌦", "⎋"])
        self.assertEqual(got["other"], ["Ctrl+C · Ctrl+Shift+C", "Ctrl+Shift+V", "Delete", "Esc"])


if __name__ == "__main__":
    unittest.main()
