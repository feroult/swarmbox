// What a client sees when its neighbours of the core say only a part (container/core/shape.mjs): a name, a word or a list that is missing never leaves a hole.
// Run with: node --test tests/fast/test_core_shape.mjs
import test from 'node:test';
import { agentOf, askOf, chatView, itemOf, liveOf, parkedView, tabView } from '../../container/core/shape.mjs';
import { assert, valid } from '../support/core/kit.mjs';

const home = '/home/me';
const ctx = { home, folder: `${home}/work`, sent: () => null };
const T = 1767000000000;
const chat = (more, was = null, o = {}) => chatView({ agent: 'demo', cwd: home, place: 'chat', status: 'idle', proc: true, asks: [], ...more }, was, { home, ...o });
const inTab = (row, more, was = null) => chat({ place: 'terminal', status: 'terminal', ...more }, was, { row });
const tab = (more) => tabView({ dir: '~', name: 'x', ...more }, { home });
const item = (more) => valid('item', itemOf({ id: 'i', at: T, type: 'tool', ...more }, ctx));
const ask = (more) => valid('ask', askOf({ id: 'a1', at: T, kind: 'permission', options: [{ id: 'y' }], ...more }, ctx));

test('a worktree is told only when its place, its branch and its base are all known', () => {
  const labels = { 'swarmbox.worktree': '/w', 'swarmbox.branch': 'b', 'swarmbox.base': 'main' };
  const { id, ...rest } = chat({ labels }).worktree;
  assert.match(id, /^wt_/);
  assert.deepEqual(rest, { branch: 'b', base: 'main' });
  for (const part of Object.keys(labels)) assert.equal(chat({ labels: { ...labels, [part]: undefined } }).worktree, null, `without ${part}`);
  assert.equal(tab({ worktree: { path: '/w', branch: 'b', base: 'main' } }).worktree.id, id, 'the same one, whoever works in it');
});

test('what a session waits for is one line, from the screen, else from what the agent said, else nothing', () => {
  const waiting = (more) => ({ status: { state: 'blocked', msg: 'said' }, ...more });
  for (const see of [tab, inTab]) {
    assert.deepEqual([see(waiting({ asks: 'on\n  the screen ' })).waits_for, see(waiting()).waits_for, see({ status: { state: 'blocked' } }).waits_for], ['on the screen', 'said', null]);
    assert.equal(see({ status: { state: 'working', msg: 'said' }, asks: 'old' }).waits_for, null);
  }
  const was = { view: 'terminal', state: 'waiting', last_reply: null };
  assert.deepEqual([inTab(undefined, {}, was).state, inTab(undefined, {}, was).waits_for], ['waiting', null], 'its terminal is not here yet');
  assert.deepEqual([chat({ status: 'needs', asks: [{ title: 'run it?' }, { title: 'second' }] }).waits_for, chat({ status: 'needs' }).waits_for], ['run it?', null]);
});

test('why an agent failed is in its words, and in ours when it gave none', () => {
  const failed = (msg) => ({ status: { state: 'error', msg } });
  for (const see of [tab, inTab]) assert.deepEqual([see(failed('no money')).problem.message, see(failed('')).problem.message], ['no money', 'the agent stopped with an error']);
});

test('a chat keeps its last answer for the list when its turn is over, and one that only did something is not starting', () => {
  assert.deepEqual([chat({ last: 'done' }).last_reply, chat({}).last_reply, chat({ status: 'working', last: 'grows' }).last_reply], ['done', null, null]);
  assert.equal(chat({ last: 'x'.repeat(5000) }).last_reply.length < 1000, true);
  assert.deepEqual([chat({ proc: false }).state, chat({ proc: false, fact: '1.0' }).state], ['starting', 'idle']);
  const { asks, waits_for: waits, last_reply: last, state } = parkedView(chat({ last: 'done', status: 'needs', asks: [{ title: 'x' }] }));
  assert.deepEqual([asks, waits, last, state], [0, null, null, 'parked'], 'nothing asks once nothing runs');
  assert.deepEqual([chat({}).kept, tab({}).kept, tab({ keep: false }).kept], [true, true, false]);
});

test('an agent has a name, modes of known kinds, and only what it can really do', () => {
  const a = agentOf({ id: 'demo', installed: 1 }, { can: { stop_task: true, resume: false, model: 'yes', 'Not a word': true }, bypass: 'yolo', modes: [{ id: 'plan', role: 'plan', name: 'Plan', about: 'thinks' }, { id: 'yolo' }, { id: 'new', role: 'of tomorrow' }] });
  assert.deepEqual([a.name, a.installed, a.views, a.can], ['demo', true, ['chat', 'terminal'], ['stop_task']]);
  assert.deepEqual(a.modes, [{ id: 'plan', name: 'Plan', role: 'plan', about: 'thinks' }, { id: 'yolo', name: 'yolo', role: 'bypass', about: null }, { id: 'new', name: 'new', role: 'ask', about: null }]);
  assert.deepEqual(agentOf({ id: 'sh', label: 'Shell' }), { id: 'sh', name: 'Shell', installed: false, views: ['terminal'], modes: [], can: [] });
});

test('what goes into an action is shown as text: a command alone, the whole of an MCP call, nothing when it is empty', () => {
  const input = { command: 'ls', cwd: '/x' };
  assert.deepEqual([item({ input }).input, JSON.parse(item({ input, kind: 'mcp' }).input), item({ input: 'raw' }).input], ['ls', input, 'raw']);
  for (const none of [undefined, null, '', {}]) assert.equal(item({ input: none }).input, null);
  assert.deepEqual([item({ status: 'writing', typing: '{"com', input }).input, item({ status: 'writing', input }).input], ['{"com', null], 'while it is written, what is there of it');
  assert.deepEqual(JSON.parse(item({ kind: 'plan', plan: '# P', input: { file: 'a' } }).input), { file: 'a', plan: '# P' });
  assert.deepEqual(JSON.parse(item({ kind: 'plan', plan: '# P', input: 'words' }).input), { plan: '# P' });
  assert.equal(item({ kind: 'plan', input: 'words' }).input, 'words');
});

test('an action has a name, a kind and a state of the contract whatever its adapter says, and an output that is empty is not one that is missing', () => {
  const kept = (i) => [i.name, i.kind, i.status];
  assert.deepEqual([kept(item({ name: 'Bash', kind: 'execute', status: 'done' })), kept(item({ kind: 'read' })), kept(item({ kind: 'odd', status: 'odd' })), kept(item({}))], [['Bash', 'execute', 'done'], ['read', 'read', 'running'], ['odd', 'other', 'running'], ['other', 'other', 'running']]);
  assert.deepEqual([item({ output: '' }).output, item({ output: null }).output, item({}).output, item({ output: 'x' }).output_cut], ['', null, null, false]);
  assert.deepEqual([item({ seconds: 0 }).seconds, item({ seconds: -1 }).seconds, item({ seconds: NaN }).seconds, item({ exit: 0 }).exit_code], [0, null, null, 0]);
  const q = item({ kind: 'question', answers: { Color: null, '': 'x', Size: ['a', 'b'] } });
  assert.deepEqual(q.answers, [{ question: 'Color', answer: null }, { question: 'Size', answer: 'a, b' }]);
  assert.deepEqual(item({ diffs: [{ path: 'a' }, { path: 'b', hunks: [{ oldStart: -1 }] }] }).diffs.map((d) => d.hunks), [[], [{ old_start: 0, new_start: 0, lines: [] }]]);
});

test('a message of a person says how far it got, and nothing odd of an adapter goes out', () => {
  const of = (more) => { const i = valid('item', itemOf({ id: 'i', at: T, type: 'user', text: 'x', ...more }, ctx)); return [i.delivery, i.steered]; };
  assert.deepEqual([{}, { delivery: 'sent' }, { delivery: 'later' }, { delivery: 'lost' }, { delivery: 'read', steered: true }, { delivery: 'odd' }].map(of),
    [['read', false], ['sent', false], ['later', false], ['lost', false], ['read', true], ['read', false]]);
});

test('a text says when it still grows, and a notice always says something', () => {
  const of = (more) => itemOf({ id: 'i', at: T, ...more }, ctx);
  const text = (more) => { const i = valid('item', of({ type: 'text', text: 'x', ...more })); return [i.live, i.looking]; };
  assert.deepEqual([text({}), text({ live: true }), text({ looking: true })], [[false, false], [true, false], [true, true]]);
  assert.deepEqual([of({ type: 'thought', live: 1 }).live, of({ type: 'thought' }).live], [true, false]);
  const notice = (more) => { const i = valid('item', of({ type: 'notice', ...more })); return [i.level, i.code, i.text]; };
  assert.deepEqual([notice({ level: 'error', code: 'limit', text: 'No more' }), notice({ code: 'limit' }), notice({})], [['error', 'limit', 'No more'], ['info', 'limit', 'limit'], ['info', 'said', 'notice']]);
});

test('an ask shows its command, its change or what goes in, never two of them, and each choice has words', () => {
  const shown = (a) => [a.command, a.input && JSON.parse(a.input), a.diffs.length];
  const input = { q: 1 };
  assert.deepEqual([shown(ask({ input })), shown(ask({ input, command: 'ls' })), shown(ask({ input, diffs: [{ path: 'a' }] })), shown(ask({}))], [[null, input, 0], ['ls', null, 0], [null, null, 1], [null, null, 0]]);
  assert.deepEqual([ask({ text: 'a', about: 'b', why: 'c' }).text, ask({ about: 'b', why: 'c' }).text, ask({}).text, ask({ kind: 'odd' }).kind], ['a', 'b', null, 'permission']);
  assert.deepEqual(ask({ options: [{ id: 'y' }, { id: 'n', label: 'No', role: 'deny' }, { id: 'o', role: 'Not One' }] }).options.map((o) => [o.label, o.role, o.code]), [['y', 'choice', null], ['No', 'deny', 'deny'], ['o', 'choice', null]]);
  const question = ask({ kind: 'question', options: [{ id: 'x' }], questions: [{ id: 'q1', options: [{ id: 'o1', about: 'why' }, { id: 'o2', label: 'Two', preview: 'code' }], multi: true }, { id: 'q2', text: 'Which?', free: true }] });
  assert.deepEqual([question.options, question.questions.map((q) => [q.text, q.many, q.free])], [[], [['q1', true, false], ['Which?', false, true]]]);
  assert.deepEqual(question.questions[0].options, [{ label: 'o1', about: 'why', preview: null }, { label: 'Two', about: null, preview: 'code' }]);
  assert.deepEqual(ask({ questions: [{ id: 'q1' }] }).questions, []);
});

test('what an agent is at now: models by name, the efforts of the one in use, a context and a cost only when they are known', () => {
  const live = liveOf({ model: 'm', efforts: ['low'], models: [{ id: 'm' }, { id: 'n', name: 'N' }], commands: [{ name: 'a', about: 'does', hint: 'where' }], context: { size: 9.6 }, cost: 0 });
  assert.deepEqual(live.models.map((m) => [m.name, m.efforts]), [['m', ['low']], ['N', []]]);
  assert.deepEqual([live.commands, live.context, live.cost_usd, live.turn, live.since, live.activity], [[{ name: 'a', about: 'does' }], { used: 0, size: 10, parts: [] }, 0, false, null, null]);
  assert.deepEqual([liveOf({ cost: -1 }).cost_usd, liveOf({}).context, liveOf({ turn: true }).turn], [null, null, true]);
});
