// swarmbox-core where a chat and its terminal meet: how a session opens in a terminal, goes from one to the other, and what is told of it
// meanwhile. The Chat engine is in memory here: its answers come exactly when a test wants them.
import { test } from 'node:test';
import { ask, assert, doing, fakeTabs, fs, opening, path, serve, tempDir } from '../support/core/kit.mjs';

const MODES = [{ id: 'careful', role: 'ask' }, { id: 'quick', role: 'edits' }, { id: 'yolo', role: 'bypass' }];
function fakeChats() {
  const no = (code) => { throw Object.assign(new Error(code), { code, status: 404 }); };
  const e = {
    here: true, list: [], posts: [], on: {},
    follow(f) { e.told = f; }, stop() {},
    async get(where) {
      if (where === 'agents') return { agents: [{ id: 'demo', modes: MODES }] };
      if (where === 'chats') return { chats: e.list };
      const chat = e.list.find((c) => where.startsWith(`chats/${c.id}/`));
      return chat ? { chat: { ...chat }, facts: [], boot: 'b', n: 0 } : no('no_such_chat');
    },
    async post(where, body = {}) { e.posts.push([where, body]); return (e.on[where.split('/').at(-1)] || (() => ({})))(body); },
    chat(more) { const c = { id: `c${e.list.length + 1}`, agent: 'demo', cwd: '/', place: 'chat', status: 'idle', proc: true, asks: [], fact: '', title: '', labels: {}, created: Date.now() + 1000, ...more }; e.list.push(c); return c; },
  };
  return e;
}
async function world(t) {
  const dir = tempDir(t);
  const bin = path.join(dir, 'agents');
  fs.writeFileSync(bin, '#!/bin/sh\necho \'[{"id":"demo","label":"Demo","installed":true}]\'\n', { mode: 0o755 });
  const [tabs, chats] = [fakeTabs(), fakeChats()];
  const C = await serve(t, dir, { tabs, chats, env: { SWARMBOX_CORE_AGENTS_CMD: bin } });
  const quiet = () => C.core.sessions.then(() => {});
  const { api } = C;
  return {
    ...C, tabs, chats, quiet,
    look: async (chat) => { chats.told({ op: 'chat', chat }); await quiet(); },
    see: async () => { tabs.change(); await quiet(); },
    cursor: async () => (await api.get('/v1/sessions')).cursor,
    list: async () => (await api.get('/v1/sessions')).sessions,
    told: async (c) => (await api.get(`/v1/events?after=${c}`)).events.map((x) => x.type.slice(8)),
  };
}
const terminal = (more) => opening({ view: 'terminal', ...more });

test('a terminal opens in the mode that asks or in the one that never does, and takes no first message for an agent', async (t) => {
  const { api, tabs } = await world(t);
  for (const [mode, flags] of [['careful', ['--ask']], ['yolo', []], [null, []]]) {
    await api.post('/v1/sessions', terminal({ mode }));
    assert.deepEqual(tabs.ran.at(-1).filter((a) => a === '--ask'), flags, `${mode}`);
  }
  const n = tabs.ran.length;
  const png = [{ mime: 'image/png', data: 'AAAA' }];
  for (const more of [{ mode: 'quick' }, { mode: 'nothing' }, { message: { text: 'hi', images: [] } }, { agent: null, message: { text: 'ls', images: png } }]) assert.equal((await api.bad('POST', '/v1/sessions', terminal(more))).code, 'unsupported', JSON.stringify(more));
  assert.equal(tabs.ran.length, n);
});

test('a terminal goes on as a chat: one session, though its terminal is gone before the chat is there', async (t) => {
  const w = await world(t);
  const { session: { id } } = await w.api.post('/v1/sessions', terminal());
  Object.assign(w.tabs.rows[0], { argv: ['demo', '--resume', 'x'], status: { state: 'idle' } });
  await w.see();
  const c = await w.cursor();
  w.chats.on.adopt = async ({ labels }) => {
    w.tabs.rows = [];
    await w.see();
    return w.chats.chat({ labels });
  };
  const { created_ms: created } = w.tabs.rows[0];
  const { session: s } = await w.api.act(id, 'actions', doing('to_chat'));
  assert.deepEqual([s.id, s.view], [id, 'chat']);
  assert.deepEqual(w.chats.posts, [['chats/adopt', { tab: 't1', argv: ['demo', '--resume', 'x'], created, labels: { 'swarmbox.session': id } }]]);
  assert.deepEqual([await w.told(c), (await w.list()).length], [['changed'], 1]);
});

test('a terminal that could not become a chat stays, and its end is told', async (t) => {
  const w = await world(t);
  const { session: { id } } = await w.api.post('/v1/sessions', terminal());
  w.chats.on.adopt = () => { throw Object.assign(new Error('nothing to go on from'), { code: 'no_conversation', status: 409 }); };
  assert.equal((await w.api.bad('POST', `/v1/sessions/${id}/actions`, doing('to_chat'))).code, 'no_conversation');
  const c = await w.cursor();
  w.tabs.rows = [];
  await w.see();
  assert.deepEqual(await w.told(c), ['closed']);
});

test('the terminal of a chat is that chat: its turns, its silence and its name', async (t) => {
  const w = await world(t);
  const chat = w.chats.chat({ place: 'terminal' });
  await w.look(chat);
  const [{ id }] = await w.list();
  const c = await w.cursor();
  const row = w.tabs.row({ agent: 'demo', chat: chat.id, status: { state: 'idle' } });
  chat.tab = row.tab;
  await w.look(chat);
  await w.see();
  w.tabs.set(row.tab, { state: 'working' });
  row.stuck = { since_ms: 1767000000000 };
  await w.see(); await w.see();
  delete row.stuck;
  await w.see();
  w.tabs.set(row.tab, { state: 'idle' });
  await w.quiet();
  assert.deepEqual(await w.told(c), ['changed', 'turn_started', 'stuck', 'changed', 'turn_ended']);
  assert.deepEqual((await w.list()).map((s) => [s.id, s.view, s.listed]), [[id, 'terminal', true]]);
  await w.api.good('PATCH', `/v1/sessions/${id}`, ask({ title: 'Both' }));
  assert.deepEqual([w.tabs.ran.at(-1), w.chats.posts.at(-1)[0]], [['rename', row.tab, 'Both', '--source', 'user'], `chats/${chat.id}/labels`]);
});

test('an agent of a chat that is stuck is said by the row of its process', async (t) => {
  const w = await world(t);
  const chat = w.chats.chat({ status: 'working' });
  await w.look(chat);
  const c = await w.cursor();
  const row = w.tabs.row({ kind: 'chat', tab: chat.id, stuck: { since_ms: 1767000000000 } });
  await w.see();
  await w.look(chat); // a word of the engine does not take it away
  assert.deepEqual([await w.told(c), (await w.list())[0].stuck_since], [['stuck'], '2025-12-29T09:20:00.000Z']);
  delete row.stuck;
  await w.see();
  assert.deepEqual([await w.told(c), (await w.list()).length, (await w.list())[0].stuck_since], [['stuck', 'changed'], 1, null]);
});
