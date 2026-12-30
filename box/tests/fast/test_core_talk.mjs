// A conversation as its followers get it, over an engine that says here what it likes (container/core/talk.mjs): each change once, the whole again to who
// is too far behind, and the end said to everybody. And the words of its items (shape.mjs).
// Run with: node --test tests/fast/test_core_talk.mjs
import { describe, test } from 'node:test';
import { itemOf, liveOf } from '../../container/core/shape.mjs';
import { Talk, Talks } from '../../container/core/talk.mjs';
import { assert, sleep } from '../support/core/kit.mjs';

const UUID = '0199b1de-0000-7000-8000-000000000001';
const ctx = { home: '/h', folder: '/h/w', sent: () => null };
const T = 1764590400000;
const ALL = { op: 'all', n: 1, items: [{ id: 'a', type: 'text', at: T, text: 'one', live: true }], asks: [], wants: [], info: {}, before: 0 };

function engine() {
  const E = { asked: [], offs: 0, over: 0 };
  E.chats = { stream: (where, told, lost) => { E.asked.push(where); Object.assign(E, { told, lost }); return () => { E.offs += 1; }; } };
  E.talk = (more = {}) => new Talk({ session: 'ses_1', address: 'c1', ctx, chats: E.chats, over: () => { E.over += 1; }, awayMs: 40, lingerMs: 1000, ...more });
  return E;
}
async function following(more) {
  const E = engine();
  const t = E.talk(more);
  const got = [];
  t.read(() => { got.push(t.n); });
  E.told({ op: 'hello', boot: 'b1' });
  E.told(structuredClone(ALL));
  await t.ready;
  return { E, t, got };
}
const changes = (t, from) => t.since(from).changes;

describe('talks', { concurrency: 6 }, () => {
test('words that grow are told as they come, and an item whole when more than its words changed', async () => {
  const { E, t } = await following();
  let n = t.n;
  const next = (o) => { E.told(o); const c = changes(t, n); n = t.n; return c.map(({ n: _, ...x }) => x); };
  assert.deepEqual(next({ op: 'append', id: 'a', field: 'text', text: ' two' }), [{ op: 'append', item_id: 'a', field: 'text', text: ' two' }]);
  assert.deepEqual(next({ op: 'append', id: 'none', field: 'text', text: 'x' }), []);
  assert.deepEqual(next({ op: 'set', id: 'a', patch: { live: true } }), [], 'nothing a client could see');
  assert.deepEqual(next({ op: 'set', id: 'a', patch: { live: false } }).map((c) => [c.op, c.item.text, c.item.live]), [['item', 'one two', false]]);
  assert.deepEqual(next({ op: 'set', id: 'b', patch: { type: 'tool', at: T, kind: 'shell', name: 'Bash', status: 'writing' } }).map((c) => c.op), ['item']);
  assert.deepEqual(next({ op: 'append', id: 'b', field: 'typing', text: 'ls' }).map((c) => [c.op, c.item && c.item.input]), [['item', 'ls']], 'its first letters: there was nothing to add to');
  assert.deepEqual(next({ op: 'append', id: 'b', field: 'typing', text: ' -l' }), [{ op: 'append', item_id: 'b', field: 'input', text: ' -l' }]);
  assert.deepEqual(next({ op: 'set', id: 'h', patch: { type: 'text', at: T, text: 'x', hidden: true } }), []);
  assert.deepEqual(next({ op: 'append', id: 'h', field: 'text', text: 'y' }), [], 'a hidden one grows unseen');
  assert.deepEqual(next({ op: 'set', id: 'h', patch: { hidden: false } }).map((c) => c.item.text), ['xy']);
  assert.deepEqual(next({ op: 'set', id: 'h', patch: { hidden: true } }), [{ op: 'item_gone', item_id: 'h' }]);
  assert.deepEqual(t.whole().items.map((i) => i.id), ['a', 'b']);
  assert.deepEqual(next({ op: 'wipe' }), [{ op: 'cleared' }]);
  assert.deepEqual(t.whole().items, []);
  assert.deepEqual(next({ op: 'news of tomorrow' }), []);
  E.told({ ...structuredClone(ALL), before: 'a' });
  assert.equal(t.whole().older, 'a');
  E.told({ op: 'wipe' });
  assert.equal(t.whole().older, 0, 'nor is there anything before them');
});

test('an output that grows past what is kept is told whole, with that it was cut', async () => {
  const { E, t } = await following();
  E.told({ op: 'set', id: 'b', patch: { type: 'tool', at: T, kind: 'execute', name: 'Bash', status: 'running', output: 'x'.repeat(59998) } });
  const n = t.n;
  E.told({ op: 'append', id: 'b', field: 'output', text: 'x' });
  E.told({ op: 'append', id: 'b', field: 'output', text: 'xx' });
  assert.deepEqual(changes(t, n).map((c) => [c.op, c.item && [c.item.output.length, c.item.output_cut]]), [['append', undefined], ['item', [60001, true]]]);
});

test('asks, messages for later and the state come and go once', async () => {
  const { E, t } = await following();
  const from = t.n;
  for (const o of [
    { op: 'ask', ask: { id: 1, at: T, kind: 'permission', title: 'Run' } }, { op: 'unask', id: 1 }, { op: 'unask', id: 1 },
    { op: 'want', want: { id: UUID, text: 'later', at: T } }, { op: 'want', want: { id: 'not of ours', text: 'x', at: T } }, { op: 'unwant', id: UUID }, { op: 'unwant', id: UUID },
    { op: 'info', patch: { activity: 'reads' } }, { op: 'info', patch: { activity: 'reads' } },
  ]) E.told(o);
  assert.deepEqual(changes(t, from).map((c) => c.op), ['ask', 'ask_gone', 'queued', 'unqueued', 'live']);
  E.told({ ...structuredClone(ALL), wants: [{ id: 'not of ours', at: T }, { id: UUID, text: 'later', at: T }], asks: [{ id: 2, at: T, kind: 'plan' }] });
  const w = t.whole();
  assert.deepEqual([w.queue.map((q) => q.text), w.asks.map((a) => a.kind)], [['later'], ['plan']]);
});

test('who is too far behind, or comes from another life of it, gets the whole; who is up to date gets nothing', async () => {
  const { E, t } = await following({ keep: 8 });
  const at = t.n;
  for (let i = 0; i < 20; i += 1) E.told({ op: 'append', id: 'a', field: 'text', text: `${i}` });
  assert.ok(t.changes.length <= 8);
  assert.ok(t.since(at).conversation, 'what it needs is gone');
  assert.ok(t.since(null).conversation && t.since(t.n + 1).conversation);
  assert.deepEqual(t.since(t.n), { changes: [], n: t.n });
  const { t: fresh } = await following();
  assert.deepEqual(fresh.since(fresh.n), { changes: [], n: fresh.n }, 'also before anything changed');
  const oldest = t.changes[0].n;
  assert.equal(t.since(oldest - 1).changes.length, t.changes.length, 'the one before the oldest kept is enough');
  assert.ok(t.since(oldest - 2).conversation);
  assert.deepEqual(t.since(t.n - 3, 2).changes.map((c) => c.n), [t.n - 2, t.n - 1], 'a page at a time');
  assert.equal(t.numberOf(`${t.id}:7`), 7);
  assert.equal(t.numberOf('other:7'), null);
  E.told(structuredClone(ALL));
  assert.ok(t.since(t.n - 1).conversation, 'the engine began again: nobody can go on');
});

test('a page is held until something comes, or until its time is over', async () => {
  const { E, t } = await following();
  const page = t.page(t.cursor(), 5000);
  E.told({ op: 'append', id: 'a', field: 'text', text: '!' });
  const p = await page;
  assert.deepEqual([p.changes.map((c) => c.text), p.conversation, p.cursor], [['!'], null, t.cursor()]);
  assert.deepEqual((await t.page(p.cursor, 5)).changes, []);
  assert.deepEqual((await t.page(p.cursor, 0)).changes, []);
  assert.ok((await t.page(null, 5000)).conversation);
  const last = t.page(p.cursor, 5000);
  E.told({ op: 'gone' });
  await assert.rejects(last, { code: 'not_found' });
});

test('who changed something waits until it is here, for this life of the engine, and not for ever', async () => {
  const { E, t } = await following();
  let there = false;
  const wait = t.reach({ boot: 'b1', n: 3 }).then(() => { there = true; });
  E.told({ op: 'info', n: 2, patch: {} });
  await sleep(0);
  assert.equal(there, false);
  E.told({ op: 'info', n: 3, patch: {} });
  await sleep(0);
  assert.equal(there, true, 'at once');
  await wait;
  await t.reach({ boot: 'b1', n: 1 });
  await t.reach({ boot: 'another', n: 1 }, 5);
  assert.equal(t.marks.size, 0);
});

test('an engine that falls is asked again from where it was; away for long, who follows is told', async () => {
  const { E, t, got } = await following();
  E.told({ op: 'append', id: 'a', field: 'text', text: '!', n: 9 });
  E.lost(new Error('fell'));
  await sleep(110);
  assert.equal(E.asked.length, 2);
  assert.match(E.asked[1], /after=9&boot=b1/);
  E.told({ op: 'info', patch: {} });
  E.lost(new Error('fell'));
  assert.equal(t.ended, undefined, 'it answered meanwhile: its absence is counted from now');
  await sleep(110);
  const seen = got.length;
  E.lost(new Error('fell'));
  assert.deepEqual([t.ended, t.why.code, E.over, got.length > seen], [true, 'unavailable', 1, true]);
});

test('one that is not there is refused; with nobody to wait for it, it is not asked again', async () => {
  const [a, b] = [engine(), engine()];
  const gone = a.talk();
  a.lost({ status: 404 });
  await assert.rejects(gone.ready, { code: 'not_found' });
  const away = b.talk();
  b.lost(new Error('no engine'));
  await assert.rejects(away.ready, { code: 'unavailable' });
  assert.deepEqual([away.ended, b.asked.length, b.over], [true, 1, 1]);
  const c = engine();
  const waited = c.talk();
  waited.read(() => {});
  c.lost(new Error('no engine'));
  await assert.rejects(waited.ready, { code: 'unavailable' });
  assert.equal(waited.ended, undefined, 'somebody follows: it is asked again');
  waited.end(null);
});

test('one nobody listens to is let go, after a while', async () => {
  const E = engine();
  const t = E.talk({ lingerMs: 20 });
  const off = t.read(() => {});
  E.told(structuredClone(ALL));
  await sleep(40);
  assert.equal(t.ended, undefined);
  off();
  t.read(() => {})();
  await sleep(40);
  assert.deepEqual([t.ended, E.offs], [true, 1]);
});

test('a session has one conversation for all; when it moves, the old one ends', async () => {
  const E = engine();
  const all = new Talks({ chats: E.chats });
  const [one, two] = [all.of('ses_1', 'c1', ctx), all.of('ses_1', 'c1', ctx)];
  E.told(structuredClone(ALL));
  assert.equal(await one, await two);
  const moved = all.of('ses_1', 'c2', ctx);
  E.told(structuredClone(ALL));
  assert.notEqual(await moved, await one);
  assert.equal((await one).why.code, 'unavailable');
  assert.equal(all.open.size, 1);
  all.stop();
  assert.equal(all.open.size, 0);
});

test('an item in the words of the contract, from what an adapter may leave out or get wrong', () => {
  const item = (o) => itemOf({ id: 'x', at: T, ...o }, ctx);
  const call = (o) => item({ type: 'tool', kind: 'shell', name: 'Bash', status: 'done', ...o });
  assert.deepEqual([call({ input: {} }).input, call({ input: '' }).input, call({ input: { command: 'ls' } }).input, call({ kind: 'mcp', input: { command: 'ls' } }).input], [null, null, 'ls', '{\n  "command": "ls"\n}']);
  assert.deepEqual([call({}).output, call({ output: '' }).output, call({ output: null }).output, call({ output: 'x' }).output, call({ answers: { 'Which?': ['a', 'b'] } }).output], [null, '', null, 'x', 'Which?: a, b']);
  assert.deepEqual([call({ kind: 'odd', status: 'odd' })].map((c) => [c.kind, c.status, c.exit_code, c.seconds]), [['other', 'running', null, null]]);
  assert.deepEqual([call({ exit: 0, seconds: 1.6 }), call({ seconds: -1 }), call({ seconds: 0 })].map((c) => [c.exit_code, c.seconds]), [[0, 2], [null, null], [null, 0]]);
  assert.deepEqual(call({ links: [{ url: 'https://a.dev' }, { url: 'javascript:x', title: 'no' }, { url: 'http://b.dev', title: 'B' }] }).links, [{ title: 'https://a.dev', url: 'https://a.dev' }, { title: 'B', url: 'http://b.dev' }]);
  assert.deepEqual(call({ kind: 'question', questions: [{ text: 'Which?' }, { text: '' }] }).answers, [{ question: 'Which?', answer: null }]);
  assert.match(call({ kind: 'plan', plan: 'do it', input: 'x' }).input, /"plan": "do it"/);
  assert.deepEqual(call({ diffs: [{ path: '/h/w/a', hunks: [{ oldStart: -1, lines: ['+a', '\\ No newline', ' b'] }] }] }).diffs[0].hunks, [{ old_start: 0, new_start: 0, lines: ['+a', ' b'] }]);
  assert.equal(item({ type: 'plan', steps: [{ text: '' }] }), null);
  assert.equal(item({ type: 'odd' }), null);
  assert.deepEqual([item({ type: 'notice', level: 'loud', code: 'A b', args: { a: 1, b: {}, c: false } })].map((n) => [n.level, n.code, n.text, n.args]), [['info', 'said', 'A b', { a: 1, c: false }]]);
  assert.deepEqual([item({ type: 'text', looking: true })].map((i) => [i.live, i.looking]), [[true, true]]);
});

test('the state of a conversation, with what each model takes and only a context that has a size', () => {
  const l = liveOf({ model: 'm1', efforts: ['low'], models: [{ id: 'm1' }, { id: 'm2' }, { id: 'm3', efforts: ['high'] }], context: { size: 0, used: 5 }, cost: -1, commands: [{ name: 'x', hint: 'h' }, { name: '' }] });
  assert.deepEqual([l.models.map((m) => m.efforts), l.context, l.cost_usd, l.commands], [[['low'], [], ['high']], null, null, [{ name: 'x', about: 'h' }]]);
  const c = liveOf({ context: { size: 100.4, used: -3, parts: [{ name: 'a', tokens: 1 }, { name: 'b', tokens: 0.5 }, { tokens: 9 }] }, cost: 0 });
  assert.deepEqual([c.context, c.cost_usd], [{ used: 0, size: 100, parts: [{ name: 'a', tokens: 1 }] }, 0]);
});
});
