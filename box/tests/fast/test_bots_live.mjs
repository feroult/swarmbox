// The turn as it is written, for who listens (container/bots/goals/live.mjs), and which runs of a routine are one row (runs.mjs).
import { test } from 'node:test';
import { Live } from '../../container/bots/goals/live.mjs';
import { fold } from '../../container/bots/goals/runs.mjs';
import { assert, fs, path, tempDir } from '../support/core/kit.mjs';

function world(t) {
  const dir = tempDir(t);
  const w = { live: new Live(), running: [] };
  w.turn = (turn) => { const file = path.join(dir, turn); fs.writeFileSync(file, ''); w.running.push({ thread: 'main', turn, file }); return file; };
  w.write = (turn, ...seqs) => fs.appendFileSync(path.join(dir, turn), seqs.map((seq) => `${JSON.stringify({ seq, t: 1, type: 'say', text: `${turn}${seq}` })}\n`).join(''));
  w.look = () => w.live.look(w.running);
  /** All a listener gets from where it is. */
  w.hears = (at) => { const got = []; for (;;) { const o = w.live.since(at); at = o.n; if (!o.live) return { at, got }; got.push([o.live.turn_id, o.live.whole, o.live.events.map((e) => e.data.text)]); } };
  return w;
}

test('who comes gets each turn whole and then what is new, nothing twice; the turns do not mix', (t) => {
  const w = world(t);
  w.turn('a');
  w.turn('b');
  assert.equal(w.look(), false, 'nothing was written');
  assert.deepEqual(w.hears(null).got, []);
  w.write('a', 1, 2);
  assert.equal(w.look(), true);
  const first = w.hears(null);
  assert.deepEqual(first.got, [['a', true, ['a1', 'a2']]]);
  w.write('a', 3);
  w.write('b', 1);
  w.look();
  w.write('b', 2);
  w.look();
  w.write('a', 4);
  w.look();
  assert.deepEqual(w.hears(first.at).got, [['a', false, ['a3']], ['b', false, ['b1', 'b2']], ['a', false, ['a4']]]);
  const whole = w.live.since(null); // it got `a` whole, and meanwhile more is written
  w.write('a', 5);
  w.look();
  assert.deepEqual(w.hears(whole.n).got, [['b', true, ['b1', 'b2']], ['a', false, ['a5']]]);
});

test('a line that is not whole yet waits; one of before, or that is none, is passed over', (t) => {
  const w = world(t);
  const file = w.turn('a');
  w.write('a', 1, 1, 3, 2);
  fs.appendFileSync(file, 'odd\n{"seq":"9","type":"say"}\n{"seq":8}\n{no}\n{"seq":4,"t":1,"type":"say","te');
  w.look();
  const { at, got } = w.hears(null);
  assert.deepEqual(got, [['a', true, ['a1', 'a3']]]);
  fs.appendFileSync(file, 'xt":"end"}\n');
  w.running = [];
  w.look();
  assert.deepEqual(w.hears(at).got, [['a', false, ['end']]], 'its last words are read when it is over');
  assert.equal(w.live.turns.size, 0);
});

test('the runs that are one row, by their numbers or else as they are counted; one that failed is its own', () => {
  const run = (id, more = {}) => ({ id, source: 'schedule', automation: 'a1', state: 'done', quiet: true, summary: 'ok', ...more });
  const rows = (...runs) => fold(runs, new Set()).map((x) => [x.g.id, x.folded]);
  assert.deepEqual(rows(run('a'), run('b'), run('c'), run('d')), [['a', 0], ['d', 2]], 'without numbers');
  assert.deepEqual(rows(run('a', { run: 1 }), run('b', { run: 9 })), [['a', 0], ['b', 7]]);
  assert.deepEqual(rows(run('a', { run: 9 }), run('b', { run: 9 }), run('c', { run: 1 })), [['a', 0], ['c', 1]], 'numbers that do not grow say nothing');
  assert.deepEqual(rows(run('a'), run('b', { error: 'x', summary: '' }), run('c'), run('d', { state: 'failed' })), [['a', 0], ['b', 0], ['c', 0], ['d', 0]]);
});
