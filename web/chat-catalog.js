// The catalogue of the Chat's cards (/chat-catalog): every kind of item, notice and request, in every state it can be in, drawn by the
// code the Chat uses (app/chat-cards.js), so a change to a card is seen in all of them at once, on a computer and on a phone.
// tests/fast/test_chat_page.py checks that nothing the page can draw is missing here, and that each sample is what the box may send
// (contracts/box-v1). The samples are data, not words of the page.
import { el } from './app/dom.js';
import { applyI18n } from './app/i18n.js';
import { askEl, drawItem, setKids } from './app/chat-cards.js';
import { createTasks } from './app/chat-tasks.js';
import { DEFAULT_THEME, THEMES } from './app/themes.js';

const PIXEL = 'data:image/svg+xml,%3Csvg xmlns="http://www.w3.org/2000/svg" width="320" height="180"%3E%3Crect width="320" height="180" fill="%23394867"/%3E%3Ccircle cx="90" cy="80" r="34" fill="%23f1c27d"/%3E%3Cpath d="M0 180l110-70 70 40 60-50 80 80z" fill="%2314274e"/%3E%3C/svg%3E';
const SHOT = { id: '0123456789abcdef', mime: 'image/png' };
const sessionPlace = (path) => ({ root: 'session', path });
const home = (path) => ({ root: 'home', path });
const DIFF = [{ file: sessionPlace('src/api.py'), hunks: [{ old_start: 12, new_start: 12, lines: [' def get(self, key):', '-    return self.rows[key]', '+    row = self.rows.get(key)', '+    if row is None:', '+        raise NotFound(key)', '+    return row', ' ', ' def put(self, key, row):'] }] }];
const CREATE = [{ file: sessionPlace('src/errors.py'), hunks: [{ old_start: 0, new_start: 1, lines: ['+class NotFound(KeyError):', '+    status = 404', '+    def __init__(self, key):', '+        super().__init__(f"missing key: {key}")'] }] }];
const LONG = [{ file: home('work/src/table.py'), hunks: [{ old_start: 0, new_start: 1, lines: Array.from({ length: 48 }, (_, i) => `+row_${i + 1} = compute(${i + 1}, scale=${(i * 7) % 13})`) }] }];
const MD = `The endpoint now answers **404** for a key that is not there, and the tests cover it.

- \`src/api.py:12\` raises \`NotFound\`
- the handler turns it into a response
  - with the key in the message
1. Run \`make test\`
2. Look at [the docs](https://example.com)

\`\`\`python
def get(self, key):
    return self.rows.get(key)
\`\`\`

| case | before | after |
| --- | --- | --- |
| known key | 200 | 200 |
| unknown key | 500 | 404 |

> The old behaviour was a bug, not a contract.`;

let n = 0;
const item = (type, o = {}) => ({ id: `s${++n}`, type, at: '2026-01-05T14:32:00Z', parent: null, ...o });
const said = (text, o = {}) => item('user', { text, images: [], by: null, message_id: null, request_id: null, delivery: 'read', steered: false, ...o });
const wrote = (text, o = {}) => item('text', { text, live: false, images: [], looking: false, ...o });
const step = (kind, status, { input = null, ...o } = {}) => item('tool', {
  kind, status, name: kind, title: o.name || kind, output: null, output_cut: false, exit_code: null, diffs: [], images: [], background: false, about: null, seconds: null, created: false,
  links: [], answers: [], input: input && typeof input === 'object' ? JSON.stringify(input) : input, ...o,
});
const run = (status, o = {}) => step('execute', status, { name: 'Bash', input: 'python3 -m pytest tests/ -q', title: 'python3 -m pytest tests/ -q', about: 'Run the tests', ...o });

export const ITEMS = {
  user: [said('The api in @src/api.py answers 500 for a key that does not exist. Fix it, and add a test.'), said('Like in this picture', { images: [SHOT] }),
    said(Array.from({ length: 30 }, (_, i) => `line ${i + 1} of a long message`).join('\n')),
    ...[{ delivery: 'sent' }, { steered: true }, { delivery: 'later' }, { delivery: 'lost' }].map((o) => said('Cover the empty key too', o))],
  text: [wrote(MD), wrote('It is being written, and **the bold is not clo', { live: true }), wrote('', { looking: true })],
  thought: [item('thought', { text: 'The handler lets a KeyError out. A lookup with a default is not enough: the caller must know.', live: false }), item('thought', { text: 'Looking at', live: true })],
  read: ['writing', 'pending', 'running', 'done', 'failed', 'denied', 'stopped'].map((s) => step('read', s, { name: 'Read', title: '/home/agent/work/src/api.py', output: s === 'done' ? '1\timport json\n2\tfrom store import rows' : s === 'failed' ? 'No such file' : null })),
  edit: [step('edit', 'writing', { name: 'Edit', input: '{"file_path": "/home/agent/work/src/api.py", "old_string": "return self' }), step('edit', 'pending', { diffs: DIFF }), step('edit', 'running', { diffs: DIFF }), step('edit', 'done', { diffs: DIFF }),
    step('edit', 'done', { diffs: LONG }), step('edit', 'failed', { diffs: DIFF, output: 'The file changed since it was read' }), step('edit', 'denied', { diffs: DIFF }), step('edit', 'stopped', { diffs: DIFF })],
  execute: [run('writing', { about: null, title: 'Bash', input: '{"command": "python3 -m py' }), run('pending'), run('running', { seconds: 74 }), run('done', { output: '\u001b[32m14 passed\u001b[0m in 0.42s' }), run('done'), run('failed', { output: 'E   KeyError: 7\n1 failed, 13 passed in 0.51s' }), run('denied'), run('stopped')],
  search: [step('search', 'running', { name: 'Grep', title: 'NotFound' }), step('search', 'done', { name: 'Grep', title: 'NotFound', output: 'src/api.py:15\nsrc/errors.py:3' }), step('search', 'failed', { name: 'Grep', title: '(', output: 'bad pattern' })],
  fetch: [step('fetch', 'running', { name: 'WebFetch', title: 'https://example.com/spec' }), step('fetch', 'done', { name: 'WebFetch', title: 'https://example.com/spec', output: 'The spec says 404.' }), step('fetch', 'failed', { name: 'WebFetch', title: 'https://example.com/spec', output: 'timed out' })],
  mcp: [step('mcp', 'running', { name: 'mcp__notes__add', input: { title: 'Release', tags: ['a', 'b'] } }), step('mcp', 'done', { name: 'mcp__notes__add', input: { title: 'Release' }, output: 'added', images: [SHOT] }), step('mcp', 'failed', { name: 'mcp__notes__add', input: { title: 'Release' }, output: 'the server is away' })],
  real: [step('edit', 'done', { name: 'Write', created: true, diffs: CREATE }), run('failed', { exit_code: 2, output: 'no such file' }), run('done', { input: 'set -e\nmkdir -p site\npython3 -m http.server 8080', title: 'set -e', about: 'Serve the page' }), run('running', { background: true, about: 'Watch the build' }),
    step('search', 'done', { name: 'WebSearch', title: 'http 404', links: [{ title: '404 Not Found', url: 'https://example.com/404' }] })],
  other: [step('other', 'done', { name: 'Sleep', input: { seconds: 5 }, output: 'ok' })],
  agent: [step('agent', 'running', { name: 'Task', title: 'Look at the tests', input: { prompt: 'Find the tests of the api' } }), step('agent', 'done', { name: 'Task', title: 'Look at the tests', input: { prompt: 'Find the tests of the api' }, output: 'They are in `tests/test_api.py`.' })],
  question: [step('question', 'pending'), step('question', 'done', { answers: [{ question: 'Which database?', answer: 'SQLite' }, { question: 'Which tests?', answer: 'unit, slow' }] }), step('question', 'denied', { answers: [{ question: 'Which database?', answer: null }] })],
  planned: [step('plan', 'pending', { input: '# Plan' }), step('plan', 'done', { input: '## The plan\n\n1. Read the handler\n2. Fix it' }), step('plan', 'denied', { input: '## The plan\n\n1. Rewrite it all' })],
  plan: [item('plan', { steps: [{ text: 'Read the handler', status: 'done' }, { text: 'Fix the lookup', status: 'running' }, { text: 'Add a test', status: 'pending' }] })],
  notice: [['died', 'error', { why: 'exit 137' }], ['no_start', 'error', { why: 'it is broken today' }], ['agent_error', 'error', {}, 'API Error: 529 overloaded'], ['login', 'error'], ['ended', 'error', { why: 'max_turns' }], ['said', 'info', {}, 'Set the output style to Concise'],
    ['to_terminal', 'info'], ['to_chat', 'info'], ['cleared', 'info'], ['compacted', 'info', { before: 150000 }], ['stopped', 'info'], ['task', 'info', { status: 'completed', what: 'npm run dev' }], ['task', 'info', { status: 'failed', what: 'npm run dev' }], ['task', 'info', { status: 'stopped', what: 'npm run dev' }]]
    .map(([code, level, args = {}, text = code]) => item('notice', { code, level, args, text })),
};

const ROLE = { plan_edits: 'approve', plan_ask: 'approve', plan_keep: 'keep_planning', edits: 'always', folder: 'always' };
const opts = (...codes) => codes.map((code) => ({ id: code, role: ROLE[code] || code, code, label: code, what: code === 'always' ? 'python3 -m pytest' : null }));
const choice = (label, about = null, preview = null) => ({ label, about, preview });
export const ASKS = [
  { kind: 'permission', name: 'Bash', command: 'rm -r build && python3 -m build', text: 'Build the package again', options: opts('allow', 'always', 'deny') },
  { kind: 'permission', name: 'Edit', title: 'api.py', diffs: DIFF, options: opts('allow', 'edits', 'deny') },
  { kind: 'permission', name: 'mcp__notes__add', input: JSON.stringify({ title: 'Release' }), options: opts('allow', 'folder', 'deny') },
  { kind: 'plan', text: '## The plan\n\n1. Read the handler\n2. Fix the lookup\n3. Add a test', options: opts('plan_edits', 'plan_ask', 'plan_keep') },
  { kind: 'question', questions: [{ id: 'a', text: 'Which database should it use?', many: false, free: true, options: [choice('SQLite', 'One file, nothing to run'), choice('Postgres', 'For more than one server', 'postgres://db:5432/app')] }] },
  { kind: 'question', questions: [{ id: 'a', text: 'What to cover?', many: true, free: false, options: [choice('Unit'), choice('Slow')] }, { id: 'b', text: 'Anything else?', many: false, free: true, options: [] }] },
].map((a, i) => ({ id: `ask${i}`, at: '2026-01-05T14:32:00Z', title: a.name || a.kind, item_id: null, command: null, diffs: [], text: null, options: [], questions: [], name: null, input: null, ...a }));

const nodes = new Map();
const byId = new Map(Object.values(ITEMS).flat().map((it) => [it.id, it]));
const ctx = {
  cwd: '/home/agent/work', home: '/home/agent', denyWords: true, open() {}, again() {}, picture: () => PIXEL, settled() {},
  redraw: (id) => drawItem(nodes.get(id), byId.get(id), ctx),
};
const drawn = (it) => {
  const e = document.createElement('div');
  nodes.set(it.id, e);
  drawItem(e, it, ctx);
  if (it.type === 'text' && !it.live) e.dataset.end = '1';
  return e;
};
const isRow = (it) => it.type === 'thought' || (it.type === 'tool' && !['question', 'plan'].includes(it.kind));

function show(root) {
  for (const [name, items] of Object.entries(ITEMS)) {
    const group = el('section', { class: 'cat-group', 'data-group': name }, el('h2', { text: name }));
    if (items.every(isRow)) group.append(el('div', { class: 'c-steps' }, items.map(drawn)));
    else group.append(...items.map(drawn));
    root.append(group);
  }
  // a helper with steps of its own
  const helper = ITEMS.agent[1];
  setKids(nodes.get(helper.id), [step('search', 'done', { name: 'Grep', title: 'def test_', output: '14 lines' }), step('read', 'done', { name: 'Read', title: '/home/agent/work/tests/test_api.py', output: 'x' })].map((it) => { byId.set(it.id, it); return drawn(it); }));
  drawItem(nodes.get(helper.id), helper, ctx);
  // what runs in the background: one, and several
  const jobs = ['Run the slow tests inside the product image, two files at a time', 'Serve the preview', 'Watch the build'].map((name, i) => ({ id: `job${i}`, name }));
  root.append(el('section', { class: 'cat-group', 'data-group': 'tasks' }, el('h2', { text: 'tasks' }), [jobs.slice(0, 1), jobs].map((list) => {
    const d = createTasks({ stop: async () => true });
    d.draw(list, true);
    return el('div', { class: 'c-foot-in', style: { width: '100%' } }, d.el, el('div', { class: 'c-composer' }, el('div', { class: 'c-box' }, el('div', { class: 'c-ta-wrap' }, el('textarea', { class: 'c-input-box', rows: '2', 'aria-label': 'composer' })))));
  })));
  root.append(el('section', { class: 'cat-group', 'data-group': 'asks' }, el('h2', { text: 'asks' }), ASKS.map((a) => askEl(a, ctx, async () => false))));
}

if (typeof document !== 'undefined') {
  const setTheme = (name) => {
    const key = THEMES[name] ? name : DEFAULT_THEME;
    const theme = THEMES[key];
    for (const [k, v] of Object.entries(theme.css || {})) document.documentElement.style.setProperty(k, v);
    document.documentElement.dataset.theme = key;
    document.documentElement.dataset.colorScheme = (theme.css && theme.css['color-scheme']) || 'dark';
    return key;
  };
  let initial = DEFAULT_THEME;
  try {
    const q = new URLSearchParams(location.search).get('theme');
    initial = (q && THEMES[q]) ? q : (localStorage.getItem('swarmbox-herdr-theme') || DEFAULT_THEME);
  } catch (_) { /* a private window */ }
  const activeKey = setTheme(initial);
  const picker = document.getElementById('cat-theme');
  if (picker) {
    picker.replaceChildren(...Object.entries(THEMES).map(([k, t]) => el('option', { value: k, text: t.label })));
    picker.value = activeKey;
    picker.addEventListener('change', () => setTheme(picker.value));
  }
  applyI18n(document);
  show(document.getElementById('catalog'));
}
