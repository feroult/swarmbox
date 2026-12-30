"""A tab that fails to launch says why, an error toast is not replaced by a confirmation, and the new-agent dialog tells a folder it
can't read from an empty one, drops a result that comes back after it closed, and makes a New folder only when the agent starts
(web/app/ui-chrome.js, web/app/new-agent.js).

Real programs: the page modules under node, on a stub page (elements with attributes, children, listeners and simple selectors) and a
fake fetch that answers from `globalThis.answer(method, url)`: a status and a body, a promise of one (a slow answer), or null when the
network fails.
Run with: python3 -W error tests/fast/test_spawn_and_toasts.py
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

PAGE = r"""
class El {
  constructor(tag) { this.tag = tag; this.children = []; this.parent = null; this.attrs = {}; this.listeners = {}; this.dataset = {};
    this.style = { setProperty() {} }; this.className = ''; this.textContent = ''; this.title = ''; this.disabled = false; }
  set id(v) { this.attrs.id = String(v); } get id() { return this.attrs.id || ''; }
  setAttribute(k, v) { this.attrs[k] = String(v); }
  getAttribute(k) { return k in this.attrs ? this.attrs[k] : null; }
  removeAttribute(k) { delete this.attrs[k]; }
  hasAttribute(k) { return k in this.attrs; }
  get classList() { const el = this; return {
    contains: (c) => el.className.split(' ').includes(c),
    add: (...cs) => { for (const c of cs) if (!el.classList.contains(c)) el.className = (el.className + ' ' + c).trim(); },
    remove: (...cs) => { el.className = el.className.split(' ').filter((x) => !cs.includes(x)).join(' '); },
    toggle: (c, on) => (on ? el.classList.add(c) : el.classList.remove(c)) }; }
  set innerHTML(v) { for (const c of this.children) c.parent = null; this.children = []; } get innerHTML() { return ''; }
  get firstChild() { return this.children[0] || null; }
  get text() { return this.textContent + this.children.map((c) => c.text).join(''); }
  append(...ns) { for (const n of ns) this.appendChild(typeof n === 'string' ? Object.assign(new El('#text'), { textContent: n }) : n); }
  appendChild(n) { if (n.parent) n.parent.children = n.parent.children.filter((c) => c !== n); n.parent = this; this.children.push(n); return n; }
  replaceWith(n) { const p = this.parent; if (!p) return; const i = p.children.indexOf(this); p.children[i] = n; n.parent = p; this.parent = null; }
  remove() { if (this.parent) this.parent.children = this.parent.children.filter((c) => c !== this); this.parent = null; }
  contains(n) { for (let x = n; x; x = x.parent) if (x === this) return true; return false; }
  closest(sel) { for (let x = this; x; x = x.parent) if (x.matches && x.matches(sel)) return x; return null; }
  addEventListener(type, fn) { (this.listeners[type] ||= []).push(fn); }
  removeEventListener() {}
  fire(type, ev = {}) { const e = { preventDefault() {}, stopPropagation() {}, target: this, ...ev };
    return Promise.all((this.listeners[type] || []).map((fn) => fn(e))); }
  click() { return this.fire('click'); }
  focus() { document.activeElement = this; }
  blur() { document.activeElement = document.body; }
  scrollIntoView() {}
  getBoundingClientRect() { return { left: 0, top: 0, right: 0, bottom: 0, width: 0, height: 0 }; }
  all() { return this.children.flatMap((c) => [c, ...c.all()]); }
  matches(sel) { return sel.split(',').some((s) => {
    s = s.trim();
    const m = s.match(/^(?:\.([\w-]+))?(?:\.([\w-]+))?((?:\[[\w-]+(?:="[^"]*")?\])*)$/);
    if (!m) return false;
    if (m[1] && !this.classList.contains(m[1])) return false;
    if (m[2] && !this.classList.contains(m[2])) return false;
    for (const [, k, v] of (m[3] || '').matchAll(/\[([\w-]+)(?:="([^"]*)")?\]/g)) {
      if (!(k in this.attrs) || (v !== undefined && this.attrs[k] !== v)) return false;
    }
    return Boolean(m[1] || m[3]);
  }); }
  querySelector(sel) { return this.querySelectorAll(sel)[0] || null; }
  querySelectorAll(sel) {
    const direct = sel.match(/^:scope > (.+)$/);
    if (direct) return this.children.filter((c) => c.matches(direct[1]));
    const parts = sel.split(' ').filter(Boolean);
    let found = this.all().filter((e) => e.matches(parts[0]));
    for (const p of parts.slice(1)) found = found.flatMap((e) => e.all().filter((x) => x.matches(p)));
    return found; }
}
const docListeners = {};
globalThis.document = {
  createElement: (t) => new El(t), createTextNode: (t) => Object.assign(new El('#text'), { textContent: t }),
  body: new El('body'), activeElement: null, visibilityState: 'visible',
  getElementById: (id) => document.body.all().find((e) => e.id === id) || null,
  querySelector: (sel) => document.body.querySelector(sel),
  querySelectorAll: (sel) => document.body.querySelectorAll(sel),
  addEventListener: (type, fn) => { (docListeners[type] ||= []).push(fn); },
  removeEventListener: (type, fn) => { docListeners[type] = (docListeners[type] || []).filter((f) => f !== fn); },
  key: (key) => { for (const fn of docListeners.keydown || []) fn({ key, preventDefault() {}, stopPropagation() {} }); },
};
globalThis.window = { innerWidth: 1280, innerHeight: 860, addEventListener() {} };
globalThis.requestAnimationFrame = (fn) => fn();
const calls = [];
globalThis.answer = () => ({ status: 200, body: {} });
globalThis.fetch = async (url, opts = {}) => {
  const method = opts.method || 'GET';
  calls.push(`${method} ${url}`);
  const a = await globalThis.answer(method, url);
  if (!a) throw new TypeError('Failed to fetch');
  return { ok: a.status >= 200 && a.status < 300, status: a.status, json: async () => a.body };
};
let unhandled = 0;
process.on('unhandledRejection', () => { unhandled += 1; });
let _now = 1_800_000_000_000;
let _tseq = 0;
let _timers = [];
globalThis.setTimeout = (fn, ms = 0, ...a) => {
  const t = { id: ++_tseq, fn: () => fn(...a), at: _now + Math.max(0, ms) };
  _timers.push(t);
  return t.id;
};
globalThis.clearTimeout = (id) => { _timers = _timers.filter((t) => t.id !== id); };
const tick = async (ms = 0) => {
  const end = _now + ms;
  for (;;) {
    for (let i = 0; i < 12; i += 1) await Promise.resolve();
    await new Promise((r) => setImmediate(r));
    const due = _timers.filter((t) => t.at <= end).sort((a, b) => a.at - b.at || a.id - b.id)[0];
    if (!due) break;
    _timers = _timers.filter((t) => t !== due);
    _now = Math.max(_now, due.at);
    due.fn();
  }
  _now = end;
  for (let i = 0; i < 12; i += 1) await Promise.resolve();
  await new Promise((r) => setImmediate(r));
};
const { state, dom } = await import('./state.js');
dom.termToastEl = document.body.appendChild(new El('div'));
dom.popoverBackdropEl = document.body.appendChild(new El('div'));
dom.popoverEl = dom.popoverBackdropEl.appendChild(new El('div'));
const toast = () => ({ text: dom.termToastEl.textContent, tone: dom.termToastEl.dataset.tone || '',
  visible: dom.termToastEl.classList.contains('visible') });
const ui = await import('./ui-chrome.js');
"""


def run_node(test, body):
    script = PAGE + body + "\nprocess.exit(0);\n"
    r = run_node_script(script, cwd=APP, timeout=30)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout.strip().splitlines()[-1])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class LaunchFailure(unittest.TestCase):
    def test_what_is_refused_or_unreachable_is_said_in_words(self):
        got = run_node(self, r"""
const { change } = await import('./box-tabs.js');
const out = {};
const go = async (a) => { ui.showTermToast(''); globalThis.answer = a; const v = await ui.tried(() => change('POST', '', {}), 'chrome.spawn_failed'); return [v, toast()]; };
out.refused = await go(() => ({ status: 404, body: { error: { code: 'folder_gone', message: 'no such folder' } } }));
out.bare = await go(() => ({ status: 500, body: null }));
out.network = await go(() => null);
out.ok = await go(() => ({ status: 200, body: { done: true } }));
await tick();
out.unhandled = unhandled;
console.log(JSON.stringify(out));
""")
        self.assertEqual(got["refused"], [None, {"text": "Its folder is gone.", "tone": "error", "visible": True}])
        self.assertEqual(got["bare"], [None, {"text": "Could not start the tab.", "tone": "error", "visible": True}])
        self.assertEqual(got["network"], got["bare"])
        self.assertEqual((got["ok"][0], got["ok"][1]["visible"], got["unhandled"]), ({"done": True}, False, 0))


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class ToastHeldAndKept(unittest.TestCase):
    def test_an_error_stays_over_a_confirmation_waits_while_hovered_and_closes_with_esc(self):
        got = run_node(self, r"""
const out = {};
ui.showTermToast('Could not rename the session.', 'error', 40);
ui.showTermToast('Copied ~/a', 'ok', 1800);
out.kept = toast();
dom.termToastEl.fire('pointerenter');
await tick(80);
out.held = toast().visible;
document.key('Escape');
out.waited = toast();
ui.showTermToast('Push failed', 'error', 0);
out.replaced = toast().text;
document.key('Escape');
out.esc = toast().visible;
console.log(JSON.stringify(out));
""")
        self.assertEqual(got["kept"], {"text": "Could not rename the session.", "tone": "error", "visible": True})
        self.assertTrue(got["held"])
        self.assertEqual(got["waited"], {"text": "Copied ~/a", "tone": "ok", "visible": True})
        self.assertEqual(got["replaced"], "Push failed")
        self.assertFalse(got["esc"])


# The dialog's answers: two repositories, a home, and a folder whose Git check is held until the test lets it go.
DIALOG = r"""
state.serverHomeDir = '/srv/home';
state.installedAgents = [{ id: 'claude', name: 'Claude Code', default: true }];
let release = null;
const held = new Promise((r) => { release = r; });
let dirs = () => null;
const said = (state) => ({ status: 200, body: { state } });
const refused = (status, code, message = '') => ({ status, body: { error: { code, message } } });
globalThis.answer = (method, url) => {
  if (url === '/box/v1/repositories') return said({ repositories: [{ path: '/srv/home/shop', name: 'shop', branch: 'main', parts: [] }] });
  if (url === '/box/v1/folders') return said({ home: '/srv/home', recent: [] });
  if (url.startsWith('/box/v1/folders/in')) return dirs(url);
  if (url.includes('path=%2Fsrv%2Fhome%2Fshop')) return held.then(() => said({ repository: { root: '/srv/home/shop', name: 'shop' }, worktree: '/srv/home/shop', branch: 'main', here: [], beside: [], when: 'ask' }));
  if (url.startsWith('/box/v1/repositories/check')) return said({ repository: null, here: [], beside: [], when: 'ask' });
  return refused(404, 'not_found');
};
const { openNewAgentPopover } = await import('./new-agent.js');
const nag = () => dom.popoverEl.querySelector('.nag');
const notes = () => { const n = nag() && nag().querySelector('[role="status"]'); return n ? n.text : ''; };
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class NewAgentDialog(unittest.TestCase):
    def test_a_check_that_answers_after_the_dialog_closed_changes_nothing(self):
        got = run_node(self, DIALOG + r"""
const opening = openNewAgentPopover(false, '', { showProjectPicker: true });
const atOnce = nag() && nag().getAttribute('aria-busy');
await opening;
const row = nag().querySelectorAll('.nag-row').find((r) => r.dataset.path === '/srv/home/shop');
row.click();
const busy = [row.getAttribute('aria-busy'), row.text.includes('Checking…')];
ui.closePopover();
const other = new El('div');
other.className = 'other-pop';
ui.openPopover(other);
release();
await tick(10);
console.log(JSON.stringify({ atOnce, busy, stillOther: dom.popoverEl.contains(other), dialog: Boolean(nag()) }));
""")
        self.assertEqual(got, {"atOnce": "true", "busy": ["true", True], "stillOther": True, "dialog": False})

    def test_a_folder_that_cannot_be_read_says_so_with_retry_and_a_typed_path_that_is_not_there_says_not_found(self):
        got = run_node(self, DIALOG + r"""
const out = {};
await openNewAgentPopover(false, '', { showProjectPicker: true, browseFrom: '/srv/home/locked' });
await tick(10);
out.failed = notes();
dirs = () => said({ path: '/srv/home/locked', folders: [], self: null });
nag().querySelector('.nag-link').click();
await tick(10);
out.retried = notes();
out.listHasOnlyOptions = nag().querySelector('[role="listbox"]').children.every((c) => c.getAttribute('role') === 'option' || c.getAttribute('role') === 'group');
// back to the palette, then a typed path that is not there
dirs = () => refused(404, 'not_a_folder');
// up to ~, and up from ~ to the palette
for (let i = 0; i < 2; i += 1) { await nag().querySelector('.nag-crumb.is-back').click(); await tick(10); }
const field = nag().querySelector('.nag-input');
field.value = '~/nope';
await field.fire('input');
nag().querySelectorAll('.nag-row').find((r) => r.dataset.path === '/srv/home/nope').click();
await tick(10);
out.notFound = [notes(), nag().dataset.stage];
console.log(JSON.stringify(out));
""")
        self.assertEqual(got["failed"], "Can't read this folder. Retry")
        self.assertEqual(got["retried"], "No subfolders")
        self.assertTrue(got["listHasOnlyOptions"])
        self.assertEqual(got["notFound"], ["Not found: ~/nope", "where"])


# New folder: `create` of the box's folders answered by `made` (its bodies kept), the launches kept instead of started
NEW_FOLDER = r"""
const { actions } = await import('./state.js');
const spawned = [];
actions.spawnTab = (preset, o) => { spawned.push([preset, o.cwd, o.agent]); };
const bodies = [];
const pageFetch = globalThis.fetch;
globalThis.fetch = (url, opts = {}) => { if (opts.body) { const { action, target, args } = JSON.parse(opts.body); bodies.push([action, target, args]); } return pageFetch(url, opts); };
let made = () => ({ status: 200, body: { result: {} } });
const dialogAnswer = globalThis.answer;
globalThis.answer = (method, url) => (url === '/box/v1/folders/actions' ? made() : dialogAnswer(method, url));
// the shop is there, nothing else is
dirs = (url) => (url.includes('shop') ? said({ path: '/srv/home/shop', folders: [], self: null }) : refused(404, 'not_a_folder'));
const nameField = () => nag().querySelector('.nag-new-input');
const newRows = () => nag().querySelectorAll('.nag-row').filter((r) => r.classList.contains('is-new'));
"""

class NewFolder(unittest.TestCase):
    def test_a_typed_name_offers_a_new_folder_refuses_one_already_there_and_makes_it_with_git_init_when_the_agent_starts(self):
        got = run_node(self, DIALOG + NEW_FOLDER + r"""
const out = {};
await openNewAgentPopover(false, '', { showProjectPicker: true });
const field = nag().querySelector('.nag-input');
field.value = 'shop';
await field.fire('input');
out.row = newRows().map((r) => r.text);
await newRows()[0].click();
out.rowWhileOpen = newRows().length;
out.prefilled = nameField().value;
await nameField().fire('keydown', { key: 'Enter' });
await tick(10);
out.there = [nag().querySelector('.nag-new-sub').text, nag().dataset.stage];
nameField().value = 'fresh';
await nameField().fire('input');
await nameField().fire('keydown', { key: 'Enter' });
await tick(10);
out.launch = [nag().dataset.stage, nag().querySelector('.nag-where').text, nag().querySelector('.nag-cta').text];
out.madeBefore = bodies.length;
await nag().querySelector('.nag-cta').click();
await tick(10);
out.made = bodies;
out.spawned = spawned;
out.closed = !nag();
console.log(JSON.stringify(out));
""")
        self.assertEqual(got["row"], ["New folder shopin ~"])
        self.assertEqual(got["rowWhileOpen"], 0)
        self.assertEqual(got["prefilled"], "shop")
        self.assertEqual(got["there"], ["~/shop is already there · Open it git init", "where"])
        self.assertEqual(got["launch"], ["launch", "freshnew~/ · created when it startsEdit", "Create the folder and start Claude Code↵"])
        self.assertEqual(got["madeBefore"], 0)
        self.assertEqual(got["made"], [["create", "/srv/home/fresh", {"git": True}]])
        self.assertEqual(got["spawned"], [["agent", "/srv/home/fresh", "claude"]])
        self.assertTrue(got["closed"])

    def test_a_typed_path_that_is_not_there_becomes_create_and_a_folder_that_cannot_be_made_keeps_the_dialog_with_why(self):
        got = run_node(self, DIALOG + NEW_FOLDER + r"""
const out = {};
made = () => refused(403, 'folder_failed', "the folder could not be made: EACCES: permission denied, mkdir '/srv/home/locked'");
await openNewAgentPopover(false, '', { showProjectPicker: true });
const field = nag().querySelector('.nag-input');
field.value = '~/locked/app';
await field.fire('input');
out.before = nag().querySelectorAll('.nag-row').map((r) => r.text);
await tick(260);
const create = newRows()[0];
out.after = create.text;
await create.click();
out.form = [nag().querySelector('.nag-new-parent').text, nameField().value];
await nameField().fire('keydown', { key: 'Enter' });
await tick(10);
await nag().querySelector('.nag-cta').click();
await tick(10);
out.failed = [nag().dataset.stage, nag().querySelector('.nag-warn').text];
out.spawned = spawned;
console.log(JSON.stringify(out));
""")
        self.assertEqual(got["before"], ["Open ~/locked/app›"])
        self.assertEqual(got["after"], "Create ~/locked/app")
        self.assertEqual(got["form"], ["~/locked/", "app"])
        self.assertEqual(got["failed"], ["launch", "The folder could not be made: permission denied, mkdir '/srv/home/locked'"])
        self.assertEqual(got["spawned"], [])

# The + of a repository group: the check says an agent works in another checkout of it (`beside`), with a mode and a set of agents.
PARALLEL = r"""
const { actions } = await import('./state.js');
const spawned = [];
actions.spawnTab = (kind, o) => { spawned.push(o.worktree_choice || null); };
let mode = 'ask';
let others = [{ session: 'ses_1', tab: 't1', title: 'wt agent', agent: 'claude', state: 'working' }];
globalThis.answer = (method, url) => (url.startsWith('/box/v1/repositories/check')
  ? { status: 200, body: { state: { repository: { root: '/srv/shop', name: 'shop' }, worktree: '/srv/shop', branch: 'main', parts: [], here: [], beside: others, when: mode } } }
  : { status: 404, body: {} });
const { openNewAgentPopover } = await import('./new-agent.js');
const choice = async () => {
  await openNewAgentPopover(false, '/srv/shop');
  const on = dom.popoverEl.querySelector('.nag-seg-btn.is-on');
  const got = on ? on.dataset.choice : (spawned.length ? `spawned:${spawned.pop()}` : 'none');
  ui.closePopover();
  return got;
};
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class NewAgentInABusyRepository(unittest.TestCase):
    def test_an_agent_in_another_checkout_makes_new_worktree_the_default_unless_worktrees_are_off(self):
        got = run_node(self, PARALLEL + r"""
state.installedAgents = [{ id: 'claude', name: 'Claude Code', default: true }, { id: 'codex', name: 'Codex' }];
const out = { busy: await choice() };
mode = 'off'; out.off = await choice();
mode = 'ask'; others = []; out.idle = await choice();
console.log(JSON.stringify(out));
""")
        self.assertEqual(got, {"busy": "new", "off": "same", "idle": "same"})

    def test_with_one_agent_ask_opens_the_dialog_and_auto_starts_it_in_a_worktree(self):
        got = run_node(self, PARALLEL + r"""
state.installedAgents = [{ id: 'claude', name: 'Claude Code', default: true }];
const out = { ask: await choice() };
mode = 'auto'; out.auto = await choice();
mode = 'ask'; others = []; out.idle = await choice();
console.log(JSON.stringify(out));
""")
        self.assertEqual(got, {"ask": "new", "auto": "spawned:new", "idle": "spawned:null"})


if __name__ == "__main__":
    unittest.main()
