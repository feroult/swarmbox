// What is cut in the middle, between the sessions of the box and T3 Code: a turn that is stopped, a message during a turn, and T3, its agent or the
// bridge that falls. Nothing is lost and nothing is said twice.
import { test } from 'node:test';
import { doing, say } from '../support/core/kit.mjs';
import { boxAndT3 } from '../support/t3/box.mjs';
import { assert, sleep, texts, until } from '../support/t3/kit.mjs';

const { E, W, api, t3, open, said, begin } = await boxAndT3(undefined, { times: { rest: 80, steer: 150, retry: 15 } });

/** All of the slow answer is in the two turns, each piece once. */
const whole = (a, b) => assert.deepEqual(`${texts(a)} ${texts(b)}`.match(/\b(\d+|the end)\b/g), [...Array.from({ length: 40 }, (_, i) => `${i + 1}`), 'the end']);

test('Stop in T3 stops the agent; the session stays', async () => {
  const t = begin();
  const turn = await t.say('slower');
  await until(() => texts(turn), 'its first words');
  await t.stop();
  const next = await t.say('still there?');
  await t.over(next);
  assert.equal(texts(next), 'You said: still there?');
  const { id } = W.bridge.roomIn(t.id).talk.row;
  assert.deepEqual([await said(id), (await api.session(id)).state], [['slower', 'still there?'], 'idle']);
});

test('T3 leaves in the middle of a turn: the agent goes on, and T3 gets the rest when it is back', async () => {
  const t = begin();
  E.hold();
  const { times } = W.bridge;
  W.bridge.times = { ...times, rest: 10000 }; // it is T3 that asks for the rest, however busy the machine: 80 ms is for when nobody does
  try {
    const turn = await t.say('slow one');
    await until(() => texts(turn), 'its first words');
    await t.leave();
    await until(() => turn.over, 'its end');
    assert.equal(turn.over, 'lost');
    E.release();
    const again = await t.say('Continue where you left off. Your last turn was cut short by a restart.');
    await t.over(again);
    whole(turn, again);
    assert.equal(t.sessions, 1);
    assert.deepEqual(E.heard().filter((l) => l.startsWith('slow one') || l.startsWith('Continue')), ['slow one']);
  } finally { E.release(); W.bridge.times = times; }
  t3.direct = true; // the agents of T3 above are the real stdio.mjs, each a process; those below are on the socket themselves
});

test('a message during a turn does not cut it: the agent hears it, and all of both answers is there once', async () => {
  const t = begin();
  E.hold();
  const { times } = W.bridge;
  W.bridge.times = { ...times, steer: 10000 }; // the message comes, however busy the machine: 150 ms is for a Stop, which nothing follows
  try {
    const turn = await t.say('slow two');
    await until(() => texts(turn), 'its first words');
    const next = await t.say('and then this', { steer: true });
    assert.equal(turn.over, 'cancelled');
    E.release();
    await t.over(next);
    assert.match(texts(next), /You said: and then this/);
    whole(turn, next);
    assert.deepEqual(E.heard().slice(-2), ['slow two', 'and then this']);
  } finally { E.release(); W.bridge.times = times; }
});

test('an idle agent of T3 is let go: a message from the Studio wakes the same thread', async () => {
  const s = await open('first of the wake');
  const t = await t3.of('first of the wake');
  await t.over();
  await t.leave();
  await api.act(s.id, 'messages', say('second of the wake'));
  await until(() => t.turns.length === 2, 'the turn');
  await t.over();
  assert.deepEqual([t.reply, t.sessions], ['You said: second of the wake', 1]);
});

test('T3 is down: what is written meanwhile reaches it once, in order', async () => {
  const s = await open('up');
  const t = await t3.of('up');
  await t.over();
  t3.down = true;
  for (const w of ['while down 1', 'while down 2']) { await api.act(s.id, 'messages', say(w)); await until(async () => ((await api.session(s.id)).last_reply || '').endsWith(w), 'its answer'); }
  await sleep(40);
  t3.down = false;
  await until(() => t.turns.length === 3 && t.turn.over, 'both');
  assert.deepEqual(t.turns.map((x) => texts(x)), ['You said: up', 'You said: while down 1', 'You said: while down 2']);
});

test('the bridge dies: it says nothing twice, and gives what was written while it was away', async () => {
  const s = await open('before the fall');
  const t = await t3.of('before the fall');
  await t.over();
  const count = t3.threads.size;
  await W.again(async () => { await api.act(s.id, 'messages', say('during the fall')); await until(async () => /during/.test((await api.session(s.id)).last_reply || ''), 'the answer'); await until(() => !t.proc, 'the end of its agent'); });
  await until(() => t.turns.length === 2 && t.turn.over, 'what was written');
  assert.equal(t.reply, 'You said: during the fall');
  await sleep(60);
  assert.deepEqual([t.turns.length, t3.threads.size], [2, count]);
});

test('a session closed while the bridge is away is archived when it is back, also when T3 comes later', async () => {
  const s = await open('closed meanwhile');
  const t = await t3.of('closed meanwhile');
  await t.over();
  await W.again(async () => { await api.act(s.id, 'actions', doing('close')); t3.down = true; });
  await sleep(50);
  assert.equal(t.left, undefined);
  t3.down = false;
  await until(() => t.left === 'archived', 'the archive');
});

test('the bridge dies in the middle of an answer: what is left of it reaches T3, whole, with nobody asking', async () => {
  E.hold();
  try {
    const s = await open('slow to the fall');
    const t = await t3.of('slow to the fall');
    const { turn } = t;
    await until(() => texts(turn), 'its first words');
    await until(() => W.bridge.memory.rooms[`session:${s.id}`].known.length, 'the thread written down'); // T3 prompts before its command says the thread
    await W.again();
    await until(() => turn.over, 'its end');
    assert.equal(turn.over, 'lost');
    E.release();
    await until(() => t.turns.length === 2 && t.turn.over, 'the rest');
    assert.match(t.reply, /^1 2 [^]*40 the end$/);
    await t.over(await t.say('and now'));
    assert.equal(t.reply, 'You said: and now');
    await sleep(120);
    assert.deepEqual([t.turns.length, await said(s.id)], [3, ['slow to the fall', 'and now']]);
  } finally { E.release(); }
});
