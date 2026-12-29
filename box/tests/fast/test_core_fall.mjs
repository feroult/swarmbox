// swarmbox-core falls and comes back: no event lost, none told twice, no message given twice, wherever it fell. The real process, killed; the
// real Chat engine beside it, with a fake agent, which goes on working meanwhile.
import { spawn } from 'node:child_process';
import { after, test } from 'node:test';
import { answering, assert, client, doing, fold, fs, opening, path, say, tempDir, until, CORE } from '../support/core/kit.mjs';
import { engine } from '../support/core/engine.mjs';

const ends = [];
const dir = tempDir({ after: (f) => ends.push(f) });
const E = await engine(dir);
ends.unshift(E.end);
after(async () => { for (const f of ends) await f(); });
const none = `${dir}/tabs`; // no terminals
fs.writeFileSync(none, '#!/bin/sh\necho \'{"at":1,"tabs":[]}\'\n[ "$2" = --once ] || exec cat\n', { mode: 0o755 });

/** A core of its own state in a process. */
async function start(t, name, env = {}) {
  const p = spawn(process.execPath, [path.join(CORE, 'main.mjs')], { env: { ...process.env, ...E.env, XDG_STATE_HOME: `${dir}/${name}`, SB_RUN_DIR: `${dir}/${name}`, SWARMBOX_CORE_TABS_CMD: none, ...env }, stdio: ['ignore', 'pipe', 'inherit'] });
  t.after(() => p.kill('SIGKILL'));
  const gone = new Promise((ok) => { p.on('exit', (code, signal) => ok(signal || code)); });
  let out = '';
  p.stdout.on('data', (d) => { out += d; });
  await until(() => out.includes('listening on') || p.exitCode !== null || p.signalCode, 'the core');
  return { p, gone, api: client(`${dir}/${name}/core/box.sock`), out: () => out };
}
/** The run folder of a core: its own socket, the engine's of everybody. */
const world = (name) => { fs.mkdirSync(`${dir}/${name}`, { recursive: true }); fs.symlinkSync(`${dir}/run/chat`, `${dir}/${name}/chat`); return name; };
const events = async (api, c) => (await api.get(`/v1/events?after=${c}`)).events;
const names = (l) => l.filter((e) => e.type.startsWith('session.')).map((e) => e.type.slice(8)).filter((x) => x !== 'changed');
const idle = (api, id) => until(async () => (await api.session(id)).state === 'idle', 'the end of the turn');
const numbers = (l) => l.map((e) => Number(e.cursor.split(':')[1]));

for (const where of ['begun', 'done', 'ended']) {
  test(`killed when a request is ${where}: asked again it is done once, and nothing is told twice`, async (t) => {
    const name = world(`fall-${where}`);
    let c = await start(t, name);
    const { session } = await c.api.post('/v1/sessions', opening({ mode: 'default' }));
    await until(async () => (await c.api.session(session.id)).state === 'idle');
    const { cursor } = await c.api.get('/v1/sessions');
    c.p.kill('SIGKILL');
    await c.gone;

    for (const [body, where2] of [[say(`said ${where}`), `/v1/sessions/${session.id}/messages`], [opening({ mode: 'default', title: where, message: { text: `opened ${where}`, images: [] } }), '/v1/sessions']]) {
      c = await start(t, name, { SWARMBOX_TEST_CORE_CRASH: where });
      await assert.rejects(c.api.post(where2, body));
      assert.equal(await c.gone, 'SIGKILL');
      c = await start(t, name);
      const r = await c.api.post(where2, body);
      assert.equal(r.repeated, where === 'ended');
      await idle(c.api, r.session.id);
      const words = body.message ? body.message.text : body.content.text;
      assert.equal(E.heard().filter((l) => l === words).length, 1);
      if (body.message) assert.equal((await c.api.get('/v1/sessions')).sessions.filter((s) => s.title === where).length, 1);
      c.p.kill('SIGKILL');
      await c.gone;
    }
    c = await start(t, name);
    const all = await events(c.api, cursor);
    assert.deepEqual(numbers(all), all.map((_, i) => Number(cursor.split(':')[1]) + 1 + i));
    const other = all.find((e) => e.type === 'session.opened').session_id;
    assert.deepEqual(names(all.filter((e) => e.session_id === session.id)), ['turn_started', 'turn_ended']);
    assert.deepEqual(names(all.filter((e) => e.session_id === other)), ['opened', 'turn_started', 'turn_ended']);
  });
}

test('what the agent did while the core was away is told when it is back, in order, with who asked', async (t) => {
  const name = world('away');
  let c = await start(t, name);
  const { session: s } = await c.api.post('/v1/sessions', opening({ mode: 'default' }));
  await until(async () => (await c.api.session(s.id)).state === 'idle');
  const { cursor } = await c.api.get('/v1/sessions');
  const first = say('ask');
  await c.api.act(s.id, 'messages', first);
  await until(async () => (await c.api.session(s.id)).state === 'waiting');
  c.p.kill('SIGKILL');
  await c.gone;
  // the Studio answers, and the agent works two turns more: one of them begins and ends with nobody looking
  const chat = E.engine.chats.values().find((S) => S.asks.size);
  await E.engine.call(chat.id, 'answer', { ask: [...chat.asks.keys()][0], option: 'y' });
  await until(() => !chat.info.turn);
  await E.engine.call(chat.id, 'prompt', { text: 'from the Studio' });
  await until(() => !chat.info.turn && !chat.wants.size);
  const back = new Date().toISOString();
  c = await start(t, name);
  const all = await until(async () => { const l = (await events(c.api, cursor)).filter((e) => e.session_id === s.id); return names(l).filter((x) => x === 'turn_ended').length === 2 && l; }, 'both ends');
  assert.deepEqual(names(all), ['turn_started', 'waiting', 'answered', 'turn_ended', 'turn_started', 'turn_ended']);
  assert.equal(all[0].request_id, first.request.id);
  assert.equal(all.find((e) => e.type === 'session.answered').data.by, null);
  const facts = all.filter((e) => e.type !== 'session.changed').map((e) => e.at); // a change has the time the core saw it: the fact after it may have happened before
  assert.deepEqual(facts, [...facts].sort());
  assert.ok(all.at(-1).at < back, 'told late, with the time it happened');
  assert.match(all.findLast((e) => e.type === 'session.turn_ended').data.session.last_reply, /from the Studio/);
});

test('a client goes on from its cursor across a restart, and a second core leaves', async (t) => {
  const name = world('again');
  let c = await start(t, name);
  const { session: s } = await c.api.post('/v1/sessions', opening({ mode: 'default' }));
  const { cursor } = await c.api.get('/v1/sessions');
  const second = await start(t, name);
  assert.equal(await second.gone, 3);
  c.p.kill('SIGTERM');
  assert.equal(await c.gone, 0);
  c = await start(t, name);
  const ws = await c.api.listen();
  ws.events(cursor);
  await ws.until((h) => h.op === 'listening');
  await c.api.act(s.id, 'messages', say('hello'));
  await until(() => names(ws.told).includes('turn_ended'));
  assert.deepEqual(numbers(ws.told), ws.told.map((_, i) => Number(cursor.split(':')[1]) + 1 + i));
  await c.api.act(s.id, 'actions', doing('close'));
  ws.close();
});

test('the engine falls and comes back: the sessions stay, a call meanwhile says so, a turn is not told twice', async (t) => {
  const c = await start(t, world('engine'));
  const { session: s } = await c.api.post('/v1/sessions', opening({ mode: 'default' }));
  await until(async () => (await c.api.session(s.id)).state === 'idle');
  const { cursor } = await c.api.get('/v1/sessions');
  await c.api.act(s.id, 'messages', say('ask'));
  const ws = await c.api.listen();
  ws.talk(s.id);
  await until(() => ws.of('c').some((h) => h.op === 'conversation') && fold(ws.of('c')).asks.length, 'the request');
  E.crash();
  const body = say('while it is away');
  const e = await c.api.bad('POST', `/v1/sessions/${s.id}/messages`, body);
  assert.deepEqual([e.code, e.retryable], ['unavailable', true]);
  assert.equal((await c.api.session(s.id)).state, 'waiting');
  const blind = async () => (await c.api.group('power')).awake.some((a) => /cannot be seen/.test(a.what));
  assert.equal(await blind(), true, 'the box does not sleep while it cannot tell whether a chat works');
  await E.again();
  await until(async () => !await blind(), 'the chats to be seen');
  await until(() => ws.of('c').filter((h) => h.op === 'conversation').length > 1, 'the conversation again');
  const { asks: [a] } = await c.api.get(`/v1/sessions/${s.id}/conversation`);
  await c.api.act(s.id, 'answers', answering(a.id, 'y'));
  await until(async () => (await c.api.session(s.id)).state === 'idle');
  assert.deepEqual(names((await events(c.api, cursor)).filter((x) => x.session_id === s.id)), ['turn_started', 'waiting', 'answered', 'turn_ended']);
  ws.close();
});
