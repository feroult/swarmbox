// When something an agent waits for comes, by itself: the times of a cron expression (container/core/cron.mjs), what the hooks of an agent said folded into
// waits (container/core/waits.mjs), and what the machine says of who types in it (container/core/machine.mjs).
// Run with: node --test tests/fast/test_core_waits.mjs
import test from 'node:test';
import { nextOf } from '../../container/core/cron.mjs';
import { machineOf } from '../../container/core/machine.mjs';
import { fireOf, heardOf, phaseOf, waitsOfAgent } from '../../container/core/waits.mjs';
import { assert, fs, path, tempDir } from '../support/core/kit.mjs';

const at = (h, m, d = 14) => new Date(2026, 0, d, h, m).getTime(); // a Wednesday
const MIN = 60000;
const NONE = { monitors: {}, crons: {} };
const limits = { waitAwakeMs: 10 * MIN, waitWakeMs: 5 * MIN, waitWindowMs: MIN, waitMaxMs: 600 * MIN };

test('the next time of an expression, and none for one that is not of cron', () => {
  for (const [expression, want] of [
    ['* * * * *', at(12, 1)], ['0 * * * *', at(13, 0)], ['*/20 * * * *', at(12, 20)], ['5-59/30 * * * *', at(12, 5)], ['50/5 * * * *', at(12, 50)], ['0 9,18 * * *', at(18, 0)],
    ['0 0 * * *', at(0, 0, 15)], ['59 23 * * *', at(23, 59)], ['0 9 * * 7', at(9, 0, 18)], ['0 9 * * 0', at(9, 0, 18)], ['0 9 * * 5-7', at(9, 0, 16)], ['0 9 20 * 5', at(9, 0, 16)], ['0 0 1 3 *', new Date(2026, 2, 1).getTime()],
  ]) assert.equal(nextOf(expression, at(12, 0)), want, expression);
  for (const odd of ['', null, '* * * *', '60 * * * *', '50-70 * * * *', '* 20-24 * * *', '* * 0 * *', '* * * 13 *', '* * * * 1-8', '30-10 * * * *', '*/0 * * * *', 'a * * * *', '@daily', '0 0 31 2 *']) assert.equal(nextOf(odd, at(12, 0)), null, String(odd));
});

test('something at a time keeps the box near it, and one that comes again goes on to its next', () => {
  const cron = { schedule: '0 * * * *', recurring: true, next: at(12, 0), made: 0 };
  assert.deepEqual([fireOf(cron, at(11, 0)), fireOf(cron, at(12, 0)), fireOf({ ...cron, offset: 3 * MIN }, at(12, 3)), fireOf({ ...cron, recurring: false }, at(12, 0))], [at(12, 0), at(13, 0), at(13, 3), null]);
  const near = (now, w = {}) => phaseOf({ at: at(12, 0), ...w }, now, limits);
  assert.deepEqual(near(at(11, 0)), { keeps: null, next: at(12, 0) });
  assert.deepEqual(near(at(11, 59)), { keeps: at(12, 3), next: at(12, 0) });
  assert.deepEqual([near(at(12, 1)), near(at(12, 1), { cron })], [{ keeps: at(12, 3), next: null }, { keeps: at(12, 3), next: at(13, 0) }]);
  assert.deepEqual([near(at(14, 30)), near(at(14, 30), { cron })], [{ keeps: null, next: null }, { keeps: null, next: at(15, 0) }]);
});

test('something with no time keeps the box a while, then wakes it at the pace of who looks', () => {
  const T = at(12, 0);
  const phase = (after, w = {}) => { const p = phaseOf({ began: T, end: Infinity, every: null, ...w }, T + after * MIN, limits); return [p.keeps && (p.keeps - T) / MIN, p.next && (p.next - T) / MIN]; };
  assert.deepEqual([phase(5), phase(11), phase(15.5), phase(17)], [[10, null], [null, 15], [16, 20], [null, 20]]);
  assert.deepEqual([phase(11, { every: 20 * MIN }), phase(31, { every: 20 * MIN })], [[null, 30], [50, 50]], 'one that looks every 20 minutes is woken as often, for as long');
  assert.deepEqual([phase(5, { end: T + 6 * MIN }), phase(7, { end: T + 6 * MIN }), phase(12, { end: T + 14 * MIN })], [[6, null], [null, null], [null, null]]);
  assert.deepEqual([phase(700), phase(700, { source: 'asked', end: T + 1000 * MIN })[1] > 700], [[null, null], true], 'only what a person asked for goes past the most');
});

test('the monitors and the prompts of an agent, as its hooks say them', () => {
  const now = at(12, 0);
  let h = heardOf(NONE, { monitor: { id: 'm1', lasts_ms: MIN } }, now);
  h = heardOf(h, { monitor: { id: 'm2' } }, now + 1);
  assert.deepEqual(waitsOfAgent(h, now).map((w) => [w.what, w.began, w.end]), [['waits on its monitor m1', now, now + MIN], ['waits on its monitor m2', now + 1, Infinity]]);
  assert.deepEqual(heardOf(h, { monitors: ['m2', 'm3'] }, now + 5).monitors, { m2: { since: now + 1, end: null }, m3: { since: now + 5, end: null } }, 'one that is there is as old as it was');
  h = heardOf(NONE, { cron: { id: 'a', schedule: '0 * * * *', recurring: true, next: at(13, 2) } }, now);
  h = heardOf(h, { cron: { id: 'b', schedule: '30 * * * *', recurring: true, next: null } }, now);
  assert.deepEqual(waitsOfAgent(h, at(14, 10)).map((w) => w.at), [at(15, 2), at(14, 30)], 'the delay the agent gave it goes on');
  assert.deepEqual(waitsOfAgent(heardOf(h, { uncron: 'a' }, now), now).map((w) => w.at), [at(12, 30)]);
  assert.deepEqual(waitsOfAgent(h, now + 40 * 86400000), [], 'the agent ends one that comes again after a month');
});

test('a wakeup is of the one prompt that had none', () => {
  const now = at(12, 0);
  const known = heardOf(NONE, { cron: { id: 'old', schedule: '0 18 * * *', recurring: false, next: at(18, 0) } }, now);
  assert.deepEqual(heardOf(known, { wakeup: now - 1 }, now), known, 'one that is past is none');
  const loop = (id) => ({ id, schedule: '20 12 * * *', recurring: false, loop: true });
  const h = heardOf(heardOf(known, { wakeup: at(12, 21) }, now), { crons: [loop('old'), loop('new')] }, now);
  assert.deepEqual([h.crons.old.next, h.crons.new.next, Object.keys(h.crons)], [at(18, 0), at(12, 21), ['old', 'new']]);
  assert.deepEqual(waitsOfAgent(h, now).map((w) => w.what), ['has a prompt at a time (old)', 'goes on by itself at a time']);
  assert.deepEqual(heardOf(NONE, { crons: [loop('x')] }, now).crons.x.next, at(12, 20));
});

test('who typed last is the latest of all the terminals, and one that was only opened is nobody', (t) => {
  const pts = tempDir(t);
  const { typed } = machineOf({ pts });
  const soon = Math.floor(Date.now() / 1000) + 1000;
  const read = (n, when) => { const f = path.join(pts, n); fs.writeFileSync(f, ''); fs.utimesSync(f, when, when); };
  read('ptmx', soon + 900);
  read('0', soon - 1000);
  assert.equal(typed(), null);
  read('1', soon + 60);
  read('2', soon);
  assert.equal(typed(), (soon + 60) * 1000);
  assert.equal(machineOf({ pts: '/nowhere' }).typed(), null);
});
