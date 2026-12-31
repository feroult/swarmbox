#!/usr/bin/env python3
"""The Previews page (web/previews.js) and the Studio toolbar's Previews badge (web/app/studio-dock.js).

Tests theme syncing from the box's settings, status dot accessible names and command titles, and the dock button's accessible name.
Run with: python3 -W error tests/fast/test_previews_page.py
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

PUBLIC = WEB


def run_node(test, script):
    r = run_node_script(script, cwd=PUBLIC, timeout=30)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class PreviewsPage(unittest.TestCase):
    def test_theme_follows_api_theme_and_updates_theme_color(self):
        got = run_node(self, r"""
const meta = { content: '#11111b', setAttribute(k, v) { if (k === 'content') this.content = v; } };
const doc = {
  documentElement: { dataset: {}, style: { setProperty() {} } },
  querySelector: (sel) => (sel === 'meta[name="theme-color"]' ? meta : null),
};
const { syncPageTheme: syncTheme, applyPageTheme: applyTheme } = await import('./app/page-theme.js');
const fakeRead = (theme) => async () => theme;
await syncTheme(doc, fakeRead('nord'));
const nord = { theme: doc.documentElement.dataset.theme, color: meta.content };
await syncTheme(doc, fakeRead('catppuccin'));
const cat = { theme: doc.documentElement.dataset.theme, color: meta.content };
await syncTheme(doc, fakeRead('catppuccin-latte'));
const latte = { theme: doc.documentElement.dataset.theme, color: meta.content };
applyTheme('not-a-theme', doc);
const fallback = { theme: doc.documentElement.dataset.theme, color: meta.content };
console.log(JSON.stringify({ nord, cat, latte, fallback }));
""")
        self.assertEqual(got["nord"], {"theme": "nord", "color": "#242933"})
        self.assertEqual(got["cat"], {"theme": "catppuccin", "color": "#11111b"})
        self.assertEqual(got["latte"], {"theme": "catppuccin-latte", "color": "#eff1f5"})
        self.assertEqual(got["fallback"], {"theme": "catppuccin", "color": "#11111b"})

    def test_the_first_script_of_the_pages_has_the_ground_of_every_theme(self):
        got = run_node(self, r"""
import fs from 'node:fs';
import vm from 'node:vm';
const { THEMES } = await import('./app/themes.js');
const src = fs.readFileSync('previews-boot.js', 'utf8');
const bad = [];
for (const [name, { css }] of Object.entries(THEMES)) {
  const set = {};
  const root = { dataset: {}, style: { setProperty: (k, v) => { set[k] = v; } } };
  const window = {};
  window.parent = window;
  vm.runInNewContext(src, { window, location: { search: '' }, URLSearchParams, localStorage: { getItem: () => name }, document: { documentElement: root, querySelector: () => null } });
  if (set['--bg'] !== css['--bg'] || root.dataset.colorScheme !== css['color-scheme']) bad.push(name);
}
console.log(JSON.stringify(bad));
""")
        self.assertEqual(got, [])

    def test_status_dot_carries_accessible_name_and_title(self):
        got = run_node(self, r"""
function makeEl(tag) {
  return {
    tag,
    className: '',
    attrs: {},
    children: [],
    setAttribute(k, v) { this.attrs[k] = String(v); },
    addEventListener() {},
    append(...kids) { this.children.push(...kids); },
  };
}
globalThis.document = {
  createElement: makeEl,
  getElementById: () => null,
};
globalThis.location = { hostname: '127.0.0.1', origin: 'http://127.0.0.1:7681' };
const { setLocale } = await import('./app/i18n.js');
const { card } = await import('./previews.js');

function find(node, pred) {
  if (!node || typeof node !== 'object') return null;
  if (pred(node)) return node;
  for (const c of node.children || []) {
    const m = find(c, pred);
    if (m) return m;
  }
  return null;
}

const sample = (status) => ({
  port: 5173,
  name: 'app',
  title: 'My App',
  status,
  http_status: status === 'up' ? 200 : 0,
  latency_ms: 4,
  shared: false,
  urls: { local: [], public: [] },
  command: 'npm run dev -- --host 127.0.0.1 --port 5173 --strictPort',
});

setLocale('en-US');
const enUp = card(sample('up'));
const enDown = card(sample('down'));
const dotEnUp = find(enUp, (n) => n.className === 'dot');
const dotEnDown = find(enDown, (n) => n.className === 'dot');
const cmd = find(enUp, (n) => n.className === 'cmd');

setLocale('pt-BR');
const ptListening = card(sample('listening'));
const dotPt = find(ptListening, (n) => n.className === 'dot');

console.log(JSON.stringify({
  enUp: dotEnUp.attrs,
  enDown: dotEnDown.attrs,
  ptListening: dotPt.attrs,
  cmdTitle: cmd.attrs.title,
}));
""")
        self.assertEqual(got["enUp"], {
            "data-status": "up",
            "title": "Status: up",
            "role": "img",
            "aria-label": "Status: up",
        })
        self.assertEqual(got["enDown"]["aria-label"], "Status: down")
        self.assertEqual(got["ptListening"]["aria-label"], "Status: escutando (sem resposta HTTP)")
        self.assertEqual(got["ptListening"]["title"], "Status: escutando (sem resposta HTTP)")
        self.assertEqual(got["cmdTitle"], "npm run dev -- --host 127.0.0.1 --port 5173 --strictPort")

    def test_dock_previews_badge_sets_accessible_name_and_hides_visual_badge(self):
        got = run_node(self, r"""
const cls = (init) => {
  const s = new Set(init);
  return {
    contains: (c) => s.has(c),
    toggle: (c, on) => (on ? s.add(c) : s.delete(c)),
  };
};
function makeNode(extra = {}) {
  const attrs = {};
  return {
    attrs,
    setAttribute(k, v) { attrs[k] = String(v); },
    removeAttribute(k) { delete attrs[k]; },
    ...extra,
  };
}
const button = makeNode();
const badge = makeNode({
  textContent: '',
  classList: cls(['hidden']),
  parentElement: button,
  closest: (sel) => (sel === '[data-panel="previews"]' ? button : null),
});
const root = { querySelectorAll: (sel) => (sel === '[data-previews-up]' ? [badge] : []) };
const { setLocale } = await import('./app/i18n.js');
const { paintPreviewsBadge } = await import('./app/studio-dock.js');

setLocale('en-US');
paintPreviewsBadge(3, root);
const en3 = { text: badge.textContent, hidden: badge.classList.contains('hidden'),
  badgeAria: badge.attrs['aria-hidden'], btnLabel: button.attrs['aria-label'] };

setLocale('pt-BR');
paintPreviewsBadge(3, root);
const pt3 = { btnLabel: button.attrs['aria-label'] };

setLocale('en-US');
paintPreviewsBadge(12, root);
const en12 = { text: badge.textContent, btnLabel: button.attrs['aria-label'] };

paintPreviewsBadge(0, root);
const zero = { hidden: badge.classList.contains('hidden'), badgeAria: badge.attrs['aria-hidden'],
  hasLabel: Object.prototype.hasOwnProperty.call(button.attrs, 'aria-label') };

console.log(JSON.stringify({ en3, pt3, en12, zero }));
""")
        self.assertEqual(got["en3"], {"text": "3", "hidden": False, "badgeAria": "true", "btnLabel": "Previews, 3 up"})
        self.assertEqual(got["pt3"], {"btnLabel": "Previews, 3 no ar"})
        self.assertEqual(got["en12"], {"text": "9+", "btnLabel": "Previews, 12 up"})
        self.assertEqual(got["zero"], {"hidden": True, "badgeAria": "true", "hasLabel": False})


if __name__ == "__main__":
    unittest.main(verbosity=2)
