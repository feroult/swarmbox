// Whose size a terminal has when several clients show it, what each is shown while its program draws again, and what a slow or an early client gets
// (container/core/terminals/rooms.mjs, picture.mjs). herdr-core is in memory, with its own rule for sizes.
import { describe, test } from 'node:test';
import { checker } from '../../container/api/schema.mjs';
import { Rooms } from '../../container/core/terminals/rooms.mjs';
import { CONTRACT, assert, path, sleep, until, valid } from '../support/core/kit.mjs';
import { FakeSocket, fakeWire } from '../support/core/terminals.mjs';

const check = checker(path.join(CONTRACT, 'schemas'));
const QUICK = { resize_quiet_ms: 15, resize_cap_ms: 60, hydrate_gap_ms: 1000, hydrate_min_bytes: 256, hydrate_flush_ms: 5, hydrate_cap_ms: 60, late_redraw_ms: 300, settle_ms: 15 };

function world(t, { sizes, app = 'demo', term = QUICK, ...more } = {}) {
  const wire = fakeWire(sizes);
  const w = { wire, front: [], asked: [], lines: [], why: 'ended' };
  w.rooms = new Rooms({
    wire, check, about: () => ({ app, term }), front: (tab, client) => w.front.push([tab, client]), asked: (s, text) => w.asked.push([s, text]), ended: () => w.why,
    trace: (event, fields) => w.lines.push({ event, ...fields }), handOffMs: 20, ...more,
  });
  w.join = (client, size, o = {}) => {
    const ws = new FakeSocket();
    const [cols, rows] = size.split('x');
    ws.done = w.rooms.open(ws, { session: `ses_${o.tab || 't1'}`, tab: 't1', asks: { cols, rows, history: null, client, mode: 'active', view: '', ...o }, ...(o.tab ? { tab: o.tab } : {}) });
    return ws;
  };
  w.shows = async (client, size, o) => { const ws = w.join(client, size, o); await until(() => ws.told.some((m) => m.type === 'hydrated')); ws.stream = wire.attached.at(-1); return ws; };
  w.changes = (tab = 't1') => wire.terminals.get(tab).changes;
  w.events = (name) => w.lines.filter((l) => l.event === name);
  t.after(() => { w.rooms.stop(); });
  return w;
}
const last = (ws, type) => ws.told.filter((m) => m.type === type).at(-1);

describe('rooms', { concurrency: 6 }, () => {
test('a window that has not the size changes nothing by what its terminal answers by itself; it takes it when the person types', async (t) => {
  const w = world(t, { sizes: { t1: [200, 120], t8: [90, 30] } });
  await w.shows('m', '90x30', { tab: 't8' });
  const other = await w.shows('w', '236x32', { mode: 'background' });
  assert.deepEqual(w.changes(), [], 'one in the background joins at the size it has');
  await w.shows('m', '127x28', { mode: 'background' });
  assert.deepEqual(w.changes(), ['127x28'], 'the client in use takes it from nobody');
  w.front.length = 0;
  const answers = ['\x1b[<35;5;5M', '\x1b[I', '\x1b[?1;2c', '\x1b[>0;276;0c', '\x1b[0n', '\x1b[4;7R', '\x1b[?2026;2$y', '\x1b[?1u', '\x1b[8;30;100t', '\x1b]11;rgb:1e1e/1e1e/2e2e\x1b\\', '\x1b]4;1;rgb:ff/00/00\x07', '\x1bP1$r0m\x1b\\', '\x1b[?2026;2$y\x1b[>0;276;0c'];
  for (const a of answers) other.type(a);
  other.say({ type: 'focus', focused: true, cols: 236, rows: 32 });
  assert.deepEqual([w.changes(), w.front], [['127x28'], []]);
  assert.deepEqual(other.stream.wrote, answers, 'the program gets its answers');
  other.type('\x1b[13;2u'); // Shift+Enter of the kitty keyboard
  assert.deepEqual([w.changes(), w.front], [['127x28', '236x32'], [['t1', 'w']]]);
});

test('when the one that has the size goes for good, the window used last takes it, and never one in the background', async (t) => {
  const w = world(t);
  const desk = await w.shows('d', '120x40');
  const phone = await w.shows('p', '60x20');
  await w.shows('b', '200x50', { mode: 'background' });
  assert.deepEqual(w.changes(), ['120x40', '60x20']);
  phone.gone();
  assert.deepEqual(w.changes(), ['120x40', '60x20'], 'it may come back');
  await until(() => w.changes().length === 3);
  await until(() => last(desk, 'resized')?.owner && last(desk, 'resized').cols === 120);
  desk.gone();
  await sleep(40);
  assert.deepEqual(w.changes(), ['120x40', '60x20', '120x40']);
});

test('one that comes back in time finds its size again, and names nobody in front', async (t) => {
  const w = world(t);
  await w.shows('d', '120x40');
  const phone = await w.shows('p', '60x20');
  phone.gone();
  w.front.length = 0;
  const back = await w.shows('p', '60x20', { mode: 'again' });
  await sleep(40);
  assert.deepEqual([w.changes(), w.front, last(back, 'hydrated').owner], [['120x40', '60x20'], [], true]);
});

test('an attach that lands after another client took the terminal gives it back its size', async (t) => {
  const w = world(t);
  w.wire.waits = true;
  const slow = w.join('w', '236x32', { mode: 'background' });
  await until(() => w.wire.attached.length === 1);
  const quick = w.join('m', '127x28');
  await until(() => w.wire.attached.length === 2);
  w.wire.attached[1].lands();
  await quick.done;
  w.wire.attached[0].lands();
  await slow.done;
  const { cols, rows, streams } = w.wire.terminals.get('t1');
  assert.deepEqual([cols, rows, ...streams.map((s) => `${s.cols}x${s.rows}`)], [127, 28, '127x28', '127x28']);
});

test('one that leaves before its stream is there leaves no owner behind, and the stream is closed', async (t) => {
  const w = world(t);
  w.wire.waits = true;
  const gone = w.join('a', '120x40');
  await until(() => w.wire.attached.length === 1);
  gone.gone();
  w.wire.waits = false;
  const b = await w.shows('b', '90x25', { mode: 'background' });
  b.say({ type: 'resize', cols: 150, rows: 45, seq: 7 });
  await until(() => last(b, 'resized')?.seq === 7);
  assert.deepEqual([last(b, 'resized').cols, last(b, 'resized').owner], [150, true]);
  w.wire.attached[0].lands();
  await gone.done;
  assert.ok(w.wire.attached[0].closed);
});

test('what is typed before the stream is there arrives in its order; a flood ends the socket; a ping is answered at once', async (t) => {
  const w = world(t);
  w.wire.waits = true;
  const [a, b] = [w.join('a', '100x30'), w.join('b', '100x30')];
  for (const x of 'ls\r') a.type(x);
  a.say({ type: 'asked', text: 'list them' });
  a.say({ type: 'ping' });
  assert.deepEqual(a.told, [{ type: 'pong' }]);
  b.type('x'.repeat(65 << 10));
  assert.equal(b.code, 1013);
  await until(() => w.wire.attached.length === 1);
  w.wire.attached[0].lands();
  await a.done;
  assert.deepEqual([w.wire.attached[0].wrote.join(''), w.asked], ['ls\r', [['ses_t1', 'list them']]]);
});

test('a slow client stops its own stream until it took what it has, and nobody else\'s', async (t) => {
  const w = world(t);
  const [slow, fast] = [await w.shows('s', '100x30'), await w.shows('f', '100x30', { mode: 'background' })];
  slow.behind = (2 << 20) + 1;
  for (const s of [slow, fast]) s.stream.onData(Buffer.from('much\r\n'));
  slow.stream.onData(Buffer.from('more\r\n'));
  assert.deepEqual([slow.stream.held, fast.stream.held, slow.stream.freed], [1, 0, 0]);
  slow.behind = 0;
  slow.emit('drain');
  assert.equal(slow.stream.freed, 1);
});

test('a change of size hides the redraw from every client and shows it whole', async (t) => {
  const w = world(t);
  const [a, b] = [await w.shows('a', '100x30'), await w.shows('b', '100x30', { mode: 'background' })];
  a.say({ type: 'resize', cols: 80, rows: 20, seq: 4 });
  assert.deepEqual([last(b, 'resizing').owner, last(b, 'resizing').tui], [false, true]);
  for (const s of [a, b]) { s.sent.length = 0; for (const part of ['\x1b[2J', 'one ', 'two']) s.stream.onData(Buffer.from(part)); assert.deepEqual(s.sent, []); }
  await until(() => last(a, 'resized') && last(b, 'resized'));
  assert.deepEqual([a.sent[0].toString(), JSON.parse(a.sent[1])], ['\x1b[2Jone two', { type: 'resized', seq: 4, cols: 80, rows: 20, owner: true }]);
  assert.deepEqual([b.sent[0].toString(), last(b, 'resized').owner], ['\x1b[2Jone two', false]);
  // a long conversation is drawn once more, late: hidden once, and not at every clear after it
  a.stream.onData(Buffer.from('\x1b[2Jagain'));
  assert.equal(a.told.at(-1).type, 'resizing');
  await until(() => a.told.at(-1).type === 'resized');
  a.stream.onData(Buffer.from('\x1b[2Jclock'));
  assert.ok(a.drawn.endsWith('clock'));
  for (const m of [...a.told, ...b.told]) valid('terminal-told', m);
});

test('another size than that of the one in use is refused, said once in the log, and taken with a claim', async (t) => {
  const w = world(t);
  await w.shows('a', '100x30');
  const b = await w.shows('b', '90x25', { mode: 'background' });
  for (const seq of [1, 2]) b.say({ type: 'resize', cols: 91, rows: 25, seq, view: 'win' });
  assert.deepEqual([w.changes(), last(b, 'resized')], [[], { type: 'resized', seq: 2, cols: 100, rows: 30, owner: false }]);
  assert.equal(w.events('resize-denied').length, 1);
  b.say({ type: 'resize', cols: 91, rows: 25, seq: 3, claim: true });
  assert.deepEqual(w.changes(), ['91x25']);
  assert.deepEqual(w.events('size').map((l) => [l.from, l.to, l.by]), [['?', '100x30', 'a#1'], ['100x30', '91x25', 'b#2']]);
  assert.deepEqual(w.events('owner').map((l) => [l.from, l.to]), [['a#1', 'b#2']]);
});

test('a client asks for the lines it keeps, within what there is', async (t) => {
  const w = world(t);
  for (const [given, want] of [['6000', 6000], [null, 3000], ['999999', 10000], ['-5', 0], ['junk', 3000]]) { const s = await w.shows('h', '100x30', { history: given }); assert.equal(s.stream.history, want); }
});

test('how it ends: a terminal that is over is said, a link that is lost is not, and what was held is shown first', async (t) => {
  const w = world(t);
  const a = await w.shows('a', '100x30');
  a.say({ type: 'resize', cols: 80, rows: 20 });
  a.stream.onData(Buffer.from('bye'));
  w.why = 'chat';
  a.stream.onClose({ lost: false });
  assert.deepEqual([a.drawn, a.told.at(-1), a.open], ['bye', { type: 'closed', reason: 'chat' }, false]);
  const b = await w.shows('b', '100x30');
  b.stream.onClose({ lost: true });
  assert.deepEqual([b.code, last(b, 'closed')], [1012, undefined]);
  w.wire.terminals.delete('t1');
  const c = w.join('c', '100x30');
  await c.done;
  assert.deepEqual(c.told.at(-1), { type: 'closed', reason: 'chat' });
  assert.equal(w.rooms.modes.size, 0, 'nothing of a terminal that is gone is kept');
  w.wire.down = true;
  const d = w.join('d', '100x30');
  await d.done;
  assert.equal(d.code, 1012);
});

test('what is not of the contract ends the socket', async (t) => {
  const w = world(t);
  for (const bad of ['hello', '{"type":"input","data":"x"}']) { const a = await w.shows('a', '100x30'); a.emit('message', bad); assert.equal(a.code, 1008); }
});

test('coming in front: who has the terminal keeps it, a claim takes it, and the person is told of once', async (t) => {
  const w = world(t);
  const a = await w.shows('a', '100x30');
  const b = await w.shows('b', '90x25', { mode: 'background' });
  w.front.length = 0;
  const focus = (ws, more = {}) => ws.say({ type: 'focus', focused: true, ...more });
  a.told.length = 0;
  focus(a);
  assert.deepEqual([w.front, last(a, 'resized').cols, w.changes()], [[], 100, []], 'it was in front already');
  a.say({ type: 'focus', focused: false });
  assert.equal(a.stream.front, false);
  focus(a);
  assert.deepEqual([w.front, a.stream.front], [[['t1', 'a']], true], 'it comes back');
  focus(b, { cols: 91, rows: 26 });
  assert.deepEqual([w.changes(), w.front.length], [[], 1]);
  focus(b, { claim: true });
  assert.deepEqual([w.changes(), w.front.at(-1), last(a, 'resizing').owner, last(b, 'resizing').owner], [['91x26'], ['t1', 'b'], false, false]);
  await until(() => last(b, 'resized')?.owner);
  focus(b);
  assert.equal(w.front.length, 2);
});

test('a client that is somewhere else does not take the size of a terminal it only looks at again; the last in use does', async (t) => {
  const w = world(t, { sizes: { t1: [100, 30], t2: [100, 30] } });
  await w.shows('a', '110x35', { tab: 't2' });
  const again = async (client, size) => { const n = w.changes().length; await w.shows(client, size, { mode: 'again' }); return w.changes().length > n; };
  assert.deepEqual([await again('b', '60x20'), await again('', '61x20'), await again('a', '62x20')], [false, false, true]);
  assert.deepEqual([w.rooms.isHere('a'), w.rooms.isHere('nobody')], [true, false]);
});

test('a client that says nothing for too long is let go; one that is there is asked now and then', async (t) => {
  const w = world(t, { pingMs: 10, lostMs: 60 });
  const [quiet, there] = [await w.shows('a', '100x30'), await w.shows('b', '100x30', { mode: 'background' })];
  let pings = 0;
  there.ping = () => { pings += 1; there.heard = Date.now(); };
  await until(() => !quiet.open && pings > 2);
  assert.equal(there.open, true);
});
});
