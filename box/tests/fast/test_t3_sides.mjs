// The sessions of the box and the threads of the bots as the bridge of T3 Code sees them (container/t3/box.mjs, bots.mjs): what each word of the two APIs
// changes in a conversation, and what is asked of them. The APIs are written here; with the real ones it is in test_t3_box.mjs and test_t3_bots.mjs.
import { test } from 'node:test';
import { BotsSide } from '../../container/t3/bots.mjs';
import { BoxSide } from '../../container/t3/box.mjs';
import { assert, fs, tempDir } from '../support/t3/kit.mjs';

const AT = '2026-12-29T12:00:00.000Z';
const tick = () => new Promise((ok) => { setImmediate(ok); });

/** The API of a side: it answers `gives[address]`, and keeps what it was asked and told. */
function api(side, gives) {
  const w = { side, gives, asked: [], told: [], models: 0 };
  side.api = {
    async get(where) { w.asked.push(where); if (!w.gives[where]) throw new Error(`nothing at ${where}`); return structuredClone(w.gives[where]); },
    async ask(where, body) { w.asked.push([where, body]); return w.gives[where] || {}; },
    say(o) { w.told.push([o.op, o.id]); w.said = o; },
    listen(on) { w.on = on; }, close() {},
  };
  side.on('models', () => { w.models += 1; });
  side.start();
  w.up = async () => { w.on.up(); for (let i = 0; i < 12; i++) await tick(); };
  w.take = () => w.told.splice(0);
  return w;
}
const lines = (x) => x.updates().map(({ update: u }) => (u.toolCallId ? `${u.title} (${u.status})` : `${u.sessionUpdate.slice(6)}: ${u.content[0].text}`));

// ---- the sessions of the box

const row = (id, more = {}) => ({ id, agent: 'claude', listed: true, view: 'chat', state: 'idle', title: id, folder: { root: 'home', path: 'work' }, revision: 1, changed_at: AT, ...more });
const agent = (id, more = {}) => ({ id, name: id.toUpperCase(), installed: true, views: ['chat', 'terminal'], ...more });
async function box(rows = [row('s1')], more = {}) {
  const w = api(new BoxSide({ socketPath: 'x', name: 't3', home: '/home/me' }), { '/v1': { agents: [agent('claude')], journal: { head: 'j:1' } }, '/v1/sessions': { sessions: rows, next: null }, ...more });
  await w.up();
  w.changed = (r) => w.on.told({ id: 'events', op: 'events', events: [{ data: {} }, { data: { session: r } }] });
  w.conversation = (id, o) => w.on.told({ id, op: 'conversation', conversation: { cursor: 'c:1', live: { turn: null }, asks: [], queue: [], items: [], ...o } });
  w.changes = (id, ...changes) => w.on.told({ id, op: 'changes', changes: changes.map((c, i) => ({ n: 2 + i, ...c })) });
  w.talk = (id = 's1') => w.side.talks.get(id);
  return w;
}
const user = (id, more = {}) => ({ id, message_id: `m-${id}`, type: 'user', at: AT, text: `say ${id}`, by: null, ...more });
const text = (id, t) => ({ id, type: 'text', text: t });

test('only agents that are there and have a chat can begin a thread, and all the sessions are read, page after page', async () => {
  const w = await box([row('s1')], { '/v1': { agents: [agent('claude'), agent('gone', { installed: false }), agent('shell', { views: ['terminal'] })], journal: { head: 'j:1' } }, '/v1/sessions': { sessions: [row('s1')], next: 'p2' }, '/v1/sessions?page=p2': { sessions: [row('s2')], next: null } });
  assert.deepEqual([w.side.models(), [...w.side.talks.keys()]], [[{ id: 'claude', name: 'CLAUDE', runs: [], modes: [], efforts: [] }], ['s1', 's2']]);
});

test('a new session is apart from the agents of its folder as the box is told, and a worktree T3 made is given to the box first', async () => {
  const here = [{ agent: 'claude' }, { agent: null }];
  const check = (o) => ({ '/v1/repositories/check?path=%2Fhome%2Fme%2Fwork': { group: 'repositories', view: 'check', state: { repository: { root: '/home/me/work' }, here, when: 'ask', ...o } } });
  const opened = async (gives, more = {}) => {
    const w = await box([], { ...gives, '/v1/sessions': { sessions: [], next: null, session: row('n'), message_id: 'm' } });
    const seen = [];
    const r = await w.side.open({ model: 'claude', folder: '/home/me/work', text: 'x', images: [], crowd: (a) => { seen.push(a); return 'own'; }, ...more });
    const [, body] = w.asked.findLast((a) => a[0] === '/v1/sessions') || [];
    return { r, seen, worktree: body && body.worktree, acts: w.asked.filter((a) => /actions$/.test(a[0])).map(([where, b]) => [where, b.action, b.target, b.args]) };
  };
  const own = { base: null };
  assert.equal((await box([], { '/v1/worktrees/place': { group: 'worktrees', view: 'place', state: { root: '/data/worktrees' } } })).side.worktrees, '/data/worktrees');
  const asked = await opened(check({}));
  assert.deepEqual([asked.seen, asked.worktree], [[[here[0]]], own]);
  for (const [o, worktree] of [[{ when: 'auto' }, own], [{ when: 'off' }, null], [{ here: [here[1]] }, null], [{ repository: null }, null]]) {
    const x = await opened(check(o));
    assert.deepEqual([x.seen, x.worktree], [[], worktree], JSON.stringify(o));
  }
  assert.equal((await opened(check({}), { crowd: () => null })).r, null);
  const made = await opened({}, { made: { base: 'develop' } });
  assert.deepEqual([made.acts, made.worktree, made.seen], [[['/v1/worktrees/actions', 'adopt', '/home/me/work', { base: 'develop' }]], null, []]);
  const onto = { base: 'main', onto: 'main' };
  assert.deepEqual((await opened({}, { made: onto })).acts[0].at(-1), onto);
});

test('a session whose worktree is cleaned away is in none until it is made again, and folders that change are told', async (t) => {
  const at = tempDir(t);
  const w = await box([row('s1', { folder: { root: 'box', path: at.slice(1) }, worktree: { id: 'wt_1', branch: 'b', base: 'main' } })]);
  const talk = w.side.talks.get('s1');
  assert.deepEqual(talk.place, { folder: at, branch: 'b', base: 'main' });
  let n = 0;
  w.side.on('places', () => { n += 1; });
  for (const group of ['worktrees', 'storage', 'usage']) w.side.told({ id: 'events', events: [{ type: 'group.changed', data: { group } }] });
  fs.rmdirSync(at);
  assert.deepEqual([talk.place, n], [null, 2]);
});

test('what an agent takes is learned from its conversations, for those that begin; a choice it does not take is given up', async (t) => {
  const w = await box();
  const heard = [];
  for (const what of ['learned', 'models', 'commands']) w.side.on(what, () => heard.push(what));
  const live = (o) => ({ turn: null, mode: null, model: null, effort: null, efforts: [], models: [], commands: [], ...o });
  const of = () => w.side.models()[0];
  w.conversation('s1', { live: live({}) });
  assert.deepEqual([w.talk().picks, of().efforts, of().runs, heard], [{ runs: null, mode: null, effort: null }, [], [], []]);
  const says = live({ model: 'a', efforts: ['low', 'high'], models: [{ id: 'a', name: 'A', efforts: ['low', 'high'] }, { id: 'b', name: 'B', efforts: ['low', 'high', 'max'] }], commands: [{ name: 'init', about: null }] });
  w.conversation('s1', { live: says });
  w.changes('s1', { op: 'live', live: says });
  assert.deepEqual([of().efforts, of().runs, w.talk().takes('effort'), heard], [['low', 'high', 'max'], [{ id: 'a', name: 'A' }, { id: 'b', name: 'B' }], ['low', 'high'], ['learned', 'models', 'commands']]);
  assert.deepEqual(w.side.commands(), [{ agent: 'claude', name: 'init', about: '' }]);
  w.changes('s1', { op: 'live', live: { ...says, model: 'a-2027' } });
  assert.equal(w.talk().picks.runs, null, 'one that is not in its own list cannot be shown');
  t.mock.timers.enable({ apis: ['setTimeout'] });
  await w.talk().pick('effort', 'high');
  await w.talk().pick('runs', 'b');
  w.changes('s1', { op: 'live', live: { ...says, effort: 'low' } }); // from before
  assert.deepEqual([w.talk().picks, w.talk().takes('effort')], [{ runs: 'b', mode: null, effort: 'high' }, ['low', 'high', 'max']]);
  t.mock.timers.tick(6000);
  assert.deepEqual(w.talk().picks, { runs: 'a', mode: null, effort: 'low' });
  await w.talk().pick('effort', 'high');
  w.changes('s1', { op: 'live', live: { ...says, effort: 'high' } });
  w.changes('s1', { op: 'live', live: { ...says, effort: 'low' } });
  assert.equal(w.talk().picks.effort, 'low', 'it was taken, and then changed elsewhere');
});

test('two conversations of one agent that say other lists do not take turns', async () => {
  const w = await box([row('s1'), row('s2')]);
  let n = 0;
  w.side.on('models', () => { n += 1; });
  const live = (id) => ({ turn: null, efforts: [], models: [{ id, name: id, efforts: [] }], commands: [] });
  for (const [s, id] of [['s1', 'old'], ['s2', 'new'], ['s1', 'old'], ['s2', 'new'], ['s1', 'old']]) w.conversation(s, { live: live(id) });
  assert.deepEqual([n, w.side.models()[0].runs], [2, [{ id: 'new', name: 'new' }]]);
});

test('a conversation follows each change the API tells', async () => {
  const w = await box();
  w.conversation('s1', { items: [user('u1'), text('t1', 'Hel')], asks: [{ id: 'a1' }], live: { turn: 'x' } });
  const s = w.talk();
  const now = () => s.exchanges().map((x) => [x.words, lines(x), x.over, x.stop]);
  assert.deepEqual(now(), [['say u1', ['message: Hel'], false, 'end_turn']]);
  w.changes('s1', { op: 'append', item_id: 't1', field: 'text', text: 'lo' }, { op: 'item', item: text('t2', 'old') }, { op: 'item', item: text('t3', 'and more') });
  w.changes('s1', { op: 'item', item: text('t2', 'new') }, { op: 'ask', ask: { id: 'a2' } }, { op: 'ask_gone', ask_id: 'a1' });
  assert.deepEqual([now()[0][1], s.asks().map((a) => a.id)], [['message: Hello', 'message: new', 'message: and more'], ['a2']]);
  w.changes('s1', { op: 'item_gone', item_id: 't1' }, { op: 'ask_gone', ask_id: 'a2' }, { op: 'live', live: { turn: null } });
  assert.deepEqual(now(), [['say u1', ['message: new', 'message: and more'], true, 'end_turn']]);
  w.changes('s1', { op: 'item', item: user('u1', { text: 'say it again' }) }, { op: 'something of tomorrow' });
  assert.deepEqual(now().map(([words]) => words), ['say it again']);
  w.changes('s1', { op: 'cleared' });
  assert.deepEqual(now(), []);
  // lost and found: it is followed from the last change it heard
  w.take();
  await w.up();
  assert.deepEqual([w.take(), w.said.after], [[['listen', 'events'], ['listen', 's1']], 'c:2']);
});

test('an exchange that was stopped says so: by the agent, or by who asked for it', async () => {
  const w = await box();
  const stops = () => w.talk().exchanges().map((x) => x.stop);
  w.conversation('s1', { items: [user('u1'), { id: 'n1', type: 'notice', level: 'info', code: 'stopped', text: 'x' }, user('u2'), { id: 'n2', type: 'notice', level: 'info', code: 'model', text: 'x' }, { ...text('t2', 'ok'), code: 'stopped' }, user('u3'), text('t3', 'ok')] });
  assert.deepEqual(stops(), ['cancelled', 'end_turn', 'end_turn']);
  await w.talk().stop(w.talk().exchanges()[2]);
  assert.deepEqual([stops(), w.asked.at(-1)], [['cancelled', 'end_turn', 'cancelled'], ['/v1/sessions/s1/actions', { action: 'stop' }]]);
  await w.talk().stop(undefined);
  assert.deepEqual(stops(), ['cancelled', 'end_turn', 'end_turn'], 'nothing ran');
});

test('a message waits in the queue, for a moment to be seen, and then it left no trace; one no turn came of is over after a while', async (t) => {
  t.mock.timers.enable({ apis: ['Date', 'setTimeout'], now: 1000000 });
  const w = await box();
  const s = w.talk();
  let news = 0;
  w.side.on('change', () => { news += 1; });
  assert.equal(s.named('m-u1'), null, 'nothing is known yet');
  w.conversation('s1', { queue: [{ message_id: 'm-u1' }, { message_id: 'm-u2' }] });
  assert.deepEqual([s.named('m-u1'), s.named('m-u9')], [null, undefined]);
  w.gives['/v1/sessions/s1/messages'] = { message_id: 'm-u1' };
  assert.equal(await s.say('hi', []), 'm-u1');
  w.changes('s1', { op: 'unqueued', message_id: 'm-u1' });
  assert.equal(s.named('m-u2'), null, 'the other waits still');
  assert.equal(s.named('m-u1'), null);
  news = 0;
  t.mock.timers.tick(4000);
  assert.deepEqual([s.named('m-u1'), news], [undefined, 1], 'who waits for it looks again');

  w.conversation('s1', { items: [user('u1'), text('t1', 'x'), user('u2')] });
  const over = () => s.exchanges().at(-1).over;
  assert.equal(over(), false);
  t.mock.timers.tick(2000);
  assert.equal(over(), false);
  news = 0;
  t.mock.timers.tick(2000);
  assert.deepEqual([over(), news], [true, 1]);
  w.changes('s1', { op: 'item', item: user('u3') });
  assert.equal(over(), false, 'the next one has its own time');
});

test('a turn that began is over as soon as it ends, also when it was not seen to begin', async () => {
  const w = await box();
  const over = () => w.talk().exchanges().at(-1).over;
  w.conversation('s1', { items: [user('u1'), text('t1', 'the answer')] });
  assert.equal(over(), true, 'it was answered before anybody looked');
  w.conversation('s1', { items: [user('u1'), text('t1', 'x'), user('u2')], live: { turn: 'x' } });
  w.changes('s1', { op: 'live', live: { turn: null } });
  assert.equal(over(), true, 'a turn that said nothing');
});

test('an answer that is no choice refuses, and says why in the person\'s words', async () => {
  const w = await box();
  const of = async (ask, given) => { await w.talk().answer({ id: 'a', ...ask }, given); const { ask_id: _, ...body } = w.asked.at(-1)[1]; return Object.fromEntries(Object.entries(body).filter(([, v]) => v !== null)); };
  const permission = { kind: 'permission', options: [{ id: 'y', role: 'allow' }, { id: 'n', role: 'deny' }] };
  assert.deepEqual([await of(permission, { choice: 'y' }), await of(permission, { choice: 'use make' }), await of(permission, null)], [{ option: 'y' }, { option: 'n', note: 'use make' }, { option: 'n' }]);
  assert.deepEqual(await of({ kind: 'plan', options: [{ id: 'go', role: 'allow' }, { id: 'k', role: 'keep_planning' }] }, null), { option: 'k' });
  assert.deepEqual(await of({ kind: 'plan', options: [{ id: 'go', role: 'allow' }] }, null), { option: 'cancel' });
  assert.deepEqual([await of({ kind: 'question' }, { q1: 'a', q2: ['b', 'c'] }), await of({ kind: 'question' }, null)], [{ answers: { q1: ['a'], q2: ['b', 'c'] } }, { option: 'deny' }]);
});

test('a session is followed while it is a conversation of the box that is open, and by what is newest of it', async () => {
  const w = await box([row('s1'), row('shell', { agent: null }), row('hidden', { listed: false }), row('over', { state: 'closed' }), row('term', { view: 'terminal' })]);
  assert.deepEqual([w.take(), [...w.side.talks.keys()]], [[['listen', 'events'], ['listen', 's1']], ['s1', 'term']]);
  w.changed(row('s1', { revision: 3, title: 'New' }));
  w.changed(row('s1', { revision: 2, title: 'Old', state: 'closed' }));
  assert.equal(w.talk().title, 'New');
  const s = w.talk();
  w.changed(row('s1', { revision: 4, view: 'terminal' }));
  assert.deepEqual([w.take(), s.asks()], [[['unlisten', 's1']], []]);
  w.side.follow(s);
  assert.deepEqual(w.take(), [], 'not while it is in a terminal');
  w.changed(row('s1', { revision: 5 }));
  w.changed(row('s1', { revision: 6, state: 'closed' }));
  assert.deepEqual([w.take(), s.gone, w.side.talks.has('s1')], [[['listen', 's1'], ['unlisten', 's1']], true, false]);
});

test('a session that was closed while nobody listened is over; the others go on', async () => {
  const w = await box([row('s1'), row('s2')]);
  const [one, two] = [w.talk('s1'), w.talk('s2')];
  w.gives['/v1/sessions'] = { sessions: [row('s2')], next: null };
  w.on.told({ id: 'events', op: 'reset' });
  for (let i = 0; i < 12; i++) await tick();
  assert.deepEqual([one.gone, two.gone, w.talk('s2') === two], [true, false, true]);
});

test('a conversation that cannot be followed now is asked for again, and one that never can is not', async (t) => {
  t.mock.timers.enable({ apis: ['Date', 'setTimeout'], now: 1000000 });
  const w = await box();
  w.take();
  w.on.told({ id: 's1', op: 'refused', error: { code: 'busy', retryable: true } });
  t.mock.timers.tick(1000);
  assert.deepEqual(w.take(), [['listen', 's1']]);
  for (const more of [{ op: 'refused', error: { code: 'not_found', retryable: false } }, { op: 'reset' }]) {
    w.on.told({ id: 's1', ...more });
    t.mock.timers.tick(1000);
    assert.deepEqual(w.take(), [], more.op);
    w.side.follow(w.talk());
    assert.deepEqual(w.take(), [['listen', 's1']], 'it is not followed any more, so it can be again');
  }
});

test('of very many conversations those used last are followed', async () => {
  const w = await box(Array.from({ length: 80 }, (_, i) => row(`s${i}`)));
  w.side.follow(w.talk('s0'));
  w.take();
  w.changed(row('new'));
  assert.deepEqual(w.take(), [['listen', 'new'], ['unlisten', 's1']]);
});

test('the agents are asked for again when a session has one nobody knows, not for each session', async (t) => {
  t.mock.timers.enable({ apis: ['Date'], now: 1000000 });
  const w = await box([row('s1')], { '/v1': { agents: [agent('claude'), agent('codex', { installed: false })], journal: { head: 'j:1' } } });
  const asks = (r) => { w.asked.length = 0; w.changed(r); return w.asked.length; };
  assert.equal(asks(row('s2', { agent: 'other' })), 0, 'just asked');
  t.mock.timers.tick(31000);
  assert.deepEqual([asks(row('s3')), asks(row('s4', { agent: 'codex' })), asks(row('s5', { agent: 'other' }))], [0, 1, 0]);
});

test('a thread of T3 begins in the folder of its project, inside the home or not', async () => {
  const w = await box([]);
  w.gives['/v1/sessions'] = { session: row('n1'), message_id: 'm1' };
  const place = async (folder) => { const { talk, name } = await w.side.open({ model: 'claude', folder, text: 'hi', images: [] }); assert.deepEqual([talk, name], [w.talk('n1'), 'm1']); return w.asked.at(-1)[1].folder; };
  assert.deepEqual([await place('/home/me/work/api'), await place('/home/me'), await place(null), await place('/srv/x'), await place('/home/me2')],
    [{ root: 'home', path: 'work/api' }, { root: 'home', path: '' }, { root: 'home', path: '' }, { root: 'box', path: 'srv/x' }, { root: 'box', path: 'home/me2' }]);
  const { agent: a, message, context } = w.asked.at(-1)[1];
  assert.deepEqual([a, message, context], ['claude', { text: 'hi', images: [] }, true]);
});

// ---- the threads of the bots

const thread = (id, more = {}) => ({ id, name: id, scope: null, archived: false, asks: [], turns: [], ...more });
const turn = (id, more = {}) => ({ id, created_at: AT, request_id: null, text: `ask ${id}`, command: null, state: 'done', run: null, quiet: false, repeated: false, steps: [], asides: [], reply: `reply ${id}`, problem: null, ...more });
const card = (id, more = {}) => ({ id, name: id.toUpperCase(), installed: true, blocks: ['conversation'], ...more });
async function bots(threads, turns = [], cards = [card('b')]) {
  const w = api(new BotsSide({ socketPath: 'x', name: 't3' }), { '/v1': { bots: cards, journal: { head: 'j:1' } } });
  await w.up();
  w.view = (b, t = threads, l = turns) => w.on.told({ id: `view-${b.id}`, op: 'view', view: { bot: b, threads: t, turns: l, cursor: 'v:1' } });
  for (const b of cards) if (b.blocks.includes('conversation')) w.view(b);
  w.changes = (...changes) => w.on.told({ id: 'view-b', op: 'changes', changes: changes.map(([part, id, value], i) => ({ cursor: `v:${i + 2}`, part, id, value })) });
  w.live = (id, more, ...events) => w.on.told({ id: 'live-b', op: 'live', thread_id: 't', turn_id: id, whole: false, events: events.map(([type, data], n) => ({ type, n, data })), ...more });
  w.talk = (id = 't', b = 'b') => w.side.talks.get(`bot:${b}:${id}`);
  w.of = (id) => w.talk().exchanges().find((x) => x.id === id);
  return w;
}

test('a turn of a bot is told as it was left: what it did, what it thought and said, its answer, and why it failed', async () => {
  const step = (name, args, outcome = 'ok') => ({ action: { name, args }, outcome, summary: '' });
  const w = await bots([thread('t', { turns: ['a', 'b', 'c'] })], [
    turn('a', { steps: [step('run', { command: 'ls' }), step('say', {}), step('run', { command: 'no' }, 'failed')], asides: [{ kind: 'thought', text: 'hm' }, { kind: 'said', text: 'look' }] }),
    turn('b', { state: 'failed', reply: '', problem: { code: 'login', message: 'it is signed out' } }), turn('c', { state: 'running', reply: 'not yet', problem: { code: 'x', message: 'not a failure' } })]);
  assert.deepEqual(w.talk().exchanges().map(lines), [['Run: ls (completed)', 'Run: no (failed)', 'thought: hm', 'message: look', 'message: reply a'], ['message: **It failed.** it is signed out'], []]);
});

test('a turn being written is told as it grows, each piece once, and its answer takes the place of what was written of it', async () => {
  const w = await bots([thread('t', { turns: ['a'] })], [turn('a', { state: 'running', reply: '' })]);
  const now = () => lines(w.of('a'));
  w.live('a', { whole: true }, ['text.delta', { block: 1, text: 'I th' }], ['text.delta', { block: 1, text: 'ink' }]);
  assert.deepEqual(now(), ['thought: I think']);
  w.live('a', {}, ['text', { block: 1, text: 'I think so' }], ['say.delta', { block: 2, text: 'Loo' }], ['say.delta', { block: 2, text: 'king' }]);
  assert.deepEqual(now(), ['thought: I think so', 'message: Looking']);
  w.live('a', {}, ['say', { text: 'Looking now' }], ['say', { text: 'And again' }], ['call', { id: 1, action: { name: 'run', args: { command: 'ls' } } }], ['call.end', { id: 1, outcome: 'ok', summary: 'x' }], ['call.end', { id: 2, action: { name: 'run', args: { command: 'pwd' } }, outcome: 'failed' }], ['call', { id: 3, action: { name: 'done', args: {} } }]);
  assert.deepEqual(now(), ['thought: I think so', 'message: Looking now', 'message: And again', 'Run: ls (completed)', 'Run: pwd (failed)']);
  w.live('a', {}, ['reply.delta', { block: 3, text: 'It is' }]);
  const key = w.of('a').updates().at(-1).key;
  w.changes(['turn', 'a', turn('a', { reply: 'It is done' })]);
  assert.deepEqual([w.of('a').updates().at(-1).key, now().slice(-1)], [key, ['message: It is done']], 'the view was first');
  w.live('a', {}, ['done', { text: 'It is done' }]);
  assert.deepEqual([now().filter((l) => /It is/.test(l)), w.of('a').updates().at(-1).key], [['message: It is done'], key]);
  w.live('a', { whole: true }, ['text', { block: 1, text: 'from the beginning' }]);
  assert.deepEqual(now(), ['thought: from the beginning', 'message: It is done']);
  w.live('nobody', { thread_id: 'none' }, ['text', { text: 'x' }]);
  w.on.told({ id: 'live-b', op: 'refused', thread_id: 't', error: { code: 'off' } });
  assert.equal(now().length, 2);
});

test('a run of a routine is in the thread when it waits for a person or has something new to say, by its name', async () => {
  const run = (more) => ({ kind: 'schedule', name: '', about: '', routine_id: 'r1', ...more });
  const all = [turn('a', { run: run({ name: 'Look' }) }), turn('b', { run: run({ about: 'looks' }), quiet: true }), turn('c', { run: run(), repeated: true }), turn('d', { run: run({ kind: 'trigger' }), state: 'waiting' }), turn('e', { run: run(), state: 'running' }), turn('f', { state: 'running', text: '', command: 'Explain' }), turn('g', { state: 'stopped', text: '' })];
  const w = await bots([thread('t', { turns: all.map((x) => x.id) })], all);
  assert.deepEqual(w.talk().exchanges().map((x) => [x.words, x.ready, x.over, x.stop]), [
    ['Schedule: Look', true, true, 'end_turn'], ['Schedule: looks', false, true, 'end_turn'], ['Schedule: r1', false, true, 'end_turn'], ['Trigger: r1', true, false, 'end_turn'], ['Schedule: r1', false, false, 'end_turn'],
    ['Explain', true, false, 'end_turn'], ['Go on', true, true, 'cancelled']]);
});

test('an ask says what happens when nobody answers', async () => {
  const ask = (mode) => ({ id: mode, kind: 'approval', action: 'send_keys', tab: 't1', text: 'rm x', risk: 'high', reasons: [], mode, deadline: '2026-12-29T12:34:56.000Z' });
  const w = await bots([thread('t', { asks: [ask('countdown'), ask('allow')] })]);
  const [a, b] = w.talk().asks();
  assert.deepEqual([a.title, a.command, /by itself at 12:34:56 UTC/.test(a.more), /refused at 12:34:56 UTC/.test(b.more)], ['B wants to send keys in t1', 'rm x', true, true]);
  assert.deepEqual([a, b].map((x) => /now/.test(x.options[0].label)), [true, false]);
});

test('a message to a bot waits to be seen for a moment, and then it left no trace', async (t) => {
  t.mock.timers.enable({ apis: ['Date', 'setTimeout'], now: 1000000 });
  const w = await bots([thread('t')]);
  w.gives['/v1/bots/b/threads/t/messages'] = { turn_id: 'n1' };
  assert.equal(await w.talk().say('hi', [{}]), 'n1');
  assert.match(w.talk().note, /words only/);
  assert.deepEqual([w.talk().named('n1'), w.talk().named('else')], [null, undefined]);
  t.mock.timers.tick(5001);
  assert.equal(w.talk().named('n1'), undefined);
});

test('a bot is asked word by word only while somebody looks, however many do', async () => {
  const w = await bots([thread('t')]);
  w.take();
  const s = w.talk();
  const all = [1, 1, -1, -1, 1].map((by) => { s.watch(by); return w.take().map(([op]) => op).join(); });
  assert.deepEqual(all, ['listen', '', '', 'unlisten', 'listen']);
  await w.up();
  assert.deepEqual(w.take(), [['listen', 'events'], ['listen', 'view-b'], ['listen', 'live-b']], 'and it is asked again when the bots come back');
  w.on.told({ id: 'events', op: 'reset' });
  for (let i = 0; i < 4; i++) await tick();
  assert.equal(w.take().length, 3);
  w.on.told({ id: 'events', op: 'events', events: [] });
  await tick();
  assert.deepEqual(w.take(), []);
});

test('what is gone from a bot is gone from T3, one thing at a time', async () => {
  const w = await bots([thread('t', { turns: ['a', 'b', 'c'] }), thread('u'), thread('old', { archived: true })], [turn('a'), turn('b'), turn('c')]);
  assert.deepEqual([w.talk('old'), w.talk().title, w.talk('u').title], [undefined, 'B', 'B: u']);
  w.changes(['turn', 'a', null], ['turn', 'none', null], ['turn', 'd', turn('d')], ['thread', 't', thread('t', { turns: ['b', 'c', 'd'] })]);
  assert.deepEqual(w.talk().exchanges().map((x) => x.id), ['b', 'c', 'd']);
  const [t1, u] = [w.talk('t'), w.talk('u')];
  w.changes(['thread', 't', null]);
  assert.deepEqual([t1.gone, w.talk('t'), u.gone, u.title], [true, undefined, false, 'B'], 'the next one is the first now');
  w.changes(['thread', 'u', thread('u', { archived: true })]);
  assert.deepEqual([u.gone, w.talk('u')], [true, undefined]);
});

test('T3 hears of the bots when one of them changed, not of each word they say; one that is not installed is no agent', async () => {
  const w = await bots([thread('t')], [], [card('b'), card('c', { blocks: [] }), card('d', { installed: false })]);
  assert.deepEqual(w.side.models(), [{ id: 'bot-b', name: 'B' }]);
  w.models = 0;
  w.changes(['turn', 'a', turn('a')]);
  assert.equal(w.models, 0);
  w.changes(['bot', 'b', card('b', { name: 'New' })]);
  assert.deepEqual([w.models, w.side.models()[0].name], [1, 'New']);
});

test('the first thread of a bot is taken when it is free; another is made, named by its words, about its folder', async () => {
  const w = await bots([thread('t'), thread('u')]);
  Object.assign(w.gives, { '/v1/bots/b/threads': { thread_id: 'n' }, '/v1/bots/b/threads/n/messages': { turn_id: 'x' }, '/v1/bots/b/threads/t/messages': { turn_id: 'x' } });
  const open = async (more) => (await w.side.open({ model: 'bot-b', folder: null, text: ' look  at\nthis ', images: [], free: () => true, ...more })).talk.row.id;
  assert.equal(await open(), 't');
  w.view(card('b'), [thread('t'), thread('u'), thread('n')]);
  const made = async (more) => { w.asked.length = 0; assert.equal(await open(more), 'n'); const { name, scope } = w.asked[0][1]; return [name, scope]; };
  assert.deepEqual([await made({ free: (key) => key !== 'bot:b:t' }), await made({ folder: '/work' }), await made({ folder: '/work', text: ' ' })], [['look at this', null], ['look at this', '/work'], ['T3 Code', '/work']]);
});
