// What the bots tell the core about the power of the box (container/bots/power.mjs), with a core that keeps what it is asked.
import { test } from 'node:test';
import { createPower } from '../../container/bots/power.mjs';
import { assert } from '../support/api/kit.mjs';

const T0 = Date.parse('2026-12-07T12:00:00Z');

function world() {
  const w = { at: T0, turns: [], routines: [], asked: [], away: false, lines: [] };
  const core = { async ask(where, { action, target, args }) { if (w.away) throw Object.assign(new Error('away'), { code: 'unavailable' }); w.asked.push([action, target, args.for_s || args.at || null]); }, close() {} };
  const power = createPower({ core, now: () => w.at, log: (l) => w.lines.push(l), bots: () => [{ turns: [], routines: [] }, { turns: w.turns, routines: w.routines }] });
  w.look = async (ms = 5000) => { w.at += ms; w.asked = []; await power.look(); return w.asked; };
  return w;
}

test('the box is held while a turn of a bot is not over, said again in time, and let go after it', async () => {
  const w = world();
  assert.deepEqual(await w.look(), []);
  w.turns = [{ state: 'done' }, { state: 'queued' }];
  assert.deepEqual(await w.look(), [['hold', 'bots:work', 120]]);
  assert.deepEqual(await w.look(), []);
  w.turns = [{ state: 'waiting' }];
  assert.deepEqual(await w.look(60000), [['hold', 'bots:work', 120]]);
  w.turns = [{ state: 'failed' }];
  assert.deepEqual(await w.look(), [['release', 'bots:work', null]]);
  assert.deepEqual(await w.look(), []);
});

test('the box wakes for the first of the routines that are active, and for none when there is none', async () => {
  const w = world();
  const at = (min) => new Date(T0 + min * 60000).toISOString();
  w.routines = [{ state: 'active', next_at: at(30) }, { state: 'paused', next_at: at(5) }, { state: 'active', next_at: null }, { state: 'active', next_at: at(20) }];
  assert.deepEqual(await w.look(), [['wake', 'bots:schedule', at(20)]]);
  assert.deepEqual(await w.look(), []);
  w.routines[3].next_at = at(40);
  assert.deepEqual(await w.look(), [['wake', 'bots:schedule', at(30)]]);
  assert.deepEqual(await w.look(31 * 60000), [], 'one that is due is not asked for: the box is awake');
  w.routines = [];
  assert.deepEqual(await w.look(), [['release', 'bots:schedule', null]]);
});

test('a core that was away is told everything again, and its absence is logged once', async () => {
  const w = world();
  w.turns = [{ state: 'working' }];
  w.routines = [{ state: 'active', next_at: '2026-12-07T13:00:00.000Z' }];
  await w.look();
  w.away = true;
  await w.look(60000);
  await w.look(60000);
  assert.equal(w.lines.length, 1);
  w.away = false;
  assert.deepEqual((await w.look()).map((a) => a[0]), ['hold', 'wake']);
});
