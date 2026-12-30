"""Settings > T3 Code (web/app/settings-t3.js): installing it, the address that works from here, and opening it.

Real programs: the page modules under node, on the stub page of test_settings_jobs.py. Run: python3 -W error tests/fast/test_settings_t3.py
"""
import os
import shutil
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "box", "tests", "support"))
import test_settings_jobs as sj  # noqa: E402  (only its stub page and runner: its test classes are not imported by name)

PAGE = r"""
globalThis.location = { hostname: 'studio.example.com', host: 'studio.example.com', port: '', origin: 'https://studio.example.com', href: 'https://studio.example.com/' };
state.settingsOpen = true; state.settingsSection = 't3';
const urls = { public: ['https://t3.example.com/'], local: ['http://t3.localhost:7681/'] };
let now = { addon: 't3', state: 'up', installed: true, version: '0.1', port: 3773, urls };
const done = [];
const addon = (installed) => { state.boxConfig = { ...(state.boxConfig || {}), addons: [{ name: 't3', installed, version: installed ? '0.1' : null, description: '' }] }; };
globalThis.answer = (m, url, body) => {
  if (m === 'GET') return { status: 200, body: { group: 'pages', view: null, state: { pages: [now] } } };
  done.push([url, body.action]);
  if (body.action === 'share') now = { ...now, urls };
  return { status: 200, body: { result: {}, job: null } };
};
const page = await import('./settings-t3.js');
const open = async () => { settings.renderSettingsBody(); await page.loadT3(); await tick(5); };
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class T3(unittest.TestCase):
    def run_page(self, body):
        return sj.run_node(self, PAGE + body)

    def test_the_address_is_the_one_that_works_from_here(self):
        got = self.run_page(r"""
const at = (hostname, port = '') => page.t3Address(urls, { hostname, port });
console.log(JSON.stringify([at('studio.example.com'), at('localhost', '9000'), page.t3Address(null, { hostname: 'localhost', port: '' })]));
""")
        self.assertEqual(got, ["https://t3.example.com/", "http://t3.localhost:9000/", ""])

    def test_it_opens_in_a_tab_once_it_is_up(self):
        got = self.run_page(r"""
addon(false); settings.renderSettingsBody();
const absent = Boolean(byId('t3-open') || byId('t3-restart'));
addon(true);
now = { ...now, state: 'starting' }; await open();
const starting = [Boolean(byId('t3-open')), Boolean(byId('t3-copy'))];
now = { ...now, state: 'up' }; await page.loadT3(); await tick(5);
const a = byId('t3-open');
console.log(JSON.stringify({ absent, starting, target: a.getAttribute('target'), outside: a.getAttribute('data-external') !== null, home: Boolean(byId('t3-home-only')) }));
""")
        self.assertEqual(got, {"absent": False, "starting": [False, True], "target": "_blank", "outside": True, "home": False})

    def test_with_no_address_it_is_shared_again_and_one_only_at_home_is_said(self):
        got = self.run_page(r"""
addon(true); now = { ...now, urls: null }; await open();
const before = Boolean(byId('t3-open'));
urls.public = [];
await byId('t3-share').click(); await tick(20);
console.log(JSON.stringify({ before, after: Boolean(byId('t3-open')), home: Boolean(byId('t3-home-only')), done }));
""")
        self.assertEqual(got, {"before": False, "after": True, "home": True, "done": [["/box/v1/pages/actions", "share"]]})


if __name__ == "__main__":
    unittest.main()
