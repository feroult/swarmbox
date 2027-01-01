// The rules of swarmbox-core, each by itself: names, the journal, the requests, what a change of state means, the words of the contract.
import { test } from 'node:test';
import { hashOf, idOf, messageOf, newId, uuidOf } from '../../container/api/ids.mjs';
import { Journal } from '../../container/api/journal.mjs';
import { Requests } from '../../container/api/requests.mjs';
import { eventsOf, tabFacts } from '../../container/core/facts.mjs';
import { askOf, chatView, itemOf, liveOf, tabView } from '../../container/core/shape.mjs';
import { pathOf, placeOf, start } from '../../container/api/words.mjs';
import { refusalOf } from '../../container/api/refusal.mjs';
import { checker } from '../../container/api/schema.mjs';
import { CONTRACT, CORE, assert, fs, path, sameSchemas, tempDir, valid } from '../support/core/kit.mjs';

const home = '/home/me';
const ctx = { home, folder: '/home/me/work', sent: (m) => (m === messageOf('0123abcd-4567-89ab-cdef-0123456789ab') ? { by: { client: 'cli', device: null, actor: null }, request: `req_${'A'.repeat(26)}` } : null) };
const T = 1767000000000;

test('a message has one name in two spellings, and a name is of its words', () => {
  for (const u of ['00000000-0000-0000-0000-000000000000', 'ffffffff-ffff-ffff-ffff-ffffffffffff', '0123abcd-4567-89ab-cdef-0123456789ab']) assert.equal(uuidOf(messageOf(u)), u);
  for (const [f, v] of [[messageOf, 'plan1'], [messageOf, undefined], [uuidOf, 'msg_0123456789'], [uuidOf, `msg_${'Z'.repeat(26)}`]]) assert.equal(f(v), null);
  assert.match(newId('ses'), /^ses_[0-9A-HJKMNP-TV-Z]{26}$/);
  assert.deepEqual([idOf('wt', '/a'), hashOf({ a: [1, null] })], ['wt_3AA3E8B10K9HYYADY00MQZDMHP', 'a290b55a84a4e851c13e570346d396a0'], 'what clients and the disk hold is good after an update');
  assert.equal(hashOf({ a: 1, b: [2, { c: 3, d: 4 }] }), hashOf({ b: [2, { d: 4, c: 3 }], a: 1 }));
  assert.notEqual(hashOf({ a: ['1'] }), hashOf({ a: [1] }));
});

test('the numbers of the journal go on after a stop, and after a crash of the process', (t) => {
  const dir = tempDir(t);
  const open = (boot = 'b1') => new Journal(dir, { boot });
  let j = open();
  for (let i = 0; i < 3; i++) j.add({ type: 'x' });
  const { id } = j;
  j = open(); // no goodbye, the same machine
  assert.deepEqual([j.id, j.head, j.add({ type: 'y' }).cursor], [id, 3, `${id}:4`]);
  fs.appendFileSync(path.join(dir, 'events.jsonl'), '{"n":5,"ev'); // cut in the middle of a line: nobody was told of it
  j = open();
  assert.equal(j.id === id, false); // the file does not say what was lost
  j.add({ type: 'z' });
  const next = j.id;
  j.close();
  assert.equal(open('b2').id, next); // another boot after a goodbye
});

test('a journal whose end may be lost begins again under another name', (t) => {
  const dir = tempDir(t);
  const j = new Journal(dir, { boot: 'b1' });
  j.add({ type: 'x' });
  const k = new Journal(dir, { boot: 'b2' });
  assert.deepEqual([k.id === j.id, k.head, k.place(j.cursor())], [false, 0, { reset: 'other_journal' }]);
  k.add({ type: 'x' });
  k.close();
  fs.writeFileSync(path.join(dir, 'events.jsonl'), '{"n":1}\n{"n":3}\n');
  assert.equal(new Journal(dir, { boot: 'b2' }).head, 0);
  const last = new Journal(dir, { boot: 'b2' });
  last.add({ type: 'x' });
  last.close();
  fs.appendFileSync(path.join(dir, 'events.jsonl'), 'what a bad disk left\n');
  assert.notEqual(new Journal(dir, { boot: 'b2' }).id, last.id, 'a whole line that cannot be read may have been an event');
});

test('an empty journal that is opened again is the same one, and one that let old events go is not taken for closed', (t) => {
  const dir = tempDir(t);
  const open = (boot) => new Journal(dir, { boot, limit: 5 });
  let j = open('b1');
  const { id } = j;
  j.close();
  j = open('b2');
  assert.deepEqual([j.id, j.head, j.cursor()], [id, 0, `${id}:0`]);
  for (let i = 0; i < 7; i++) j.add({ type: 'x' });
  assert.notEqual(open('b3').id, id, 'the machine went down without a word after the old ones were let go');
});

test('the journal keeps the newest events, and says who comes too late', (t) => {
  const j = new Journal(tempDir(t), { limit: 10, boot: 'b' });
  let saved = 0;
  j.beforeTrim = () => { saved = j.head; };
  for (let i = 0; i < 13; i++) j.add({ type: 'x' });
  assert.deepEqual([saved, j.oldest, j.place(j.cursor(1)), j.place(j.cursor(2)), j.place(j.cursor(14))], [12, 2, { reset: 'too_old' }, { n: 2 }, { reset: 'other_journal' }]);
  assert.deepEqual([j.after(2, 2).map((e) => e.n), j.after(12).map((e) => e.n), j.after(13), j.after(0, Infinity).length], [[3, 4], [13], [], 11]);
});

test('a request that was not answered before a crash is known, a refused one is forgotten, and who wrote a message is kept', (t) => {
  const dir = tempDir(t);
  const by = { client: 'cli', device: null, actor: null };
  let r = new Requests(dir, { limit: 4 });
  r.begin({ id: 'a', hash: '1', session: 's1', by, about: 'msg_a' });
  r.begin({ id: 'b', hash: '1', session: 's2', by, about: 'msg_b' });
  r.begin({ id: 'c', hash: '1', session: 's1', by, about: 'msg_c' });
  r.end('a', { x: 1 });
  r.drop('c');
  r = new Requests(dir, { limit: 4 });
  assert.deepEqual([r.get('a').done, r.get('b').done, r.get('c'), r.author('msg_c')], [{ x: 1 }, undefined, undefined, null]);
  r.open = (s) => s === 's1';
  for (const id of ['d', 'e', 'f', 'g']) r.begin({ id, hash: '1', session: 's1', by });
  for (const x of [r, new Requests(dir, { limit: 4 })]) {
    assert.deepEqual([[...x.byId.keys()], x.author('msg_a'), x.author('msg_b')], [['d', 'e', 'f', 'g'], { by, request: 'a', session: 's1' }, null]);
  }
});

test('of two answers to one ask, the author is the first that was not refused', (t) => {
  const dir = tempDir(t);
  const r = new Requests(dir);
  const by = (client) => ({ client, device: null, actor: null });
  for (const id of ['bad', 'good', 'late']) r.begin({ id, hash: id, session: 's', by: by(id), about: 's ask' });
  r.drop('bad');
  r.end('good', {});
  r.drop('late');
  for (const x of [r, new Requests(dir)]) assert.equal(x.author('s ask').request, 'good');
});

const S = (more) => ({ agent: 'demo', view: 'chat', state: 'idle', parked_for: null, problem: null, stuck_since: null, title: '', folder: { root: 'home', path: '' }, worktree: null, asks: 0, last_reply: null, ...more });
const kinds = (l) => l.map((e) => [e.type.slice(8), e.session.state, e.session.asks]);

test('the facts become events, each with the session as it was then', () => {
  const a = { id: 'a1', at: T, kind: 'permission', title: 'rm' };
  const facts = [{ id: '1.0', at: 1, what: 'turn_started', message: null }, { id: '2.0', at: 2, what: 'waiting', ask: a }, { id: '3.0', at: 3, what: 'waiting', ask: { ...a, id: 'a2' } },
    { id: '4.0', at: 4, what: 'answered', ask: a }, { id: '5.0', at: 5, what: 'answered', ask: { ...a, id: 'a2' } }, { id: '6.0', at: 6, what: 'turn_ended', outcome: 'failed', said: 'half' }, { id: '7.0', at: 7, what: 'turn_started', message: null }];
  const l = eventsOf(S(), S({ state: 'working', last_reply: 'half' }), facts);
  assert.deepEqual(kinds(l), [['turn_started', 'working', 0], ['waiting', 'waiting', 1], ['waiting', 'waiting', 2], ['answered', 'waiting', 1], ['answered', 'working', 0], ['turn_ended', 'failed', 0], ['turn_started', 'working', 0]]);
  assert.deepEqual([l[1].data, l[5].data, l[5].session.last_reply, l[5].at], [{ ask: { id: `a1.${T}`, kind: 'permission', title: 'rm' } }, { outcome: 'failed' }, 'half', 6]);
  assert.deepEqual(l.map((e) => e.session.waits_for ?? null), [null, 'rm', 'rm', 'rm', null, null, null], 'what it waits for, as long as it does');
  assert.deepEqual(kinds(eventsOf(null, S(), [facts[0], { ...facts[5], outcome: 'done' }])), [['opened', 'starting', 0], ['turn_started', 'working', 0], ['turn_ended', 'idle', 0]]);
  assert.deepEqual(eventsOf(S(), S(), []), []);
  assert.deepEqual(kinds(eventsOf(S(), S({ title: 'x' }), [])), [['changed', 'idle', 0]]);
  const stuck = eventsOf(S({ state: 'working' }), S({ state: 'working', stuck_since: '2026-01-01T00:00:00.000Z' }), []);
  assert.deepEqual([stuck[0].type, stuck[0].data], ['session.stuck', { since: '2026-01-01T00:00:00.000Z' }]);
  assert.equal(eventsOf(S({ state: 'working', stuck_since: 'x' }), S({ state: 'working' }), [])[0].type, 'session.changed');
});

test('a terminal tells its turns by its state', () => {
  const open = {};
  const walk = (...states) => states.slice(1).map((s, i) => tabFacts(S({ state: states[i] }), S({ state: s }), open, i + 1, 'ok?').map((f) => f.what + (f.outcome ? `:${f.outcome}` : '')).join(' '));
  assert.deepEqual(walk('idle', 'working', 'working', 'waiting', 'working', 'idle'), ['turn_started', '', 'waiting', 'answered', 'turn_ended:done']);
  assert.deepEqual(walk('idle', 'waiting', 'idle'), ['waiting', 'answered']); // a dialog before any turn
  assert.deepEqual(walk('idle', 'working', 'waiting', 'failed'), ['turn_started', 'waiting', 'answered turn_ended:failed']);
  assert.deepEqual(tabFacts(null, S({ state: 'working' }), {}, 1), []);
});

test('no path is absolute, and every place leads back', () => {
  for (const [file, root, rest] of [['/home/me/work', 'session', ''], ['src/a.py', 'session', 'src/a.py'], ['/home/me/work/../x', 'home', 'x'], ['/home/me/workshop', 'home', 'workshop'], ['~', 'home', ''], ['~/a', 'home', 'a'], ['/etc/hosts', 'box', 'etc/hosts'], ['/', 'box', '']]) {
    const p = placeOf(file, ctx);
    assert.deepEqual(p, { root, path: rest }, file);
    if (root !== 'session') assert.equal(pathOf(p, { home }), path.resolve('/home/me/work', file.replace('~', home)));
  }
  assert.deepEqual(placeOf('/x/y', { home: '/' }), { root: 'home', path: 'x/y' });
});

test('every state of a chat, of a terminal, and of a chat in a terminal', () => {
  const chat = (more) => chatView({ agent: 'demo', cwd: home, place: 'chat', status: 'idle', proc: true, asks: [], ...more }, null, { home });
  const state = (v) => [v.view, v.state, v.asks, v.problem && v.problem.message];
  assert.deepEqual(state(chat({ proc: false })), ['chat', 'starting', 0, null]);
  assert.deepEqual(state(chat({ proc: false, native_id: 'x' })), ['chat', 'idle', 0, null]);
  assert.deepEqual(state(chat({ proc: false, run: 1 })), ['chat', 'idle', 0, null]); // it was there, and the box stopped before the first message
  assert.deepEqual(state(chat({ status: 'needs', asks: [{}, {}] })), ['chat', 'waiting', 2, null]);
  assert.deepEqual(state(chat({ status: 'login' })), ['chat', 'login_needed', 0, null]);
  assert.deepEqual(state(chat({ status: 'error', error: 'no' })), ['chat', 'failed', 0, 'no']);
  assert.deepEqual(state(chat({ status: 'error', error: null })), ['chat', 'failed', 0, 'the agent stopped with an error']);
  const inTab = (row, was = null) => state(chatView({ agent: 'demo', cwd: home, place: 'terminal', status: 'terminal' }, was, { home, row }));
  assert.deepEqual(inTab({ status: { state: 'blocked' } }), ['terminal', 'waiting', 1, null]);
  assert.deepEqual(inTab(null, S()), ['terminal', 'starting', 0, null]);
  assert.deepEqual(inTab(undefined, S({ view: 'terminal', state: 'working' })), ['terminal', 'working', 0, null]); // its row is not here yet
  assert.deepEqual(state(tabView({ dir: '~', name: 'x', status: { state: 'error', msg: 'bad' } }, { home })), ['terminal', 'failed', 0, 'bad']);
  assert.deepEqual(state(tabView({ dir: '~', name: 'x' }, { home })), ['terminal', 'idle', 0, null]);
  assert.deepEqual(state(tabView({ agent: 'demo', dir: '~', name: 'x' }, { home })), ['terminal', 'starting', 0, null]); // it said nothing yet
  // the last words are told when the turn ends, not with each piece
  assert.equal(chatView({ agent: 'd', cwd: home, status: 'working', last: 'grow' }, S({ last_reply: 'old' }), { home }).last_reply, 'old');
  assert.equal(start('ab\u{1F600}', 3), 'ab');
});

test('an item of any adapter is one of the contract, or is not shown', () => {
  const items = [
    { type: 'user', text: 'x', id: '0123abcd-4567-89ab-cdef-0123456789ab' }, { type: 'user', text: undefined }, { type: 'text', looking: true }, { type: 'thought', text: null },
    { type: 'tool' }, { type: 'tool', name: '', kind: 'odd', status: 'odd', input: { a: 1 }, output: 5, exit: 'x', diffs: [{ path: '/etc/x', hunks: [{ oldStart: 1, newStart: 1, lines: [' a', '-b', '+c', '\\ No newline'] }] }] },
    { type: 'tool', input: { command: 'ls' }, output: 'x'.repeat(60000), back: true, exit: 2 }, { type: 'tool', kind: 'question', answers: { Color: 'blue', Size: ['a', 'b'] } },
    { type: 'plan', steps: [{ text: 'a', status: 'completed' }, { text: '', status: 'x' }, { text: 'b', status: 'in_progress' }] },
    { type: 'notice', level: 'odd', code: 'Not One', text: '', args: { a: 1, b: { c: 1 }, d: null } },
  ].map((i, n) => valid('item', itemOf({ id: `i${n}`, at: T, ...i }, ctx)));
  assert.deepEqual([items[5].output, items[6].output_cut, items[6].input, items[6].exit_code, items[7].output], ['5', true, 'ls', 2, 'Color: blue\nSize: a, b']);
  assert.deepEqual([items[5].diffs[0].file.root, items[5].diffs[0].hunks[0].lines.length, items[8].steps.map((s) => s.status), items[9].args], ['box', 3, ['done', 'running'], { a: 1 }]);
  assert.deepEqual([items[0].request_id, items[0].by.client, items[1].by, items[2].looking], [`req_${'A'.repeat(26)}`, 'cli', null, true]);
  assert.deepEqual(items[7].answers, [{ question: 'Color', answer: 'blue' }, { question: 'Size', answer: 'a, b' }]);
  const more = valid('item', itemOf({ id: 'm', at: T, type: 'tool', kind: 'question', questions: [{ text: 'Color' }], about: 'why', seconds: 2.6, created: true, links: [{ url: 'https://a.b', title: '' }, { url: 'javascript:x', title: 'x' }] }, ctx));
  assert.deepEqual([more.answers, more.about, more.seconds, more.created, more.links], [[{ question: 'Color', answer: null }], 'why', 3, true, [{ title: 'https://a.b', url: 'https://a.b' }]]);
  assert.equal(JSON.parse(itemOf({ id: 'p', at: T, type: 'tool', kind: 'plan', status: 'pending', plan: '# Plan' }, ctx).input).plan, '# Plan');
  for (const i of [{ type: 'text', hidden: true }, { type: 'plan', steps: [] }, { type: 'odd' }]) assert.equal(itemOf({ id: 'x', at: T, ...i }, ctx), null);
});

test('an ask and the live state of any adapter are those of the contract', () => {
  const a = valid('ask', askOf({ id: 'a1', at: T, kind: 'plan', title: undefined, text: '# Plan', options: [{ id: 'x', role: 'plan_edits' }, { id: 'y', label: 'No', role: 'plan_keep' }, { id: 'z', role: 'odd' }] }, ctx));
  assert.deepEqual(a.options.map((o) => [o.role, o.code]), [['approve', 'plan_edits'], ['keep_planning', 'plan_keep'], ['choice', 'odd']]);
  const asked = (more) => { const o = valid('ask', askOf({ id: 'a1', at: T, kind: 'permission', name: 'Tool', options: [{ id: 'always', label: 'Always', role: 'always', what: 'ls' }], ...more }, ctx)); return [o.name, o.command, o.input, o.text, o.options[0].what]; };
  assert.deepEqual([asked({ input: { q: 1 }, why: 'because' }), asked({ command: 'ls', input: { command: 'ls' }, about: 'List', why: 'no rule' })], [['Tool', null, '{\n  "q": 1\n}', 'because', 'ls'], ['Tool', 'ls', null, 'List', 'ls']]);
  const live = liveOf({ turn: 1, since: T, activity: 'x'.repeat(300), model: 'm', efforts: ['low'], models: [{ id: 'm' }, { id: 'n', efforts: ['high'] }], commands: [{ name: '' }, { name: 'go', hint: 'where' }], context: { used: 1.5, size: 0 }, cost: 'x', tasks: [{ id: 1 }] });
  assert.deepEqual([live.activity.length, live.models.map((m) => m.efforts), live.commands, live.context, live.cost_usd, live.tasks], [200, [['low'], ['high']], [{ name: 'go', about: 'where' }], null, null, [{ id: '1', name: '' }]]);
  valid('conversation', { session_id: `ses_${'0'.repeat(26)}`, cursor: 'a:1', items: [], older: 0, asks: [], queue: [], live });
  assert.deepEqual([live.since, live.efforts], [new Date(T).toISOString(), ['low']]);
  const filled = liveOf({ context: { used: 10, size: 20, parts: [{ name: 'Messages', tokens: 7.6 }, { name: 'Free', tokens: 0 }, { tokens: 3 }] } });
  assert.deepEqual([filled.context.parts, liveOf({ context: { used: 1, size: 2 } }).context.parts], [[{ name: 'Messages', tokens: 8 }], []]);
});

test('a refusal of a neighbour is told in the words of the contract', () => {
  const of = (e) => { const r = refusalOf(Object.assign(new Error('x'), e)); return [r.code, r.status, r.retryable]; };
  assert.deepEqual([of({ code: 'answered' }), of({ code: 'busy_tab' }), of({ away: true }), of({ code: 'new_word', status: 418 }), of({ code: 'ENOENT' })],
    [['already_answered', 409, false], ['busy', 409, true], ['unavailable', 503, true], ['new_word', 418, false], ['internal', 500, false]]);
  for (const code of ['busy', 'dialog_open', 'moving', 'no_start', 'not_ready', 'no_backend', 'no_session', 'lock_error', 'timeout']) assert.equal(of({ code })[2], true, `${code} may be asked again`);
  assert.deepEqual([refusalOf({}).message, refusalOf({ message: 'why' }).message], ['something went wrong', 'why']);
});

test('the schemas beside the core are those of the contract, and refuse what the contract refuses', () => {
  sameSchemas(path.join(CORE, 'contract'), CONTRACT);
});

test('a word of JSON Schema that is not known stops the core, it is not skipped', (t) => {
  const dir = tempDir(t);
  fs.writeFileSync(path.join(dir, 'x.schema.json'), '{"exclusiveMinimum": 1}');
  assert.throws(() => checker(dir)('x', 0), /exclusiveMinimum/);
});
