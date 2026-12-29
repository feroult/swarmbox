"""Settings, each changed at its owner (public/app/box-config.js): the core for the box's, the bots' service for the main bot's and for which bot is the main
one; the text of a row as its setting takes it; and a change made elsewhere at the same time, which is no conflict for another setting.

Real programs: the page modules under node, on the stub page of test_settings_jobs.py and its stand-in for the core.
Run with: python3 -W error tests/fast/test_settings_owners.py
"""
import os
import shutil
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_settings_jobs as sj  # noqa: E402  (only its stub page and runner: its test classes are not imported by name)

OWNERS = r"""
const item = (id, type, value, more = {}) => ({ id, type, value, default: value, from: 'default', choices: null, min: null, max: null, rule: '', effect: 'next', ...more });
const boxItems = [item('YOLO', 'toggle', true), item('chat.keep_days', 'number', 30), item('voice.stt.vocabulary', 'text', '', { empty: true }), item('TZ', 'text', 'UTC'), item('NAME', 'text', 'dev', { effect: 'host' })];
let revision = 1;
const said = [];
let busy = 0;
core({ shows: { settings: () => ({ revision: `r${revision}`, items: boxItems }), addons: { addons: [{ name: 'voice' }] } },
  does: { 'settings.set': ({ args }) => { said.push(['box', args]); if (busy) { busy -= 1; revision += 1; return no(409, 'changed_meanwhile', 'changed'); } return { jobs: [], failed: [] }; } } });
const box = globalThis.answer;
let bots = true;
globalThis.answer = (m, url, body) => {
  if (!url.startsWith('/bots/v1')) return box(m, url, body);
  if (!bots) return no(503, 'here_is_nobody').no;
  if (m === 'PATCH') { said.push([url, Object.fromEntries(Object.entries(body).filter(([k]) => k !== 'request'))]); return { status: 200, body: {} }; }
  if (url === '/bots/v1') return { status: 200, body: { main_bot: 'ana', bots: [{ id: 'sysop', name: 'Sysop', blocks: ['conversation', 'settings'] }, { id: 'ana', name: 'Ana', blocks: ['conversation', 'settings'] }] } };
  return { status: 200, body: { blocks: { settings: { revision: 'b7', items: [item('countdown', 'number', 4), item('autoname', 'toggle', true)] } } } };
};
const { readBoxConfig, applySettings } = await import('./box-config.js');
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Owners(unittest.TestCase):
    def test_what_settings_shows_comes_from_who_has_each_part(self):
        got = sj.run_node(self, OWNERS + r"""
const c = await readBoxConfig();
bots = false;
const alone = await readBoxConfig();
console.log(JSON.stringify({ yolo: c.settings.YOLO.value, name: c.settings.NAME.hostOnly, addons: c.addons, version: c.version, bot: [c.bot.id, c.bot.settings['bot.countdown'].value, c.bot.bots.length],
  alone: [alone.bot.id, alone.settings.TZ.value] }));
""")
        self.assertEqual(got, {"yolo": "1", "name": True, "addons": [{"name": "voice"}], "version": "1.0.0", "bot": ["ana", "4", 2], "alone": ["", "UTC"]})

    def test_each_change_goes_to_its_owner_as_the_setting_takes_it(self):
        got = sj.run_node(self, OWNERS + r"""
const c = await readBoxConfig();
await applySettings({ YOLO: '0', 'chat.keep_days': '7', 'voice.stt.vocabulary': '', TZ: '', 'bot.countdown': '9', 'bot.autoname': '0', 'bots.main': 'sysop' }, c);
await applySettings({ 'chat.keep_days': 'soon', YOLO: 'maybe' }, c);
console.log(JSON.stringify(said));
""")
        self.assertEqual(got, [
            ["/bots/v1", {"main_bot": "sysop"}], ["/bots/v1/bots/ana/settings", {"revision": "b7", "values": {"countdown": 9, "autoname": False}}],
            ["box", {"revision": "r1", "values": {"YOLO": False, "chat.keep_days": 7, "voice.stt.vocabulary": "", "TZ": None}}],
            ["box", {"revision": "r1", "values": {"chat.keep_days": "soon", "YOLO": "maybe"}}]], "what a setting does not take goes as it is: its owner says why not")

    def test_a_change_made_elsewhere_at_the_same_time_is_read_and_this_one_made_over_it(self):
        got = sj.run_node(self, OWNERS + r"""
const c = await readBoxConfig();
busy = 1;
await applySettings({ TZ: 'America/Sao_Paulo' }, c);
const first = said.splice(0).map((s) => s[1].revision);
busy = 9;
let why = '';
try { await applySettings({ TZ: 'UTC' }, c); } catch (err) { why = err.data.error; }
console.log(JSON.stringify({ first, tries: said.length, why }));
""")
        self.assertEqual(got, {"first": ["r1", "r2"], "tries": 3, "why": "changed_meanwhile"})


if __name__ == "__main__":
    unittest.main(verbosity=2)
