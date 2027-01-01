// The order of the Studio's agent list as a page has it (app/layout.js, box/docs/sidebar-order.md): what is new goes at the end, what is gone leaves without
// moving anything else, a move is mended, and two pages that change it at once lose nothing.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { MAX_GROUPS, createKeeper, createLayout } from '../../app/layout.js';

const row = (session, root, state = 'idle') => ({ session, address: session, created_ms: 1, repo: { root, name: root }, status: { state } });
const [a1, b1, a2] = [row('s1', '/w/a'), row('s2', '/w/b'), row('s3', '/w/a')];
const three = () => { const l = createLayout(); l.sync([a1, b1, a2]); return l; };
const clocks = (l, T) => Object.fromEntries(Object.entries(l.get().seen).map(([k, v]) => [k, T - v]));

test('new groups and cards go at the end, and the same again is no change', () => {
  const l = three();
  assert.deepEqual([l.get().groups, l.get().cards, l.sync([a1, b1, a2])], [['repo:/w/a', 'repo:/w/b'], { 'repo:/w/a': ['s1', 's3'], 'repo:/w/b': ['s2'] }, false]);
});

test('a move names what it moves; what it does not know is dropped and what it forgot stays after', () => {
  const l = three();
  assert.ok(l.patch({ groups: ['repo:/w/b', 'nope'], cards: { 'repo:/w/a': ['zz', 's3'] } }));
  assert.deepEqual([l.get().groups, l.get().cards['repo:/w/a']], [['repo:/w/b', 'repo:/w/a'], ['s3', 's1']]);
  assert.equal(l.patch({ groups: ['repo:/w/b'], cards: { 'repo:/w/none': ['s1'] } }), false);
});

test('a group that empties keeps its place, and a card of a session that is still there too', () => {
  const l = three();
  l.sync([b1], (k) => k === 's3'); // s1 is closed, s3 is parked
  assert.deepEqual([l.get().groups, l.get().cards], [['repo:/w/a', 'repo:/w/b'], { 'repo:/w/a': ['s3'], 'repo:/w/b': ['s2'] }]);
  l.sync([b1, row('s4', '/w/a')], (k) => k === 's3');
  assert.deepEqual(l.get().cards['repo:/w/a'], ['s3', 's4']);
  l.sync([row('s3', '/w/b'), b1]); // it goes on in another repository
  assert.deepEqual(l.get().cards, { 'repo:/w/b': ['s2', 's3'] });
});

test('folds, colours of a wrong shape and choices nobody offers are left out', () => {
  const l = three();
  l.patch({ collapsed: { 'repo:/w/a': true, 'repo:/w/none': true, 'repo:/w/b': 'yes' }, folded: { s1: true, s3: false, zz: true }, prefs: { fold_after_min: 7, density: 'x' } });
  assert.deepEqual([l.get().collapsed, l.get().folded], [['repo:/w/a'], { s1: true, s3: false }]);
  l.sync([a1, b1, row('s3', '/w/a', 'working')]); // kept awake, and at work again: back to the tide
  assert.deepEqual(l.get().folded, { s1: true });
  assert.equal(l.patch({ prefs: { fold_after_min: 5, density: 'focus' } }), true);
  const odd = createLayout({ groups: ['g', 'g', 7], cards: { g: 'x', h: ['k'] }, collapsed: ['g', 'gone'], folded: { k: 'yes', j: true }, accents: { g: 2, x: 9 }, seen: { k: 5, j: 'x' } }).get();
  assert.deepEqual([odd.groups, odd.cards, odd.collapsed, odd.folded, odd.accents, odd.seen], [['g'], { h: ['k'] }, ['g'], { j: true }, { g: 2 }, { k: 5 }]);
});

test('a project takes the color and the drawing the user gives it, and one on screen that had the color takes its old one', () => {
  const l = three();
  const { 'repo:/w/a': a, 'repo:/w/b': b } = l.get().accents;
  assert.equal(l.patch({ accents: { 'repo:/w/a': b, 'repo:/w/none': 1 }, icons: { 'repo:/w/a': 'cloud', 'repo:/w/b': 'nothing' } }), true);
  assert.deepEqual([l.get().accents, l.get().icons], [{ 'repo:/w/a': b, 'repo:/w/b': a }, { 'repo:/w/a': 'cloud' }]);
  l.patch({ icons: { 'repo:/w/a': null }, prefs: { group_by: 'state' } });
  assert.deepEqual([l.get().icons, createLayout(l.get()).get().prefs.group_by], [{}, 'state']);
});

test('a clock only goes forward, one of the future is refused, and it leaves with its card', () => {
  const [l, T] = [three(), Date.now()];
  l.patch({ seen: { s1: T - 5000, zz: T, s2: 'x', s3: T + 2 * 3600000 }, woke: { s1: T - 9000 } });
  assert.equal(l.patch({ seen: { s1: T - 9000 } }), false);
  assert.deepEqual([clocks(l, T), Object.keys(l.get().woke)], [{ s1: 5000 }, ['s1']]);
  l.patch({ woke: { s1: null } });
  assert.deepEqual(l.get().woke, {});
  l.sync([b1]);
  assert.deepEqual(l.get().seen, {});
});

test('each group on screen has a colour of its own while there are enough, and keeps it', () => {
  const l = createLayout();
  const six = Array.from({ length: 6 }, (_, i) => row(`c${i}`, `/w/c${i}`));
  l.sync(six);
  const was = l.get().accents;
  assert.equal(new Set(Object.values(was)).size, 6);
  l.patch({ groups: l.get().groups.reverse() });
  l.sync([...six.slice(1), row('n', '/w/new')]);
  assert.ok(Object.keys(was).slice(1).every((g) => l.get().accents[g] === was[g]));
  assert.equal(l.get().accents['repo:/w/new'], was['repo:/w/c0']);
});

test('past the most groups the earliest with nobody in them go', () => {
  const l = createLayout();
  for (let i = 0; i < MAX_GROUPS + 3; i++) l.sync([row(`t${i}`, `/w/g${i}`)]);
  const { groups } = l.get();
  assert.deepEqual([groups.length, groups[0]], [MAX_GROUPS, 'repo:/w/g3']);
});

/** What the box keeps, as its core does: a write over an older one is refused. */
function box() {
  const b = { revision: 0, value: null, writes: 0 };
  b.page = (more = {}) => createKeeper({
    read: async () => ({ revision: b.revision, value: structuredClone(b.value) }), saveMs: 0,
    write: async (revision, value) => {
      if (revision !== b.revision) throw Object.assign(new Error('meanwhile'), { data: { error: 'changed_meanwhile' } });
      b.writes += 1;
      Object.assign(b, { revision: revision + 1, value: structuredClone(value) });
      return b.revision;
    }, ...more,
  });
  return b;
}
const settled = () => new Promise((ok) => { setTimeout(ok, 10); });

test('two pages that change it at once lose nothing, and each hears of the other', async () => {
  const b = box();
  let heard = 0;
  const [p, q] = [b.page(), b.page({ changed: () => { heard += 1; } })];
  p.sync([a1]); // not read yet: nothing is written over what the box has
  await settled();
  assert.equal(b.revision, 0);
  await Promise.all([p.load(), q.load()]);
  for (const x of [p, q]) x.sync([a1, b1, a2]);
  await settled();
  assert.deepEqual(await Promise.all([p.patch({ folded: { s1: true } }), q.patch({ groups: ['repo:/w/b'] })]), [true, true]);
  assert.deepEqual([b.value.folded, b.value.groups], [{ s1: true }, ['repo:/w/b', 'repo:/w/a']]);
  await q.heard();
  await q.heard();
  await p.heard();
  assert.deepEqual([p.layout.get(), heard <= 1], [q.layout.get(), true]);
});

test('a move the box does not take is said and undone on the page, and does not stop the next one', async () => {
  const b = box();
  let down = true;
  const p = b.page({ changed: () => p.sync([a1, b1]), write: async (r, value) => { if (down) throw new Error('away'); b.value = value; return r + 1; } });
  await p.load();
  p.layout.sync([a1, b1]);
  assert.equal(await p.patch({ folded: { s1: true } }), false);
  assert.deepEqual([p.layout.get().folded, p.layout.get().groups.length], [{}, 2]);
  down = false;
  assert.equal(await p.patch({ folded: { s2: true } }), true);
  assert.deepEqual(b.value.folded, { s2: true });
});

test('what the page notes by itself is not told as asked for, and goes later when it failed', async () => {
  const wrote = [];
  let fails = true;
  const k = createKeeper({ read: async () => ({ revision: 'r1', value: null }), saveMs: 1, write: async (r, v, { asked }) => { wrote.push(asked); if (fails) throw new Error('away'); return 'r2'; } });
  await k.load();
  k.sync([a1]);
  await new Promise((ok) => { setTimeout(ok, 10); });
  fails = false;
  k.sync([a1]); // the same again: what is not kept yet goes now
  await new Promise((ok) => { setTimeout(ok, 10); });
  await k.patch({ seen: { s1: Date.now() - 60000 } });
  await k.patch({ prefs: { fold_after_min: 5, density: 'focus' } });
  assert.deepEqual(wrote, [false, false, false, true]);
});

test('a move of the person does not wait behind a quiet save that the box does not answer, and both are kept', async () => {
  const b = box();
  const asks = [];
  let wake = () => {};
  const away = new Promise((r) => { wake = r; });
  const p = b.page({ quietMs: 5, write: async (r, value, { asked }) => {
    asks.push(asked);
    await away;
    if (r !== b.revision) throw Object.assign(new Error('meanwhile'), { data: { error: 'changed_meanwhile' } });
    Object.assign(b, { revision: r + 1, value: structuredClone(value) });
    return b.revision;
  } });
  await p.load();
  p.sync([a1]);
  await settled();
  const moved = p.patch({ folded: { s1: true } }); // its card is on the page already: a move of the person, behind what the page saves
  await new Promise((ok) => { setTimeout(ok, 30); });
  assert.deepEqual(asks, [false, true], 'asked of the box at once, so the page can tell of it');
  wake();
  assert.equal(await moved, true);
  assert.deepEqual([b.value.folded, b.value.groups], [{ s1: true }, ['repo:/w/a']]);
});

test('a change of another page heard while this one saves is read once it has saved', async () => {
  const b = box();
  let go = () => {};
  const held = new Promise((r) => { go = r; });
  const p = b.page({ write: async (r, value) => { b.value = value; b.revision = r + 1; await held; return r + 1; } });
  await p.load();
  const saved = p.patch({ prefs: { density: 'focus' } });
  await new Promise((r) => setImmediate(r));
  b.value = { ...b.value, prefs: { ...b.value.prefs, fold_after_min: 60 } }; // the other page, on top of it
  b.revision += 1;
  await p.heard();
  go();
  await saved;
  await settled();
  assert.deepEqual([p.layout.get().prefs.density, p.layout.get().prefs.fold_after_min], ['focus', 60]);
});

test('an answer older than what this page wrote meanwhile does not take the move back', async () => {
  const b = box();
  let go = null;
  const p = b.page({ read: async () => {
    const was = { revision: b.revision, value: structuredClone(b.value) };
    if (go) await new Promise((r) => { go = r; });
    return was;
  } });
  await p.load();
  p.sync([a1]);
  await settled();
  go = () => {};
  const reading = p.heard(); // the other page's word, say: the read is on its way
  await new Promise((r) => setImmediate(r));
  assert.equal(await p.patch({ prefs: { density: 'focus' } }), true);
  go();
  await reading;
  assert.equal(p.layout.get().prefs.density, 'focus');
});
