"""Settings > System > Box (public/app/settings-box.js) and the signs of a newer release outside Settings (box-update.js): the version
and its check, the update on offer as the card's main action with its changelog, Skip and Show it again, the ⋯ menu (each action
says what it does; arrows and Esc), the steps of an update, an update that switched nothing, and the host's command without the
warden.

Real programs: the page modules under node, on the stub page of test_settings_jobs.py and its fake fetch.
Run with: python3 -W error tests/fast/test_settings_box.py
"""
import os
import shutil
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import test_settings_jobs as sj  # noqa: E402  (only its stub page and runner: its test classes are not imported by name)

BOX = r"""
state.settingsOpen = true; state.settingsSection = 'system'; state.boxConfig = { health: [], mcp: [] };
const items = (n, kind) => Array.from({ length: n }, (_, i) => ({ kind, text: `${kind} ${i} with \`code\`` }));
const UPDATE = { current: '0.4.8', latest: '0.9.1', newer: true, checked: new Date().toISOString(), error: null,
  notes_url: 'https://example.org/releases/tag/v0.9.1', releases_url: 'https://example.org/releases',
  notes: [{ version: '0.9.1', date: '2026-12-20', items: [...items(3, 'fixed'), ...items(2, 'added')] },
          { version: '0.5.0', date: '2026-12-12', items: [...items(2, 'changed'), ...items(1, 'other')] }] };
state.box = { instance: 'g1', socket: '/run/w.sock', reachable: true, origin: null, checkout: null, version: '0.4.8',
  status: { warden: 'on', dev: false, image: { origin: 'release', current: 'registry.example/org/box@sha256:0bf90cc6a5a9a7234076c7687d73f308571a6c48' } },
  update: UPDATE, updatePrefs: { auto: true, skip: null } };
const box = await import('./settings-box.js');
const posts = () => calls.filter((c) => c.method === 'POST').map((c) => [c.url, c.body]);
const texts = (root) => root.all().map((e) => e.textContent).filter(Boolean);
"""


def run(test, body):
    return sj.run_node(test, BOX + body)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Card(unittest.TestCase):
    def test_an_update_on_offer_is_the_main_action_with_its_changelog_and_asks_twice(self):
        got = run(self, r"""
globalThis.answer = (m, url) => (url === '/api/box/update' && m === 'POST' ? { status: 202, body: { job: { id: 'u1', state: 'running', action: 'update', progress: '' } } } : { status: 200, body: state.box });
settings.renderSettingsBody();
const kinds = document.querySelectorAll('[data-kind]').map((li) => li.getAttribute('data-kind'));
const firstNote = document.querySelectorAll('.box-note-text')[0];
const before = { primary: byId('box-primary').className, update: byId('box-update').textContent, kinds,
  first: firstNote.children.map((c) => (c.tag === 'code' ? c.textContent : c.textContent)),
  more: byId('box-notes-more').textContent, ref: byId('box-ref').textContent };
await byId('box-update').click();
const armed = { text: byId('box-update').textContent, posted: posts().length };
await byId('box-update').click(); await tick(5);
console.log(JSON.stringify({ before, armed, posted: posts() }));
""")
        self.assertEqual(got["before"]["primary"], "sbtn-ghost", "Restart steps back while an update is on offer")
        self.assertEqual(got["before"]["update"], "Update and restart")
        self.assertEqual(got["before"]["kinds"], ["added", "added", "changed", "changed", "fixed"], "the newest first, in kind order")
        self.assertEqual(got["before"]["first"], ["Added 0 with ", "code"], "a capital first, `code` as <code>")
        self.assertEqual(got["before"]["more"], "and 3 more changes")
        self.assertEqual(got["before"]["ref"], "sha256:0bf90cc6a5a9")
        self.assertEqual(got["armed"], {"text": "Confirm: sessions end", "posted": 0})
        self.assertEqual(got["posted"], [["/api/box/update", {}]])

    def test_skip_takes_the_offer_away_and_show_it_again_brings_it_back(self):
        got = run(self, r"""
let prefs = { auto: true, skip: null };
globalThis.answer = (m, url, body) => {
  if (url === '/api/box/update-prefs') { const b = calls[calls.length - 1].body; prefs = { ...prefs, ...b }; return { status: 200, body: { ...UPDATE, prefs } }; }
  return { status: 200, body: state.box };
};
settings.renderSettingsBody();
await byId('box-skip').click(); await tick(5);
const skipped = { offer: Boolean(byId('box-update')), primary: byId('box-primary').className,
  line: texts(document.body).some((x) => x === '0.9.1 skipped') };
await byId('box-unskip').click(); await tick(5);
console.log(JSON.stringify({ skipped, posted: posts(), back: Boolean(byId('box-update')) }));
""")
        self.assertEqual(got["skipped"], {"offer": False, "primary": "sbtn-primary", "line": True})
        self.assertEqual(got["posted"], [["/api/box/update-prefs", {"skip": "0.9.1"}], ["/api/box/update-prefs", {"skip": None}]])
        self.assertTrue(got["back"])

    def test_the_menu_says_what_each_action_does_moves_with_the_arrows_and_closes_on_esc(self):
        got = run(self, r"""
state.box.update = { ...UPDATE, newer: false, latest: '0.4.8', notes: [] };
state.box.status.dev = true;
settings.renderSettingsBody();
await byId('box-more').click();
const menu = byId('box-menu');
const entries = menu.querySelectorAll('[role="menuitem"]').map((b) => [b.id, b.children.map((c) => c.textContent)]);
const first = document.activeElement && document.activeElement.id;
await menu.fire('keydown', { key: 'ArrowDown', currentTarget: menu });
const second = document.activeElement.id;
await menu.fire('keydown', { key: 'ArrowDown', currentTarget: menu });
const wrapped = document.activeElement.id;
await menu.fire('keydown', { key: 'Escape', currentTarget: menu });
const closed = { open: Boolean(byId('box-menu')), focus: document.activeElement.id, expanded: byId('box-more').getAttribute('aria-expanded') };
// the page's Esc of Settings asks the menu first: it closes the menu, and only the next one closes Settings
const { actions } = await import('./state.js');
await byId('box-more').click();
const esc = [actions.settingsEscape(), Boolean(byId('box-menu')), actions.settingsEscape()];
console.log(JSON.stringify({ entries, first, second, wrapped, closed, esc }));
""")
        self.assertEqual([e[0] for e in got["entries"]], ["box-reset", "box-from-open"])
        self.assertEqual(got["entries"][0][1][0], "Recreate the box")
        self.assertIn("Recreates the container from its image", got["entries"][0][1][1])
        self.assertEqual((got["first"], got["second"], got["wrapped"]), ("box-reset", "box-from-open", "box-reset"))
        self.assertEqual(got["closed"], {"open": False, "focus": "box-more", "expanded": "false"})
        self.assertEqual(got["esc"], [True, False, False])

    def test_the_automatic_check_is_a_checkbox_of_the_menu(self):
        got = run(self, r"""
globalThis.answer = (m, url) => (url === '/api/box/update-prefs' ? { status: 200, body: { ...UPDATE, prefs: { auto: false, skip: null } } } : { status: 200, body: state.box });
settings.renderSettingsBody();
const was = byId('box-auto') && byId('box-auto').getAttribute('aria-checked');
await byId('box-auto').click(); await tick(5);
console.log(JSON.stringify({ was, posted: posts(), now: byId('box-auto') && byId('box-auto').getAttribute('aria-checked') }));
""")
        self.assertEqual(got["was"], "true")
        self.assertEqual(got["posted"], [["/api/box/update-prefs", {"auto": False}]])
        self.assertEqual(got["now"], "false")

    def test_without_the_warden_the_offer_gives_the_host_commands(self):
        got = run(self, r"""
state.box.socket = false; state.box.status.warden = 'off';
settings.renderSettingsBody();
console.log(JSON.stringify({ button: Boolean(byId('box-update')), cmds: document.querySelectorAll('.code-box').map((p) => p.textContent) }));
""")
        self.assertFalse(got["button"])
        self.assertEqual(got["cmds"], ["swarmbox update --latest && swarmbox reset", "swarmbox restart"])

    def test_the_steps_of_an_update_follow_the_wardens_progress(self):
        got = run(self, r"""
state.boxBusy = { verb: 'update' };
const seen = [];
for (const line of ['accepted: update', 'load: downloading the newest release', 'load: switching to 0.9.1', 'switch: checking the Web Studio']) {
  state.boxProgress = line;
  settings.renderSettingsBody();
  seen.push(document.querySelectorAll('[aria-current="step"]').map((li) => li.children[1].textContent)[0]);
}
console.log(JSON.stringify({ seen }));
""")
        self.assertEqual(got["seen"], ["Download", "Download", "Switch", "Check"])

    def test_an_update_that_switched_nothing_says_so_and_waits_for_no_switch(self):
        got = run(self, r"""
globalThis.answer = (m, url) => (url.startsWith('/api/jobs/')
  ? { status: 200, body: { id: 'u1', state: 'ok', action: 'update', message: 'swarmbox-box: done\nswarmbox-box: unchanged: the box already runs the newest release (0.4.8)', result: { verb: 'update', unchanged: true } } }
  : { status: 200, body: state.box });
settings.renderSettingsBody();
const follow = box.followBoxJob({ id: 'u1', state: 'running', action: 'update', progress: '' });
await step(); await follow; await tick(5);
console.log(JSON.stringify({ msg: state.boxMessage, busy: state.boxBusy, overlay: byId('conn-card')?.dataset.state === 'restart', reloaded: Boolean(globalThis.reloaded) }));
""")
        self.assertEqual(got["msg"], {"tone": "ok", "text": "The box already runs the newest release (0.4.8): nothing changed."})
        self.assertEqual((got["busy"], got["overlay"], got["reloaded"]), (None, False, False))

    def test_a_refusal_that_only_asks_to_wait_is_said_in_the_pages_words(self):
        got = run(self, r"""
const ends = { rate: 'swarmbox-box: refused (rate-limited): one request a minute; try again in 38 s',
  busy: 'swarmbox-box: refused (busy): another request of this box is running', other: 'swarmbox-box: refused (unknown-verb): no' };
const said = {};
for (const [k, message] of Object.entries(ends)) {
  globalThis.answer = (m, url) => (url.startsWith('/api/jobs/')
    ? { status: 200, body: { id: 'u1', state: 'error', action: 'update', message, error: message } }
    : { status: 200, body: state.box });
  const follow = box.followBoxJob({ id: 'u1', state: 'running', action: 'update', progress: '' });
  await step(); await follow; await tick(5);
  said[k] = state.boxMessage.text;
}
console.log(JSON.stringify(said));
""")
        self.assertEqual(got["rate"], "The box takes one request a minute: try again in 38 s.")
        self.assertEqual(got["busy"], "The box is already busy with another request: try again when it ends.")
        self.assertIn("unknown-verb", got["other"], "any other refusal keeps the warden's words")

    def test_the_page_comes_back_on_settings_system_when_it_was_open_there(self):
        got = run(self, r"""
const went = [];
for (const open of [true, false]) {
  globalThis.reloaded = false; globalThis.replaced = null;
  window.location = { pathname: '/', search: '?lang=pt', hash: '#t1', reload() { globalThis.reloaded = true; }, replace(u) { globalThis.replaced = u; } };
  state.settingsOpen = open; state.boxBusy = null;
  globalThis.answer = (m, url) => (url.startsWith('/api/jobs/') ? { status: 404, body: {} } : { status: 200, body: { ...state.box, instance: 'g2' } });
  box.followBoxJob({ id: 'u1', state: 'running', action: 'update', progress: '' });
  await step(); await tick(40);
  went.push([globalThis.replaced, globalThis.reloaded]);
}
console.log(JSON.stringify({ went }));
""")
        self.assertEqual(got["went"], [["/?lang=pt&settings=system#t1", False], [None, True]])

    def test_a_failed_or_rolled_back_update_is_told_once_by_the_card_in_the_pages_words(self):
        got = run(self, r"""
const said = {};
for (const [phase, message] of [['failed', 'cannot update: no network; nothing was changed'], ['rolled-back', 'the box did not come up on the new image']]) {
  const job = { verb: 'update', phase, message };
  globalThis.answer = (m, url) => (url.startsWith('/api/jobs/')
    ? { status: 200, body: { id: 'u1', state: 'error', action: 'update', message: `swarmbox-box: accepted: update\nswarmbox-box: ${phase}: ${message}` } }
    : { status: 200, body: { ...state.box, status: { ...state.box.status, job } } });
  state.boxMessage = null;
  const follow = box.followBoxJob({ id: 'u1', state: 'running', action: 'update', progress: '' });
  await step(); await follow; await tick(20);
  said[phase] = { message: state.boxMessage, card: texts(document.body).filter((x) => /update|release|went back/i.test(x) && x.length > 30) };
}
console.log(JSON.stringify(said));
""")
        self.assertIsNone(got["failed"]["message"], "no second copy under the card")
        self.assertIn("The update failed, and the box was not touched: cannot update: no network; nothing was changed", got["failed"]["card"])
        self.assertIsNone(got["rolled-back"]["message"])
        self.assertIn("The new release did not come up, so the box went back to 0.4.8 by itself.", got["rolled-back"]["card"])

    def test_back_on_the_new_box_the_card_follows_the_wardens_check_to_its_end(self):
        got = run(self, r"""
globalThis.localStorage = { getItem: () => null, setItem() {} };
const at = (phase, message) => ({ ...state.box, version: '0.9.1', update: { ...UPDATE, current: '0.9.1', newer: false },
  status: { ...state.box.status, job: { verb: 'update', phase, message, finished: phase === 'done' ? new Date().toISOString() : null } } });
let ended = false;
globalThis.answer = (m, url) => (url.startsWith('/api/box') ? { status: 200, body: ended ? at('done', 'update done') : at('switch', 'checking the Web Studio') } : { status: 404, body: {} });
await box.loadBox(true); await tick(20);
const during = { busy: state.boxBusy && state.boxBusy.verb, step: (document.querySelectorAll('[aria-current="step"]')[0] || { children: [{}, { textContent: null }] }).children[1].textContent };
ended = true;
await tick(60);
const after = { busy: state.boxBusy, updated: Boolean(document.querySelector('.box-updated')) };
console.log(JSON.stringify({ during, after }));
""")
        self.assertEqual(got["during"], {"busy": "update", "step": "Check"})
        self.assertEqual(got["after"], {"busy": None, "updated": True})

    def test_a_release_that_did_not_come_up_here_is_offered_as_such_with_skip_first(self):
        got = run(self, r"""
state.box = { ...state.box, update: { ...UPDATE, failed: '0.9.1' },
  status: { ...state.box.status, job: { verb: 'update', phase: 'rolled-back', target: '0.9.1', message: 'the box did not come up' } } };
settings.renderSettingsBody();
const region = document.querySelector('.box-update');
const actions = document.querySelector('.box-update-actions').children.filter((c) => c.tag === 'button').map((b) => [b.id, b.className, b.textContent]);
console.log(JSON.stringify({ cls: region.className, badge: region.querySelector('.s-badge').textContent, said: byId('box-update-failed').textContent,
  actions, fine: Boolean(document.querySelector('.box-update-fine')), status: texts(document.querySelector('.box-status')).join(''),
  note: texts(document.body).some((x) => x.startsWith('The new release did not come up')) }));
""")
        self.assertEqual(got["cls"], "s-row s-row-col box-update is-failed")
        self.assertEqual(got["badge"], "did not come up")
        self.assertIn("went back to 0.4.8 by itself and nothing was lost", got["said"])
        self.assertEqual(got["actions"], [["box-skip", "sbtn-primary", "Skip this release"], ["box-update", "sbtn-ghost", "Try again"]])
        self.assertFalse(got["fine"], "no promise of a rollback under a release that just needed one")
        self.assertIn("0.9.1 did not come up here", got["status"])
        self.assertFalse(got["note"], "the offer tells the rollback: no second line for it")


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Signs(unittest.TestCase):
    def test_the_settings_buttons_carry_the_news_until_the_release_is_skipped(self):
        got = sj.run_node(self, r"""
const btn = document.body.appendChild(document.createElement('button'));
btn.setAttribute('data-open-settings', '');
const { applyBoxUpdate, updateOffered } = await import('./box-update.js');
const u = { newer: true, latest: '0.9.1', prefs: { auto: true, skip: null } };
applyBoxUpdate(u);
const on = [btn.getAttribute('aria-description'), btn.querySelectorAll('.update-dot').length];
applyBoxUpdate({ ...u, prefs: { auto: true, skip: '0.9.1' } });
const off = [btn.getAttribute('aria-description'), btn.querySelectorAll('.update-dot').length];
applyBoxUpdate({ ...u, failed: '0.9.1' });
const failed = [btn.getAttribute('aria-description'), btn.querySelectorAll('.update-dot').length];
console.log(JSON.stringify({ on, off, failed, offered: [updateOffered(u), updateOffered({ ...u, newer: false }), updateOffered(null), updateOffered({ ...u, failed: '0.9.1' }), updateOffered({ ...u, failed: '0.9.0' })] }));
""")
        self.assertEqual(got["on"], ["SwarmBox 0.9.1 is out", 1])
        self.assertEqual(got["off"], [None, 0])
        self.assertEqual(got["failed"], [None, 0], "a release that did not come up here is no news")
        self.assertEqual(got["offered"], [True, False, False, False, True])


if __name__ == "__main__":
    unittest.main()
