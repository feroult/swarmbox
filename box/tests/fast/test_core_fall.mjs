// swarmbox-core falls and comes back: no event lost, none told twice, no message given twice, wherever it fell; the real Chat engine beside it, with a
// fake agent, goes on working meanwhile. The core is in this process, and what it left on disk when it fell is what the next one finds; one test kills the real process.
import { spawn } from 'node:child_process';
import { after, describe, test } from 'node:test';
import { answering, assert, client, doing, fakeTabs, fold, fs, lives, opening, path, say, serve, tempDir, until, CORE } from '../support/core/kit.mjs';
import { engine } from '../support/core/engine.mjs';

const ends = [];
const dir = tempDir({ after: (f) => ends.push(f) });
const E = await engine(dir);
ends.unshift(E.end);
after(async () => { for (const f of ends) await f(); });
const none = `${dir}/tabs`; // no terminals
fs.writeFileSync(none, '#!/bin/sh\necho \'{"at":1,"tabs":[]}\'\n[ "$2" = --once ] || exec cat\n', { mode: 0o755 });

const envOf = (name, root, eng) => ({ ...eng.env, SWARMBOX_TEST_CHATS_BACKOFF_MS: '15', SWARMBOX_POWER_PROC_DIR: `${root}/no-proc`, XDG_STATE_HOME: `${root}/${name}`, SB_RUN_DIR: `${root}/${name}` });
/** A core of its own state in a process. */
async function start(t, name, env = {}) {
  const p = spawn(process.execPath, [path.join(CORE, 'main.mjs')], { env: { ...process.env, ...envOf(name, dir, E), SWARMBOX_CORE_TABS_CMD: none, ...env }, stdio: ['ignore', 'pipe', 'inherit'] });
  t.after(() => p.kill('SIGKILL'));
  const gone = new Promise((ok) => { p.on('exit', (code, signal) => ok(signal || code)); });
  let out = '';
  p.stdout.on('data', (d) => { out += d; });
  await until(() => out.includes('listening on') || p.exitCode !== null || p.signalCode, 'the core');
  return { p, gone, api: client(`${dir}/${name}/core/box.sock`) };
}
/** The same in this process, one after the other: `next(where)` is a core that falls at `where`. */
function cores(t, name, { root = dir, eng = E } = {}) {
  const L = lives(`${root}/${name}`);
  return { next: (where) => L.next(where, ({ crash }) => serve(t, `${root}/${name}`, { env: { ...envOf(name, root, eng), XDG_STATE_HOME: L.at() }, tabs: fakeTabs(), crash })) };
}
/** The run folder of a core: its own socket, the engine's of everybody. */
const world = (name, root = dir) => { fs.mkdirSync(`${root}/${name}`, { recursive: true }); fs.symlinkSync(`${root}/run/chat`, `${root}/${name}/chat`); return name; };
const events = async (api, c) => (await api.get(`/v1/events?after=${c}`)).events;
const names = (l) => l.filter((e) => e.type.startsWith('session.')).map((e) => e.type.slice(8)).filter((x) => x !== 'changed');
const idle = (api, id) => until(async () => (await api.session(id)).state === 'idle', 'the end of the turn');
const numbers = (l) => l.map((e) => Number(e.cursor.split(':')[1]));

describe('core falls', { concurrency: process.env.SWARMBOX_RUNNER_PARALLEL ? 3 : 6 }, () => {
for (const where of ['begun', 'done', 'ended']) {
  test(`killed when a request is ${where}: asked again it is done once, and nothing is told twice`, async (t) => {
    const box = cores(t, world(`fall-${where}`));
    let c = await box.next();
    const { session } = await c.api.post('/v1/sessions', opening({ mode: 'default' }));
    await until(async () => (await c.api.session(session.id)).state === 'idle');
    const { cursor } = await c.api.get('/v1/sessions');
    c.kill();
    let other;

    for (const [body, where2] of [[say(`said ${where}`), `/v1/sessions/${session.id}/messages`], [opening({ mode: 'default', title: where, message: { text: `opened ${where}`, images: [] } }), '/v1/sessions']]) {
      c = await box.next(where);
      await assert.rejects(c.api.post(where2, body));
      await c.gone;
      c = await box.next();
      const r = await c.api.post(where2, body);
      assert.equal(r.repeated, where === 'ended');
      await idle(c.api, r.session.id);
      const words = body.message ? body.message.text : body.content.text;
      assert.equal(E.heard().filter((l) => l === words).length, 1);
      if (body.message) { other = r.session.id; assert.equal((await c.api.get('/v1/sessions')).sessions.filter((s) => s.title === where).length, 1); }
      c.kill();
    }
    c = await box.next();
    const all = await events(c.api, cursor);
    assert.deepEqual(numbers(all), all.map((_, i) => Number(cursor.split(':')[1]) + 1 + i));
    assert.deepEqual(names(all.filter((e) => e.session_id === session.id)), ['turn_started', 'turn_ended']);
    assert.deepEqual(names(all.filter((e) => e.session_id === other)), ['opened', 'turn_started', 'turn_ended']);
  });
}

test('what the agent did while the core was away is told when it is back, in order, with who asked', async (t) => {
  const box = cores(t, world('away'));
  let c = await box.next();
  const { session: s } = await c.api.post('/v1/sessions', opening({ mode: 'default' }));
  await until(async () => (await c.api.session(s.id)).state === 'idle');
  const { cursor } = await c.api.get('/v1/sessions');
  const first = say('ask');
  await c.api.act(s.id, 'messages', first);
  await until(async () => (await c.api.session(s.id)).state === 'waiting');
  c.kill();
  // the Studio answers, and the agent works two turns more: one of them begins and ends with nobody looking
  const chat = E.engine.chats.values().find((S) => S.asks.size);
  await E.engine.call(chat.id, 'answer', { ask: [...chat.asks.keys()][0], option: 'y' });
  await until(() => !chat.info.turn);
  await E.engine.call(chat.id, 'prompt', { text: 'from the Studio' });
  await until(() => !chat.info.turn && !chat.wants.size);
  const back = new Date().toISOString();
  c = await box.next();
  const all = await until(async () => { const l = (await events(c.api, cursor)).filter((e) => e.session_id === s.id); return names(l).filter((x) => x === 'turn_ended').length === 2 && l; }, 'both ends');
  assert.deepEqual(names(all), ['turn_started', 'waiting', 'answered', 'turn_ended', 'turn_started', 'turn_ended']);
  assert.equal(all[0].request_id, first.request.id);
  assert.equal(all.find((e) => e.type === 'session.answered').data.by, null);
  const facts = all.filter((e) => e.type !== 'session.changed').map((e) => e.at); // a change has the time the core saw it: the fact after it may have happened before
  assert.deepEqual(facts, [...facts].sort());
  assert.ok(all.at(-1).at <= back, 'told late, with the time it happened');
  assert.match(all.findLast((e) => e.type === 'session.turn_ended').data.session.last_reply, /from the Studio/);
});

test('the process itself: killed in the middle of a request it goes on where it was, a second one leaves, and a client goes on from its cursor', async (t) => {
  const name = world('again');
  let c = await start(t, name, { SWARMBOX_TEST_CORE_CRASH: 'done' });
  const { cursor: first } = await c.api.get('/v1/sessions');
  const body = opening({ mode: 'default', message: { text: 'opened by the process', images: [] } });
  await assert.rejects(c.api.post('/v1/sessions', body));
  assert.equal(await c.gone, 'SIGKILL');
  c = await start(t, name);
  const { session: s, repeated } = await c.api.post('/v1/sessions', body);
  await idle(c.api, s.id);
  assert.deepEqual([repeated, E.heard().filter((l) => l === 'opened by the process').length], [false, 1]);
  assert.deepEqual(names((await events(c.api, first)).filter((e) => e.session_id === s.id)), ['opened', 'turn_started', 'turn_ended']);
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
  const engDir = tempDir(t);
  const eng = await engine(engDir);
  t.after(eng.end);
  const c = await cores(t, world('engine', engDir), { root: engDir, eng }).next();
  const { session: s } = await c.api.post('/v1/sessions', opening({ mode: 'default' }));
  await until(async () => (await c.api.session(s.id)).state === 'idle');
  const { cursor } = await c.api.get('/v1/sessions');
  await c.api.act(s.id, 'messages', say('ask'));
  const ws = await c.api.listen();
  ws.talk(s.id);
  t.after(() => ws.close());
  await until(() => ws.of('c').some((h) => h.op === 'conversation') && fold(ws.of('c')).asks.length, 'the request');
  await until(async () => (await c.api.session(s.id)).state === 'waiting', 'the core to know it too');
  eng.crash();
  const body = say('while it is away');
  const e = await c.api.bad('POST', `/v1/sessions/${s.id}/messages`, body);
  assert.deepEqual([e.code, e.retryable], ['unavailable', true]);
  assert.equal((await c.api.session(s.id)).state, 'waiting');
  const blind = async () => (await c.api.group('power')).awake.some((a) => /cannot be seen/.test(a.what));
  assert.equal(await blind(), true, 'the box does not sleep while it cannot tell whether a chat works');
  await eng.again();
  await until(async () => !await blind(), 'the chats to be seen');
  await until(() => ws.of('c').filter((h) => h.op === 'conversation').length > 1, 'the conversation again');
  const { asks: [a] } = await c.api.get(`/v1/sessions/${s.id}/conversation`);
  await c.api.act(s.id, 'answers', answering(a.id, 'y'));
  await until(async () => (await c.api.session(s.id)).state === 'idle');
  assert.deepEqual(names((await events(c.api, cursor)).filter((x) => x.session_id === s.id)), ['turn_started', 'waiting', 'answered', 'turn_ended']);
  ws.close();
});
});
