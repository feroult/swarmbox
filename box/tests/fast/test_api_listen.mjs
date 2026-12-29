// One client on the WebSocket of an API (container/api/listen.mjs): what it follows, each from its own place, and what it is told of the rest. The socket and
// what is followed are in memory: a test says when there is room and when something is new.
// Run with: node --test tests/fast/test_api_listen.mjs
import test from 'node:test';
import { Journal } from '../../container/api/journal.mjs';
import { listen } from '../../container/api/listen.mjs';
import { notFound } from '../../container/api/refusal.mjs';
import { FakeSocket } from '../support/core/terminals.mjs';
import { assert, sleep, tempDir, until } from '../support/api/kit.mjs';

/** Something that is followed: `add` says something new, `close` ends it. */
function stream() {
  const s = { id: 'a', said: [], readers: new Set(), opened: 0, ended: false, why: null };
  return Object.assign(s, {
    numberOf: (cursor) => (cursor.startsWith('a:') ? Number(cursor.slice(2)) : null),
    since: (n) => (n === null || n > s.said.length ? { whole: [...s.said], n: s.said.length } : { changes: s.said.slice(n), n: s.said.length }),
    read: (f) => { s.readers.add(f); return () => s.readers.delete(f); },
    tell: () => { for (const f of s.readers) f(); },
    add: (...words) => { s.said.push(...words); s.tell(); },
    close: (why) => { s.ended = true; s.why = why; s.tell(); },
  });
}
function world(t, { limit = 10, open, check = () => '', ...more } = {}) {
  const ws = new FakeSocket();
  const journal = new Journal(tempDir(t), { limit });
  const s = stream();
  const heres = [];
  const tell = (x) => (x.whole ? { op: 'whole', all: x.whole } : x.changes.length ? { op: 'more', changes: x.changes } : null);
  listen(ws, { journal, check, togetherMs: 0, here: (who, m) => heres.push(who === ws && (m ? m.state : null)), channels: { talk: { open: open ? () => open(s) : async () => s, tell } }, ...more });
  t.after(() => ws.gone());
  return { ws, journal, s, heres, follow: (id, after) => ws.say({ op: 'listen', id, channel: 'talk', ...(after === undefined ? {} : { after }) }), events: (id, after = null, types = null) => ws.say({ op: 'listen', id, channel: 'events', after, types }) };
}
const of = (ws, id) => ws.told.filter((m) => m.id === id).map(({ id: _, ...m }) => m);

test('what is followed is given whole, or from where the client was; then what is new, once', async (t) => {
  const { ws, s, follow } = world(t);
  s.add('one', 'two');
  follow('new'); follow('back', 'a:1'); follow('other', 'b:1');
  await until(() => s.readers.size === 3);
  s.add('three');
  await until(() => of(ws, 'back').length === 3 && of(ws, 'new').length === 2);
  assert.deepEqual(of(ws, 'new'), [{ op: 'whole', all: ['one', 'two'] }, { op: 'more', changes: ['three'] }]);
  assert.deepEqual(of(ws, 'back'), [{ op: 'listening', cursor: 'a:1' }, { op: 'more', changes: ['two'] }, { op: 'more', changes: ['three'] }]);
  assert.deepEqual(of(ws, 'other')[0], { op: 'whole', all: ['one', 'two'] });
  ws.say({ op: 'unlisten', id: 'new' });
  assert.deepEqual([of(ws, 'new').at(-1), s.readers.size], [{ op: 'unlistened' }, 2]);
});

test('a number that is not known there gets the whole, and is not said to be listening', async (t) => {
  const { ws, s, follow } = world(t);
  follow('c', 'a:9');
  await until(() => s.readers.size);
  assert.deepEqual(of(ws, 'c'), [{ op: 'whole', all: [] }]);
});

test('what comes together goes in one message, and nothing while the client has no room', async (t) => {
  const { ws, s, follow } = world(t, { room: 100, togetherMs: 5 });
  follow('c', 'a:0');
  await until(() => s.readers.size);
  s.add('one'); s.add('two');
  await until(() => of(ws, 'c').length === 2);
  assert.deepEqual(of(ws, 'c')[1], { op: 'more', changes: ['one', 'two'] });
  ws.behind = 100;
  s.add('three');
  await sleep(15);
  assert.equal(of(ws, 'c').length, 2);
  ws.behind = 0;
  ws.emit('drain');
  assert.deepEqual(of(ws, 'c')[2], { op: 'more', changes: ['three'] });
});

test('the end of what is followed is told with its reason, once, and nothing after it', async (t) => {
  const { ws, s, follow } = world(t);
  follow('a', 'a:0'); follow('b', 'a:0');
  await until(() => s.readers.size === 2);
  ws.say({ op: 'unlisten', id: 'b' });
  s.close(notFound('session'));
  await until(() => of(ws, 'a').length === 2);
  assert.deepEqual([of(ws, 'a')[1].error.code, s.readers.size, of(ws, 'b').at(-1).op], ['not_found', 0, 'unlistened']);
  follow('late');
  await until(() => of(ws, 'late').length);
  s.why = null;
  follow('later');
  await until(() => of(ws, 'later').length);
  assert.deepEqual([of(ws, 'later')[0].error.code, of(ws, 'later')[0].error.retryable, s.readers.size], ['unavailable', true, 0]);
});

test('a client that changes its mind while something opens hears only of what it asked last', async (t) => {
  const opening = [];
  const { ws, s, follow } = world(t, { open: (x) => new Promise((ok, no) => { opening.push({ ok: () => ok(x), no }); }) });
  follow('c', 'a:0');
  ws.say({ op: 'unlisten', id: 'c' });
  follow('c');
  opening[0].no(notFound('session'));
  opening[1].ok();
  await until(() => s.readers.size);
  assert.deepEqual(of(ws, 'c'), [{ op: 'unlistened' }, { op: 'whole', all: [] }]);
  follow('d', 'a:0');
  ws.say({ op: 'unlisten', id: 'd' });
  opening[2].ok();
  follow('gone');
  ws.gone();
  opening[3].ok();
  await sleep(0);
  assert.deepEqual([of(ws, 'd'), of(ws, 'gone'), s.readers.size], [[{ op: 'unlistened' }], [], 0]);
});

test('one that cannot be opened is refused by its name, which is free again', async (t) => {
  let there = false;
  const { ws, s, follow } = world(t, { open: async (x) => { if (!there) throw notFound('session'); return x; } });
  follow('c');
  await until(() => of(ws, 'c').length);
  assert.deepEqual(of(ws, 'c')[0].error, { code: 'not_found', message: 'no such session', retryable: false, request_id: null });
  there = true;
  follow('c');
  await until(() => s.readers.size);
});

test('events go on from the oldest one that is kept, and only those of the types asked for', async (t) => {
  const { ws, journal, events } = world(t);
  for (let i = 0; i < 13; i += 1) journal.add({ type: i % 2 ? 'odd' : 'even' });
  events('all', journal.cursor(journal.oldest)); events('odd', journal.cursor(journal.oldest), ['odd']); events('now');
  const numbers = (id) => of(ws, id).filter((m) => m.op === 'events').flatMap((m) => m.events.map((e) => Number(e.cursor.split(':')[1])));
  assert.deepEqual([numbers('all'), numbers('odd'), of(ws, 'now')], [[3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13], [4, 6, 8, 10, 12], [{ op: 'listening', cursor: journal.cursor(13) }]]);
});

test('a client may fall as far behind as the journal goes, and no further', async (t) => {
  const { ws, journal, events } = world(t);
  journal.add({ type: 'x' }); journal.add({ type: 'x' });
  events('just');
  ws.behind = Infinity;
  while (journal.oldest < 2) journal.add({ type: 'x' });
  ws.behind = 0;
  ws.emit('drain');
  assert.equal(of(ws, 'just').at(-1).events.length, 11);
  ws.behind = Infinity;
  while (journal.oldest < 14) journal.add({ type: 'x' });
  ws.behind = 0;
  ws.emit('drain');
  assert.deepEqual([of(ws, 'just').at(-1), journal.watchers.size], [{ op: 'reset', reason: 'too_slow' }, 0]);
});

test('a hundred things at once are the most, and one less makes room for another', async (t) => {
  const { ws, events } = world(t);
  for (let i = 0; i < 101; i += 1) events(`e${i}`);
  assert.deepEqual([of(ws, 'e99')[0].op, of(ws, 'e100')[0].op, of(ws, 'e100')[0].error.code], ['listening', 'refused', 'unsupported']);
  events('e5'); // the same one again is not one more
  assert.equal(of(ws, 'e5').at(-1).op, 'listening');
  ws.say({ op: 'unlisten', id: 'e0' });
  events('e100');
  assert.equal(of(ws, 'e100').at(-1).op, 'listening');
});

test('a message without a name closes the socket, one with a mistake is refused, and where a person is goes on', (t) => {
  const { ws, heres } = world(t, { check: (_, m) => (m.op === 'odd' ? 'op is not known' : '') });
  ws.say({ op: 'odd', id: 'x' });
  assert.deepEqual([of(ws, 'x')[0].error.message, ws.open], ['op is not known', true]);
  ws.say({ op: 'here', id: 'h', state: 'foreground' });
  assert.deepEqual([heres, of(ws, 'h')], [['foreground'], []]);
  ws.say({ op: 'unlisten', id: 'two words' });
  assert.deepEqual([ws.code, heres], [1008, ['foreground', null]]);
  for (const said of ['null', '[]', '{"id": 1}']) { const w = world(t); w.ws.emit('message', said); assert.equal(w.ws.code, 1008, said); }
});
