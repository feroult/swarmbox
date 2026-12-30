// The WebSocket of swarmbox-core: who listens, from where, and what happens to one that is slow, gone or wrong.
import { EventEmitter } from 'node:events';
import { describe, test } from 'node:test';
import { listen } from '../../container/api/listen.mjs';
import { assert, fakeTabs, serve, sleep, tempDir, until } from '../support/core/kit.mjs';

async function world(t, more = {}) {
  const tabs = fakeTabs();
  const C = await serve(t, tempDir(t), { tabs, ...more });
  await C.core.sessions.queue;
  const make = (n = 1) => { for (let i = 0; i < n; i++) tabs.row({}); tabs.change(); return C.core.sessions.then(() => {}); };
  const listen = async () => { const ws = await C.api.listen(); t.after(() => ws.close()); return ws; };
  return { ...C, tabs, make, listen };
}
const numbers = (l) => l.map((e) => Number(e.cursor.split(':')[1]));

describe('listening', { concurrency: 6 }, () => {
test('events from now on, from a cursor, and only of some types', async (t) => {
  const { core, make, listen, tabs } = await world(t);
  await make(2);
  const ws = await listen();
  ws.events(null, null, 'now').events(core.journal.cursor(1), null, 'one').events(core.journal.cursor(0), ['session.closed'], 'closed');
  await ws.until((h) => h.id === 'closed');
  await make(1);
  tabs.rows.shift();
  tabs.change();
  const of = (id) => ws.of(id).filter((h) => h.op === 'events').flatMap((h) => h.events);
  await until(() => of('closed').length && of('now').length === 2);
  assert.deepEqual([numbers(of('now')), numbers(of('one')), of('closed').map((e) => e.type)], [[3, 4], [2, 3, 4], ['session.closed']]);
  assert.equal(ws.of('closed').at(-1).cursor, core.journal.cursor(4));
  ws.send({ op: 'unlisten', id: 'now' });
  await ws.until((h) => h.op === 'unlistened');
  await make(1);
  await until(() => of('one').length === 4);
  assert.equal(of('now').length, 2);
});

test('a cursor that cannot be gone on from is a reset', async (t) => {
  const { core, make, listen } = await world(t, { journal: { limit: 5 } });
  await make(8);
  const ws = await listen();
  ws.events('zzz:1', null, 'a').events(core.journal.cursor(1), null, 'b').events(core.journal.cursor(99), null, 'c');
  await ws.until((h) => h.id === 'c');
  assert.deepEqual(['a', 'b', 'c'].map((id) => ws.of(id).map((h) => h.reason)), [['other_journal'], ['too_old'], ['other_journal']]);
});

test('a client that does not read holds nobody, and catches up or is told that it cannot', async (t) => {
  const { core, make, listen } = await world(t, { journal: { limit: 120 }, listening: { room: 100000, togetherMs: 0 } });
  const own = core.journal.watchers.size; // the core listens to itself
  const [slow, quick] = [await listen(), await listen()];
  slow.events();
  quick.events();
  await slow.until((h) => h.op === 'listening');
  await quick.until((h) => h.op === 'listening');
  slow.socket.pause();
  await make(100);
  await until(() => quick.told.length === 100);
  slow.socket.resume();
  await until(() => slow.told.length === 100, 'the slow one to catch up');
  assert.deepEqual(numbers(slow.told), numbers(quick.told));
  slow.socket.pause();
  const { tabs } = core.sessions;
  for (let i = 0; i < 12; i++) { for (const r of tabs.rows) r.title = `${i}`.repeat(40); tabs.change(); await core.sessions.then(() => {}); await sleep(1); }
  slow.socket.resume();
  await slow.until((h) => h.op === 'reset');
  assert.equal(slow.heard.at(-1).reason, 'too_slow');
  assert.equal(core.journal.watchers.size, own + 1);
});

test('what is not the protocol closes the socket or is refused by name', async (t) => {
  const { listen, api } = await world(t);
  const wrong = async (f) => { const ws = await listen(); f(ws); await until(() => ws.closed); return ws.closed; };
  assert.equal(await wrong((w) => w.send('{')), 1008);
  assert.equal(await wrong((w) => w.send({ op: 'listen' })), 1008);
  assert.equal(await wrong((w) => w.socket.write(Buffer.from([0x81, 0x01, 0x61]))), 1002); // not masked
  assert.equal(await wrong((w) => w.frame(2, Buffer.from('x'))), 1003);
  assert.equal(await wrong((w) => w.frame(0, Buffer.from('x'))), 1002);
  assert.equal(await wrong((w) => w.socket.write(Buffer.from([0x81, 0xff, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0]))), 1009);
  assert.equal(await wrong((w) => w.frame(8, Buffer.from([3, 232]))), 1000);
  const ws = await listen();
  ws.send({ op: 'listen', id: 'x', channel: 'terminals' });
  assert.equal((await ws.until((h) => h.op === 'refused')).error.code, 'bad_request');
  ws.talk('ses_0000000000');
  assert.equal((await ws.until((h) => h.id === 'c')).error.code, 'not_found');
  // a message in pieces, with a ping between them
  const text = Buffer.from(JSON.stringify({ op: 'unlisten', id: 'pieces' }));
  ws.frame(1, text.subarray(0, 5), 0x01);
  ws.frame(9, Buffer.from('hi'));
  ws.frame(0, text.subarray(5));
  await ws.until((h) => h.id === 'pieces');
  assert.equal((await api.bad('GET', '/v1/listen')).code, 'not_found');
});

test('a client that says nothing, not even a pong, is let go', (t) => {
  t.mock.timers.enable({ apis: ['setInterval', 'Date'] });
  const clients = [true, false].map((answers) => {
    const watchers = new Set();
    const ws = Object.assign(new EventEmitter(), { open: true, behind: 0, heard: Date.now(), pings: 0, send() {}, ping() { this.pings += 1; if (answers) this.heard = Date.now(); } });
    ws.socket = { destroy() { ws.open = false; ws.emit('close'); } };
    listen(ws, { journal: { head: 0, watchers, cursor: String }, channels: {}, check: () => '', pingMs: 20, lostMs: 80 });
    ws.emit('message', JSON.stringify({ op: 'listen', id: 'e', channel: 'events', after: null, types: null }));
    assert.equal(watchers.size, 1);
    return { ws, watchers };
  });
  const pass = (times) => { for (let i = 0; i < times; i++) t.mock.timers.tick(20); }; // one tick of 280 would move the clock to its end at once
  pass(4);
  assert.deepEqual(clients.map((c) => c.ws.open), [true, true], 'it is patient for that long');
  pass(10);
  assert.deepEqual(clients.map((c) => [c.ws.open, c.ws.pings, c.watchers.size]), [[true, 14, 1], [false, 4, 0]]);
});
});
