// The exact edges of the power rules (container/core/power.mjs): each limit on both sides of it, by a clock of its own. The rules themselves: test_core_power.mjs.
import { test } from 'node:test';
import { Power } from '../../container/core/power.mjs';
import { AUTHOR, assert, tempDir } from '../support/core/kit.mjs';

const S = 1000;
const MIN = 60 * S;
const DAY = 1440 * MIN;
const T0 = Date.UTC(2026, 11, 7, 12, 0, 20);
const request = { author: { ...AUTHOR, client: 'cli' } };
const refused = { code: 'bad_request' };
const page = {};
const front = (what, quiet = false) => ({ state: 'foreground', what, quiet });

function world(t, { dir = tempDir(t), env = {}, at = T0, run = 'one' } = {}) {
  const w = { dir, at, used: 0, typed: null, slept: 0, born: { 77: 'b77' }, agents: [], known: true, works: [], said: [], told: [], lines: [] };
  w.power = new Power({
    env, dir, run, now: () => w.at, wait: async (ms) => { w.at += ms; },
    machine: { used: () => w.used, typed: () => w.typed, slept: () => w.slept, born: (pid) => w.born[pid] || null, sync: async () => {} },
    agents: () => w.agents, known: () => w.known, works: () => w.works, told: (e) => w.told.push(e), log: (l) => w.lines.push(l),
    say: async (session, text) => { w.said.push(text); },
  });
  w.agent = (state, more = {}) => ({ session: 'ses_a', tab: 't3', title: 'The till', state, stuck: false, tasks: 0, ...more });
  /** What keeps it awake at `at`, with a mark of the processor that is fresh: the look itself takes no time. */
  w.awakeAt = async (at, mode) => { w.at = at; w.power.cpu = { at: at - 10 * S, used: w.used }; return (await w.power.look(mode)).awake.map((a) => a.kind); };
  return w;
}

test('the limits of each mode, and what the box may set over them', (t) => {
  const of = (env, ...a) => { const l = world(t, { env }).power.limits(...a); return [l.graceMs, l.humanMs, l.foregroundMs, l.trafficMs, l.waitAwakeMs].map((ms) => ms / MIN); };
  assert.deepEqual(of({}, 'conservative'), [10, 30, 60, 30, Infinity]);
  assert.deepEqual(of({}), [2, 10, 30, 10, 30]);
  assert.deepEqual(of({}, 'aggressive'), [1, 5, 10, 5, 0]);
  assert.deepEqual(of({ SWARMBOX_POWER_GRACE_S: '0', SWARMBOX_POWER_HUMAN_IDLE_S: '-60', SWARMBOX_POWER_TRAFFIC_IDLE_S: 'soon' }), [0, 10, 30, 10, 30]);
  const waits = (env, min) => { const l = world(t, { env }).power.limits('balanced', min); return [l.waitWakeMs, l.waitWindowMs, l.waitMaxMs].map((ms) => ms / MIN); };
  assert.deepEqual(waits({}), [15, 2, 360]);
  assert.deepEqual([waits({}, 60), waits({}, 86400)].map((x) => x[0]), [1, 1440]);
  assert.deepEqual([waits({ SWARMBOX_POWER_WAIT_WAKE_S: '60' }), waits({ SWARMBOX_POWER_WAIT_WAKE_S: '59' })].map((x) => x[0]), [1, 15]);
  for (const min of [59, 86401, NaN]) assert.throws(() => waits({}, min), refused);
  const cores = (v) => world(t, { env: { SWARMBOX_POWER_CPU_BUSY: v } }).power.limits().cores;
  assert.deepEqual([cores('0'), cores('2'), cores('-1'), cores('x')], [0, 2, 0.25, 0.25]);
});

test('the mark of the processor counts from five seconds to a quarter of an hour; any other is measured for a second', async (t) => {
  const w = world(t);
  const measured = async (age, was = 0) => {
    w.used = 1000;
    w.power.cpu = { at: w.at - age, used: was };
    const from = w.at;
    const cores = await w.power.cores();
    return [w.at - from, cores];
  };
  assert.deepEqual(await measured(5 * S), [0, 0.2]);
  assert.deepEqual(await measured(5 * S - 1), [S, 0]);
  assert.deepEqual(await measured(15 * MIN), [0, 1000 / (15 * MIN)]);
  assert.deepEqual(await measured(15 * MIN + 1), [S, 0]);
  assert.deepEqual(await measured(10 * S, 1000), [0, 0], 'the same mark: it did nothing');
  assert.deepEqual(await measured(10 * S, 1001), [S, 0], 'a count that went back is of another start');
  w.used = null;
  assert.equal(await w.power.cores(), 0);
  w.used = 2500;
  const busy = async (used) => { w.power.cpu = { at: w.at - 10 * S, used: 0 }; w.used = used; return (await w.power.look()).awake.map((a) => a.kind); };
  assert.deepEqual([await busy(2500), await busy(2501)], [[], ['job']], 'a quarter of a core is not busy yet');
});

test('a person counts until the very end of the limit, and no longer', async (t) => {
  const w = world(t);
  w.typed = T0;
  assert.deepEqual([await w.awakeAt(T0 + 10 * MIN - 1), await w.awakeAt(T0 + 10 * MIN)], [['human'], []]);
  w.typed = null;
  w.at = T0;
  w.power.presence(page, front('client'));
  assert.deepEqual([await w.awakeAt(T0 + 30 * MIN - 1), await w.awakeAt(T0 + 30 * MIN)], [['human'], []]);
  w.power.presence(page, null);
  w.at = T0;
  w.power.presence(page, front('preview', true));
  assert.deepEqual(await w.awakeAt(T0 + 1), [], 'a preview that asks by itself');
  w.at = T0;
  w.power.presence(page, { ...front('preview'), state: 'background' });
  assert.deepEqual(await w.awakeAt(T0 + 1), [], 'a preview behind another page');
  w.at = T0;
  w.power.presence(page, front('preview'));
  assert.deepEqual([await w.awakeAt(T0 + 10 * MIN - 1), await w.awakeAt(T0 + 10 * MIN)], [['human'], []]);
});

test('a person is before the box for five minutes after the last hand on it', async (t) => {
  const w = world(t);
  const here = async (at) => { await w.awakeAt(at); return (await w.power.state()).here; };
  w.typed = T0;
  assert.deepEqual([await here(T0 + 5 * MIN - 2 * S), await here(T0 + 5 * MIN)], [true, false]);
  w.typed = null;
  w.power.presence(page, front('client', true));
  assert.equal(await here(T0), false, 'open, and never used');
  w.at = T0;
  w.power.presence(page, front('client'));
  assert.deepEqual([await here(T0 + 5 * MIN - 2 * S), await here(T0 + 5 * MIN)], [true, false]);
});

test('what may be asked: from one second to a week, a time within a month, a text of two thousand', async (t) => {
  const w = world(t);
  w.agents = [w.agent('idle')];
  const until = (s) => Date.parse(w.power.hold('h', { for_s: s }, request).until) - T0;
  assert.deepEqual([until(1), until(7 * 86400)], [S, 7 * DAY]);
  for (const s of [0.9, 7 * 86400 + 1]) assert.throws(() => until(s), refused);
  const wake = (at, more = {}) => Date.parse(w.power.wake('w', { at: new Date(at).toISOString(), ...more }, request).at);
  assert.equal(wake(T0 + 30 * DAY), T0 + 30 * DAY);
  assert.equal(wake(T0 - 60 * MIN + 1000), T0 - 60 * MIN + 1000, 'asked by who was asleep at the time');
  for (const at of [T0 + 30 * DAY + 1, T0 - 60 * MIN]) assert.throws(() => wake(at), refused);
  assert.equal(w.power.wake('w', { in_s: 5, session: 'ses_a', text: 'x'.repeat(2000) }, request).text.length, 2000);
  assert.throws(() => w.power.wake('w', { in_s: 5, session: 'ses_a', text: 'x'.repeat(2001) }, request), refused);
  assert.throws(() => w.power.hold('n'.repeat(65), { for_s: 5 }, request), refused);
  assert.equal(w.power.hold('n'.repeat(64), { for_s: 5 }, request).id.length, 64);
  for (const pid of [78, 7.7, '77']) assert.throws(() => w.power.waitOn('p', { why: 'x', pid }, request), refused);
  const waits = ['ses_a', 't3', 't9', null].map((session) => w.power.waitOn('p', { why: 'x', session }, request).session_id);
  assert.deepEqual(waits, ['ses_a', 'ses_a', null, null], 'a shell without an agent may wait too');
  assert.equal(Date.parse(w.power.waitOn('p', { why: 'x' }, request).until), T0 + 120 * MIN);
});

test('a message is said at its time and not before, and dropped only when more than an hour late', async (t) => {
  const w = world(t);
  w.agents = [w.agent('idle')];
  w.power.wake('w', { in_s: 300, session: 'ses_a', text: 'go on' }, request);
  assert.deepEqual([await w.awakeAt(T0 + 3 * MIN - 1), await w.awakeAt(T0 + 3 * MIN)], [[], ['hold']], 'awake two minutes before');
  w.at = T0 + 5 * MIN - 1;
  await w.power.tick();
  assert.deepEqual(w.said, []);
  w.at += 1;
  await w.power.tick();
  assert.deepEqual(w.said, ['go on']);
  w.agents = [w.agent('waiting')];
  w.at = T0;
  w.power.wake('w', { in_s: 1, session: 'ses_a', text: 'late' }, request);
  w.at = T0 + S + 60 * MIN;
  await w.power.tick();
  assert.equal(w.power.asked.size, 1);
  w.at += 1;
  await w.power.tick();
  assert.equal(w.power.asked.size, 0);
  assert.match(w.lines.at(-1), /its session was never free/);
});

test('a message whose session is not there yet says so, and one asked again under its name tells its reason again', async (t) => {
  const w = world(t);
  w.agents = [w.agent('idle')];
  const ask = () => w.power.wake('w', { in_s: 1, session: 'ses_a', text: 'go on' }, request);
  ask();
  w.known = false;
  w.agents = [];
  w.at += 2 * S;
  await w.power.tick();
  w.agents = [w.agent('working')];
  await w.power.tick();
  assert.deepEqual(w.power.release(null), { released: ['w'] });
  ask();
  w.at += 2 * S;
  await w.power.tick();
  assert.deepEqual(w.lines.map((l) => l.split('session is ')[1]), ['not there yet', 'working', 'working']);
});

test('it slept when a clock is more than five seconds ahead, or a look comes more than a minute late', (t) => {
  const w = world(t);
  const noticed = (slept, passed) => { w.slept += slept; w.at += passed; return Boolean(w.power.notice()); };
  assert.deepEqual([noticed(5 * S, 5 * S), noticed(5 * S + 1, 5 * S)], [false, true]);
  assert.equal(noticed(0, 10 * MIN), false, 'nobody looks at the clocks yet');
  w.power.timer = 1;
  assert.deepEqual([noticed(0, 65 * S), noticed(0, 65 * S + 1)], [false, true]);
  w.slept = null;
  assert.equal(w.power.notice(), false, 'a machine that does not say');
  w.slept = DAY;
  assert.equal(w.power.notice(), false, 'nor is its first word a sleep');
  assert.equal(w.told.length, 2);
});

test('the box started again: what an agent said of itself is gone, how it slept is not; the core alone: all is kept', async (t) => {
  const w = world(t);
  w.agents = [w.agent('idle', { tasks: 1 })];
  w.power.hears('ses_a', { own: 'c', pid: 77, monitor: { id: 'm', lasts_ms: null } });
  await w.power.look();
  w.power.resumed(T0 - DAY);
  const kept = (run) => { const { power } = world(t, { dir: w.dir, run }); return [Object.keys(power.heard), Object.keys(power.guessed), power.lastSleep.from]; };
  assert.deepEqual(kept('one'), [['ses_a'], ['ses_a'], T0 - DAY]);
  assert.deepEqual(kept('two'), [[], [], T0 - DAY]);
  const { last_sleep: last } = await w.power.state();
  assert.equal(Date.parse(last.from), T0 - DAY);
});

test('an agent that is gone, or whose program is, waits on nothing; while the agents cannot be seen nothing is forgotten', (t) => {
  const w = world(t);
  const hears = () => { w.agents = [w.agent('idle')]; w.power.hears('ses_a', { own: 'c', pid: 77, monitor: { id: 'm', lasts_ms: null } }); };
  const left = () => { w.power.prune(); return Object.keys(w.power.heard).length; };
  hears();
  w.agents = [];
  w.known = false;
  assert.equal(left(), 1);
  w.known = true;
  assert.equal(left(), 0);
  hears();
  w.born[77] = 'another';
  assert.equal(left(), 0, 'its number is of another program now');
});

test('when to ask again: what is left of the grace, from a second to a minute', async (t) => {
  const w = world(t);
  const after = async (ms) => { await w.awakeAt(T0); w.at = T0 + ms; w.power.cpu = { at: w.at - 10 * S, used: 0 }; const e = await w.power.look(); return [e.may, e.recheckS]; };
  assert.deepEqual(await after(30 * S), [false, 60]);
  assert.deepEqual(await after(61.5 * S), [false, 59]);
  assert.deepEqual(await after(120 * S - 1), [false, 1]);
  assert.deepEqual(await after(120 * S), [true, 60]);
  w.power.quiet = w.at + DAY; // a clock that was set back
  assert.equal((await w.power.look()).quiet, w.at);
});

test('the nearest of the times is the one told, and the last two hundred answers are kept', async (t) => {
  const w = world(t);
  w.agents = [w.agent('idle')];
  w.power.wake('far', { in_s: 5000 }, request);
  w.power.wake('near', { in_s: 1000, session: 'ses_a', text: 'x' }, request);
  w.power.wake('mid', { in_s: 3000 }, request);
  assert.equal((await w.power.look()).next.at, T0 + 1000 * S);
  for (let i = 0; i < 201; i += 1) w.power.sent(`c${i}`, {});
  assert.deepEqual([w.power.answers.length, w.power.answers[0].call], [200, 'c1']);
});

test('what is told of all this: who, until when, when again, in words', async (t) => {
  const w = world(t);
  w.agents = [w.agent('working', { tasks: 1 }), { ...w.agent('idle', { tasks: 1 }), session: 'ses_b' }, { ...w.agent('idle', { tasks: 2 }), session: 'ses_c' }];
  w.known = false;
  w.power.waitOn('ci', { why: 'the CI', session: 'ses_a' }, request);
  w.power.waitOn('any', { why: 'a file' }, request);
  w.power.hold('h', { for_s: 9000 }, request);
  w.power.hears('ses_b', { own: 'c', monitor: { id: 'm', lasts_ms: null } });
  const { awake, limits } = await w.power.look();
  const told = awake.map((a) => [a.kind, a.what, a.session_id, a.until && (Date.parse(a.until) - T0) / MIN]);
  assert.equal(limits.waitAwakeMs, 30 * MIN);
  assert.deepEqual(told.slice(0, 5), [
    ['agent', 'the agents cannot be seen', null, null], ['agent', 'The till works', 'ses_a', null], ['hold', 'cli: asked for it', null, 150],
    ['wait', 'cli: the CI', 'ses_a', 30], ['wait', 'cli: a file', null, 30]]);
  assert.match(told[5][1], /^The till /);
  assert.deepEqual(told.slice(6).map((x) => x.slice(1, 3)), [['The till waits on 1 task of its own', 'ses_b'], ['The till waits on 2 tasks of its own', 'ses_c']]);
  assert.deepEqual(w.power.guessed, {}, 'since when is not written down while they cannot be seen');
  assert.equal((await w.power.look('conservative')).awake.find((a) => a.what === 'cli: a file').until, new Date(T0 + S + 120 * MIN - S).toISOString().replace('.000Z', '.000Z'));
  w.agents = [];
  w.known = true;
  w.power.release(null);
  w.power.waitOn('any', { why: 'a file', for_s: 7200 }, request);
  const from = w.at;
  const one = async () => { await w.awakeAt(w.at); const s = await w.power.state(); return [s.may_sleep, s.quiet_since && Date.parse(s.quiet_since), s.asked.map((a) => a.at && (Date.parse(a.at) - from) / MIN)]; };
  assert.deepEqual(await one(), [false, null, [null]], 'awake for it now');
  w.at = from + 31 * MIN;
  assert.deepEqual(await one(), [false, from + 31 * MIN, [45]]);
  w.at = from + 120 * MIN;
  assert.deepEqual((await one())[2], [], 'over at its very end');
});
