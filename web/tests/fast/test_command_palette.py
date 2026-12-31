"""The Web Studio's command palette (Ctrl/Cmd+K): the fuzzy search of web/app/palette-match.js, and the commands, the key and the
Park of web/app/palette.js over a state the test sets.

Real programs: the page modules under node, with no page (the palette's box is not drawn) and a fake fetch that records the calls.
Run with: python3 -W error tests/fast/test_command_palette.py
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


# Two tabs (an agent in a worktree of shop-api, the active one, and a shell), a parked session, one whose folder is gone.
STATE = r"""
import { state } from './state.js';
state.terminals = [
  { address: 't1', name: 'shop-api', cwd: '/home/agent/shop-api', repo: { root: '/home/agent/shop-api', name: 'shop-api' },
    labels: { 'swarmbox.worktree': '/w/shop-api-x', 'swarmbox.branch': 'sb/wt-x', 'swarmbox.base': 'main' } },
  { address: 't2', name: 'shell-2', cwd: '/home/agent/notes', labels: {} },
];
state.activeId = 't1';
state.parked = [
  { id: 'ses_2', title: 'docs-site', agent: 'shell', cwd: '/home/agent/docs-site' },
  { id: 'ses_3', missing_cwd: true, title: 'gone', cwd: '/home/agent/gone' },
];
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class FuzzySearch(unittest.TestCase):
    def test_a_subsequence_matches_and_word_starts_win(self):
        got = run_node(self, r"""
import { fuzzyMatch } from './palette-match.js';
console.log(JSON.stringify({
  nwt: fuzzyMatch('nwt', 'New worktree agent'),
  miss: fuzzyMatch('xyz', 'New worktree agent'),
  order: fuzzyMatch('tw', 'New worktree'),
  start: fuzzyMatch('wo', 'New worktree').score > fuzzyMatch('wo', 'Nwo shell').score,
}));
""")
        self.assertEqual(got["nwt"]["indices"], [0, 4, 8])
        self.assertIsNone(got["miss"])
        self.assertIsNone(got["order"])
        self.assertTrue(got["start"])

    def test_ranking_needs_every_word_puts_title_hits_first_and_keeps_the_order_when_empty(self):
        got = run_node(self, r"""
import { rankItems } from './palette-match.js';
const items = [
  { id: 'a', title: 'Settings', sub: '' },
  { id: 'b', title: 'Agent in shop-api', sub: '~/shop-api' },
  { id: 'c', title: 'New shell', sub: 'shop' },
];
const ids = (q) => rankItems(items, q).map((r) => r.item.id);
console.log(JSON.stringify({ empty: ids(''), shop: ids('shop'), two: ids('agent shop'), none: ids('zzz') }));
""")
        self.assertEqual(got["empty"], ["a", "b", "c"])
        self.assertEqual(got["shop"], ["b", "c"])
        self.assertEqual(got["two"], ["b"])
        self.assertEqual(got["none"], [])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Commands(unittest.TestCase):
    def test_tabs_parked_sessions_actions_of_the_active_tab_and_each_repository_once(self):
        got = run_node(self, STATE + r"""
const { buildCommands } = await import('./palette.js');
const cmds = buildCommands([{ path: '/home/agent/shop-api', name: 'shop-api' }, { path: '/home/agent/blog', name: 'blog' }]);
console.log(JSON.stringify(cmds.map((c) => ({ id: c.id, kind: c.kind, title: c.title, hint: c.hint || '' }))));
""")
        ids = [c["id"] for c in got]
        self.assertEqual(ids[:3], ["tab:t1", "tab:t2", "parked:ses_2"])
        self.assertEqual(got[0]["hint"], "Alt+1")
        self.assertIn("act:worktree-here", ids)
        self.assertIn("act:merge", ids)
        self.assertIn("act:park", ids)
        self.assertNotIn("parked:ses_3", ids)
        self.assertEqual(ids.count("repo:/home/agent/shop-api"), 1)
        self.assertIn("repo:/home/agent/blog", ids)
        self.assertIn("repo-wt:/home/agent/blog", ids)
        # the active tab's repository has its worktree action among the actions already
        self.assertNotIn("repo-wt:/home/agent/shop-api", ids)
        # the Studio's own pages and Settings > Usage are one search away too
        for page in ("act:previews", "act:usage", "act:tour"):
            self.assertIn(page, ids)
        merge = next(c for c in got if c["id"] == "act:merge")
        self.assertEqual(merge["title"], "Merge sb/wt-x…")

    def test_a_shell_outside_a_repository_has_no_worktree_or_merge_action(self):
        got = run_node(self, STATE + r"""
state.activeId = 't2';
const { buildCommands } = await import('./palette.js');
console.log(JSON.stringify(buildCommands([]).map((c) => c.id)));
""")
        self.assertNotIn("act:worktree-here", got)
        self.assertNotIn("act:merge", got)
        self.assertIn("act:park", got)

    def test_a_chat_is_parked_as_a_terminal(self):
        got = run_node(self, STATE + r"""
state.terminals.push({ address: 'c1', kind: 'chat', name: 'talk', cwd: '/home/agent/notes', labels: {} });
state.activeId = 'c1';
const { buildCommands } = await import('./palette.js');
console.log(JSON.stringify(buildCommands([]).map((c) => c.id)));
""")
        self.assertIn("act:park", got)

    def test_ctrl_k_opens_it_but_not_from_a_terminal_where_cmd_k_still_does(self):
        got = run_node(self, r"""
const { isPaletteKey } = await import('./palette.js');
const term = { classList: { contains: (c) => c === 'xterm-helper-textarea' } };
const k = (o) => isPaletteKey({ key: 'k', code: 'KeyK', ctrlKey: false, metaKey: false, altKey: false, shiftKey: false, target: null, ...o });
console.log(JSON.stringify({
  ctrl: k({ ctrlKey: true }), meta: k({ metaKey: true }), ctrlInTerm: k({ ctrlKey: true, target: term }),
  metaInTerm: k({ metaKey: true, target: term }), shift: k({ ctrlKey: true, shiftKey: true }), plain: k({}),
}));
""")
        self.assertEqual(got, {"ctrl": True, "meta": True, "ctrlInTerm": False, "metaInTerm": True, "shift": False, "plain": False})


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Bilingual(unittest.TestCase):
    def test_pt_br_words_and_the_english_ones_both_find_a_command_accents_or_not(self):
        got = run_node(self, STATE + r"""
const { setLocale } = await import('./i18n.js');
setLocale('pt-BR');
const { buildCommands } = await import('./palette.js');
const { rankItems } = await import('./palette-match.js');
const cmds = buildCommands([]);
const first = (q) => (rankItems(cmds, q)[0] || { item: {} }).item.id;
console.log(JSON.stringify({ custo: first('custo'), cost: first('cost'), tema: first('tema'), config: first('configuracoes') }));
""")
        self.assertEqual(got, {"custo": "act:usage", "cost": "act:usage", "tema": "act:theme", "config": "act:settings"})


# A stub page for the palette's box: elements with attributes, children and listeners, the Studio popover, and timers that run now.
PAGE = r"""
class El {
  constructor(tag) { this.tag = tag; this.children = []; this.parent = null; this.attrs = {}; this.listeners = {}; this.hidden = false;
    this.className = ''; this.id = ''; this.textContent = ''; this.value = ''; this.isConnected = true; }
  setAttribute(k, v) { this.attrs[k] = String(v); }
  getAttribute(k) { return k in this.attrs ? this.attrs[k] : null; }
  removeAttribute(k) { delete this.attrs[k]; }
  get classList() { const el = this; return {
    contains: (c) => el.className.split(' ').includes(c),
    add: (c) => { if (!el.classList.contains(c)) el.className = (el.className + ' ' + c).trim(); },
    remove: (c) => { el.className = el.className.split(' ').filter((x) => x !== c).join(' '); },
    toggle: (c, on) => (on ? el.classList.add(c) : el.classList.remove(c)) }; }
  set innerHTML(v) { this.children = []; }
  append(...ns) { for (const n of ns) this.appendChild(typeof n === 'string' ? document.createTextNode(n) : n); }
  appendChild(n) { n.parent = this; this.children.push(n); return n; }
  addEventListener(type, fn) { (this.listeners[type] ||= []).push(fn); }
  fire(type, ev = {}) { for (const fn of this.listeners[type] || []) fn({ preventDefault() {}, ...ev }); }
  focus() { document.activeElement = this; }
  all() { return this.children.flatMap((c) => [c, ...c.all()]); }
  querySelector(sel) { return this.querySelectorAll(sel)[0] || null; }
  querySelectorAll(sel) { const m = sel.match(/^\.([\w-]+)$/); return m ? this.all().filter((e) => e.classList.contains(m[1])) : []; }
}
globalThis.document = { createElement: (t) => new El(t), createDocumentFragment: () => new El('#frag'), createTextNode: (t) => ({ t, all: () => [], classList: { contains: () => false }, getAttribute: () => null }),
  body: new El('body'), activeElement: null, querySelector: () => null };
globalThis.requestAnimationFrame = (fn) => fn();
globalThis.setTimeout = (fn) => { fn(); return 0; };
globalThis.fetch = async () => ({ ok: false });
const { dom } = await import('./state.js');
dom.popoverEl = new El('div'); dom.popoverBackdropEl = new El('div');
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Box(unittest.TestCase):
    def test_a_labelled_combobox_whose_active_descendant_follows_the_selection_and_focus_returns_on_close(self):
        got = run_node(self, STATE + PAGE + r"""
const { openCommandPalette } = await import('./palette.js');
const { closePopover } = await import('./ui-chrome.js');
const before = new El('button'); before.focus();
openCommandPalette();
const input = dom.popoverEl.querySelector('.cmdk-input');
const list = dom.popoverEl.querySelector('.cmdk-list');
const status = dom.popoverEl.querySelector('.cmdk-status');
const sel = () => list.all().filter((e) => e.getAttribute('aria-selected') === 'true').map((e) => e.id);
const out = { dialog: dom.popoverEl.getAttribute('aria-label'), role: input.getAttribute('role'),
  controls: input.getAttribute('aria-controls') === list.id, listbox: list.getAttribute('role'), focused: document.activeElement === input };
out.start = [input.getAttribute('aria-activedescendant'), sel()];
input.fire('keydown', { key: 'ArrowDown' });
out.down = [input.getAttribute('aria-activedescendant'), sel()];
input.value = 'zzzzqq'; input.fire('input');
out.none = [input.getAttribute('aria-activedescendant'), input.getAttribute('aria-expanded'), status.textContent];
input.value = 'shell'; input.fire('input');
out.some = status.textContent;
closePopover();
out.back = document.activeElement === before;
console.log(JSON.stringify(out));
""")
        self.assertEqual((got["dialog"], got["role"], got["controls"], got["listbox"], got["focused"]),
                         ("Command palette", "combobox", True, "listbox", True))
        self.assertEqual(got["start"], ["cmdk-opt-0", ["cmdk-opt-0"]])
        self.assertEqual(got["down"], ["cmdk-opt-1", ["cmdk-opt-1"]])
        self.assertEqual(got["none"], [None, "false", "Nothing matches."])
        self.assertRegex(got["some"], r"^\d+ results?$")
        self.assertTrue(got["back"])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Park(unittest.TestCase):
    def park(self, address):
        return run_node(self, STATE + r"""
const calls = [];
globalThis.fetch = async (url, opts = {}) => { calls.push([opts.method || 'GET', url, opts.body || '']); return { ok: true, json: async () => ({}) }; };
const { theFeed } = await import('./feed.js');
for (const x of state.terminals) theFeed().facts.screens.set(x.address, { tab: x.address, session: `ses_${x.address}`, worktree: x.labels['swarmbox.worktree'] ? { path: x.labels['swarmbox.worktree'] } : null });
const { parkTab } = await import('./palette.js');
const ok = await parkTab(process.env.ADDR);
console.log(JSON.stringify({ ok, calls: calls.map(([m, u, b]) => [m, u, JSON.parse(b).action]) }));
""".replace("process.env.ADDR", json.dumps(address)))

    def test_a_tab_is_parked_by_its_close(self):
        got = self.park("t1")
        self.assertTrue(got["ok"])
        self.assertEqual(got["calls"], [["POST", "/box/v1/sessions/ses_t1/actions", "park"]])


if __name__ == "__main__":
    unittest.main()
