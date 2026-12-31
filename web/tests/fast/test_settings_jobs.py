"""A job that runs in Settings does not take the form away (web/app/settings.js, settings-box.js, settings-packages.js, jobs.js):
its progress lines change their own text in place and the section is redrawn only when the job starts or ends; a redraw that does
happen gives the focus (and a text field's caret) back; Build from a checkout asks twice; the results are status rows; a running
job of the packages is followed as it is, not as the button just pressed.

Real programs: the page modules under node, on a stub page (elements with attributes, children, listeners and a value with a
selection) and a fake fetch that answers each case's job; the timers run 1000 times faster.
Run with: python3 -W error tests/fast/test_settings_jobs.py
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
    this.style = { setProperty() {} }; this.className = ''; this.textContent = ''; this.tabIndex = -1; this.isConnected = true;
    this._value = null; this.selectionStart = null; this.selectionEnd = null; this.selectionDirection = null; }
  set id(v) { this.attrs.id = String(v); } get id() { return this.attrs.id || ''; }
  get value() { return this._value !== null ? this._value : (this.attrs.value || ''); } set value(v) { this._value = String(v); }
  get disabled() { return 'disabled' in this.attrs; } set disabled(v) { if (v) this.attrs.disabled = 'disabled'; else delete this.attrs.disabled; }
  setSelectionRange(a, b, d) { this.selectionStart = a; this.selectionEnd = b; this.selectionDirection = d; }
  setAttribute(k, v) { if (k === 'tabindex') this.tabIndex = Number(v); this.attrs[k] = String(v); }
  getAttribute(k) { return k in this.attrs ? this.attrs[k] : null; }
  removeAttribute(k) { delete this.attrs[k]; }
  hasAttribute(k) { return k in this.attrs; }
  get classList() { const el = this; return {
    contains: (c) => el.className.split(' ').includes(c),
    add: (c) => { if (!el.classList.contains(c)) el.className = (el.className + ' ' + c).trim(); },
    remove: (c) => { el.className = el.className.split(' ').filter((x) => x !== c).join(' '); },
    toggle: (c, on) => (on ? el.classList.add(c) : el.classList.remove(c)) }; }
  set innerHTML(v) { globalThis.redraws += 1; for (const c of this.children) c.parent = null; this.children = []; }
  get innerHTML() { return ''; }
  get firstChild() { return this.children[0] || null; }
  append(...ns) { for (const n of ns) this.appendChild(typeof n === 'string' ? Object.assign(new El('#text'), { textContent: n }) : n); }
  appendChild(n) { if (n.tag === '#frag') { for (const c of [...n.children]) this.appendChild(c); return n; } n.parent = this; this.children.push(n); return n; }
  prepend(n) { n.parent = this; this.children.unshift(n); }
  replaceChildren(...ns) { this.children = []; this.append(...ns); }
  remove() { if (this.parent) this.parent.children = this.parent.children.filter((c) => c !== this); this.parent = null; }
  contains(n) { for (let x = n; x; x = x.parent) if (x === this) return true; return false; }
  closest() { return null; }
  addEventListener(type, fn) { (this.listeners[type] ||= []).push(fn); }
  removeEventListener() {}
  fire(type, ev = {}) { const e = { preventDefault() {}, stopPropagation() {}, target: this, currentTarget: this, ...ev };
    return Promise.all((this.listeners[type] || []).map((fn) => fn(e))); }
  click() { return this.fire('click'); }
  focus() { document.activeElement = this; }
  scrollIntoView() {}
  getBoundingClientRect() { return { left: 0, top: 0, right: 0, bottom: 0, width: 0, height: 0 }; }
  all() { return this.children.flatMap((c) => [c, ...c.all()]); }
  matches(sel) { return sel.split(',').some((s) => {
    s = s.trim();
    const m = s.match(/^(?:\.([\w-]+))?((?:\[[\w-]+(?:="[^"]*")?\])*)$/);
    if (!m) return false;
    if (m[1] && !this.classList.contains(m[1])) return false;
    for (const [, k, v] of (m[2] || '').matchAll(/\[([\w-]+)(?:="([^"]*)")?\]/g)) {
      if (!(k in this.attrs) || (v !== undefined && this.attrs[k] !== v)) return false;
    }
    return Boolean(m[1] || m[2]);
  }); }
  querySelector(sel) { return this.querySelectorAll(sel)[0] || null; }
  querySelectorAll(sel) { return this.all().filter((e) => e.matches(sel)); }
}
globalThis.redraws = 0;
globalThis.document = {
  createElement: (t) => new El(t), createDocumentFragment: () => new El('#frag'),
  createTextNode: (t) => Object.assign(new El('#text'), { textContent: t }),
  body: new El('body'), activeElement: null, visibilityState: 'visible',
  documentElement: new El('html'),
  getElementById: (id) => document.body.all().find((e) => e.id === id) || null,
  querySelector: (sel) => document.body.querySelector(sel),
  querySelectorAll: (sel) => document.body.querySelectorAll(sel),
  addEventListener() {}, removeEventListener() {},
};
globalThis.window = { innerWidth: 1280, innerHeight: 860, addEventListener() {}, location: { reload() { globalThis.reloaded = true; } } };
globalThis.CSS = { escape: (s) => s };
globalThis.requestAnimationFrame = (fn) => fn();
const realTimeout = setTimeout;
globalThis.setTimeout = (fn, ms = 0) => realTimeout(fn, Math.ceil(ms / 1000));
const calls = [];
globalThis.answer = () => ({ status: 200, body: {} });
globalThis.fetch = async (url, opts = {}) => {
  const method = opts.method || 'GET';
  calls.push({ method, url, body: opts.body ? JSON.parse(opts.body) : null });
  const a = globalThis.answer(method, url, opts.body ? JSON.parse(opts.body) : null);
  if (!a) throw new TypeError('Failed to fetch');
  return { ok: a.status >= 200 && a.status < 300, status: a.status, json: async () => a.body };
};
const tick = (ms = 0) => (ms ? new Promise((r) => realTimeout(r, ms)) : new Promise((r) => setImmediate(r)));
// The blocks of the box as a page asks them. `shows`: what each group shows ('packages', 'box/about'); `does`: what an action gives ('packages.add'), a
// state, { job } or no(...); `job`: a job as it is read. A function is asked each time. What nobody says is an empty answer.
const no = (status, code = 'internal', message = '', fields) => ({ no: { status, body: { error: { code, message, retryable: false, request_id: null, ...(fields ? { fields } : {}) } } } });
const jobOf = (kind, more = {}) => ({ id: 'j1', kind, target: '', state: 'running', stoppable: false, progress: '', detail: null, message: '', problem: null, result: null, ...more });
const core = ({ shows = {}, does = {}, job = () => no(404, 'not_found') } = {}) => {
  const said = (v, ...a) => (typeof v === 'function' ? v(...a) : v);
  const good = (o, wrap) => (o && o.no ? o.no : { status: 200, body: wrap(o) });
  const groups = { settings: { revision: 'r1', items: [] }, addons: { addons: [] }, 'box/about': { version: '1.0.0', commit: null, health: [], public_key: null }, ...shows };
  globalThis.answer = (m, url, body) => {
    const [where, query = ''] = url.replace(/^\/box\/v1\//, '').split('?');
    if (!url.startsWith('/box/v1/')) return { status: 503, body: { error: { code: 'not_here', message: '' } } };
    if (where === 'jobs') return { status: 200, body: { jobs: [] } };
    if (/^jobs\/[^/]+$/.test(where)) return good(said(job, where.slice(5)), (o) => o);
    if (m === 'POST') {
      const [group] = where.split('/');
      return good(said({ 'settings.set': { jobs: [], failed: [] }, ...does }[where.startsWith('jobs/') ? 'jobs.stop' : `${group}.${body.action}`], body), (o) => (o && o.job ? { job: o.job, result: null } : { job: null, result: o || {} }));
    }
    return good(said(groups[where], new URLSearchParams(query)), (o) => ({ group: where, state: o || {} }));
  };
};
core();
/** What was asked to change: ['packages.add', target, args]. */
const asked = () => calls.filter((c) => c.method === 'POST').map((c) => [`${c.url.split('/')[3]}.${c.body.action}`, c.body.target, c.body.args]);
// a read of a job (GET /box/v1/jobs/<id>) waits for step(), which lets one through and waits for the page to handle it
const gate = [];
let gateWake = null;
const step = async () => {
  if (!gate.length) await new Promise((r) => { gateWake = r; });
  gate.shift()();
  await tick(); await tick(); await tick();
};
const realFetch = globalThis.fetch;
globalThis.fetch = async (url, opts = {}) => {
  if (String(url).startsWith('/box/v1/jobs/')) {
    await new Promise((r) => {
      gate.push(r);
      if (gateWake) { const w = gateWake; gateWake = null; w(); }
    });
  }
  return realFetch(url, opts);
};
const { state, dom } = await import('./state.js');
dom.settingsBodyEl = document.body.appendChild(new El('div'));
const settings = await import('./settings.js');
const byId = (id) => document.getElementById(id);
const NOBODY = { id: '', main: '', bots: [], settings: {}, revision: null }; // a box without bots
const PKGS = { available: true, set_up: true, index: { release: 'nixpkgs-unstable', fetched: 1 }, packages: [{ attr: 'jq', version: '1.7' }] };
"""


def run_node(test, body):
    script = PAGE + body + "\nprocess.exit(0);\n"
    r = run_node_script(script, cwd=APP, timeout=60)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout.strip().splitlines()[-1])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class PackagesJob(unittest.TestCase):
    def test_typing_in_the_search_during_an_install_is_never_interrupted(self):
        # a job that writes a new line at every read; five characters typed between the reads
        got = run_node(self, r"""
state.settingsOpen = true; state.settingsSection = 'packages'; state.packages = PKGS;
state.packagesResults = { total: 1, results: [{ attr: 'ripgrep', version: '14' }] };
state.packagesQuery = 'rip';
let reads = 0;
core({ shows: { packages: PKGS }, does: { 'packages.add': { job: jobOf('packages.add', { target: 'ripgrep' }) } },
  job: () => { reads += 1; return jobOf('packages.add', { target: 'ripgrep', state: reads > 6 ? 'done' : 'running', progress: `line ${reads}` }); } });
settings.renderSettingsBody();
const install = document.body.querySelectorAll('[type="button"]').find((b) => b.textContent === 'Install');
const job = install.click();
await tick(5);
await step();   // the first line turns the row into its progress: one redraw
const box = byId('packages-search');
box.focus();
const before = redraws;
const progress = [];
for (const ch of 'grep!') {
  box.value += ch; box.selectionStart = box.selectionEnd = box.value.length;
  await box.fire('input');
  await step();
  progress.push(document.querySelector('[data-packages-progress]').textContent);
}
const mid = { same: byId('packages-search') === box, redraws: redraws - before };
await step();
await job; await tick(10);
const after = byId('packages-search');
console.log(JSON.stringify({ mid, progress, value: after.value, query: state.packagesQuery, focused: document.activeElement === after,
  caret: [after.selectionStart, after.selectionEnd], busy: state.packagesBusy }));
""")
        self.assertTrue(got["mid"]["same"], got)               # the field typed in was never rebuilt during the job
        self.assertEqual(got["mid"]["redraws"], 0, got)        # each new line changed only its own text
        self.assertEqual(got["progress"], ["line 2", "line 3", "line 4", "line 5", "line 6"])
        self.assertEqual(got["value"], "ripgrep!")
        self.assertEqual(got["query"], "ripgrep!")
        self.assertTrue(got["focused"])                         # the redraws at the end gave the focus and caret back
        self.assertEqual(got["caret"], [8, 8])
        self.assertIsNone(got["busy"])

    def test_remove_confirms_on_a_second_press_of_the_same_focused_button(self):
        got = run_node(self, r"""
state.settingsOpen = true; state.settingsSection = 'packages'; state.packages = PKGS;
core({ shows: { packages: PKGS }, does: { 'packages.remove': no(500, '') } });
settings.renderSettingsBody();
byId('packages-remove-jq').focus();
await byId('packages-remove-jq').click();
const armed = { focused: document.activeElement === byId('packages-remove-jq'), text: byId('packages-remove-jq').textContent };
await document.activeElement.click(); await tick(5);
const posted = asked();
const footer = document.querySelector('[role="status"]');
console.log(JSON.stringify({ armed, posted, status: footer && [footer.all().map((e) => e.textContent).join(''), footer.getAttribute('aria-live')] }));
""")
        self.assertEqual(got["armed"], {"focused": True, "text": "Confirm"})
        self.assertEqual(got["posted"], [["packages.remove", None, {"packages": ["jq"]}]])
        self.assertEqual(got["status"], ["Failed", "polite"])  # worded, not "HTTP 500", and read out

    def test_a_job_already_running_is_followed_with_its_own_names(self):
        got = run_node(self, r"""
state.settingsOpen = true; state.settingsSection = 'packages'; state.packages = { ...PKGS, index: { fetched: 1 } };
state.packagesResults = { total: 1, results: [{ attr: 'ripgrep' }] };
const running = jobOf('packages.update', { id: 'j9', target: 'jq' });
core({ shows: { packages: PKGS }, does: { 'packages.add': no(409, 'job_busy', 'packages.update is running already', { job: 'j9' }) }, job: running });
settings.renderSettingsBody();
const install = document.body.querySelectorAll('[type="button"]').find((b) => b.textContent === 'Install');
install.click(); await step(); await tick(5);
console.log(JSON.stringify({ busy: state.packagesBusy }));
""")
        self.assertEqual(got["busy"], {"action": "update", "names": ["jq"]})   # and an index without a release did not throw


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class BoxJob(unittest.TestCase):
    BOX = r"""
state.settingsOpen = true; state.settingsSection = 'system'; state.boxConfig = { health: [], mcp: [] };
state.box = { run: 'g1', socket: '/run/w.sock', reachable: true, origin: { path: '/home/agent/swarmbox', commit: 'abc' },
  checkout: { exists: true, head: 'def4567' }, status: { warden: 'on', dev: true, image: { origin: 'box-build' } } };
state.boxMenuOpen = true; state.boxFromOpen = true; state.boxFromPath = '~/sb';
const box = await import('./settings-box.js');
"""

    def test_build_from_a_checkout_asks_twice_and_keeps_the_focus(self):
        got = run_node(self, self.BOX + r"""
core({ shows: { box: () => state.box }, does: { 'box.rebuild': no(500, '') } });
settings.renderSettingsBody();
byId('box-from').focus(); byId('box-from').selectionStart = 1; byId('box-from').selectionEnd = 3;
await byId('box-from').fire('keydown', { key: 'Enter' });
const first = { posted: calls.filter((c) => c.method === 'POST').length, build: byId('box-build').textContent,
  focused: document.activeElement === byId('box-from'), caret: [byId('box-from').selectionStart, byId('box-from').selectionEnd] };
await byId('box-build').click(); await tick(5);
console.log(JSON.stringify({ first, posted: asked() }));
""")
        self.assertEqual(got["first"], {"posted": 0, "build": "Confirm: sessions end", "focused": True, "caret": [1, 3]})
        self.assertEqual(got["posted"], [["box.rebuild", None, {"from": "~/sb"}]])

    def test_progress_lines_change_only_their_text(self):
        got = run_node(self, self.BOX + r"""
let reads = 0;
core({ shows: { box: () => state.box }, job: () => { reads += 1; const over = reads > 4;
  return jobOf('box.rebuild', { state: over ? 'failed' : 'running', progress: `swarmbox-box: step ${reads}`, problem: over ? { code: 'box_failed', message: 'no space' } : null }); } });
settings.renderSettingsBody();
const follow = box.followBoxJob(jobOf('box.rebuild'));
await tick(1);
const node = byId('box-progress');
const start = redraws;
const seen = [];
for (let i = 0; i < 3; i += 1) { await step(); seen.push([byId('box-progress') === node, node.textContent]); }
const during = redraws - start;
await step(); await step();
await follow; await tick(5);
const msg = document.querySelector('[role="status"]');
console.log(JSON.stringify({ seen, during, msg: msg && [msg.all().map((e) => e.textContent).join(''), msg.getAttribute('aria-live')] }));
""")
        self.assertEqual(got["seen"], [[True, "step 1"], [True, "step 2"], [True, "step 3"]])
        self.assertEqual(got["during"], 0)
        self.assertEqual(got["msg"], ["no space", "polite"])   # the end is read out


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class FollowJob(unittest.TestCase):
    def test_a_detail_that_does_not_change_is_no_update(self):
        got = run_node(self, r"""
const { followJob } = await import('./jobs.js');
let reads = 0;
core({ job: () => { reads += 1; return jobOf('models.tune', { state: reads > 3 ? 'done' : 'running', progress: 'same', detail: { step: reads > 2 ? 2 : 1 } }); } });
let updates = 0;
const end = followJob(jobOf('models.tune', { progress: 'same', detail: { step: 1 } }), () => { updates += 1; });
for (let i = 0; i < 4; i += 1) await step();
await end;
console.log(JSON.stringify({ updates }));
""")
        self.assertEqual(got["updates"], 2)   # the detail changed once, then the state: not one update per read


if __name__ == "__main__":
    unittest.main()
