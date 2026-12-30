// A session of a service (box-v1): a closed agent that a service talks to. The real engine and the real enclosure, with a fake agent that does as it is told.
import { after, test } from 'node:test';
import { ask, assert, doing, fold, fs, opening, path, say, serve, tempDir, fakeTabs, until } from '../support/core/kit.mjs';
import { engine } from '../support/core/engine.mjs';

const ends = [];
const dir = tempDir({ after: (f) => ends.push(f) });
process.env.BOX_SECRET = 'of the box';
const E = await engine(dir);
const C = await serve({ after: (f) => ends.unshift(f) }, dir, { env: E.env, tabs: fakeTabs() });
const { api } = C;
ends.unshift(E.end);
after(async () => { for (const f of ends) await f(); });

const SERVERS = [{ name: 'house', command: '/bin/house', args: ['--quiet'], env: { KEY: 'k' }, calls: ['look'] }];
const profile = (more = {}) => ({ kind: 'closed', instructions: 'You keep the house.', servers: SERVERS, env: { HOUSE: 'blue' }, disk: 'own', ...more });
const service = (more = {}) => opening({ agent: 'demo', folder: { root: 'session', path: '' }, context: false, owner: { service: 'house', id: 'keeper' }, listed: false, profile: profile(), ...more });
const open = async (more) => (await api.post('/v1/sessions', service(more))).session;
const settled = (id) => until(async () => { const s = await api.session(id); return !['starting', 'working'].includes(s.state) && s; }, 'the end of the turn');
const answer = async (id, text) => { // the end of its turn, not a state: it may still be idle when the message was taken
  const { cursor } = await api.get('/v1/sessions');
  await api.act(id, 'messages', say(text));
  await until(async () => (await api.get(`/v1/events?after=${cursor}`)).events.some((e) => e.session_id === id && e.type === 'session.turn_ended'), 'the end of the turn');
  return (await api.session(id)).last_reply;
};

test('it has its servers and its own environment, and nothing of the box', async () => {
  const s = await open();
  assert.deepEqual([s.owner, s.listed], [{ service: 'house', id: 'keeper' }, false]);
  const names = (await answer(s.id, 'env')).split(' ');
  assert.ok(names.includes('HOUSE') && names.includes('HOME'), names.join(' '));
  assert.ok(!names.includes('BOX_SECRET') && !names.includes('SB_RUN_DIR'), names.join(' '));
  const [server] = JSON.parse(await answer(s.id, 'servers'));
  assert.deepEqual([server.name, server.command, server.args], ['house', '/bin/house', ['--quiet']]);
});

test('it writes in its own folder and nowhere else, unless the person did without', async () => {
  const mine = path.join(dir, 'mine.txt');
  const s = await open();
  assert.equal(await answer(s.id, `write ${mine}`), 'EACCES');
  assert.equal(await answer(s.id, 'write here.txt'), 'written');
  assert.ok(!fs.existsSync(mine));
  const o = await open({ profile: profile({ disk: 'open' }) });
  assert.equal(await answer(o.id, `write ${mine}`), 'written');
});

test('what it asks is refused without anybody', async () => {
  const s = await open();
  assert.equal(await answer(s.id, 'ask'), 'As you wish.');
  assert.equal((await api.session(s.id)).asks, 0);
});

test('when a part of the profile cannot be had, nothing starts', async () => {
  const s = await open({ profile: profile({ env: { REFUSE: '1' } }) });
  await api.act(s.id, 'messages', say('hello')).catch(() => {});
  const end = await until(async () => { const x = await api.session(s.id); return x.state === 'failed' && x; }, 'the refusal');
  assert.match(end.problem.message, /it cannot be closed today/);
  const r = await api.bad('POST', '/v1/sessions', service({ agent: 'plain' }));
  assert.match(r.code, /unsupported|agent|not/);
});

test('nobody is shown it who did not ask for it, and it leaves nothing', async () => {
  const s = await open();
  await answer(s.id, 'hello');
  const listed = (await api.get('/v1/sessions')).sessions.find((x) => x.id === s.id);
  assert.equal(listed.listed, false);
  assert.ok(!(await E.a.get('/v1/chats')).chats.some((c) => c.owner), 'the screens of the box do not get it');
  const before = fs.readdirSync(path.join(dir, 'state/swarmbox/chat')).length;
  await api.act(s.id, 'actions', doing('close'));
  await until(async () => fs.readdirSync(path.join(dir, 'state/swarmbox/chat')).length < before, 'its folder to go');
});

test('another profile is taken by the next message, and the conversation goes on', async () => {
  const s = await open();
  await answer(s.id, 'one');
  await api.good('PATCH', `/v1/sessions/${s.id}`, ask({ profile: profile({ env: { HOUSE: 'red', GARDEN: '1' } }) }));
  assert.match(await answer(s.id, 'env'), /GARDEN/);
  assert.match(await answer(s.id, 'recall'), /before: one/);
  const plain = (await api.post('/v1/sessions', opening({ mode: 'default' }))).session;
  await until(async () => (await api.session(plain.id)).state !== 'starting', 'the agent');
  assert.equal((await api.bad('PATCH', `/v1/sessions/${plain.id}`, ask({ profile: profile() }))).code, 'unsupported');
  assert.equal((await api.bad('POST', `/v1/sessions/${s.id}/actions`, doing('to_terminal'))).code, 'unsupported');
});

test('who has no WebSocket reads the changes one page after the other, and ends with the same', async () => {
  const s = await open();
  await settled(s.id);
  const where = `/v1/sessions/${s.id}/changes`;
  let page = await api.get(`${where}?after=none`);
  const told = [{ op: 'conversation', conversation: page.conversation }];
  E.hold();
  try {
    await api.act(s.id, 'messages', say('slow'));
    for (let ended = false; !ended;) {
      page = await api.get(`${where}?after=${encodeURIComponent(page.cursor)}&wait_s=5`);
      assert.equal(page.conversation, null);
      told.push({ op: 'changes', changes: page.changes });
      if (fold(told).items.some((i) => /1 /.test(i.text || ''))) E.release();
      ended = page.changes.some((c) => c.op === 'live' && !c.live.turn) && fold(told).items.some((i) => /the end/.test(i.text || ''));
    }
  } finally { E.release(); }
  const { n, cursor, ...mine } = fold(told);
  const { cursor: _, ...whole } = await api.get(`/v1/sessions/${s.id}/conversation`);
  assert.deepEqual({ ...mine, live: whole.live }, whole);
  const from = Date.now();
  const none = await api.get(`${where}?after=${encodeURIComponent(page.cursor)}`);
  assert.ok(Date.now() - from < 1000 && none.conversation === null);
});

test('a session of a service that is not whole is refused in the words of the contract', async () => {
  for (const wrong of [{ owner: undefined }, { view: 'terminal' }, { mode: 'free' }, { context: true }]) {
    const r = await api.bad('POST', '/v1/sessions', service(wrong));
    assert.equal(r.code, 'bad_request', JSON.stringify(wrong));
  }
});
