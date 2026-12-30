"""Where a web link of the Studio opens (web/app/link-router.js). In a browser tab every web link keeps its new browser tab. In the
installed app (display-mode standalone, iOS's navigator.standalone) a preview of the box opens in the link sheet, a loopback address of a
shared port opens as that port's preview, a page of the Studio opens in its viewer or panel, and any other site still opens outside; a
modified click always keeps the new tab.

Real programs: the page modules under node, over the fake document of test_page_panel.py.
Run with: python3 -W error tests/fast/test_link_router.py
"""
import os
import shutil
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_page_panel as pp  # noqa: E402

SETUP = r"""
const router = await import('./link-router.js');
const opened_files = [];
registerActions({ openFilePreview: (path, opts) => opened_files.push({ path, ...opts }) });
let installed = true;
window.matchMedia = (q) => ({ matches: installed && q === '(display-mode: standalone)' });
window.navigator = {};
const away = { origin: 'https://box.example.dev', href: 'https://box.example.dev/', hostname: 'box.example.dev', port: '' };
const home = { origin: 'http://localhost:7681', href: 'http://localhost:7681/', hostname: 'localhost', port: '7681' };
globalThis.location = away;
const data = { hosts: ['box.example.dev'], domains: [{ name: 'example.dev', from: 'host' }], previews: [
  { port: 5173, name: 'app', shared: true, status: 'up',
    urls: { public: ['https://app.example.dev/', 'https://5173.example.dev/'], local: ['http://app.localhost:7681/'] } },
  { port: 8000, name: null, shared: false, status: 'up', urls: { public: [], local: [] } },
] };
router.rememberPreviews(data);
const route = (url, loc = away) => router.routeLink(url, { loc, installed: true });
"""


def run(test, body):
    return pp.run_node(test, SETUP + body)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class LinkRouter(unittest.TestCase):
    def test_in_a_browser_tab_every_web_link_keeps_its_new_tab(self):
        got = run(self, r"""
installed = false;
const r = ['https://app.example.dev/', 'http://localhost:5173/', 'https://box.example.dev/usage']
  .map((u) => router.routeLink(u, { loc: away }).to);
const result = router.openLink('https://app.example.dev/');
console.log(JSON.stringify({ r, installed: router.isInstalledApp(window), opened, result: result === 1 ? 'tab' : result,
  page: state.pagePanel }));
""")
        self.assertEqual(got, {"r": ["tab", "tab", "tab"], "installed": False, "opened": ["https://app.example.dev/"], "result": "tab",
                               "page": ""})

    def test_the_installed_app_is_the_standalone_display_or_ios_home_screen_app(self):
        got = run(self, r"""
const standalone = router.isInstalledApp(window);
installed = false;
const tab = router.isInstalledApp(window);
window.navigator = { standalone: true };
console.log(JSON.stringify({ standalone, tab, ios: router.isInstalledApp(window) }));
""")
        self.assertEqual(got, {"standalone": True, "tab": False, "ios": True})

    def test_the_page_of_an_addon_opens_outside_by_its_address_and_by_its_port(self):
        got = run(self, r"""
router.rememberPreviews({ ...data, pages: [{ addon: 't3', port: 3773, status: 'up', urls: { public: ['https://t3.example.dev/'], local: ['http://t3.localhost:7681/'] } }] });
console.log(JSON.stringify([route('https://t3.example.dev/x'), route('http://127.0.0.1:3773/x')]));
""")
        self.assertEqual(got, [{"to": "tab", "url": "https://t3.example.dev/x"}] * 2)

    def test_a_preview_opens_in_the_sheet_under_its_name_and_a_new_port_of_a_preview_domain_under_its_host(self):
        got = run(self, r"""
console.log(JSON.stringify([route('https://app.example.dev/a?b=1#c'), route('https://5173.example.dev/'),
  route('https://9999.example.dev/x'), route('http://app.localhost:7681/', home)]));
""")
        self.assertEqual(got, [
            {"to": "site", "url": "https://app.example.dev/a?b=1#c", "title": "app"},
            {"to": "site", "url": "https://5173.example.dev/", "title": "app"},
            {"to": "site", "url": "https://9999.example.dev/x", "title": "9999.example.dev"},
            {"to": "site", "url": "http://app.localhost:7681/", "title": "app"},
        ])

    def test_a_loopback_address_is_its_ports_preview_when_shared_and_stays_outside_when_not(self):
        got = run(self, r"""
console.log(JSON.stringify([route('http://localhost:5173/docs?x=1'), route('http://127.0.0.1:5173'),
  route('http://localhost:5173/', home), route('http://localhost:8000/')]));
""")
        self.assertEqual(got, [
            {"to": "site", "url": "https://app.example.dev/docs?x=1", "title": "app"},
            {"to": "site", "url": "https://app.example.dev/", "title": "app"},
            {"to": "site", "url": "http://app.localhost:7681/", "title": "app"},
            {"to": "tab", "url": "http://localhost:8000/"},
        ])

    def test_a_studio_page_opens_in_its_viewer_or_panel_and_another_site_outside(self):
        got = run(self, r"""
console.log(JSON.stringify([route('/view?path=%2Fhome%2Fagent%2Fa%20b.md&line=3'), route('/box/v1/files/raw/box/home/agent/out%20put.html'),
  route('https://box.example.dev/usage'), route('https://box.example.dev/settings'), route('https://github.com/x/y'),
  route('mailto:a@b.c')]));
""")
        self.assertEqual(got, [
            {"to": "file", "path": "/home/agent/a b.md", "line": 3},
            {"to": "file", "path": "/home/agent/out put.html"},
            {"to": "panel", "name": "usage"},
            {"to": "tab", "url": "https://box.example.dev/settings"},
            {"to": "tab", "url": "https://github.com/x/y"},
            {"to": "tab", "url": "mailto:a@b.c"},
        ])

    def test_a_studio_that_may_not_frame_its_previews_leaves_them_outside(self):
        got = run(self, r"""
router.rememberPreviews({ ...data, hosts: [] });
console.log(JSON.stringify([route('https://app.example.dev/').to, route('http://localhost:5173/').to]));
""")
        self.assertEqual(got, ["tab", "tab"])

    def test_open_link_opens_inside_and_a_modified_click_keeps_the_new_tab(self):
        got = run(self, r"""
const plain = router.openLink('https://app.example.dev/', { button: 0 });
const sheet = { page: state.pagePanel, site: els['page-panel-site'].src };
panel.closePanel();
router.openLink('https://app.example.dev/', { button: 0, metaKey: true });
router.openLink('https://app.example.dev/', { button: 1 });
const file = router.openLink('/view?path=/home/agent/r.md');
console.log(JSON.stringify({ plain, sheet, opened, file, opened_files }));
""")
        self.assertEqual(got, {"plain": "app", "sheet": {"page": "site", "site": "https://app.example.dev/"},
                               "opened": ["https://app.example.dev/", "https://app.example.dev/"], "file": "app",
                               "opened_files": [{"path": "/home/agent/r.md"}]})

    def test_a_click_on_a_new_tab_link_to_a_preview_stays_inside_but_an_open_outside_button_does_not(self):
        got = run(self, r"""
const link = (href, inside = null) => ({ href, target: '_blank', hasAttribute: () => false,
  closest(sel) { return sel === 'a[href]' ? this : (inside && sel.includes(inside) ? {} : null); } });
const click = (a, extra = {}) => { const ev = { target: { closest: (s) => (s === 'a[href]' ? a : null) }, button: 0,
  defaultPrevented: false, preventDefault() { this.defaultPrevented = true; }, ...extra }; return [router.handleLinkClick(ev), ev.defaultPrevented]; };
const r = {
  preview: click(link('https://app.example.dev/')),
  site: click(link('https://github.com/')),
  newTabButton: click(link('https://app.example.dev/', '[data-act="new-tab"]')),
  inPanel: click(link('https://app.example.dev/', '#page-panel-backdrop')),
  taken: click(link('https://app.example.dev/'), { defaultPrevented: true }),
  modified: click(link('https://app.example.dev/'), { ctrlKey: true }),
};
installed = false;
r.tab = click(link('https://app.example.dev/'));
console.log(JSON.stringify(r));
""")
        self.assertEqual(got, {"preview": [True, True], "site": [False, False], "newTabButton": [False, False], "inPanel": [False, False],
                               "taken": [False, True], "modified": [False, False], "tab": [False, False]})


if __name__ == "__main__":
    unittest.main(verbosity=2)
