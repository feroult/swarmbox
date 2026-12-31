"""Settings > Devices (web/app/settings-devices.js): who is paired, what each may do, a name, a notice tried and a device taken out.

Real programs: the page modules under node, on the stub page of test_settings_jobs.py. Run: python3 -W error tests/fast/test_settings_devices.py
"""
import os
import shutil
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "box", "tests", "support"))
import test_settings_jobs as sj  # noqa: E402  (only its stub page and runner: its test classes are not imported by name)

PAGE = r"""
state.settingsOpen = true; state.settingsSection = 'devices';
const D = 'dev_0123456789';
const phone = { id: D, name: 'My phone', platform: 'ios', permissions: ['see', 'talk', 'manage'], paired_at: '2026-12-29T10:00:00.000Z', seen_at: null, online: true, notices: null };
let devices = [phone], refusal = null;
const done = [];
globalThis.answer = (m, url, body) => {
  if (m === 'GET') return { status: 200, body: { devices } };
  const { request, ...what } = body;
  done.push([m, url, what]);
  if (refusal) return { status: 409, body: { error: { code: refusal, message: 'x', retryable: false, request_id: null } } };
  devices = what.action === 'revoke' ? [] : devices.map((d) => ({ ...d, ...(what.action ? {} : what) }));
  return { status: 200, body: { device: devices[0] || null } };
};
const page = await import('./settings-devices.js');
const open = async () => { settings.renderSettingsBody(); await page.loadDevices(); await tick(5); };
const press = async (id) => { await byId(id).click(); await tick(10); };
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Devices(unittest.TestCase):
    def run_page(self, body):
        return sj.run_node(self, PAGE + body)

    def test_what_a_device_may_do_is_one_switch_each_and_seeing_is_never_taken(self):
        got = self.run_page(r"""
await open();
const on = () => ['talk', 'approve', 'files', 'terminals', 'manage'].filter((p) => byId(`device-${p}-${D}`).getAttribute('aria-checked') === 'true');
const before = on();
await press(`device-files-${D}`);
await press(`device-manage-${D}`);
const name = byId(`device-name-${D}`); name.value = '  Pocket '; await name.fire('change'); await tick(10);
console.log(JSON.stringify({ before, after: on(), done, text: byId(`device-name-${D}`).value || byId(`device-name-${D}`).attrs.value }));
""")
        self.assertEqual([got["before"], got["after"], got["text"]], [["talk", "manage"], ["talk", "files"], "Pocket"])
        where = "/gateway/v1/devices/dev_0123456789"
        self.assertEqual(got["done"], [["PATCH", where, {"permissions": ["see", "talk", "files", "manage"]}], ["PATCH", where, {"permissions": ["see", "talk", "files"]}], ["PATCH", where, {"name": "Pocket"}]])

    def test_it_is_taken_out_on_the_second_press_and_then_the_page_says_how_one_comes(self):
        got = self.run_page(r"""
await open();
byId(`device-remove-${D}`).click();   // the stub's clock runs fast: the second press comes before the button forgets
const first = [done.length, byId(`device-remove-${D}`).textContent];
await press(`device-remove-${D}`);
console.log(JSON.stringify({ first, done, none: byId('devices-none').all().map((e) => e.textContent).join(' ') }));
""")
        self.assertEqual(got["first"], [0, "Remove it?"])
        self.assertEqual(got["done"], [["POST", "/gateway/v1/devices/dev_0123456789/actions", {"action": "revoke"}]])
        self.assertIn("A phone pairs itself", got["none"])

    def test_a_notice_is_tried_only_where_there_are_notices_and_a_refusal_has_words(self):
        got = self.run_page(r"""
const feedback = document.body.appendChild(new El('div')); feedback.id = 'settings-feedback';
await open();
const off = Boolean(byId(`device-try-${D}`));
devices = [{ ...phone, notices: { service: 'expo', about: ['needs'], language: 'en' } }];
await page.loadDevices(); await tick(5);
refusal = 'notice_failed';
await press(`device-try-${D}`);
console.log(JSON.stringify({ off, said: feedback.textContent, still: Boolean(byId(`device-try-${D}`)) }));
""")
        self.assertEqual([got["off"], got["still"]], [False, True])
        self.assertIn("The notice did not go", got["said"])


if __name__ == "__main__":
    unittest.main()
