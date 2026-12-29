// May the box sleep, and when must it run again (container/core/power.mjs, waits.mjs, cron.mjs): the rules with a clock of their own, then what a client
// and the machine see through box-v1.
import { test } from 'node:test';
import { Power } from '../../container/core/power.mjs';
import { nextOf } from '../../container/core/cron.mjs';
import { machineOf } from '../../container/core/machine.mjs';
import { AUTHOR, agentsIn, assert, fakeTabs, fs, opening, path, serve, sleep, tempDir, until } from '../support/core/kit.mjs';
import { contractOf, validOf } from '../support/api/kit.mjs';

const S = 1000;
const MIN = 60 * S;
const T0 = new Date(2026, 11, 7, 12, 0, 20).getTime(); // a Monday
const hostShape = validOf(contractOf('power-v1'));
const request = { id: 'req_0123456789', author: { ...AUTHOR, client: 'cli' } };

function world(t, { dir = tempDir(t), env = {}, at = T0, run = 'one' } = {}) {
  const w = { dir, at, used: 0, typed: null, slept: 0, born: { 77: 'b77' }, agents: [], known: true, works: [], said: [], told: [], lines: [], synced: 0 };
  w.power = new Power({
    env, dir, run, now: () => w.at, wait: async (ms) => { w.at += ms; },
    machine: { used: () => w.used, typed: () => w.typed, slept: () => w.slept, born: (pid) => w.born[pid] || null, sync: async () => { w.synced += 1; } },
    agents: () => w.agents, known: () => w.known, works: () => w.works, told: (e) => w.told.push(e), log: (l) => w.lines.push(l),
    say: async (session, text, r) => { w.said.push([session, text, r.id]); if (w.refuse) throw Object.assign(new Error('no'), { code: w.refuse }); },
  });
  w.agent = (state, more = {}) => ({ session: 'ses_a', tab: 't3', title: 'The till', agent: 'demo', state, stuck: false, tasks: 0, ...more });
  w.kinds = async (mode) => { w.at += 6 * S; const e = await w.power.look(mode); return [...new Set(e.awake.map((a) => a.kind))]; };
  w.host = async (mode, min) => { const o = await w.power.host('state', mode, min); return hostShape('state', o); };
  w.pass = (ms) => { w.at += ms; };
  /** Asked now and again as the machine does, so that the quiet is known. */
  w.may = async (mode) => { await w.host(mode); w.pass(20 * MIN); return (await w.host(mode)).suspendable; };
  return w;
}

test('a quiet box may sleep after the grace of the mode, and anything that keeps it awake begins it again', async (t) => {
  const w = world(t);
  assert.deepEqual([(await w.host()).suspendable, (await w.host()).recheck_after_s], [false, 60]);
  w.pass(110 * S);
  const soon = await w.host();
  assert.deepEqual([soon.suspendable, soon.recheck_after_s < 12], [false, true]);
  w.pass(12 * S);
  assert.equal((await w.host()).suspendable, true);
  assert.equal((await w.host('conservative')).suspendable, false);
  w.agents = [w.agent('working')];
  assert.equal((await w.host()).suspendable, false);
  w.agents = [w.agent('idle')];
  w.pass(MIN);
  assert.equal((await w.host()).suspendable, false, 'the quiet of before counts no more');
  assert.equal((await world(t, { env: { SWARMBOX_POWER_GRACE_S: '0' } }).host('conservative')).suspendable, true, 'what the box sets wins over the mode');
});

test('an agent that works keeps it awake; one that waits for its person, is stuck or parked does not; not to see them does', async (t) => {
  const w = world(t);
  for (const [a, kinds] of [[w.agent('working'), ['agent']], [w.agent('waiting'), []], [w.agent('working', { stuck: true }), []], [w.agent('parked'), []]]) {
    w.agents = [a];
    assert.deepEqual(await w.kinds('aggressive'), kinds);
  }
  w.agents = [];
  w.known = false;
  assert.deepEqual(await w.kinds(), ['agent']);
});

test('a person keeps it awake: what they type, the page before them while they use it, a preview they visit', async (t) => {
  const w = world(t);
  w.typed = w.at - MIN;
  assert.deepEqual(await w.kinds(), ['human']);
  w.pass(10 * MIN);
  assert.deepEqual(await w.kinds(), []);
  assert.deepEqual(await w.kinds('conservative'), ['human']);
  w.typed = null;
  const page = {};
  w.power.presence(page, { state: 'foreground', what: 'client', quiet: false });
  assert.deepEqual(await w.kinds(), ['human']);
  w.pass(31 * MIN);
  w.power.presence(page, { state: 'foreground', what: 'client', quiet: true });
  assert.deepEqual(await w.kinds(), [], 'a page left open that came back by itself');
  w.power.presence(page, { state: 'foreground', what: 'client', quiet: false });
  assert.deepEqual(await w.kinds(), ['human']);
  w.power.presence(page, null);
  assert.deepEqual(await w.kinds(), [], 'its socket closed');
  w.power.presence(page, { state: 'foreground', what: 'preview', quiet: false });
  w.power.presence(page, null);
  assert.deepEqual(await w.kinds(), ['human']);
  w.pass(11 * MIN);
  assert.deepEqual(await w.kinds(), []);
});

test('it says whether a person has the box before them, so that nobody is told elsewhere', async (t) => {
  const w = world(t);
  const here = async () => { w.at += 6 * S; return (await w.power.state()).here; };
  assert.equal(await here(), false);
  const page = {};
  w.power.presence(page, { state: 'foreground', what: 'client', quiet: false });
  assert.equal(await here(), true);
  w.pass(5 * MIN);
  assert.equal(await here(), false, 'a screen left on is not a person');
  w.power.presence(page, { state: 'foreground', what: 'client', quiet: false });
  w.power.presence(page, { state: 'background', what: 'client', quiet: false });
  assert.equal(await here(), false);
  w.typed = w.at - MIN;
  assert.equal(await here(), true, 'somebody at a terminal');
});

test('work of the box keeps it awake: a job, a busy processor since the last look', async (t) => {
  const w = world(t);
  w.works = ['worktrees: push'];
  assert.deepEqual(await w.kinds(), ['job']);
  w.works = [];
  w.used += 3 * S; // in the 6 s until the next look
  assert.deepEqual(await w.kinds(), ['job']);
  assert.deepEqual(await w.kinds(), []);
  w.pass(20 * MIN); // too long ago to say anything: measured for a second
  w.used += 10 * MIN;
  assert.deepEqual(await w.kinds(), []);
});

test('what was asked holds until its end, under its name, over a fall and a restart of the box', async (t) => {
  const w = world(t);
  const a = w.power.hold(null, { for_s: 3600, why: 'the\u001b[2J demo' }, request);
  assert.deepEqual([a.what, /^hold_/.test(a.id)], ['cli: the [2J demo', true]);
  w.power.hold('bots:goal', { for_s: 60 }, request);
  w.power.hold('bots:goal', { for_s: 120 }, request);
  assert.deepEqual((await w.power.state()).asked.map((x) => x.id), [a.id, 'bots:goal']);
  const again = world(t, { dir: w.dir, at: w.at + 3 * MIN, run: 'two' });
  assert.deepEqual(await again.kinds(), ['hold']);
  assert.deepEqual((await again.power.state()).asked.map((x) => x.id), [a.id], 'who does not say it again is taken for gone');
  assert.deepEqual(again.power.release(a.id), { released: [a.id] });
  assert.throws(() => again.power.release(a.id), { code: 'not_found' });
  for (const bad of [{ for_s: 0 }, { for_s: 8 * 86400 }, { for_s: 'x' }, {}]) assert.throws(() => w.power.hold(null, bad, request), { code: 'bad_request' });
  assert.throws(() => w.power.hold('a b', { for_s: 1 }, request), { code: 'bad_request' });
});

test('a message at a time: the machine learns the minute, the box is awake around it, and it is said once', async (t) => {
  const w = world(t);
  w.agents = [w.agent('working')];
  const a = w.power.wake(null, { in_s: 1200, session: 't3', text: ' look at\nthe CI ' }, request);
  assert.deepEqual([a.session_id, a.text, Date.parse(a.at)], ['ses_a', 'look at the CI', T0 + 20 * MIN]);
  assert.equal((await w.host()).next_wake_at, `${new Date(T0 + 20 * MIN).toISOString().slice(0, 17)}00Z`);
  w.agents = [w.agent('idle')];
  assert.deepEqual(await w.kinds(), []);
  w.pass(18.5 * MIN);
  assert.deepEqual(await w.kinds(), ['hold']);
  await w.power.tick();
  assert.deepEqual(w.said, []);
  w.pass(2 * MIN);
  w.agents = [w.agent('waiting')];
  await w.power.tick();
  assert.deepEqual(w.said, [], 'its agent has a question open');
  w.agents = [w.agent('idle')];
  w.refuse = 'busy';
  await w.power.tick();
  w.refuse = null;
  await w.power.tick();
  await w.power.tick();
  assert.deepEqual([w.said.length, new Set(w.said.map((x) => x[2])).size], [2, 1], 'refused, then said, under one name');
  assert.deepEqual((await w.power.state()).asked, []);
});

test('why a message whose time has come is not said yet is told once for each reason', async (t) => {
  const w = world(t);
  w.agents = [w.agent('working')];
  w.power.wake(null, { in_s: 1, session: 'ses_a', text: 'go on' }, request);
  const looks = async (n) => { for (let i = 0; i < n; i += 1) { w.pass(2 * S); await w.power.tick(); } };
  await looks(3);
  w.agents = [w.agent('idle')];
  w.refuse = 'busy';
  await looks(3);
  w.refuse = null;
  await looks(3);
  assert.deepEqual(w.lines.map((l) => l.replace(/^the message \S+ /, '')), ['waits: its session is working', 'waits: no']);
});

test('a message is dropped when it may have been said, when its session is over, and an hour after its time', async (t) => {
  const w = world(t);
  const late = () => w.power.wake(null, { in_s: 1, session: 'ses_a', text: 'go on' }, request);
  w.agents = [w.agent('idle')];
  late();
  w.pass(2 * S);
  w.refuse = 'outcome_unknown';
  await w.power.tick();
  await w.power.tick();
  assert.equal(w.said.length, 1);
  late();
  w.agents = [];
  w.known = false;
  await w.power.tick();
  assert.equal(w.power.asked.size, 1, 'nobody can be seen: it waits');
  w.known = true;
  await w.power.tick();
  assert.equal(w.power.asked.size, 0);
  w.agents = [w.agent('parked')];
  late();
  w.pass(59 * MIN);
  await w.power.tick();
  assert.equal(w.power.asked.size, 1);
  w.pass(2 * MIN);
  await w.power.tick();
  assert.deepEqual([w.power.asked.size, w.said.length], [0, 1]);
  const ask = (o) => () => w.power.wake(null, o, request);
  for (const bad of [{}, { in_s: 5, at: new Date(w.at).toISOString() }, { in_s: 5, text: 'x' }, { in_s: 5, session: 'ses_a' }, { at: 'tomorrow' }, { in_s: 31 * 86400 }, { in_s: 5, session: 'ses_a', text: ' ' }]) assert.throws(ask(bad), { code: 'bad_request' });
  assert.throws(ask({ in_s: 5, session: 't9', text: 'x' }), { code: 'no_agent_here' });
});

test('a time somebody has to act at: awake from two minutes before to three after, then it is over', async (t) => {
  const w = world(t);
  w.power.wake('bots:next', { at: new Date(T0 + 30 * MIN).toISOString() }, request);
  assert.deepEqual(await w.kinds(), []);
  assert.equal((await w.host()).next_wake_at, `${new Date(T0 + 30 * MIN).toISOString().slice(0, 17)}00Z`);
  w.pass(28 * MIN);
  assert.deepEqual(await w.kinds(), ['wait']);
  w.pass(3 * MIN);
  assert.deepEqual(await w.kinds(), ['wait']);
  w.pass(2 * MIN);
  assert.deepEqual([await w.kinds(), w.power.asked.size], [[], 0]);
});

test('a wait: awake for half an hour, then up for a while every quarter of an hour, until it ends', async (t) => {
  const w = world(t);
  w.power.waitOn('ci', { for_s: 7200, every_s: 60, pid: 77, why: 'the CI' }, request);
  const at = async (ms, mode, min) => { w.at = T0 + ms; const e = await w.power.look(mode, min); return [e.awake.map((a) => a.kind).join(), e.next && (e.next.at - T0) / MIN]; };
  assert.deepEqual(await at(29 * MIN), ['wait', null]);
  assert.deepEqual(await at(29 * MIN, 'aggressive'), ['', 30], 'it only wakes for it');
  assert.deepEqual(await at(100 * MIN, 'conservative'), ['wait', null]);
  assert.deepEqual(await at(31 * MIN), ['', 45]);
  assert.deepEqual(await at(45.5 * MIN), ['wait', 60], 'for one look of the agent');
  assert.deepEqual(await at(47 * MIN), ['', 60]);
  assert.deepEqual(await at(47 * MIN, 'balanced', 3600), ['', 90], 'the shortest sleep that is worth it to the machine');
  assert.deepEqual(await at(119 * MIN), ['', null]);
  delete w.born[77];
  await at(119 * MIN);
  assert.equal(w.power.asked.size, 0, 'its program ended');
  for (const bad of [{ why: '' }, { why: 'x', pid: 78 }, { why: 'x', for_s: -1 }, { why: 'x', every_s: 90000 }]) assert.throws(() => w.power.waitOn(null, bad, request), { code: 'bad_request' });
  w.power.waitOn('ci', { why: 'again' }, request);
  assert.equal(world(t, { dir: w.dir, run: 'two' }).power.asked.size, 0, 'the box started again: nobody waits any more');
});

test('an agent that says it waits on tasks of its own is guessed to wait, for six hours at most, and only then is there a risk', async (t) => {
  const w = world(t, { env: { SWARMBOX_POWER_EXPLAIN: '1' } });
  w.agents = [w.agent('idle', { tasks: 2 })];
  const o = await w.host();
  assert.deepEqual([o.blockers, o.risk], [['wait'], 'wait']);
  w.pass(4 * MIN);
  w.agents = [w.agent('working', { tasks: 2 })];
  await w.host();
  w.agents = [w.agent('idle')];
  assert.deepEqual([(await w.host()).risk, (await w.host()).blockers], ['none', []]);
  w.agents = [w.agent('idle', { tasks: 1 })];
  await w.host();
  w.pass(5.9 * 60 * MIN);
  assert.equal((await w.host()).risk, 'wait', 'counted from when it began again');
  w.pass(0.2 * 60 * MIN);
  assert.deepEqual([(await w.host()).risk, (await w.host()).next_wake_at], ['none', null]);
});

test('what the hooks of an agent say: its monitors, and its prompts at their exact times', async (t) => {
  const w = world(t);
  w.agents = [w.agent('idle')];
  const next = async () => { const e = await w.power.look(); return e.next && (e.next.at - T0) / S; };
  const says = (e) => w.power.hears('t3', { own: 'c1', pid: 77, ...e });
  says({ monitor: { id: 'm1', lasts_ms: null } });
  assert.deepEqual(await w.kinds(), ['wait']);
  says({ monitors: [], crons: [] });
  assert.deepEqual(await w.kinds(), []);
  says({ cron: { id: 'k', schedule: '*/7 * * * *', recurring: true, next: T0 + 460 * S } }); // the agent adds a minute to 12:07
  assert.equal(await next(), 460);
  w.at = T0 + 470 * S;
  assert.deepEqual(await next(), 460 + 420, 'and the same delay after it fired');
  says({ uncron: 'k' });
  assert.equal(await next(), null);
  says({ wakeup: w.at + 600 * S });
  const at = await next();
  says({ crons: [{ id: 'w9', schedule: '0 0 1 1 *', recurring: false, loop: true }] });
  assert.equal(await next(), at, 'the time it said, under the name it has at the end of the turn');
  says({ own: 'c2', monitor: { id: 'm2', lasts_ms: 5 * MIN } });
  assert.equal(await next(), null, 'another conversation in the same place');
  says({ end: true });
  assert.deepEqual(await w.kinds(), ['wait'], 'the end of one that is no longer there');
  says({ own: 'c2', end: true });
  assert.deepEqual(await w.kinds(), []);
  says({ monitor: { id: 'm1', lasts_ms: null } });
  delete w.born[77];
  assert.deepEqual(await w.kinds(), [], 'its process ended');
});

test('the next time of an expression', () => {
  const next = (x) => { const t = nextOf(x, T0); return t && new Date(t).toLocaleString('sv').slice(5, 16); };
  for (const [x, want] of [['* * * * *', '12-07 12:01'], ['*/15 * * * *', '12-07 12:15'], ['0 9 * * 1-5', '12-08 09:00'], ['0 9 * * 7', '12-13 09:00'], ['30 8 1 * *', '01-01 08:30'], ['0 0 13 * 5', '12-11 00:00'], ['5,10/20 13 * * *', '12-07 13:05']]) assert.equal(next(x), want, x);
  for (const x of ['', 'often', '61 * * * *', '* * * *', '0 0 31 2 *', '*/0 * * * *', '9-5 * * * *']) assert.equal(next(x), null, x);
});

test('before it sleeps the box says go only when it may, and writes everything out; back again, its grace begins anew', async (t) => {
  const w = world(t);
  const veto = await w.power.host('prepare');
  assert.deepEqual([hostShape('prepare', veto).verdict, w.synced], ['veto', 0]);
  assert.equal(await w.may(), true);
  const go = await w.power.host('prepare');
  assert.deepEqual([hostShape('prepare', go).verdict, go.retry_after_s, w.synced], ['go', null, 1]);
  const at = w.at;
  w.at += 8 * 60 * MIN; // frozen in a way that no clock of the box shows
  hostShape('ack', await w.power.ack('resumed'));
  assert.deepEqual(w.told.map((e) => [e.type, Date.parse(e.data.slept_from)]), [['box.resumed', at]]);
  assert.equal((await w.host()).suspendable, false);
  assert.equal(await w.may(), true);
  await w.power.host('prepare');
  await w.power.ack('abort');
  assert.equal((await w.host()).suspendable, true, 'it did not sleep: nothing begins again');
  assert.equal(w.told.length, 1);
  assert.deepEqual(w.power.answers.map((a) => a.call).slice(-3), ['prepare', 'abort', 'state']);
});

test('the box sees by itself that it slept, tells it once, and then says what came due', async (t) => {
  const w = world(t);
  w.agents = [w.agent('idle')];
  assert.equal(await w.may(), true);
  w.power.wake(null, { in_s: 3600, session: 'ses_a', text: 'go on' }, request);
  await w.power.tick();
  const from = w.at;
  w.pass(70 * MIN);
  w.slept += 70 * MIN - 2 * S;
  await w.power.tick();
  await w.power.tick();
  assert.deepEqual(w.told.map((e) => Date.parse(e.data.slept_from)), [from]);
  assert.equal(w.said.length, 1);
  assert.equal((await w.host()).suspendable, false);
  w.slept += 3 * S; // the clocks are read one after the other
  await w.power.tick();
  assert.equal(w.told.length, 1);
});

test('what the machine says of the box', (t) => {
  const dir = tempDir(t);
  const stat = (pid, used, born, state = 'S') => { fs.mkdirSync(path.join(dir, 'proc', String(pid)), { recursive: true }); fs.writeFileSync(path.join(dir, 'proc', String(pid), 'stat'), `${pid} (a) b) ${state} 1 1 1 0 -1 0 0 0 0 0 ${used} 20 0 1 0 ${born} 0`); };
  stat(1, '10 5 100 1', 5);
  stat(8, '1 1 1 1', 900);
  stat(9, '0 0 0 0', 901, 'Z');
  fs.writeFileSync(path.join(dir, 'proc', 'uptime'), `${Number(process.hrtime.bigint()) / 1e9 + 500} 1`);
  const pts = path.join(dir, 'pts');
  fs.mkdirSync(pts);
  const m = machineOf({ proc: path.join(dir, 'proc'), pts });
  assert.deepEqual([m.used(), m.born(8), m.born(9), m.born(10), m.typed()], [1200, '900', null, null, null]);
  assert.ok(Math.abs(m.slept() - 500000) < 1000);
  fs.writeFileSync(path.join(pts, '3'), '');
  fs.writeFileSync(path.join(pts, 'ptmx'), '');
  assert.equal(m.typed(), null, 'read as it was made');
  const later = Date.now() / 1000 + 60;
  fs.utimesSync(path.join(pts, '3'), later, later);
  assert.ok(Math.abs(m.typed() / 1000 - later) < 1);
});

// ---- through box-v1

test('a client keeps the box awake with its socket, asks for a message later, and the agent gets it as from who asked', async (t) => {
  const tabs = fakeTabs();
  const dir = tempDir(t);
  const clock = { ahead: 0 };
  const { api, core } = await serve(t, dir, { tabs, env: { SWARMBOX_AGENTS_CMD: agentsIn(dir) }, now: () => Date.now() + clock.ahead, power: { wait: () => sleep(5), lookMs: 50 } });
  await until(() => tabs.here !== false, 'the terminals');
  const s = (await api.post('/v1/sessions', opening({ view: 'terminal', title: 'The till' }))).session;
  tabs.set('t1', { state: 'idle' });
  await until(async () => (await api.session(s.id)).state === 'idle', 'it to be ready');
  const ws = await api.listen();
  ws.send({ op: 'here', id: 'me', state: 'foreground', what: 'client', quiet: false });
  await until(async () => (await api.group('power')).awake.some((a) => a.kind === 'human' && /before them/.test(a.what)), 'the person to be seen');
  ws.close();
  await until(async () => !(await api.group('power')).awake.some((a) => /before them/.test(a.what)), 'the person to be gone');
  tabs.here = false;
  await until(async () => (await api.group('power')).awake.some((a) => /cannot be seen/.test(a.what)), 'the box to know that it sees no terminal');
  tabs.here = true;
  await until(async () => !(await api.group('power')).awake.some((a) => /cannot be seen/.test(a.what)), 'the terminals to be seen');
  const { result } = await api.does('power', 'wake', null, { in_s: 60, session: 't1', text: 'look again' });
  assert.equal(result.session_id, s.id);
  assert.deepEqual((await api.group('power')).asked, [result]);
  assert.equal((await api.refuses('power', 'wake', null, { in_s: 60, session: 't7', text: 'x' })).code, 'no_agent_here');
  const { cursor } = await api.get('/v1/sessions');
  clock.ahead = 61 * S;
  core.sessions.now = () => Date.now() + clock.ahead;
  await until(() => tabs.ran.some((r) => r[0] === 'send'), 'the message');
  await until(async () => (await api.group('power')).asked.length === 0, 'it to be over');
  await until(async () => (await api.get(`/v1/events?after=${cursor}`)).events.some((e) => e.type === 'group.changed' && e.data.group === 'power'), 'the word that it changed');
  assert.equal((await api.group('power/host?mode=aggressive')).suspendable, false);
  assert.equal((await api.wrong('power/host?mode=lazy')).code, 'bad_request');
  assert.ok((await api.group('power/log')).answers.length >= 1);
});
