"""Settings > Browser (public/app/settings-browser.js): the mode, the shared browser's state with Start and Stop, its idle stop and kept
logins, the note when the running browser has the other profile, a remote browser that wins over the mode, and the host's
BROWSER_URL, moved here from Settings > SwarmBox.

Real programs: the page modules under node, on the stub page of test_settings_jobs.py and its fake fetch.
Run with: python3 -W error tests/fast/test_settings_browser.py
"""
import os
import shutil
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import test_settings_jobs as sj  # noqa: E402  (only its stub page and runner: its test classes are not imported by name)

PAGE = r"""
state.settingsOpen = true; state.settingsSection = 'browser';
const RUNNING = { mode: 'shared', running: true, idleMinutes: 10, connections: 1, rssKB: 400000, remote: '', supervised: true,
  profile: 'fresh', runningProfile: 'fresh', port: 9222, tabs: [{ id: 'A', title: 'a', url: 'about:blank' }, { id: 'B', title: 'b', url: 'https://x/' }] };
let live = { ...RUNNING };
globalThis.answer = (m, url) => {
  if (url === '/api/browser' && m === 'GET') return { status: 200, body: live };
  if (url === '/api/browser/settings') return { status: 200, body: live };
  if (url === '/api/browser/stop') { live = { ...live, running: false, tabs: [], connections: 0, rssKB: 0 }; return { status: 200, body: { ok: true } }; }
  if (url === '/api/browser/mode') return { status: 200, body: { mode: 'shared' } };
  return { status: 200, body: {} };
};
const browser = await import('./settings-browser.js');
const posts = () => calls.filter((c) => c.method === 'POST').map((c) => [c.url, c.body]);
const show = async () => { settings.renderSettingsBody(); await tick(10); };
"""


def run(test, body):
    return sj.run_node(test, PAGE + body)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class SharedBrowser(unittest.TestCase):
    def test_the_state_and_each_setting_go_to_the_box(self):
        got = run(self, r"""
await show();
const before = { state: byId('browser-state').textContent, toggle: byId('browser-toggle').textContent,
  idle: byId('browser-idle').children.map((o) => o.textContent), keep: byId('browser-keep').getAttribute('aria-checked'),
  note: Boolean(byId('browser-restart-note')) };
const idle = byId('browser-idle'); idle.value = '30'; await idle.fire('change'); await tick(10);
await byId('browser-keep').click(); await tick(10);
await byId('browser-toggle').click(); await tick(10);
console.log(JSON.stringify({ before, posts: posts(), after: byId('browser-toggle').textContent, state: byId('browser-state').textContent }));
""")
        self.assertEqual(got["before"]["state"], "391 MB · 2 tabs · 1 connection")
        self.assertEqual(got["before"]["toggle"], "Stop")
        self.assertEqual(got["before"]["idle"], ["after 5 minutes", "after 10 minutes", "after 30 minutes", "after 60 minutes", "never"])
        self.assertEqual(got["before"]["keep"], "false")
        self.assertFalse(got["before"]["note"])
        self.assertEqual(got["posts"], [["/api/browser/settings", {"idleMinutes": 30}], ["/api/browser/settings", {"profile": "kept"}],
                                        ["/api/browser/stop", {}]])
        self.assertEqual(got["after"], "Start")
        self.assertEqual(got["state"], "It starts when an agent or the Browser page needs it, and stops when nobody is connected.")

    def test_a_running_browser_on_the_other_profile_says_a_stop_applies_it(self):
        got = run(self, r"""
live = { ...RUNNING, profile: 'kept', runningProfile: 'fresh', idleMinutes: 15 };
await show();
console.log(JSON.stringify({ note: byId('browser-restart-note').textContent, idle: byId('browser-idle').children.find((o) => o.selected).attrs.value,
  options: byId('browser-idle').children.map((o) => o.attrs.value) }));
""")
        self.assertEqual(got["note"], "The running browser started without kept logins: stop it and the next start keeps them.")
        self.assertEqual(got["idle"], "15", "a value set by hand is kept among the choices")
        self.assertEqual(got["options"], ["5", "10", "15", "30", "60", "0"])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Mode(unittest.TestCase):
    def test_isolated_hides_the_shared_browser_and_shared_is_one_click(self):
        got = run(self, r"""
live = { ...RUNNING, mode: 'isolated', running: false, remote: 'http://host.containers.internal:9222' };
await show();
const before = { toggle: Boolean(byId('browser-toggle')), note: document.querySelectorAll('[role="note"]').map((n) => n.textContent) };
const shared = document.querySelectorAll('[role="radio"]').find((b) => b.textContent === 'Shared');
await shared.click(); await tick(10);
console.log(JSON.stringify({ before, posts: posts() }));
""")
        self.assertFalse(got["before"]["toggle"])
        self.assertEqual(got["before"]["note"], ["A remote browser is set (http://host.containers.internal:9222): the agents use it whatever the mode."])
        self.assertEqual(got["posts"], [["/api/browser/mode", {"mode": "shared"}]])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class RemoteSetting(unittest.TestCase):
    def test_browser_url_is_in_browser_and_no_longer_in_swarmbox(self):
        got = run(self, r"""
state.boxConfig = { box: { BROWSER_URL: { value: '', default: '', custom: false } }, health: [], addons: [], mcp: [] };
await show();
const inBrowser = Boolean(byId('host-box-BROWSER_URL'));
state.settingsSection = 'box';
let inBox = null;
try { settings.renderSettingsBody(); inBox = Boolean(byId('host-box-BROWSER_URL')); } catch (e) { inBox = String(e); }
console.log(JSON.stringify({ inBrowser, inBox }));
""")
        self.assertTrue(got["inBrowser"])
        self.assertIs(got["inBox"], False)


if __name__ == "__main__":
    unittest.main(verbosity=2)
