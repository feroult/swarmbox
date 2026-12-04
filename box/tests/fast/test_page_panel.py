"""The Studio's pages in a side panel (public/app/page-panel.js): the toolbar's buttons and the palette open /usage or /previews with
?embed=1 in a side panel (a sheet on a phone) instead of a new browser tab, and the page closes it. A preview opened from /previews
shows in the panel one level down, and the toolbar's badge counts the shared previews that answer (public/app/studio-dock.js). A frame
that fails to load says so, with Retry.

Real programs: the page modules under node, over a fake document of the few elements the panel touches.
Run with: python3 -W error tests/fast/test_page_panel.py
"""
import json
import os
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

APP = os.path.join(ROOT, "container", "web", "herdr", "public", "app")

DOM = r"""
const cls = (init) => { const s = new Set(init); return { add: (c) => s.add(c), remove: (c) => s.delete(c), contains: (c) => s.has(c),
  toggle: (c, on) => (on ? s.add(c) : s.delete(c)) }; };
const frameWin = {};
const btn = () => ({ classList: cls([]), addEventListener() {}, setAttribute() {} });
const usageBtns = [btn(), btn()];
const els = {
  'page-panel': { classList: cls([]), insertBefore(n) { els[n.id] = n; } },
  'page-panel-backdrop': { classList: cls(['hidden']), addEventListener() {} },
  'page-panel-frame': { src: 'about:blank', contentWindow: frameWin, classList: cls([]) },
  'page-panel-title': { textContent: '' },
  'page-panel-crumb': { textContent: '', classList: cls(['hidden']) },
  'page-panel-bar': { classList: cls(['hidden']) },
  'page-panel-site-wrap': { classList: cls(['hidden']) },
  'page-panel-site': { src: 'about:blank' },
  'page-panel-url': { href: '', textContent: '' },
  'btn-panel-back': { classList: cls(['hidden']), addEventListener() {} },
  'btn-panel-newtab': { href: '' },
  'btn-panel-close': { focus() {}, addEventListener() {} },
};
const badges = [{ textContent: '', classList: cls(['hidden']) }];
globalThis.document = { getElementById: (id) => els[id] || null,
  querySelectorAll: (sel) => (sel === '[data-panel="usage"]' ? usageBtns : sel === '[data-previews-up]' ? badges : []) };
globalThis.document.createElement = () => ({ id: '', hidden: false, textContent: '', classList: cls([]), setAttribute() {},
  addEventListener(type, fn) { this.onclick = fn; }, append(...kids) { for (const k of kids) if (k.id) els[k.id] = k; } });
// the panel's 10 s load timeout is collected, never waited for; a preview's reachability probe never answers
const timers = [];
const realSetTimeout = globalThis.setTimeout;
const realClearTimeout = globalThis.clearTimeout;
globalThis.setTimeout = (fn, ms) => (ms >= 1000 ? timers.push(fn) : realSetTimeout(fn, ms));
globalThis.clearTimeout = (id) => (typeof id === 'number' ? (timers[id - 1] = () => {}) : realClearTimeout(id));
globalThis.fetch = () => new Promise(() => {});
globalThis.location = { origin: 'http://studio' };
const opened = [];
globalThis.window = { open: (url) => opened.push(url), addEventListener() {} };
const { state, registerActions } = await import('./state.js');
const panel = await import('./page-panel.js');
registerActions({ openPanel: panel.openPanel });
const view = () => ({ page: state.pagePanel, hidden: els['page-panel-backdrop'].classList.contains('hidden'),
  src: els['page-panel-frame'].src, newtab: els['btn-panel-newtab'].href, wide: els['page-panel'].classList.contains('wide'),
  usageOn: usageBtns.every((b) => b.classList.contains('active')) });
const sub = () => ({ preview: state.pagePanelPreview, site: els['page-panel-site'].src, newtab: els['btn-panel-newtab'].href,
  gallery: !els['page-panel-frame'].classList.contains('hidden'), back: !els['btn-panel-back'].classList.contains('hidden'),
  title: els['page-panel-title'].textContent });
"""


def run_node(test, body):
    r = subprocess.run(["node", "--input-type=module", "-e", DOM + body], cwd=APP, capture_output=True, text=True, timeout=30)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class PagePanel(unittest.TestCase):
    def test_the_page_loads_embedded_and_close_blanks_the_frame_so_it_stops_polling(self):
        got = run_node(self, r"""
panel.openPanel('usage');
const usage = view();
panel.closePanel();
console.log(JSON.stringify({ usage, closed: view() }));
""")
        self.assertEqual(got["usage"], {"page": "usage", "hidden": False, "src": "/usage?embed=1", "newtab": "/usage", "wide": True,
                                        "usageOn": True})
        self.assertEqual(got["closed"], {"page": "", "hidden": True, "src": "about:blank", "newtab": "/usage", "wide": True,
                                         "usageOn": False})

    def test_the_frame_closes_the_panel_and_other_senders_are_ignored(self):
        got = run_node(self, r"""
panel.openPanel('usage');
panel.handlePanelMessage({ source: {}, origin: 'http://studio', data: { type: 'panel:close' } });
panel.handlePanelMessage({ source: frameWin, origin: 'http://evil', data: { type: 'panel:close' } });
const still = view().page;
panel.handlePanelMessage({ source: frameWin, origin: 'http://studio', data: { type: 'panel:close' } });
console.log(JSON.stringify({ still, after: view().page }));
""")
        self.assertEqual(got, {"still": "usage", "after": ""})

    def test_the_palette_opens_the_panel_and_a_new_tab_only_when_the_page_has_no_panel(self):
        got = run_node(self, r"""
const { buildCommands } = await import('./palette.js');
const run = (id) => buildCommands([]).find((c) => c.id === id).run();
run('act:usage');
const inPanel = { page: view().page, opened: opened.slice() };
panel.closePanel();
delete els['page-panel-frame'];
run('act:usage');
console.log(JSON.stringify({ inPanel, opened }));
""")
        self.assertEqual(got["inPanel"], {"page": "usage", "opened": []})
        self.assertEqual(got["opened"], ["/usage"])

    def test_a_preview_opens_in_the_previews_panel_and_back_returns_to_the_gallery_still_loaded(self):
        got = run_node(self, r"""
panel.openPanel('previews');
const fromFrame = (data) => panel.handlePanelMessage({ source: frameWin, origin: 'http://studio', data });
fromFrame({ type: 'panel:preview', url: 'https://5173-app.example.dev/', title: 'app' });
const open = sub();
panel.panelEscape();
const back = { ...sub(), page: state.pagePanel, src: els['page-panel-frame'].src };
fromFrame({ type: 'panel:preview', url: 'https://5173-app.example.dev/', title: 'app' });
panel.closePanel();
console.log(JSON.stringify({ open, back, closed: { ...sub(), src: els['page-panel-frame'].src } }));
""")
        self.assertEqual(got["open"], {"preview": {"url": "https://5173-app.example.dev/", "title": "app"},
                                       "site": "https://5173-app.example.dev/", "newtab": "https://5173-app.example.dev/",
                                       "gallery": False, "back": True, "title": "app"})
        self.assertEqual(got["back"], {"preview": None, "site": "about:blank", "newtab": "/previews", "gallery": True, "back": False,
                                       "title": "Previews", "page": "previews", "src": "/previews?embed=1"})
        self.assertEqual(got["closed"]["preview"], None)
        self.assertEqual(got["closed"]["site"], "about:blank")
        self.assertEqual(got["closed"]["src"], "about:blank")

    def test_only_a_web_address_of_another_origin_opens_as_a_preview_and_only_in_the_previews_panel(self):
        got = run_node(self, r"""
const ok = ['https://a.example.dev/', 'http://a.localhost:7681/', 'http://studio/', 'javascript:alert(1)', 'nonsense']
  .map((u) => panel.previewUrlOk(u));
panel.openPanel('usage');
const inUsage = panel.openPreview('https://a.example.dev/', 'a');
console.log(JSON.stringify({ ok, inUsage }));
""")
        self.assertEqual(got, {"ok": [True, True, False, False, False], "inUsage": False})

    def test_the_previews_badge_counts_the_shared_previews_that_answer(self):
        got = run_node(self, r"""
const dock = await import('./studio-dock.js');
const n = dock.previewsUp({ previews: [{ shared: true, status: 'up' }, { shared: true, status: 'down' },
  { shared: false, status: 'up' }, { shared: true, status: 'listening' }, { shared: true, status: 'up' }] });
dock.paintPreviewsBadge(n);
const two = { text: badges[0].textContent, hidden: badges[0].classList.contains('hidden') };
dock.paintPreviewsBadge(dock.previewsUp({}));
console.log(JSON.stringify({ n, two, none: badges[0].classList.contains('hidden') }));
""")
        self.assertEqual(got, {"n": 2, "two": {"text": "2", "hidden": False}, "none": True})

    def test_a_page_whose_server_is_down_shows_a_sentence_and_retry_loads_it_again(self):
        got = run_node(self, r"""
const note = () => ({ load: panel.frameLoad().page, shown: !els['page-panel-load'].hidden,
  words: els['page-panel-load-words'].textContent, retry: !els['btn-panel-retry'].hidden, src: els['page-panel-frame'].src });
panel.openPanel('usage');
const loading = note();
els['page-panel-frame'].contentDocument = null;  // the browser's error page: no document of the Studio's origin
panel.frameLoaded('page');
const failed = note();
els['btn-panel-retry'].onclick();
const retried = note();
els['page-panel-frame'].contentDocument = {};
panel.frameLoaded('page');
console.log(JSON.stringify({ loading, failed, retried, ok: note() }));
""")
        self.assertEqual(got["loading"], {"load": "loading", "shown": True, "words": "Loading…", "retry": False, "src": "/usage?embed=1"})
        self.assertEqual(got["failed"], {"load": "failed", "shown": True, "retry": True, "src": "about:blank",
                                         "words": "This page did not load: its server may be down or slow."})
        self.assertEqual(got["retried"], got["loading"])
        self.assertEqual(got["ok"], {"load": "ok", "shown": False, "words": "", "retry": False, "src": "/usage?embed=1"})

    def test_a_frame_with_no_load_within_the_timeout_has_failed(self):
        got = run_node(self, r"""
panel.openPanel('usage');
for (const fire of timers) fire();
console.log(JSON.stringify({ load: panel.frameLoad().page, retry: !els['btn-panel-retry'].hidden }))
""")
        self.assertEqual(got, {"load": "failed", "retry": True})


if __name__ == "__main__":
    unittest.main(verbosity=2)
