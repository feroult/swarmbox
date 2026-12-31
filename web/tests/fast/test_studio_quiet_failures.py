"""The Web Studio says when a request fails, and a hidden tab does not poll: a refused language save keeps the choice and says why
(web/app/language.js, settings.js), a refused rename, unpin or close shows the error as a toast (ui-chrome.js), and followJob
(jobs.js) and the "preparing context" counter (sysop-context.js) stop while the tab is hidden and go on when it shows.

Real programs: the page modules under node, on a stub page (elements with attributes, children and listeners) and a fake fetch that
fails the request each case names.
Run with: python3 -W error tests/fast/test_studio_quiet_failures.py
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

# A stub page: elements with attributes, children, listeners and simple selectors; the tab's visibility in `globalThis.hidden`; a
# fetch that answers from `globalThis.answer(method, url)` (a status and a body, or null when the network fails) and records the calls.
PAGE = r"""
class El {
  constructor(tag) { this.tag = tag; this.children = []; this.parent = null; this.attrs = {}; this.listeners = {}; this.dataset = {};
    this.style = { setProperty() {} }; this.className = ''; this.textContent = ''; this.tabIndex = -1; this.isConnected = true; }
  set id(v) { this.attrs.id = String(v); } get id() { return this.attrs.id || ''; }
  setAttribute(k, v) { if (k === 'tabindex') this.tabIndex = Number(v); this.attrs[k] = String(v); }
  getAttribute(k) { return k in this.attrs ? this.attrs[k] : null; }
  removeAttribute(k) { delete this.attrs[k]; }
  hasAttribute(k) { return k in this.attrs; }
  get classList() { const el = this; return {
    contains: (c) => el.className.split(' ').includes(c),
    add: (c) => { if (!el.classList.contains(c)) el.className = (el.className + ' ' + c).trim(); },
    remove: (c) => { el.className = el.className.split(' ').filter((x) => x !== c).join(' '); },
    toggle: (c, on) => (on ? el.classList.add(c) : el.classList.remove(c)) }; }
  set innerHTML(v) { this.children = []; } get innerHTML() { return ''; }
  get firstChild() { return this.children[0] || null; }
  append(...ns) { for (const n of ns) this.appendChild(typeof n === 'string' ? Object.assign(new El('#text'), { textContent: n }) : n); }
  appendChild(n) { n.parent = this; this.children.push(n); return n; }
  prepend(n) { n.parent = this; this.children.unshift(n); }
  replaceChildren(...ns) { this.children = []; this.append(...ns); }
  remove() { if (this.parent) this.parent.children = this.parent.children.filter((c) => c !== this); this.parent = null; }
  contains(n) { for (let x = n; x; x = x.parent) if (x === this) return true; return false; }
  closest() { return null; }
  addEventListener(type, fn) { (this.listeners[type] ||= []).push(fn); }
  removeEventListener() {}
  fire(type, ev = {}) { const e = { preventDefault() {}, stopPropagation() {}, target: this, ...ev };
    return Promise.all((this.listeners[type] || []).map((fn) => fn(e))); }
  click() { return this.fire('click'); }
  focus() { document.activeElement = this; }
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
  querySelectorAll(sel) { const parts = sel.split(' ').filter(Boolean);
    let found = this.all().filter((e) => e.matches(parts[0]));
    for (const p of parts.slice(1)) found = found.flatMap((e) => e.all().filter((x) => x.matches(p)));
    return found; }
}
const docListeners = {};
globalThis.hidden = false;
globalThis.document = {
  createElement: (t) => new El(t), createDocumentFragment: () => new El('#frag'),
  createTextNode: (t) => Object.assign(new El('#text'), { textContent: t }),
  body: new El('body'), activeElement: null,
  get visibilityState() { return globalThis.hidden ? 'hidden' : 'visible'; },
  getElementById: (id) => document.body.all().find((e) => e.id === id) || null,
  querySelector: (sel) => document.body.querySelector(sel),
  querySelectorAll: (sel) => document.body.querySelectorAll(sel),
  addEventListener: (type, fn, opts) => { (docListeners[type] ||= []).push({ fn, once: Boolean(opts && opts.once) }); },
  removeEventListener: (type, fn) => { docListeners[type] = (docListeners[type] || []).filter((l) => l.fn !== fn); },
  fire: (type) => { const ls = docListeners[type] || []; docListeners[type] = ls.filter((l) => !l.once); for (const l of ls) l.fn({}); },
  listeners: (type) => (docListeners[type] || []).length,
};
globalThis.window = { innerWidth: 1280, innerHeight: 860, addEventListener() {} };
globalThis.CSS = { escape: (s) => s };
globalThis.requestAnimationFrame = (fn) => fn();
const calls = [];
globalThis.answer = () => ({ status: 200, body: {} });
globalThis.fetch = async (url, opts = {}) => {
  const method = opts.method || 'GET';
  calls.push(`${method} ${url}`);
  const a = globalThis.answer(method, url);
  if (!a) throw new TypeError('Failed to fetch');
  return { ok: a.status >= 200 && a.status < 300, status: a.status, json: async () => a.body };
};
const tick = (ms = 0) => new Promise((r) => setTimeout(r, ms));
const { state, dom, actions } = await import('./state.js');
dom.termToastEl = document.body.appendChild(new El('div'));
const toast = () => ({ text: dom.termToastEl.textContent, tone: dom.termToastEl.dataset.tone || '' });
"""


def run_node(test, body):
    script = PAGE + body + "\nprocess.exit(0);\n"
    r = run_node_script(script, cwd=APP, timeout=30)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout.strip().splitlines()[-1])


REFUSED = r"""{ status: 500, body: { error: 'quiet_test', message: 'disk full' } }"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class LanguageSave(unittest.TestCase):
    def test_a_refused_save_keeps_the_choice_and_says_why_and_a_good_one_says_saved(self):
        got = run_node(self, r"""
state.language = { ui: 'en-US', agent: 'auto', resolved: 'en-US', supported: ['en-US', 'pt-BR'] };
state.settingsSection = 'box';
state.boxConfig = { health: [] };
dom.settingsBodyEl = document.body.appendChild(new El('div'));
const feedback = document.body.appendChild(new El('div')); feedback.id = 'settings-feedback';
const settings = await import('./settings.js');
settings.renderSettingsBody();
const choice = () => document.getElementById('s-seg-agent-language-choice');
const chosen = () => { const c = choice(); const at = (o) => (o.getAttribute('value') ?? o.value) === c.value;
  return (c.children.find(at) || c.children.find((o) => o.selected)).textContent; };
const ptBR = () => { const c = choice(); c.value = 'pt-BR'; return c.fire('change'); };
globalThis.answer = () => (""" + REFUSED + r""");
await ptBR(); await tick();
const refused = { text: feedback.textContent, tone: feedback.dataset.tone, kept: chosen() };
globalThis.answer = (m) => ({ status: 200, body: m === 'POST' ? { job: null, result: { jobs: [], failed: [] } } : { group: 'settings', state: { revision: 'r1', items: [] } } });
await ptBR(); await tick();
const lang = await import('./language.js');
globalThis.answer = () => null;
const report = await lang.reportBrowserLanguage();
console.log(JSON.stringify({ refused, saved: { text: feedback.textContent, now: chosen() }, report }));
""")
        self.assertEqual(got["refused"]["tone"], "warn")
        self.assertTrue(got["refused"]["text"].startswith("Could not save: "), got["refused"])
        self.assertIn("disk full", got["refused"]["text"])
        self.assertEqual(got["refused"]["kept"], "Same as interface")
        self.assertEqual(got["saved"]["text"], "✓ Saved")
        self.assertNotEqual(got["saved"]["now"], "Same as interface")
        self.assertIsNone(got.get("report"), "a report that fails is nobody's news")


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class CardMenu(unittest.TestCase):
    def test_a_refused_rename_says_why(self):
        got = run_node(self, r"""
const chrome = await import('./ui-chrome.js');
state.terminals = [{ address: 'a1', name: 'api', labels: {} }];
(await import('./feed.js')).theFeed().facts.screens.set('a1', { tab: 'a1', session: 'ses_a1' });
globalThis.answer = () => (""" + REFUSED + r""");
const going = chrome.commitInlineRename('a1', 'new name');
const name = () => state.terminals[0].labels['swarmbox.title'] || '';
const names = [name()];
await going;
names.push(name());
const refused = toast();
globalThis.answer = () => null;
await chrome.commitInlineRename('a1', 'new name');
console.log(JSON.stringify({ refused, names, offline: toast(), calls }));
""")
        self.assertEqual(got["refused"]["tone"], "error")
        self.assertIn("disk full", got["refused"]["text"])
        self.assertEqual(got["names"], ["new name", ""], "the new name at once, the old one back")
        self.assertEqual(got["offline"], {"text": "Could not rename the session.", "tone": "error"})
        self.assertEqual(got["calls"], ["PATCH /box/v1/sessions/ses_a1", "PATCH /box/v1/sessions/ses_a1"])

    def test_a_parked_session_is_said_forgotten_only_after_the_core_closed_it(self):
        got = run_node(self, r"""
const chrome = await import('./ui-chrome.js');
globalThis.answer = () => (""" + REFUSED + r""");
await chrome.forgetSession('ses_1');
const refused = toast();
chrome.showTermToast('');
globalThis.answer = () => ({ status: 200, body: { ok: true } });
await chrome.forgetSession('ses_1');
console.log(JSON.stringify({ refused, removed: toast() }));
""")
        self.assertEqual(got["refused"]["tone"], "error")
        self.assertIn("disk full", got["refused"]["text"])
        self.assertEqual(got["removed"]["text"], "Session dismissed")

    def test_a_tab_that_does_not_close_says_so(self):
        got = run_node(self, r"""
const chrome = await import('./ui-chrome.js');
actions.requestCloseTab = (await import('./worktrees.js')).requestCloseTab;
(await import('./feed.js')).theFeed().facts.screens.set('a1', { tab: 'a1', session: 'ses_a1' });
globalThis.answer = () => null;
chrome.openCardMenu({ address: 'a1', name: 'api', labels: {} }, null);
const close = document.body.querySelector('.is-danger');
await close.click(); await tick();
console.log(JSON.stringify({ toast: toast(), calls }));
""")
        self.assertEqual(got["toast"], {"text": "Could not close the tab.", "tone": "error"})
        self.assertEqual(got["calls"], ["POST /box/v1/sessions/ses_a1/actions"])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class HiddenTab(unittest.TestCase):
    FAKE_CLOCK = r"""
let _now = 1_800_000_000_000;
let _seq = 0;
let _timers = [];
Date.now = () => _now;
globalThis.setTimeout = (fn, ms = 0, ...a) => {
  const t = { id: ++_seq, fn: () => fn(...a), at: _now + Math.max(0, ms), interval: 0 };
  _timers.push(t);
  return t.id;
};
globalThis.clearTimeout = (id) => { _timers = _timers.filter((t) => t.id !== id); };
globalThis.setInterval = (fn, ms = 0, ...a) => {
  const step = Math.max(1, ms);
  const t = { id: ++_seq, fn: () => fn(...a), at: _now + step, interval: step };
  _timers.push(t);
  return t.id;
};
globalThis.clearInterval = (id) => { _timers = _timers.filter((t) => t.id !== id); };
const flushMicro = async () => { for (let i = 0; i < 20; i += 1) await Promise.resolve(); await new Promise((r) => setImmediate(r)); };
const advance = async (ms) => {
  const end = _now + ms;
  for (;;) {
    await flushMicro();
    const due = _timers.filter((t) => t.at <= end).sort((a, b) => a.at - b.at || a.id - b.id)[0];
    if (!due) break;
    _now = Math.max(_now, due.at);
    if (due.interval) due.at = _now + due.interval; else _timers = _timers.filter((t) => t !== due);
    due.fn();
  }
  _now = end;
  await flushMicro();
};
"""

    def test_follow_job_reads_nothing_while_hidden_and_shows_the_end_when_the_tab_comes_back(self):
        got = run_node(self, self.FAKE_CLOCK + r"""
const { followJob } = await import('./jobs.js');
globalThis.answer = () => ({ status: 200, body: { id: 'j1', state: 'done', progress: 'done' } });
globalThis.hidden = true;
let ended = null;
followJob({ id: 'j1', state: 'running' }).then((j) => { ended = j; });
await advance(1700);
const whileHidden = { calls: calls.length, ended };
globalThis.hidden = false; document.fire('visibilitychange'); await advance(50);
console.log(JSON.stringify({ whileHidden, calls, ended: ended && ended.state, left: document.listeners('visibilitychange') }));
""")
        self.assertEqual(got["whileHidden"], {"calls": 0, "ended": None})
        self.assertEqual(got["calls"], ["GET /box/v1/jobs/j1"])
        self.assertEqual(got["ended"], "done")
        self.assertEqual(got["left"], 0)

    def test_the_context_counter_stops_while_hidden_and_resumes_once(self):
        got = run_node(self, self.FAKE_CLOCK + r"""
const counter = document.body.appendChild(new El('span'));
counter.setAttribute('data-ctx-since', String(Date.now() - 5000));
counter.dataset.ctxSince = String(Date.now() - 5000);
let ticks = 0;
const fakeInterval = globalThis.setInterval;
globalThis.setInterval = (fn, ms) => fakeInterval(() => { ticks += 1; fn(); }, ms);
const ctx = await import('./sysop-context.js');
globalThis.hidden = true;
ctx.initSysopContext();
await advance(1300);
const hiddenTicks = ticks;
const hiddenText = counter.textContent;
globalThis.hidden = false; document.fire('visibilitychange'); document.fire('visibilitychange');
const shown = counter.textContent;
await advance(1100);
console.log(JSON.stringify({ hiddenTicks, hiddenText, shown, ticks }));
""")
        self.assertEqual(got["hiddenTicks"], 0)
        self.assertEqual(got["hiddenText"], "")
        self.assertRegex(got["shown"], r"\d+s")
        self.assertEqual(got["ticks"], 1)


if __name__ == "__main__":
    unittest.main()
