"""The page of the Chat without a browser (box/docs/chat-mode.md, "The page"): the fold of a conversation and the blocks it is drawn in
(web/app/chat-model.js), the text that is still being written (chat-text.js), and the catalogue (web/chat-catalog.js), which must have
every card there is. What needs a browser is in tests/slow/test_chat_browser.py.

Run: python3 tests/fast/test_chat_page.py
"""
import os
import re
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "box", "tests", "support"))
from helpers import ROOT, WEB  # noqa: E402
from _node_runner import run_node_script  # noqa: E402

PUBLIC = WEB
PRELUDE = """
import assert from 'node:assert/strict';
import { createModel, blocksOf, childrenOf, askedMenu, matchCommands, shortPath, typedOf, inputOf, programsOf, promptHistory, stepHistory } from './app/chat-model.js';
import { pathOf } from './app/box-rows.js';
import { whole, piecesOf } from './app/chat-text.js';
import { renderMarkdown } from './viewer/markdown.js';
const user = (id) => ({ id, type: 'user', text: id });
const text = (id, o = {}) => ({ id, type: 'text', text: id, ...o });
const step = (id, o = {}) => ({ id, type: 'tool', kind: 'read', status: 'done', ...o });
const loaded = (items, older = 0) => { const M = createModel(); M.apply({ op: 'conversation', conversation: { cursor: 'c1:10', older, items, asks: [], queue: [], live: {} } }); M.take(); return M; };
const told = (M, ...changes) => { M.apply({ op: 'changes', changes }); return M.take(); };
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class ChatPage(unittest.TestCase):
    def run_js(self, body):
        p = run_node_script(PRELUDE + body, cwd=PUBLIC, timeout=60)
        self.assertEqual(p.returncode, 0, p.stderr)

    def test_a_change_names_only_the_items_to_draw_again(self):
        self.run_js(r"""
        const M = loaded([{ ...user('u'), at: '2026-01-05T10:00:00Z' }, text('t', { text: 'He' })], 5);
        const d = told(M, { op: 'append', n: 11, item_id: 't', field: 'text', text: 'llo' });
        assert.deepEqual([[...d.items], d.list, d.all, M.cursor, M.byId.get('t').text], [['t'], false, false, 'c1:11', 'Hello']);
        assert.equal(told(M, { op: 'item', n: 12, item: step('s', { status: 'running', at: '2026-01-05T10:01:00Z' }) }).list, true);
        // a change of an item from before the ones in the page is not a new item
        const old = told(M, { op: 'item', n: 13, item: step('old', { at: '2026-01-05T09:00:00Z' }) });
        assert.deepEqual([M.byId.has('old'), old.items.size], [false, 0]);
        // and one this page does not know changes nothing but where it is
        told(M, { op: 'someday', n: 14 });
        assert.deepEqual([M.items.length, M.cursor], [3, 'c1:14']);
        """)

    def test_older_items_come_before_and_the_oldest_go_at_the_start_of_a_turn(self):
        self.run_js(r"""
        const items = Array.from({ length: 300 }, (_, i) => (i % 3 ? text(`t${i}`) : user(`u${i}`)));
        const M = loaded(items.slice(100), 100);
        M.prepend({ items: items.slice(40, 102), older: 40 });
        assert.deepEqual([M.items.length, M.items[0].id, M.before], [260, items[40].id, 40]);
        assert.equal(M.shed(100), true);
        assert.equal(M.items[0].type, 'user');
        assert.equal(M.before + M.items.length, 300);
        assert.equal(M.byId.size, M.items.length);
        assert.equal(M.shed(100), false);
        """)

    def test_quiet_steps_become_one_line_once_the_work_went_on(self):
        self.run_js(r"""
        const steps = [step('e', { kind: 'edit' }), ...Array.from({ length: 8 }, (_, i) => step(`r${i}`)), step('bad', { status: 'failed' }), step('now', { status: 'running' })];
        const blocks = blocksOf([user('u'), text('a'), ...steps, { id: 'empty', type: 'text', text: ' ' }, text('b')]);
        assert.deepEqual(blocks.map((b) => b.items.length), [1, 1, 11, 1]);
        const rows = (b) => b.rows.map((r) => (r.it ? r.it.id : `${r.items.length}`)).join();
        assert.equal(rows(blocks[2]), 'e,9,now');                                     // a change and a live one stay
        assert.equal(rows(blocksOf([user('u'), step('a'), step('b')])[1]), 'a,b');     // two are not worth a line
        const live = blocksOf([user('u'), ...Array.from({ length: 6 }, (_, i) => step(`r${i}`))], { turn: true });
        assert.equal(rows(live[1]), '2,r2,r3,r4,r5');                                 // at work, the newest are in view
        assert.deepEqual(blocks.map((b) => b.end), [false, false, false, true]);      // only the last words of a turn
        assert.equal(blocksOf([user('u'), text('a')], { turn: true })[1].end, false);   // and not while it goes on
        const helped = [step('h', { kind: 'agent' }), step('k', { parent: 'h' })];
        assert.equal(blocksOf(helped)[0].items.length, 1);
        assert.deepEqual(childrenOf(helped).get('h').map((x) => x.id), ['k']);
        """)

    def test_a_step_behind_the_line_never_comes_back_while_the_agent_works(self):
        self.run_js(r"""
        const seen = [];
        let before = new Set();
        const look = (items) => {
          const rows = blocksOf([user('u'), ...items], { turn: true })[1].rows;
          const now = new Set(rows.flatMap((r) => (r.fold ? r.items.map((i) => i.id) : [])));
          for (const id of before) assert.ok(now.has(id), `${id} came back`);
          for (const i of items) assert.ok(i.status !== 'running' || !now.has(i.id), `${i.id} runs behind the line`);
          before = now;
          seen.push(rows.filter((r) => r.it).length);
        };
        for (let n = 1; n <= 9; n++) for (const status of ['pending', 'running', 'done']) look([...Array.from({ length: n - 1 }, (_, i) => step(`r${i}`)), step(`r${n - 1}`, { status })]);
        assert.deepEqual(seen.slice(-12), Array(12).fill(4));
        before = new Set(); // two at once, and the first one ends last
        const five = Array.from({ length: 5 }, (_, i) => step(`r${i}`));
        look([...five, step('x', { status: 'running' }), step('y', { status: 'running' })]);
        look([...five, step('x', { status: 'running' }), step('y')]);
        look([...five, step('x'), step('y')]);
        look([...five, step('x'), step('y'), step('e', { kind: 'edit', status: 'running' })]);
        """)

    def test_a_thought_with_no_words_is_not_in_the_conversation(self):
        self.run_js(r"""
        const thought = (id, o) => ({ id, type: 'thought', text: '', ...o });
        const blocks = blocksOf([user('u'), thought('a', { live: true }), step('r'), thought('b', { live: false }), thought('c', { live: true, text: 'Hm' })], { turn: true });
        assert.deepEqual(blocks.map((b) => b.items.map((i) => i.id).join()), ['u', 'r,c']);
        """)

    def test_what_is_being_typed_is_read_out_of_a_json_that_is_not_closed(self):
        self.run_js(r"""
        const raw = JSON.stringify({ file_path: '/w/a.py', content: 'x = "é"\n\ty\\n = 1' });
        assert.deepEqual(typedOf(raw), { about: '', path: '/w/a.py', text: 'x = "é"\n\ty\\n = 1', lang: '/w/a.py' });
        for (let i = 0; i < raw.length; i++) assert.ok(!/file_path|^\{/.test(typedOf(raw.slice(0, i)).text));
        assert.equal(typedOf('{"file_path": "/w/a').path, '');                          // half a name is not one
        assert.deepEqual(typedOf('{"command": "ls -la').text, 'ls -la');
        // partial JSON while writing must never leak as a command, and non-execute plain text is not a command
        assert.deepEqual(inputOf({ kind: 'execute', status: 'writing', input: '{"command": "python3 -m py' }), {});
        assert.deepEqual(inputOf({ kind: 'execute', status: 'done', input: 'pytest -q' }), { command: 'pytest -q' });
        assert.deepEqual(inputOf({ kind: 'execute', status: 'done', input: '{ a; b; }' }), { command: '{ a; b; }' });
        assert.deepEqual(inputOf({ kind: 'plan', status: 'done', input: '## Plan\n1. Do it' }), {});
        assert.deepEqual(inputOf({ kind: 'plan', status: 'done', input: '{"plan": "## Plan"}' }), { plan: '## Plan' });
        // box-v1 places resolve against session cwd, home, and box root
        assert.equal(pathOf({ root: 'session', path: 'src/api.py' }, '/home/me', '/home/me/work'), '/home/me/work/src/api.py');
        assert.equal(pathOf({ root: 'session', path: '' }, '/home/me', '/home/me/work'), '/home/me/work');
        assert.equal(pathOf({ root: 'home', path: 'notes.md' }, '/home/me', '/home/me/work'), '/home/me/notes.md');
        assert.equal(pathOf({ root: 'box', path: 'etc/hosts' }, '/home/me', '/home/me/work'), '/etc/hosts');
        """)

    def test_a_command_is_told_by_its_programs_without_what_is_given_to_them(self):
        self.run_js(r"""
        for (const [command, said] of [
          ['cd /w; git status --short; git merge --ff-only main 2>&1 | tail -1; sed -n 1,2p a', 'git · sed'],
          ['grep -rn "a; b | c\\|d" web && ls', 'grep · ls'],
          ['FOO=1 sudo -n /usr/bin/podman ps', 'podman'],
          ['timeout 60 node x.mjs || true', 'node'],
          ["python3 - <<'EOF'\nimport os; os.x()\nEOF\nls", 'python3 · ls'],
          ['for f in *.py; do wc -l $f; done', 'wc'],
          ['X=$(git log | head -1); cat "$X"', 'cat'],
          ['make &> log; a; b; c', 'make · a · b …'],
          ['cd /w', 'cd'], ['echo "never closed', 'echo'], ['', ''],
        ]) assert.equal(programsOf(command), said, command);
        """)

    def test_the_letters_before_the_cursor_open_a_menu(self):
        self.run_js(r"""
        assert.deepEqual(askedMenu('/re', 3), { kind: 'command', word: 're', from: 0 });
        assert.deepEqual(askedMenu('look at @src/a', 14), { kind: 'file', word: 'src/a', from: 8 });
        for (const s of ['a /re', 'me@host', '/re x', 'plain']) assert.equal(askedMenu(s, s.length), null, s);
        const list = [{ name: 'preview' }, { name: 'review' }, { name: 'init' }];
        assert.deepEqual(matchCommands(list, 're').map((c) => c.name), ['review', 'preview']);
        assert.deepEqual([shortPath('/h/w/a.py', '/h/w', '/h'), shortPath('/h/x', '/h/w', '/h'), shortPath('/etc/x', '/h/w', '/h')], ['a.py', '~/x', '/etc/x']);
        """)

    def test_prompt_history_keeps_order_commands_and_stopped_turns(self):
        self.run_js(r"""
        const items = [
          { id: 'u1', type: 'user', text: 'first' },
          { id: 't1', type: 'text', text: 'reply' },
          { id: 'u2', type: 'user', text: '   ' },
          { id: 'u3', type: 'user', text: '/usage' },
          { id: 'u4', type: 'user', text: '/usage' },
          { id: 'sub', type: 'user', text: 'helper prompt', parent: 'agent1' },
          { id: 'i5', type: 'user', text: 'after stop', request_id: 'u5' },
        ];
        const queue = new Map([['msg_1', { message_id: 'msg_1', request_id: 'w1', text: 'queued' }]]);
        const sending = new Map([['w1', { id: 'w1', text: 'queued' }], ['s1', { id: 's1', text: 'in flight' }]]);
        // u_stopped was sent before u5 and stopped before the server echoed it; u_tail was stopped at the end
        const sent = [
          { id: 'u_stopped', text: 'stopped before echo' },
          { id: 'u5', text: 'after stop' },
          { id: 'w1', text: 'queued' },
          { id: 's1', text: 'in flight' },
          { id: 'u_tail', text: 'stopped last' },
        ];
        assert.deepEqual(
          promptHistory({ items, queue, sending, sent }),
          ['first', '/usage', 'stopped before echo', 'after stop', 'queued', 'in flight', 'stopped last'],
        );
        // consecutive duplicates collapse, non-consecutive duplicates stay
        assert.deepEqual(
          promptHistory({ items: [
            { id: '1', type: 'user', text: 'a' },
            { id: '2', type: 'user', text: 'a' },
            { id: '3', type: 'user', text: 'b' },
            { id: '4', type: 'user', text: 'a' },
          ] }),
          ['a', 'b', 'a'],
        );
        """)

    def test_history_stepping_preserves_draft_and_handles_multiline(self):
        self.run_js(r"""
        const entries = ['first', 'line 1\nline 2\nline 3', '/usage'];
        const list = () => entries;
        let st = { list: [], at: -1, draft: '', cycling: false };
        // ArrowDown outside history does nothing; ArrowUp on line 2 of a draft does nothing
        assert.equal(stepHistory(st, 1, { value: 'hi', start: 2, end: 2, list }).handled, false);
        assert.equal(stepHistory(st, -1, { value: 'd1\nd2', start: 5, end: 5, list }).handled, false);
        assert.equal(stepHistory(st, -1, { value: 'hi', start: 0, end: 2, list }).handled, false);
        // ArrowUp from line 1 enters history and saves draft; single-line caret lands at end
        let r = stepHistory(st, -1, { value: 'my draft', start: 8, end: 8, list });
        assert.deepEqual([r.handled, r.value, r.caret], [true, '/usage', 6]);
        st = r.st;
        // ArrowUp into a multiline item lands caret at 0 so further ArrowUp/ArrowDown never trap
        r = stepHistory(st, -1, { value: r.value, start: r.caret, end: r.caret, list });
        assert.deepEqual([r.handled, r.value, r.caret], [true, 'line 1\nline 2\nline 3', 0]);
        st = r.st;
        // Immediate ArrowDown while cycling steps back out even though caret is on line 1
        r = stepHistory(st, 1, { value: r.value, start: r.caret, end: r.caret, list });
        assert.deepEqual([r.handled, r.value, r.caret], [true, '/usage', 6]);
        st = r.st;
        // Step all the way to oldest and stay clamped at oldest
        r = stepHistory(st, -1, { value: r.value, start: r.caret, end: r.caret, list }); st = r.st;
        r = stepHistory(st, -1, { value: r.value, start: r.caret, end: r.caret, list }); st = r.st;
        assert.deepEqual([r.value, r.caret], ['first', 5]);
        r = stepHistory(st, -1, { value: r.value, start: r.caret, end: r.caret, list }); st = r.st;
        assert.deepEqual([r.handled, r.value], [true, 'first']);
        // Stepping forward through multiline places caret at end; past newest restores draft
        r = stepHistory(st, 1, { value: r.value, start: r.caret, end: r.caret, list }); st = r.st;
        assert.deepEqual([r.value, r.caret], ['line 1\nline 2\nline 3', 20]);
        // If user moves cursor into line 2 (cycling = false), ArrowUp and ArrowDown let the textarea move
        st = { ...st, cycling: false };
        assert.equal(stepHistory(st, -1, { value: r.value, start: 10, end: 10, list }).handled, false);
        assert.equal(stepHistory(st, 1, { value: r.value, start: 10, end: 10, list }).handled, false);
        // Once cursor reaches last line, ArrowDown steps forward again, then restores draft
        r = stepHistory(st, 1, { value: r.value, start: 20, end: 20, list }); st = r.st;
        assert.equal(r.value, '/usage');
        r = stepHistory(st, 1, { value: r.value, start: r.caret, end: r.caret, list }); st = r.st;
        assert.deepEqual([r.handled, r.value, r.caret, st.at], [true, 'my draft', 8, -1]);
        """)

    def test_a_text_cut_anywhere_never_shows_its_signs(self):
        self.run_js(r"""
        const doc = ['## The fix', '', 'It is **done** in `src/api.py`, see [the docs](https://example.com/a) and ~~not~~ *this*.', '', '- one', '- two', '  - **deep**', '',
          '```js', 'const a = `x`;', '```', '', '| a | b |', '| --- | --- |', '| 1 | 2 |', '', '1. first', '2. second', '', 'The end.'].join('\n');
        const shown = (s) => piecesOf(s).map((p) => renderMarkdown(p, '/w')).join('').replace(/<pre[\s\S]*?<\/pre>/g, '').replace(/<code[\s\S]*?<\/code>/g, '').replace(/<[^>]*>/g, '');
        for (let i = 1; i <= doc.length; i++) assert.doesNotMatch(shown(whole(doc.slice(0, i))), /\*\*|~~|```|\]\(|\| ?-|^\s*#/m, JSON.stringify(doc.slice(0, i).slice(-40)));
        const short = '| a | b |\n|:--|-:|\n| 1 | 2 |';
        assert.equal(whole(short), short); // a separator of one or two dashes is one
        // and what is drawn never goes back: the pieces before the last one stay as they were
        let before = [];
        for (let i = 1; i <= doc.length; i++) {
          const now = piecesOf(whole(doc.slice(0, i)));
          assert.deepEqual(now.slice(0, Math.max(0, before.length - 1)), before.slice(0, -1), doc.slice(0, i).slice(-30));
          if (now.length >= before.length) before = now;
        }
        """)

    def test_the_catalogue_has_every_card_in_every_state(self):
        self.run_js(r"""
        import words from './app/i18n/chat.js';
        import { ITEMS, ASKS } from './chat-catalog.js';
        const keys = (prefix) => Object.keys(words['en-US']).filter((k) => k.startsWith(prefix)).map((k) => k.slice(prefix.length)).sort();
        const items = Object.values(ITEMS).flat();
        const uniq = (list) => [...new Set(list)].sort();
        const cards = items.filter((i) => i.type === 'tool');
        assert.deepEqual(uniq(cards.map((i) => i.kind)), keys('did_'));
        for (const k of ['read', 'edit', 'execute']) assert.deepEqual(uniq(cards.filter((i) => i.kind === k).map((i) => i.status)), ['denied', 'done', 'failed', 'pending', 'running', 'stopped', 'writing']);
        assert.deepEqual(uniq(items.filter((i) => i.type === 'notice' && !['said', 'agent_error'].includes(i.code)).map((i) => (i.code === 'task' ? `task_${i.args.status}` : i.code))), keys('notice_'));
        assert.deepEqual(uniq(ASKS.flatMap((a) => (a.options || []).map((o) => o.code))), keys('opt_'));
        assert.deepEqual(uniq(items.map((i) => i.type)), ['notice', 'plan', 'text', 'thought', 'tool', 'user']);
        const { checker } = await import('%s');
        const wrong = checker('%s');
        for (const i of items) assert.equal(wrong('item', i), '', i.id);
        for (const a of ASKS) assert.equal(wrong('ask', a), '', a.id);
        """ % (os.path.join(ROOT, "container", "api", "schema.mjs"), os.path.join(os.path.dirname(ROOT), "contracts", "box-v1", "schemas")))

    def test_what_shows_terminals_knows_no_chat(self):
        """The terminal and the Chat meet at a contract each side of the box (app/tab-views.js, swarmbox_tabs_base.py), never at each other."""
        scripts = os.path.join(ROOT, "container", "scripts")
        for path, may in ((os.path.join(PUBLIC, "app", "terminal.js"), ()), (os.path.join(PUBLIC, "app.js"), ("initChat",)),
                          (os.path.join(PUBLIC, "app", "tab-views.js"), ()), (os.path.join(scripts, "swarmbox_tabs_base.py"), ())):
            with open(path) as f:
                found = re.findall(r"^\s*(?:import|from)\b[^\n]*chat[^\n]*", f.read(), re.M)
            found = [x for x in found if "/sysop-chat.js" not in x and not any("{ %s }" % m in x for m in may)]
            self.assertEqual(found, [], path)
        with open(os.path.join(scripts, "swarmbox-tabs.py")) as f:
            self.assertEqual(sorted(set(re.findall(r"swarmbox_chats\.(\w+)\(", f.read()))), ["beside"])

    def test_composer_menu_returns_focus_to_textarea_on_pointer_and_chip_on_keyboard(self):
        self.run_js(r"""
        const focused = [];
        class El {
          constructor(tag) {
            this.tagName = tag.toUpperCase();
            this.attrs = {};
            this.dataset = {};
            this.style = { setProperty() {} };
            this.children = [];
            this.listeners = new Map();
            this.hidden = false;
            this.value = '';
            this.parentElement = null;
            this.isConnected = false;
            this.classList = {
              _s: new Set(),
              add(...a) { a.forEach((x) => this._s.add(x)); },
              remove(...a) { a.forEach((x) => this._s.delete(x)); },
              toggle(x, on) { if (on === undefined) on = !this._s.has(x); if (on) this._s.add(x); else this._s.delete(x); return on; },
              contains(x) { return this._s.has(x); },
            };
          }
          set className(v) { this._cls = String(v || ''); this.classList._s = new Set(this._cls.split(/\s+/).filter(Boolean)); }
          get className() { return this._cls || ''; }
          set innerHTML(v) {
            this._html = v;
            this.children = [];
            for (const _ of String(v).match(/<span/g) || []) this.append(new El('span'));
          }
          get firstChild() { return this.children[0] || null; }
          get lastChild() { return this.children[this.children.length - 1] || null; }
          setAttribute(k, v) {
            this.attrs[k] = String(v);
            if (k === 'class') this.className = v;
            else if (k === 'hidden') this.hidden = true;
            else if (k.startsWith('data-')) {
              const dk = k.slice(5).replace(/-([a-z])/g, (_, c) => c.toUpperCase());
              this.dataset[dk] = String(v);
            }
          }
          getAttribute(k) { return this.attrs[k] ?? null; }
          removeAttribute(k) { delete this.attrs[k]; if (k === 'hidden') this.hidden = false; }
          append(...nodes) {
            for (const n of nodes.flat()) {
              if (!n || typeof n === 'string') continue;
              n.parentElement = this;
              this.children.push(n);
            }
          }
          replaceChildren(...nodes) { this.children = []; this.append(...nodes); }
          addEventListener(type, fn) {
            if (!this.listeners.has(type)) this.listeners.set(type, []);
            this.listeners.get(type).push(fn);
          }
          dispatch(type, ev = {}) {
            const event = { target: this, preventDefault() {}, stopPropagation() {}, ...ev };
            for (const fn of this.listeners.get(type) || []) fn(event);
          }
          focus(opts) { globalThis.document.activeElement = this; focused.push([this, opts || null]); }
          blur() { if (globalThis.document.activeElement === this) globalThis.document.activeElement = null; }
          contains(other) { let x = other; while (x) { if (x === this) return true; x = x.parentElement; } return false; }
          getBoundingClientRect() { return { top: 0, bottom: 20, height: 20 }; }
          queryAll(pred, out = []) { if (pred(this)) out.push(this); for (const c of this.children) c.queryAll(pred, out); return out; }
        }
        globalThis.document = {
          activeElement: null,
          createElement: (tag) => new El(tag),
          createTextNode: (t) => String(t),
        };
        globalThis.requestAnimationFrame = () => 0;
        globalThis.getComputedStyle = () => ({ minHeight: '50px', maxHeight: '340px' });
        globalThis.matchMedia = () => ({ matches: false });
        globalThis.window = { innerWidth: 1280, innerHeight: 860, addEventListener() {}, removeEventListener() {} };

        const { createComposer } = await import('./app/chat-composer.js');
        const patches = [];
        let model = 'one';
        const comp = createComposer({
          id: 's1',
          info: () => ({
            mode: 'ask',
            modes: [{ id: 'ask', name: 'Ask', role: 'ask' }],
            model,
            models: [{ id: 'one', name: 'One' }, { id: 'two', name: 'Two' }],
            efforts: ['low', 'high'],
            effort: 'high',
            commands: [],
            can: new Set(),
            turn: null,
          }),
          set: (v) => { patches.push(v); if (v.model) model = v.model; },
          stop: () => {},
          send: () => {},
          files: async () => [],
          notice: () => {},
        });
        comp.sync();
        const chip = comp.el.queryAll((n) => n.dataset.chip === 'model')[0];
        const pop = comp.el.queryAll((n) => n.classList.contains('c-pop'))[0];

        // 1. Pointer click on chip + pointer click on option -> focuses textarea (preventScroll: true), NOT chip
        chip.focus();
        chip.dispatch('click', { detail: 1 });
        assert.equal(pop.hidden, false);
        assert.equal(chip.getAttribute('aria-expanded'), 'true');
        const inCol = (key) => pop.queryAll((n) => n.dataset.col === key)[0].queryAll((n) => n.classList.contains('c-menu-item'));
        const opts = inCol('model');
        assert.equal(opts.length, 2);
        assert.equal(inCol('effort').length, 2, 'the effort is beside the models');
        assert.equal(document.activeElement.tagName, 'INPUT', 'the search has the focus');
        focused.length = 0;
        opts[1].dispatch('click', { detail: 1 });
        assert.equal(pop.hidden, true);
        assert.equal(chip.getAttribute('aria-expanded'), 'false');
        assert.deepEqual(patches, [{ model: 'two' }]);
        assert.equal(document.activeElement, comp.input);
        assert.deepEqual(focused.at(-1), [comp.input, { preventScroll: true }]);

        // 2. Pointer toggle-close on open chip -> also returns focus to textarea
        chip.focus();
        chip.dispatch('click', { detail: 1 });
        assert.equal(pop.hidden, false);
        focused.length = 0;
        chip.dispatch('click', { detail: 1 });
        assert.equal(pop.hidden, true);
        assert.equal(document.activeElement, comp.input);

        // 3. Keyboard open + ArrowDown + Enter -> preserves focus on the chip (keyboard nav contract)
        chip.focus();
        chip.dispatch('click', { detail: 0 });
        assert.equal(pop.hidden, false);
        const panel = () => pop.queryAll((n) => n.classList.contains('c-models'))[0];
        panel().dispatch('keydown', { key: 'ArrowDown' });
        focused.length = 0;
        panel().dispatch('keydown', { key: 'Enter' });
        assert.equal(pop.hidden, true);
        assert.equal(document.activeElement, chip);
        assert.deepEqual(patches, [{ model: 'two' }, { model: 'one' }]);

        // 4. Keyboard Escape -> closes and keeps focus on chip
        chip.dispatch('click', { detail: 0 });
        assert.equal(pop.hidden, false);
        panel().dispatch('keydown', { key: 'Escape' });
        assert.equal(pop.hidden, true);
        assert.equal(document.activeElement, chip);

        // 5. The arrow to the side goes to the effort, and Enter chooses it
        chip.dispatch('click', { detail: 0 });
        for (const key of ['ArrowRight', 'ArrowUp', 'Enter']) panel().dispatch('keydown', { key });
        assert.deepEqual(patches.at(-1), { effort: 'low' });

        // 6. The search keeps the models with every word; with none there Enter chooses nothing
        chip.dispatch('click', { detail: 0 });
        const q = document.activeElement;
        q.value = 'tw';
        q.dispatch('input');
        assert.equal(inCol('model').length, 1);
        q.value = 'nothing';
        q.dispatch('input');
        const n = patches.length;
        panel().dispatch('keydown', { key: 'Enter' });
        assert.equal(patches.length, n);
        """)

    def test_the_mark_of_the_message_being_read_is_the_last_that_began_above_the_line(self):
        self.run_js(r"""
        const { turnRead } = await import('./app/chat-turns.js');
        assert.equal(turnRead([-900, -200, 100, 700], 300), 2);
        assert.equal(turnRead([400, 700], 300), 0, 'none began: the first');
        """)


if __name__ == "__main__":
    unittest.main()
