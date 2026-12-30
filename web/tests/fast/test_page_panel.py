"""The Studio's pages in a side panel (web/app/page-panel.js): the toolbar's buttons and the palette open /usage or /previews with
?embed=1 in a side panel (a sheet on a phone) instead of a new browser tab, and the page closes it. A preview opened from /previews
shows in the panel one level down, and a link to a preview in the installed app opens the link sheet (the same frame with no gallery,
a slim head, one history entry the system's Back takes), and the toolbar's badge counts the shared previews that answer (web/app/studio-dock.js). A frame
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

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "box", "tests", "support"))
from helpers import WEB  # noqa: E402
from _node_runner import run_node_script  # noqa: E402

APP = os.path.join(WEB, "app")

DOM = r"""
const cls = (init) => { const s = new Set(init); return { add: (c) => s.add(c), remove: (c) => s.delete(c), contains: (c) => s.has(c),
  toggle: (c, on) => (on ? s.add(c) : s.delete(c)) }; };
const frameWin = {};
const btn = () => ({ classList: cls([]), addEventListener() {}, setAttribute() {} });
const usageBtns = [btn(), btn()];
const els = {
  'page-panel': { classList: cls([]), insertBefore(n) { els[n.id] = n; } },
  'page-panel-backdrop': { classList: cls(['hidden']), addEventListener() {} },
  'page-panel-host': { textContent: '', title: '', classList: cls(['hidden']) },
  'btn-panel-site-reload': { classList: cls(['hidden']) },
  'page-panel-frame': { src: 'about:blank', contentWindow: frameWin, classList: cls([]) },
  'page-panel-title': { textContent: '' },
  'page-panel-crumb': { textContent: '', classList: cls(['hidden']) },
  'page-panel-bar': { classList: cls(['hidden']) },
  'page-panel-site-wrap': { classList: cls(['hidden']) },
  'page-panel-site': { src: 'about:blank' },
  'page-panel-url': { href: '', textContent: '' },
  'btn-panel-back': { classList: cls(['hidden']), addEventListener() {} },
  'btn-panel-newtab': { href: '', title: '', attrs: {}, setAttribute(k, v) { this.attrs[k] = v; } },
  'btn-panel-close': { focus() {}, addEventListener() {} },
};
const badges = [{ textContent: '', classList: cls(['hidden']) }];
globalThis.document = { getElementById: (id) => els[id] || null,
  querySelectorAll: (sel) => (sel === '[data-panel="usage"]' ? usageBtns : sel === '[data-previews-up]' ? badges : []) };
globalThis.document.createElement = () => ({ id: '', hidden: false, textContent: '', classList: cls([]), setAttribute() {},
  addEventListener(type, fn) { this.onclick = fn; }, append(...kids) { for (const k of kids) if (k.id) els[k.id] = k; } });
// the panel's 10 s load timeout and the 700 ms preview-signin grace timeout are collected, never waited for
const timers = [];
const graceTimers = [];
const realSetTimeout = globalThis.setTimeout;
const realClearTimeout = globalThis.clearTimeout;
globalThis.setTimeout = (fn, ms) => {
  if (ms >= 1000) return timers.push(fn);
  if (ms >= 500) { const entry = { fn, cleared: false }; graceTimers.push(entry); return entry; }
  return realSetTimeout(fn, ms);
};
globalThis.clearTimeout = (id) => {
  if (typeof id === 'number') { timers[id - 1] = () => {}; return; }
  if (id && typeof id === 'object' && 'cleared' in id) { id.cleared = true; return; }
  realClearTimeout(id);
};
const fireGrace = async () => {
  for (const g of graceTimers.splice(0)) if (!g.cleared) g.fn();
  await new Promise((r) => setImmediate(r));
};
globalThis.fetch = () => new Promise(() => {});
globalThis.location = { origin: 'http://studio' };
const opened = [];
globalThis.window = { open: (url) => opened.push(url), addEventListener() {} };
// the history the link sheet adds an entry to: back() is counted, the popstate it causes is the test's to send
const hist = { pushed: 0, backs: 0, state: null };
globalThis.history = { get state() { return hist.state; }, pushState(st) { hist.pushed += 1; hist.state = st; },
  back() { hist.backs += 1; hist.state = null; } };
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
    r = run_node_script(DOM + body, cwd=APP, timeout=30)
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
dock.paintPreviewsBadge(dock.previewsUp({ previews: [] }));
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
globalThis.fetch = async () => ({ ok: true });   // the box answers: the fault is the page's own
panel.frameLoaded('page');
await new Promise((r) => setImmediate(r));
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
globalThis.fetch = async () => ({ ok: true });
for (const fire of timers) fire();
await new Promise((r) => setImmediate(r));
console.log(JSON.stringify({ load: panel.frameLoad().page, retry: !els['btn-panel-retry'].hidden }))
""")
        self.assertEqual(got, {"load": "failed", "retry": True})

    def test_a_page_opened_while_the_box_is_away_loads_by_itself_when_it_answers(self):
        got = run_node(self, r"""
let answer;
globalThis.fetch = () => new Promise((r) => { answer = r; });
let now = 1000;
Date.now = () => now;
panel.openPanel('usage');
els['page-panel-frame'].contentDocument = null;
panel.frameLoaded('page');
const src = () => els['page-panel-frame'].src;
const away = { src: src(), retry: !els['btn-panel-retry'].hidden };
now += 60000;
answer({ ok: true });
await new Promise((r) => setImmediate(r));
console.log(JSON.stringify({ away, back: { src: src(), load: panel.frameLoad().page } }));
""")
        self.assertEqual(got, {"away": {"src": "about:blank", "retry": False}, "back": {"src": "/usage?embed=1", "load": "loading"}})

    def test_a_link_opens_the_site_sheet_with_no_gallery_and_close_takes_back_its_history_entry(self):
        got = run_node(self, r"""
const ok = panel.openSite('https://5173-app.example.dev/docs/', 'app');
const look = { ...sub(), page: state.pagePanel, hidden: els['page-panel-backdrop'].classList.contains('hidden'),
  site: els['page-panel-site'].src, sheet: els['page-panel-backdrop'].classList.contains('site') && els['page-panel'].classList.contains('site'),
  bar: !els['page-panel-bar'].classList.contains('hidden'), crumb: !els['page-panel-crumb'].classList.contains('hidden'),
  host: els['page-panel-host'].textContent, reload: !els['btn-panel-site-reload'].classList.contains('hidden'),
  newtabTitle: els['btn-panel-newtab'].title, pushed: hist.pushed };
panel.closePanel();
const closed = { page: state.pagePanel, hidden: els['page-panel-backdrop'].classList.contains('hidden'), site: els['page-panel-site'].src,
  sheet: els['page-panel-backdrop'].classList.contains('site'), backs: hist.backs };
hist.state = null;
panel.onHistoryBack();  // the popstate of that back(): nothing more closes, nothing goes back again
console.log(JSON.stringify({ ok, look, closed, backs: hist.backs }));
""")
        self.assertTrue(got["ok"])
        self.assertEqual(got["look"], {"preview": {"url": "https://5173-app.example.dev/docs/", "title": "app"},
                                       "site": "https://5173-app.example.dev/docs/", "newtab": "https://5173-app.example.dev/docs/",
                                       "gallery": False, "back": False, "title": "app", "page": "site", "hidden": False, "sheet": True,
                                       "bar": False, "crumb": False, "host": "5173-app.example.dev/docs", "reload": True,
                                       "newtabTitle": "Open in the browser", "pushed": 1})
        self.assertEqual(got["closed"], {"page": "", "hidden": True, "site": "about:blank", "sheet": False, "backs": 1})
        self.assertEqual(got["backs"], 1)

    def test_the_system_back_closes_the_sheet_but_not_a_step_back_inside_it_and_esc_closes_it(self):
        got = run_node(self, r"""
panel.openSite('https://5173-app.example.dev/', 'app');
panel.onHistoryBack();  // a step back inside the preview's frame: the sheet's entry is still the window's
const inFrame = state.pagePanel;
hist.state = null;      // the system's Back left the sheet's entry
panel.onHistoryBack();
const back = { page: state.pagePanel, hidden: els['page-panel-backdrop'].classList.contains('hidden'), backs: hist.backs, inFrame };
panel.openSite('https://5173-app.example.dev/', 'app');
panel.panelEscape();
console.log(JSON.stringify({ back, esc: { page: state.pagePanel, site: els['page-panel-site'].src, backs: hist.backs } }));
""")
        self.assertEqual(got["back"], {"page": "", "hidden": True, "backs": 0, "inFrame": "site"})
        self.assertEqual(got["esc"], {"page": "", "site": "about:blank", "backs": 1})

    def test_over_the_previews_panel_a_link_is_its_preview_and_over_another_page_the_sheet_takes_its_place(self):
        got = run_node(self, r"""
panel.openPanel('previews');
panel.openSite('https://5173-app.example.dev/', 'app');
const overGallery = { page: state.pagePanel, back: sub().back, pushed: hist.pushed };
panel.closePanel();
panel.openPanel('usage');
panel.openSite('https://5173-app.example.dev/', 'app');
const overUsage = { page: state.pagePanel, frame: els['page-panel-frame'].src, usageOn: view().usageOn, pushed: hist.pushed };
panel.openPanel('usage');
const backToUsage = { page: state.pagePanel, site: els['page-panel-site'].src, sheet: els['page-panel'].classList.contains('site'),
  newtabTitle: els['btn-panel-newtab'].title };
console.log(JSON.stringify({ overGallery, overUsage, backToUsage }));
""")
        self.assertEqual(got["overGallery"], {"page": "previews", "back": True, "pushed": 0})
        self.assertEqual(got["overUsage"], {"page": "site", "frame": "about:blank", "usageOn": False, "pushed": 1})
        self.assertEqual(got["backToUsage"], {"page": "usage", "site": "about:blank", "sheet": False,
                                              "newtabTitle": "Open in a new browser tab"})

    def test_the_sheet_shows_only_a_web_address_of_another_origin_and_never_opens_as_a_page(self):
        got = run_node(self, r"""
const refused = ['http://studio/view?path=/x', 'javascript:alert(1)'].map((u) => panel.openSite(u, 'x'));
console.log(JSON.stringify({ refused, asPage: panel.openPanel('site'), page: state.pagePanel }));
""")
        self.assertEqual(got, {"refused": [False, False], "asPage": False, "page": ""})

    def test_a_preview_the_page_may_not_fetch_still_loads_in_its_frame(self):
        """The Studio's CSP (connect-src 'self') refuses any request of the page to a preview's origin: a probe of its server failed
        every preview at once, the gallery's and the link sheet's, and blanked the frame under its failure line"""
        got = run_node(self, r"""
globalThis.fetch = () => Promise.reject(new TypeError('Failed to fetch'));
panel.openPanel('previews');
panel.openPreview('https://5173-app.example.dev/', 'app');
await new Promise((r) => setImmediate(r));
const loading = { load: panel.frameLoad().site, site: els['page-panel-site'].src };
panel.frameLoaded('site');
console.log(JSON.stringify({ loading, after: panel.frameLoad().site }));
""")
        self.assertEqual(got, {"loading": {"load": "loading", "site": "https://5173-app.example.dev/"}, "after": "ok"})

    def test_a_preview_whose_address_needs_a_sign_in_shows_the_card_and_opens_again_after_it(self):
        """Behind a login (a tunnel, a cloud) the login page refuses the frame, whose `load` fires all the same: a blank page"""
        got = run_node(self, r"""
const el = (id) => (els[id] = { hidden: true, attrs: {}, classList: cls([]), textContent: '', focus() {}, addEventListener(t, fn) { this.click = fn; },
  setAttribute(k, v) { this.attrs[k] = v; }, removeAttribute(k) { delete this.attrs[k]; } });
['panel-signin', 'panel-signin-title', 'panel-signin-text', 'btn-panel-signin', 'btn-panel-signin-browser'].forEach(el);
for (const e of Object.values(els)) e.addEventListener ??= () => {};
const listeners = new Set();
window.addEventListener = (type, fn) => { if (type === 'message') listeners.add(fn); };
window.removeEventListener = (type, fn) => listeners.delete(fn);
document.addEventListener = () => {};
const word = (frame) => [...listeners].forEach((fn) => fn({ source: frame.contentWindow, origin: 'null', data: { type: 'swarmbox:preview-frame' } }));
let check = null;
const plain = document.createElement;
document.createElement = (tag) => (tag !== 'iframe' ? plain(tag) : { attrs: {}, contentWindow: {}, setAttribute(k, v) { this.attrs[k] = v; },
  addEventListener(type, fn) { this.loaded = fn; }, remove() { this.gone = true; } });
els['page-panel-site-wrap'].append = (f) => { check = f; };
const store = {};
globalThis.localStorage = { getItem: (k) => store[k] ?? null, setItem: (k, v) => { store[k] = v; }, removeItem: (k) => { delete store[k]; } };
globalThis.fetch = async () => new Response('{}', { status: 200, headers: { 'X-SwarmBox-Instance': 'x' } });
const went = [];
Object.assign(location, { host: 'studio', href: 'https://studio/', assign: (u) => went.push(u) });
history.replaceState = (st, _, u) => { location.href = 'https://studio' + u; };
const URL_ = 'https://demo.example.dev/docs?a=1';
const look = () => ({ load: panel.frameLoad().site, card: !els['panel-signin'].hidden, title: els['panel-signin-title'].textContent });
panel.initPagePanel();

panel.openSite(URL_, 'demo');
const asked = { src: check.src, sandbox: check.attrs.sandbox };
panel.frameLoaded('site');
const waiting = { ...look(), checking: els['page-panel-site-wrap'].classList.contains('checking') };
word(check);
const signedIn = { ...look(), gone: check.gone };

const refused = async () => { panel.frameLoaded('site'); check.loaded(); await fireGrace(); };
panel.reloadPreview();
await refused();
const out = look();
els['btn-panel-signin'].click();
panel.closePanel();
location.href = 'https://studio/?preview=signed-in&x=1';
const resumed = panel.resumePreview();
const back = { resumed, preview: state.pagePanelPreview, href: location.href, again: panel.resumePreview() };
await refused();
console.log(JSON.stringify({ asked, waiting, signedIn, out, went, back, failed: look(), left: Object.keys(store) }));
""")
        self.assertEqual(got["asked"], {"src": "https://demo.example.dev/__swarmbox/frame", "sandbox": "allow-scripts"})
        self.assertEqual(got["waiting"], {"load": "loading", "card": False, "title": "", "checking": True})
        self.assertEqual(got["signedIn"], {"load": "ok", "card": False, "title": "", "gone": True})
        self.assertEqual(got["out"], {"load": "signin", "card": True, "title": "Sign in to see this preview"})
        self.assertEqual(got["went"], ["https://demo.example.dev/__swarmbox/return?studio=studio"])
        self.assertEqual(got["back"], {"resumed": True, "preview": {"url": "https://demo.example.dev/docs?a=1", "title": "demo"},
                                       "href": "https://studio/?x=1", "again": False})
        self.assertEqual(got["failed"], {"load": "signin", "card": True, "title": "The preview does not open here"})
        self.assertEqual(got["left"], [])


if __name__ == "__main__":
    unittest.main(verbosity=2)
