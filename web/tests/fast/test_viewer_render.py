"""The file viewer's renderers (web/viewer/controller.js, renderers.js) in Node, on a small fake DOM and a fake fetch.

Covers what the viewer draws when a file is binary whatever its name, long, or does not load: the binary card, the code table built in
chunks and capped at CODE_LINE_LIMIT lines, Wrap and Formatted, HTML › Source failing or answering late, media that fail to load, zoom
without a new URL, and the worded labels.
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

PUBLIC = WEB
NODE = shutil.which("node")

# A fake DOM: elements with attributes, classes, listeners and a tree; innerHTML parses the viewer's own (well-formed) markup;
# querySelector takes simple selectors (tag, .class, [attr], [attr="v"]) and comma lists. Frames are queued and run by frames().
PRELUDE = r"""
const VOID = new Set(['img', 'br', 'input', 'path', 'rect', 'circle', 'polyline', 'line', 'source']);
const PROPS = ['src', 'href', 'target', 'rel', 'alt', 'title', 'type', 'download', 'id'];
class ClassList {
  constructor(el) { this._el = el; }
  _list() { const c = this._el.attrs.class; return c ? c.split(/\s+/).filter(Boolean) : []; }
  add(...cs) {
    const cur = this._list();
    for (const c of cs) if (!cur.includes(c)) cur.push(c);
    this._el.attrs.class = cur.join(' ');
  }
  remove(...cs) { this._el.attrs.class = this._list().filter((x) => !cs.includes(x)).join(' '); }
  contains(c) { const s = this._el.attrs.class; return Boolean(s) && s.split(/\s+/).includes(c); }
  toggle(c, on) { const want = on === undefined ? !this.contains(c) : Boolean(on); want ? this.add(c) : this.remove(c); return want; }
}
class El {
  constructor(tag) {
    this.tagName = String(tag).toUpperCase();
    this.children = [];
    this.attrs = {};
    this.listeners = {};
    this.parentNode = null;
    this._text = '';
    this.style = {};
    this.dataset = {};
    this.scrollTop = 0;
    this.scrollLeft = 0;
    this._cl = null;
  }
  get classList() { return this._cl || (this._cl = new ClassList(this)); }
  get className() { return this.attrs.class || ''; }
  set className(v) { this.attrs.class = String(v); }
  setAttribute(k, v) { this.attrs[k] = String(v); }
  getAttribute(k) { return k in this.attrs ? this.attrs[k] : null; }
  appendChild(c) {
    if (c.tagName === '#FRAG') {
      const kids = c.children;
      for (let i = 0; i < kids.length; i += 1) {
        const k = kids[i];
        k.parentNode = this;
        this.children.push(k);
      }
      kids.length = 0;
      return c;
    }
    if (c.parentNode) c.parentNode.removeChild(c);
    c.parentNode = this;
    this.children.push(c);
    return c;
  }
  append(...cs) { for (const c of cs) this.appendChild(c); }
  removeChild(c) { this.children = this.children.filter((x) => x !== c); c.parentNode = null; }
  remove() { if (this.parentNode) this.parentNode.removeChild(this); }
  contains(x) { for (let n = x; n; n = n.parentNode) if (n === this) return true; return false; }
  get childElementCount() { return this.children.filter((c) => c.tagName !== '#TEXT').length; }
  get textContent() { return this._text + this.children.map((c) => c.textContent).join(''); }
  set textContent(v) { this._clear(); this._text = String(v); }
  set innerHTML(html) {
    this._clear();
    this.scrollTop = 0;
    const s = String(html);
    if (s.indexOf('<') === -1) { this._text = s; return; }
    parse(s, this);
  }
  get innerHTML() { return ''; }
  _clear() { for (const c of this.children) c.parentNode = null; this.children = []; this._text = ''; }
  addEventListener(type, fn) { (this.listeners[type] ||= []).push(fn); }
  dispatch(type) { for (const fn of this.listeners[type] || []) fn({ type, target: this, preventDefault() {}, stopPropagation() {} }); }
  click() { if (!this.disabled) this.dispatch('click'); }
  focus() {}
  scrollIntoView() {}
  get isContentEditable() { return false; }
  get offsetParent() { return {}; }
  all(out = []) {
    for (let i = 0; i < this.children.length; i += 1) {
      const c = this.children[i];
      if (c.tagName !== '#TEXT') { out.push(c); c.all(out); }
    }
    return out;
  }
  querySelectorAll(sel) {
    const alts = sel.includes(',') ? sel.split(',').map((s) => s.trim()) : [sel.trim()];
    const all = this.all();
    if (alts.length === 1) {
      const s = alts[0];
      if (/^[a-z]+$/.test(s)) { const tag = s.toUpperCase(); return all.filter((e) => e.tagName === tag); }
      if (/^\.[\w-]+$/.test(s)) { const cls = s.slice(1); return all.filter((e) => e.classList.contains(cls)); }
    }
    return all.filter((e) => alts.some((s) => matches(e, s)));
  }
  querySelector(sel) { return this.querySelectorAll(sel)[0] || null; }
}
for (const p of PROPS) {
  Object.defineProperty(El.prototype, p, { get() { return this.attrs[p] ?? ''; }, set(v) { this.attrs[p] = String(v); } });
}
function matches(el, sel) {
  const m = /^([a-z]+)?((?:\.[\w-]+|\[[^\]]+\])*)$/.exec(sel);
  if (!m) throw new Error('fake DOM: selector ' + sel);
  if (m[1] && el.tagName !== m[1].toUpperCase()) return false;
  for (const part of m[2].match(/\.[\w-]+|\[[^\]]+\]/g) || []) {
    if (part[0] === '.') { if (!el.classList.contains(part.slice(1))) return false; continue; }
    const a = /^\[([\w-]+)(?:="([^"]*)")?\]$/.exec(part);
    if (!(a[1] in el.attrs) || (a[2] !== undefined && el.attrs[a[1]] !== a[2])) return false;
  }
  return true;
}
function parse(html, root) {
  const re = /<(\/?)([a-zA-Z][\w-]*)((?:\s+[^\s=>\/]+(?:="[^"]*")?)*)\s*(\/?)>|([^<]+)/g;
  let cur = root;
  let m;
  while ((m = re.exec(html))) {
    if (m[5] !== undefined) { const tn = new El('#text'); tn._text = m[5]; cur.appendChild(tn); continue; }
    if (m[1]) { cur = cur.parentNode || root; continue; }
    const el = new El(m[2]);
    for (const a of m[3].matchAll(/([^\s=]+)(?:="([^"]*)")?/g)) el.attrs[a[1]] = a[2] ?? '';
    cur.appendChild(el);
    if (!m[4] && !VOID.has(m[2].toLowerCase())) cur = el;
  }
}
globalThis.document = {
  createElement: (t) => new El(t),
  createDocumentFragment: () => new El('#frag'),
  documentElement: { lang: 'en-US' },
  activeElement: null,
  addEventListener() {},
  getElementById: () => null, querySelector: () => null, querySelectorAll: () => [],
};
globalThis.window = { location: { pathname: '/', search: '' }, history: { replaceState() {} } };
let rafQueue = [];
globalThis.requestAnimationFrame = (fn) => { rafQueue.push(fn); return rafQueue.length; };
const _realSetTimeout = globalThis.setTimeout;
globalThis.setTimeout = (fn, ms = 0, ...a) => (ms === 0 ? setImmediate(() => fn(...a)) : _realSetTimeout(fn, ms, ...a));
const tick = () => new Promise((r) => setImmediate(r));
// frames(n): run n frames (each with the tasks it queued); with no n, until nothing is left
async function frames(n = Infinity) {
  for (let i = 0; i < n; i++) {
    await tick();
    if (!rafQueue.length) { await tick(); if (!rafQueue.length) return; }
    const q = rafQueue; rafQueue = [];
    for (const fn of q) fn(performance.now());
    await tick();
  }
}
let unhandled = [];
process.on('unhandledRejection', (e) => { unhandled.push(String(e)); });
// fetch answers from FILES (path -> { stat, text, list }) or ROUTES (url prefix -> fn(url) -> { status, body } | throws | promise)
const FILES = {};
const ROUTES = {};
const calls = [];
globalThis.fetch = async (url) => {
  calls.push(url);
  for (const [pre, fn] of Object.entries(ROUTES)) if (url.startsWith(pre)) {
    const a = await fn(url);
    return { ok: a.status < 300, status: a.status, json: async () => a.body };
  }
  const u = new URL(url, 'http://x');
  const p = u.searchParams.get('path');
  if (u.pathname === '/box/v1/files') return { ok: true, status: 200, json: async () => ({ state: { roots: ['/h'] } }) };
  const f = FILES[p];
  const kind = u.pathname.split('/').pop();
  if (!f || !f[kind]) return { ok: false, status: 404, json: async () => ({ error: { code: 'not_found', message: 'gone' } }) };
  return { ok: true, status: 200, json: async () => ({ state: f[kind] }) };
};
function addFile(path, category, read, extra = {}) {
  const name = path.split('/').pop();
  FILES[path] = {
    stat: { kind: 'file', path, name, category: category === 'code' ? 'text' : category, mime: 'text/plain', size: 10, ...extra },
    text: read && { path, name, kind: 'file', category: category === 'code' ? 'text' : category, content: '', truncated: false, size: 10, binary: false, ...read },
    list: { entries: [], truncated: false },
  };
}
const i18n = await import('./app/i18n.js');
const R = await import('./viewer/renderers.js');
const { createViewer } = await import('./viewer/controller.js');
const container = new El('div');
const viewer = createViewer({ container, mode: 'drawer' });
const body = container.querySelector('[data-role="body"]');
const badge = container.querySelector('[data-role="badge"]');
const crumbs = container.querySelector('[data-role="crumbs"]');
const subbar = container.querySelector('[data-role="subbar"]');
const pill = (words) => container.querySelectorAll('.sbv-pill-btn').find((b) => b.textContent === words);
const rows = () => body.querySelectorAll('tr').length;
const out = {};
"""


def run_node(test, body):
    script = PRELUDE + body + "\nconsole.log(JSON.stringify(out));\nprocess.exit(0);\n"
    r = run_node_script(script, cwd=PUBLIC, timeout=30)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout.strip().splitlines()[-1])


@unittest.skipUnless(NODE, "node not installed")
class ViewerRenderTests(unittest.TestCase):
    def test_a_file_read_as_binary_gets_the_binary_card_whatever_its_name(self):
        res = run_node(self, r"""
            addFile('/h/data.json', 'json', { content: '{"a":\u0000}', binary: true });
            await viewer.open('/h/data.json');
            await frames();
            const card = body.querySelector('.sbv-binary-card');
            out.card = Boolean(card);
            out.links = card ? card.querySelectorAll('a').map((a) => a.href) : [];
            out.table = Boolean(body.querySelector('table'));
            out.badge = badge.textContent;
        """)
        self.assertTrue(res["card"])
        self.assertEqual(res["links"], ["/box/v1/files/raw/box/h/data.json?download=1", "/box/v1/files/raw/box/h/data.json"])
        self.assertFalse(res["table"])
        self.assertEqual(res["badge"], "BINARY")

    def test_markdown_ends_for_a_text_cut_anywhere_and_for_a_line_no_rule_takes(self):
        # An answer is drawn while it is written, so the reader sees every cut of it; a loop that does not move on freezes the page.
        res = run_node(self, r"""
            const { renderMarkdown } = await import('./viewer/markdown.js');
            const doc = '# One\n\n## Two ##\ntext **bold** `code`\n\n- a\n  more\n- [x] b\n\n1. c\n2. d\n\n> ## quoted\n> - e\n\n> [!NOTE]\n> f\n\n'
              + '| a | b |\n|---|---|\n| 1 | 2 |\n\n---\n\n```js\nlet x = 1;\n```\n\n<details>\n<summary>s</summary>\n</details>\n\n<!-- c -->\n[l](http://x.y) end';
            for (let n = 0; n <= doc.length; n++) renderMarkdown(doc.slice(0, n), '/h');
            out.empty = renderMarkdown('## \nafter', '/h');
            out.odd = ['# a\rb', '# a\u2028b', '- a\u2028b', '1. a\rb'].map((s) => renderMarkdown(s + '\nafter', '/h').includes('after'));
        """)
        self.assertEqual(res["empty"], '<h2 id=""></h2>\n<p>after</p>')
        self.assertEqual(res["odd"], [True] * 4)

    def test_markdown_lists_nest_and_hold_blocks(self):
        res = run_node(self, r"""
            const { renderMarkdown } = await import('./viewer/markdown.js');
            const flat = (s) => renderMarkdown(s, '/h').replace(/\n\s*/g, '');
            out.nested = flat('- a\n  - b\n    - c\n- d');
            out.start = flat('3. c\n4. d');
            out.loose = (flat('1. a\n\n2. b\n\n3. c').match(/<ol/g) || []).length;
            const { firstLine } = await import('./app/first-line.js');
            out.first = ['# An `index`\nx', '```sh\nls', '\n---\n- [x] Made [a.txt](file:///a.txt) and **b**', 'keep snake_case_name', ''].map(firstLine);
            out.bar = flat('| a | b |\n|---|---|\n| x \\| y | `p \\| q` |').match(/<td[^>]*>.*?<\/td>/g).map((c) => c.replace(/<[^>]+>/g, ''));
            out.short = flat('| a | b | c |\n|:--|:-:|-:|\n| 1 | 2 | 3 |').match(/<td[^>]*>/g); // one dash is enough, as on GitHub
            out.links = flat('**http://a.example:80/** see https://b.example/x?y=1.');
            out.names = flat('__b__ and mcp__web__look');
            out.fence = flat('1. run\n\n   ```sh\n   make\n   ```\n2. look');
        """)
        self.assertEqual(res["nested"], "<ul><li>a<ul><li>b<ul><li>c</li></ul></li></ul></li><li>d</li></ul>")
        self.assertRegex(res["start"], r'^<ol start="3">')
        self.assertEqual(res["loose"], 1)
        self.assertEqual(res["bar"], ["x | y", "p | q"])
        self.assertEqual(res["short"], ["<td>", '<td align="center">', '<td align="right">'])
        self.assertEqual(res["first"], ["An index", "ls", "Made a.txt and b", "keep snake_case_name", ""])
        self.assertRegex(res["links"], r'<strong><a href="http://a.example:80/".*</a></strong> see <a href="https://b.example/x\?y=1".*</a>\.</p>')
        self.assertEqual(res["names"], "<p><strong>b</strong> and mcp__web__look</p>")
        self.assertRegex(res["fence"], r"^<ol><li>run.*<pre>.*make.*</pre>.*</li><li>look</li></ol>$")

    def test_the_code_table_paints_its_first_rows_at_once_and_the_rest_in_later_frames(self):
        res = run_node(self, r"""
            addFile('/h/long.txt', 'code', { content: Array.from({ length: 3000 }, (_, i) => 'line ' + i).join('\n') });
            await viewer.open('/h/long.txt');
            out.first = rows();
            await frames();
            out.done = rows();
        """)
        self.assertGreater(res["first"], 0)
        self.assertLess(res["first"], 3000)
        self.assertEqual(res["done"], 3000)

    def test_a_file_over_the_line_limit_stops_there_with_the_truncation_notice_and_the_raw_file(self):
        res = run_node(self, r"""
            addFile('/h/huge.txt', 'code', { content: Array.from({ length: R.CODE_LINE_LIMIT + 500 }, (_, i) => 'x' + i).join('\n') });
            await viewer.open('/h/huge.txt');
            await frames();
            out.rows = rows();
            out.limit = R.CODE_LINE_LIMIT;
            const note = body.querySelector('.sbv-notice');
            out.note = note ? note.textContent : '';
            out.raw = note ? (note.querySelector('a') || {}).href : '';
        """)
        self.assertEqual(res["rows"], res["limit"])
        self.assertIn("20,000", res["note"])
        self.assertEqual(res["raw"], "/box/v1/files/raw/box/h/huge.txt")

    def test_wrap_toggles_a_class_on_the_table_and_formatted_redraws_at_the_same_scroll(self):
        res = run_node(self, r"""
            addFile('/h/a.json', 'json', { content: JSON.stringify(Array.from({ length: 200 }, (_, i) => ({ i }))) });
            await viewer.open('/h/a.json');
            await frames();
            const view = body.querySelector('.sbv-code-view');
            pill('Wrap').click();
            out.same = body.querySelector('.sbv-code-view') === view;
            out.wrapped = view.classList.contains('wrap');
            out.pressed = pill('Wrap').getAttribute('aria-pressed');
            body.scrollTop = 480;
            pill('Raw').click();
            await frames();
            out.redrawn = body.querySelector('.sbv-code-view') !== view;
            out.scroll = body.scrollTop;
        """)
        self.assertEqual(res, {"same": True, "wrapped": True, "pressed": "true", "redrawn": True, "scroll": 480})

    def test_a_source_that_fails_takes_the_open_error_flow_and_retry_opens_source_again(self):
        res = run_node(self, r"""
            addFile('/h/page.html', 'html', { content: '<h1>hi</h1>' });
            let answer = 'refused';
            ROUTES['/box/v1/files/text'] = async (url) => {
              if (answer === 'refused') return { status: 500, body: { error: { code: 'read_failed', message: 'disk error' } } };
              if (answer === 'down') throw new TypeError('Failed to fetch');
              return { status: 200, body: { state: FILES['/h/page.html'].text } };
            };
            await viewer.open('/h/page.html');
            pill('Source').click();
            await frames();
            const err = body.querySelector('.sbv-error');
            out.refused = err ? [err.getAttribute('role'), err.querySelector('.sbv-error-title').textContent] : null;
            answer = 'down';
            pill('Try again').click();
            await frames();
            out.down = body.querySelector('.sbv-error-title')?.textContent;
            answer = 'ok';
            pill('Try again').click();
            await frames();
            out.source = Boolean(body.querySelector('.sbv-code-table'));
            out.unhandled = unhandled;
        """)
        self.assertEqual(res["refused"], ["alert", "disk error"])
        self.assertEqual(res["down"], "Failed to reach SwarmBox file server.")
        self.assertTrue(res["source"])
        self.assertEqual(res["unhandled"], [])

    def test_a_source_answer_that_comes_after_another_open_is_dropped(self):
        res = run_node(self, r"""
            addFile('/h/page.html', 'html', { content: '<h1>hi</h1>' });
            addFile('/h/b.txt', 'code', { content: 'bee' });
            let release;
            ROUTES['/box/v1/files/text?path=%2Fh%2Fpage.html'] = () => new Promise((r) => { release = () => r({ status: 500, body: { error: { code: 'read_failed', message: 'late' } } }); });
            await viewer.open('/h/page.html');
            pill('Source').click();
            await viewer.open('/h/b.txt');
            await frames();
            release();
            await frames();
            out.error = Boolean(body.querySelector('.sbv-error'));
            out.text = body.querySelector('.sbv-lc')?.textContent;
        """)
        self.assertEqual(res, {"error": False, "text": "bee"})

    def test_an_image_that_does_not_load_says_so_and_offers_the_raw_file(self):
        res = run_node(self, r"""
            addFile('/h/shot.png', 'image');
            await viewer.open('/h/shot.png');
            body.querySelector('img').dispatch('error');
            const err = body.querySelector('.sbv-error');
            out.title = err?.querySelector('.sbv-error-title')?.textContent;
            out.raw = err?.querySelector('a')?.href;
            out.zoomBar = subbar.querySelectorAll('.sbv-pill-btn').length;
        """)
        self.assertEqual(res, {"title": "This image could not be shown.", "raw": "/box/v1/files/raw/box/h/shot.png", "zoomBar": 0})

    def test_a_pdf_video_or_audio_error_says_so_and_offers_the_raw_file(self):
        res = run_node(self, r"""
            for (const [name, cat, tag] of [['doc.pdf', 'pdf', 'iframe'], ['clip.mp4', 'video', 'video'], ['song.mp3', 'audio', 'audio']]) {
              addFile('/h/' + name, cat);
              await viewer.open('/h/' + name);
              body.querySelector(tag).dispatch('error');
              out[cat] = [body.querySelector('.sbv-error-title')?.textContent, body.querySelector('.sbv-error')?.querySelector('a')?.href];
            }
        """)
        for cat, name in (("pdf", "doc.pdf"), ("video", "clip.mp4"), ("audio", "song.mp3")):
            self.assertEqual(res[cat], ["This file could not be played or shown here.", "/box/v1/files/raw/box/h/" + name], cat)

    def test_zoom_keeps_the_image_and_its_url_and_only_refresh_adds_a_cache_buster(self):
        res = run_node(self, r"""
            addFile('/h/shot.png', 'image');
            await viewer.open('/h/shot.png');
            const img = body.querySelector('img');
            out.src = img.src;
            container.querySelector('[aria-label="Zoom in"]').click();
            out.same = body.querySelector('img') === img;
            out.after = img.src;
            out.transform = img.style.transform;
            container.querySelector('[data-act="refresh"]').click();
            await frames();
            out.reloaded = body.querySelector('img').src;
        """)
        self.assertEqual(res["src"], "/box/v1/files/raw/box/h/shot.png")
        self.assertTrue(res["same"])
        self.assertEqual(res["after"], res["src"])
        self.assertEqual(res["transform"], "scale(1.25)")
        self.assertRegex(res["reloaded"], r"^/box/v1/files/raw/box/h/shot\.png\?t=\d+$")

    def test_badges_crumbs_and_categories_are_worded_in_the_page_language_and_icons_are_hidden(self):
        res = run_node(self, r"""
            i18n.setLocale('pt-BR');
            FILES['/h'] = {
              stat: { kind: 'dir', path: '/h', name: 'h', category: 'dir', size: 0 },
              list: { truncated: false, entries: [
                { kind: 'dir', name: 'src', path: '/h/src', category: 'dir', size: 0 },
                { kind: 'file', name: 'a.py', path: '/h/a.py', category: 'text', size: 3 },
              ] },
            };
            await viewer.open('/h');
            out.badge = badge.textContent;
            out.cats = body.querySelectorAll('.sbv-file-cat').map((e) => e.textContent);
            out.icons = body.querySelectorAll('.sbv-file-ico').map((e) => e.getAttribute('aria-hidden'));
            viewer.openInline({ kind: 'diff', content: '+x' });
            out.diff = [badge.textContent, crumbs.textContent];
            viewer.openInline({ kind: 'log', content: 'x' });
            out.log = badge.textContent;
        """)
        self.assertEqual(res["badge"], "PASTA")
        self.assertEqual(res["cats"], ["pasta", "código"])
        self.assertEqual(res["icons"], ["true", "true"])
        self.assertEqual(res["diff"], ["Diff", "Diff"])
        self.assertEqual(res["log"], "Log")


    def test_the_standalone_page_pushes_an_entry_per_file_and_back_reopens_it_at_its_scroll(self):
        res = run_node(self, r"""
            // a browser history: entries of { url, state }; pushState drops the entries ahead
            const entries = [{ url: '/view?path=%2Fh', state: null }];
            let at = 0;
            const listeners = {};
            const setLoc = () => { const [p, q] = entries[at].url.split('?'); window.location.pathname = p; window.location.search = '?' + q; };
            globalThis.window = {
              location: {},
              addEventListener: (type, fn) => { listeners[type] = fn; },
              history: {
                get state() { return entries[at].state; },
                replaceState: (state, _t, url) => { entries[at] = { url, state }; setLoc(); },
                pushState: (state, _t, url) => { entries.splice(at + 1); entries.push({ url, state }); at++; setLoc(); },
              },
            };
            setLoc();
            const go = async (d) => { at += d; setLoc(); listeners.popstate({ state: entries[at].state }); await frames(); };
            FILES['/h'] = {
              stat: { kind: 'dir', path: '/h', name: 'h', category: 'dir', size: 0 },
              list: { truncated: false, entries: [{ kind: 'file', name: 'a.py', path: '/h/a.py', category: 'text', size: 3 }] },
            };
            addFile('/h/a.py', 'code', { content: 'x = 1' });
            const page = new El('div');
            const v = createViewer({ container: page, mode: 'standalone' });
            const pageBody = page.querySelector('[data-role="body"]');
            await v.open('/h');
            out.first = entries.length;
            pageBody.scrollTop = 300;
            await v.open('/h/a.py');
            await frames();
            page.querySelector('[data-act="refresh"]').click();
            await frames();
            out.pushed = entries.map((e) => e.url);
            await go(-1);
            out.back = [v.getPath(), pageBody.scrollTop];
            await go(1);
            out.forward = [v.getPath(), entries.length];
        """)
        self.assertEqual(res["first"], 1)
        self.assertEqual(res["pushed"], ["/view?path=%2Fh", "/view?path=%2Fh%2Fa.py"])
        self.assertEqual(res["back"], ["/h", 300])
        self.assertEqual(res["forward"], ["/h/a.py", 2])

    def test_full_screen_hides_the_bars_takes_the_browser_full_screen_and_esc_or_leaving_it_ends_it(self):
        res = run_node(self, r"""
            let onFsChange = null;
            document.addEventListener = (type, fn) => { if (type === 'fullscreenchange') onFsChange = fn; };
            document.fullscreenElement = null;
            document.exitFullscreen = async () => { document.fullscreenElement = null; };
            const page = new El('div');
            const v = createViewer({ container: page, mode: 'drawer' });
            const shell = page.querySelector('.sbv-shell');
            shell.requestFullscreen = async () => { document.fullscreenElement = shell; };
            addFile('/h/a.md', 'markdown', { content: '# A' });
            await v.open('/h/a.md');
            const key = (k) => v.handleKey({ key: k, target: {}, preventDefault() {} });
            key('f');
            out.on = [shell.classList.contains('is-focus'), document.fullscreenElement === shell, v.isFocused()];
            key('Escape');
            out.esc = [shell.classList.contains('is-focus'), document.fullscreenElement];
            page.querySelector('[data-act="focus"]').click();
            document.fullscreenElement = null;   // the browser's own Esc
            onFsChange();
            out.left = shell.classList.contains('is-focus');
            key('F');
            page.querySelector('[data-act="focus-exit"]').click();
            out.button = shell.classList.contains('is-focus');
        """)
        self.assertEqual(res["on"], [True, True, True])
        self.assertEqual(res["esc"], [False, None])
        self.assertFalse(res["left"])
        self.assertFalse(res["button"])


if __name__ == "__main__":
    unittest.main()
