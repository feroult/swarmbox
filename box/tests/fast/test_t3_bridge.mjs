// The rules of the bridge of T3 Code (container/t3/bridge.mjs, acp.mjs) between conversations written here and a T3 that behaves as the real one: what
// happens when both sides do something at the same moment. With real sessions and bots it is in test_t3_box.mjs, test_t3_fall.mjs and test_t3_bots.mjs.
import { EventEmitter } from 'node:events';
import fs from 'node:fs';
import { describe, test } from 'node:test';
import { message, step } from '../../container/t3/shape.mjs';
import { assert, serve, sleep, tempDir, texts, tools, until } from '../support/t3/kit.mjs';

const refusal = (code) => Object.assign(new Error(`it is ${code}`), { code });
const allow = (id) => ({ id, kind: 'permission', title: `May I? ${id}`, options: [{ id: 'y', label: 'Allow' }, { id: 'n', label: 'Deny' }] });

/** A conversation as talks have it, moved by the test. `did`: what the bridge asked of it. */
class Talk {
  constructor(side, key, more) { Object.assign(this, { side, key, title: key, folder: '/work', model: 'm1', gone: false, away: false, note: null, all: [], open: [], did: [], refuses: [], watched: [], count: 0, ...more }); }

  add(words, { reply = `re: ${words}`, over = true, mine = false, person = false } = {}) {
    const n = (this.count += 1); // never one of before, not even after a clear
    const x = { id: `${this.key}-${n}`, at: n, words, mine, person, ready: true, over, stop: 'end_turn', reply, steps: [], updates: () => [...(x.reply ? [message(`${x.id}-r`, x.reply)] : []), ...x.steps] };
    this.all.push(x);
    return this.now(x);
  }

  now(x) { this.side.emit('change', this); return x; }
  says(x, reply, over = false) { Object.assign(x, { reply, over }); this.now(); }
  wants(...asks) { this.open = asks; this.now(); }

  exchanges() { return this.all; }
  asks() { return this.open; }
  named(name) { return this.all.find((x) => x.id === name) || null; }
  watch(by) { this.watched.push(by); }
  async say(words) { const err = this.refuses.shift(); if (err) throw err; this.did.push(['say', words]); return this.add(words, { mine: true, over: !words.startsWith('long') }).id; }
  async stop(x) { this.did.push(['stop', x && x.id]); if (x) x.over = true; this.now(); }
  async clear() { this.did.push(['clear']); this.all = []; }
  async back() { this.did.push(['back']); this.away = false; }
  async answer(ask, given) { const err = this.refuses.shift(); if (err) throw err; this.did.push(['answer', ask.id, given]); this.open = this.open.filter((a) => a !== ask); this.now(); }
  get settled() { return Boolean(this.asleep) && !this.interrupted; }
  get rests() { return !this.asleep && !this.open.length && this.all.every((x) => x.over); }
  async park() { const err = this.refuses.shift(); if (err) throw err; this.did.push(['park']); this.asleep = true; this.now(); }
  async wake() { this.did.push(['wake']); this.asleep = false; this.now(); }
  get said() { return this.did.filter(([what]) => what === 'say').map(([, words]) => words); }
}

class Side extends EventEmitter {
  talks = [];
  models() { return [{ id: 'm1', name: 'One', modes: this.modes }, { id: 'm2', name: 'Two' }]; }
  start() { for (const t of this.talks) this.emit('change', t); }
  stop() { this.removeAllListeners(); }
  talk(key, more) { const t = new Talk(this, key, more); this.talks.push(t); return t; }
  async open({ model, text, folder, made, crowd, picks }) {
    this.asked = { folder, made };
    this.mode = picks.mode;
    const where = this.others ? await crowd(this.others) : 'same';
    if (!where) return null;
    this.asked.where = where;
    const talk = this.ready || this.talk(`new-${this.talks.length}`, { model, folder, ...(this.place ? { place: this.place, folder: this.place.folder } : {}) });
    return { talk, name: await talk.say(text) };
  }
}

async function world(t, before = () => {}, times = {}) {
  const side = new Side();
  before(side);
  const W = await serve(t, tempDir(t, 'sbr-'), { side, times: { rest: 3000, retry: 5, steer: 300, ...times } });
  /** A conversation that has its thread. */
  const begun = async (key = 'a', more = {}) => { const talk = side.talk(key, more); talk.add(`begin ${key}`); const th = await W.t3.of(`begin ${key}`); await th.over(); return { talk, th }; };
  return { side, W, t3: W.t3, begun, begin: (more) => W.t3.thread({ model: 'm1', cwd: '/work', ...more }) };
}

describe('bridge', { concurrency: 20 }, () => { // all in this process, each in its own world: they wait more than they work
test('a conversation from before says once how much there was', async (t) => {
  const w = await world(t, (side) => { const a = side.talk('a'); for (const x of ['one', 'two', 'three']) a.add(x); });
  const th = await w.t3.of('three');
  await th.over();
  assert.match(th.reply, /What was said before \(2\)/);
  await th.over(await th.say('four'));
  assert.deepEqual([th.turns.map((x) => x.text), th.reply], [['three', 'four'], 're: four']);
});

test('all that was written while the bridge was away reaches T3, in order', async (t) => {
  const { W, begun } = await world(t);
  const { talk, th } = await begun();
  await W.again(async () => { talk.add('away 1'); talk.add('away 2'); await until(() => !th.proc, 'the end of its agent'); });
  await until(() => th.turns.length === 3 && th.turn.over, 'both');
  assert.deepEqual(th.turns.map((x) => [x.text, texts(x)]), [['begin a', 're: begin a'], ['away 1', 're: away 1'], ['away 2', 're: away 2']]);
  assert.deepEqual(W.lines.filter((l) => l.startsWith('to T3:')), []);
});

test('a thread begun in T3 on a conversation that has a past does not get that past', async (t) => {
  const { side, t3, begin } = await world(t);
  side.ready = new Talk({ emit() {} }, 'old');
  for (const x of ['old 1', 'old 2']) side.ready.add(x);
  side.ready.side = side;
  const th = begin();
  await th.over(await th.say('new words'));
  side.ready.add('from elsewhere');
  await until(() => th.turns.length === 2 && th.turn.over, 'the next');
  assert.deepEqual([th.turns.map((x) => x.text), t3.sent.map(([, words]) => words)], [['new words', 'from elsewhere'], ['from elsewhere']]);
});

test('what a person writes in T3 while a message from elsewhere is on its way there is not lost', async (t) => {
  const { t3, begun } = await world(t);
  const { talk, th } = await begun();
  let go;
  t3.held = new Promise((ok) => { go = ok; });
  talk.add('from elsewhere');
  await th.over(await th.say('from T3'));
  assert.deepEqual([talk.said, th.reply], [['from T3'], 're: from T3']);
  go();
  await until(() => th.turn.text === 'from elsewhere' && th.turn.over, 'the other');
  assert.equal(th.reply, 're: from elsewhere');
  assert.deepEqual(talk.said, ['from T3']);
});

test('while T3 is down a message is tried again and the log says it once; the same words typed in T3 after that are a person\'s', async (t) => {
  const { W, t3, begun } = await world(t);
  const { talk, th } = await begun();
  t3.down = true;
  let tries = 0;
  const { up } = t3;
  t3.up = () => { tries += 1; up.call(t3); };
  talk.add('again');
  await until(() => tries > 3, 'some tries');
  t3.down = false;
  await until(() => th.turns.length === 2 && th.turn.over, 'the message');
  assert.equal(W.lines.filter((l) => /T3 Code is not running/.test(l)).length, 1);
  await th.over(await th.say('again'));
  assert.deepEqual(talk.said, ['again']);
});

test('the rest of an answer that was cut is given when T3 takes it, however long it was down', async (t) => {
  const { W, t3, begun } = await world(t, undefined, { rest: 60 });
  const { talk, th } = await begun();
  const turn = await th.say('long one');
  const x = talk.all.at(-1);
  await until(() => texts(turn), 'its first words');
  t3.down = true;
  await th.leave();
  talk.says(x, 're: long one, and the end', true);
  await until(() => W.lines.some((l) => /T3 Code is not running/.test(l)), 'a try');
  t3.down = false;
  await until(() => th.turns.length === 3 && th.turn.over, 'the rest');
  assert.match(th.reply, /and the end/);
  assert.deepEqual(talk.said, ['long one']);
});

test('messages from elsewhere that are on their way to two threads each find theirs', async (t) => {
  const { t3, begun } = await world(t);
  const all = [await begun('a'), await begun('b')];
  let go;
  t3.held = new Promise((ok) => { go = ok; });
  for (const { talk } of all) talk.add(`more ${talk.key}`);
  go();
  await until(() => all.every(({ th }) => th.turns.length === 2 && th.turn.over), 'both');
  assert.deepEqual(all.map(({ talk, th }) => [th.reply, talk.said]), [['re: more a', []], ['re: more b', []]]);
});

test('a message T3 refuses is tried again, and the one on its way to another thread is not taken for a person\'s', async (t) => {
  const { t3, begun } = await world(t);
  const [a, b] = [await begun('a'), await begun('b')];
  const { send } = t3;
  let go;
  const held = new Promise((ok) => { go = ok; });
  let refused = 0;
  t3.send = async (id, words) => {
    if (words === 'more a' && !refused) { refused += 1; throw new Error('not now'); }
    if (words === 'more b') await held;
    return send.call(t3, id, words);
  };
  a.talk.add('more a');
  b.talk.add('more b');
  await until(() => a.th.turns.length === 2 && a.th.turn.over, 'the second try');
  go();
  await until(() => b.th.turns.length === 2 && b.th.turn.over, 'the other');
  assert.deepEqual([refused, a.talk.said, b.talk.said, b.th.reply], [1, [], [], 're: more b']);
});

test('an answer that was cut and then cleared away has no rest', async (t) => {
  const { t3, begun } = await world(t, undefined, { rest: 60 });
  const { talk, th } = await begun();
  const turn = await th.say('long one');
  await until(() => texts(turn), 'its first words');
  await th.leave();
  talk.all = [];
  await sleep(100); // longer than the bridge waits before it gives a rest
  talk.add('new');
  await until(() => th.turn.text === 'new' && th.turn.over, 'the next message');
  assert.deepEqual(t3.sent.map(([, words]) => words), ['begin a', 'new']);
});

test('an agent chosen for a new thread is the one that begins; one nobody has changes nothing', async (t) => {
  const { W, side, begin } = await world(t);
  const th = begin({ model: 'm2' });
  await th.over(await th.say('hello'));
  assert.deepEqual([side.talks[0].model, th.options[0].currentValue], ['m2', 'm2']);
  const { configOptions: [o] } = await th.call('session/set_config_option', { sessionId: th.session, configId: 'model', value: 'm9' });
  assert.equal(o.currentValue, 'm2');
  assert.equal(W.bridge.tellModels(), true, 'one thread is enough to tell');
});

test('a form is answered by the words of a choice, by other words, or with nothing', async (t) => {
  const { begun } = await world(t);
  const { talk, th } = await begun();
  const turn = await th.say('long work');
  for (const [content, given] of [[{ choice: ' allow ' }, { choice: 'y' }], [{ choice: 'n' }, { choice: 'n' }], [{ choice: 'not now' }, { choice: 'not now' }], [{}, null], [null, null]]) {
    const n = turn.forms.length;
    talk.wants(allow(`p${n}`));
    await until(() => turn.forms.length === n + 1, 'the form');
    th.answer(content);
    await until(() => talk.did.at(-1)[1] === `p${n}`, 'the answer');
    assert.deepEqual(talk.did.at(-1)[2], given, JSON.stringify(content));
  }
  talk.wants({ id: 'q', kind: 'question', title: 'Setup', questions: [{ id: 'name', text: 'Name?', options: [] }, { id: 'color', text: 'Color?', options: [{ label: 'Blue' }] }] });
  for (const [n, content] of [[6, { name: 'Ana' }], [7, { color: 'blue' }]]) { await until(() => turn.forms.length === n, 'the question'); th.answer(content); }
  await until(() => talk.did.at(-1)[1] === 'q', 'the answers');
  assert.deepEqual(talk.did.at(-1)[2], { name: 'Ana', color: 'Blue' });
});

test('an answer that was not taken is asked for again, unless somebody gave it already', async (t) => {
  const { begun } = await world(t);
  const { talk, th } = await begun();
  const turn = await th.say('long work');
  talk.refuses = [refusal('busy')];
  talk.wants(allow('p1'));
  await until(() => turn.form, 'the form');
  th.answer({ choice: 'y' });
  await until(() => turn.forms.length === 2, 'the form again');
  assert.match(texts(turn), /was not taken: it is busy/);
  talk.refuses = [refusal('already_answered')];
  th.answer({ choice: 'y' });
  await until(() => /answered already/.test(texts(turn)), 'the word about it');
  talk.says(talk.all.at(-1), 'at work', false); // the request is still there for a moment: it is not asked a third time
  await until(() => /at work/.test(texts(turn)), 'what it says meanwhile');
  talk.wants();
  talk.says(talk.all.at(-1), 'done', true);
  await th.over(turn);
  assert.equal(turn.forms.length, 2);
});

test('a message from elsewhere waits while a form is open, for each of them, and for none that T3 or its person let go', async (t) => {
  const { t3, begun } = await world(t);
  const { talk, th } = await begun();
  const turn = await th.say('long work');
  const x = talk.all.at(-1);
  talk.wants(allow('p1'), allow('p2'));
  await until(() => turn.forms.length === 2, 'both forms');
  talk.add('meanwhile');
  th.turn.form = turn.forms[0];
  th.answer({ choice: 'y' });
  await until(() => talk.open.length === 1, 'the first answer');
  await sleep(20);
  assert.equal(t3.sent.length, 1, 'T3 would take it as the answer of the other');
  th.turn.form = turn.forms[1];
  th.answer({ choice: 'y' });
  await until(() => t3.sent.length === 2, 'the message');
  talk.says(x, 'done', true);
  await until(() => th.turns.length === 3 && th.turn.over, 'its turn');

  for (const [n, away] of [[3, () => th.leave()], [5, () => th.call('session/cancel', { sessionId: th.session })]]) {
    const next = await th.say(`long ${n}`);
    talk.wants(allow(`p${n}`));
    await until(() => next.form, 'the form');
    await away();
    await until(() => next.over, 'the turn ended');
    talk.open = [];
    talk.says(talk.all.at(-1), 'done', true);
    talk.add(`after ${n}`);
    await until(() => t3.sent.at(-1)[1] === `after ${n}`, 'the message');
    await until(() => th.turn.text === `after ${n}` && th.turn.over, 'its turn');
  }
});

test('a session that is busy for a moment is asked again; another refusal is told at once', async (t) => {
  const { begun } = await world(t);
  const { talk, th } = await begun();
  talk.refuses = [refusal('busy')];
  const turn = await th.say('soon');
  await until(() => !talk.refuses.length, 'the first try');
  talk.now();
  await th.over(turn);
  assert.equal(texts(turn), 're: soon');
  talk.refuses = [refusal('archived')];
  const no = await th.say('never');
  await th.over(no);
  assert.deepEqual([no.over, /did not take it: it is archived/.test(texts(no)), talk.said], ['refusal', true, ['soon']]);
});

test('a conversation in its terminal is left there when the turn is stopped or the person says so', async (t) => {
  const { begun } = await world(t);
  const { talk, th } = await begun();
  talk.away = true;
  const turn = await th.say('one');
  await until(() => turn.form, 'the form');
  await th.stop();
  th.answer({ choice: 'Bring it here' });
  const next = await th.say('two');
  await until(() => next.form, 'the form');
  th.answer({ choice: 'Leave it there' });
  await th.over(next);
  await sleep(20);
  assert.deepEqual([next.forms.length, talk.said, talk.did.some(([what]) => what === 'back')], [1, [], false]);
});

test('a thread is in the worktree of its conversation, told between two turns', async (t) => {
  const { begun } = await world(t);
  const at = { folder: '/wt/one', branch: 'one', base: 'main' };
  const { talk, th } = await begun('a', { place: at });
  assert.deepEqual([th.born, th.cwd], [at, '/wt/one'], 'from its first turn');
  await until(() => th.place, 'the worktree');
  assert.deepEqual([th.place, th.cwd, th.session !== null], [at, '/wt/one', true]);
  const turn = await th.say('long work');
  const x = await until(() => talk.all.find((e) => e.words === 'long work'));
  talk.place = null;
  talk.now();
  await sleep(40);
  assert.deepEqual([turn.over, th.place], [null, at], 'not while it works');
  talk.says(x, 'done', true);
  await until(() => !th.place, 'its project');
  assert.deepEqual([th.cwd, th.sessions, talk.did.some(([what]) => what === 'stop' || what === 'clear')], ['/work', 1, false]);
});

/** What is chosen for a talk of this test, as its session has it. */
const MODES = ['ask', 'edits', 'plan', 'bypass'].map((role) => ({ id: role, name: role.toUpperCase(), role }));
const choosing = (picks) => ({
  modes: MODES,
  picks: { ...picks },
  given: [],
  async pick(k, v) { const err = this.refuses.shift(); if (err) throw err; this.given.push([k, v]); this.picks[k] = v; },
  takes(k) { return { runs: ['small', 'big'], mode: MODES.map((m) => m.id), effort: this.picks.runs === 'small' ? ['low'] : ['low', 'high'] }[k]; },
});
const shows = (W, th, k, v) => until(() => th[k] === v && !W.bridge.roomIn(th.id).keeping, `${k} ${v} in T3`);

test('a choice made on one side is that of the other; one the agent cannot have is put back, and one it has no time for waits', async (t) => {
  const { t3, W, begun } = await world(t);
  const { talk, th } = await begun('a', choosing({}));
  t3.picks(th.id, 'm1', { effort: 'high' });
  await until(() => talk.picks.effort === 'high');
  talk.picks.effort = 'low';
  talk.now();
  await shows(W, th, 'effort', 'low');
  t3.told({ id: th.id, title: 'a', naming: false, chosen: { model: 'm1', effort: 'high' }, sequence: 1 }); // told late
  for (const effort of ['max', null]) { t3.picks(th.id, 'm1', { effort }); await shows(W, th, 'effort', 'low'); }
  talk.refuses = [refusal('unsupported')];
  t3.picks(th.id, 'm1', { effort: 'high' });
  await shows(W, th, 'effort', 'low');
  t3.picks(th.id, 'm2', { effort: 'high' }); // of another agent: neither is taken
  await until(() => th.model === 'm1');
  await shows(W, th, 'effort', 'low');
  talk.refuses = [refusal('busy')];
  t3.picks(th.id, 'm1', { effort: 'high' });
  await sleep(20);
  assert.deepEqual([talk.picks.effort, th.effort], ['low', 'high']);
  talk.now(); // its turn is over
  await until(() => talk.picks.effort === 'high');
  assert.deepEqual([talk.given, W.bridge.roomIn(th.id).mem.picks], [[['effort', 'high'], ['effort', 'high']], { runs: null, mode: null, effort: 'high' }]);
});

test('the model, the mode and the effort go together: each side may change another one, and the effort is one the new model takes', async (t) => {
  const { t3, W, begun } = await world(t);
  const { talk, th } = await begun('a', choosing({ runs: 'small', mode: 'ask' }));
  await shows(W, th, 'runs', 'small');
  assert.deepEqual([th.access, th.plan, t3.chosen.length], ['approval-required', false, 1], 'said at once');
  talk.picks.mode = 'plan';
  t3.picks(th.id, 'm1', { runs: 'big', effort: 'high' });
  await until(() => talk.picks.effort === 'high');
  await shows(W, th, 'plan', true);
  assert.deepEqual([talk.given, talk.picks, [th.runs, th.effort]], [[['runs', 'big'], ['effort', 'high']], { runs: 'big', mode: 'plan', effort: 'high' }, ['big', 'high']]);
});

test('what is chosen with a message holds for it, also in a conversation that was put away', async (t) => {
  const { W, t3, begun } = await world(t);
  const { talk, th } = await begun('a', choosing({ runs: 'small', mode: 'bypass' }));
  await shows(W, th, 'runs', 'small');
  await talk.park();
  await until(() => th.settled);
  t3.picks(th.id, 'm1', { runs: 'big' });
  t3.lets(th.id, { plan: true });
  await sleep(20);
  assert.deepEqual([talk.given, th.runs], [[], 'big'], 'it waits');
  let at;
  const say = talk.say.bind(talk);
  talk.say = (words) => { at = { ...talk.picks }; return say(words); };
  await th.over(await th.say('with it'));
  assert.deepEqual(at, { runs: 'big', mode: 'plan' });
});

test('its mode is the Permissions and the Plan of T3, both ways; for one the agent does not have it gets the nearest that asks more, and the person hears it once', async (t) => {
  const { t3, W, begun } = await world(t);
  const { talk, th } = await begun('a', choosing({ mode: 'bypass' }));
  const is = (mode) => until(() => talk.picks.mode === mode && !W.bridge.roomIn(th.id).keeping, mode);
  for (const [way, mode] of [[{ access: 'approval-required' }, 'ask'], [{ plan: true }, 'plan'], [{ plan: false }, 'ask'], [{ access: 'full-access' }, 'bypass']]) { t3.lets(th.id, way); await is(mode); }
  talk.picks.mode = 'plan';
  talk.now();
  await shows(W, th, 'plan', true);
  assert.equal(th.access, 'full-access', 'what it may do after the plan');
  talk.picks.mode = 'ask';
  talk.now();
  await shows(W, th, 'access', 'approval-required');
  assert.equal(th.plan, false);
  for (let n = 0; n < 2; n += 1) {
    t3.lets(th.id, { access: 'auto' });
    await is('edits');
    await shows(W, th, 'access', 'auto-accept-edits');
  }
  await th.over(await th.say('one'));
  await th.over(await th.say('two'));
  assert.deepEqual(th.turns.slice(1).map(texts), ['_One has no “Auto” in SwarmBox: it works in “EDITS”._\nre: one', 're: two']);
});

test('a thread of before, when T3 knew no mode, shows the one its session has and changes nothing in it', async (t) => {
  const { W, begun } = await world(t);
  const { talk, th } = await begun('a', choosing({ mode: 'ask' }));
  await shows(W, th, 'access', 'approval-required');
  await W.again(() => { const file = `${W.bridge.file}`; const m = JSON.parse(fs.readFileSync(file, 'utf8')); delete m.rooms.a.ways; fs.writeFileSync(file, JSON.stringify(m)); th.access = 'full-access'; });
  W.t3.lets(th.id, {});
  await shows(W, th, 'access', 'approval-required');
  assert.deepEqual([talk.picks.mode, talk.given], ['ask', []]);
});

test('a thread that is made again shows the mode of its session, and T3 that begins it free frees nobody', async (t) => {
  const { t3, W, begun } = await world(t);
  const { talk, th } = await begun('a', choosing({ mode: 'ask' }));
  await shows(W, th, 'access', 'approval-required');
  let go;
  const { choose } = t3;
  t3.choose = async (...a) => { const n = await choose.apply(t3, a); await new Promise((ok) => { go = ok; }); return n; };
  talk.picks.effort = 'high';
  talk.now();
  await until(() => go);
  t3.choose = choose;
  t3.puts(th.id, 'deleted'); // while T3 is told of another choice
  go();
  talk.add('once more');
  const other = await t3.of('once more');
  await until(() => other.access === 'approval-required', 'its mode in T3');
  t3.threads.delete(other.id); // and nobody told
  talk.add('and again');
  const third = await t3.of('and again');
  await until(() => third.access === 'approval-required', 'its mode in T3 again');
  assert.deepEqual([talk.picks.mode, talk.given], ['ask', []]);
});

test('until the box says the mode of a session nothing is asked of it; then what a person chose meanwhile in a thread of before is', async (t) => {
  const { t3, W, begun } = await world(t);
  const { talk, th } = await begun('a', choosing({}));
  delete W.bridge.roomIn(th.id).mem.ways;
  talk.refuses = Array.from({ length: 20 }, () => refusal('unavailable'));
  t3.lets(th.id, { access: 'approval-required' });
  await sleep(30);
  assert.deepEqual([talk.given, talk.refuses.length, th.access], [[], 20, 'approval-required']);
  talk.refuses = [];
  talk.picks.mode = 'bypass';
  talk.now();
  await until(() => talk.picks.mode === 'ask', 'the choice');
  assert.equal(th.access, 'approval-required');
});

test('a new thread begins in the mode chosen for it in T3; that of the box when T3 has its usual one, and the one that asks when T3 does not say', async (t) => {
  const { side, t3, begin } = await world(t, (s) => { s.modes = MODES; }, { told: 20 });
  const first = async (more, before = () => {}) => { const th = begin(more); before(th); const turn = await th.over(await th.say('hello')); return [side.mode, texts(turn)]; };
  assert.deepEqual(await first({ access: 'approval-required' }), ['ask', 're: hello']);
  assert.deepEqual(await first({ plan: true }), ['plan', 're: hello']);
  assert.deepEqual(await first({}), [null, 're: hello']);
  assert.deepEqual(await first({ access: 'auto' }), ['edits', '_One has no “Auto” in SwarmBox: it works in “EDITS”._\nre: hello']);
  const { told } = t3;
  t3.told = () => {};
  const [mode] = await first({});
  t3.told = told;
  assert.equal(mode, 'ask');
});

test('T3 that does not take a choice is asked again with the next change, and the log says it once', async (t) => {
  const { t3, W, begun } = await world(t);
  const { talk, th } = await begun('a', choosing({ effort: 'low' }));
  await until(() => th.effort === 'low');
  const { choose } = t3;
  t3.choose = async () => { throw new Error('no such command'); };
  talk.picks.effort = 'high';
  talk.now();
  await sleep(10);
  talk.now();
  await sleep(10);
  assert.equal(W.lines.filter((l) => /a choice was not taken/.test(l)).length, 1);
  t3.choose = choose;
  talk.now();
  await until(() => th.effort === 'high');
});

test('T3 hears how full the memory is, what it costs and what is left running, each once', async (t) => {
  const { begun } = await world(t);
  const { talk, th } = await begun('a', { usage: { used: 10, size: 100 } });
  const two = await th.say('long work');
  await until(() => th.usage?.used === 10, 'the context');
  talk.usage = { used: 60, size: 100, cost: { amount: 0.2, currency: 'USD' } };
  talk.tasks = ['npm run dev'];
  const x = talk.all.at(-1);
  talk.now();
  talk.now();
  await until(() => th.usage.used === 60, 'more of it');
  talk.says(x, 'done', true);
  await th.over(two);
  await th.over(await th.say('and now'));
  assert.deepEqual([th.usage.cost, two.updates.filter((u) => u.sessionUpdate === 'usage_update').length], [{ amount: 0.2, currency: 'USD' }, 1]);
  assert.deepEqual(th.turns.map((y) => /running in the background: npm run dev/.test(texts(y))), [false, true, false]);
  talk.usage = { used: 5, size: 100 }; // between two turns
  talk.now();
  await until(() => th.usage.used === 5, 'after the turn');
});

test('T3 has the commands of all the agents, and says whose one is when not every agent has it', async (t) => {
  const { W, t3, side, begun } = await world(t);
  side.commands = () => [{ agent: 'm1', name: 'clear', about: 'x' }, { agent: 'm1', name: 'compact', about: 'Shorten it' }, { agent: 'm2', name: 'compact', about: '' }, { agent: 'm2', name: 'plan', about: '' }];
  await begun('a', {});
  side.emit('commands');
  await until(() => t3.commands, 'the commands');
  assert.deepEqual(t3.commands, [{ name: 'compact', description: 'Shorten it' }, { name: 'plan', description: 'Two' }]);
  assert.ok(W);
});

test('a name given on one side is that of the other, once', async (t) => {
  const { t3, begun } = await world(t);
  const given = [];
  const { talk, th } = await begun('a', { rename: async function rename(title, by) { given.push([title, by]); this.title = title; } });
  const was = (s) => until(() => th.title === s, `the name ${s} in T3`);
  t3.names(th.id, 'a');
  talk.title = 'from the box';
  talk.now();
  await was('from the box');
  t3.told({ id: th.id, title: 'a', naming: false, sequence: 1 }); // told late
  t3.names(th.id, ' from T3 ');
  await until(() => given.length === 1);
  t3.names(th.id, 'from T3', { naming: true });
  t3.names(th.id, 'found by T3');
  await until(() => given.length === 2);
  await sleep(20);
  assert.deepEqual([given, talk.title], [[['from T3', 'person'], ['found by T3', 'program']], 'found by T3']);
});

test('a name T3 found does not take the place of one a person gave in the box', async (t) => {
  const { t3, W, begun } = await world(t);
  const { talk, th } = await begun('a', { rename: async () => { throw refusal('named_by_a_person'); } });
  t3.names(th.id, 'a', { naming: true });
  t3.names(th.id, 'found by T3');
  await until(() => W.lines.some((l) => /a name was not taken/.test(l)));
  await th.over(await th.say('two'));
  talk.title = 'mine';
  talk.now();
  await until(() => th.title === 'mine');
});

test('a thread whose conversation is over leaves a worktree that is gone, and stays in one that is not', async (t) => {
  const { begun } = await world(t);
  const dirs = ['a', 'b'].map((k) => { const d = `${tempDir(t)}/${k}`; fs.mkdirSync(d); return d; });
  const [a, b] = await Promise.all(dirs.map((folder, i) => begun(`k${i}`, { place: { folder, branch: 'x', base: 'main' } })));
  await until(() => a.th.place && b.th.place);
  fs.rmdirSync(dirs[0]);
  for (const { talk } of [a, b]) { talk.gone = true; talk.now(); }
  await until(() => !a.th.place, 'the project of the first');
  await sleep(30);
  assert.equal(b.th.place.folder, dirs[1]);
});

test('a T3 that takes no folder is asked some times, the log says it once, and the thread goes on', async (t) => {
  const { t3, W, begun } = await world(t, () => {}, { retry: 1 });
  t3.refusesPlaces = true;
  const { th } = await begun('a', { place: { folder: '/wt/one', branch: 'one', base: 'main' } });
  await until(() => W.lines.some((l) => /does not take its folder: no such command/.test(l)), 'the line');
  await th.over(await th.say('two'));
  await sleep(40);
  assert.deepEqual([th.reply, W.lines.filter((l) => /its folder/.test(l)).length], ['re: two', 1]);
});

test('a thread T3 began in a worktree it made says the branch it is from, and is not moved', async (t) => {
  const { side, t3, begin } = await world(t);
  t3.makes = { '/wt/t3': { base: 'develop' } };
  side.place = { folder: '/wt/t3', branch: 't3/first', base: 'develop' };
  const th = begin({ cwd: '/wt/t3' });
  await th.over(await th.say('go'));
  await sleep(20);
  assert.deepEqual([side.asked, th.place], [{ folder: '/wt/t3', made: { base: 'develop' }, where: 'same' }, undefined]);
});

test('a worktree T3 began at a branch that is behind the repository: the person says where the agent begins', async (t) => {
  const { side, t3, begin } = await world(t);
  const ask = async (choice) => {
    t3.makes = { '/wt/t3': { base: 'main', newer: 'work', by: 2 } };
    const th = begin({ cwd: '/wt/t3' });
    const turn = await th.say('go');
    await until(() => turn.form, 'the form');
    assert.match(turn.form.message, /begins at main, and the repository is on work, with 2 commits/);
    th.answer(choice && { choice });
    return texts(await th.over(turn));
  };
  assert.deepEqual([await ask(null), side.talks.length], ['_Not sent._', 0]);
  assert.equal(await ask('At main'), 're: go');
  assert.deepEqual([side.asked.made, t3.bases], [{ base: 'main' }, undefined]);
  await ask('At work');
  assert.deepEqual([side.asked.made, t3.bases], [{ base: 'work', onto: 'work' }, [['/wt/t3', 'work']]]);
});

test('a thread moved in T3 is put back where its agent works; one whose folder is gone waits in its project', async (t) => {
  const { side, t3, begun } = await world(t);
  const at = { folder: '/wt/one', branch: 'one', base: 'main' };
  const [a, b] = [await begun('a', { place: at, folder: '/wt/one/part' }), await begun('b')];
  t3.moves(a.th.id, '/wt/two');
  await until(() => a.th.place.branch === 'one', 'back in its worktree');
  t3.moves(a.th.id, null);
  await until(() => a.th.place, 'back again');
  t3.moves(b.th.id, '/wt/two');
  await until(() => !b.th.place, 'back in the project');
  a.talk.place = null; // cleaned
  side.emit('places');
  await until(() => !a.th.place, 'its project');
  a.talk.place = at;
  a.talk.now();
  await until(() => a.th.place, 'made again');
});

test('a worktree that was removed and nobody told: its threads go to their project, also one whose conversation is over', async (t) => {
  const { side, begun } = await world(t, () => {}, { look: 25 });
  side.reopen = () => {};
  const dir = `${tempDir(t)}/wt`;
  fs.mkdirSync(dir);
  const place = { folder: dir, branch: 'x', base: 'main' };
  const [a, b] = [await begun('a', { place, folder: dir }), await begun('b', { place, folder: dir })];
  await until(() => a.th.place && b.th.place, 'both in the worktree');
  b.talk.gone = true;
  b.talk.now();
  await sleep(60);
  assert.equal(b.th.place.folder, dir);
  fs.rmdirSync(dir);
  a.talk.place = null;
  await until(() => !a.th.place, 'its project');
  await until(() => !b.th.place, 'the project of the one that is over');
});

test('a late word of a session that was closed does not close the one that is open again', async (t) => {
  const { side, begun } = await world(t);
  side.reopen = () => {};
  const { talk: old, th } = await begun('a');
  old.gone = true;
  old.now();
  await until(() => th.left === 'archived', 'the archive');
  const talk = side.talk('a');
  talk.add('again');
  await until(() => !th.left, 'the thread back');
  old.now(); // a timer of its last message
  await sleep(60);
  assert.equal(th.left || null, null);
  await th.over(await th.say('two'));
  assert.deepEqual([th.reply, talk.said], ['re: two', ['two']]);
});

test('where others work the person says where the new agent does; who gives up opens nothing', async (t) => {
  const { side, begin } = await world(t);
  side.others = [{ agent: 'm2' }, { agent: 'm2' }];
  const no = begin();
  const left = await no.say('go');
  await until(() => left.form, 'the form');
  assert.match(left.form.message, /^Two works in this folder already/);
  no.answer(null);
  await no.over(left);
  assert.deepEqual([texts(left), side.talks.length], ['_Not sent._', 0]);
  side.place = { folder: '/wt/own', branch: 'own', base: 'main' };
  const th = begin();
  const turn = await th.say('go');
  await until(() => turn.form, 'the form');
  th.answer({ choice: 'Its own worktree' });
  await th.over(turn);
  await until(() => th.place, 'its worktree');
  assert.deepEqual([side.asked.where, th.place.branch], ['own', 'own']);
});

test('a stop is of the turn that runs; T3 that goes down closes its sessions too, and stops nobody', async (t) => {
  const { begun } = await world(t);
  const { talk, th } = await begun();
  await th.say('long one');
  await until(() => talk.said.length === 1, 'the message');
  await th.stop();
  await th.over(await th.say('next'));
  assert.deepEqual(talk.did, [['say', 'long one'], ['stop', 'a-2'], ['say', 'next']]);
  await th.say('long two');
  await until(() => talk.said.length === 3, 'the message');
  await th.stop();
  await th.leave();
  await sleep(450); // as long as the bridge waits to know which of the two it was
  assert.equal(talk.did.filter(([what]) => what === 'stop').length, 1);
});

test('T3 that comes back to a thread goes on in it: only its own /clear forgets', async (t) => {
  const { begun } = await world(t);
  const { talk, th } = await begun();
  await th.over(await th.say('one'));
  await th.leave();
  await th.over(await th.say('two'));
  assert.deepEqual(talk.did, [['say', 'one'], ['say', 'two']]);
  await until(() => talk.watched.length === 6, 'the end of each turn');
  assert.equal(talk.watched.reduce((a, b) => a + b), 0, 'nobody looks any more');
  await th.clear();
  await th.over(await th.say('three'));
  assert.deepEqual(talk.did.slice(2), [['clear'], ['say', 'three']]);
});

test('who goes back to an earlier message in T3 goes on with what was said before it, and a message of the box that comes then is still of the box', async (t) => {
  const { begun } = await world(t);
  const { talk, th } = await begun('a', { async rename(title) { this.title = title; } });
  for (const words of ['one', 'two']) await th.over(await th.say(words));
  await th.rewind([['user', 'begin a'], ['assistant', 're: begin a']]);
  await th.over(await th.say('another one'));
  assert.deepEqual(talk.did.slice(2), [['clear'], ['say', 'another one\n\n[what was said before, in this conversation]\nPerson: begin a\n\nAgent: re: begin a']]);
  assert.equal(talk.title, 'a');
  await th.rewind([['user', 'begin a']]);
  talk.add('from the box');
  await until(() => th.turn.text === 'from the box' && th.turn.over, 'its turn');
  assert.deepEqual([talk.did.length, th.reply], [4, 're: from the box']);
});

test('a turn that others joined ends when all of them end, and each says only what is new', async (t) => {
  const { begun } = await world(t);
  const { talk, th } = await begun();
  const turns = [await th.say('long 1')];
  const first = talk.all.at(-1);
  await until(() => texts(turns[0]), 'its words');
  first.steps = [step('s1', { action: { name: 'run', args: { command: 'make' } } })];
  for (const n of [2, 3]) {
    talk.says(first, `${first.reply} +${n}`);
    await until(() => texts(turns.at(-1)).endsWith(`+${n}`), 'the words so far');
    turns.push(await th.say(`message ${n}`, { steer: true }));
    await until(() => new RegExp(`re: message ${n}`).test(texts(turns.at(-1))), 'its answer');
  }
  assert.equal(turns[2].over, null, 'the first one still writes');
  first.steps = [step('s1', { action: { name: 'run', args: { command: 'make' } }, outcome: 'ok' })];
  talk.says(first, `${first.reply} the end`, true);
  await th.over(turns[2]);
  assert.deepEqual([texts(turns[0]), texts(turns[1]).includes('long 1'), /^ the end$/m.test(texts(turns[2]))], ['re: long 1 +2', false, true]);
  assert.deepEqual(tools(turns[2]).map((r) => r.status), ['completed']);
  const ids = turns.map((x) => [...x.rows.keys()].filter((k) => k.startsWith('a-2-r')));
  assert.deepEqual([ids[0], new Set(ids.flat()).size], [['a-2-r'], 3], 'each part is a message of its own');
});

test('an answer that was written again is given again whole', async (t) => {
  const { begun } = await world(t);
  const { talk, th } = await begun();
  const turn = await th.say('long 1');
  const first = talk.all.at(-1);
  await until(() => texts(turn), 'its words');
  const next = await th.say('and this', { steer: true });
  talk.says(first, 'Other words from the beginning', true);
  await th.over(next);
  assert.match(texts(next), /^Other words from the beginning$/m);
});

test('a thread archived in T3 parks its session; a message of the box brings the same thread back, once', async (t) => {
  const { W, t3, begun } = await world(t);
  const { talk, th } = await begun();
  t3.puts(th.id, 'archived');
  await until(() => talk.asleep, 'the park');
  await sleep(40);
  assert.deepEqual([talk.did, th.left], [[['park']], 'archived']);
  await W.again(async () => { talk.asleep = false; talk.add('from the box'); await until(() => !th.proc, 'the end of its agent'); });
  await until(() => th.turns.length === 2 && th.turn.over, 'the message');
  assert.deepEqual([th.left, th.reply, t3.sent.map(([, words]) => words), talk.asleep], [null, 're: from the box', ['begin a', 'from the box'], false]);
});

test('an agent that works ends its turn before it is parked, and one that waits for an answer is asked first', async (t) => {
  const { t3, begun } = await world(t);
  const { talk, th } = await begun();
  await th.say('long one');
  const x = talk.all.at(-1);
  await until(() => texts(th.turn), 'its first words');
  talk.wants(allow('p1'));
  t3.puts(th.id, 'archived');
  await sleep(450); // T3 stopped its agent, and the bridge knows that it was no person
  assert.deepEqual(talk.did, [['say', 'long one']]);
  talk.wants();
  await sleep(20);
  assert.equal(talk.asleep, undefined);
  talk.says(x, 're: long one, and the end', true);
  await until(() => talk.asleep, 'the park');
  // back in the list it is at work again, with the rest of the answer
  t3.puts(th.id, null);
  await until(() => /and the end/.test(th.reply) && th.turn.over, 'the rest', 8000);
  assert.deepEqual([talk.did.slice(1), talk.asleep], [[['park'], ['wake']], false]);
  await th.over(await th.say('go on'));
  assert.deepEqual([talk.did.slice(1), th.reply, th.left], [[['park'], ['wake'], ['say', 'go on']], 're: go on', null]);
});

test('a park that is refused is tried again; a thread back in the list before it parks nobody', async (t) => {
  const { t3, begun } = await world(t);
  const [a, b] = [await begun('a'), await begun('b')];
  a.talk.refuses.push(refusal('busy'));
  t3.puts(a.th.id, 'archived');
  await until(() => a.talk.asleep, 'the park');
  assert.equal(a.talk.refuses.length, 0);
  await b.th.say('long one');
  t3.puts(b.th.id, 'archived');
  t3.puts(b.th.id, null);
  b.talk.says(b.talk.all.at(-1), 'done', true);
  await sleep(40);
  assert.equal(b.talk.asleep, undefined);
});

test('a thread deleted in T3 parks its session and stays away; what is written in the box later begins another', async (t) => {
  const { t3, begun } = await world(t);
  const { talk, th } = await begun();
  t3.puts(th.id, 'deleted');
  await until(() => talk.asleep, 'the park');
  await talk.wake();
  await sleep(100);
  assert.equal(t3.threads.size, 0);
  talk.add('later');
  const other = await t3.of('later');
  await other.over();
  assert.deepEqual([other.turns.length, other.reply], [1, 're: later']);
});

test('a worktree that may go with its deleted thread has its work looked at, and T3 that asks for a text of its own opens no session', async (t) => {
  const { side, t3, W, begun, begin } = await world(t);
  const place = { folder: '/wt', branch: 'sb/x', base: 'main' };
  const [a, b] = [await begun('a', { place }), await begun('b')];
  for (const { th } of [a, b]) t3.puts(th.id, 'deleted');
  const c = await begun('c', { place: { ...place, folder: '/wt2' } });
  c.talk.side = Object.assign(side, { reopen() {}, owns: () => true }); // a closed session of it may be opened again
  await until(() => W.bridge.roomIn(c.th.id).mem.place, 'its place');
  c.talk.gone = true;
  c.talk.now();
  await until(() => c.th.left === 'archived', 'the archive');
  t3.puts(c.th.id, 'deleted');
  assert.deepEqual(t3.rescued, [[a.th.id, '/wt'], [c.th.id, '/wt2']]);
  const th = begin();
  th.id = ''; // as T3 starts an agent for itself
  t3.wrap = (text) => text;
  await th.over(await th.say('You generate concise git branch names.\n\nUser message:\nfix the door'));
  assert.equal(th.reply, '{"branch":"fix-the-door"}');
  assert.equal((await th.over(await th.say('Generate a title'))).over, 'refusal');
  assert.equal(side.talks.length, 3);
});

test('settled is one thing on both sides, whoever does it and whoever takes it back; one that was only interrupted is not', async (t) => {
  const { side, W, t3, begun } = await world(t);
  const { talk, th } = await begun();
  const puts = (asleep) => { talk.asleep = asleep; talk.now(); };
  puts(true);
  await until(() => th.settled, 'settled by the box');
  puts(false);
  await until(() => !th.settled, 'back by the box');
  t3.rests(th.id, true);
  await until(() => talk.asleep, 'settled by T3');
  t3.rests(th.id, false);
  await until(() => !talk.asleep, 'back by T3');
  await W.again(async () => { talk.asleep = true; await until(() => !th.proc, 'the end of its agent'); }); // while nobody looked
  await until(() => th.settled, 'settled before the bridge was there');
  await th.over(await th.say('go on'));
  assert.deepEqual([talk.asleep, th.settled, th.left, th.reply], [false, false, undefined, 're: go on']);
  talk.did = [];
  talk.interrupted = true;
  puts(true);
  const old = side.talk('old', { asleep: true });
  old.now();
  await sleep(40);
  assert.deepEqual([th.settled, talk.did, t3.threads.size], [false, [], 1]);
});

test('one that works elsewhere is parked when it rests, and one T3 has at work is settled there after its turn', async (t) => {
  const { t3, begun } = await world(t);
  const [a, b] = [await begun('a'), await begun('b')];
  a.talk.open = [allow('p')]; // in a terminal, say: T3 has no turn
  t3.rests(a.th.id, true);
  await sleep(20);
  assert.equal(a.talk.asleep, undefined);
  a.talk.wants();
  await until(() => a.talk.asleep, 'the park');
  const x = await b.th.say('long one');
  b.talk.asleep = true;
  b.talk.now();
  await sleep(20);
  assert.equal(b.th.settled, false);
  b.talk.says(b.talk.all.at(-1), 'done', true);
  await b.th.over(x);
  await until(() => b.th.settled, 'settled after it');
});

test('a thread a bridge of before archived for a parked session is in the list again, settled', async (t) => {
  const { W, t3, begun } = await world(t);
  const { talk, th } = await begun();
  await W.again(() => {
    const file = W.bridge.file;
    const m = JSON.parse(fs.readFileSync(file, 'utf8'));
    Object.assign(m.rooms.a, { out: 'parked', slept: true });
    fs.writeFileSync(file, JSON.stringify(m));
    th.left = 'archived';
    talk.asleep = true;
  });
  await until(() => th.settled, 'settled');
  assert.deepEqual([th.left, t3.threads.size, talk.did], [null, 1, []]);
});

test('a thread whose conversation nobody has any more says that a new agent begins, and a new thread does not', async (t) => {
  const { side, begun, begin } = await world(t);
  const { talk, th } = await begun();
  talk.gone = true;
  talk.now();
  const turn = await th.over(await th.say('do you remember?'));
  assert.match(texts(turn), /is over in SwarmBox and cannot go on\. A new agent begins here[^]*re: do you remember\?/);
  assert.equal(side.talks.length, 2);
  assert.equal(texts(await (async () => { const n = begin(); return n.over(await n.say('fresh')); })()), 're: fresh');
});

test('a thread that was archived before the bridge knew of it parks nobody, and a message brings it back', async (t) => {
  const { W, t3, begun } = await world(t);
  const { talk, th } = await begun();
  th.left = 'archived';
  await W.again();
  await sleep(40);
  assert.equal(talk.asleep, undefined);
  talk.add('hello');
  await until(() => th.turns.length === 2 && th.turn.over, 'the message');
  assert.deepEqual([th.left, W.lines.filter((l) => /does not take/.test(l))], [null, []]);
});

test('what a person wrote is of a person in T3; what a program wrote, and the words of the bridge itself, are not', async (t) => {
  const { t3, side, begun } = await world(t, undefined, { rest: 40 });
  const { talk, th } = await begun();
  assert.deepEqual(t3.persons, []);
  talk.add('typed', { person: true });
  await until(() => th.turns.length === 2 && th.turn.over, 'the message');
  side.talk('b').add('typed first', { person: true });
  await (await t3.of('typed first')).over();
  const x = talk.add('cut', { person: true, over: false });
  await until(() => texts(th.turn) === 're: cut', 'its first words');
  await th.leave();
  talk.says(x, 're: cut, and the end', true);
  await until(() => /the rest of that answer/.test(th.turn.text) && th.turn.over, 'the rest');
  assert.deepEqual(t3.persons, ['typed', 'typed first', 'cut']);
});

test('T3 asks only what ACP has', async (t) => {
  const { begun } = await world(t);
  const { th } = await begun();
  assert.deepEqual(await th.call('session/list', {}), { sessions: [] });
  for (const method of ['end', 'constructor', 'session/else']) await assert.rejects(th.call(method, {}), /Method not found/, method);
});
});
