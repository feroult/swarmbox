// The view of a bot as numbered changes (container/bots/view.mjs): in which order they are told, and from where a client can go on.
import { test } from 'node:test';
import { View } from '../../container/bots/view.mjs';
import { assert } from '../support/bots/kit.mjs';

test('a turn is there before the thread that names it, and goes after it', () => {
  const v = new View('b');
  const told = [];
  let n = 0;
  v.read(() => { const { n: now, changes } = v.since(n); n = now; told.push(changes.map((c) => `${c.value ? '+' : '-'}${c.id}`)); });
  v.set([['thread', 't', { turns: ['a'] }], ['turn', 'a', { x: 1 }]]);
  v.set([['thread', 't', { turns: ['a'] }], ['turn', 'a', { x: 1 }]]);
  v.set([['thread', 't', { turns: ['b'] }], ['turn', 'b', { x: 1 }]]);
  assert.deepEqual(told, [['+a', '+t'], ['+b', '+t', '-a']], 'and nothing when nothing changed');
});

test('a client goes on from any change that is kept, some at a time; from an older one, or one that never was, it takes the whole', () => {
  const v = new View('b');
  assert.deepEqual(v.since(0), { n: 0, changes: [] });
  for (let i = 1; i <= 1300; i++) v.set([['bot', 'b', i]]);
  const oldest = v.changes[0].n;
  assert.ok(oldest > 1 && v.changes.length >= 1000);
  const { n, changes } = v.since(oldest - 1);
  assert.deepEqual([changes[0].value, n], [oldest, oldest - 1 + changes.length]);
  assert.equal(v.since(n).changes[0].value, n + 1);
  assert.deepEqual(v.since(1300), { n: 1300, changes: [] });
  for (const from of [oldest - 2, 1301, null]) assert.deepEqual([v.since(from).n, v.since(from).view.bot], [1300, 1300], String(from));
});
