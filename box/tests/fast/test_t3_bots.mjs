// The threads of the bots in T3 Code: the bridge between the real bots service, over the files of an engine written by hand, and a T3 that behaves as
// the real one (tests/support/t3).
import { describe, test } from 'node:test';
import { definition, world } from '../support/bots/kit.mjs';
import { assert, serve, sleep, tempDir, texts, tools, until } from '../support/t3/kit.mjs';

const S = () => Date.now() / 1000;
async function begin(t, make, options) {
  const dir = tempDir(t);
  const B = await world(t, make, dir, options);
  const W = await serve(t, dir, { bots: B.sock, home: `${dir}/home`, direct: true });
  return { ...B, ...W, t3: W.t3, W };
}
const desk = (w) => w.t3.thread({ model: 'bot-sysop', cwd: `${w.t3.dir}/bots/Sysop` });

describe('bots in T3', { concurrency: 6 }, () => {
test('what somebody said to the bot elsewhere is in its thread, and grows as it is written', async (t) => {
  const { E, api, t3 } = await begin(t);
  const { turn_id: id } = await api.says('what runs?');
  E.begin(id);
  const th = await t3.of('what runs?');
  assert.deepEqual([th.title, th.model, th.cwd.endsWith('/bots/Sysop')], ['Sysop', 'bot-sysop', true]);
  const turn = th.turn;
  await until(() => turn.state === 'running', 'the turn');
  await until(() => { E.live(id, { type: 'reply.delta', block: 1, text: 'two ' }); return /two two/.test(texts(turn)); }, 'the words');
  E.live(id, { type: 'call', id: 'c1', fn: 'run', args: { tab: 'work', command: 'ls' } }, { type: 'call.end', id: 'c1', fn: 'run', outcome: 'ok', summary: 'a b' }, { type: 'done', summary: 'two agents' });
  E.end(id, { summary: 'two agents' });
  await th.over(turn);
  assert.equal(texts(turn), 'two agents');
  assert.deepEqual(tools(turn).map((r) => [r.title, r.kind, r.status, r.content[0].content.text]), [['Run in work: ls', 'execute', 'completed', 'a b']]);
});

test('the first thread begun in the project of the bot is its own conversation; another is a new one', async (t) => {
  const w = await begin(t);
  const { E, t3 } = w;
  const a = desk(w);
  const turn = await a.say('hello bot');
  const asked = await until(() => E.asked.find((x) => x.op === 'goal'), 'the message');
  assert.deepEqual([asked.text, asked.session, asked.source], ['hello bot', 'default', 't3']);
  const [g] = E.goals.keys();
  E.begin(g);
  E.end(g, { summary: 'hello person' });
  await a.over(turn);
  assert.equal(texts(turn), 'hello person');
  E.does = (q) => { if (q.op !== 'session_new') return {}; E.write('sessions.json', { items: [{ id: 'default' }, { id: 's2', name: q.name, created: S() }] }); return { session: 's2' }; };
  const b = desk(w);
  const other = await b.say('about something else');
  const second = await until(() => E.asked.filter((x) => x.op === 'goal')[1], 'the second message');
  assert.equal(second.session, 's2');
  E.begin([...E.goals.keys()][1]);
  E.end([...E.goals.keys()][1], { summary: 'fine' });
  await b.over(other);
  await sleep(50);
  assert.deepEqual([t3.sent, texts(other)], [[], 'fine']);
});

test('an approval is answered in T3; one answered elsewhere, or by the clock, closes its form', async (t) => {
  const { E, api, t3 } = await begin(t);
  E.does = (q) => { E.write(`goals/${E.now}/decision.json`, { id: q.id, decision: q.allow ? 'approve' : 'deny' }); return {}; };
  for (const [words, choice] of [['remove it', 'allow'], ['remove that', 'deny'], ['remove all', null]]) {
    const { turn_id: id } = await api.says(words);
    E.now = id;
    E.begin(id);
    const th = await t3.of(words);
    const turn = th.turns.find((x) => x.text === words);
    E.asks(id, { id: `p-${id}` });
    const form = await until(() => turn.form, 'the form');
    assert.match(form.message, /Sysop wants to run in t1[\s\S]*rm -r x[\s\S]*Risk: high \(it deletes\)/);
    if (choice) {
      th.answer({ choice });
      const d = await until(() => E.asked.find((x) => x.op === 'decide' && x.id === `p-${id}`), 'the decision');
      assert.deepEqual([d.allow, d.by], [choice === 'allow', 't3']);
    } else {
      E.write(`goals/${id}/decision.json`, { id: `p-${id}`, decision: 'deny' });
      await until(() => t3.sent.at(-1)[1] === 'Answered in SwarmBox', 'the form to close');
    }
    E.end(id, { summary: `over ${words}` });
    await th.over(turn);
    assert.equal(texts(turn), `over ${words}`);
  }
});

test('a routine is in the thread when it has something to say, and not when it is quiet', async (t) => {
  const { E, t3 } = await begin(t, (e) => e.write('automations.json', { items: [{ id: 'a1', kind: 'schedule', state: 'active', name: 'Look', prompt: 'look', every: 60 }] }));
  E.goal({ id: 'q1', state: 'done', source: 'schedule', automation: 'a1', automation_name: 'Look', run: 1, started: S(), ended: S(), quiet: true, summary: 'nothing' });
  E.goal({ id: 'n1', state: 'done', source: 'schedule', automation: 'a1', automation_name: 'Look', run: 2, started: S(), ended: S(), summary: 'The disk is full' });
  const th = await t3.of('Schedule: Look');
  await th.over();
  assert.match(th.reply, /The disk is full$/);
  await sleep(50);
  assert.equal(t3.sent.length, 1);
});

test('Stop and /clear in T3 are those of the bot', async (t) => {
  const w = await begin(t);
  const { E } = w;
  const a = desk(w);
  const turn = await a.say('work long');
  const [g] = await until(() => E.goals.size && [...E.goals.keys()], 'the turn');
  E.begin(g);
  await until(() => turn.state === 'running');
  await a.stop();
  const stop = await until(() => E.asked.find((x) => x.op === 'stop'), 'the stop');
  assert.deepEqual([stop.goal, stop.session], [g, 'default']);
  E.end(g, { state: 'stopped', summary: '' });
  await a.clear();
  await a.say('again');
  await until(() => E.asked.some((x) => x.op === 'goal' && x.text === 'again'), 'the message');
  assert.deepEqual(E.asked.map((x) => x.op), ['goal', 'stop', 'session_clear', 'goal']);
});

test('T3 hears of every agent in every thread; another agent chosen in a thread that is begun is put back, and gets no message', async (t) => {
  const dir = tempDir(t);
  const B = await world(t, null, dir, { definitions: [definition('sysop', 'Zelador'), definition('other', 'Outro', { service: 'sysop' })] });
  const { t3, bridge } = await serve(t, dir, { bots: B.sock, home: `${dir}/home`, direct: true });
  await until(() => bridge.models().length === 2, 'both');
  const { turn_id: id } = await B.api.says('try');
  await t3.of('try');
  const th = await until(() => [...t3.threads.values()].find((x) => x.model === 'bot-sysop' && x.turn), 'the thread of the first'); // one engine: the other has it too
  B.E.end(id, { summary: 'tried' });
  await th.over();
  const names = (o) => [o[0].currentValue, o[0].options.map((x) => x.name)];
  assert.deepEqual(names(th.options), ['bot-sysop', ['Zelador', 'Outro']]);
  assert.deepEqual(names((await th.call('session/set_config_option', { sessionId: th.session, configId: 'model', value: 'bot-other' })).configOptions), ['bot-sysop', ['Zelador', 'Outro']]);
  const lost = await th.say('for the other');
  await th.over(lost);
  assert.match(texts(lost), /Not sent: this conversation is with Zelador\. To talk to Outro, begin a new thread/);
  assert.equal(B.E.goals.size, 1);
  const nothing = { runs: null, mode: null, effort: null };
  await until(() => t3.chosen?.length === 1, 'the choice put back');
  t3.picks(th.id, 'bot-other');
  await until(() => t3.chosen.length === 2, 'the choice put back at once');
  assert.deepEqual(t3.chosen, [[th.id, 'bot-sysop', nothing], [th.id, 'bot-sysop', nothing]]);
  const next = await th.say('and now');
  await until(() => [...B.E.goals.keys()].length === 2 && B.E.end([...B.E.goals.keys()][1], { summary: 'now' }) !== null, 'the second turn');
  await th.over(next);
  assert.match(texts(next), /^now/);
  assert.equal(bridge.tellModels(), true);
  await until(() => th.stray?.sessionUpdate === 'config_option_update', 'the list again');
  for (const x of t3.threads.values()) await x.leave();
  await until(() => !bridge.tellModels(), 'nobody to tell');
});

test('every bot is an agent of T3 under its own name; one that fails says why', async (t) => {
  const dir = tempDir(t);
  const B = await world(t, null, dir, { definitions: [definition('sysop', 'Zelador')] });
  const { t3, bridge } = await serve(t, dir, { bots: B.sock, home: `${dir}/home`, direct: true });
  assert.deepEqual(bridge.models(), [{ id: 'bot-sysop', name: 'Zelador' }]);
  const { turn_id: id } = await B.api.says('try');
  B.E.begin(id);
  const th = await t3.of('try');
  assert.equal(th.title, 'Zelador');
  B.E.end(id, { state: 'failed', summary: '', error: 'no login', error_code: 'login' });
  await th.over();
  assert.match(th.reply, /It failed/);
});
});
