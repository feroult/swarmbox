// The sessions of the box in T3 Code: the bridge between the real core, with the real Chat engine and a fake agent, and a T3 that behaves as the real
// one (tests/support/t3). What is written on either side is on the other once.
import { describe, test } from 'node:test';
import { answering, ask, doing, opening, say } from '../support/core/kit.mjs';
import { boxAndT3 } from '../support/t3/box.mjs';
import { assert, sleep, texts, tools, until } from '../support/t3/kit.mjs';

const { C, E, W, api, t3, open, said, sessions, begin } = await boxAndT3(async (box) => {
  const early = await box.post('/v1/sessions', opening({ mode: 'default', message: { text: 'before T3', images: [] } }));
  await until(async () => (await box.session(early.session.id)).last_reply, 'the first answer');
  await box.act(early.session.id, 'messages', say('and one more'));
  await until(async () => /one more/.test((await box.session(early.session.id)).last_reply || ''), 'the second answer');
}, { times: { opened: 30 } });

test('a conversation from before T3: its last message is there, and says that there is more', async () => {
  const t = await t3.of('and one more');
  await t.over();
  assert.deepEqual([t.turns.length, t.model], [1, 'demo']);
  assert.match(t.reply, /What was said before \(1\) is in SwarmBox[\s\S]*You said: and one more/);
});

test('a session of another client has its thread; both sides write in it, and nothing comes back as an echo', async () => {
  const s = await open('hello from the Studio', { title: 'The api' });
  const t = await t3.of('hello from the Studio');
  await t.over();
  assert.deepEqual([t.title, t.reply, t.turn.over], ['The api', 'You said: hello from the Studio', 'end_turn']);
  const mine = await t.say('hello from T3');
  await t.over(mine);
  assert.equal(texts(mine), 'You said: hello from T3');
  await api.act(s.id, 'messages', say('and back'));
  await until(() => t.turns.length === 3, 'the third turn');
  await t.over();
  assert.equal(t.reply, 'You said: and back');
  await sleep(40);
  assert.deepEqual([await said(s.id), t.turns.map((x) => x.text), t.sessions], [['hello from the Studio', 'hello from T3', 'and back'], ['hello from the Studio', 'hello from T3', 'and back'], 1]);
  t3.direct = true; // the first two tests exercised real stdio.mjs; the remaining many threads use direct socket
});

test('a thread begun in T3 is a session of the box, in the folder of its project, with the author T3', async () => {
  const before = (await sessions()).length;
  const t = begin();
  const turn = await t.say('begun in T3');
  await t.over(turn);
  assert.equal(texts(turn), 'You said: begun in T3');
  const all = await sessions();
  const s = all.find((x) => x.opened_by && x.opened_by.client === 't3');
  assert.deepEqual([all.length, s.agent, s.folder, s.view], [before + 1, 'demo', { root: 'home', path: '' }, 'chat']);
  assert.deepEqual(t.options.map((o) => [o.configId, o.currentValue, o.options.map((x) => x.name)]), [['model', 'demo', ['Demo']], ['agent_model', 'unset', ['As in SwarmBox', 'One', 'Two']], ['effort', 'default', ['Default', 'Low', 'High']]]);
  await sleep(25);
  assert.equal(t3.sent.some(([id]) => id === t.id), false);
});

test('T3 is told who wrote a message: a person in a client of the box, or a program', async () => {
  const s = await open('by hand');
  const t = await t3.of('by hand');
  await t.over();
  const body = say('by the Sysop');
  body.request.author = { ...body.request.author, client: 'sysop' };
  await api.act(s.id, 'messages', body);
  await until(() => t.turns.length === 2 && t.turn.over, 'the second');
  assert.deepEqual(['by hand', 'by the Sysop'].map((w) => t3.persons.includes(w)), [true, false]);
});

test('archived in T3 a session is parked; resumed and written to in the box, its thread is back', async () => {
  const s = await open('put me away');
  const t = await t3.of('put me away');
  await t.over();
  const is = async () => (await api.session(s.id)).state;
  t3.puts(t.id, 'archived');
  await until(async () => await is() === 'parked', 'the park');
  await api.act(s.id, 'actions', doing('resume'));
  await api.act(s.id, 'messages', say('and here again'));
  await until(() => t.turns.length === 2 && t.turn.over, 'the message');
  assert.deepEqual([t.left, t.reply], [null, 'You said: and here again']);
  await api.act(s.id, 'actions', doing('park'));
  await until(() => t.settled, 'the same in T3');
  await t.over(await t.say('from T3'));
  assert.deepEqual([t.reply, await is()], ['You said: from T3', 'idle']);
});

describe('t3 box sessions', { concurrency: process.env.SWARMBOX_RUNNER_PARALLEL ? 3 : 4 }, () => {
test('the steps, the thoughts, the changes of files and the plan are drawn as those of any agent', async () => {
  const t = begin();
  const turn = await t.say('tour');
  await t.over(turn);
  const rows = tools(turn);
  assert.deepEqual(rows.map((r) => [r.kind, r.status]), [['read', 'completed'], ['search', 'completed'], ['edit', 'completed'], ['execute', 'completed']]);
  assert.deepEqual(rows[3].rawInput, { command: 'python3 -m pytest -q' });
  const [diff] = rows[2].content;
  assert.deepEqual([diff.type, diff.changes], ['diff', [{ operation: 'modify', path: `${C.home}/src/api.py` }]]);
  assert.match(diff.patch.text, /^diff --git "a\/.*src\/api\.py" [\s\S]*\n@@ -1,2 \+1,5 @@\n def get\(self, key\):\n-    return self\.rows\[key\]\n/);
  const kinds = [...turn.rows.values()].map((r) => r.sessionUpdate);
  assert.ok(kinds.includes('agent_thought') && kinds.includes('plan_update'), String(kinds));
  assert.match(texts(turn), /All \*\*14 tests\*\* pass\./);
});

for (const [choice, word] of [['y', 'It is made.'], ['n', 'As you wish.'], ['rather not', 'As you wish.']]) {
  test(`a permission is a form, answered in T3 with "${choice}"`, async () => {
    const t = begin();
    const turn = await t.say('ask');
    const form = await until(() => turn.form, 'the form');
    assert.deepEqual([form.fields.choice.oneOf.map((o) => o.title), turn.state], [['Allow', 'Deny'], 'requires_action']);
    t.answer({ choice });
    await t.over(turn);
    assert.match(texts(turn), new RegExp(word));
    assert.equal(turn.forms.length, 1);
  });
}

test('a permission answered in the Studio closes the form of T3, and the turn goes on', async () => {
  const s = await open('ask from the Studio');
  const t = await t3.of('ask from the Studio');
  const { turn } = t;
  await until(() => turn.form, 'the form');
  const { asks: [a] } = await api.get(`/v1/sessions/${s.id}/conversation`);
  await api.act(s.id, 'answers', answering(a.id, 'y'));
  await t.over(turn);
  assert.match(texts(turn), /It is made\./);
  assert.deepEqual(t3.sent.filter(([id]) => id === t.id).at(-1), [t.id, 'Answered in SwarmBox']);
  assert.deepEqual(await said(s.id), ['ask from the Studio']);
});

test('a question of the agent is asked with its options, and takes other words too', async () => {
  const t = begin();
  const turn = await t.say('form');
  const form = await until(() => turn.form, 'the form');
  const [id] = Object.keys(form.fields);
  assert.deepEqual([form.message, form.fields[id].oneOf.map((o) => o.const), form._meta], ['Which color?', ['blue', 'green'], { 'cognition.ai/allowOther': true }]);
  t.answer({ [id]: 'green' });
  await t.over(turn);
  assert.match(texts(turn), /"color":"green"/);
});

test('a session in its terminal is asked for before it is used in T3', async () => {
  const s = await open('to the terminal');
  const t = await t3.of('to the terminal');
  await t.over();
  await api.act(s.id, 'actions', doing('to_terminal'));
  await until(async () => (await api.session(s.id)).view === 'terminal', 'the terminal');
  const turn = await t.say('are you there');
  const form = await until(() => turn.form, 'the form');
  assert.deepEqual(form.fields.choice.oneOf.map((o) => o.title), ['Bring it here', 'Leave it there']);
  t.answer({ choice: 'Leave it there' });
  await t.over(turn);
  assert.match(texts(turn), /Not sent/);
  assert.equal((await api.session(s.id)).view, 'terminal');
  const next = await t.say('come back');
  await until(() => next.form, 'the form');
  t.answer({ choice: 'Bring it here' });
  await t.over(next);
  assert.deepEqual([texts(next), (await api.session(s.id)).view], ['You said: come back', 'chat']);
});

test('a session that is closed is archived in T3, and a thread T3 deleted is made again', async () => {
  const s = await open('to be closed');
  const t = await t3.of('to be closed');
  await t.over();
  t3.threads.delete(t.id);
  await api.act(s.id, 'messages', say('made again'));
  const u = await t3.of('made again');
  await u.over();
  assert.notEqual(u.id, t.id);
  t3.threads.set(t.id, t);
  await api.act(s.id, 'actions', doing('close'));
  await until(() => u.left === 'archived', 'the archive');
});

test('who takes the thread of a closed session out of the archive and writes goes on with the same conversation', async () => {
  const s = await open('remember this');
  const t = await t3.of('remember this');
  await t.over();
  await api.act(s.id, 'actions', doing('close'));
  await until(() => t.left === 'archived', 'the archive');
  t3.puts(t.id, null);
  const turn = await t.over(await t.say('what was it?'));
  assert.deepEqual([texts(turn), await said(s.id)], ['You said: what was it?', ['remember this', 'what was it?']]);
  // and opened again in the box, its thread is back by itself
  await api.act(s.id, 'actions', doing('close'));
  await until(() => t.left === 'archived', 'the archive');
  await api.act(s.id, 'actions', doing('resume'));
  await until(() => t.left === null, 'the thread back');
});

test('a session renamed in the box is renamed in T3, and the other way round', async () => {
  const s = await open('to be named', { title: 'First name' });
  const t = await t3.of('to be named');
  await t.over();
  await api.patch(`/v1/sessions/${s.id}`, ask({ title: 'Second name' }));
  await until(() => t.title === 'Second name', 'the name in T3');
  t3.names(t.id, 'Third name');
  await until(async () => (await api.session(s.id)).title === 'Third name', 'the name in the box');
});

test('the model, the mode and the effort of a session are those of its thread, both ways, and one that begins in T3 has those chosen there from its first message', async () => {
  const has = async (s) => { const { live } = await api.get(`/v1/sessions/${s.id}/conversation`); return [live.model, live.mode, live.effort]; };
  const shows = (t) => [t.runs, t.access, t.effort];
  const s = await open('think about it');
  const t = await t3.of('think about it');
  await t.over();
  await api.patch(`/v1/sessions/${s.id}`, ask({ effort: 'high', model: 'm2', mode: 'free' }));
  await until(() => String(shows(t)) === 'm2,full-access,high', 'the choices in T3');
  t3.picks(t.id, 'demo', { runs: 'm1', effort: 'low' });
  t3.lets(t.id, { access: 'approval-required' });
  await until(async () => String(await has(s)) === 'm1,default,low', 'the choices in the box');
  const mine = begin({ effort: 'high', runs: 'm2', access: 'approval-required' });
  await mine.over(await mine.say('begun with much effort'));
  const own = (await sessions()).find((x) => x.title === 'begun with much effort');
  assert.deepEqual([await has(own), shows(mine)], [['m2', 'default', 'high'], ['m2', 'approval-required', 'high']]);
  await until(() => (t3.commands || []).some((c) => c.name === 'review'), 'the commands of the agent');
});

test('a picture of a person goes to T3 with the words, in the first message and in a later one', async () => {
  const picture = { mime: 'image/png', data: 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==' };
  const s = await open('', { message: { text: 'look here', images: [picture] } });
  const t = await t3.of('look here');
  await t.over();
  const more = say('and here');
  more.content.images = [picture];
  await api.act(s.id, 'messages', more);
  await until(() => t.turns.length === 2 && t.turn.over, 'the second');
  assert.deepEqual(t3.pictures, [['look here', [picture]], ['and here', [picture]]]);
});

test('a session opened with no message has its thread, and what is written later goes on in it', async () => {
  const { session: s } = await api.post('/v1/sessions', opening({ mode: 'default', title: 'Opened empty' }));
  const t = await until(() => [...t3.threads.values()].find((x) => x.title === 'Opened empty' && x.turn), 'its thread');
  await t.over();
  assert.match(t.reply, /Nothing was said in it yet/);
  await api.act(s.id, 'messages', say('the first words'));
  assert.equal(await t3.of('the first words'), t);
  await t.over(await t.say('and from T3'));
  assert.deepEqual([t.turns.length, t.reply, await said(s.id)], [3, 'You said: and from T3', ['the first words', 'and from T3']]);
});

test('a session opened with its message has one thread, which begins with it', async () => {
  await open('with its message', { title: 'Opened with words' });
  const t = await t3.of('with its message');
  await t.over();
  await sleep(60); // longer than a session with no message waits
  assert.deepEqual([[...t3.threads.values()].filter((x) => x.title === 'Opened with words').length, t.turns.length], [1, 1]);
});
});

test('an answer grows while it is written', async () => {
  const t = begin();
  E.hold();
  try {
    const turn = await t.say('slow');
    await until(() => /^1 2 3/.test(texts(turn)), 'its first words');
    assert.equal(turn.over, null);
    E.release();
    await t.over(turn);
    assert.match(texts(turn), /40 the end$/);
    assert.equal([...turn.rows.values()].filter((r) => r.sessionUpdate === 'agent_message').length, 1);
  } finally { E.release(); }
});

test('/clear in T3: the thread goes on with a new conversation of the same name and folder, and the one before is closed', async () => {
  const t = begin();
  await t.over(await t.say('something to forget'));
  const old = (await sessions()).find((x) => x.title === 'something to forget' || /something to forget/.test(x.last_reply || ''));
  const { length } = await sessions();
  await t.clear();
  const next = await t.say('recall');
  await t.over(next);
  assert.equal(E.heard().at(-1), 'recall');
  const s = (await sessions()).find((x) => x.last_reply && x.last_reply.startsWith('before:') && x.opened_by.client === 't3');
  assert.ok(s);
  await until(async () => !(await sessions()).some((x) => x.id === old.id), 'the one before, closed');
  assert.deepEqual([s.id === old.id, s.title, s.folder, (await sessions()).length, E.heard().includes('/clear')], [false, old.title, old.folder, length, false]);
  await t.over(await t.say('and on'));
  assert.deepEqual([await said(s.id), t3.sent.some(([id]) => id === t.id)], [['recall', 'and on'], false]);
});

test('two sessions that begin with the same words have a thread each', async () => {
  t3.slow = 25;
  const [a, b] = await Promise.all([open('the same words'), open('the same words')]);
  const both = await until(() => { const l = [...t3.threads.values()].filter((x) => x.turns.some((y) => y.text === 'the same words' && y.over)); return l.length === 2 && l; }, 'two threads');
  await api.act(a.id, 'messages', say('only for a'));
  const t = await t3.of('only for a');
  assert.ok(both.includes(t));
  assert.equal(both.filter((x) => x.turns.length === 2).length, 1);
  assert.ok(b);
  t3.slow = 0;
});

test('an agent opened in a terminal has its thread, a shell has none', async () => {
  const before = t3.threads.size;
  await api.post('/v1/sessions', opening({ view: 'terminal', agent: null, title: 'A shell' }));
  await api.post('/v1/sessions', opening({ view: 'terminal', title: 'In a terminal' }));
  const t = await until(() => [...t3.threads.values()].find((x) => x.title === 'In a terminal' && x.turn), 'its thread');
  await t.over();
  assert.match(t.reply, /Demo is open in a terminal of SwarmBox/);
  const turn = await t.say('are you there');
  await until(() => turn.form, 'the question before it leaves the terminal');
  t.answer({ choice: 'Leave it there' });
  await t.over(turn);
  assert.equal(t3.threads.size, before + 1);
});
