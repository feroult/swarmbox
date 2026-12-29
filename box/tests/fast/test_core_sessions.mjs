// What the sessions of the box are from what its neighbours say (container/core/sessions.mjs), when they say it late, twice, only a part of it or something
// odd. The Chat engine and the terminals are in memory.
// Run with: node --test tests/fast/test_core_sessions.mjs
import { test } from 'node:test';
import { agentsIn, assert, fakeTabs, fs, opening, path, say, serve, tempDir, until } from '../support/core/kit.mjs';
import { fakeChats } from '../support/core/chats.mjs';

async function world(t, { dir = fs.realpathSync(tempDir(t)), tabs = fakeTabs(), chats = fakeChats(), rows = [], ...more } = {}) {
  for (const r of rows) tabs.row(r);
  const C = await serve(t, dir, { tabs, chats, ...more, env: { SWARMBOX_AGENTS_CMD: agentsIn(dir), ...more.env } });
  const quiet = () => C.core.sessions.then(() => {});
  await quiet();
  const w = {
    ...C, dir, tabs, chats, quiet,
    look: async (chat) => { chats.told({ op: 'chat', chat }); await quiet(); },
    all: async () => { chats.told({ op: 'chats', chats: chats.list }); await quiet(); },
    see: async () => { tabs.change(); await quiet(); },
    list: async () => (await C.api.get('/v1/sessions')).sessions,
    open: async (o) => (await C.api.post('/v1/sessions', opening({ view: 'terminal', ...o }))).session,
    cursor: async () => (await C.api.get('/v1/sessions')).cursor,
    told: async (c) => (await C.api.get(`/v1/events?after=${c}`)).events.filter((e) => e.session_id).map((e) => e.type.slice(8)),
  };
  w.start = await w.cursor();
  return w;
}
const fact = (id, what, more) => ({ id, at: Number(id) * 1000, what, ...more });

test('the first start beside agents at work takes them as they are: none is parked and no terminal closes', async (t) => {
  const w = await world(t, { rows: [{ agent: 'demo', status: { state: 'working' }, created_ms: 1 }, { created_ms: 2 }] });
  assert.deepEqual((await w.list()).map((s) => [s.agent, s.state]), [['demo', 'working'], [null, 'idle']]);
  assert.ok(!w.tabs.ran.some((r) => r[0] === 'close'));
});

test('a terminal whose agent left a shell stays as it is; one with nothing in it is closed, and its agent goes on in another', async (t) => {
  const w = await world(t);
  const [a, b] = [await w.open(), await w.open()];
  Object.assign(w.tabs.rows[0], { bare: true, session: a.id });
  Object.assign(w.tabs.rows[1], { empty: true, session: b.id });
  await w.see();
  await until(() => !w.tabs.rows.some((r) => r.tab === 't2') && w.tabs.rows.length === 2, 'the empty one to close');
  assert.deepEqual(w.tabs.rows.map((r) => [r.tab, r.session]), [['t1', a.id], ['t3', b.id]]);
  assert.equal((await w.list()).length, 2);
});

test('an agent whose terminal is gone when the box is back comes back all the same', async (t) => {
  const w = await world(t, { boxRun: 'one' });
  const s = await w.open();
  w.kill();
  const again = await world(t, { dir: w.dir, boxRun: 'two' });
  await until(() => again.tabs.rows.length === 1, 'its terminal');
  assert.deepEqual([again.tabs.rows[0].session, (await until(async () => { const l = await again.list(); return l[0].state !== 'parked' && l; })).length], [s.id, 1]);
});

test('one that was left parked at the start of the box is not brought back when only the core starts again', async (t) => {
  const w = await world(t, { boxRun: 'one' });
  const s = await w.open();
  w.kill();
  const parked = await world(t, { dir: w.dir, boxRun: 'two', env: { SWARMBOX_SESSIONS_AT_START: 'parked' } });
  await parked.core.sessions.then(() => {});
  await until(() => !parked.core.sessions.get(s.id).due, 'the start to be over');
  parked.kill();
  const again = await world(t, { dir: w.dir, boxRun: 'two' });
  await again.see();
  assert.deepEqual([(await again.api.session(s.id)).state, again.tabs.ran], ['parked', []]);
});

test('two lists of the same moment both count', async (t) => {
  const w = await world(t);
  await w.open();
  const o = { ...await w.tabs.now(), passed: [] };
  const saw = (status) => w.core.sessions.then(() => w.core.sessions.sawTabs({ ...o, tabs: [{ ...o.tabs[0], status }] }));
  await saw({ state: 'idle' });
  await saw({ state: 'working' });
  assert.equal((await w.list())[0].state, 'working');
});

test('a terminal that was of a chat that is gone is a session of its own', async (t) => {
  const w = await world(t);
  w.tabs.row({ agent: 'demo', chat: 'c9', status: { state: 'idle' } });
  await w.see();
  assert.deepEqual((await w.list()).map((s) => [s.view, s.state]), [['terminal', 'idle']]);
});

test('a chat that the engine no longer has is closed, and the terminals are none of its business', async (t) => {
  const w = await world(t);
  const [gone, stays] = [w.chats.chat(), w.chats.chat()];
  await w.all();
  await w.open();
  const c = await w.cursor();
  w.chats.list = [stays];
  await w.all();
  assert.deepEqual([(await w.list()).map((s) => s.view).sort(), await w.told(c)], [['chat', 'terminal'], ['closed']]);
  w.chats.fails = Object.assign(new Error('fell'), { away: true });
  await w.look({ ...stays, title: 'new' });
  assert.equal((await w.list()).length, 2, 'an engine that does not answer closes nothing');
  assert.ok(gone.id !== stays.id);
});

test('what a chat did before the box had a core is not told as news; what it does after is, at its time', async (t) => {
  const w = await world(t);
  const before = [fact('1', 'turn_started'), fact('2', 'turn_ended', { outcome: 'done' })];
  await w.look(w.chats.chat({ created: 1, fact: '2', facts: before }));
  assert.deepEqual(await w.told(w.start), ['opened']);
  const chat = w.chats.list[0];
  Object.assign(chat, { fact: '4', facts: [fact('3', 'turn_started'), fact('4', 'turn_ended', { outcome: 'done' })] });
  await w.look(chat);
  const { events } = await w.api.get(`/v1/events?after=${w.start}`);
  assert.deepEqual(events.slice(1).map((e) => [e.type, e.at]), [['session.turn_started', '1970-01-01T00:00:03.000Z'], ['session.turn_ended', '1970-01-01T00:00:04.000Z']]);
});

test('a chat made past the core is told its session once, and again when it could not be', async (t) => {
  const w = await world(t);
  const chat = w.chats.chat();
  const labels = () => w.chats.posts.filter(([where]) => where === `chats/${chat.id}/labels`);
  w.chats.on.labels = () => { throw new Error('fell'); };
  await w.look(chat);
  await until(() => w.lines.some((l) => /has no name/.test(l)));
  w.chats.on.labels = () => ({});
  for (const title of ['a', 'b', 'c']) { chat.title = title; await w.look(chat); }
  const [{ id }] = await w.list();
  assert.deepEqual(labels(), [1, 2].map(() => [`chats/${chat.id}/labels`, { labels: { 'swarmbox.session': id } }]));
});

test('a turn is of the message that began it, and of nobody when it comes long after one was typed', async (t) => {
  const clock = { now: Date.now() };
  const w = await world(t, { now: () => clock.now });
  const s = await w.open();
  const turn = async (wait) => {
    w.tabs.set('t1', { state: 'idle' });
    const { message_id: id } = await w.api.act(s.id, 'messages', say('go'));
    const c = await w.cursor();
    clock.now += wait;
    w.tabs.set('t1', { state: 'working' });
    await w.quiet();
    return [(await w.api.get(`/v1/events?after=${c}`)).events.find((e) => e.type === 'session.turn_started').data.message, id];
  };
  const [soon, sent] = await turn(1000);
  assert.equal(soon, sent);
  assert.equal((await turn(60000))[0], null);
  w.tabs.set('t1', { state: 'idle' });
  const c = await w.cursor();
  w.tabs.set('t1', { state: 'working' });
  await w.quiet();
  assert.equal((await w.api.get(`/v1/events?after=${c}`)).events[0].data.message, null, 'the message was of the turn before');
});

test('the sessions come in the order they were made', async (t) => {
  const w = await world(t, { rows: [30, 10, 20, 10].map((n) => ({ created_ms: n })) });
  const l = await w.list();
  assert.deepEqual(l.map((s) => Date.parse(s.created_at)), [10, 10, 20, 30]);
  assert.ok(l[0].id < l[1].id);
});
